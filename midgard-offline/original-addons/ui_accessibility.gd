extends Node
## Shared offline toolbar and modal-aware integration with the original gamepad.
## No gameplay bindings or save namespace are replaced.
var toolbar_layer: CanvasLayer
var toolbar: GridContainer
var discord_button: Button
var _discord_source: Button
var controller_menu: AcceptDialog
var _controller_menu_active := false
var _controller_menu_was_paused := false
var _fullscreen_menu_allowed: Variant = null
var _elapsed := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_watch_window)
	for window in get_tree().root.find_children("*", "Window", true, false):
		_watch_window(window)

func _watch_window(node: Node) -> void:
	if node is Window and not node.has_meta("svv_pad_relay"):
		node.set_meta("svv_pad_relay", true)
		var relay: Node = preload("res://addons/svv_offline/ui_window_input.gd").new()
		node.call_deferred("add_child", relay)

func window_modal_open() -> bool:
	for window in get_viewport().get_embedded_subwindows():
		if window.visible and window.has_meta("svv_pad_relay"):
			return true
	return false

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.1:
		return
	_elapsed = 0.0
	var world: World = SVVAssistant._world()
	_sync_fullscreen_control(world)
	if not is_instance_valid(toolbar):
		_install_toolbar()
	if not is_instance_valid(toolbar):
		return
	if not is_instance_valid(_discord_source):
		_rebind_publisher()
	toolbar.visible = world != null and not world.running and not has_modal() and not get_tree().paused
	if toolbar.visible and world.menus != null and not str(world.menus.mode()) in ["closed", "town", "class_select"]:
		toolbar.hide()
	_layout()
	# Short screens give the native dialog the whole usable area. Its sidebar
	# remains available; supplemental toolbar buttons must not cover it.
	if toolbar.visible and world.menus != null and is_instance_valid(world.menus._class_win) and world.menus._class_win.is_visible_in_tree():
		if toolbar.get_global_rect().intersects(world.menus._class_win.get_global_rect()):
			toolbar.hide()

func _sync_fullscreen_control(world: World) -> void:
	if not OS.has_feature("web"):
		return
	# The floating HTML control belongs to character selection. During combat,
	# town or a modal it would cover the native minimap or other HUD controls.
	var allowed: bool = world != null and world.menus != null and str(world.menus.mode()) == "class_select" and not world.running and not has_modal()
	if _fullscreen_menu_allowed == allowed:
		return
	var applied: Variant = JavaScriptBridge.eval("(function(){if(typeof window._svvSetFullscreenMenu !== 'function') return false;window._svvSetFullscreenMenu(%s);return true;})()" % ("true" if allowed else "false"))
	if applied == true:
		_fullscreen_menu_allowed = allowed

func _install_toolbar() -> void:
	var backup: BaseButton = SVVSocialCleanup._find_donation_button(get_tree().root)
	if backup == null or str(backup.name) != "SVVSaveBackupButton":
		return
	var discord: Button
	for child in backup.get_parent().get_children():
		if child is Button and "discord" in SVVSocialCleanup._button_hints(child):
			discord = child
			break
	var buttons: Array[Button] = [SVVOfflineEvents.open_button, SVVAssistant.open_button, SVVSaveManager.open_button]
	if discord == null or buttons.any(func(b): return not is_instance_valid(b) or not b.is_inside_tree()):
		return
	toolbar_layer = CanvasLayer.new()
	toolbar_layer.name = "SVVUnifiedToolbar"
	toolbar_layer.layer = 119
	get_tree().root.add_child(toolbar_layer)
	toolbar = GridContainer.new()
	toolbar.name = "OfflineToolbar"
	toolbar.add_theme_constant_override("h_separation", 8)
	toolbar.add_theme_constant_override("v_separation", 6)
	toolbar_layer.add_child(toolbar)
	# Preserve the existing Discord destination and its exact callback.
	discord_button = Button.new()
	discord_button.name = "SVVToolbarDiscord"
	discord_button.icon = discord.icon
	discord_button.expand_icon = true
	discord_button.add_theme_constant_override("icon_max_width", 22)
	discord_button.tooltip_text = discord.tooltip_text
	_discord_source = discord
	discord_button.pressed.connect(_open_discord)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		discord_button.add_theme_stylebox_override(state, discord.get_theme_stylebox(state).duplicate())
	for button in buttons:
		button.set_meta("svv_shared_toolbar", true)
		button.tooltip_text += "\nTay cầm: nhấn L3 để mở menu Bạn bè / Sao lưu / Điểm đến / Tùy chọn."
		button.reparent(toolbar)
		button.focus_mode = Control.FOCUS_ALL
	toolbar.add_child(discord_button)
	discord_button.focus_mode = Control.FOCUS_ALL
	SVVSaveManager.open_button.icon = SVVSocialCleanup._make_save_icon()
	SVVSaveManager.open_button.add_theme_constant_override("icon_max_width", 22)
	# The canonical save manager owns the sole backup action. Hide the whole
	# legacy strip, including its animated heart, rather than laying duplicates
	# over Save/Discord/fullscreen. Existing attribution elsewhere stays intact.
	_hide_legacy_strip(backup)
	_layout()

func _open_discord() -> void:
	if is_instance_valid(_discord_source):
		_discord_source.pressed.emit()

func _hide_legacy_strip(backup: BaseButton) -> void:
	backup.get_parent().hide()
	backup.get_parent().set_meta("svv_legacy_strip", true)
	var publisher: Node = backup.get_parent().get_parent()
	if publisher is CanvasLayer:
		publisher.hide()
		publisher.set_process(false)

func _rebind_publisher() -> void:
	# Save import can reload World while autoload-owned toolbar buttons survive.
	var backup: BaseButton = SVVSocialCleanup._find_donation_button(get_tree().root)
	if backup == null or str(backup.name) != "SVVSaveBackupButton":
		return
	for child in backup.get_parent().get_children():
		if child is Button and "discord" in SVVSocialCleanup._button_hints(child):
			_discord_source = child
			_hide_legacy_strip(backup)
			return

func _layout() -> void:
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var compact: bool = screen.x < 850.0
	toolbar.columns = 2 if compact else 4
	for child in toolbar.get_children():
		if child is Button:
			child.custom_minimum_size = Vector2(112 if compact else (38 if child == discord_button else 150), 38)
	SVVSaveManager.open_button.text = "Sao lưu"
	toolbar.reset_size()
	# The HTML fullscreen button owns a fixed 64px lane at the right edge.
	toolbar.position = Vector2(maxf(8, screen.x - 64 - toolbar.size.x), 10)

func modal_root() -> Node:
	# Windows get their own viewport and take priority over background menus.
	var windows: Array[Window] = get_viewport().get_embedded_subwindows()
	for i in range(windows.size() - 1, -1, -1):
		if windows[i].visible and not windows[i] is PopupMenu:
			return windows[i]
	for node in [SVVAssistant.panel, SVVCompanionTown.dialog, SVVMiraTown.dialog, SVVOfflineEvents.panel]:
		if is_instance_valid(node) and node.is_visible_in_tree():
			return node
	var world: World = SVVAssistant._world()
	if world != null and world.menus != null:
		var options: Variant = world.menus.get("_options")
		if is_instance_valid(options) and options is Control and options.is_visible_in_tree():
			return options
	return null

func has_modal() -> bool:
	return modal_root() != null

func open_controller_menu() -> bool:
	var world: World = SVVAssistant._world()
	if world == null or world.running or has_modal():
		return false
	if is_instance_valid(controller_menu):
		controller_menu.queue_free()
	controller_menu = AcceptDialog.new()
	controller_menu.title = "Menu tay cầm · A: Chọn · B: Trở lại"
	controller_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	controller_menu.get_ok_button().text = "Trở lại"
	controller_menu.canceled.connect(_close_controller_menu)
	controller_menu.confirmed.connect(_close_controller_menu)
	var holder := VBoxContainer.new()
	controller_menu.add_child(holder)
	for action in ["friends", "coop", "save", "events", "options"]:
		var button := Button.new()
		button.text = {"friends": "Bạn bè", "coop": "Co-op cùng Wi-Fi", "save": "Sao lưu / Nạp save", "events": "Điểm đến", "options": "Tùy chọn"}[action]
		button.set_meta("svv_controller_action", action)
		button.custom_minimum_size = Vector2(220, 38)
		button.disabled = action == "events" and not SVVOfflineEvents._in_town()
		button.pressed.connect(_controller_action.bind(action))
		holder.add_child(button)
	get_tree().root.add_child(controller_menu)
	_controller_menu_was_paused = get_tree().paused
	_controller_menu_active = true
	get_tree().paused = true
	var size: Vector2 = get_viewport().get_visible_rect().size
	controller_menu.popup_centered(Vector2i(mini(340, int(size.x - 20)), mini(250, int(size.y - 48))))
	return true

func _close_controller_menu() -> void:
	if not _controller_menu_active:
		return
	_controller_menu_active = false
	if is_instance_valid(controller_menu):
		controller_menu.hide()
	get_tree().paused = _controller_menu_was_paused

func _controller_action(action: String) -> void:
	_close_controller_menu()
	match action:
		"friends": SVVAssistant.open_button.pressed.emit()
		"coop": get_node("/root/SVVLocalCoop").open_menu()
		"save": SVVSaveManager.open_button.pressed.emit()
		"events": SVVOfflineEvents.open_button.pressed.emit()
		"options":
			var world: World = SVVAssistant._world()
			if world != null:
				world.menus.show_options()

func close_modal() -> bool:
	# Cancel through the actual modal owner. An Escape sent to the main viewport
	# can reach the background character screen instead of an embedded Window.
	for window in get_viewport().get_embedded_subwindows():
		if window is PopupMenu and window.visible:
			window.hide()
			return true
	var modal: Node = modal_root()
	if modal == null:
		return false
	if modal is AcceptDialog:
		modal.hide()
		modal.canceled.emit()
	elif modal == SVVAssistant.panel:
		SVVAssistant._close()
	elif modal == SVVCompanionTown.dialog:
		SVVCompanionTown._close_dialog()
	elif modal == SVVMiraTown.dialog:
		SVVMiraTown._close_dialog()
	elif modal == SVVOfflineEvents.panel:
		SVVOfflineEvents._close()
	else:
		var world: World = SVVAssistant._world()
		if world != null and world.menus != null and modal == world.menus.get("_options"):
			world.menus.close_options()
		else:
			return false
	return true

func pad_targets(pad: Node) -> Array[Control]:
	var modal: Node = modal_root()
	if modal != null:
		return pad.call("_buttons_in", modal)
	var world: World = SVVAssistant._world()
	var targets: Array[Control] = []
	if world != null and world.menus != null:
		targets.assign(pad.call("_buttons_in", world.menus))
	if is_instance_valid(toolbar) and toolbar.is_visible_in_tree():
		targets.append_array(pad.call("_buttons_in", toolbar))
	return targets
