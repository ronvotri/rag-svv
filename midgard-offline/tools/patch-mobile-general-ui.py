from pathlib import Path


def once(text, old, new):
    if text.count(old) != 1:
        raise ValueError("Mobile layout contract changed: " + old.strip())
    return text.replace(old, new, 1)


def section(text, name, replacements):
    first = text.index(f"func {name}(")
    end = text.index("\nfunc ", first + 1)
    body = text[first:end]
    for old, new in replacements:
        body = once(body, old, new)
    return text[:first] + body + text[end:]


def patch_menus(text):
    if '"TownMenuTouchScroll"' in text:
        return text
    text = section(text, "show_town_menu", (
        ('var body: = _ro_screen(tr("Menú de %s") % Town.here_name(), 720)', '''var mobile := touch_ui()
	var menu_width := minf(720.0, _view_width() - 28.0) if mobile else 720.0
	var body: = _ro_screen(tr("Menú de %s") % Town.here_name(), menu_width)'''),
        ('body.add_child(grid)', '''if mobile:
		var scroll := _svv_mobile_picker_scroll(body, "TownMenuTouchScroll", 105.0)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(grid)
	else:
		body.add_child(grid)'''),
        ('(o[3] as Callable).call())', '(o[3] as Callable).call(), mobile)'),
        ('b.custom_minimum_size.x = 352', '''if mobile:
			b.custom_minimum_size = Vector2(190, 66)
			b.clip_contents = true
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			b.custom_minimum_size.x = 352'''),
        ('if first != null:', '''if mobile:
		for control in footer.get_children():
			if control is Button:
				control.custom_minimum_size.y = 44
	if first != null:'''),
    ))
    text = section(text, "_menu_option", (
        ('cb: Callable) -> Button:', 'cb: Callable, wrap_for_touch := false) -> Button:'),
        ('UiKit.fit_dots(l)', '''if wrap_for_touch:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.max_lines_visible = 2 if bool(t[3]) else 1
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else:
			UiKit.fit_dots(l)'''),
    ))
    text = section(text, "show_pause", (
        ('var col: = _screen(tr("Pausa"), tr("La aventura espera"))', '''var mobile := touch_ui()
	var shell := _screen(tr("Pausa"), "" if mobile else tr("La aventura espera"))
	var col := shell
	if mobile:
		var center := shell.get_parent().get_parent().get_parent() as CenterContainer
		center.offset_top = 64.0
		var panel := shell.get_parent() as PanelContainer
		var frame := panel.get_theme_stylebox("panel") as StyleBoxFlat
		frame.set_content_margin_all(8)
		var scroll := _svv_mobile_picker_scroll(shell, "PauseTouchScroll", 188.0)
		col = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(col)'''),
        ('var quick: = HBoxContainer.new()', 'var quick: BoxContainer = VBoxContainer.new() if mobile else HBoxContainer.new()'),
        ('quick.add_child(line)', 'quick.add_child(line)\n\tline.visible = not mobile'),
        ('var picks: = HBoxContainer.new()\n\tpicks.alignment = BoxContainer.ALIGNMENT_CENTER\n\tpicks.add_theme_constant_override("separation", 18)', '''var picks: Control
	if mobile:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 10)
		picks = flow
	else:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 18)
		picks = row'''),
        ('col.add_child(resume)', '''if mobile:
		resume.name = "ResumeTouch"
		resume.custom_minimum_size.y = 44
		shell.add_child(resume)
		shell.move_child(resume, 0)
	else:
		col.add_child(resume)'''),
    ))
    text = text.replace("for row: HBoxContainer in [row_a, row_b]:", "for row: Control in [row_a, row_b]:")
    text = section(text, "_pause_row", (
        ('''-> HBoxContainer:
	var row: = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)''', '''-> Control:
	var row: Control
	if touch_ui():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		flow.child_entered_tree.connect(func(child: Node):
			if child is Button:
				child.custom_minimum_size.y = 44)
		row = flow
	else:
		var strip := HBoxContainer.new()
		strip.add_theme_constant_override("separation", 10)
		row = strip'''),
    ))
    text = section(text, "_lift", (("card.pivot_offset", "if touch_ui():\n\t\treturn\n\tcard.pivot_offset"),))
    branches = (
        ('show_level_up', 'var col: = _screen(title, "")', 'col'),
        ('show_start_skill', 'var room: = _view_width() - 120.0', 'col'),
        ('show_card_view', 'var was_paused: = get_tree().paused', ''),
        ('show_album', 'var body: = _ro_screen(tr("Álbum"), width)', 'body'),
        ('show_valkyrie_wings', 'var shell := _screen(tr("Plumas de Valkyria"), "")', 'shell'),
    )
    for name, anchor, container in branches:
        if name == "show_card_view":
            anchor = 'var win: = _options_window(tr(card.name))'
            container = 'win.root'
        text = section(text, name, ((anchor, anchor + f'\n\t{container}.set_meta("svv_compact_mobile_text", true)'),))
    return text


def patch_hud(text):
    if "var touch_font := 14" in text:
        return text
    changes = (
        ('Rect2(Vector2(207, 21 + i * 40), Vector2(68, 36))', 'Rect2(Vector2(205, 17 + i * 43), Vector2(72, 42))'),
        ('var fs: = 12 if MouseWalk.touch() else 10', 'var fs: = 15 if MouseWalk.touch() else 10'),
        ('var name_room: = GAUGE_X - 18.0 - 4.0 - 10.0', 'var touch_font := 14 if MouseWalk.touch() else 11\n\tvar name_room: = GAUGE_X - (21.0 if MouseWalk.touch() else 18.0) - 4.0 - 10.0'),
        ('tr("HP"), TEXT, 11, true', 'tr("HP"), TEXT, touch_font, true'),
        ('tr("SP"), TEXT, 11, true', 'tr("SP"), TEXT, touch_font, true'),
        ('GAUGE_X - 18, HP_Y', 'GAUGE_X - (22.0 if MouseWalk.touch() else 18.0), HP_Y'),
        ('GAUGE_X - 18, SP_Y', 'GAUGE_X - (22.0 if MouseWalk.touch() else 18.0), SP_Y'),
        ('RoAssets.short_number(roundi(hp_max))], TEXT, 11)', 'RoAssets.short_number(roundi(hp_max))], TEXT, touch_font)'),
        ('else "- / -", TEXT, 11)', 'else "- / -", TEXT, touch_font)'),
    )
    for old, new in changes:
        text = once(text, old, new)
    return text


def patch_battle_panels(text):
    if "# SVV compact battle map" in text:
        return text
    changes = (
        ('_karma_bar = Karma.Bar.new()', """# SVV compact battle map
	if MouseWalk.touch():
		_coords.hide()
		for label in [_time_title, _coords, _timer, _mvp_timer, _tower_loot]:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_karma_bar = Karma.Bar.new()"""),
        ('_sky.visible = sky != ""', '_sky.visible = not MouseWalk.touch() and sky != ""'),
        ('_time_window.scale = Vector2(k, k)', """if MouseWalk.touch():
		var map_width := clampf(view.x - RoBasicWindow.BG_SIZE.x * k - 28.0, 110.0, 194.0)
		if _time_window.custom_minimum_size.x != map_width:
			_time_window.custom_minimum_size.x = map_width
			_time_window.reset_size()
		elif _time_window.size.y > _time_window.get_combined_minimum_size().y + 0.5:
			_time_window.reset_size()
	_time_window.scale = Vector2(k, k)"""),
    )
    for old, new in changes:
        text = once(text, old, new)
    return text


def patch_minimap(text):
    if "var _map_size" in text:
        return text
    import re
    first = text.index("func _ready(")
    text = text[:first] + "var _map_size := SIZE\n\n" + re.sub(r"\bSIZE\b", "_map_size", text[first:])
    return once(text, "\tcustom_minimum_size = Vector2(_map_size, _map_size)",
                "\t_map_size = 76.0 if MouseWalk.touch() else SIZE\n\tcustom_minimum_size = Vector2(_map_size, _map_size)")


def apply(project: Path):
    ui = project / "scripts/ui"
    if not (ui / "einherjar_hall.gd").is_file():
        return
    for name, transform in (("menus", patch_menus), ("ro_basic_window", patch_hud),
                            ("hud", patch_battle_panels), ("ro_minimap", patch_minimap)):
        path = ui / f"{name}.gd"
        path.write_text(transform(path.read_text(encoding="utf8")), encoding="utf8", newline="\n")
    hall = ui / "einherjar_hall.gd"
    if hall.exists():
        text = hall.read_text(encoding="utf8")
        if "svv_compact_mobile_text" not in text:
            text = once(text, "hall.touch = m.touch_ui()", 'hall.touch = m.touch_ui()\n\thall.set_meta("svv_compact_mobile_text", true)')
            hall.write_text(text, encoding="utf8", newline="\n")
