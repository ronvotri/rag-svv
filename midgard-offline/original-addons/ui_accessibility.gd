extends Node
## Shared offline toolbar and modal-aware integration with the original gamepad.
## No gameplay bindings or save namespace are replaced.
var toolbar_layer: CanvasLayer
var toolbar: GridContainer
var discord_button: Button
var gift_button: Button
var update_button: Button
var _update_texture: Texture2D
var _gift_texture: Texture2D
var _friend_heart_full: Texture2D
var _friend_heart_empty: Texture2D
var _discord_source: Button
var controller_menu: AcceptDialog
var _controller_menu_active := false
var _controller_menu_was_paused := false
var _fullscreen_menu_allowed: Variant = null
var _elapsed := 0.0
var _web_startup_reported := false
var _reported_copy_elapsed := 0.0
const FRIEND_INTERACTION_GROUP := "svv_friend_interaction"
const FRIEND_OBJECTIVE_GROUP := "svv_friend_objective"
var _friend_input_held: Dictionary = {}
# Exact display phrases reported in the owner's Shop screenshot. Do not
# rewrite item names, payment callbacks, BBCode tags, or the store service.
const REPORTED_SHOP_COPY := {
	"Coming soon: artist skins": "Sắp ra mắt: trang phục từ họa sĩ",
	"Skins hand-drawn by guest artists, no AI.": "Trang phục do họa sĩ cộng tác vẽ tay, không dùng AI.",
	"Most of what you pay for each skin goes to its artist.": "Phần lớn số tiền bạn trả cho mỗi trang phục sẽ đến tay họa sĩ.",
	"Are you an artist and want to collaborate? Write to us on Discord.": "Bạn là họa sĩ và muốn hợp tác? Nhắn tụi mình qua Discord nhé.",
}
const REPORTED_PARTY_TITLES := ["Party Co-op", "Tổ đội Co-op", "Parties (co-op)"]
const W49_ONLINE_HEADINGS := ["Prontera trực tuyến", "Online Prontera", "Prontera online", "Prontera en línea"]
const W49_TEMPLE_TITLES := ["Aruna's Temple", "Đền Aruna"]
const W49_NEARQ_TITLES := ["MVP Rush", "Săn MVP liên tiếp"]
const W49_TEMPLE_COPY := {
	"Aruna's Temple": "Đền Aruna",
	"Preferred:": "Ưu tiên:",
	"Favored:": "Ưa thích:",
	"Rejected:": "Khước từ:",
	"Constancy": "Kiên định",
	"Prayers of:": "Lời cầu nguyện của:",
	"Rebuilding": "Đang trùng tu",
	"The foundations": "Nền móng",
	"Give what you have: each bar fills on its own.": "Dâng những gì bạn có; mỗi thanh tiến độ tăng riêng.",
	"Every offering brings the temple closer to the sky.": "Mỗi lễ vật đưa ngôi đền tiến gần hơn tới thiên giới.",
	"You have ": "Bạn có ",
	"When this tier is done:": "Khi hoàn thành bậc này:",
	"Preferred god prayer:": "Cầu nguyện với thần ưu tiên:",
	"Altar of ": "Bàn thờ ",
	"Awakens at temple tier ": "Thức tỉnh khi đền đạt bậc ",
	"+30% monsters": "+30% số lượng quái",
	"+30% healing received, +30% to your heals and +3 regeneration": "+30% lượng hồi máu nhận được, +30% hiệu quả hồi máu bạn gây ra và +3 hồi phục",
	"+40% damage of your summons and homunculi": "+40% sát thương của sinh vật triệu hồi và Homunculus",
	"+60% altars": "+60% hiệu quả bàn thờ",
}
const W49_NEARQ_COPY := {
	"Beat an MVP on Hell 10 to unlock it.": "Đánh bại một MVP ở độ khó Hell 10 để mở khóa.",
	"Beat an MVP on Hell 15 to unlock it.": "Đánh bại một MVP ở độ khó Hell 15 để mở khóa.",
	"No prizes: just for testing": "Không có thưởng; chỉ dùng để luyện tập.",
	"MVP Rush": "Săn MVP liên tiếp",
	"Eternal Cards": "Thẻ vĩnh cửu",
}
var _party_refresh_queued := false
const REPORTED_CHANNEL_TITLES := ["Xem các kênh", "View channels", "See channels", "Kênh online (không khả dụng)"]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_watch_window)
	get_tree().node_added.connect(_schedule_party_refresh)
	for window in get_tree().root.find_children("*", "Window", true, false):
		_watch_window(window)

func _watch_window(node: Node) -> void:
	if node is Window and not node.has_meta("svv_pad_relay"):
		node.set_meta("svv_pad_relay", true)
		var relay: Node = preload("res://addons/svv_offline/ui_window_input.gd").new()
		node.call_deferred("add_child", relay)

# Native menu controls are built synchronously; inspect them once after
# construction, before the next ordinary input frame. Keep the periodic
# fallback for menus whose contents are reused rather than newly added.
func _schedule_party_refresh(node: Node) -> void:
	if not node is BaseButton and not node is Label:
		return
	if _party_refresh_queued:
		return
	_party_refresh_queued = true
	_refresh_party_menu.call_deferred()

func _refresh_party_menu() -> void:
	_party_refresh_queued = false
	var world: World = SVVAssistant._world()
	if is_instance_valid(world) and not world.running and is_instance_valid(world.menus):
		_translate_reported_menu(world.menus)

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
	_refresh_friend_objectives(world)
	_layout_friend_interactions()
	_reported_copy_elapsed += 0.1
	if _reported_copy_elapsed >= 0.5:
		_reported_copy_elapsed = 0.0
		if is_instance_valid(world) and not world.running and is_instance_valid(world.menus):
			_translate_reported_menu(world.menus)
			var options: Variant = world.menus.get("_options")
			if is_instance_valid(options) and options is Control and options.is_visible_in_tree():
				clean_cloud_options(options)
				var updater := get_node_or_null("/root/SVVClientUpdates")
				if is_instance_valid(updater):
					updater.call("clean_legacy_options", options)
			_retire_online_shop(world)
			_hide_artist_store(world.menus)
	_sync_fullscreen_control(world)
	_report_web_startup(world)
	if not is_instance_valid(toolbar):
		_install_toolbar()
	if not is_instance_valid(toolbar):
		return
	if not is_instance_valid(_discord_source):
		_rebind_publisher()
	toolbar.visible = world != null and world.menus != null and not world.running and not has_modal() and not get_tree().paused
	if toolbar.visible and world.menus != null and not str(world.menus.mode()) in ["closed", "town", "class_select"]:
		toolbar.hide()
	if toolbar.visible and MouseWalk.touch() and str(world.menus.mode()) == "closed" and not is_instance_valid(world.town):
		toolbar.hide()
	if is_instance_valid(gift_button):
		gift_button.visible = world != null and not world.running and world.menus != null and str(world.menus.mode()) == "class_select"
	if is_instance_valid(update_button):
		update_button.visible = native_updater_available() and world != null and not world.running and world.menus != null and str(world.menus.mode()) == "class_select"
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
	gift_button = Button.new()
	gift_button.name = "SVVClassGiftcode"
	gift_button.text = "Giftcode"
	gift_button.tooltip_text = "Nhập mã quà tặng cộng đồng miễn phí"
	gift_button.icon = gift_icon()
	gift_button.add_theme_constant_override("icon_max_width", 18)
	gift_button.focus_mode = Control.FOCUS_ALL
	gift_button.pressed.connect(_open_giftcode)
	SVVAssistant._style_toolbar_button(gift_button)
	gift_button.add_theme_font_size_override("font_size", 12)
	toolbar.add_child(gift_button)
	gift_button.hide()
	update_button = Button.new()
	update_button.name = "SVVClassUpdate"
	update_button.text = "Cập nhật"
	update_button.tooltip_text = "Kiểm tra và tải bản game mới"
	update_button.icon = update_icon()
	update_button.add_theme_constant_override("icon_max_width", 18)
	update_button.focus_mode = Control.FOCUS_ALL
	update_button.pressed.connect(_open_update)
	SVVAssistant._style_toolbar_button(update_button)
	update_button.add_theme_font_size_override("font_size", 12)
	toolbar.add_child(update_button)
	update_button.hide()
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
func _reported_ui_copy(text: String, party: bool, temple: bool = false, nearq: bool = false) -> String:
	var result: String = text
	if temple:
		for english in W49_TEMPLE_COPY:
			result = result.replace(english, W49_TEMPLE_COPY[english])
		# Already-formatted tier counters: retain all digits and decorations.
		if result.begins_with("Tier ") or result.begins_with("Đang trùng tu"):
			result = result.replace("Tier ", "Bậc ").replace(" of ", "/")
	if nearq:
		for english in W49_NEARQ_COPY:
			result = result.replace(english, W49_NEARQ_COPY[english])
	if party and result.begins_with("Tối đa 4 người; ai có tiến trình xa nhất"):
		return "Chọn hoạt động và chơi cùng tổ đội NPC."
	for english in REPORTED_SHOP_COPY:
		result = result.replace(english, REPORTED_SHOP_COPY[english])
	if result in ["Guía, personaje, canales, amigos, opciones y salir", "Guía, personaje, amigos, opciones y salir"]:
		return "Hướng dẫn, nhân vật, bạn bè, tùy chọn và thoát"
	if result == "Se busca":
		return "Đang tuyển"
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
	var temple := false
	var nearq := false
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
		if raw in W49_TEMPLE_TITLES or tr(raw) in W49_TEMPLE_TITLES:
			temple = true
		if raw in W49_NEARQ_TITLES or tr(raw) in W49_NEARQ_TITLES:
			nearq = true
	for control in visible_text:
		if not is_instance_valid(control) or not control.is_visible_in_tree():
			continue
		var raw: String = _reported_text(control)
		var rendered: String = tr(raw)
		if party:
			_rewire_lydia_row(control, menu, raw, rendered)
		# The UI fallback is language-specific; retiring server actions is not.
		if not TranslationServer.get_locale().begins_with("vi"):
			continue
		var rewritten: String = _reported_ui_copy(raw, party, temple, nearq)
		# Some Godot labels keep the translation ID rather than the rendered
		# English/Vietnamese text; only replace when an exact rule matches.
		if rewritten == raw:
			var translated: String = _reported_ui_copy(rendered, party, temple, nearq)
			if translated != rendered:
				rewritten = translated
		if rewritten != raw:
			control.set("text", rewritten)

# Lydia's original native rows are BaseButtons with nested text labels.
# Match the visible party heading first and then exact row titles. Never
# touch the separate NPC activity, wardrobe, or general town menus.
func _rewire_lydia_row(control: Control, menu: Node, raw: String, rendered: String) -> void:
	if raw in W49_ONLINE_HEADINGS or rendered in W49_ONLINE_HEADINGS:
		control.hide()
		return
	var action := ""
	var retire := raw in REPORTED_CHANNEL_TITLES or rendered in REPORTED_CHANNEL_TITLES
	if raw in ["Tạo phòng", "Create room"] or rendered in ["Tạo phòng", "Create room"]:
		action = "host"
	elif raw in ["Tham gia bằng mã", "Join by code"] or rendered in ["Tham gia bằng mã", "Join by code"]:
		action = "join"
	elif raw in ["Tìm party nhanh", "Quick party", "Chơi cùng NPC"] or rendered in ["Tìm party nhanh", "Quick party", "Chơi cùng NPC"]:
		action = "quick"
	if not retire and action.is_empty():
		return
	var owner: Node = control
	for level in range(6):
		if owner == null or owner == menu:
			return
		if owner is BaseButton:
			var button := owner as BaseButton
			if retire:
				_disconnect_service_button(button)
				button.disabled = true
				button.focus_mode = Control.FOCUS_NONE
				button.mouse_filter = Control.MOUSE_FILTER_IGNORE
				button.hide()
				var keep_hidden := Callable(self, "_keep_shop_hidden").bind(button)
				if not button.visibility_changed.is_connected(keep_hidden):
					button.visibility_changed.connect(keep_hidden)
				return
			if not button.has_meta("svv_lydia_local_action"):
				_disconnect_service_button(button)
				button.set_meta("svv_lydia_local_action", action)
				button.pressed.connect(_open_local_party.bind(menu, action))
			button.disabled = false
			if action == "quick":
				control.set("text", "Chơi cùng NPC")
			return
		owner = owner.get_parent()

func _open_local_party(menu: Node, action: String) -> void:
	if is_instance_valid(menu) and menu.has_method("close"):
		menu.call("close")
	get_node("/root/SVVLocalCoop").call_deferred("open_from_lydia", action)


# W48-02: retire exact publisher UI; preserve gameplay stores and local backup.
const CLOUD_HEADINGS := ["Lưu trên đám mây", "Cloud save", "Cloud Save", "Guardado en la nube", "Guardar en la nube"]
const CLOUD_ROWS := [
	["Tài khoản", "Account", "Cuenta"],
	["Tiến trình trên đám mây", "Cloud progress", "Progreso en la nube"],
	["Tôi có mã", "I have a code", "Tengo un código"],
]
const ARTIST_PROMO := ["Coming soon: artist skins", "Sắp ra mắt: trang phục do họa sĩ thiết kế", "Sắp ra mắt: trang phục từ họa sĩ", "Próximamente: skins de artistas"]
const ARTIST_BUTTONS := ["Artist Skins", "Trang phục họa sĩ", "Skins de artistas", "Skins made by artists, no AI", "Trang phục do họa sĩ thiết kế, không dùng AI"]

func gift_icon() -> Texture2D:
	if is_instance_valid(_gift_texture):
		return _gift_texture
	var img := Image.create(32,32,false,Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# High contrast box, lid, ribbons and bow: no imported assets/fonts.
	img.fill_rect(Rect2i(5,13,22,16),Color("#503a31"))
	img.fill_rect(Rect2i(7,15,18,12),Color("#f4c55f"))
	img.fill_rect(Rect2i(3,9,26,7),Color("#503a31"))
	img.fill_rect(Rect2i(5,10,22,5),Color("#ffdf89"))
	img.fill_rect(Rect2i(14,10,4,17),Color("#bf5361"))
	img.fill_rect(Rect2i(8,3,7,6),Color("#bf5361"))
	img.fill_rect(Rect2i(17,3,7,6),Color("#bf5361"))
	img.fill_rect(Rect2i(10,5,4,2),Color("#ffdf89"))
	img.fill_rect(Rect2i(18,5,4,2),Color("#ffdf89"))
	img.fill_rect(Rect2i(14,7,4,3),Color("#e46d7a"))
	_gift_texture = ImageTexture.create_from_image(img)
	return _gift_texture

func native_updater_available() -> bool:
	var updater := get_node_or_null("/root/SVVClientUpdates")
	return is_instance_valid(updater) and bool(updater.call("native_ui_supported"))

func update_icon() -> Texture2D:
	if is_instance_valid(_update_texture):
		return _update_texture
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var ink := Color("#4a7669")
	img.fill_rect(Rect2i(13, 4, 6, 14), ink)
	for y in range(7):
		img.fill_rect(Rect2i(7 + y, 16 + y, 18 - 2 * y, 1), ink)
	img.fill_rect(Rect2i(5, 24, 22, 4), ink)
	_update_texture = ImageTexture.create_from_image(img)
	return _update_texture

func _open_update() -> void:
	if native_updater_available():
		get_node("/root/SVVClientUpdates").open_menu()

func _open_giftcode() -> void:
	var gift := get_node_or_null("/root/SVVGiftcode")
	if is_instance_valid(gift):
		gift.open_menu()

func _exact_ui(raw: String, names: Array) -> bool:
	return raw.strip_edges() in names or tr(raw).strip_edges() in names

func _artist_button(button: BaseButton) -> bool:
	return (button is Button and _exact_ui((button as Button).text, ARTIST_BUTTONS)) or _exact_ui(button.tooltip_text, ARTIST_BUTTONS)

func _disconnect_service_button(button: BaseButton) -> void:
	for connection in button.pressed.get_connections():
		var old: Callable = connection.get("callable", Callable())
		if old.is_valid() and button.pressed.is_connected(old):
			button.pressed.disconnect(old)

# W48-05: the owner removed the entire publisher storefront HUD entry.
# Retain the separate class-select, native town-menu and L3 gift actions.
func _retire_artist_button(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	button.set_meta("svv_online_shop_retired",true)
	_disconnect_service_button(button)
	button.disabled = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.tooltip_text = ""
	if button.visible:
		button.hide()
	var hide_again := Callable(self,"_keep_shop_hidden").bind(button)
	if not button.visibility_changed.is_connected(hide_again):
		button.visibility_changed.connect(hide_again)

func _keep_shop_hidden(button: BaseButton) -> void:
	if is_instance_valid(button) and button.visible:
		button.hide()

func _is_retired_shop_entry(button: BaseButton) -> bool:
	return button.has_meta("svv_online_shop_retired") or button.has_meta("svv_artist_giftcode") or _artist_button(button)

func retire_town_shop(hud: Node, publisher_button: BaseButton = null) -> void:
	if is_instance_valid(publisher_button):
		_retire_artist_button(publisher_button)
	if not is_instance_valid(hud):
		return
	# The native town HUD is not the NPC commerce/menu subtree.
	for node in hud.find_children("*","BaseButton",true,false):
		var button := node as BaseButton
		if _is_retired_shop_entry(button) or (button is Button and _exact_ui((button as Button).text,["Shop","Tienda","Cửa hàng"])):
			_retire_artist_button(button)

func _retire_online_shop(world: World) -> void:
	if not is_instance_valid(world) or world.running or not is_instance_valid(world.menus):
		return
	var town: Variant = world.get("town")
	var mode: String = str(world.menus.mode())
	if is_instance_valid(town) and town is Node and town.is_inside_tree() and mode not in ["login","server_select","class_select","loading"]:
		var hud: Variant = town.get("_hud")
		if is_instance_valid(hud) and hud is Node:
			retire_town_shop(hud)
	# Also cover the native top-row store button in alternate HUD layers.
	# The exact label fallback is restricted to a closed town menu and the
	# top strip. Never match NPC shop windows, Kafra, Emp or the wardrobe.
	if mode in ["closed","town","class_select"]:
		for node in get_tree().root.find_children("*","BaseButton",true,false):
			var button := node as BaseButton
			if not is_instance_valid(button) or button.get_viewport() != get_viewport():
				continue
			if _is_retired_shop_entry(button):
				_retire_artist_button(button)
			elif mode == "closed" and is_instance_valid(town) and button is Button and button.is_visible_in_tree() and _exact_ui((button as Button).text,["Shop","Tienda","Cửa hàng"]) and _viewport_bounds(button).position.y <= 96.0:
				_retire_artist_button(button)

func _cloud_group(node: Node) -> bool:
	var hits := [false,false,false]
	for child in node.find_children("*", "Control", true, false):
		var raw := _reported_text(child as Control)
		for index in range(CLOUD_ROWS.size()):
			if _exact_ui(raw, CLOUD_ROWS[index]):
				hits[index] = true
	return hits.all(func(hit): return hit)

func _hide_cloud_group(group: Control) -> void:
	for node in group.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		_disconnect_service_button(button)
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
	for node in group.find_children("*", "LineEdit", true, false):
		(node as LineEdit).editable = false
	group.hide()
	group.set_meta("svv_offline_cloud_hidden",true)

func clean_cloud_options(scope: Node) -> bool:
	if not is_instance_valid(scope):
		return false
	# Match the exact cloud heading and its adjacent three-row card.
	for node in scope.find_children("*", "Control", true, false):
		var heading := node as Control
		if not heading.is_visible_in_tree() or not _exact_ui(_reported_text(heading), CLOUD_HEADINGS):
			continue
		var branch: Node = heading
		var parent: Node = heading.get_parent()
		for level in range(5):
			if parent == null:
				break
			for sibling in parent.get_children():
				if sibling != branch and sibling is Control and _cloud_group(sibling):
					_hide_cloud_group(sibling as Control)
					heading.hide()
					return true
			if parent == scope:
				break
			branch = parent
			parent = parent.get_parent()
	return false

func _contains_artist_promo(scope: Node) -> bool:
	for child in scope.find_children("*", "Control", true, false):
		var raw: String = _reported_text(child as Control)
		if raw.is_empty():
			continue
		for title in ARTIST_PROMO:
			if title in raw or title in tr(raw):
				return true
	return false

func _hide_artist_store(menu: Node) -> void:
	for node in get_tree().root.find_children("*", "Window", true, false):
		var window := node as Window
		if window.visible and _contains_artist_promo(window):
			window.hide()
			return
	if str(menu.call("mode")) in ["shop","artist_shop","skins_shop"] and _contains_artist_promo(menu):
		menu.call("close")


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
		# Shop retirement is independent of toolbar layout/modal visibility.
		if TranslationServer.get_locale().begins_with("vi"):
			button.tooltip_text = _reported_ui_copy(button.tooltip_text, false)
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
				child.custom_minimum_size = Vector2(100, 44) if MouseWalk.touch() else Vector2(96, 28)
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
		var closet := world.menus._root.find_child("WardrobeTouchWindow", false, false) as Control
		if is_instance_valid(closet) and closet.is_visible_in_tree() and not closet.is_queued_for_deletion():
			return closet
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
	var actions := ["friends", "coop", "save", "events", "giftcode", "options"]
	if native_updater_available():
		actions.insert(actions.size() - 1, "update")
	for action in actions:
		var button := Button.new()
		button.text = {"friends": "Bạn bè", "coop": "Co-op cùng Wi-Fi", "save": "Sao lưu / Nạp save", "events": "Điểm đến", "giftcode": "Giftcode · Nhận quà", "update": "Cập nhật game", "options": "Tùy chọn"}[action]
		button.set_meta("svv_controller_action", action)
		button.custom_minimum_size = Vector2(220, 34 if native_updater_available() else 38)
		button.disabled = action == "events" and not SVVOfflineEvents._in_town()
		button.pressed.connect(_controller_action.bind(action))
		holder.add_child(button)
	get_tree().root.add_child(controller_menu)
	_controller_menu_was_paused = get_tree().paused
	_controller_menu_active = true
	get_tree().paused = true
	var size: Vector2 = get_viewport().get_visible_rect().size
	controller_menu.popup_centered(Vector2i(mini(340, int(size.x - 20)), mini(340 if native_updater_available() else 310, int(size.y - 48))))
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
		"giftcode": get_node("/root/SVVGiftcode").open_menu()
		"update": _open_update()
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
	elif modal.has_meta("svv_closet_close"):
		var close_closet: Callable = modal.get_meta("svv_closet_close")
		if close_closet.is_valid():
			close_closet.call()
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

# W47-06: one contextual adventure action for mouse, touch, keyboard and pad.
# The adapter remains the only owner of quest eligibility and progression.
# W49-02: visible physical quest beacons and camera-relative guidance.
# Attach to actual spawned quest objects, never ordinary loot or speculative
# map coordinates. Collection/quest eligibility remains unchanged.
func mark_friend_objective(adapter: Node, parent: Node3D, title: String, height: float = 1.5, ground_ring: bool = true) -> Node3D:
	if not is_instance_valid(adapter) or not is_instance_valid(parent):
		return null
	var old := parent.get_node_or_null("SVVQuestBeacon") as Node3D
	if is_instance_valid(old):
		return old
	var marker := Node3D.new()
	marker.name = "SVVQuestBeacon"
	marker.set_meta("svv_objective_owner",weakref(adapter))
	marker.set_meta("svv_objective_title",title)
	marker.set_meta("svv_objective_hint_enabled",true)
	parent.add_child(marker)
	marker.add_to_group(FRIEND_OBJECTIVE_GROUP)
	if ground_ring:
		var halo := MeshInstance3D.new()
		halo.name = "QuestHalo"
		var ring := TorusMesh.new()
		ring.inner_radius = 0.63
		ring.outer_radius = 0.85
		ring.rings = 12
		ring.ring_segments = 24
		halo.mesh = ring
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("#ffce52")
		halo.material_override = material
		halo.position.y = 0.12
		marker.add_child(halo)
	var sign := Label3D.new()
	sign.name = "QuestSign"
	sign.text = "! " + title
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 46
	sign.outline_size = 14
	sign.modulate = Color("#ffe391")
	sign.outline_modulate = Color("#281b12")
	sign.pixel_size = 0.010
	sign.no_depth_test = true
	sign.position.y = maxf(1.45,height)
	marker.add_child(sign)
	return marker

func set_friend_objective_hint(parent: Node3D, enabled: bool) -> void:
	if not is_instance_valid(parent):
		return
	var marker := parent.get_node_or_null("SVVQuestBeacon")
	if is_instance_valid(marker):
		marker.set_meta("svv_objective_hint_enabled",enabled)

func _objective_active(marker: Node3D, world: World) -> bool:
	if not is_instance_valid(world) or not world.running or not is_instance_valid(world.run_root) or not world.run_root.is_ancestor_of(marker):
		return false
	if marker.is_queued_for_deletion() or not is_instance_valid(marker.get_parent()) or marker.get_parent().is_queued_for_deletion():
		return false
	var ref: WeakRef = marker.get_meta("svv_objective_owner")
	var adapter: Variant = ref.get_ref()
	if not is_instance_valid(adapter) or adapter.is_queued_for_deletion() or adapter.get("world") != world or str(adapter.get("phase")) in ["idle","failed","ended","friend","chapter_done"]:
		return false
	var panel: Variant = adapter.get("panel")
	return not (is_instance_valid(panel) and panel.has_meta("svv_failure_notice_phase"))

func _refresh_friend_objectives(world: World) -> void:
	for node in get_tree().get_nodes_in_group(FRIEND_OBJECTIVE_GROUP):
		if is_instance_valid(node) and node is Node3D:
			node.visible = _objective_active(node,world)

func _objective_direction(world: World, marker: Node3D) -> String:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera) or not is_instance_valid(world.player):
		return ""
	if camera.is_position_behind(marker.global_position) or camera.is_position_behind(world.player.global_position):
		return ""
	var delta := camera.unproject_position(marker.global_position) - camera.unproject_position(world.player.global_position)
	if not delta.is_finite() or delta.length_squared() < 64.0:
		return ""
	var horizontal := "phải" if delta.x > 0 else "trái"
	var vertical := "dưới" if delta.y > 0 else "trên"
	if absf(delta.x) > absf(delta.y)*2.0:
		return horizontal
	if absf(delta.y) > absf(delta.x)*2.0:
		return vertical
	return vertical + " " + horizontal

func _update_objective_hint(adapter: Node, label: Label, world: World) -> void:
	var nearest: Node3D
	var distance: float = INF
	if is_instance_valid(world) and is_instance_valid(world.player):
		for node in get_tree().get_nodes_in_group(FRIEND_OBJECTIVE_GROUP):
			if not is_instance_valid(node) or not node is Node3D or not node.visible or not node.get_meta("svv_objective_hint_enabled",false):
				continue
			var ref: WeakRef = node.get_meta("svv_objective_owner")
			if ref.get_ref() != adapter:
				continue
			var d: float = world.player.global_position.distance_to(node.global_position)
			if d < distance:
				nearest = node
				distance = d
	label.visible = is_instance_valid(nearest)
	if not label.visible:
		return
	var direction := _objective_direction(world,nearest)
	label.text = "Mục tiêu: %s · %d m" % [str(nearest.get_meta("svv_objective_title")),ceili(distance)]
	if not direction.is_empty():
		label.text += " · " + direction

# W49: actual generated textures, no font or BBCode image dependencies.
func _make_friend_heart(filled: bool) -> Texture2D:
	var pixels := ["............",".###....###.","#####..#####","############","############",".##########.",".##########.","..########..","...######...","....####....",".....##.....","............"]
	var image := Image.create(24,24,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in range(1,11):
		for x in range(12):
			if pixels[y][x] != "#":
				continue
			var edge: bool = x == 0 or x == 11 or pixels[y][x-1] != "#" or pixels[y][x+1] != "#" or pixels[y-1][x] != "#" or pixels[y+1][x] != "#"
			var color: Color = Color("#ffd0dc") if edge else (Color("#f05a82") if filled else Color("#4a3548"))
			image.fill_rect(Rect2i(x*2,y*2,2,2),color)
	return ImageTexture.create_from_image(image)

func friend_heart_texture(filled: bool) -> Texture2D:
	if not is_instance_valid(_friend_heart_full):
		_friend_heart_full = _make_friend_heart(true)
	if not is_instance_valid(_friend_heart_empty):
		_friend_heart_empty = _make_friend_heart(false)
	return _friend_heart_full if filled else _friend_heart_empty

func make_friend_heart_strip(value: int = 0) -> HBoxContainer:
	var strip := HBoxContainer.new()
	strip.name = "FriendHeartStrip"
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation",1)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(10):
		var slot := TextureRect.new()
		slot.name = "Heart"+str(index+1)
		slot.custom_minimum_size = Vector2(12,12)
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(slot)
	set_friend_hearts(strip,value)
	return strip

func set_friend_hearts(strip: HBoxContainer, value: int) -> void:
	if not is_instance_valid(strip):
		return
	var count := clampi(value,0,10)
	if strip.get_meta("svv_heart_count",-1) == count:
		return
	strip.set_meta("svv_heart_count",count)
	for i in range(10):
		var slot := strip.get_child(i) as TextureRect
		slot.texture = friend_heart_texture(i < count)

func register_friend_interaction(panel: PanelContainer, button: Button, job: String = "") -> void:
	button.add_to_group(FRIEND_INTERACTION_GROUP)
	button.set_meta("svv_friend_adapter", weakref(panel.get_parent()))
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = maxf(44.0, button.custom_minimum_size.y)
	if not job.is_empty():
		var strip := make_friend_heart_strip()
		button.get_parent().add_child(strip)
		button.get_parent().move_child(strip,button.get_index())
		button.set_meta("svv_heart_strip",weakref(strip))
		button.set_meta("svv_heart_job",job)
		var objective_hint := Label.new()
		objective_hint.name = "FriendObjectiveHint"
		objective_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		objective_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		objective_hint.add_theme_color_override("font_color",Color("#ffe391"))
		objective_hint.add_theme_color_override("font_outline_color",Color("#281b12"))
		objective_hint.add_theme_constant_override("outline_size",3)
		objective_hint.add_theme_font_size_override("font_size",15)
		objective_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.get_parent().add_child(objective_hint)
		button.get_parent().move_child(objective_hint,button.get_index())
		objective_hint.hide()
	var hint := Label.new()
	hint.text = "E  /  A (nút dưới) · Tương tác"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.get_parent().add_child(hint)
	if MouseWalk.touch():
		hint.hide()
		# Keep the original proximity, disabled state and quest callback.
		button.set_as_top_level(true)
		button.set_meta("svv_mobile_text_scaled", true)
		button.add_theme_font_size_override("font_size", 13)
		button.custom_minimum_size = Vector2(94, 38)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		button.visibility_changed.connect(func():
			hint.visible = button.visible
		)
		hint.visible = button.visible
	# Explicit viewport geometry: a CanvasLayer is not a Control parent.
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.grow_vertical = Control.GROW_DIRECTION_END
	_layout_friend_panel(panel)

func _layout_friend_panel(panel: PanelContainer) -> void:
	var view := panel.get_viewport_rect()
	var extent := view.size
	if extent.x <= 0.0 or extent.y <= 0.0:
		return
	var width := minf(350.0, extent.x * 0.84)
	panel.size = Vector2(width, 0.0)
	var height := panel.size.y
	var left := maxf(0.0, (extent.x - panel.size.x) * 0.5)
	var top := clampf(extent.y * 0.88 - height, 0.0, maxf(0.0, extent.y - height))
	if MouseWalk.touch():
		top = maxf(0, extent.y - height - 60)
	panel.position = view.position + Vector2(left, top)

func _layout_friend_interactions() -> void:
	for node in get_tree().get_nodes_in_group(FRIEND_INTERACTION_GROUP):
		if node is Button and is_instance_valid(node.get_parent()) and node.get_parent().get_parent() is PanelContainer:
			var panel := node.get_parent().get_parent() as PanelContainer
			if panel.is_visible_in_tree():
				if MouseWalk.touch() and node.visible:
					var w: World = SVVAssistant._world()
					if is_instance_valid(w) and is_instance_valid(w.mouse_walk):
						var stick := w.mouse_walk.cam_stick_center()
						var radius := float(w.mouse_walk.call("_svv_visible_stick_radius")) if w.mouse_walk.has_method("_svv_visible_stick_radius") else 34.0
						var view := panel.get_viewport_rect().size
						node.size = Vector2(clampf(view.x * 0.18, 100, 138), 38)
						node.position = Vector2(clampf(stick.x - node.size.x * 0.5, 6, view.x - node.size.x - 6),
							maxf(4, stick.y - radius - node.size.y - 10)).round()
				var ref: Variant = node.get_meta("svv_heart_strip") if node.has_meta("svv_heart_strip") else null
				var adapter := panel.get_parent()
				if ref is WeakRef and is_instance_valid(adapter):
					var strip := ref.get_ref() as HBoxContainer
					var state: Variant = adapter.get("state")
					if is_instance_valid(strip) and state is Dictionary:
						var friends: Variant = state.get("friends",{})
						var row: Variant = friends.get(str(node.get_meta("svv_heart_job","")),{}) if friends is Dictionary else {}
						set_friend_hearts(strip,clampi(floori(float(row.get("points",0))/10.0),0,10) if row is Dictionary else 0)
				var objective_hint := panel.find_child("FriendObjectiveHint",true,false) as Label
				if is_instance_valid(objective_hint) and is_instance_valid(adapter):
					_update_objective_hint(adapter,objective_hint,SVVAssistant._world())
				_layout_friend_panel(panel)

# Expire the terminal failure notice in ten real seconds without touching
# the checkpoint. Repeated callbacks never extend the timeout.
func expire_friend_failure(panel: PanelContainer, failed_phase: String = "failed") -> void:
	if not is_instance_valid(panel) or not panel.visible or panel.has_meta("svv_failure_notice_phase"):
		return
	panel.set_meta("svv_failure_notice_phase",failed_phase)
	var ref := weakref(panel)
	get_tree().create_timer(10.0,true,false,true).timeout.connect(func():
		var notice := ref.get_ref() as PanelContainer
		if not is_instance_valid(notice):
			return
		var adapter := notice.get_parent()
		if is_instance_valid(adapter) and str(adapter.get("phase")) == failed_phase:
			notice.hide()
		else:
			notice.remove_meta("svv_failure_notice_phase")
	)

# Only the UI expires; preserve the quest receipt, native guest and hearts.
func expire_friend_completion(panel: PanelContainer) -> void:
	if not is_instance_valid(panel):
		return
	var ref := weakref(panel)
	get_tree().create_timer(4.0, true, false, true).timeout.connect(func():
		var notice := ref.get_ref() as PanelContainer
		if not is_instance_valid(notice):
			return
		var adapter := notice.get_parent()
		if is_instance_valid(adapter) and str(adapter.get("phase")) in ["friend", "chapter_done"]:
			notice.hide()
	)


func _friend_action(world: World) -> Button:
	if not is_instance_valid(world) or not world.running or get_tree().paused or has_modal() or window_modal_open():
		return null
	if not is_instance_valid(world.player) or world.player.downed:
		return null
	if world.menus != null and str(world.menus.mode()) != "closed":
		return null
	var selected: Button = null
	for node in get_tree().get_nodes_in_group(FRIEND_INTERACTION_GROUP):
		var button := node as Button
		if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
			continue
		var ref: WeakRef = button.get_meta("svv_friend_adapter", null)
		var adapter: CanvasLayer = ref.get_ref() as CanvasLayer if ref != null else null
		if not is_instance_valid(adapter) or not adapter.visible or adapter.get("world") != world or str(adapter.get("phase")) in ["idle", "failed", "ended"]:
			continue
		# The normal scheduler owns only one encounter. Never guess if multiple
		# live actions exist, or dispatch one belonging to a stale run.
		if selected != null:
			return null
		selected = button
	return selected

func try_friend_interaction(event: InputEvent, world: World) -> bool:
	var id := ""
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		id = "pad:%d" % event.device
	elif event is InputEventKey and (event.physical_keycode == KEY_E or event.keycode == KEY_E) and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		id = "keyboard:%d" % event.device
	else:
		return false
	# Consume the matching release only if we owned its press. Holding A/E
	# cannot trigger the next phase automatically. Leave unrelated input alone.
	if not event.is_pressed():
		return _friend_input_held.erase(id)
	if _friend_input_held.has(id):
		return true
	if event.is_echo():
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return false
	var button := _friend_action(world)
	if button == null:
		return false
	_friend_input_held[id] = true
	button.pressed.emit()
	return true
