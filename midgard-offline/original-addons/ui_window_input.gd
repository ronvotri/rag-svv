extends Node
## Joypad events inside a Window do not reach the main viewport gamepad node.
## Relay only UI actions to this window; never synthesize combat bindings.
var _direction: int = 0
var _repeat_left := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# PopupMenu can consume an event before child _input callbacks. Window's
	# input signal covers both native dialogs and embedded option dropdowns.
	set_process_input(false)
	(get_parent() as Window).window_input.connect(_input)

func _key(code: int, pressed: bool = true) -> void:
	var window: Window = get_parent() as Window
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	window.call_deferred("push_input", event)

func _process(delta: float) -> void:
	if not (get_parent() as Window).visible:
		_direction = 0
		return
	if _direction == 0:
		return
	_repeat_left -= delta
	if _repeat_left <= 0:
		_repeat_left = 0.11
		_key(_direction)
		_key(_direction, false)

func _input(event: InputEvent) -> void:
	var window: Window = get_parent() as Window
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		# The same event may also be delivered to the embedder after this
		# window hides. Prevent A/B from acting on the screen underneath.
		event.set_meta("svv_ui_consumed", true)
	if not window.visible:
		return
	var code := 0
	var down := false
	if event is InputEventJoypadButton:
		down = event.pressed
		code = {JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT}.get(event.button_index, 0)
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if absf(event.axis_value) < 0.55:
			_direction = 0
			return
		down = true
		code = (KEY_UP if event.axis_value < 0 else KEY_DOWN) if event.axis == JOY_AXIS_LEFT_Y else (KEY_LEFT if event.axis_value < 0 else KEY_RIGHT)
		if _direction == code:
			return
	if code == 0:
		return
	window.set_input_as_handled()
	if window is PopupMenu and code == KEY_ENTER:
		# PopupMenu handles its highlighted item in Window input, outside the
		# Control focus pipeline used by push_input(). Preserve its native item
		# IDs and both activation signals, including OptionButton's callback.
		if down:
			var index: int = window.get_focused_item()
			if index >= 0 and index < window.item_count and not window.is_item_disabled(index) and not window.is_item_separator(index):
				var id: int = window.get_item_id(index)
				window.hide()
				window.id_pressed.emit(id)
				window.index_pressed.emit(index)
		return
	if code == KEY_ESCAPE:
		if down:
			if window is AcceptDialog:
				window.hide()
				window.canceled.emit()
			elif window is PopupMenu:
				window.hide()
		return
	if code in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		_direction = code if down else 0
		_repeat_left = 0.38
	_key(code, down)
