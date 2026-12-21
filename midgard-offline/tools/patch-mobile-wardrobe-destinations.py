"""Fit the wardrobe, profile and destination picker on touch landscape."""
from pathlib import Path


def edit(source, name, changes):
    start = source.index("func " + name + "(")
    end = source.find("\nfunc ", start + 1)
    if end < 0:
        end = len(source)
    part = source[start:end]
    for before, after in changes:
        if part.count(before) != 1:
            raise ValueError(f"{name}: mobile layout anchor changed: {before.strip()}")
        part = part.replace(before, after, 1)
    return source[:start] + part + source[end:]


def wardrobe(source):
    if "func _svv_closet_show" in source:
        return source
    tabs = ("effects", "outfits", "auras", "name", "ropa", "titles")
    functions = ("_show_title_effects", "_show_outfits", "_show_auras", "_show_name_look", "show_wardrobe", "show_titles")
    modern = 'func _show_entrances(' in source
    if modern:
        tabs += ("entries",)
        functions += ("_show_entrances",)
    for tab, function in zip(tabs, functions):
        close = "_float_show(w, null if touch" + ("" if tab in ("ropa", "titles") else "_ui()") + " else close_b)"
        footer = {"effects": "row2", "titles": "row"}.get(tab, "bottom")
        source = edit(source, function, [
            (f'_closet_tabs(body, "{tab}", w)', f'body = _closet_tabs(body, "{tab}", w)'),
            (close, f'_svv_closet_show(w, {footer}, close_b)'),
        ])
    change = {
        "_show_title_effects": [('var width: = 700.0','var width := 0.0 if touch_ui() else 700.0'), ('Vector2(width, 360)','Vector2(width, 0.0 if touch_ui() else 360.0)')],
        "_show_outfits": [('note.custom_minimum_size.x = 560','note.custom_minimum_size.x = 0 if touch_ui() else 560'), ('grid.columns = 5','grid.columns = clampi(floori((_svv_closet_width() - 24.0) / 140.0), 2, 5) if touch_ui() else 5')],
        "_show_name_look": [('how.custom_minimum_size.x = 700','how.custom_minimum_size.x = 0 if touch_ui() else 700')],
        "show_titles": [('var width: = 700.0','var width := 0.0 if touch_ui() else 700.0'),('Vector2(width, 340)','Vector2(width, 0.0 if touch else 340.0)')],
        "_show_auras": [
            ('_rlv_stage(class_id)', '_rlv_stage(class_id, touch_ui())'),
            ('var row: = HBoxContainer.new()', 'var row: BoxContainer = HBoxContainer.new()'),
            ('scroll.custom_minimum_size = Vector2(420, 420)','scroll.custom_minimum_size = Vector2(0, 190) if touch_ui() else Vector2(420, 420)'),
            ('auras.columns = 4','auras.columns = clampi(floori((_svv_closet_width() - 210.0) / 108.0), 2, 4) if touch_ui() else 4'),
            ('looks.columns = 4','looks.columns = auras.columns'),
            ('scroll.add_child(list)', 'if touch_ui():\n\t\trow.remove_child(scroll)\n\t\tscroll.queue_free()\n\t\trow.add_child(list)\n\telse:\n\t\tscroll.add_child(list)'),
            ('scroll.mouse_exited.connect', '(list if touch_ui() else scroll).mouse_exited.connect'),
        ],
        "show_wardrobe": [
            ('Vector2(view.x - 36.0 if touch else WARDROBE_SIZE.x - WARDROBE_LEFT - 12.0,','Vector2(0.0 if touch else WARDROBE_SIZE.x - WARDROBE_LEFT - 12.0,'),
            ('note.custom_minimum_size.x = view.x - 40.0','note.custom_minimum_size.x = 180.0'),
            ('var crow: Control = HFlowContainer.new() if touch else HBoxContainer.new()', '''var filters := VBoxContainer.new()
	filters.name = "WardrobeTouchFilters"
	if touch:
		var filter_toggle := _ro_button("Bộ lọc" if TranslationServer.get_locale().begins_with("vi") else tr("Filtros"), func():
			filters.visible = not filters.visible)
		filter_toggle.custom_minimum_size.y = 26
		filter_toggle.add_theme_font_size_override("font_size", 14)
		filter_toggle.set_meta("svv_mobile_text_scaled", true)
		filter_toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		top.add_child(filter_toggle)
		# Keep the touch toggle at the leading edge of the right column,
		# even when translated header labels grow or the viewport narrows.
		top.move_child(filter_toggle, 0)
		right.add_child(filters)
		filters.hide()
	else:
		filters.queue_free()
	var crow: Control = HFlowContainer.new() if touch else HBoxContainer.new()'''),
            ('top.add_child(_filter_chip(tr("Solo los que tengo"), _wr_mine, true, func():', 'top.add_child(_filter_chip("Đã có" if touch and TranslationServer.get_locale().begins_with("vi") else tr("Solo los que tengo"), _wr_mine, true, func():'),
            ('right.add_child(crow)', '(filters if touch else right).add_child(crow)'),
            ('right.add_child(srow)', '(filters if touch else right).add_child(srow)'),
            ('right.add_child(rrow)', '(filters if touch else right).add_child(rrow)'),
            ("var hero_row: = HBoxContainer.new()\n\t\thero_row.add_theme_constant_override(\"separation\", 10)\n\t\thero_row.alignment = BoxContainer.ALIGNMENT_CENTER\n\t\trow.add_child(hero_row)\n\t\thero_row.add_child(preview)\n\t\tvar side: = VBoxContainer.new()\n\t\tside.add_theme_constant_override(\"separation\", 6)\n\t\tside.size_flags_vertical = Control.SIZE_SHRINK_CENTER\n\t\thero_row.add_child(side)\n\t\tside.add_child(mine)\n\t\tside.add_child(seen)", '''var left := VBoxContainer.new()
		left.name = "WardrobeCharacterPreview"
		left.custom_minimum_size.x = 167.0
		left.add_theme_constant_override("separation", 3)
		row.add_child(left)
		left.add_child(preview)
		var options_scroll := ScrollContainer.new()
		options_scroll.name = "WardrobeTouchLeftOptions"
		options_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		options_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		options_scroll.custom_minimum_size.y = 64.0
		left.add_child(options_scroll)
		var options := VBoxContainer.new()
		options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		options_scroll.add_child(options)
		options.add_child(mine)
		options.add_child(seen)'''),
            ('var row: BoxContainer = VBoxContainer.new() if touch else HBoxContainer.new()', 'var row := HBoxContainer.new()'),
            ('Vector2(minf(170.0, view.x * 0.3), 170.0)', 'Vector2(142.0, clampf(view.y * 0.30, 110.0, 150.0))'),
            ('preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER', 'preview.svv_wardrobe_compact = touch\n\tpreview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER'),

        ],
    }
    change["_rlv_stage"] = [
        ('_rlv_stage(class_id: String)', '_rlv_stage(class_id: String, compact := false)'),
        ('picture.custom_minimum_size = Vector2(300, 280)', 'picture.custom_minimum_size = Vector2(132, 112) if compact else Vector2(300, 280)'),
        ('var row: = HBoxContainer.new()', 'var row: Container = GridContainer.new() if compact else HBoxContainer.new()'),
        ('row.alignment = BoxContainer.ALIGNMENT_CENTER', 'if compact:\n\t\t(row as GridContainer).columns = 2\n\telse:\n\t\t(row as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER'),
    ]
    change["_wardrobe_look_box"] = [
        ('nl.custom_minimum_size.x = 66', 'nl.custom_minimum_size.x = 30 if touch else 66'),
        ('edit.custom_minimum_size.x = 90', 'edit.custom_minimum_size.x = 56 if touch else 90'),
        ('200.0 if touch else WARDROBE_LEFT', '0.0 if touch else WARDROBE_LEFT'),
    ]
    change["_wardrobe_step"] = [
        ('l.custom_minimum_size.x = 66', 'l.custom_minimum_size.x = 60 if touch else 66'),
        ('value.custom_minimum_size.x = 40', 'value.custom_minimum_size.x = 20 if touch else 40'),
    ]
    change["_wardrobe_seen_as"] = [
        ('nl.custom_minimum_size.x = 140', 'nl.custom_minimum_size.x = 96 if touch_ui() else 140'),
    ]
    change["_wr_arrow"] = [
        ('Vector2(40, 34) if touch_ui()', 'Vector2(25, 25) if touch_ui()'),
    ]
    for function, rules in change.items():
        source = edit(source, function, rules)
    source = edit(source, "_closet_tabs", [
        ('w: Dictionary) -> void', 'w: Dictionary) -> VBoxContainer'),
        ('body.custom_minimum_size = Vector2(maxf(240.0, view.x - 28.0 - rail_room), 0.0) if touch_ui() else CLOSET_SIZE' if modern else 'var view: = get_viewport().get_visible_rect().size\n\tbody.custom_minimum_size = Vector2(maxf(240.0, view.x - 28.0), 0.0) if touch_ui() else CLOSET_SIZE',
         'var mobile := touch_ui()\n\tbody.custom_minimum_size = Vector2.ZERO if mobile else CLOSET_SIZE'),
        ('var b: = _ro_button(tr(str(t[1])),', 'var label := tr(str(t[1]))\n\t\tif mobile and TranslationServer.get_locale().begins_with("vi"):\n\t\t\tlabel = {"ropa":"Phụ kiện", "outfits":"Bộ đồ", "entries":"Ra mắt"}.get(id, label)\n\t\tvar b: = _ro_button(label,'),
        ('b.custom_minimum_size = Vector2(maxf(54.0, (view.x - 52.0 - rail_room) / float(CLOSET_TABS.size())), 40 if touch_ui() else 30) if touch_ui() else Vector2(minf(110.0, (CLOSET_SIZE.x - 4.0 * (CLOSET_TABS.size() - 1)) / float(CLOSET_TABS.size())), 30)' if modern else 'b.custom_minimum_size = Vector2(maxf(54.0, (view.x - 52.0) / float(CLOSET_TABS.size())), 40 if touch_ui() else 30) if touch_ui() else Vector2(110, 30)',
         'b.custom_minimum_size = Vector2(0, 30) if mobile else Vector2(110, 30)\n\t\tif mobile:\n\t\t\tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL\n\t\t\tb.add_theme_font_size_override("font_size", 14)\n\t\t\tb.set_meta("svv_mobile_text_scaled", true)'),
        ('c.remove_meta("overlay")', '''c.remove_meta("overlay")
	if not mobile:
		return body
	w.root.set_meta("svv_mobile_closet", true)
	w.root.set_meta("svv_closet_close", _closet_close.bind(w))
	w.root.set_meta("svv_compact_mobile_text", true)
	(body.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	w.root.name = "WardrobeTouchWindow"
	var scroll := ScrollContainer.new()
	scroll.name = "WardrobeTouchScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	w["touch_scroll"] = scroll
	return content'''),
    ])
    source = edit(source, "_float_window", [
        ('{"root": root, "body": win.body, "shut": shut}', '{"root": root, "body": win.body, "shut": shut, "shade": shade}'),
    ])
    anchor = "\nfunc _closet_close("
    source = source.replace(anchor, '''

func _svv_closet_width() -> float:
	return get_viewport().get_visible_rect().size.x - 24.0

func _svv_closet_show(w: Dictionary, footer: Control, close: Button) -> void:
	if not w.has("touch_scroll"):
		_float_show(w, close)
		return
	footer.reparent(w.body, false)
	footer.size_flags_vertical = Control.SIZE_FILL
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var outer: ScrollContainer = w["touch_scroll"]
	var content := outer.get_child(0) as VBoxContainer
	(w.body as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Expand the real nested collection/list, not just the modal frame.
	# Keep the left character options independently scrollable.
	for node in content.find_children("*", "ScrollContainer", true, false):
		var list_scroll := node as ScrollContainer
		if list_scroll.name == "WardrobeTouchLeftOptions":
			continue
		if not list_scroll.visible:
			continue
		list_scroll.name = "WardrobePrimaryList"
		list_scroll.custom_minimum_size.y = 80.0
		list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var parent: Node = list_scroll.get_parent()
		while parent != outer and parent is Control:
			(parent as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
			if parent is VBoxContainer:
				(parent as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			parent = parent.get_parent()
	close.custom_minimum_size = Vector2(75, 30)
	close.add_theme_font_size_override("font_size", 14)
	close.set_meta("svv_mobile_text_scaled", true)
	var root: Control = w.root
	var background := w.body.get_parent() as PanelContainer
	var frame := background.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	frame.bg_color.a = 1.0
	background.add_theme_stylebox_override("panel", frame)
	w.shade.z_index = 34
	root.z_index = 35
	_root.add_child(root)
	var fit := func():
		var view := get_viewport().get_visible_rect().size
		root.position = Vector2(12, 8)
		root.size = Vector2(_svv_closet_width(), view.y - 16)
	fit.call()
	var viewport := get_viewport()
	viewport.size_changed.connect(fit)
	root.tree_exiting.connect(func():
		if is_instance_valid(viewport) and viewport.size_changed.is_connected(fit):
			viewport.size_changed.disconnect(fit))
	for node in root.find_children("*", "Label", true, false):
		var label := node as Label
		label.add_theme_font_size_override("font_size", clampi(label.get_theme_font_size("font_size"), 13, 16))
		label.set_meta("svv_mobile_text_scaled", true)
		if label.text.length() > 32 and label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			# A wrapping label in a row needs an assigned width; otherwise
			# the saved-look hint collapses to a single character per line.
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.grab_focus.call_deferred()
''' + anchor, 1)
    return source


def menus(source):
    source = wardrobe(source)
    if 'name = "ProfileTouchBody"' in source:
        return source
    source = edit(source, "_rail_wanted", [
        ("if world == null:", '''if touch_ui() and (_mode in ["char_make", "wardrobe"] or _root.find_child("WardrobeTouchWindow", false, false) != null):
		return false
	if world == null:'''),
    ])
    return edit(source, "show_char_make", [
        ("center.offset_top = 62.0", "center.offset_top = 4.0"),
        ("var body := VBoxContainer.new()\n\tcenter.add_child(body)", 'var body := VBoxContainer.new()\n\tbody.name = "ProfileTouchBody"\n\tbody.set_meta("svv_compact_mobile_text", true)\n\tcenter.add_child(body)'),
        ("minf(438.0, view.x - 20.0), maxf(88.0, view.y - 131.0)", "view.x - 24.0, maxf(88.0, view.y - 64.0)"),
        ("scroll.add_child(win)\n\tfor spec in [", '''scroll.add_child(win)
	win.hide()
	scroll.add_child(win.svv_touch_appearance())
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var stats := ScrollContainer.new()
	stats.name = "ProfileAttributesTouch"
	stats.custom_minimum_size = scroll.custom_minimum_size
	stats.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(stats)
	var stats_panel := PanelContainer.new()
	stats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_panel.add_theme_stylebox_override("panel", UiKit.panel_box(UiStyles.HUD_BODY_BG, UiStyles.HUD_RIM, 8, 2))
	stats.add_child(stats_panel)
	stats_panel.add_child(win.svv_touch_stats())
	stats.hide()
	for spec in ['''),
        ("[tr(\"Aspecto\"), func(): scroll.scroll_horizontal = 0],", '''[tr("Aspecto"), func():
			stats.hide()
			scroll.show()],'''),
        ("[tr(\"Atributos\"), func(): scroll.scroll_horizontal = int(RoCharMake.SIZE.x)],", '''[tr("Atributos"), func():
			win.svv_refresh_touch_stats()
			scroll.hide()
			stats.show()],'''),
    ])


def destinations(source):
    if "DestinationTouchPanel" in source:
        return source
    source = source.replace("var _map_holder: Control", "var _map_holder: Control\nvar _svv_map_open := false\nvar _svv_destination_resize_pending := false", 1)
    source = edit(source, "_ready", [
        ("_build()\n\tgrab_focus", '''_build()
	if MouseWalk.touch():
		resized.connect(_svv_destination_resized)
	grab_focus'''),
    ])
    source = edit(source, "_build", [
        ("var view: = get_viewport_rect().size", '''var view: = get_viewport_rect().size
	var mobile := MouseWalk.touch()'''),
        ("var outer_margin: = 28.0","var outer_margin := 16.0 if mobile else 28.0"),
        ("row.add_child(map_panel)",'''row.add_child(map_panel)
	map_panel.visible = not mobile or _svv_map_open'''),
        ("_map_holder = Control.new()",'''if mobile:
		_scale = minf((view.x - 24.0) / MAP_SIZE.x, (view.y - 65.0) / MAP_SIZE.y)
	_map_holder = Control.new()'''),
        ("side_panel.custom_minimum_size = Vector2(side_w, MAP_SIZE.y * _scale)",'''side_panel.custom_minimum_size = Vector2(side_w, MAP_SIZE.y * _scale)
	if mobile:
		side_panel.name = "DestinationTouchPanel"
		side_panel.set_meta("svv_compact_mobile_text", true)
		side_panel.custom_minimum_size = Vector2(view.x - 24.0, view.y - 16.0)
		side_panel.visible = not _svv_map_open'''),
        ("side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL",'''if mobile:
		side_scroll.name = "DestinationTouchScroll"
		side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		side_scroll.custom_minimum_size.y = 0.0
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL'''),
        ("_fill_side()\n\n\tvar row_size",'''_fill_side()
	if mobile:
		if _svv_map_open:
			var back_to_list := UiKit.button(tr("Volver"))
			back_to_list.custom_minimum_size = Vector2(104, 42)
			back_to_list.position = Vector2(12, 8)
			back_to_list.pressed.connect(_svv_toggle_map)
			add_child(back_to_list)
			row.position = Vector2(floorf((view.x - map_panel.get_combined_minimum_size().x) * 0.5), 51)
		else:
			row.position = Vector2(12, 8)
		return

	var row_size'''),
    ])
    source = edit(source, "_select_region", [
        ("if rid == region:", "if rid == region and not _svv_map_open:"),
        ("\t_build()", "\t_svv_map_open = false\n\t_build()"),
    ])
    for function in ("_fill_side", "_fill_tower_side"):
        source = edit(source, function, [
            ("head.add_child(t)", '''head.add_child(t)
	if MouseWalk.touch():
		var regions := UiKit.button("Bản đồ thế giới" if TranslationServer.get_locale().begins_with("vi") else tr("Mapa"))
		regions.custom_minimum_size = Vector2(106, 31)
		regions.pressed.connect(_svv_toggle_map)
		head.add_child(regions)'''),
        ])
    source = edit(source, "_fill_side", [
        ("footer.add_child(go)", '''footer.add_child(go)
	if MouseWalk.touch():
		for control in footer.get_children():
			if control is Button:
				control.custom_minimum_size.y = 42
		x2.add_theme_font_size_override("font_size", 15)
		go.custom_minimum_size.x = 96
		go.add_theme_font_size_override("font_size", 16)'''),
    ])
    source = edit(source, "_danger_box", [
        ("row.add_child(steps)", "row.add_child(steps)\n\tsteps.visible = not MouseWalk.touch()"),
        ("var pair: = HBoxContainer.new()", "var pair: BoxContainer = VBoxContainer.new() if MouseWalk.touch() else HBoxContainer.new()"),
    ])
    source = edit(source, "_map_card", [
        ("Vector2(0, 62)", "Vector2(0, 62)"),
        ('col.add_child(UiKit.label(tr(str(st.name)), 15, UiKit.TEXT, true))', 'col.clip_contents = MouseWalk.touch()\n\tcol.add_child(UiKit.label(tr(str(st.name)), 15, UiKit.TEXT, true))'),
        ('col.add_child(UiKit.label(tr("MVP: %s") % tr(str(GameData.MONSTERS[str(st.mvp)].name)), 11, UiKit.MUTED))', '''var mvp_label := UiKit.label(tr("MVP: %s") % tr(str(GameData.MONSTERS[str(st.mvp)].name)), 11, UiKit.MUTED)
	if MouseWalk.touch():
		mvp_label.name = "DestinationMvp"
		mvp_label.custom_minimum_size.x = 116
		mvp_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mvp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		mvp_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mvp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mvp_label)
	else:
		col.add_child(mvp_label)'''),
        ('var tags: = VBoxContainer.new()', '''if MouseWalk.touch():
		for label in col.get_children():
			if label is Label and label.text.contains("♪"):
				if label.has_meta("svv_friend_count"):
					label.text = str(label.get_meta("svv_friend_count"))
				else:
					label.hide()
	var tags: = VBoxContainer.new()'''),
        ('if uniq != "":', 'if uniq != "" and not MouseWalk.touch():'),
        ('if not npc.is_empty():', 'if not npc.is_empty() and not MouseWalk.touch():'),

    ])
    return source + '''

func _svv_toggle_map() -> void:
	_svv_map_open = not _svv_map_open
	_build()

func _svv_destination_resized() -> void:
	if _svv_destination_resize_pending:
		return
	_svv_destination_resize_pending = true
	_svv_rebuild_destination.call_deferred()

func _svv_rebuild_destination() -> void:
	_svv_destination_resize_pending = false
	if is_inside_tree():
		_build()
'''


def profile(source):
    if "func svv_touch_stats" in source:
        return source
    source = edit(source, "_refresh", [("queue_redraw()", "queue_redraw()\n\t_svv_touch_update_appearance()")])
    return source + '''

var _svv_stats_values: Dictionary = {}
var _svv_stats_balance: Label
var _svv_stats_reset: Button
var _svv_stats_minus: Dictionary = {}
var _svv_stats_plus: Dictionary = {}

func svv_touch_stats() -> Control:
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	_svv_stats_balance = UiKit.label("", 14, UiStyles.HUD_TITLE_TEXT, true)
	content.add_child(_svv_stats_balance)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	for stat in TABLE_STATS:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(row)
		var label := UiKit.label(stat.to_upper(), 13, UiStyles.HUD_TITLE_TEXT, true)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(label)
		var minus := UiKit.button("−")
		var plus := UiKit.button("+")
		var value := UiKit.label("0", 13, UiStyles.HUD_TITLE_TEXT, true)
		value.custom_minimum_size.x = 30
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for button in [minus, plus]:
			button.custom_minimum_size = Vector2(37, 33)
		minus.pressed.connect(_svv_touch_change_stat.bind(stat, -1))
		plus.pressed.connect(_svv_touch_change_stat.bind(stat, 1))
		row.add_child(minus)
		row.add_child(value)
		row.add_child(plus)
		_svv_stats_values[stat] = value
		_svv_stats_minus[stat] = minus
		_svv_stats_plus[stat] = plus
	var reset := UiKit.button("Đặt lại" if TranslationServer.get_locale().begins_with("vi") else tr("Reiniciar"))
	reset.custom_minimum_size.y = 35
	reset.pressed.connect(func():
		_reset_points()
		svv_refresh_touch_stats())
	content.add_child(reset)
	_svv_stats_reset = reset
	svv_refresh_touch_stats()
	return content

func _svv_touch_change_stat(stat: String, delta: int) -> void:
	_place(stat, delta)
	svv_refresh_touch_stats()

func svv_refresh_touch_stats() -> void:
	if not is_instance_valid(_svv_stats_balance):
		return
	var count := _points_left()
	_svv_stats_reset.disabled = _reset_button.disabled
	var prefix := "Điểm chưa dùng" if TranslationServer.get_locale().begins_with("vi") else tr("Puntos")
	_svv_stats_balance.text = "%s  %d" % [prefix, count]
	for stat in TABLE_STATS:
		var pending := int(_pending.get(stat, 0))
		var added := int(_perm.get(stat, 0)) + pending
		_svv_stats_values[stat].text = str(added)
		_svv_stats_minus[stat].disabled = pending <= 0
		_svv_stats_plus[stat].disabled = count <= 0 or added >= Save.perm_stat_max(class_id)

var _svv_appearance_values: Dictionary = {}
var _svv_appearance_preview: VBoxContainer

func svv_touch_appearance() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiKit.panel_box(UiStyles.HUD_BODY_BG, UiStyles.HUD_RIM, 8, 2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	_svv_appearance_preview = load("res://scripts/ui/look_preview.gd").new()
	_svv_appearance_preview.stage_size = Vector2(110, 175)
	_svv_appearance_preview.show_controls = false
	row.add_child(_svv_appearance_preview)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fields)
	_name_edit.reparent(fields, false)
	_name_edit.custom_minimum_size.y = 38
	_name_edit.add_theme_font_size_override("font_size", 14)
	for state in ["normal", "focus", "read_only"]:
		_name_edit.add_theme_stylebox_override(state, UiStyles.button_box(state))
	for spec in [["job", tr("Oficio")], ["hair", tr("Peinado")], ["hair_color", tr("Color pelo")],
			["cloth", tr("Ropa")], ["gender", tr("Género")], ["cart", tr("Carro")]]:
		var key: String = spec[0]
		if key == "cart" and not _values.has("cart"):
			continue
		var controls := HBoxContainer.new()
		fields.add_child(controls)
		var caption := UiKit.label(spec[1], 14, UiStyles.HUD_TITLE_TEXT, true)
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		controls.add_child(caption)
		var value := UiKit.label("", 12, UiStyles.HUD_TITLE_TEXT)
		value.custom_minimum_size.x = 88
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_svv_appearance_values[key] = value
		for direction in [-1, 1]:
			var arrow := UiKit.button("‹" if direction < 0 else "›")
			arrow.custom_minimum_size = Vector2(36, 30)
			arrow.pressed.connect(_svv_appearance_step.bind(key, direction))
			controls.add_child(arrow)
			if direction < 0:
				controls.add_child(value)
	var random := UiKit.button(tr("Al azar"))
	random.custom_minimum_size.y = 40
	random.pressed.connect(_randomize)
	fields.add_child(random)
	_svv_touch_update_appearance()
	return panel

func _svv_appearance_step(key: String, direction: int) -> void:
	if key == "job":
		_job = posmod(_job + direction, _jobs.size())
		_refresh()
	else:
		_step(key, direction)

func _svv_touch_update_appearance() -> void:
	if not is_instance_valid(_svv_appearance_preview):
		return
	var job: Dictionary = _jobs[_job]
	_svv_appearance_preview.call("setup", job.body, job.weapon, look, "", [])
	_svv_appearance_preview.queue_redraw()
	for key in _svv_appearance_values:
		var text := str(look.get(key, ""))
		if key == "job":
			text = _job_name(job)
		elif key == "gender":
			text = tr("Mujer") if look.gender == "f" else tr("Hombre")
		_svv_appearance_values[key].text = text

'''



def look_preview(source):
    if "var svv_wardrobe_compact" in source:
        return source
    source = source.replace("var show_controls: = true", "var show_controls: = true\nvar svv_wardrobe_compact := false", 1)
    return edit(source, "_build_controls", [
        ("left.custom_minimum_size = Vector2(40, 28)", "left.custom_minimum_size = Vector2(27, 26) if svv_wardrobe_compact else Vector2(40, 28)"),
        ("right.custom_minimum_size = Vector2(40, 28)", "right.custom_minimum_size = Vector2(27, 26) if svv_wardrobe_compact else Vector2(40, 28)"),
        ("turn.add_child(hint)", '''if svv_wardrobe_compact:
		hint.free()
		var poses := OptionButton.new()
		poses.custom_minimum_size = Vector2(70, 26)
		poses.add_theme_font_size_override("font_size", 13)
		for i in POSES.size():
			if not _outfit or _outfit_pose(str(POSES[i][0])):
				poses.add_item(tr(str(POSES[i][0])), i)
		var at := poses.get_item_index(pose)
		poses.select(maxi(0, at))
		poses.item_selected.connect(func(index: int):
			pose = poses.get_item_id(index)
			_frame = 0
			_t = 0.0
			_show())
		turn.add_child(poses)
	else:
		turn.add_child(hint)'''),
        ("turn.add_child(right)\n\tvar grid:", "turn.add_child(right)\n\tif svv_wardrobe_compact:\n\t\treturn\n\tvar grid:"),
    ])


def apply(project):
    for filename, transform in (("menus.gd", menus), ("world_select.gd", destinations), ("ro_char_make.gd", profile), ("look_preview.gd", look_preview)):
        path = Path(project) / "scripts/ui" / filename
        path.write_text(transform(path.read_text(encoding="utf-8")), encoding="utf-8")
