"""Keep existing native skill choices and card details readable on small displays."""
from pathlib import Path


def edit(text, name, changes):
    first = text.index("func " + name + "(")
    last = text.index("\nfunc ", first + 1)
    block = text[first:last]
    for old, new in changes:
        if block.count(old) != 1:
            raise ValueError(f"{name}: mobile UI anchor changed: {old.strip()}")
        block = block.replace(old, new, 1)
    return text[:first] + block + text[last:]


def transform(text):
    if "func _svv_mobile_picker_scroll(" in text:
        return text
    helper = '''func _svv_mobile_picker_scroll(body: Control, control_name: String, reserve: float) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = control_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = control_name == "CardDetailsScroll"
	body.add_child(scroll)
	var viewport := get_viewport()
	var fit := func():
		var area := viewport.get_visible_rect().size
		scroll.custom_minimum_size = Vector2(clampf(area.x - 58.0, 252.0, 680.0 if control_name == "CardDetailsScroll" else 1050.0), maxf(80.0, area.y - reserve))
	fit.call()
	viewport.size_changed.connect(fit)
	scroll.tree_exiting.connect(func(): viewport.size_changed.disconnect(fit))
	return scroll

func _svv_keep_pick_visible(card: Control, scroll: ScrollContainer) -> void:
	if not is_instance_valid(card) or not is_instance_valid(scroll):
		return
	var top := card.get_global_rect().position.y
	var clip := scroll.get_global_rect()
	if top < clip.position.y or top >= clip.end.y - 44.0:
		scroll.scroll_vertical += roundi((top - clip.position.y) / maxf(0.01, scroll.get_global_transform().get_scale().y))


'''
    text = edit(text, "show_level_up", (
        ('var row: = HBoxContainer.new()\n\trow.alignment = BoxContainer.ALIGNMENT_CENTER\n\trow.add_theme_constant_override("separation", 16)\n\tcol.add_child(row)',
         '''var mobile := touch_ui()
	var row: Control
	var holder := col
	var scroll: ScrollContainer
	if mobile:
		scroll = _svv_mobile_picker_scroll(col, "LevelChoiceScroll", 82.0)
		holder = VBoxContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(holder)
		var grid := GridContainer.new()
		grid.columns = clampi(choices.size(), 1, 3)
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		row = grid
	else:
		var strip := HBoxContainer.new()
		strip.alignment = BoxContainer.ALIGNMENT_CENTER
		strip.add_theme_constant_override("separation", 16)
		row = strip
	holder.add_child(row)'''),
        ('_cards.clear()\n', '''if mobile:
		card_w = floorf((minf(1050.0, _view_width() - 58.0) - 38.0) / float((row as GridContainer).columns))
	_cards.clear()
'''),
        ('var tallest: = 300.0', 'var tallest: = 0.0 if mobile else 300.0'),
        ('row.add_child(card)\n\t\t_cards.append(card)', '''row.add_child(card)
		if mobile:
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.focus_entered.connect(func(): _svv_keep_pick_visible.call_deferred(card, scroll))
		_cards.append(card)'''),
        ('card.position.y += 36.0','if not mobile:\n\t\t\t\tcard.position.y += 36.0'),
        ('-36.0, 0.24).as_relative()', '0.0 if mobile else -36.0, 0.24).as_relative()'),
        ('var tools: = HBoxContainer.new()\n\ttools.custom_minimum_size.y = 46\n\ttools.alignment = BoxContainer.ALIGNMENT_CENTER\n\ttools.add_theme_constant_override("separation", 16)\n\tcol.add_child(tools)', '''var tools: Control
	if mobile:
		var wrap := HFlowContainer.new()
		wrap.add_theme_constant_override("h_separation", 8)
		wrap.add_theme_constant_override("v_separation", 6)
		tools = wrap
	else:
		var strip := HBoxContainer.new()
		strip.alignment = BoxContainer.ALIGNMENT_CENTER
		strip.add_theme_constant_override("separation", 16)
		tools = strip
	tools.custom_minimum_size.y = 46
	holder.add_child(tools)'''),
        ('Vector2(17, 17)', 'Vector2(44, 44) if mobile else Vector2(17, 17)'),
    ))
    text = edit(text, "_choice_card", (
        ('var card: = _card_button(width, 300.0, accent)', 'var card: = _card_button(width, 180.0 if touch_ui() else 300.0, accent)'),
        ('_fit_title(title, width - 30.0, 21, 14)', '''if touch_ui():
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.add_theme_font_size_override("font_size", 14)
	else:
		_fit_title(title, width - 30.0, 21, 14)'''),
    ))
    text = edit(text, "show_start_skill", (
        ('var room: = _view_width() - 120.0', '''var mobile := touch_ui()
	if mobile and col.get_child_count() > 0 and col.get_child(0) is Label:
		var subtitle_label := col.get_child(0) as Label
		subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var room: = _view_width() - 120.0'''),
        ('if crowded:\n', '''if mobile:
		card_w = floorf((minf(1050.0, _view_width() - 58.0) - 44.0) / 3.0)
		scroll = _svv_mobile_picker_scroll(col, "StartingSkillScroll", 152.0 if cancel.is_valid() else 106.0)
		holder = VBoxContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(holder)
	elif crowded:
'''),
        ('compact, last, crowded)', 'compact or mobile, last, crowded and not mobile)'),
        ('var pw: = card_w if crowded else', 'var pw: = card_w if crowded or mobile else'),
        ('last, crowded or rows > 1 or options.size() > 4)', 'last, not mobile and (crowded or rows > 1 or options.size() > 4))'),
        ('if scroll != null:', '''if mobile:
		for card in _cards:
			card.focus_entered.connect(func(): _svv_keep_pick_visible.call_deferred(card, scroll))
	if scroll != null and not mobile:'''),

        ('out.size_flags_horizontal = Control.SIZE_SHRINK_CENTER','if mobile:\n\t\t\tout.custom_minimum_size.y = 44\n\t\tout.size_flags_horizontal = Control.SIZE_SHRINK_CENTER'),
    ))
    text = edit(text, "_start_row", (
        ('var per_line: = ceili(ids.size() / float(ceili(ids.size() / float(fits))))',
         'var per_line: = 3 if touch_ui() else ceili(ids.size() / float(ceili(ids.size() / float(fits))))'),
    ))
    text = edit(text, "_start_card", (
        ('if last:\n\t\t\ttop.mouse_filter', 'if last and touch_ui():\n\t\t\tcol.add_child(top)\n\t\telif last:\n\t\t\ttop.mouse_filter'),
    ))
    text = edit(text, "show_album", (
        ('var body: = _ro_screen(tr("Álbum"), width)', '''var mobile_cards := touch_ui() and _album_tab == "cards"
	if mobile_cards:
		width = clampf(view.x - 36.0, 330.0, 720.0)
	var body: = _ro_screen(tr("Álbum"), width)'''),
        ('for t in [["cards",', 'var sections := [["cards",'),
        ('["hist", tr("Historial  %d") % Save.history().size()]]:', '''["hist", tr("Historial  %d") % Save.history().size()]]
	if mobile_cards:
		var select := _album_select(sections.map(func(section): return section[1]), 0, func(i: int):
			_album_tab = sections[i][0]
			_album_scroll = 0
			show_album())
		select.custom_minimum_size.y = 42
		tabs.add_child(select)
	for t in ([] if mobile_cards else sections):'''),
    ))
    text = edit(text, "_album_cards", (
        ('var cell_w: = 104.0', '''if touch_ui():
		var tools := _ro_button(tr("Card filters and sets"), func(): pass)
		tools.toggle_mode = true
		tools.custom_minimum_size.y = 40
		body.add_child(tools)
		body.move_child(tools, bar.get_index())
		var settings := VBoxContainer.new()
		body.add_child(settings)
		body.move_child(settings, tools.get_index() + 1)
		for control in [bar, filters, picks]:
			var lane := ScrollContainer.new()
			lane.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			lane.custom_minimum_size.y = 42
			settings.add_child(lane)
			control.reparent(lane, false)
		settings.hide()
		tools.toggled.connect(func(on: bool):
			settings.visible = on
			_layout_ro_window.call_deferred())
	var cell_w: = 104.0'''),
        ('var cols: = maxi(4, int((width - 30.0) / (cell_w + 6.0)))',
         'var cols: = maxi(3 if touch_ui() else 4, int((width - 30.0) / (cell_w + 6.0)))'),
        ('maxf(220.0, view.y / k - 300.0)',
         'maxf(88.0, view.y - 167.0) if touch_ui() else maxf(220.0, view.y / k - 300.0)'),
    ))
    text = edit(text, "show_card_view", (
        ('win.body.add_child(row)', '''var mobile := touch_ui()
	if mobile:
		var scroll := _svv_mobile_picker_scroll(win.body, "CardDetailsScroll", 106.0)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(row)
	else:
		win.body.add_child(row)'''),
        ('Vector2(138, 185)', 'Vector2(96, 128) if mobile else Vector2(138, 185)'),
        ('info.custom_minimum_size.x = 236', '''info.custom_minimum_size.x = 0 if mobile else 236
	if mobile:
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL'''),
        ('info.add_child(_ro_text(tr(card.name), 14, Color.BLACK, true))', '''var name_label := _ro_text(tr(card.name), 14, Color.BLACK, true)
	if mobile:
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_label)'''),
        ('desc.custom_minimum_size.x = 222', 'desc.custom_minimum_size.x = 0 if mobile else 222'),
        ('close_b.grab_focus.call_deferred()', '''if mobile:
		close_b.custom_minimum_size = Vector2(92, 44)
		var root: Control = win.root
		var center := func():
			var view := get_viewport().get_visible_rect().size
			root.scale = Vector2.ONE
			root.reset_size()
			root.position = ((view - root.size) * 0.5).floor()
		root.resized.connect(func(): center.call_deferred())
		get_viewport().size_changed.connect(center)
		root.tree_exiting.connect(func(): get_viewport().size_changed.disconnect(center))
		center.call_deferred()
	close_b.grab_focus.call_deferred()'''),
    ))
    text = edit(text, "_album_cell", (
        ('frame.set_meta("hover_fn", func(): return _card_hover(id,', 'if not touch_ui():\n\t\t\tframe.set_meta("hover_fn", func(): return _card_hover(id,'),
        ('\t\tvar toggle: = _album_pill', '''		if touch_ui():
			var details := _ro_button(tr("View card"), func(): show_card_view(id))
			details.custom_minimum_size.y = 44
			cell.add_child(details)
			cell.move_child(details, 0)
		var toggle: = _album_pill'''),
        ('toggle.tooltip_text = tr("Quitar") if is_on else ""', 'if touch_ui():\n\t\t\ttoggle.custom_minimum_size.y = 44\n\t\ttoggle.tooltip_text = tr("Quitar") if is_on else ""'),
    ))
    return text.replace("func show_level_up(", helper + "func show_level_up(", 1)


def apply(project: Path):
    path = project / "scripts/ui/menus.gd"
    path.write_text(transform(path.read_text(encoding="utf-8")), encoding="utf-8", newline="\n")
