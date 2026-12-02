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
        self.assertIn("GameData.CLASSES.has(JournalCatalog.native_job(job))", output)
        self.assertEqual(output.count("world.coop_classes.assign(_journal_native_party(party))"), 2)
        self.assertIn("not result.has(native_id)", output)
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

    def test_native_selector_uses_audited_draw_rows(self):
        source = '''func _draw():
	for i in _ids.size():
		var id: String = _ids[i]
		var st: Dictionary = GameData.STAGES[id]
		draw_string(_font_bold, Vector2(10, y + 10), stage_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)
		draw_string(_font, Vector2(10, y + 10), info, HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 20, 9, color)
	var sel: Dictionary = GameData.STAGES[_ids[selected]]
func _input(event):
	pass
'''
        changed = MOD.transform_selector(source)
        self.assertIn("SVVAssistant.journal_grid_caption(id)", changed)
        self.assertIn("svv_left > svv_count_width + 34.0", changed)
        self.assertEqual(source.split("func _input")[1], changed.split("func _input")[1])
        with self.assertRaises(ValueError):
            MOD.transform_selector(changed)
        with self.assertRaises(ValueError):
            MOD.transform_selector(source.replace("stage_name, HORIZONTAL", "other_name, HORIZONTAL"))

    def test_preview_hook_is_read_only(self):
        source = '''func show_stage(id: String, celebrate = false):
	var st: Dictionary = GameData.STAGES[id]
	_content.add_child(head)
func unrelated():
	_content.add_child(head)
'''
        changed = MOD.transform_preview(source)
        self.assertIn('svv_preview.name = "SVVFriendPreviewCaption"', changed)
        self.assertEqual(source.split("func unrelated")[1], changed.split("func unrelated")[1])
        with self.assertRaises(ValueError):
            MOD.transform_preview(changed)

    def test_actual_world_card_preserves_stage_route_and_label_height(self):
        source = '''func _map_card(sid: String) -> Control:
	var st: Dictionary = GameData.STAGES[sid]
	b.pressed.connect(func(): selected.emit(sid))
	col.add_child(UiKit.label(tr(str(st.name)), 15, UiKit.TEXT, true))
	col.add_child(UiKit.label("%s" % str(st.get("map", "")), 11, Color(0.45, 0.35, 0.7)))
	col.add_child(UiKit.label("MVP", 11, UiKit.MUTED))
	return b
func _tower_card():
	pass
'''
        changed = MOD.transform_world_selector(source)
        self.assertIn("SVVAssistant.journal_grid_caption(sid)", changed)
        self.assertIn('svv_map_code.name = "SVVFriendMapCounter"', changed)
        self.assertIn('svv_map_code.text = svv_counter + " · " + svv_map_code.text', changed)
        self.assertIn("b.pressed.connect(func(): selected.emit(sid))", changed)
        self.assertTrue(changed.endswith("func _tower_card():\n\tpass\n"))
        self.assertEqual(changed.count("col.add_child("), source.count("col.add_child("))
        with self.assertRaises(ValueError):
            MOD.transform_world_selector(changed)
        with self.assertRaises(ValueError):
            MOD.transform_world_selector(source.replace("0.35, 0.7", "0.35, 0.8"))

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
