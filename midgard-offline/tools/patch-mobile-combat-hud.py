"""Use a lean in-combat overlay on touch screens."""
from pathlib import Path
import re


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
        return place_touch_hud(text)
    changes = (
        ('func _build_plate() -> void :', '''var _svv_combat_actions: HBoxContainer

func _svv_build_combat_actions() -> void:
	_svv_combat_actions = HBoxContainer.new()
	_svv_combat_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_svv_combat_actions.add_theme_constant_override("separation", 4)
	_root.add_child(_svv_combat_actions)
	for spec in [
		["EquipTouch", tr("Equipo"), _on_basic_menu.bind("equip")],
		["OptionsTouch", tr("Opciones"), _on_basic_menu.bind("option")],
	]:
		var button := UiKit.button(str(spec[1]))
		button.name = str(spec[0])
		button.custom_minimum_size = Vector2(65, 26)
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			var skin := button.get_theme_stylebox(state).duplicate() as StyleBox
			skin.content_margin_top = 3
			skin.content_margin_bottom = 3
			button.add_theme_stylebox_override(state, skin)
		button.add_theme_font_size_override("font_size", 12)
		button.set_meta("svv_mobile_text_scaled", true)
		button.pressed.connect(spec[2])
		_svv_combat_actions.add_child(button)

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
        ('_time_window.size.x * k, 8)', '_time_window.size.x * map_scale, 8.0)'),
        ('(_time_window.size.y + 4) * k if', '(_time_window.size.y + 4) * map_scale if'),
        ('(_time_window.size.y + 4 + QUEST_SLOT) * k)', '(_time_window.size.y + 4 + QUEST_SLOT) * map_scale)'),
        ('_basic.scale = Vector2(k, k)', '''_basic.scale = Vector2(k, k)
	var info_bottom := 8.0 + _basic.size.y * k + 4.0
	if is_instance_valid(_svv_combat_actions):
		_svv_combat_actions.reset_size()
		_svv_combat_actions.position = Vector2(8.0, info_bottom)
		info_bottom += _svv_combat_actions.size.y + 4.0'''),
        ('_cards_win.position = Vector2(8, 8 + RoBasicWindow.BG_SIZE.y * k + 4)', '_cards_win.position = Vector2(8, info_bottom)'),
        ('_pact_row.position = Vector2(8, 8 + (_basic.size.y + 4) * k)', '_pact_row.position = Vector2(8, info_bottom)'),
        ('corner_y = _streak.position.y + (_streak.size.y + 6.0) * k', 'corner_y = maxf(corner_y, _streak.position.y + (_streak.size.y + 6.0) * k)'),
    )
    for old, new in changes:
        text = once(text, old, new)
    return place_touch_hud(text.replace("RoBasicWindow.BG_SIZE.y * k", "_basic.size.y * k"))


def place_touch_hud(text):
    if "_svv_wait_for_live_player" in text:
        return text
    text = once(text, "\t_root = Control.new()\n", """	_root = Control.new()
	_root.hide()
""")
    text = once(text, "func bind(p_world: World) -> void :\n", """func bind(p_world: World) -> void :
	_root.hide()
""")
    text = once(text, """func _process(delta: float) -> void :
	if world == null or world.player == null or not world.running:
		return
""", """func _process(delta: float) -> void :
	if _svv_wait_for_live_player(delta):
		return
	if world == null or world.player == null or not world.running:
		return
""")
    text = once(text, "func _tick(delta: float) -> void :", """func _svv_wait_for_live_player(delta: float) -> bool:
	if not is_instance_valid(world) or not world.running or not is_instance_valid(world.player):
		_root.hide()
		return true
	if _root.visible:
		return false
	# The first render must use the current hero and measured viewport.
	_tick(delta)
	_root.show()
	return true

func _tick(delta: float) -> void :""")
    text = once(text, """func _layout() -> void :
	var view: = get_viewport().get_visible_rect().size
	var k: = UiKit.whole_k(view)""", """func _layout() -> void :
	var view: = get_viewport().get_visible_rect().size
	var k: = UiKit.whole_k(view)
	if MouseWalk.touch():
		k = minf(k, 0.9)
		_basic.position = Vector2(8, 8)""")
    text = once(text, 'win.body.add_child(_skill_row)', '''if MouseWalk.touch():
		bar.hide()
		(win.body.get_parent() as Control).add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var strip := HBoxContainer.new()
		strip.add_theme_constant_override("separation", 6)
		win.body.add_child(strip)
		strip.add_child(_skill_row)
		_skill_rule.reparent(strip, false)
		_skill_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_skill_title.add_theme_color_override("font_color", Color.WHITE)
		_skill_title.add_theme_color_override("font_outline_color", Color("14263e"))
		_skill_title.add_theme_constant_override("outline_size", 4)
		_skill_title.add_theme_font_size_override("font_size", 14)
		_skill_title.set_meta("svv_mobile_text_scaled", true)
	else:
		win.body.add_child(_skill_row)''')
    text = once(text, '_skill_title.text = tr("Skills  %d/%d") % [_skill_slots.size(), world.player.max_skills()]',
                '_skill_title.text = ("%d/%d" if MouseWalk.touch() else tr("Skills  %d/%d")) % [_skill_slots.size(), world.player.max_skills()]')
    text = once(text, '_skill_title.add_theme_color_override("font_color", UiStyles.HUD_TITLE_TEXT)',
                '_skill_title.add_theme_color_override("font_color", Color.WHITE if MouseWalk.touch() else UiStyles.HUD_TITLE_TEXT)')
    text = once(text, '_skill_title.add_theme_color_override("font_color", GameData.CLASS_RULE_COLOR if full else UiStyles.HUD_TITLE_TEXT)',
                'if not MouseWalk.touch():\n\t\t_skill_title.add_theme_color_override("font_color", GameData.CLASS_RULE_COLOR if full else UiStyles.HUD_TITLE_TEXT)')
    return once(text, """var map_scale := minf(k, (view.y - 66.0) / maxf(1.0, _time_window.size.y)) if MouseWalk.touch() else k""",
                """var map_scale := k
	if MouseWalk.touch():
		var max_width := clampf(view.x * 0.28, 118, 155)
		var max_height := clampf(view.y * 0.40, 95, 150)
		map_scale = minf(k, minf(max_width / maxf(1.0, _time_window.size.x),
			max_height / maxf(1.0, _time_window.size.y)))""")


def sticks(text):
    if "func _svv_visible_stick_radius" in text:
        return text
    text = once(text, "side * (stick_r() - 8.0)", "side * (_svv_visible_stick_radius() - 8.0)")
    return once(text, """func _draw_stick(c: Vector2, off: Vector2, held: bool) -> void :
	_pad.draw_circle(c, stick_r(), Color(0, 0, 0, 0.28 if held else 0.16))
	_pad.draw_arc(c, stick_r(), 0.0, TAU, 48, Color(1, 1, 1, 0.6 if held else 0.35), 3.0, true)
	_pad.draw_circle(c + off.limit_length(stick_r()), STICK_KNOB * stick_k(), Color(1, 1, 1, 0.65 if held else 0.35))""",
                """func _svv_visible_stick_radius() -> float:
	return minf(stick_r() * 0.58, get_viewport().get_visible_rect().size.y * 0.13)

func _draw_stick(c: Vector2, off: Vector2, held: bool) -> void :
	var radius := _svv_visible_stick_radius()
	_pad.draw_circle(c, radius, Color(0, 0, 0, 0.26 if held else 0.12))
	_pad.draw_arc(c, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.85 if held else 0.50), 2.0, true)
	var travel := off.limit_length(stick_r()) * (radius / stick_r())
	_pad.draw_circle(c + travel, minf(STICK_KNOB * stick_k() * 0.48, radius * 0.47), Color(1, 1, 1, 0.85 if held else 0.46))""")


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

func _svv_on_joypad_connection_changed(_device: int, connected: bool) -> void:
	if not connected and Input.get_connected_joypads().is_empty():
		_svv_sync_joypads([])
	# A listed or idle controller must not disable a phone's touch input.

func _svv_track_input_mode(event: InputEvent) -> void:
	if not is_instance_valid(_pad):
		return
	if event is InputEventScreenTouch and event.pressed:
		if _svv_controller_connected:
			_svv_sync_joypads([])
	elif event is InputEventJoypadButton and event.pressed:
		if not _svv_controller_connected:
			_svv_sync_joypads([event.device])
	elif event is InputEventJoypadMotion and event.axis <= JOY_AXIS_RIGHT_Y and absf(event.axis_value) >= 0.45:
		if _move_finger >= 0 or _cam_finger >= 0:
			return
		if not _svv_controller_connected:
			_svv_sync_joypads([event.device])

func _svv_sticks_available() -> bool:
	return not _svv_controller_connected

func _grabs_stick(p: Vector2) -> bool:
	if not _svv_sticks_available():
		return false'''),
        ('return _stick_shown() and not _talking() and world.camera_turns()',
         'return _svv_sticks_available() and _stick_shown() and not _talking() and world.camera_turns()'),
        ('layer.add_child(_pad)', """layer.add_child(_pad)
		Input.joy_connection_changed.connect(_svv_on_joypad_connection_changed)
		_svv_sync_joypads([])"""),
        ('if _stick:\n\t\t_draw_stick', 'if _svv_sticks_available() and _stick:\n\t\t_draw_stick'),
        ('elif not _talking() and not hidden:', 'elif _svv_sticks_available() and not _talking() and not hidden:'),
        ('if _move_finger >= 0 and stick_free()', 'if _svv_sticks_available() and _move_finger >= 0 and stick_free()'),
        ("matchMedia('(pointer: coarse)').matches && !matchMedia('(pointer: fine)').matches",
         r"/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent) || "
         r"(navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1) || "
         r"(navigator.maxTouchPoints > 0 && matchMedia('(any-pointer: coarse)').matches)"),
    ):
        text = once(text, old, new)
    # Observe input before GUI/unhandled filtering so the first touch also
    # restores the pad when a controller is still enumerated by the OS.
    header = re.search(r"(?m)^func _input\(\s*(\w+)[^\n]*\)[^\n]*:\s*\n", text)
    if header:
        text = text[:header.end()] + "\t_svv_track_input_mode(" + header.group(1) + ")\n" + text[header.end():]
    else:
        if re.search(r"(?m)^func _input\(", text):
            raise ValueError("Unexpected native _input signature")
        text += "\n\nfunc _input(event: InputEvent) -> void:\n\t_svv_track_input_mode(event)\n"
    return text


def boss_controls(text):
    if "_svv_boss_toggle" in text:
        return text
    text = once(text, '_meter_win.visible = has_rows and panel_shown("hud_meter")',
                '_meter_win.visible = has_rows and panel_shown("hud_meter") and (not MouseWalk.touch() or not _svv_boss_toggle.visible or _svv_boss_details())')
    text = once(text, 'mech_rect = Rect2(mechs.position, mechs.size * mechs.scale)', '''if MouseWalk.touch() and _svv_boss_details():
			var available := maxf(80.0, view.y - info_bottom - 12.0)
			var factor := minf(0.85, available / maxf(1.0, mechs.size.y))
			mechs.scale = Vector2.ONE * factor
			mechs.position = Vector2(8, info_bottom)
			var start := maxf(14.0 + mechs.size.x * factor, _basic.position.x + _basic.size.x * k + 5.0)
			var space := maxf(100.0, _time_window.position.x - start - 6.0)
			_boss_panel.scale = Vector2.ONE * minf(k, space / maxf(1.0, _boss_panel.size.x))
			_boss_panel.position = Vector2(start, 48)
		mech_rect = Rect2(mechs.position, mechs.size * mechs.scale)''')
    text = once(text, 'Vector2(_time_window.position.x, _time_window.position.y + (_time_window.size.y + 4 + QUEST_SLOT) * map_scale)', '''Vector2(_time_window.position.x, _time_window.position.y + (_time_window.size.y + 4 + QUEST_SLOT) * map_scale)
		if MouseWalk.touch():
			_meter_win.scale = Vector2.ONE * map_scale
			_meter_win.position.y = _time_window.position.y + _time_window.size.y * map_scale + 4.0''')
    text = once(text, "func _svv_build_combat_actions() -> void:", '''var _svv_boss_toggle: Button
var _svv_boss_id := 0

func _svv_boss_details() -> bool:
	return is_instance_valid(_svv_boss_toggle) and _svv_boss_toggle.visible and _svv_boss_toggle.button_pressed

func _svv_update_boss(boss: Enemy) -> void:
	if not is_instance_valid(_svv_boss_toggle):
		return
	var id := boss.get_instance_id() if is_instance_valid(boss) and not boss.dead else 0
	if id != _svv_boss_id:
		_svv_boss_id = id
		_svv_boss_toggle.button_pressed = false
	_svv_boss_toggle.visible = id != 0
	if id == 0:
		return
	var view := get_viewport().get_visible_rect().size
	var left := _basic.position.x + _basic.size.x * _basic.scale.x + 4.0
	var right := _time_window.position.x - 4.0 if _time_window.visible else view.x - 8.0
	var width := clampf(right - left, 90.0, 210.0)
	_svv_boss_toggle.text = "MVP  %d%%  %s" % [ceili(100.0 * boss.hp / maxf(1.0, boss.max_hp)), "−" if _svv_boss_details() else "+"]
	_svv_boss_toggle.size = Vector2(width, 30)
	_svv_boss_toggle.position = Vector2(clampf((view.x - width) * 0.5, left, maxf(left, right - width)), 8)

func _svv_build_combat_actions() -> void:
	_svv_boss_toggle = UiKit.button("")
	_svv_boss_toggle.name = "BossDetailsTouch"
	_svv_boss_toggle.toggle_mode = true
	_svv_boss_toggle.custom_minimum_size = Vector2(90, 30)
	_svv_boss_toggle.add_theme_font_size_override("font_size", 13)
	_svv_boss_toggle.set_meta("svv_mobile_text_scaled", true)
	_svv_boss_toggle.hide()
	_root.add_child(_svv_boss_toggle)''')
    text = once(text, '\t\t_boss_panel.visible = true', '''		_boss_panel.visible = not MouseWalk.touch() or _svv_boss_details()''')
    return once(text, '\t\tboss = null\n\tif boss != null and is_instance_valid(boss) and not boss.dead:',
                '\t\tboss = null\n\t_svv_update_boss(boss)\n\tif boss != null and is_instance_valid(boss) and not boss.dead:')


def raid_controls(text):
    if "_svv_boss_details" in text:
        return text
    text = once(text, '_warn_title = _text("", 26,', '_warn_title = _text("", 16 if MouseWalk.touch() else 26,')
    text = once(text, '_warn_sub = _text("", 15,', '_warn_sub = _text("", 13 if MouseWalk.touch() else 15,')
    text = once(text, '_warn.offset_top = _count_box.offset_top + 90.0', '''_warn.offset_top = _count_box.offset_top + 90.0
		if MouseWalk.touch():
			var height := get_viewport().get_visible_rect().size.y
			_warn.offset_top = maxf(44.0, height - 122.0)
			_count_box.offset_top = 44.0''')
    text = once(text, '_win.scale = Vector2(k, k)', '''if not MouseWalk.touch() or not world.hud._svv_boss_details():
		_win.scale = Vector2(k, k)''')
    return once(text, "_win.visible = fight and shown()", '''_win.visible = fight and shown()
	if MouseWalk.touch() and is_instance_valid(world.hud) and is_instance_valid(world.hud._svv_boss_toggle) and world.hud._svv_boss_toggle.visible:
		if is_instance_valid(_banner):
			_banner.hide()
		_win.visible = _win.visible and world.hud._svv_boss_details()''')


def apply(project: Path):
    ui = project / "scripts/ui"
    if not (ui / "einherjar_hall.gd").is_file():
        return
    stick_path = project / "scripts/core/mouse_walk.gd"
    stick_source = sticks(stick_path.read_text(encoding="utf8"))
    stick_path.write_text(controller_visibility(stick_source), encoding="utf8", newline="\n")
    for name, transform in (("ro_basic_window", basic), ("hud", lambda source: boss_controls(hud(source))), ("raid_alerts", raid_controls)):
        path = ui / f"{name}.gd"
        source = path.read_text(encoding="utf8")
        path.write_text(transform(source), encoding="utf8", newline="\n")
