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


    def test_journal_controller_scope_preserves_other_modals(self):
        source = (ROOT / "original-addons/ui_accessibility.gd").read_text(encoding="utf-8")
        result = MOD.transform_accessibility(source)
        self.assertIn("if modal == SVVAssistant.panel and SVVAssistant._journal_enabled():", result)
        self.assertIn('return SVVAssistant.journal_controller_targets(pad.call("_buttons_in", modal))', result)
        self.assertIn('return pad.call("_buttons_in", modal)', result)
        self.assertEqual(source.split("func pad_targets")[0], result.split("func pad_targets")[0])
        self.assertEqual(source.split("var world: World = SVVAssistant._world()")[-1], result.split("var world: World = SVVAssistant._world()")[-1])
        with self.assertRaises(ValueError):
            MOD.transform_accessibility(result)

    def test_preparation_hook_scoped_to_real_stage_function(self):
        source = ('func show_prep(stage_id: String) -> void:\n'
                  '\tvar st: Dictionary = GameData.STAGES[stage_id]\n'
                  '\thcol.add_child(lv)\n\tworld.set_stage(stage_id)\n'
                  'func show_teleporter(class_id: String):\n'
                  '\thcol.add_child(lv)\n\tworld.set_stage(GameData.TRAINING_STAGE)\n')
        result = MOD.transform_preparation(source)
        self.assertIn('SVVAssistant.journal_stage_caption(stage_id)', result)
        self.assertIn('set_meta("svv_friend_stage", stage_id)', result)
        self.assertEqual(result.split('func show_teleporter')[1], source.split('func show_teleporter')[1])
        with self.assertRaises(ValueError):
            MOD.transform_preparation(result)
        with self.assertRaises(ValueError):
            MOD.transform_preparation(source.replace("GameData.STAGES[stage_id]", "other_stage"))
        with self.assertRaises(ValueError):
            MOD.transform_preparation(source.replace("hcol.add_child(lv)", "hcol.add_child(other)"))


if __name__ == "__main__":
    unittest.main()
