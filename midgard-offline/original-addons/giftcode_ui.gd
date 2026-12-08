extends Node
## Local-only gift entry. Never connected to a network or a payment service.
const Rules = preload("giftcode_rules.gd")
var dialog: AcceptDialog
var code_field: LineEdit
var redeem_button: Button
var status: Label
var keypad: GridContainer
var keypad_toggle: Button
var busy := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _safe() -> bool:
	var w: World = SVVAssistant._world()
	var coop := get_node_or_null("/root/SVVLocalCoop")
	var activities := get_node_or_null("/root/SVVCoopActivities")
	var importer := get_node_or_null("/root/SVVSaveManager")
	return is_instance_valid(w) and not w.running and w.net.mode == "" and coop != null and coop.get("active") == false and activities != null and activities.get("pending") == false and activities.get("active") == false and not bool(activities.call("has_pending_reward")) and importer != null and importer.get("import_in_progress") == false and Save._name in ["profile_offline","profile_offline_test"]

func open_menu() -> void:
	if not is_instance_valid(dialog):
		_build()
	if dialog.visible:
		return
	code_field.clear()
	keypad.hide()
	keypad_toggle.text = "Bàn phím tay cầm"
	status.text = "Nhập mã cộng đồng miễn phí. Mỗi mã chỉ nhận một lần trên mỗi Save."
	redeem_button.disabled = not _safe()
	if redeem_button.disabled:
		status.text = "Hãy về thị trấn hoặc màn chọn nhân vật, rời phòng Co-op trước khi nhận quà."
	var screen := get_viewport().get_visible_rect().size
	dialog.popup_centered(Vector2i(mini(410, maxi(270, int(screen.x - 24))), mini(235, maxi(180, int(screen.y - 24)))))
	keypad_toggle.grab_focus.call_deferred()

func _build() -> void:
	dialog = AcceptDialog.new()
	dialog.name = "SVVGiftcodeDialog"
	dialog.title = "Giftcode · Nhận quà"
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.get_ok_button().text = "Đóng"
	add_child(dialog)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	dialog.add_child(body)
	code_field = LineEdit.new()
	code_field.name = "GiftcodeInput"
	code_field.placeholder_text = "Nhập hoặc dán Giftcode"
	code_field.max_length = 64
	code_field.custom_minimum_size.y = 40
	code_field.virtual_keyboard_enabled = true
	code_field.text_submitted.connect(func(_value: String): _redeem())
	body.add_child(code_field)
	redeem_button = Button.new()
	redeem_button.text = "Nhận quà"
	redeem_button.custom_minimum_size.y = 42
	redeem_button.pressed.connect(_redeem)
	body.add_child(redeem_button)
	keypad_toggle = Button.new()
	keypad_toggle.text = "Bàn phím tay cầm"
	keypad_toggle.custom_minimum_size.y = 34
	keypad_toggle.pressed.connect(_toggle_keypad)
	body.add_child(keypad_toggle)
	keypad = GridContainer.new()
	keypad.columns = 8
	keypad.add_theme_constant_override("h_separation", 2)
	keypad.add_theme_constant_override("v_separation", 2)
	body.add_child(keypad)
	var chars := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"
	for i in range(chars.length()):
		var key := Button.new()
		key.text = chars.substr(i,1)
		key.custom_minimum_size = Vector2(30,29)
		key.pressed.connect(_key.bind(key.text))
		keypad.add_child(key)
	var erase := Button.new()
	erase.text = "Xóa"
	erase.custom_minimum_size.y = 29
	erase.pressed.connect(_key.bind(""))
	keypad.add_child(erase)
	keypad.hide()
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)

func _toggle_keypad() -> void:
	keypad.visible = not keypad.visible
	keypad_toggle.text = "Ẩn bàn phím" if keypad.visible else "Bàn phím tay cầm"
	if keypad.visible:
		(keypad.get_child(0) as Button).grab_focus.call_deferred()

func _key(character: String) -> void:
	if character.is_empty():
		code_field.text = code_field.text.substr(0,maxi(0,code_field.text.length()-1))
	elif code_field.text.length() < code_field.max_length:
		code_field.text += character
	code_field.caret_column = code_field.text.length()

func _reward_text(reward: Dictionary) -> String:
	var parts: Array[String] = ["%d Zeny" % int(reward.zeny)]
	for item in reward.materials:
		parts.append("%d %s" % [int(reward.materials[item]), Rules.MATERIAL_NAMES[item]])
	return ", ".join(parts)

func _redeem() -> void:
	if busy or not is_instance_valid(dialog) or not dialog.visible:
		return
	if not _safe():
		status.text = "Hãy rời trận/phòng Co-op hoặc chờ hoàn tất lưu dữ liệu."
		return
	busy = true
	redeem_button.disabled = true
	var result := Rules.settle(Save, code_field.text)
	if result.get("ok",false):
		status.text = "Đã nhận: " + _reward_text(result.reward)
		code_field.clear()
		keypad.hide()
		keypad_toggle.text = "Bàn phím tay cầm"
		keypad_toggle.grab_focus.call_deferred()
	else:
		status.text = {
			"unknown_code":"Mã không hợp lệ.",
			"already_claimed":"Save này đã nhận mã đó rồi.",
			"balance_limit":"Ví Zeny đã đạt giới hạn.",
			"material_limit":"Kho nguyên liệu đã đạt giới hạn hoặc không hợp lệ.",
			"invalid_receipts":"Biên nhận Giftcode không hợp lệ. Hãy sao lưu Save và báo lỗi.",
		}.get(str(result.get("reason","")), "Chưa thể lưu quà. Hãy thử lại sau.")
	redeem_button.disabled = false
	busy = false
