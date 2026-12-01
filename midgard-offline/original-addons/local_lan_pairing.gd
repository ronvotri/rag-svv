extends RefCounted
## Native-only local discovery and signaling. Gameplay remains WebRTC/NetSync.
## No Internet directory, DNS, STUN/TURN, UPnP or saved player data.
const Code = preload("res://addons/svv_offline/local_coop_code.gd")
const DISCOVERY_PORTS := [24681, 24682, 24683, 24684]
const MAGIC := "SVV-LAN-6-v1"
const MAX_FRAME := 100512
const MAX_DISCOVERY := 768
const SEARCH_SECONDS := 12.0
const EXCHANGE_SECONDS := 25.0
var owner: Node
var mode := ""
var code := ""
var server: TCPServer
var udp: PacketPeerUDP
var peer: StreamPeerTCP
var phase := ""
var rx := PackedByteArray()
var tx := PackedByteArray()
var elapsed := 0.0
var phase_elapsed := 0.0
var send_at := 0.0
var discover_nonce := ""
var discovered: Dictionary = {}
var permits: Dictionary = {}
var discovery_budget := 60
var budget_seconds := 0.0
var response_wait := 0.0
var selected: Dictionary = {}

func _init(p_owner: Node) -> void:
	owner = p_owner

static func valid_code(value: String) -> bool:
	if value.length() != 6:
		return false
	for character in value:
		if character not in "0123456789":
			return false
	return true

static func new_code() -> String:
	# Rejection sampling avoids modulo bias and retains leading zeroes.
	var number := 4294967295
	while number >= 4294000000:
		number = Crypto.new().generate_random_bytes(4).decode_u32(0)
	return "%06d" % (number % 1000000)

static func local_address(address: String) -> bool:
	if not address.is_valid_ip_address() or address.contains(":"):
		return false
	var octets := address.split(".")
	if octets.size() != 4:
		return false
	var a := int(octets[0])
	var b := int(octets[1])
	return a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168) \
		or (a == 127 and OS.get_cmdline_user_args().has("--lan-six-qa"))

func hosting() -> bool:
	return mode == "host"

func joining() -> bool:
	return mode in ["search", "client"]

func start_host() -> bool:
	stop()
	if OS.has_feature("web"):
		return false
	server = TCPServer.new()
	if server.listen(0, "0.0.0.0") != OK:
		stop()
		return false
	udp = PacketPeerUDP.new()
	var bound := false
	for port in DISCOVERY_PORTS:
		if udp.bind(port, "0.0.0.0", 8192) == OK:
			bound = true
			break
	if not bound:
		stop()
		return false
	udp.set_broadcast_enabled(true)
	mode = "host"
	code = new_code()
	return true

func search(value: String) -> bool:
	if OS.has_feature("web") or not valid_code(value):
		return false
	stop()
	udp = PacketPeerUDP.new()
	if udp.bind(0, "0.0.0.0", 8192) != OK:
		stop()
		return false
	udp.set_broadcast_enabled(true)
	code = value
	discover_nonce = Crypto.new().generate_random_bytes(16).hex_encode()
	mode = "search"
	return true

func _broadcasts() -> Array[String]:
	if OS.get_cmdline_user_args().has("--lan-six-qa"):
		return ["127.0.0.1"]
	var addresses: Array[String] = ["255.255.255.255"]
	# Limited broadcasts are the normal route. Directed /24 broadcasts are
	# additional fallbacks for multi-interface hosts; no individual-IP scan.
	for address in IP.get_local_addresses():
		if local_address(address):
			var parts := address.split(".")
			var broadcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			if not addresses.has(broadcast):
				addresses.append(broadcast)
	return addresses

func _query() -> void:
	var bytes := JSON.stringify({"magic": MAGIC, "kind": "find", "code": code,
		"nonce": discover_nonce, "protocol": Code.PROTOCOL, "build": Code.build_id()}).to_utf8_buffer()
	for address in _broadcasts():
		for port in DISCOVERY_PORTS:
			if udp.set_dest_address(address, port) == OK:
				udp.put_packet(bytes)

func _read_discovery() -> void:
	for ignored in range(mini(16, udp.get_available_packet_count())):
		var bytes := udp.get_packet()
		var address := udp.get_packet_ip()
		var port := udp.get_packet_port()
		if bytes.size() > MAX_DISCOVERY or not local_address(address):
			continue
		var packet: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if not packet is Dictionary or packet.get("magic") != MAGIC or packet.get("protocol") != Code.PROTOCOL or packet.get("build") != Code.build_id():
			continue
		if mode == "host":
			if discovery_budget <= 0:
				continue
			discovery_budget -= 1
			if packet.get("kind") != "find" or packet.get("code") != code or not _nonce(packet.get("nonce")):
				continue
			if not owner.active or owner.role != "host" or owner.connections.size() >= 3:
				continue
			var request_nonce: String = packet.nonce
			var ticket := ""
			for key in permits:
				if permits[key].nonce == request_nonce and permits[key].ip == address:
					ticket = key
					break
			if ticket.is_empty():
				if permits.size() >= 16:
					continue
				ticket = Crypto.new().generate_random_bytes(16).hex_encode()
				permits[ticket] = {"nonce": request_nonce, "ip": address, "until": Time.get_ticks_msec() + 15000}
			var reply := {"magic": MAGIC, "kind": "room", "nonce": request_nonce,
				"room": owner.room, "ticket": ticket, "port": server.get_local_port(),
				"protocol": Code.PROTOCOL, "build": Code.build_id()}
			if udp.set_dest_address(address, port) == OK:
				udp.put_packet(JSON.stringify(reply).to_utf8_buffer())
		elif mode == "search" and packet.get("kind") == "room" and packet.get("nonce") == discover_nonce:
			if not _nonce(packet.get("room")) or not _nonce(packet.get("ticket")) or not _port(packet.get("port")):
				continue
			discovered[str(packet.room)] = {"ip": address, "port": int(packet.port), "ticket": str(packet.ticket), "room": str(packet.room)}
			if response_wait <= 0.0:
				response_wait = 0.45

static func _nonce(value: Variant) -> bool:
	return value is String and value.length() == 32 and value.is_valid_hex_number()

static func _port(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value) == floorf(float(value)) and int(value) > 0 and int(value) < 65536

func poll(delta: float) -> void:
	if mode.is_empty():
		return
	elapsed += delta
	phase_elapsed += delta
	if mode == "host":
		budget_seconds += delta
		if budget_seconds >= 60.0:
			budget_seconds = 0.0
			discovery_budget = 60
		for ticket in permits.keys():
			if int(permits[ticket].until) < Time.get_ticks_msec():
				permits.erase(ticket)
	_read_discovery()
	if mode == "search":
		if elapsed >= SEARCH_SECONDS:
			_fail("Không tìm thấy phòng. Kiểm tra 6 số, cùng Wi-Fi và giữ game chủ phòng mở.")
			return
		send_at -= delta
		if send_at <= 0.0:
			send_at = 0.75
			_query()
		if response_wait > 0.0:
			response_wait -= delta
			if discovered.size() > 1:
				_fail("Có hai phòng trùng mã. Chủ phòng hãy đóng rồi tạo lại phòng.")
				return
			if response_wait <= 0.0 and discovered.size() == 1:
				selected = discovered.values()[0]
				peer = StreamPeerTCP.new()
				if peer.connect_to_host(selected.ip, int(selected.port)) != OK:
					_fail("Không kết nối được phòng trong Wi-Fi.")
					return
				mode = "client"
				_set_phase("connecting")
	if mode == "host" and peer == null and server.is_connection_available():
		peer = server.take_connection()
		if not local_address(peer.get_connected_host()):
			_close_peer()
		else:
			_set_phase("auth")
	if peer == null:
		return
	peer.poll()
	if phase_elapsed > (5.0 if phase == "auth" else EXCHANGE_SECONDS):
		_fail("Ghép phòng quá lâu. Hãy nhập lại mã 6 số; không mất save.")
		return
	if peer.get_status() == StreamPeerTCP.STATUS_NONE or peer.get_status() == StreamPeerTCP.STATUS_ERROR:
		_fail("Kết nối ghép phòng bị ngắt. Hãy thử lại.")
		return
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	if phase == "connecting":
		_queue({"kind": "auth", "ticket": selected.ticket, "nonce": discover_nonce,
			"room": selected.room, "protocol": Code.PROTOCOL, "build": Code.build_id()})
		_set_phase("offer")
	_flush_tx()
	if peer == null:
		return
	if mode == "host" and phase == "gather_offer" and not str(owner.output_code).is_empty():
		_queue({"kind": "offer", "code": owner.output_code})
		_set_phase("answer")
	elif mode == "client" and phase == "gather_answer" and not str(owner.output_code).is_empty():
		_queue({"kind": "answer", "code": owner.output_code})
		_set_phase("ack")
	if mode == "host" and phase == "sent_ack" and tx.is_empty() and phase_elapsed > 0.4:
		_close_peer()
		return
	_read_frame()

func _set_phase(value: String) -> void:
	phase = value
	phase_elapsed = 0.0

func _queue(value: Dictionary) -> void:
	var bytes := JSON.stringify(value).to_utf8_buffer()
	if bytes.is_empty() or bytes.size() > MAX_FRAME or not tx.is_empty():
		_fail("Gói ghép phòng không hợp lệ.")
		return
	tx.resize(4)
	tx.encode_u32(0, bytes.size())
	tx.append_array(bytes)

func _flush_tx() -> void:
	if tx.is_empty():
		return
	var written: Array = peer.put_partial_data(tx.slice(0, mini(8192, tx.size())))
	if written[0] != OK:
		_fail("Không gửi được lời mời trong Wi-Fi.")
		return
	tx = tx.slice(int(written[1]))

func _read_frame() -> void:
	var count := mini(8192, peer.get_available_bytes())
	if count > 0:
		var received: Array = peer.get_partial_data(count)
		if received[0] != OK:
			_fail("Không đọc được gói ghép phòng.")
			return
		rx.append_array(received[1])
	if rx.size() > MAX_FRAME + 4:
		_fail("Gói ghép phòng quá lớn.")
		return
	if rx.size() < 4:
		return
	var size := rx.decode_u32(0)
	if size <= 0 or size > MAX_FRAME:
		_fail("Gói ghép phòng quá lớn.")
		return
	if rx.size() < size + 4:
		return
	var value: Variant = JSON.parse_string(rx.slice(4, size + 4).get_string_from_utf8())
	rx = rx.slice(size + 4)
	if not value is Dictionary:
		_fail("Gói ghép phòng không hợp lệ.")
		return
	_message(value)

func _message(value: Dictionary) -> void:
	if mode == "host" and phase == "auth":
		var ticket := str(value.get("ticket", ""))
		var permit: Dictionary = permits.get(ticket, {})
		if value.get("kind") != "auth" or value.get("protocol") != Code.PROTOCOL or value.get("build") != Code.build_id() or value.get("room") != owner.room \
			or permit.is_empty() or permit.ip != peer.get_connected_host() or permit.nonce != value.get("nonce") or int(permit.until) < Time.get_ticks_msec():
			_close_peer()
			return
		permits.erase(ticket)
		if not owner.pending.is_empty() or not owner.invite():
			_queue({"kind": "busy"})
			_set_phase("sent_ack")
			return
		_set_phase("gather_offer")
	elif mode == "client" and phase == "offer" and value.get("kind") == "offer":
		if not value.get("code") is String or value.code.length() > Code.MAX_CODE or not owner.join_offer(value.code):
			_fail("Không nhận được lời mời hợp lệ từ chủ phòng.")
			return
		_set_phase("gather_answer")
	elif mode == "host" and phase == "answer" and value.get("kind") == "answer":
		if not value.get("code") is String or value.code.length() > Code.MAX_CODE or not owner.accept_answer(value.code):
			_fail("Phản hồi ghép phòng không hợp lệ.")
			return
		_queue({"kind": "ok"})
		_set_phase("sent_ack")
	elif mode == "client" and phase == "ack" and value.get("kind") == "ok":
		stop()
		owner._say("Đã ghép phòng. Đang kết nối trực tiếp tới tổ đội…")
	elif mode == "client" and value.get("kind") == "busy":
		_fail("Chủ phòng đang ghép một bạn khác. Chờ vài giây rồi nhập lại 6 số.")
	else:
		_fail("Gói ghép phòng sai bước hoặc khác phiên bản.")

func cancel_exchange() -> void:
	_close_peer()

func _close_peer() -> void:
	if peer != null:
		peer.disconnect_from_host()
	peer = null
	rx.clear()
	tx.clear()
	phase = ""
	phase_elapsed = 0.0

func _fail(message: String) -> void:
	var was_host := mode == "host"
	var cancel_invitation := was_host and phase in ["gather_offer", "answer"]
	if was_host:
		_close_peer()
		if cancel_invitation:
			owner._cancel_pending()
	else:
		stop()
		if owner.active and owner.role == "client":
			owner.leave_room()
	owner._say(message)

func stop() -> void:
	_close_peer()
	if udp != null:
		udp.close()
	if server != null:
		server.stop()
	udp = null
	server = null
	mode = ""
	code = ""
	permits.clear()
	discovered.clear()
	selected.clear()
	elapsed = 0.0
	send_at = 0.0
	response_wait = 0.0
	discovery_budget = 60
	budget_seconds = 0.0
