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

    def test_draw_geometry_is_bounded_and_redacted(self):
        source = '''func _draw():
	var cell := Rect2(Vector2(10, 20), Vector2(160, 50))
	draw_string(font, cell.position, "private map caption")
	draw_rect(cell, Color.WHITE)
	# draw_string(font, cell.position, "private comment")

func unrelated():
	draw_rect(secret, Color.BLACK)
'''
        rows = AUDIT.draw_contract(source)
        self.assertEqual(len(rows), 3)
        self.assertIn("draw_string", str(rows))
        self.assertNotIn("private map caption", str(rows))
        self.assertNotIn("private comment", str(rows))
        self.assertNotIn("secret", str(rows))

    def test_actual_grid_controls_and_lifecycle(self):
        source = '''func _stage_cell(stage_id: String) -> Control:
	var cell := VBoxContainer.new()
	var st = GameData.STAGES[stage_id]
	var text := Label.new()
	text.text = "private caption"
	cell.add_child(text)
	return cell

func unrelated():
	var secret = "private unrelated"
'''
        rows = AUDIT.control_contract(source)
        self.assertEqual([r["method"] for r in rows], ["_stage_cell"])
        self.assertIn("cell.add_child(text)", str(rows))
        self.assertNotIn("private caption", str(rows))
        lifecycle = AUDIT.lifecycle_contract('''func start_run(class_id: String):
	running = true
	Save.flush()

func finish_run(victory: bool):
	running = false
	menus.show_end(victory, result)

func unrelated():
	pass
''')
        self.assertEqual([r["method"] for r in lifecycle], ["start_run", "finish_run"])
        self.assertIn("running = true", str(lifecycle))
        self.assertIn("menus.show_end", str(lifecycle))

    def test_index_driven_candidate_selection(self):
        items = [{"path": "res://scripts/ui/server_select.gdc"},
                 {"path": "scripts/ui/region_window.gdc"},
                 {"path": "scripts/ui/world_select.gdc"},
                 {"path": "scripts/core/stage.gdc"},
                 {"path": "scripts/ui/server_select.gd"},
                 {"path": "scripts/ui/menu.gdc"}]
        self.assertEqual(AUDIT.selector_paths(items),
                         ["scripts/ui/world_select.gdc", "scripts/ui/server_select.gdc", "scripts/ui/region_window.gdc"])


if __name__ == "__main__":
    unittest.main()
