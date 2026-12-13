"""Fit the 0.3.6.1 Einherjar and Valkyrie screens to touch viewports."""
from pathlib import Path


def replace_once(text, old, new):
    if text.count(old) != 1:
        raise ValueError("Mobile progression UI contract changed: " + old.strip())
    return text.replace(old, new, 1)


def patch_hall(text):
    if "func _svv_touch_layout()" in text:
        return text
    changes = (
        ('var shut: = func():', """var prior_mode: String = m._mode
	if hall.touch:
		m._mode = "einherjar"
	var shut: = func():
		if m._mode == "einherjar":
			m._mode = prior_mode"""),
        ('hall.custom_minimum_size = Vector2(400, 300)',
         'hall.custom_minimum_size = Vector2.ZERO if hall.touch else Vector2(400, 300)'),
        ('(want - extra).floor()', '(want - extra).floor().max(Vector2.ZERO)'),
        ('\tvar _closing: = false', '''\tvar _closing: = false
	var _touch_portrait: TextureRect
	var _touch_page: Label
	var _touch_scroll: ScrollContainer'''),
        ('\t\tresized.connect(_layout)', '''		if touch:
			_svv_touch_layout()
		resized.connect(_layout)'''),
        ('if st != null:\n\t\t\tst.grab_focus()', 'if st != null and not touch:\n\t\t\tst.grab_focus()'),
        ('\t\tt += delta\n', '\t\tt += delta\n\t\tif touch:\n\t\t\treturn\n'),
        ('if not st.has_focus() and is_inside_tree():', 'if not touch and not st.has_focus() and is_inside_tree():'),
        ('\t\t_fill_plaque()\n', '''		_fill_plaque()
		if touch:
			_touch_portrait.texture = Art.portrait(cid)
			_touch_page.text = "%d / %d" % [st.index + 1, statues.size()]
			_touch_scroll.set_deferred("scroll_vertical", 0)
'''),
        ('if w < 200.0 or h < 200.0:', 'if not touch and (w < 200.0 or h < 200.0):'),
        ('\t\tfx.size = size\n', '\t\tfx.size = size\n\t\tif touch:\n\t\t\treturn\n'),
        ('var row: = HBoxContainer.new()\n\t\trow.add_theme_constant_override("separation", 18)',
         'var row: BoxContainer = VBoxContainer.new() if touch else HBoxContainer.new()\n\t\trow.add_theme_constant_override("separation", 8 if touch else 18)'),
        ('var head: = HBoxContainer.new()\n\t\thead.add_theme_constant_override("separation", 12)',
         'var head: BoxContainer = VBoxContainer.new() if touch else HBoxContainer.new()\n\t\thead.add_theme_constant_override("separation", 0 if touch else 12)'),
        ('\t\trow.add_child(line)\n', '\t\trow.add_child(line)\n\t\tline.visible = not touch\n'),
        ('\t\tright.add_child(p_desc)\n', '''		right.add_child(p_desc)
		if touch:
			for label in [p_name, p_level, p_next, p_reward, p_now, p_top, p_desc]:
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			p_name.add_theme_font_size_override("font_size", 16)
			p_now.add_theme_font_size_override("font_size", 14)
			for label in [p_level, p_next, p_reward, p_top, p_desc]:
				label.add_theme_font_size_override("font_size", 13)
			p_track.compact = true
'''),
        ('return HEIGHT_COMPACT if compact else HEIGHT',
         'return 69.0 if hall.touch else (HEIGHT_COMPACT if compact else HEIGHT)'),
        ('else:\n\t\t\t_txt(fb, Vector2((w - lw2)',
         'elif not hall.touch:\n\t\t\t_txt(fb, Vector2((w - lw2)'),
        ('var prog: = 0.0\n\n\tfunc _ready()', 'var prog: = 0.0\n\tvar compact := false\n\n\tfunc _ready()'),
        ('var fs: = UiKit.text_size(12, 1.15)', 'var fs: = UiKit.text_size(9 if compact else 12, 1.15)'),
    )
    for old, new in changes:
        text = replace_once(text, old, new)
    return replace_once(text, "\tfunc _playing() -> String:", '''	func _svv_touch_layout() -> void:
		for statue in statues:
			statue.hide()
			statue.set_process(false)
		fx.hide()
		fx.set_process(false)

		var frame := MarginContainer.new()
		add_child(frame)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "right", "top", "bottom"]:
			frame.add_theme_constant_override("margin_" + side, 8)
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 4)
		frame.add_child(body)

		var bar := HBoxContainer.new()
		body.add_child(bar)
		_touch_page = Art._text("", 14, INK, true)
		_touch_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_child(_touch_page)
		close_b.name = "CloseEinherjar"
		close_b.reparent(bar, false)
		close_b.custom_minimum_size = Vector2(76, 44)

		gauge.reparent(body, false)
		gauge.custom_minimum_size.y = gauge.height()
		gauge.resized.connect(gauge.queue_redraw)
		var next_title := Art._text(gauge._next, 11, INK_DIM)
		next_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		next_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(next_title)

		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 10)
		body.add_child(row)
		var preview := VBoxContainer.new()
		preview.custom_minimum_size.x = 106
		row.add_child(preview)
		var chooser := HBoxContainer.new()
		chooser.add_theme_constant_override("separation", 6)
		chooser.alignment = BoxContainer.ALIGNMENT_CENTER
		var prev: Button = m._ro_button("‹", _svv_step.bind(-1))
		var next: Button = m._ro_button("›", _svv_step.bind(1))
		prev.name = "PreviousEinherjar"
		next.name = "NextEinherjar"
		for button in [prev, next]:
			button.custom_minimum_size = Vector2(48, 48)
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			button.add_theme_font_size_override("font_size", 24)
		_touch_portrait = TextureRect.new()
		_touch_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_touch_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_touch_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_touch_portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview.add_child(_touch_portrait)
		preview.add_child(chooser)
		chooser.add_child(prev)
		chooser.add_child(next)
		prev.focus_neighbor_right = prev.get_path_to(next)
		next.focus_neighbor_left = next.get_path_to(prev)
		for button in [prev, next]:
			button.focus_neighbor_top = button.get_path_to(close_b)
		close_b.focus_neighbor_bottom = close_b.get_path_to(next)
		next.grab_focus.call_deferred()

		_touch_scroll = ScrollContainer.new()
		_touch_scroll.name = "EinherjarDetails"
		_touch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_touch_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(_touch_scroll)
		var detail := VBoxContainer.new()
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_touch_scroll.add_child(detail)
		plaque.reparent(detail, false)
		plaque.z_index = 0
		note.reparent(detail, false)
		note.z_index = 0

	func _svv_step(direction: int) -> void:
		var current := _statue(selected)
		if current != null:
			select_class(statues[posmod(current.index + direction, statues.size())].cid)

	func _playing() -> String:''')


def patch_wings(text):
    first = text.index("func show_valkyrie_wings()")
    last = text.index("func _valkyrie_rebirth(", first)
    original = text[first:last]
    if "SVV touch wings layout" in original:
        return text
    body = original
    changes = (
        ('var col: = _screen(tr("Plumas de Valkyria"), "")',
         '''# SVV touch wings layout
	var mobile := touch_ui()
	var shell := _screen(tr("Plumas de Valkyria"), "")
	var col := shell
	var scroll: ScrollContainer
	if mobile:
		scroll = ScrollContainer.new()
		scroll.name = "ValkyrieDetails"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		shell.add_child(scroll)
		col = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(col)'''),
        ('none.custom_minimum_size.x = 420', 'none.custom_minimum_size.x = 0 if mobile else 420'),
        ('var row: = HBoxContainer.new()', 'var row: BoxContainer = VBoxContainer.new() if mobile else HBoxContainer.new()'),
        ('left.custom_minimum_size.x = 250', 'left.custom_minimum_size.x = 0 if mobile else 250'),
        ('var foot: = HBoxContainer.new()','var foot: Control = HFlowContainer.new() if mobile else HBoxContainer.new()'),
        ('foot.add_theme_constant_override("separation", 10)', '''if mobile:
		foot.add_theme_constant_override("h_separation", 8)
		foot.add_theme_constant_override("v_separation", 6)
	else:
		foot.add_theme_constant_override("separation", 10)'''),
        ('foot.add_child(gap)', 'foot.add_child(gap)\n\tgap.visible = not mobile'),
        ('foot.add_child(back)', '''if mobile:
		shell.add_child(back)
	else:
		foot.add_child(back)'''),
        ('\t(go if can else back).grab_focus.call_deferred()', '''	if mobile:
		go.visible = not it.is_empty()
		for child in foot.get_children():
			if child is Button:
				child.custom_minimum_size.y = 44
		back.custom_minimum_size.y = 44
		var viewport := get_viewport()
		var fit := func():
			var view := viewport.get_visible_rect().size
			var width := clampf(view.x - 56.0, 160.0, 520.0)
			var height := clampf(view.y - 142.0, 64.0, 520.0)
			scroll.custom_minimum_size = Vector2(width, minf(height, col.get_combined_minimum_size().y))
			var window := shell.get_parent().get_parent() as Control
			window.reset_size()
			_fit_window.call_deferred(window)
		var refresh := func(): fit.call_deferred()
		viewport.size_changed.connect(refresh)
		col.minimum_size_changed.connect(refresh)
		shell.tree_exiting.connect(func(): viewport.size_changed.disconnect(refresh))
		refresh.call()
	(go if can else back).grab_focus.call_deferred()'''),
        ('box.custom_minimum_size.x = 400', 'box.custom_minimum_size.x = 0 if touch_ui() else 400'),
        ('left.add_child(stage)', 'left.add_child(stage)\n\t\tif mobile:\n\t\t\tstage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER'),
        ('pill.custom_minimum_size.y = 34', 'pill.custom_minimum_size.y = 44'),
    )
    for old, new in changes:
        body = replace_once(body, old, new)
    return text[:first] + body + text[last:]


def patch_temple(text):
    if "var temple_scale :=" in text:
        return text
    text = replace_once(text, "_k = 1.25 if _touch else 1.0", "_k = 1.1 if _touch else 1.0")
    text = replace_once(text, "_frame = Panel.new()", """var temple_scale := 1.0
	if _touch:
		temple_scale = minf(1.0, minf(view.x / 1040.0, view.y / 465.0))
		fsize = view / temple_scale
	_frame = Panel.new()
	_frame.scale = Vector2.ONE * temple_scale""")
    text = replace_once(text, "_frame.position = ((view - fsize) * 0.5).floor()",
                        "_frame.position = ((view - fsize * temple_scale) * 0.5).round()")
    return replace_once(text, "l.text = text\n\tl.add_theme_font_override", """l.text = text
	if _touch:
		l.set_meta("svv_mobile_text_scaled", true)
	l.add_theme_font_override""")


def apply(project: Path):
    ui = project / "scripts/ui"
    hall = ui / "einherjar_hall.gd"
    if not hall.is_file():
        return
    menus = ui / "menus.gd"
    temple = ui / "temple_window.gd"
    if temple.is_file():
        temple.write_text(patch_temple(temple.read_text(encoding="utf-8")), encoding="utf-8", newline="\n")
    for file, transform in ((hall, patch_hall), (menus, patch_wings)):
        source = file.read_text(encoding="utf-8")
        file.write_text(transform(source), encoding="utf-8", newline="\n")
