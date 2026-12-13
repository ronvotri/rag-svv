extends Node
## Native: six-digit LAN pairing. Web: manual two-way WebRTC fallback.
## Host must remain open. No Internet signaling, STUN/TURN or account.
const Code = preload("res://addons/svv_offline/local_coop_code.gd")
const Lan = preload("res://addons/svv_offline/local_lan_pairing.gd")
const BossCards = preload("res://addons/svv_offline/boss_card_picker.gd")
signal status_changed
var active := false
var role := ""
var room := ""
var rtc: WebRTCMultiplayerPeer
var connections: Dictionary = {}
var pending: Dictionary = {}
var output_code := ""
var status := "Cùng Wi-Fi · tối đa 4 người · NPC lấp chỗ trống."
var _world_ref: World
var _client_attached := false
var _joining_class := ""
var dialog: AcceptDialog
var input_box: TextEdit
var output_box: TextEdit
var status_label: Label
var roster_label: Label
var build_picker: OptionButton
var boss_picker: BossCards
var _boss_form := false
var _build_labels: Array[String] = []
var buttons: Dictionary = {}
var _join_form := false
var _activity_form := false
var _action_rows: Array[Container] = []
var _step_note: Label
var _clock := 0.0
var _file: FileDialog
var _file_save := false
var _browser_file_callback: JavaScriptObject
var lan: Lan
var _manual_form := false
var short_input: LineEdit
var short_label: Label
var short_pad: GridContainer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	lan = Lan.new(self)
	_manual_form = OS.has_feature("web")
	_bind_activities.call_deferred()

func _bind_activities() -> void:
	var activities: Node = get_node_or_null("/root/SVVCoopActivities")
	if activities != null and not activities.status_changed.is_connected(_say):
		activities.status_changed.connect(_say)

func _say(line: String) -> void:
	status = line
	if is_instance_valid(status_label):
		status_label.text = status
	status_changed.emit()

func _world() -> World:
	return SVVAssistant._world()

func room_ready() -> bool:
	return active and role == "host" and pending.is_empty() and is_instance_valid(_world_ref) \
		and connections.size() == _world_ref.net.ready_peers().size()

func _class_id(world: World) -> String:
	var cid: String = str(world.get_meta("svv_offline_town_class", "swordsman"))
	return cid if GameData.CLASSES.has(cid) and Save.class_unlocked(cid) else "swordsman"

func _can_enter() -> bool:
	var world: World = _world()
	var activities: Node = get_node_or_null("/root/SVVCoopActivities")
	if activities != null and (activities.active or activities.pending):
		_say("Chờ hoạt động hiện tại kết thúc trước khi đổi phòng.")
		return false
	if not is_instance_valid(world) or world.running or world.net.mode != "" or RunSave.exists():
		_say("Về thị trấn và kết thúc lượt đang lưu trước khi ghép phòng; tiến trình được giữ nguyên.")
		return false
	return true

func create_room() -> bool:
	if active or not _can_enter():
		return false
	rtc = WebRTCMultiplayerPeer.new()
	if rtc.create_server() != OK:
		_say("Thiết bị chưa hỗ trợ WebRTC. Kiểm tra bản cài extension.")
		return false
	_world_ref = _world()
	if not _world_ref.net.host(0, rtc):
		rtc.close()
		_say("Không mở được phòng Co-op. Hãy về Prontera rồi thử lại.")
		return false
	role = "host"
	room = Crypto.new().generate_random_bytes(16).hex_encode()
	active = true
	_world_ref.net.update_class(_class_id(_world_ref))
	if not OS.has_feature("web") and lan.start_host():
		_manual_form = false
		_say("Đã tạo phòng. Gửi mã 6 số cho bạn cùng Wi-Fi rồi giữ game mở.")
	else:
		_manual_form = true
		_say("Ghép thủ công: tạo lời mời riêng cho từng bạn. Bản Web dùng mã/tệp hai chiều.")
	return true

func join_short(value: String) -> bool:
	if active or not _can_enter() or OS.has_feature("web"):
		return false
	if not Lan.valid_code(value.strip_edges()):
		_say("Nhập đúng 6 chữ số trên màn hình chủ phòng.")
		return false
	if not lan.search(value.strip_edges()):
		_say("Chưa mở được kết nối Wi-Fi. Có thể dùng ghép thủ công.")
		return false
	_say("Đang tìm phòng trong Wi-Fi… Không cần gửi mã phản hồi.")
	return true

func invite() -> bool:
	if not active or role != "host" or _world_ref.running:
		return false
	var activities: Node = get_node_or_null("/root/SVVCoopActivities")
	if activities != null and (activities.active or activities.pending):
		_say("Đội đã chốt để vào hoạt động. Hãy hoàn thành hoặc hủy trước khi mời thêm.")
		return false
	if not pending.is_empty():
		_say("Ghép xong hoặc hủy lời mời hiện tại trước khi mời thêm.")
		return false
	var peer_id := 2
	while connections.has(peer_id) and peer_id <= 4:
		peer_id += 1
	if peer_id > 4:
		_say("Phòng đủ 4 người.")
		return false
	pending = {"protocol": Code.PROTOCOL, "build": Code.build_id(), "kind": "offer", "room": room, "peer": peer_id,
		"nonce": Crypto.new().generate_random_bytes(16).hex_encode(),
		"expires": int(Time.get_unix_time_from_system()) + Code.TTL, "candidates": [], "description": {}}
	if not _new_connection(peer_id):
		pending.clear()
		return false
	if (connections[peer_id] as WebRTCPeerConnection).create_offer() != OK:
		_cancel_pending()
		return false
	_say("Đang tạo lời mời Wi-Fi…")
	return true

func join_offer(code: String) -> bool:
	if active or not _can_enter():
		return false
	var offer: Dictionary = Code.decode(code, "offer")
	if offer.is_empty():
		_say("Lời mời sai, khác phiên bản hoặc đã quá 2 phút. Hãy tạo lời mời mới.")
		return false
	rtc = WebRTCMultiplayerPeer.new()
	if rtc.create_client(int(offer.peer)) != OK:
		return false
	_world_ref = _world()
	_joining_class = _class_id(_world_ref)
	role = "client"
	room = str(offer.room)
	pending = offer.duplicate(true)
	pending.kind = "answer"
	pending.description = {}
	pending.candidates = []
	active = true
	_client_attached = false
	if not _new_connection(1) or not _apply_description(connections[1], offer):
		leave_room()
		_say("Không thể đọc lời mời trên thiết bị này.")
		return false
	# Attach while CONNECTING, before any poll emits peer_connected(1).
	# SceneMultiplayer needs that event to initialize RPC peer authentication.
	# The native welcome timer starts only after transport connectivity.
	_client_attached = _world_ref.net.join("Wi-Fi", 0, _joining_class, rtc)
	if not _client_attached:
		leave_room()
		return false
	_say("Đang ghép vào tổ đội…" if lan.joining() else "Đang tạo phản hồi. Gửi phản hồi lại cho chủ phòng.")
	return true

func accept_answer(code: String) -> bool:
	if role != "host" or pending.is_empty() or pending.get("accepted", false):
		return false
	var answer: Dictionary = Code.decode(code, "answer")
	if answer.is_empty() or not Code.matches(answer, pending):
		_say("Phản hồi sai phòng, sai lời mời hoặc hết hạn.")
		return false
	var id: int = int(pending.peer)
	if not connections.has(id) or not _apply_description(connections[id], answer):
		return false
	pending["accepted"] = true
	output_code = ""
	_say("Đã nhận phản hồi. Đang kết nối trực tiếp…")
	return true

func _new_connection(id: int) -> bool:
	if not OS.has_feature("web") and not GDExtensionManager.is_extension_loaded("res://addons/webrtc_native/webrtc_native.gdextension"):
		GDExtensionManager.load_extension("res://addons/webrtc_native/webrtc_native.gdextension")
	var pc: WebRTCPeerConnection = WebRTCPeerConnection.new()
	if pc.initialize({"iceServers": []}) != OK or rtc.add_peer(pc, id) != OK:
		pc.close()
		_say("Thiếu WebRTC native hoặc trình duyệt không hỗ trợ. Không có kết nối máy chủ thay thế.")
		return false
	connections[id] = pc
	pc.session_description_created.connect(_description.bind(id))
	pc.ice_candidate_created.connect(_candidate.bind(id))
	return true

func _description(type: String, sdp: String, id: int) -> void:
	if pending.is_empty() or not connections.has(id):
		return
	var pc: WebRTCPeerConnection = connections[id]
	if pc.set_local_description(type, sdp) != OK:
		_cancel_pending()
		_say("Không tạo được mô tả kết nối.")
		return
	pending.description = {"type": type, "sdp": sdp}

func _candidate(media: String, index: int, candidate: String, id: int) -> void:
	if not pending.is_empty() and connections.has(id) and pending.candidates.size() < 64:
		pending.candidates.append([media, index, candidate])

func _apply_description(pc: WebRTCPeerConnection, message: Dictionary) -> bool:
	if pc.set_remote_description(str(message.description.type), str(message.description.sdp)) != OK:
		return false
	for c in message.candidates:
		if pc.add_ice_candidate(str(c[0]), int(c[1]), str(c[2])) != OK:
			return false
	return true

func _cancel_pending() -> void:
	if lan != null:
		lan.cancel_exchange()
	if not pending.is_empty():
		var id: int = int(pending.peer) if role == "host" else 1
		if connections.has(id):
			rtc.remove_peer(id)
			(connections[id] as WebRTCPeerConnection).close()
			connections.erase(id)
	pending.clear()
	output_code = ""

func leave_room() -> void:
	# Native NetSync handles abandoned runs. Never convert a disconnected client
	# into a solo victory or write another user's profile.
	if is_instance_valid(_world_ref) and _world_ref.net.mode != "":
		if _world_ref.running:
			_say("Hãy kết thúc hoặc rời trận trong menu game trước khi đóng phòng.")
			return
		_world_ref.net.leave()
	if lan != null:
		lan.stop()
	if rtc != null:
		rtc.close()
	connections.clear()
	pending.clear()
	output_code = ""
	room = ""
	role = ""
	active = false
	_client_attached = false
	_say("Đã rời phòng. Save cá nhân được giữ trên thiết bị này.")

func _process(delta: float) -> void:
	if lan != null and not OS.has_feature("web"):
		lan.poll(delta)
	if active:
		if not is_instance_valid(_world_ref):
			if rtc != null:
				rtc.close()
			active = false
			role = ""
			connections.clear()
			pending.clear()
			lan.stop()
			_say("Cảnh đã tải lại; phòng đã đóng. Hãy ghép lại.")
		elif role == "host" or _client_attached:
			if _world_ref.net.mode == "":
				leave_room()
		if not pending.is_empty():
			var id: int = int(pending.peer) if role == "host" else 1
			if int(Time.get_unix_time_from_system()) > int(pending.expires):
				if role == "client":
					leave_room()
				else:
					_cancel_pending()
				_say("Lời mời hết hạn. Có thể tạo lời mời mới.")
			elif connections.has(id):
				var pc: WebRTCPeerConnection = connections[id]
				if pc.get_connection_state() == WebRTCPeerConnection.STATE_CONNECTED and role == "host":
					pending.clear()
					output_code = ""
					_say("Bạn đã vào phòng. Có thể mời thêm hoặc bắt đầu.")
				elif role == "client" and _client_attached and _world_ref.net._welcomed:
					pending.clear()
					output_code = ""
					_say("Đã kết nối. Chờ chủ phòng chọn hoạt động.")
				elif pc.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE and not pending.description.is_empty() and output_code.is_empty() and not pending.get("accepted", false):
					output_code = Code.encode(pending)
					if lan.joining() or (lan.hosting() and not _manual_form):
						_say("Đang ghép tự động trong Wi-Fi…")
					else:
						_say("Gửi lời mời cho bạn." if role == "host" else "Gửi phản hồi này lại cho chủ phòng; giữ game mở.")
	_clock += delta
	if _clock >= 0.25:
		_clock = 0.0
		_refresh_ui()

func _start(kind: String) -> void:
	if lan != null and lan.joining():
		_say("Chờ ghép phòng xong trước khi chọn hoạt động.")
		return
	var world: World = _world()
	if not is_instance_valid(world) or world.running or world.net.is_client() or not pending.is_empty():
		_say("Chỉ chủ phòng bắt đầu khi ghép xong và chưa có trận đang chạy.")
		return
	if active and not room_ready():
		_say("Chờ mọi người hoàn tất vào phòng trước khi bắt đầu.")
		return
	if kind == "adventure":
		if not active or role != "host" or world.net.ready_peers().is_empty():
			_say("Chờ ít nhất một người bạn kết nối xong để bắt đầu phiêu lưu co-op.")
			return
		var cid: String = _class_id(world)
		dialog.hide()
		world.menus.show_loading(func(): world.start_run(cid, true), [str(world.stage.map)])
	else:
		var activities: Node = get_node_or_null("/root/SVVCoopActivities")
		if activities == null:
			_say("Bản cài thiếu bộ hoạt động co-op.")
			return
		var chosen: String = boss_picker.selected_id() if kind == "world_boss" else "baphomet"
		if chosen.is_empty():
			_say("Hãy chọn boss trước.")
			return
		var index: int = build_picker.selected if active else activities._quick_build_index(world)
		if activities.start_activity(kind, chosen, index):
			dialog.hide()
			_boss_form = false

func _button(row: Container, key: String, text: String, callback: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, 38)
	b.pressed.connect(callback)
	row.add_child(b)
	buttons[key] = b

func open_menu() -> void:
	if not is_instance_valid(dialog):
		_build_ui()
	_refresh_ui()
	var size: Vector2 = get_viewport().get_visible_rect().size
	if not active:
		_join_form = false
		_manual_form = OS.has_feature("web")
		_activity_form = false
		_boss_form = false
	dialog.popup_centered(Vector2i(mini(520, int(size.x - 20)), mini(330, int(size.y - 52))))
	_refresh_ui()

# Lydia enters the same offline controller as Friends and L3.
# A rejected host attempt leaves the dialog open with the reason.
func open_from_lydia(action: String) -> void:
	open_menu()
	if not active:
		match action:
			"host":
				_set_join_form(false)
				create_room()
			"join":
				_set_join_form(true)
			"quick":
				_set_activity_form(true)
	_refresh_ui()

func _set_join_form(open: bool) -> void:
	if not open and lan != null and lan.joining() and not active:
		lan.stop()
	_join_form = open
	_activity_form = false
	_boss_form = false
	if open:
		input_box.clear()
		short_input.clear()
	_refresh_ui()

func _set_manual(open: bool) -> void:
	if lan != null and lan.joining():
		lan.stop()
	_manual_form = open or OS.has_feature("web")
	_refresh_ui()

func _set_activity_form(open: bool) -> void:
	_activity_form = open
	_join_form = false
	_boss_form = false
	_refresh_ui()

func _set_boss_form(open: bool) -> void:
	_boss_form = open
	if open:
		var world: World = _world()
		boss_picker.fit_width(float(dialog.size.x - 48))
		boss_picker.configure(world)
	_refresh_ui()
	if open and boss_picker.has_selection():
		boss_picker.cards[boss_picker.selected].grab_focus.call_deferred()

func _focus_visible_action() -> void:
	var focus: Control = dialog.gui_get_focus_owner()
	if is_instance_valid(focus) and focus.is_visible_in_tree() and (not focus is BaseButton or not (focus as BaseButton).disabled):
		return
	for key in ["host", "choose_join", "join_short", "paste_short", "join", "invite", "copy_short", "copy", "answer", "activities", "adventure", "festival", "world_boss", "cancel", "leave", "back_join", "back_activities", "back_boss", "confirm_boss", "manual", "simple"]:
		var button: Button = buttons[key]
		if button.is_visible_in_tree() and not button.disabled:
			button.grab_focus.call_deferred()
			return
	dialog.get_ok_button().grab_focus.call_deferred()

func _build_ui() -> void:
	dialog = AcceptDialog.new()
	dialog.title = "Tổ đội Wi-Fi"
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.get_ok_button().text = "Đóng"
	add_child(dialog)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.offset_bottom = -48
	dialog.add_child(scroll)
	scroll.set_meta("svv_scroll_focus", true)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status_label)
	var row := HFlowContainer.new()
	col.add_child(row)
	_action_rows.append(row)
	_button(row, "host", "Tạo phòng", func(): create_room())
	_button(row, "choose_join", "Vào phòng bạn bè", _set_join_form.bind(true))
	_button(row, "manual", "Ghép thủ công (Web)", _set_manual.bind(true))
	_button(row, "simple", "Dùng mã 6 số", _set_manual.bind(false))
	_button(row, "invite", "Mời thêm bạn", func(): invite())
	_button(row, "cancel", "Hủy lời mời", func():
		if role == "client":
			leave_room()
		else:
			_cancel_pending())
	_button(row, "leave", "Rời / Đóng phòng", func():
		_activity_form = false
		leave_room())
	short_label = Label.new()
	short_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	short_label.add_theme_font_size_override("font_size", 32)
	col.add_child(short_label)
	short_input = LineEdit.new()
	short_input.placeholder_text = "Mã phòng: 6 chữ số"
	short_input.max_length = 6
	short_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	short_input.text_changed.connect(func(_value: String): _refresh_ui())
	short_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	short_input.focus_mode = Control.FOCUS_CLICK
	short_input.custom_minimum_size = Vector2(230, 44)
	short_input.add_theme_font_size_override("font_size", 24)
	short_input.text_submitted.connect(func(value: String): join_short(value))
	col.add_child(short_input)
	short_pad = GridContainer.new()
	short_pad.columns = 6
	short_pad.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(short_pad)
	for digit in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "Xóa"]:
		var key := Button.new()
		key.text = digit
		key.custom_minimum_size = Vector2(50, 34)
		key.pressed.connect(func():
			if digit == "⌫":
				short_input.text = short_input.text.left(maxi(0, short_input.text.length() - 1))
			elif digit == "Xóa":
				short_input.clear()
			elif short_input.text.length() < 6:
				short_input.text += digit
			_refresh_ui())
		short_pad.add_child(key)
	row = HFlowContainer.new()
	col.add_child(row)
	_action_rows.append(row)
	_button(row, "join_short", "Vào phòng", func(): join_short(short_input.text))
	_button(row, "paste_short", "Dán 6 số", func():
		short_input.text = DisplayServer.clipboard_get().strip_edges().left(6)
		_refresh_ui())
	_button(row, "back_join", "Quay lại", _set_join_form.bind(false))
	_button(row, "copy_short", "Chép mã 6 số", func(): DisplayServer.clipboard_set(lan.code))
	input_box = TextEdit.new()
	# D-pad navigation skips the code editor; paste/file buttons remain usable
	# with a controller. Mouse/touch can still edit the invitation directly.
	input_box.focus_mode = Control.FOCUS_CLICK
	input_box.placeholder_text = "Dán lời mời hoặc phản hồi của bạn vào đây"
	input_box.custom_minimum_size.y = 80
	input_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	col.add_child(input_box)
	row = HFlowContainer.new()
	col.add_child(row)
	_action_rows.append(row)
	_button(row, "join", "Xác nhận lời mời", func(): join_offer(input_box.text))
	_button(row, "answer", "Nhận phản hồi", func(): accept_answer(input_box.text))
	_button(row, "paste", "Dán", _paste)
	_button(row, "load", "Đọc tệp .txt", func(): _open_file(false))
	output_box = TextEdit.new()
	output_box.focus_mode = Control.FOCUS_NONE
	output_box.editable = false
	output_box.placeholder_text = "Lời mời / phản hồi sẽ xuất hiện ở đây"
	output_box.custom_minimum_size.y = 80
	output_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	col.add_child(output_box)
	row = HFlowContainer.new()
	col.add_child(row)
	_action_rows.append(row)
	_button(row, "copy", "Chép mã gửi bạn", func(): DisplayServer.clipboard_set(output_code))
	_button(row, "save", "Lưu tệp .txt", func(): _open_file(true))
	roster_label = Label.new()
	roster_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(roster_label)
	row = HFlowContainer.new()
	col.add_child(row)
	_action_rows.append(row)
	_button(row, "activities", "Chọn hoạt động", _set_activity_form.bind(true))
	_button(row, "back_activities", "Quay lại tổ đội", _set_activity_form.bind(false))
	build_picker = OptionButton.new()
	build_picker.fit_to_longest_item = false
	build_picker.clip_text = true
	col.add_child(build_picker)
	boss_picker = BossCards.new()
	boss_picker.hide()
	col.add_child(boss_picker)
	boss_picker.selection_changed.connect(func(_index: int): _refresh_ui())
	row = HFlowContainer.new()
	col.add_child(row)
	_action_rows.append(row)
	_button(row, "adventure", "Phiêu lưu", _start.bind("adventure"))
	_button(row, "festival", "Emp · 60 giây", _start.bind("festival"))
	_button(row, "world_boss", "Săn World Boss", _set_boss_form.bind(true))
	_button(row, "back_boss", "Chọn hoạt động khác", _set_boss_form.bind(false))
	_button(row, "confirm_boss", "Vào trận", _start.bind("world_boss"))
	_step_note = Label.new()
	_step_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_step_note)

func _refresh_ui() -> void:
	if not is_instance_valid(dialog) or not dialog.visible:
		return
	status_label.text = status
	if output_box.text != output_code:
		output_box.text = output_code
	var host: bool = active and role == "host"
	var manual: bool = OS.has_feature("web") or _manual_form
	var running: bool = is_instance_valid(_world_ref) and _world_ref.running
	var waiting: bool = not pending.is_empty()
	if active:
		_join_form = false
	if waiting or (active and not host):
		_activity_form = false
		_boss_form = false
	var joining: bool = not active and _join_form
	var answering: bool = manual and host and waiting and not pending.get("accepted", false) and not output_code.is_empty()
	var sharing: bool = manual and waiting and not output_code.is_empty()
	var can_choose: bool = not joining and not waiting and not running and (not active or (host and room_ready()))
	var selecting: bool = can_choose and _activity_form
	var idle: bool = not active and not joining and not selecting
	buttons.host.visible = idle
	buttons.choose_join.visible = idle
	buttons.choose_join.text = "Vào phòng bạn bè" if manual else "Nhập mã 6 số"
	buttons.manual.visible = not OS.has_feature("web") and not manual and not running and not selecting and not waiting and not joining
	buttons.simple.visible = not OS.has_feature("web") and manual and not running and not selecting and not waiting and (not active or lan.hosting())
	buttons.back_join.visible = joining
	buttons.invite.visible = manual and host and not waiting and not running and not selecting
	buttons.invite.disabled = connections.size() >= 3
	buttons.cancel.visible = waiting and not running
	buttons.leave.visible = active and not waiting and not running and not selecting
	short_label.visible = host and not manual and lan.hosting() and not running and not selecting
	short_label.text = lan.code if lan != null else ""
	short_input.visible = joining and not manual
	dialog.title = "Nhập mã phòng" if short_input.visible else "Tổ đội Wi-Fi"
	dialog.get_ok_button().text = "Đóng (giữ phòng)" if active else "Đóng"
	status_label.visible = not short_input.visible or status != "Cùng Wi-Fi · tối đa 4 người · NPC lấp chỗ trống."
	_step_note.visible = not short_input.visible and not idle
	for action_row in _action_rows:
		action_row.alignment = FlowContainer.ALIGNMENT_CENTER
	short_pad.visible = short_input.visible
	buttons.join_short.visible = short_input.visible
	buttons.join_short.disabled = lan.joining() or not Lan.valid_code(short_input.text)
	buttons.paste_short.visible = short_input.visible
	buttons.copy_short.visible = short_label.visible
	input_box.visible = (joining and manual) or answering
	input_box.placeholder_text = "Dán phản hồi của bạn vào đây" if answering else "Dán lời mời của chủ phòng vào đây"
	buttons.join.visible = joining and manual
	buttons.answer.visible = answering
	buttons.paste.visible = input_box.visible
	buttons.load.visible = input_box.visible
	output_box.visible = sharing
	buttons.copy.visible = sharing
	buttons.save.visible = sharing
	buttons.activities.visible = can_choose and not selecting
	buttons.activities.text = "Chọn hoạt động" if active else "Chơi cùng NPC"
	var choosing_boss: bool = selecting and _boss_form
	var builds: Array = Save.tower_builds()
	var balance: Dictionary = SVVCoopActivities.entry_balance()
	var emp_denial: String = SVVCoopActivities._entry_denial("festival") if selecting else ""
	var boss_denial: String = SVVCoopActivities._entry_denial("world_boss") if selecting else ""
	buttons.back_activities.visible = selecting and not choosing_boss
	build_picker.visible = selecting and active
	boss_picker.visible = choosing_boss
	buttons.adventure.visible = selecting and host and not choosing_boss
	buttons.adventure.disabled = not host or not room_ready() or _world_ref.net.ready_peers().is_empty()
	buttons.festival.visible = selecting and not choosing_boss
	buttons.festival.disabled = not can_choose or (active and builds.is_empty()) or not emp_denial.is_empty()
	buttons.festival.text = "Emp · %d/3 lượt · 60 giây" % int(balance.emp)
	buttons.world_boss.visible = selecting and not choosing_boss
	buttons.world_boss.disabled = not can_choose
	buttons.back_boss.visible = choosing_boss
	buttons.confirm_boss.visible = choosing_boss
	buttons.confirm_boss.disabled = not can_choose or not boss_picker.has_selection() or (active and builds.is_empty()) or not boss_denial.is_empty()
	buttons.confirm_boss.text = "Thiếu Bloody Branch" if int(balance.branches) <= 0 else ("Vào trận" if active else "Tìm party và vào trận")
	for row in _action_rows:
		row.visible = row.get_children().any(func(child): return child.visible)
	var lines: Array[String] = []
	if active and is_instance_valid(_world_ref):
		for member in _world_ref.net.roster:
			if member is Dictionary:
				var job: String = str(member.get("class", ""))
				var member_name: String = str(member.get("name", "Bạn"))
				lines.append(member_name + (" · " + SVVAssistant._job_name(job) if not job.is_empty() else ""))
	roster_label.visible = active
	roster_label.text = "Tổ đội • " + ("%d/4 người chơi\n" % lines.size() + "\n".join(lines) if not lines.is_empty() else "Đang ghép phòng…")
	if host and not waiting:
		roster_label.text += "\nNPC đã chọn sẽ lấp chỗ trống khi vào trận."
	if joining and not manual:
		_step_note.text = "Nhập 6 số của chủ phòng → Vào phòng. Cùng Wi-Fi, không cần Internet. Có thể bấm các phím số trên màn hình bằng tay cầm hoặc cảm ứng."
	elif host and not manual and not selecting:
		_step_note.text = "Gửi 6 số ở trên cho bạn. Bạn chỉ nhập mã rồi vào đội; không có bước gửi phản hồi. Chủ phòng giữ game mở."
	elif joining:
		_step_note.text = "Bước 1: Nhận mã hoặc tệp .txt từ chủ phòng rồi xác nhận."
	elif sharing and host:
		_step_note.text = "Bước 2: Gửi lời mời cho bạn. Dán phản hồi của bạn vào ô trên để kết nối."
	elif sharing:
		_step_note.text = "Bước 2: Gửi phản hồi này cho chủ phòng và giữ game mở."
	elif waiting:
		_step_note.text = "Đang chuẩn bị kết nối… Giữ game mở. Mỗi lời mời có hiệu lực trong 2 phút."
	elif selecting:
		if active and builds.is_empty():
			_step_note.text = "Wi-Fi: cần hoàn thành một lượt Phiêu lưu để lưu build. Bạn vẫn có thể chọn Phiêu lưu hoặc chơi cùng NPC khi rời phòng."
		elif choosing_boss:
			_step_note.text = "Bloody Branch: %d · Tốn 1 nhánh/trận. " % int(balance.branches)
			_step_note.text += boss_denial if not boss_denial.is_empty() else ("Chủ phòng trả nhánh." if active else "NPC tự ghép.")
		else:
			_step_note.text = "Emp: %d/3 lượt hôm nay · Phá Emperium trong 60 giây.\nBloody Branch: %d · Dùng 1 nhánh để săn World Boss." % [int(balance.emp), int(balance.branches)]
	elif host:
		_step_note.text = "Mời từng người hoặc chọn hoạt động khi tổ đội đã sẵn sàng."
	elif active:
		_step_note.text = "Đã vào phòng. Chờ chủ phòng chọn hoạt động."
	else:
		_step_note.text = "Cùng Wi-Fi • Tối đa 4 người. Chủ phòng giữ game mở; Save vẫn nằm trên từng máy."
	var labels: Array[String] = []
	if builds.is_empty():
		labels.append("Chưa có build đã lưu" if active else "Dùng build theo nghề hiện tại")
	for build in builds:
		labels.append(str(build.get("name", build.get("class", "Build"))) + " · Lv " + str(build.get("level", 1)))
	if labels != _build_labels:
		var old_index: int = build_picker.selected
		build_picker.clear()
		for label in labels:
			build_picker.add_item(label)
		_build_labels.assign(labels)
		build_picker.select(clampi(old_index, 0, labels.size() - 1))
	_focus_visible_action()

func _open_file(saving: bool) -> void:
	if OS.has_feature("web"):
		if saving:
			JavaScriptBridge.download_buffer(output_code.to_utf8_buffer(), "svv-wifi.txt", "text/plain")
		else:
			_browser_callback()
			JavaScriptBridge.eval("(function(){const p=document.createElement('input');p.type='file';p.accept='.txt';p.onchange=async()=>{const f=p.files&&p.files[0];if(!f)return;if(f.size>98000){window._svvWifiFile('','Tệp quá lớn');return;}try{window._svvWifiFile(await f.text(),'');}catch(e){window._svvWifiFile('','Không đọc được tệp');}};p.click();})()")
		return
	_file_save = saving
	if not is_instance_valid(_file):
		_file = FileDialog.new()
		_file.access = FileDialog.ACCESS_FILESYSTEM
		_file.filters = PackedStringArray(["*.txt ; Lời mời Wi-Fi"])
		_file.file_selected.connect(_file_selected)
		add_child(_file)
	_file.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	_file.current_file = "svv-wifi.txt" if saving else ""
	_file.popup_centered_ratio(0.8)

func _file_selected(path: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE if _file_save else FileAccess.READ)
	if file == null:
		_say("Không mở được tệp. Có thể dùng chép / dán mã.")
		return
	if _file_save:
		file.store_string(output_code)
	elif file.get_length() <= Code.MAX_CODE:
		input_box.text = file.get_as_text()
	else:
		_say("Tệp quá lớn, không phải lời mời Wi-Fi hợp lệ.")
	file.close()

func _browser_callback() -> void:
	if _browser_file_callback == null:
		_browser_file_callback = JavaScriptBridge.create_callback(_receive_browser_text)
	var browser: JavaScriptObject = JavaScriptBridge.get_interface("window")
	browser._svvWifiFile = _browser_file_callback

func _receive_browser_text(args: Array) -> void:
	if args.size() < 2 or not is_instance_valid(input_box):
		return
	if str(args[1]) != "" or str(args[0]).length() > Code.MAX_CODE:
		_say(str(args[1]) if str(args[1]) != "" else "Mã quá lớn")
		return
	input_box.text = str(args[0])

func _paste() -> void:
	if OS.has_feature("web"):
		_browser_callback()
		JavaScriptBridge.eval("(async()=>{try{window._svvWifiFile(await navigator.clipboard.readText(),'');}catch(e){window._svvWifiFile('','Trình duyệt chưa cho đọc clipboard. Hãy dán trực tiếp hoặc đọc tệp .txt.');}})()")
	else:
		input_box.text = DisplayServer.clipboard_get().left(Code.MAX_CODE + 1)
