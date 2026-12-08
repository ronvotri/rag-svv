extends Node
## Native only. Fullscreen once at launch; Android restores immersive on resume.
## Never force Windows back into fullscreen after the player deliberately exits.
var _toggle_button: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not _supported():
		set_process_input(false)
		return
	# Initial Window mode is configured before the engine creates the window.
	# Reassert once after scene startup in case legacy preferences changed it.
	await get_tree().process_frame
	_force_fullscreen()

func _supported() -> bool:
	return DisplayServer.get_name() != "headless" and (OS.has_feature("windows") or OS.has_feature("android"))

func _force_fullscreen() -> void:
	if _supported():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_refresh_button()

func _notification(what: int) -> void:
	if (what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN) and OS.has_feature("android") and _supported():
		_force_fullscreen.call_deferred()

func _fullscreen() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

func _input(event: InputEvent) -> void:
	if not OS.has_feature("windows") or not _supported():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		_toggle()
		get_viewport().set_input_as_handled()

func _toggle() -> void:
	if not OS.has_feature("windows") or not _supported():
		return
	if _fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_refresh_button.call_deferred()

func add_options_button(page: VBoxContainer) -> void:
	if not OS.has_feature("windows") or not is_instance_valid(page):
		return
	if is_instance_valid(_toggle_button) and _toggle_button.get_parent() == page:
		_refresh_button()
		return
	_toggle_button = Button.new()
	_toggle_button.name = "SVVNativeFullscreenToggle"
	_toggle_button.custom_minimum_size.y = 42
	_toggle_button.tooltip_text = "F11 · Chuyển giữa toàn màn hình và cửa sổ"
	_toggle_button.pressed.connect(_toggle)
	page.add_child(_toggle_button)
	_refresh_button()

func _refresh_button() -> void:
	if is_instance_valid(_toggle_button):
		_toggle_button.text = "Thoát toàn màn hình (F11)" if _fullscreen() else "Toàn màn hình (F11)"
