extends Node
## PKMSVV-style two-way Wi-Fi pairing, native Godot multiplayer gameplay.
## Host must remain open. No automatic LAN discovery, STUN/TURN or account.
const Code = preload("res://addons/svv_offline/local_coop_code.gd")
signal status_changed
var active := false
var role := ""
var room := ""
var rtc: WebRTCMultiplayerPeer
var connections: Dictionary = {}
var pending: Dictionary = {}
var output_code := ""
var status := "Cùng Wi-Fi · tối đa 4 người · bot lấp chỗ trống."
var _world_ref: World
var _client_attached := false
var _joining_class := ""
var dialog: AcceptDialog
var input_box: TextEdit
var output_box: TextEdit
var status_label: Label
var roster_label: Label
var build_picker: OptionButton
var boss_picker: OptionButton
var buttons: Dictionary = {}
var _clock := 0.0
var _file: FileDialog
var _file_save := false
var _browser_file_callback: JavaScriptObject

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
		return false
	role = "host"
	room = Crypto.new().generate_random_bytes(16).hex_encode()
	active = true
	_world_ref.net.update_class(_class_id(_world_ref))
	_say("Đã tạo phòng. Tạo một lời mời riêng cho từng bạn.")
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
	_say("Đang tạo phản hồi. Gửi phản hồi lại cho chủ phòng.")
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
	if active:
		if not is_instance_valid(_world_ref):
			if rtc != null:
				rtc.close()
			active = false
			role = ""
			connections.clear()
			pending.clear()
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
					_say("Gửi lời mời cho bạn." if role == "host" else "Gửi phản hồi này lại cho chủ phòng; giữ game mở.")
	_clock += delta
	if _clock >= 0.25:
		_clock = 0.0
		_refresh_ui()

func _start(kind: String) -> void:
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
		var bosses: Array[String] = ["baphomet", "osiris", "eddga", "mistress", "maya", "dark_lord"]
		if activities.start_activity(kind, bosses[maxi(0, boss_picker.selected)], maxi(0, build_picker.selected)):
			dialog.hide()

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
	dialog.popup_centered(Vector2i(mini(760, int(size.x - 20)), mini(640, int(size.y - 30))))
	_refresh_ui()
	(buttons["host"] as Button).grab_focus.call_deferred()

func _build_ui() -> void:
	dialog = AcceptDialog.new()
	dialog.title = "Co-op cùng Wi-Fi · A: chọn · B: đóng"
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.get_ok_button().text = "Đóng menu (giữ phòng)"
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
	_button(row, "host", "Tạo phòng", func(): create_room())
	_button(row, "invite", "Mời một bạn", func(): invite())
	_button(row, "cancel", "Hủy lời mời", func():
		if role == "client":
			leave_room()
		else:
			_cancel_pending())
	_button(row, "leave", "Rời / Đóng phòng", leave_room)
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
	_button(row, "join", "Nhận lời mời", func(): join_offer(input_box.text))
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
	_button(row, "copy", "Chép mã gửi bạn", func(): DisplayServer.clipboard_set(output_code))
	_button(row, "save", "Lưu tệp .txt", func(): _open_file(true))
	roster_label = Label.new()
	roster_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(roster_label)
	build_picker = OptionButton.new()
	col.add_child(build_picker)
	boss_picker = OptionButton.new()
	for boss in ["Baphomet", "Osiris", "Eddga", "Mistress", "Maya", "Dark Lord"]:
		boss_picker.add_item(boss)
	col.add_child(boss_picker)
	row = HFlowContainer.new()
	col.add_child(row)
	_button(row, "adventure", "Phiêu lưu", _start.bind("adventure"))
	_button(row, "festival", "Emp · 60 giây", _start.bind("festival"))
	_button(row, "world_boss", "World Boss riêng", _start.bind("world_boss"))
	var note := Label.new()
	note.text = "1. Chủ phòng tạo lời mời → 2. Bạn nhận và gửi phản hồi → 3. Chủ phòng nhận phản hồi.\nMỗi bạn dùng lời mời riêng, hết hạn sau 2 phút. Chủ phòng cần giữ game mở.\nSave cá nhân trên từng máy; không dùng bảng hạng hoặc thưởng dịch vụ gốc."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(note)

func _refresh_ui() -> void:
	if not is_instance_valid(dialog) or not dialog.visible:
		return
	status_label.text = status
	if output_box.text != output_code:
		output_box.text = output_code
	var host: bool = active and role == "host"
	var running: bool = is_instance_valid(_world_ref) and _world_ref.running
	buttons.host.disabled = active
	buttons.invite.disabled = not host or running or not pending.is_empty()
	buttons.cancel.disabled = pending.is_empty()
	buttons.join.disabled = active
	buttons.answer.disabled = not host or pending.is_empty()
	buttons.leave.disabled = not active or running
	buttons.copy.disabled = output_code.is_empty()
	buttons.save.disabled = output_code.is_empty()
	buttons.adventure.disabled = not host or running or not pending.is_empty()
	for key in ["festival", "world_boss"]:
		buttons[key].disabled = (active and not host) or running or not pending.is_empty()
	var lines: Array[String] = []
	if active and is_instance_valid(_world_ref):
		for member in _world_ref.net.roster:
			if member is Dictionary:
				lines.append(str(member.get("name", "Bạn")) + " · " + str(member.get("class", "")))
	roster_label.text = "Tổ đội: " + (" / ".join(lines) if not lines.is_empty() else ("đang ghép…" if active else "Chưa vào phòng · Emp/Boss có thể chơi cùng AI"))
	var builds: Array = Save.tower_builds()
	if build_picker.item_count != maxi(1, builds.size()):
		build_picker.clear()
		if builds.is_empty():
			build_picker.add_item("Emp/Boss: cần build từ lượt phiêu lưu đã kết thúc")
		for build in builds:
			build_picker.add_item(str(build.get("name", build.get("class", "Build"))) + " · Lv " + str(build.get("level", 1)))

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
