import importlib.util
from pathlib import Path
import unittest

PATH = Path(__file__).resolve().with_name("audit-friend-selector-wave45.py")
SPEC = importlib.util.spec_from_file_location("selector_audit", PATH)
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)


class SelectorContract(unittest.TestCase):
    def test_methods_and_literals(self):
        source = '''func show_stage(class_id: String) -> void:
	for key in GameData.STAGES:
		var button := Button.new()
		button.text = "private caption"
		button.pressed.connect(func(): world.set_stage(key))
		body.add_child(button)

func show_teleporter(class_id: String):
	var title := "different menu"
	body.add_child(card)

func unrelated():
	pass
'''
        rows = AUDIT.method_contract(source)
        self.assertEqual([r["method"] for r in rows], ["show_stage", "show_teleporter"])
        self.assertEqual(rows[0]["stage_references"], 1)
        self.assertEqual(rows[0]["set_stage_calls"], 1)
        self.assertEqual(rows[1]["set_stage_calls"], 0)
        self.assertNotIn("private caption", str(rows))
        self.assertNotIn("different menu", str(rows))

    def test_index_driven_candidate_selection(self):
        items = [{"path": "res://scripts/ui/server_select.gdc"},
                 {"path": "scripts/ui/region_window.gdc"},
                 {"path": "scripts/core/stage.gdc"},
                 {"path": "scripts/ui/server_select.gd"},
                 {"path": "scripts/ui/menu.gdc"}]
        self.assertEqual(AUDIT.selector_paths(items),
                         ["scripts/ui/server_select.gdc", "scripts/ui/region_window.gdc"])


if __name__ == "__main__":
    unittest.main()
