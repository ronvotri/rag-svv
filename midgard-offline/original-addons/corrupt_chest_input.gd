extends RefCounted
## Route the two path choices through their original reward/grace callbacks.
static func configure(menus: Node, hel: Button, valhalla: Button) -> void:
	menus.set_meta("svv_corrupt_buttons", [hel, valhalla])
	menus.set_meta("svv_corrupt_index", 0)
	menus.set_meta("svv_corrupt_axis", 0)
	for button in [hel, valhalla]:
		button.focus_mode = Control.FOCUS_ALL
		if MouseWalk.touch():
			button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 39.0)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.15, 0.35, 0.85, 0.15)
		style.border_color = Color(0.15, 0.35, 0.85)
		style.set_border_width_all(3)
		style.set_corner_radius_all(5)
		button.add_theme_stylebox_override("focus", style)
		button.focus_entered.connect(func(): menus.set_meta("svv_corrupt_index", 0 if button == hel else 1))
		button.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseMotion and str(menus.call("mode")) == "corrupt":
				button.grab_focus())
		# The native card (including its description) is clickable. Keep the
		# highlighted keyboard/controller choice aligned with mouse hover too.
		var card: Control = button
		while card.get_parent() != null and not card.get_parent() is HBoxContainer:
			card = card.get_parent() as Control
		if is_instance_valid(card):
			card.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseMotion and str(menus.call("mode")) == "corrupt":
					button.grab_focus())
			card.mouse_entered.connect(func():
				if str(menus.call("mode")) == "corrupt":
					button.grab_focus())
	hel.grab_focus.call_deferred()

static func handle(menus: Node, event: InputEvent) -> bool:
	if str(menus.call("mode")) != "corrupt":
		return false
	var buttons: Array = menus.get_meta("svv_corrupt_buttons", [])
	if buttons.size() != 2 or not is_instance_valid(buttons[0]) or not is_instance_valid(buttons[1]) or not buttons[0].is_visible_in_tree() or not buttons[1].is_visible_in_tree():
		return false
	var focus: Control = menus.get_viewport().gui_get_focus_owner()
	# Preserve the native automatic-choice segments and any other modal.
	if focus != null and focus not in buttons:
		return false
	var index: int = int(menus.get_meta("svv_corrupt_index", 0))
	var direction := 0
	var confirm := false
	if event is InputEventKey:
		if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
			return false
		var code: int = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
		if code not in [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			return false
		if not event.pressed or event.echo:
			event.set_meta("svv_ui_consumed", true)
			return true
		match code:
			KEY_LEFT, KEY_A: direction = -1
			KEY_RIGHT, KEY_D: direction = 1
			KEY_TAB: direction = -1 if event.shift_pressed else 1
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: confirm = true
			_: return false
	elif event is InputEventJoypadButton:
		if event.button_index not in [JOY_BUTTON_A, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			return false
		if not event.pressed:
			event.set_meta("svv_ui_consumed", true)
			return true
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: direction = -1
			JOY_BUTTON_DPAD_RIGHT: direction = 1
			JOY_BUTTON_A: confirm = true
			_: return false
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
		var previous: int = int(menus.get_meta("svv_corrupt_axis", 0))
		# Hysteresis prevents a held stick jittering around the threshold from
		# toggling both paths repeatedly. Re-arm near the centre only.
		var axis: int = previous
		if absf(event.axis_value) <= 0.25:
			axis = 0
		elif absf(event.axis_value) >= 0.65:
			axis = -1 if event.axis_value < 0.0 else 1
		menus.set_meta("svv_corrupt_axis", axis)
		if axis == 0 or axis == previous:
			event.set_meta("svv_ui_consumed", true)
			return true
		direction = axis
	else:
		return false
	event.set_meta("svv_ui_consumed", true)
	if direction != 0:
		index = posmod(index + direction, 2)
		menus.set_meta("svv_corrupt_index", index)
		buttons[index].grab_focus()
	elif confirm and float(menus.get("_grace")) <= 0.0 and not buttons[index].disabled:
		buttons[index].pressed.emit()
	return true
