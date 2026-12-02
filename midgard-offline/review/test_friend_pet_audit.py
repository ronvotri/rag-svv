import importlib.util
from pathlib import Path
import unittest

PATH = Path(__file__).resolve().with_name("audit-friend-pet-wave45.py")
SPEC = importlib.util.spec_from_file_location("pet_audit", PATH)
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)


class PetAudit(unittest.TestCase):
    def test_candidates_index_driven(self):
        entries = [{"path":"res://scripts/core/main.gdc"},
                   {"path":"res://scripts/core/pet.gdc"},
                   {"path":"res://scripts/autoload/save.gdc"},
                   {"path":"res://assets/pet.gdc"},
                   {"path":"res://scripts/core/unknown.gdc"}]
        self.assertEqual(AUDIT.candidates(entries),
                         ["scripts/core/pet.gdc","scripts/autoload/save.gdc","scripts/core/main.gdc"])

    def test_methods_and_literals_redacted(self):
        source = '''const PETS = {}
var pet: Node
func equip_pet(id: String):
	pet = make_pet(id)
	pet.name = "private literal"
	# pet secret comment
func unrelated():
	var title = "secret unrelated"
func start_run():
	attach_pet()
'''
        row = AUDIT.audit_script(source)
        self.assertEqual(row["declarations"], ["PETS","pet"])
        self.assertEqual([m["method"] for m in row["methods"]], ["equip_pet","start_run"])
        self.assertNotIn("private literal", str(row))
        self.assertNotIn("secret comment", str(row))
        self.assertNotIn("secret unrelated", str(row))


if __name__ == "__main__":
    unittest.main()
