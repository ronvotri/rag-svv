"""Fit the hub and NPC screens into the available touch landscape area."""
from pathlib import Path
import re


def edit(text, name, *rules):
    first = text.index(f"func {name}(")
    end = text.index("\nfunc ", first + 1)
    body = text[first:end]
    for old, new in rules:
        if body.count(old) != 1:
            raise ValueError(f"{name}: responsive layout anchor changed: {old.strip()}")
        body = body.replace(old, new, 1)
    return text[:first] + body + text[end:]


def menus(text):
    if '"HeroSheetTouchScroll"' in text:
        return text
    shell = '''	var surface := col
	var mobile := touch_ui()
	if mobile:
		var center := surface.get_parent().get_parent().get_parent() as CenterContainer
		center.offset_top = 62.0
		var frame_box := (surface.get_parent() as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
		frame_box.set_content_margin_all(8)
		var title_detail := surface.get_child(0) as Label if surface.get_child_count() > 0 else null
		if title_detail != null:
			title_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var scroll := _svv_mobile_picker_scroll(surface, "%s", 208.0)
		col = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(col)
		if title_detail != null:
			title_detail.reparent(col, false)
'''
    text = edit(text, "show_hero_sheet",
        ('_mode = "hero_sheet"', '_mode = "hero_sheet"\n' + shell % "HeroSheetTouchScroll"),
        ('var row: = HBoxContainer.new()', 'var row: BoxContainer = VBoxContainer.new() if mobile else HBoxContainer.new()'),
        ('grid.columns = 2\n\trow.add_child(grid)', 'grid.columns = 1 if mobile else 2\n\trow.add_child(grid)\n\tif mobile:\n\t\trow.move_child(grid, 0)'),
        ('170.0, true)', '96.0 if mobile else 170.0, true)'),
        ('_prep_columns(row, grid)', 'if not mobile:\n\t\t_prep_columns(row, grid)'),
        ('footer.add_child(close_b)\n\tclose_b.grab_focus.call_deferred()', '''if mobile:
		close_b.custom_minimum_size.y = 44
		surface.add_child(close_b)
		hint.hide()
	else:
		footer.add_child(close_b)
	close_b.grab_focus.call_deferred()'''))
    text = edit(text, "show_build_manager",
        ('_mode = "build_manager"', '_mode = "build_manager"\n' + (shell % "BuildManagerTouchScroll").replace('col = VBoxContainer.new()', 'scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO\n\t\tcol = VBoxContainer.new()')),
        ('(col.get_parent() as PanelContainer).get_theme_stylebox("panel")', '(surface.get_parent() as PanelContainer).get_theme_stylebox("panel")'),
        ('frame.set_content_margin_all(12)', 'frame.set_content_margin_all(8 if mobile else 12)'),
        ('footer.add_child(close_b)', '''if mobile:
		close_b.custom_minimum_size.y = 44
		surface.add_child(close_b)
	else:
		footer.add_child(close_b)'''))
    text = edit(text, "_build_rail",
        ('b.set_meta("label", l)', '''if touch_ui() and not top:
			# Keep the narrow vertical rail inside its own touch targets.
			var short_labels := {"Bộ trang bị": "Bộ đồ", "Bộ sưu tập": "Sưu tập", "Tủ ngoại hình": "Làm đẹp"}
			l.text = str(short_labels.get(l.text, l.text))
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.set_meta("label", l)'''),
        ('Vector2(maxf(64.0, (view.x - 20.0) / 6.0), 50.0)', 'Vector2(108, 50)'),
        ('items_box.add_child(b)\n\t\tif str(it[0])', '''items_box.add_child(b)
		if top and here:
			var scroller: ScrollContainer = items_box.get_parent()
			scroller.ensure_control_visible.call_deferred(b)
		if str(it[0])'''))
    text = edit(text, "show_loadout",
        ('var body: = _ro_screen(tr("Almacén Kafra  ·  Equipo inicial"), 760)', '''var mobile := touch_ui()
	var body: = _ro_screen(tr("Almacén Kafra  ·  Equipo inicial"), minf(620, _view_width() - 24.0) if mobile else 760.0)
	var store_cols := clampi(floori((_view_width() - 64.0) / 44.0), 4, STORE_COLS) if mobile else STORE_COLS
	var section_row := HBoxContainer.new()
	if mobile and opening:
		_svv_loadout_show_gear = false'''),
        ('body.add_child(cols)', '''if mobile:
		body.add_child(section_row)
		var scroll := _svv_mobile_picker_scroll(body, "LoadoutTouchScroll", 212.0)
		cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(cols)
	else:
		body.add_child(cols)'''),
        ('right.custom_minimum_size.x = STORE_COLS * 43.0 + 14.0', '''right.custom_minimum_size.x = store_cols * 43.0 + 14.0
	if mobile:
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var equip := _ro_button(tr("Equipo"), func():
			_svv_loadout_show_gear = true
			left.show()
			right.hide())
		var storage := _ro_button(tr("Almacén"), func():
			_svv_loadout_show_gear = false
			left.hide()
			right.show())
		for button in [equip, storage]:
			button.custom_minimum_size.y = 42
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			section_row.add_child(button)
		left.visible = _svv_loadout_show_gear
		right.visible = not _svv_loadout_show_gear'''),
        ('grid.columns = STORE_COLS', 'grid.columns = store_cols'),
        ('_store_scroll(grid, STORE_COLS, 6)', '_store_scroll(grid, store_cols, 3 if mobile else 6)'),
        ('{"width": STORE_COLS * 43.0 + 14.0}', '{"width": store_cols * 43.0 + 14.0}'),
        ('var tools: = HBoxContainer.new()\n\ttools.add_theme_constant_override("separation", 4)', 'var tools: Control = HFlowContainer.new() if mobile else HBoxContainer.new()\n\tif not mobile:\n\t\ttools.add_theme_constant_override("separation", 4)'),
        ('close.custom_minimum_size.x = 90','close.custom_minimum_size = Vector2(90, 44 if mobile else 0)'))
    text = edit(text, "_loadout_slot_row",
        ('sb.custom_minimum_size = Vector2(300, 32)', 'sb.custom_minimum_size = Vector2(300, 44 if touch_ui() else 32)'),
        ('b.custom_minimum_size = Vector2(300, 32)\n\tb.focus_mode', 'b.custom_minimum_size = Vector2(300, 44 if touch_ui() else 32)\n\tb.focus_mode'))
    text = edit(text, "show_char_make",
        ('_root.add_child(win)\n\twin.grab_focus.call_deferred()', '''if not touch_ui():
		_root.add_child(win)
		win.grab_focus.call_deferred()
		return
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 62.0
	_root.add_child(center)
	var body := VBoxContainer.new()
	center.add_child(body)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	var scroll := ScrollContainer.new()
	scroll.name = "ProfileTouchScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.custom_minimum_size = Vector2(minf(438.0, view.x - 20.0), maxf(88.0, view.y - 131.0))
	body.add_child(scroll)
	win.set_meta("svv_compact_mobile_text", true)
	win.scale = Vector2.ONE
	win.position = Vector2.ZERO
	scroll.add_child(win)
	for spec in [
		[tr("Aspecto"), func(): scroll.scroll_horizontal = 0],
		[tr("Atributos"), func(): scroll.scroll_horizontal = int(RoCharMake.SIZE.x)],
		[tr("Guardar"), win._accept],
		[tr("Cerrar"), func(): win.cancelled.emit()],
	]:
		var button := _ro_button(spec[0], spec[1])
		button.custom_minimum_size.y = 44
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)'''))
    text = edit(text, "_npc_header",
        ('if _npc_cutin(sprite_id):','if not touch_ui() and _npc_cutin(sprite_id):'),
        ('pic.custom_minimum_size = Vector2(64, 76)', 'pic.custom_minimum_size = Vector2(40, 46) if touch_ui() else Vector2(64, 76)'),
        ('l.custom_minimum_size.x = line_w', 'l.custom_minimum_size.x = 0 if touch_ui() else line_w'),
        ('col.add_child(l)\n\treturn row', """col.add_child(l)
	if touch_ui() and _mode != "pacts" and is_instance_valid(_ro_window_root):
		_svv_fit_npc_window.call_deferred(_ro_window_root, row)
	return row"""))
    text = edit(text, "show_pacts",
        ('var body: = _ro_screen(tr("Gray"), 660)', '''var mobile := touch_ui()
	var surface := _ro_screen(tr("Gray"), minf(620.0, _view_width() - 26) if mobile else 660.0)
	var body := surface
	if mobile:
		var full_scroll := _svv_mobile_picker_scroll(surface, "GrayPactsTouchScroll", 104.0)
		body = VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		full_scroll.add_child(body)'''),
        ('var main: = HBoxContainer.new()', 'var main: BoxContainer = VBoxContainer.new() if mobile else HBoxContainer.new()'),
        ('main.add_child(side)', '''main.add_child(side)
	side.visible = not mobile
	if mobile:
		var names := GameData.pact_tabs().map(func(t): return tr(str(t.name)))
		var pick := _album_select(names, tab_ids.find(_pact_tab), func(i: int):
			_pact_tab = tab_ids[i]
			show_pacts(class_id))
		pick.custom_minimum_size.y = 44
		main.add_child(pick)'''),
        ('sub.custom_minimum_size.x = 440', 'sub.custom_minimum_size.x = 0 if mobile else 440'),
        ('pscroll.add_child(plist)', 'if mobile:\n\t\tcol.remove_child(pscroll)\n\t\tpscroll.queue_free()\n\t\tcol.add_child(plist)\n\telse:\n\t\tpscroll.add_child(plist)'),
        ('tr(pact.desc), parts, 300)', 'tr(pact.desc), parts, 0 if mobile else 300)'),
        ('note.custom_minimum_size.x = 600', 'note.custom_minimum_size.x = 0 if mobile else 600'),
        ('body.add_child(note)', 'body.add_child(note)\n\tif mobile:\n\t\tbody.move_child(talk, note.get_index())'),
        ('body.add_child(footer)', 'surface.add_child(footer)'),
    )
    text = edit(text, "_upgrade_card",
        ('row.add_child(c)\n\treturn card', '''if touch_ui() and desc_w <= 0:
			if c is Button:
				c.custom_minimum_size.y = 44
			info.add_child(c)
		else:
			row.add_child(c)
	return card'''))
    text = text.replace("func show_loadout(", "var _svv_loadout_show_gear := false\n\nfunc show_loadout(", 1)
    return text.replace("func _npc_header(", """func _svv_fit_npc_window(window: Control, header: Control) -> void:
	if not is_instance_valid(window) or not is_instance_valid(header) or not window.is_ancestor_of(header):
		return
	if window.has_meta("svv_npc_responsive"):
		return
	var body := header.get_parent() as VBoxContainer
	if body == null or not body.get_parent() is PanelContainer:
		return
	var view := get_viewport().get_visible_rect().size
	var width := minf(view.x - 38.0, 700.0)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	window.custom_minimum_size.x = clampf(window.custom_minimum_size.x, minf(420.0, width), width)
	window.reset_size()
	_layout_ro_window()
	var height := maxf(100.0, view.y - 126.0)
	if window.get_combined_minimum_size().x <= width and window.get_combined_minimum_size().y <= view.y - 20.0:
		return
	window.set_meta("svv_npc_responsive", true)
	window.custom_minimum_size.x = width
	var panel := body.get_parent() as PanelContainer
	var shell := VBoxContainer.new()
	panel.add_child(shell)
	var scroll := ScrollContainer.new()
	scroll.name = "NpcMenuTouchScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(width - 12.0, height)
	scroll.follow_focus = true
	shell.add_child(scroll)
	body.reparent(scroll, false)
	var footer := body.get_child(body.get_child_count() - 1) as HBoxContainer
	if footer != null:
		for node in footer.get_children():
			if node is Button and node.text == tr("Cerrar"):
				node.reparent(shell, false)
				node.custom_minimum_size.y = 44
				break
	window.reset_size()
	_layout_ro_window()

func _npc_header(""", 1)



def build_manager(text):
    if "func _svv_phone_width()" in text:
        return text
    text = edit(text, "_ready",
        ('if _touch():\n\n\n\n\t\tvar box: = ScrollContainer.new()', 'if _touch() and not get_parent().get_parent() is ScrollContainer:\n\n\n\n\t\tvar box: = ScrollContainer.new()'),
        ('box.custom_minimum_size = PHONE_BOX', 'box.custom_minimum_size = Vector2(_svv_phone_width(), 250.0)'),
        ('_left.custom_minimum_size.x = LEFT_W', '_left.custom_minimum_size.x = 0 if _touch() else LEFT_W'),
        ('RIGHT_W if _touch() else _right_w()', '_svv_phone_width() if _touch() else _right_w()'))
    text = edit(text, "_build_left",
        ('if _touch():\n\t\tvar two:', 'if _touch() and get_viewport_rect().size.x >= 1000:\n\t\tvar two:'))
    text = edit(text, "_build_top",
        ('var tools: = HBoxContainer.new()\n\ttools.add_theme_constant_override("separation", 6)', 'var tools: Control = HFlowContainer.new() if _touch() else HBoxContainer.new()\n\tif not _touch():\n\t\ttools.add_theme_constant_override("separation", 6)'))
    text = edit(text, "_build_top",
        ('head.add_child(l)', """if _touch():
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.clip_text = false
		col.add_child(l)
	else:
		head.add_child(l)"""))
    text = text.replace('const TOUCH_H: = 34.0', 'const TOUCH_H: = 44.0')
    text = re.sub(r"\bRIGHT_W -", "(_svv_phone_width() if _touch() else RIGHT_W) -", text)
    return text.replace("static func _touch() -> bool:", """func _svv_phone_width() -> float:
	return clampf(get_viewport_rect().size.x - 90.0, 300.0, 730.0)


static func _touch() -> bool:""", 1)


def center_town(text):
    if 'var svv_town_window :=' in text:
        return text
    return edit(text, "_place_ro_window",
        ("var fit: = minf((view.y - top", """var svv_town_window := touch_ui() and world != null and is_instance_valid(world.town) and not world.running
	if svv_town_window:
		_ro_window_root.size = min_size
		min_size = _ro_window_root.size
	var fit: = minf((view.y - top"""),
        ("_ro_window_root.position = pos", """if svv_town_window:
		k = minf(k, fit)
		_ro_window_root.scale = Vector2.ONE * k
		pos = Vector2(rail_side + (view.x - rail_side - min_size.x * k) * 0.5,
			top + (view.y - top - 8.0 - min_size.y * k) * 0.5).round()
	_ro_window_root.position = pos"""))


def apply(project: Path):
    ui = project / "scripts/ui"
    if not (ui / "einherjar_hall.gd").is_file():
        return
    for name, transform in (("menus", lambda source: center_town(menus(source))), ("build_manager", build_manager)):
        path = ui / f"{name}.gd"
        path.write_text(transform(path.read_text(encoding="utf8")), encoding="utf8", newline="\n")
