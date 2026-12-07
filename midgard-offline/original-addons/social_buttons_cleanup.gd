extends Node
## Keep the original game menu's Discord entry; turn the adjacent publisher
## donation button into an actual local-save export reminder on every platform.
## This is event-driven (not per frame) and does not touch game/saved state.
const DISCORD_INVITE_URL := "https://discord.gg/z36Hb9775K" # Owner-provided community invite.
const SAVE_BUTTON_NAME := "SVVSaveBackupButton"
# Monetary support only. Never match combat support, friendship hearts,
# ordinary in-game currency shops, backup, Discord or author credits.
const DONATION_HINTS := ["buy me a coffee", "buymeacoffee", "ko-fi", "ko fi", "kofi", "cafecito", "donate", "donation", "donar", "donación", "donacion", "ủng hộ", "quyên góp", "mời mình một ly cà phê", "support midgard survivors", "support votri valley", "apoya a midgard", "apoyar a midgard", "svvsupportdialog", "svvsupportcopy", "svvsupportaccount", "patreon", "paypal"]
var _pending: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	_schedule_cleanup()


func _on_node_added(node: Node) -> void:
	if node is BaseButton or node is Window:
		_schedule_cleanup()


func _schedule_cleanup() -> void:
	if _pending:
		return
	_pending = true
	call_deferred("_cleanup")


func _button_hints(button: BaseButton) -> String:
	var result: String = str(button.name) + " " + str(button.tooltip_text)
	if button is Button:
		result += " " + (button as Button).text
	return result.to_lower()


func _find_donation_button(root: Node) -> BaseButton:
	if root is BaseButton:
		var hints: String = _button_hints(root)
		if "buy me a coffee" in hints or "mời mình một ly cà phê" in hints or "ko-fi" in hints or str(root.name) == SAVE_BUTTON_NAME:
			return root as BaseButton
	for child in root.get_children():
		var match_button: BaseButton = _find_donation_button(child)
		if match_button != null:
			return match_button
	return null


func _disconnect_original_actions(button: BaseButton) -> void:
	for connection in button.pressed.get_connections():
		var old_action: Callable = connection.get("callable", Callable())
		if old_action.is_valid() and old_action != Callable(self, "_show_backup_dialog"):
			button.pressed.disconnect(old_action)


func is_donation_text(value: String) -> bool:
	var normalized := value.to_lower()
	for hint in DONATION_HINTS:
		if hint in normalized:
			return true
	return false


func _hide_donation_control(control: Node) -> void:
	if not is_instance_valid(control):
		return
	if control is BaseButton:
		var button := control as BaseButton
		if str(button.name) == SAVE_BUTTON_NAME:
			return
		# Disabling alone is not enough: native controller or programmatic
		# signals must not retain any payment callback.
		for connection in button.pressed.get_connections():
			var action: Callable = connection.get("callable", Callable())
			if action.is_valid() and button.pressed.is_connected(action):
				button.pressed.disconnect(action)
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		button.hide()
	elif control is Window:
		(control as Window).hide()


func _hide_donation_buttons(root: Node) -> void:
	for node in root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if str(button.name) != SAVE_BUTTON_NAME and is_donation_text(_button_hints(button)):
			_hide_donation_control(button)
			var keep_hidden := Callable(self, "_hide_donation_control").bind(button)
			if not button.visibility_changed.is_connected(keep_hidden):
				button.visibility_changed.connect(keep_hidden)
	for node in root.find_children("*", "Window", true, false):
		var window := node as Window
		if is_donation_text(str(window.name) + " " + window.title):
			_hide_donation_control(window)
			var keep_hidden := Callable(self, "_hide_donation_control").bind(window)
			if not window.visibility_changed.is_connected(keep_hidden):
				window.visibility_changed.connect(keep_hidden)


func _cleanup() -> void:
	_pending = false
	# Convert the original coffee/Discord strip first so the canonical
	# backup toolbar can still discover its existing native anchor.
	_cleanup_legacy_strip()
	_hide_donation_buttons(get_tree().root)


func _cleanup_legacy_strip() -> void:
	var donate: BaseButton = _find_donation_button(get_tree().root)
	if donate == null or not is_instance_valid(donate):
		return
	var strip: Array[BaseButton] = []
	for child in donate.get_parent().get_children():
		if child is BaseButton:
			strip.append(child as BaseButton)
	# Don't accidentally hide unrelated game menus/buttons.
	if strip.size() < 3 or strip.size() > 6:
		return
	var discord: BaseButton
	for button in strip:
		if "discord" in _button_hints(button):
			discord = button
			break
	if discord == null:
		var index: int = strip.find(donate)
		if index >= 0 and index + 1 < strip.size():
			discord = strip[index + 1] # Screenshot: coffee, Discord, YouTube, X.
	if discord == null or discord == donate:
		return
	for button in strip:
		if button != donate and button != discord:
			button.hide()
	if str(donate.name) != SAVE_BUTTON_NAME:
		_disconnect_original_actions(donate)
		donate.name = SAVE_BUTTON_NAME
		donate.tooltip_text = "Sao lưu: Tải xuống / Nhập / Khôi phục dữ liệu"
		if donate is Button:
			(donate as Button).text = "Sao lưu"
			(donate as Button).icon = _make_save_icon()
			_style_save_button(donate as Button)
		if not donate.pressed.is_connected(_show_backup_dialog):
			donate.pressed.connect(_show_backup_dialog)
	# Discord is kept; replace its original destination only if the owner
	# supplied a verified invitation, never invent a community link.
	if not DISCORD_INVITE_URL.is_empty() and not discord.pressed.is_connected(_open_discord):
		_disconnect_original_actions(discord)
		discord.pressed.connect(_open_discord)
	donate.show()
	discord.show()


func _make_save_icon() -> Texture2D:
	# Compact high-contrast 32px disk icon with a clear white label:
	# unlike emoji it displays identically on Web, mobile and desktop.
	var image: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(3, 2, 26, 28), Color("#1b3656"))
	image.fill_rect(Rect2i(5, 4, 22, 24), Color("#63b9e8"))
	image.fill_rect(Rect2i(8, 4, 16, 11), Color("#f6fcff"))
	image.fill_rect(Rect2i(19, 5, 4, 8), Color("#275784"))
	image.fill_rect(Rect2i(8, 18, 16, 10), Color("#f6fcff"))
	image.fill_rect(Rect2i(10, 20, 12, 2), Color("#6d91b7"))
	image.fill_rect(Rect2i(10, 24, 10, 2), Color("#6d91b7"))
	return ImageTexture.create_from_image(image)


func _style_save_button(button: Button) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Color("#e8f5ff")
	normal.border_color = Color("#5b9bd5")
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.set_content_margin_all(7)
	button.add_theme_stylebox_override("normal", normal)
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#cfebff")
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_color_override("font_color", Color("#21466e"))
	button.add_theme_color_override("font_hover_color", Color("#173c6c"))
	button.custom_minimum_size = Vector2(140, 40)


func _show_backup_dialog() -> void:
	# The dedicated manager supports Download, Import and Recovery.
	# Keep this button as a simple entry point in the town menu.
	SVVSaveManager.open_manager()


func _open_discord() -> void:
	if not DISCORD_INVITE_URL.begins_with("https://discord.gg/") and not DISCORD_INVITE_URL.begins_with("https://discord.com/invite/"):
		return
	if OS.has_feature("web"):
		var browser: JavaScriptObject = JavaScriptBridge.get_interface("window")
		if browser != null:
			browser.open(DISCORD_INVITE_URL, "_blank", "noopener,noreferrer")
	else:
		OS.shell_open(DISCORD_INVITE_URL)
