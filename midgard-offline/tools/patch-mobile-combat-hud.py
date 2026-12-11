"""Use a lean in-combat overlay on touch screens."""
from pathlib import Path


def once(text, old, new):
    if text.count(old) != 1:
        raise ValueError("Compact combat HUD anchor changed: " + old.strip())
    return text.replace(old, new, 1)


def basic(text):
    if "func _draw_touch_status()" in text:
        return text
    text = once(text, 'custom_minimum_size = BG_SIZE\n\tsize = BG_SIZE\n\tmouse_filter = Control.MOUSE_FILTER_STOP', '''var touch := MouseWalk.touch()
	custom_minimum_size = Vector2(174, 50) if touch else BG_SIZE
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE if touch else Control.MOUSE_FILTER_STOP''')
    return once(text, "func _draw() -> void :", '''func _draw_touch_status() -> void:
	draw_style_box(DarkUi.box(_box.body), Rect2(Vector2.ZERO, size))
	var title := "%s · %s" % [display_name, tr("Base Lv. %d") % base_lv]
	_text_fit(Vector2(7, 16), title, TITLE_TEXT, 14, true, size.x - 14.0)
	_gauge(Vector2(8, 26), hp / maxf(1.0, hp_max), hp < hp_max * 0.25, 64.0)
	_text_fit(Vector2(79, 34), "HP %s/%s" % [RoAssets.short_number(roundi(hp)), RoAssets.short_number(roundi(hp_max))], TEXT, 13, true, size.x - 83.0)
	if sp_max > 0.0:
		_gauge(Vector2(8, 39), sp / sp_max, false, 64.0)
		_text_fit(Vector2(79, 47), "SP %s/%s" % [RoAssets.short_number(roundi(sp)), RoAssets.short_number(roundi(sp_max))], TEXT, 12, false, size.x - 83.0)
	else:
		_text(Vector2(8, 46), "%02d:%02d" % [int(run_time / 60.0), int(run_time) % 60], TEXT_SOFT, 11)

func _draw() -> void :
	if MouseWalk.touch():
		_draw_touch_status()
		return''')


def hud(text):
    if "func _svv_build_combat_actions()" in text:
        return text
    changes = (
        ('func _build_plate() -> void :', '''var _svv_combat_actions: HBoxContainer
var _svv_map_button: Button
var _svv_map_open := false

func _svv_build_combat_actions() -> void:
	_svv_combat_actions = HBoxContainer.new()
	_svv_combat_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_svv_combat_actions.set_meta("svv_compact_mobile_text", true)
	_svv_combat_actions.add_theme_constant_override("separation", 5)
	_root.add_child(_svv_combat_actions)
	for spec in [
		["EquipTouch", tr("Equipo"), _on_basic_menu.bind("equip")],
		["PauseTouch", tr("Pausa"), _on_basic_menu.bind("option")],
		["MapTouch", tr("Mapa"), _svv_toggle_map],
	]:
		var button := UiKit.button(str(spec[1]))
		button.name = str(spec[0])
		button.custom_minimum_size = Vector2(66, 44)
		button.add_theme_font_size_override("font_size", 17)
		button.pressed.connect(spec[2])
		_svv_combat_actions.add_child(button)
		if button.name == "MapTouch":
			_svv_map_button = button
	_svv_combat_actions.hide()

func _svv_toggle_map() -> void:
	if world == null or not world.running or world.busy():
		return
	_svv_map_open = not _svv_map_open
	_layout()

func _build_plate() -> void :'''),
        ('_root.add_child(_basic)', '''_root.add_child(_basic)
	if MouseWalk.touch():
		_svv_build_combat_actions()'''),
        ('(RoBasicWindow.BG_SIZE.y + 4) * k', '(_basic.size.y + 4) * k'),
        ('(RoBasicWindow.BG_SIZE.y + 4.0) * k', '(_basic.size.y + 4.0) * k'),
        ('RoBasicWindow.BG_SIZE.x * k + 8.0', '_basic.size.x * k + 8.0'),
        ('view.x - RoBasicWindow.BG_SIZE.x * k - 28.0', 'view.x - _basic.size.x * k - 28.0'),
        ('_boss_panel.size.x * k) * 0.5), 8)', '_boss_panel.size.x * k) * 0.5), 58.0 if MouseWalk.touch() else 8.0)'),
        ('_time_window.scale = Vector2(k, k)', """var map_scale := minf(k, (view.y - 66.0) / maxf(1.0, _time_window.size.y)) if MouseWalk.touch() else k
	_time_window.scale = Vector2(map_scale, map_scale)"""),
        ('_time_window.size.x * k, 8)', '_time_window.size.x * map_scale, 58.0 if MouseWalk.touch() else 8.0)'),
        ('(_time_window.size.y + 4) * k if', '(_time_window.size.y + 4) * map_scale if'),
        ('(_time_window.size.y + 4 + QUEST_SLOT) * k)', '(_time_window.size.y + 4 + QUEST_SLOT) * map_scale)'),
        ('_time_window.visible = panel_shown("hud_map")', '''var map_available := panel_shown("hud_map")
	_time_window.visible = map_available and (not MouseWalk.touch() or _svv_map_open)
	if is_instance_valid(_svv_combat_actions):
		_svv_map_button.visible = map_available
		_svv_combat_actions.visible = world != null and world.running
		if not _svv_combat_actions.visible:
			_svv_map_open = false
		_svv_combat_actions.reset_size()
		_svv_combat_actions.position = Vector2(view.x - _svv_combat_actions.size.x - 8.0, 8.0)'''),
        ('var corner_y: = 8.0', 'var corner_y: = 58.0 if MouseWalk.touch() else 8.0'),
        ('corner_y = _streak.position.y + (_streak.size.y + 6.0) * k', 'corner_y = maxf(corner_y, _streak.position.y + (_streak.size.y + 6.0) * k)'),
    )
    for old, new in changes:
        text = once(text, old, new)
    return text.replace("RoBasicWindow.BG_SIZE.y * k", "_basic.size.y * k")


def sticks(text):
    if "func _svv_visible_stick_radius" in text:
        return text
    text = once(text, "side * (stick_r() - 8.0)", "side * (_svv_visible_stick_radius() - 8.0)")
    return once(text, """func _draw_stick(c: Vector2, off: Vector2, held: bool) -> void :
	_pad.draw_circle(c, stick_r(), Color(0, 0, 0, 0.28 if held else 0.16))
	_pad.draw_arc(c, stick_r(), 0.0, TAU, 48, Color(1, 1, 1, 0.6 if held else 0.35), 3.0, true)
	_pad.draw_circle(c + off.limit_length(stick_r()), STICK_KNOB * stick_k(), Color(1, 1, 1, 0.65 if held else 0.35))""",
                """func _svv_visible_stick_radius() -> float:
	return stick_r() * 0.72

func _draw_stick(c: Vector2, off: Vector2, held: bool) -> void :
	var radius := _svv_visible_stick_radius()
	_pad.draw_circle(c, radius, Color(0, 0, 0, 0.22 if held else 0.045))
	_pad.draw_arc(c, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.6 if held else 0.24), 2.0, true)
	var travel := off.limit_length(stick_r()) * (radius / stick_r())
	_pad.draw_circle(c + travel, STICK_KNOB * stick_k() * 0.75, Color(1, 1, 1, 0.65 if held else 0.24))""")


def controller_visibility(text):
    if "func _svv_sync_joypads(" in text:
        return text
    for old, new in (
        ('func _grabs_stick(p: Vector2) -> bool:', '''var _svv_controller_connected := false

func _svv_sync_joypads(pads: Array[int]) -> void:
	_svv_controller_connected = not pads.is_empty()
	if _svv_controller_connected:
		_stick = false
		_move_finger = -1
		_cam_finger = -1
	if is_instance_valid(_pad):
		_pad.queue_redraw()

func _svv_on_joypad_connection_changed(_device: int, _connected: bool) -> void:
	_svv_sync_joypads(Input.get_connected_joypads())

func _svv_sticks_available() -> bool:
	return not _svv_controller_connected

func _grabs_stick(p: Vector2) -> bool:
	if not _svv_sticks_available():
		return false'''),
        ('return _stick_shown() and not _talking() and world.camera_turns()',
         'return _svv_sticks_available() and _stick_shown() and not _talking() and world.camera_turns()'),
        ('layer.add_child(_pad)', """layer.add_child(_pad)
		Input.joy_connection_changed.connect(_svv_on_joypad_connection_changed)
		_svv_sync_joypads(Input.get_connected_joypads())"""),
        ('if _stick:\n\t\t_draw_stick', 'if _svv_sticks_available() and _stick:\n\t\t_draw_stick'),
        ('elif not _talking() and not hidden:', 'elif _svv_sticks_available() and not _talking() and not hidden:'),
        ('if _move_finger >= 0 and stick_free()', 'if _svv_sticks_available() and _move_finger >= 0 and stick_free()'),
        ("matchMedia('(pointer: coarse)').matches && !matchMedia('(pointer: fine)').matches",
         r"/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent) || "
         r"(navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)"),
    ):
        text = once(text, old, new)
    return text


def apply(project: Path):
    ui = project / "scripts/ui"
    if not (ui / "einherjar_hall.gd").is_file():
        return
    stick_path = project / "scripts/core/mouse_walk.gd"
    stick_source = sticks(stick_path.read_text(encoding="utf8"))
    stick_path.write_text(controller_visibility(stick_source), encoding="utf8", newline="\n")
    for name, transform in (("ro_basic_window", basic), ("hud", hud)):
        path = ui / f"{name}.gd"
        source = path.read_text(encoding="utf8")
        path.write_text(transform(source), encoding="utf8", newline="\n")
