extends Node
## Shared offline toolbar and modal-aware integration with the original gamepad.
## No gameplay bindings or save namespace are replaced.
var toolbar_layer: CanvasLayer
var toolbar: GridContainer
var discord_button: Button
var _discord_source: Button
var controller_menu: AcceptDialog
# Voluntary support details explicitly provided by the project owner.
const SUPPORT_ACCOUNT := "0161000887445"
const SUPPORT_BANK := "Vietcombank"
const SUPPORT_OWNER := "Le Ngoc Hung"
const SUPPORT_INTRO := "Đây là dự án của Votri Valley, mình làm vẫn sẽ miễn phí.\n\nNhưng nếu bạn thích những gì mình đang làm và muốn giúp mình có thêm thời gian để phát triển, sửa lỗi và làm thêm nhiều dự án mới, bạn có thể ủng hộ tại:"
var support_dialog: AcceptDialog
var _support_scroll: ScrollContainer
var _support_number: LineEdit
var _support_copy_button: Button
var _support_status: Label
var _support_texture: Texture2D
var _support_browser_callback: JavaScriptObject
var _support_request := 0
var _controller_menu_active := false
var _controller_menu_was_paused := false
var _fullscreen_menu_allowed: Variant = null
var _elapsed := 0.0
var _web_startup_reported := false
var _reported_copy_elapsed := 0.0
# Exact display phrases reported in the owner's Shop screenshot. Do not
# rewrite item names, payment callbacks, BBCode tags, or the store service.
const REPORTED_SHOP_COPY := {
	"Coming soon: artist skins": "Sắp ra mắt: trang phục từ họa sĩ",
	"Skins hand-drawn by guest artists, no AI.": "Trang phục do họa sĩ cộng tác vẽ tay, không dùng AI.",
	"Most of what you pay for each skin goes to its artist.": "Phần lớn số tiền bạn trả cho mỗi trang phục sẽ đến tay họa sĩ.",
	"Are you an artist and want to collaborate? Write to us on Discord.": "Bạn là họa sĩ và muốn hợp tác? Nhắn tụi mình qua Discord nhé.",
}
const REPORTED_PARTY_TITLES := ["Party Co-op", "Tổ đội Co-op"]
const REPORTED_CHANNEL_TITLES := ["Xem các kênh", "View channels", "See channels", "Kênh online (không khả dụng)"]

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
	_reported_copy_elapsed += 0.1
	if _reported_copy_elapsed >= 0.5:
		_reported_copy_elapsed = 0.0
		if is_instance_valid(world) and not world.running and is_instance_valid(world.menus) and TranslationServer.get_locale().begins_with("vi"):
			_translate_reported_menu(world.menus)
	_sync_fullscreen_control(world)
	_report_web_startup(world)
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
	# _layout checks the real native controls, not just the class window.

# Diagnostic only: report the real Godot menu after the main scene exists.
# No data from Save, user identity, or network session is exported.
func _report_web_startup(world: World) -> void:
	if _web_startup_reported or not OS.has_feature("web") or world == null or world.menus == null or world.running:
		return
	var mode: String = str(world.menus.mode())
	if mode not in ["class_select", "town"]:
		return
	var applied: Variant = JavaScriptBridge.eval("(function(){document.documentElement.dataset.svvEngineMenu='%s';return true;})()" % mode)
	if applied == true:
		_web_startup_reported = true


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
	# Use the original icon but our own centered, consistently sized button
	# and the owner's explicit community invite, not the publisher callback.
	discord_button = Button.new()
	discord_button.name = "SVVToolbarDiscord"
	discord_button.icon = discord.icon
	discord_button.expand_icon = true
	discord_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	discord_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	discord_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	discord_button.add_theme_constant_override("icon_max_width", 22)
	discord_button.tooltip_text = "Tham gia Discord của cộng đồng"
	_discord_source = discord
	discord_button.pressed.connect(_open_discord)
	_style_discord_button(discord_button)
	for button in buttons:
		button.set_meta("svv_shared_toolbar", true)
		button.tooltip_text += "\nTay cầm: nhấn L3 để mở menu Bạn bè / Sao lưu / Điểm đến / Tùy chọn."
		button.reparent(toolbar)
		button.focus_mode = Control.FOCUS_ALL
		SVVAssistant._style_toolbar_button(button)
		button.add_theme_font_size_override("font_size", 12)
		for state in ["normal", "hover", "pressed"]:
			var compact: StyleBoxFlat = button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
			compact.set_border_width_all(1)
			compact.set_content_margin_all(3)
			button.add_theme_stylebox_override(state, compact)
	toolbar.add_child(discord_button)
	# The native menu now owns Discord, using the owner's invite link.
	discord_button.hide()
	discord_button.focus_mode = Control.FOCUS_ALL
	SVVSaveManager.open_button.icon = SVVSocialCleanup._make_save_icon()
	SVVSaveManager.open_button.add_theme_constant_override("icon_max_width", 18)
	# The canonical save manager owns the sole backup action. Hide the whole
	# legacy strip, including its animated heart, rather than laying duplicates
	# over Save/Discord/fullscreen. Existing attribution elsewhere stays intact.
	_hide_legacy_strip(backup)
	_layout()

# The original icon can be nearly white on the shared pale-blue toolbar.
# Give Discord its own high-contrast surface; keep the source texture and action.
func _style_discord_button(button: Button) -> void:
	SVVAssistant._style_toolbar_button(button)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("3746a4")
	normal.border_color = Color("243174")
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	normal.set_content_margin_all(5)
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("4354b7")
	button.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("293783")
	button.add_theme_stylebox_override("pressed", pressed)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		button.add_theme_color_override("icon_" + state + "_color", Color.WHITE)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, Color.WHITE)
	if button.icon == null:
		button.text = "Discord"


func _open_discord() -> void:
	SVVSocialCleanup._open_discord()

# Small authored heart icon; native town menu still supplies its own style.
func _support_icon() -> Texture2D:
	if _support_texture == null:
		var image := Image.new()
		image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32"><path fill="#e05d79" d="M16 28C10 23 2 17 2 9a8 8 0 0 1 14-5 8 8 0 0 1 14 5c0 8-8 14-14 19Z"/></svg>')
		_support_texture = ImageTexture.create_from_image(image)
	return _support_texture


func _support_label(parent: Control, value: String, heading: bool = false) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if heading:
		label.add_theme_font_size_override("font_size", 19)
	parent.add_child(label)
	return label


func _open_support() -> void:
	if not is_instance_valid(support_dialog):
		support_dialog = AcceptDialog.new()
		support_dialog.name = "SVVSupportDialog"
		support_dialog.title = "Ủng hộ Votri Valley"
		support_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
		support_dialog.get_ok_button().text = "Đóng"
		get_tree().root.add_child(support_dialog)
		_support_scroll = ScrollContainer.new()
		_support_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		support_dialog.add_child(_support_scroll)
		var holder := VBoxContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_theme_constant_override("separation", 7)
		_support_scroll.add_child(holder)
		_support_label(holder, SUPPORT_INTRO)
		holder.add_child(HSeparator.new())
		_support_label(holder, "Ngân hàng")
		_support_label(holder, SUPPORT_BANK, true)
		_support_label(holder, "Chủ tài khoản")
		_support_label(holder, SUPPORT_OWNER, true)
		_support_label(holder, "Số tài khoản")
		_support_number = LineEdit.new()
		_support_number.name = "SVVSupportAccount"
		_support_number.text = SUPPORT_ACCOUNT
		_support_number.editable = false
		# Keep manual selection available for touch/mouse if clipboard permission
		# is denied. Controller navigation goes directly to Copy/Close.
		_support_number.focus_mode = Control.FOCUS_CLICK
		holder.add_child(_support_number)
		_support_copy_button = Button.new()
		_support_copy_button.name = "SVVSupportCopy"
		_support_copy_button.text = "Sao chép số tài khoản"
		_support_copy_button.custom_minimum_size.y = 40
		_support_copy_button.pressed.connect(_copy_support_account)
		holder.add_child(_support_copy_button)
		_support_status = _support_label(holder, "")
	_support_request += 1
	_support_status.text = ""
	var screen := get_viewport().get_visible_rect().size
	var extent := Vector2i(maxi(1, mini(520, int(screen.x) - 24)), maxi(1, mini(490, int(screen.y) - 24)))
	_support_scroll.custom_minimum_size = Vector2(maxi(1, extent.x - 36), maxi(1, extent.y - 105))
	support_dialog.popup_centered(extent)
	_support_copy_button.grab_focus.call_deferred()


func _copy_support_account() -> void:
	if not is_instance_valid(support_dialog) or not support_dialog.visible:
		return
	_support_request += 1
	if OS.has_feature("web"):
		_support_status.text = "Đang sao chép…"
		if _support_browser_callback == null:
			_support_browser_callback = JavaScriptBridge.create_callback(_support_copy_result)
		var browser: JavaScriptObject = JavaScriptBridge.get_interface("window")
		browser._svvSupportCopyResult = _support_browser_callback
		# Call within the button event so browsers can honor user activation.
		# Only report success when the clipboard promise resolves.
		JavaScriptBridge.eval("(async()=>{const id=%d;try{await navigator.clipboard.writeText(%s);window._svvSupportCopyResult(id,true);}catch(e){window._svvSupportCopyResult(id,false);}})()" % [_support_request, JSON.stringify(SUPPORT_ACCOUNT)])
	else:
		DisplayServer.clipboard_set(SUPPORT_ACCOUNT)
		_support_status.text = "Đã sao chép số tài khoản" if DisplayServer.clipboard_get() == SUPPORT_ACCOUNT else "Chưa xác nhận sao chép. Bạn có thể chọn số tài khoản để chép thủ công."


func _support_copy_result(args: Array) -> void:
	if args.size() != 2 or not is_instance_valid(support_dialog) or not support_dialog.visible or int(args[0]) != _support_request:
		return
	_support_status.text = "Đã sao chép số tài khoản" if bool(args[1]) else "Trình duyệt chưa cho phép sao chép. Bạn có thể chọn số tài khoản để chép thủ công."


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

# Controls on different CanvasLayers must be compared in the same viewport
# coordinate space, including canvas translation/scaling (not global_rect).
func _viewport_bounds(control: Control) -> Rect2:
	var canvas_xform: Transform2D = control.get_global_transform_with_canvas()
	var bounds: Rect2 = Rect2(canvas_xform * Vector2.ZERO, Vector2.ZERO)
	bounds = bounds.expand(canvas_xform * Vector2(control.size.x, 0.0))
	bounds = bounds.expand(canvas_xform * Vector2(0.0, control.size.y))
	return bounds.expand(canvas_xform * control.size)


# Only the visible native menu subtree is inspected. In particular, "Free"
# must never be changed globally: it also describes legitimately free items.
func _reported_ui_copy(text: String, party: bool) -> String:
	var result: String = text
	for english in REPORTED_SHOP_COPY:
		result = result.replace(english, REPORTED_SHOP_COPY[english])
	if result == "Shop":
		return "Cửa hàng"
	if result == "Artist Skins":
		return "Trang phục họa sĩ"
	if result == "Party Co-op":
		return "Tổ đội Co-op"
	if party:
		if result in ["Free", "free", "Miễn phí", "miễn phí", "còn trống"]:
			return "Ô trống"
		if result in REPORTED_CHANNEL_TITLES:
			return "Kênh online (không khả dụng)"
		if result == "Đi dạo, trò chuyện và giao dịch với người chơi khác":
			return "Chơi với bạn bè qua Co-op cùng Wi-Fi."
	return result


func _reported_text(control: Control) -> String:
	if control is Label or control is RichTextLabel or control is Button:
		return str(control.get("text"))
	return ""


func _translate_reported_menu(menu: Node) -> void:
	var visible_text: Array[Control] = []
	var party := false
	for node in menu.find_children("*", "Control", true, false):
		var control := node as Control
		if not is_instance_valid(control) or not control.is_visible_in_tree():
			continue
		var raw: String = _reported_text(control)
		if raw.is_empty():
			continue
		visible_text.append(control)
		if raw in REPORTED_PARTY_TITLES or tr(raw) in REPORTED_PARTY_TITLES:
			party = true
	for control in visible_text:
		var raw: String = _reported_text(control)
		var rendered: String = tr(raw)
		var rewritten: String = _reported_ui_copy(raw, party)
		# Some Godot labels keep the translation ID rather than the rendered
		# English/Vietnamese text; only replace when an exact rule matches.
		if rewritten == raw:
			var translated: String = _reported_ui_copy(rendered, party)
			if translated != rendered:
				rewritten = translated
		if rewritten != raw:
			control.set("text", rewritten)
		# Disable the unavailable online channel action only on the observed
		# Party screen and only when its real BaseButton can be identified.
		if party and (raw in REPORTED_CHANNEL_TITLES or rendered in REPORTED_CHANNEL_TITLES):
			var owner: Node = control
			for level in range(4):
				if owner == null or owner == menu:
					break
				if owner is BaseButton:
					(owner as BaseButton).disabled = true
					(owner as BaseButton).tooltip_text = "Kênh online không dùng trong bản offline."
					break
				owner = owner.get_parent()


func _native_toolbar_rects() -> Array[Rect2]:
	var occupied: Array[Rect2] = []
	var world: World = SVVAssistant._world()
	if world == null or world.running:
		return occupied
	# Includes native Shop/talk/menu buttons even when they are on a different
	# CanvasLayer. Ignore controls in other Viewports and our own toolbar.
	for node in get_tree().root.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		if not is_instance_valid(button) or not button.is_visible_in_tree() or toolbar.is_ancestor_of(button) or button.get_viewport() != get_viewport():
			continue
		# Exact observed labels, presentation only: preserve Shop's callback.
		if button is Button and (button.text == "Shop" or tr(button.text) == "Shop"):
			button.text = "Cửa hàng"
		# Exact reported display label only; never translate cosmetic/item names.
		if button is Button and (button.text == "Artist Skins" or tr(button.text) == "Artist Skins"):
			button.text = "Trang phục họa sĩ"
		if button.tooltip_text == "Skins made by artists, no AI" or tr(button.tooltip_text) == "Skins made by artists, no AI":
			button.tooltip_text = "Trang phục do họa sĩ thiết kế, không dùng AI"
		var rect: Rect2 = _viewport_bounds(button)
		if rect.has_area():
			occupied.append(rect.grow(6.0))
	if world.menus != null and is_instance_valid(world.menus._class_win) and world.menus._class_win.is_visible_in_tree():
		occupied.append(_viewport_bounds(world.menus._class_win).grow(6.0))
	return occupied


func _toolbar_slot(screen: Vector2, extent: Vector2, occupied: Array[Rect2], town: bool) -> Vector2:
	# Keep the 64px HTML fullscreen lane. Prefer the same top row as the
	# native town controls. Try other free rows without covering native
	# controls. If no slot fits, leave the native sidebar / L3 menu available.
	var right: float = screen.x - 64.0 - extent.x
	if right < 8.0:
		return Vector2.INF
	var first_y: float = 8.0
	var rows: Array[float] = [first_y]
	for rect in occupied:
		var y: float = maxf(first_y, rect.end.y + 2.0)
		if y + extent.y <= screen.y - 8.0:
			rows.append(y)
	rows.sort()
	# Prefer the right-hand lane throughout; do not jump across the town
	# just because a different native button momentarily appears.
	var columns: Array[float] = [right, maxf(8.0, (screen.x - 64.0 - extent.x) * 0.5), 8.0]
	if town:
		for rect in occupied:
			for x in [rect.end.x + 2.0, rect.position.x - extent.x - 2.0]:
				if x >= 8.0 and x <= right:
					columns.append(x)
	columns.sort()
	columns.reverse()
	# Try the whole top row before moving down, including space just after
	# the native left HUD and before the right HUD.
	for y in rows:
		for x in columns:
			if y + extent.y > screen.y - 8.0:
				continue
			var candidate := Rect2(Vector2(x, y), extent)
			if occupied.all(func(rect): return not candidate.intersects(rect)):
				return candidate.position
	return Vector2.INF


func _layout() -> void:
	var screen: Vector2 = get_viewport().get_visible_rect().size
	if not toolbar.visible:
		return
	var world: World = SVVAssistant._world()
	var town: bool = world != null and world.menus != null and str(world.menus.mode()) in ["town", "closed"]
	var occupied: Array[Rect2] = _native_toolbar_rects()
	var preferred: int = 2 if screen.x < 850.0 else 4
	var layouts: Array[int] = []
	layouts.append(preferred)
	if preferred == 4:
		layouts.append(2)
	layouts.append(1)
	SVVSaveManager.open_button.text = "Sao lưu"
	for columns in layouts:
		toolbar.columns = columns
		for child in toolbar.get_children():
			if child is Button:
				child.custom_minimum_size = Vector2(96, 28)
				child.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		toolbar.reset_size()
		toolbar.size = toolbar.get_combined_minimum_size()
		var extent: Vector2 = _viewport_bounds(toolbar).size
		var slot: Vector2 = _toolbar_slot(screen, extent, occupied, town)
		if slot.is_finite():
			toolbar.position = toolbar.get_canvas_transform().affine_inverse() * slot
			return
	# No safe layout: never place a button over the native Shop or another
	# action. Original sidebar and L3 menu remain accessible.
	toolbar.hide()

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
