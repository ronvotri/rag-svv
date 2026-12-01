"""Small synthetic stage literal parser checks; no publisher source in Git."""
import importlib.util
from pathlib import Path
import unittest

PATH = Path(__file__).resolve().parents[1] / "review/audit-friend-map-wave45.py"
SPEC = importlib.util.spec_from_file_location("map_audit", PATH)
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)


class StageMetadataTests(unittest.TestCase):
    def test_dictionary_and_nested_literals(self):
        source = '''const STAGES: = {
    "start": {"name": "Field, East", "map": "field_01", "waves": [{"v": 2}, {"v": 3}]},
    forest: {"name": "Forest", "map": "forest_01"},
}
const TRAINING_STAGE: = "training"
'''
        report = AUDIT.metadata(source)
        self.assertEqual([(row["stage_key"], row["map"]) for row in report["rows"]],
                         [("start", "field_01"), ("forest", "forest_01")])
        self.assertEqual(report["training_stage_hint"], "training")
        self.assertFalse(report["playable_maps_verified"])

    def test_array_and_unresolved(self):
        report = AUDIT.metadata('const STAGES = [{"map":"a"}, build_other()]')
        self.assertEqual(report["rows"][0]["stage_key"], "0")
        self.assertEqual(report["unresolved_rows"], 1)
        self.assertEqual(AUDIT.metadata("const STAGES = build_stages()")["rows"], [])


if __name__ == "__main__":
    unittest.main()
