"""Source integration checks against the actual authored offline assistant."""
import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("journal_patch", ROOT / "tools/patch-friend-journal-wave45.py")
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)


class JournalIntegration(unittest.TestCase):
    def test_actual_assistant_anchors_and_guard(self):
        source = (ROOT / "original-addons/offline_assistant.gd").read_text(encoding="utf-8")
        output = MOD.transform(source)
        self.assertIn('title.text = "Sổ tay Bạn bè"', output)
        self.assertIn("Journal.make_row(row, _portrait_texture(job)", output)
        self.assertIn('args.has("--friend-journal-qa")', output)
        self.assertIn('str(model.get("action", "")) not in ["party", "legacy_claim"]', output)
        self.assertIn("Journal.legacy_pending(quests, selected_class)", output)
        self.assertNotIn('quests[selected_class] = {', output)
        self.assertIn('friend_action.disabled = str(selected["action"]) not in ["party", "legacy_claim"]', output)
        self.assertIn('get_tree().paused = was_paused', output)
        self.assertIn('var portrait_path := "res://addons/svv_offline/friend_portraits.jpg"', output)
        self.assertIn('get_node("/root/SVVLocalCoop").open_menu()', output)
        with self.assertRaises(ValueError):
            MOD.transform(output)

    def test_source_drift_fails_closed(self):
        source = (ROOT / "original-addons/offline_assistant.gd").read_text(encoding="utf-8")
        with self.assertRaises(ValueError):
            MOD.transform(source.replace("func _refresh_friends() -> void:", "func different_refresh() -> void:"))


if __name__ == "__main__":
    unittest.main()
