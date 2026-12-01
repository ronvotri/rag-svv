extends SceneTree
## Signaling-only socket acceptance. The separate native runtime QA verifies
## actual WebRTC/NetSync movement; this file does not simulate that proof.
const Lan = preload("res://addons/svv_offline/local_lan_pairing.gd")
class ProbeOwner extends Node:
	var active := false
	var role := ""
	var room := ""
	var connections := {}
	var pending := {}
	var output_code := ""
	var status := ""
	var invites := 0
	var replies := 0
	var accepted := false
	var lan
	func _say(line: String) -> void:
		status = line
	func invite() -> bool:
		invites += 1
		pending = {"test": true}
		output_code = "offer:" + "x".repeat(90000)
		return true
	func join_offer(value: String) -> bool:
		if value != "offer:" + "x".repeat(90000):
			return false
		active = true
		role = "client"
		output_code = "answer:" + "y".repeat(90000)
		return true
	func accept_answer(value: String) -> bool:
		replies += 1
		accepted = value == "answer:" + "y".repeat(90000)
		return accepted
	func _cancel_pending() -> void:
		pending.clear()
		output_code = ""
	func leave_room() -> void:
		active = false
		lan.stop()

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, name: String) -> void:
	print("LAN_SIX_PAIRING_QA ", "PASS " if ok else "FAIL ", name)
	if not ok:
		quit(1)

func run() -> void:
	Engine.max_fps = 120
	check(OS.get_cmdline_user_args().has("--lan-six-qa"), "explicit_loopback_fixture")
	check(Lan.valid_code("000001") and Lan.valid_code("999999"), "six_ascii_digits_and_leading_zeroes")
	for invalid in ["12345", "1234567", "123 45", "abcdef", "１２３４５６", "12345\n"]:
		check(not Lan.valid_code(invalid), "reject_invalid_code_" + str(invalid.length()))
	check(not Lan.local_address("8.8.8.8") and not Lan.local_address("1.1.1.1") and not Lan.local_address("example.com"), "reject_public_ip_and_dns")
	check(Lan.local_address("10.0.0.1") and Lan.local_address("172.16.0.1") and Lan.local_address("192.168.1.1"), "rfc1918_addresses")
	for sample in 100:
		check(Lan.valid_code(Lan.new_code()), "cryptographic_code_shape")
	var host := ProbeOwner.new()
	var guest := ProbeOwner.new()
	root.add_child(host)
	root.add_child(guest)
	host.active = true
	host.role = "host"
	host.room = Crypto.new().generate_random_bytes(16).hex_encode()
	host.lan = Lan.new(host)
	guest.lan = Lan.new(guest)
	check(host.lan.start_host(), "local_listener_created")
	check(Lan.valid_code(host.lan.code), "host_displays_six_digits")
	# A TCP client cannot request an SDP offer without the one-use UDP ticket.
	var unauthorized := StreamPeerTCP.new()
	check(unauthorized.connect_to_host("127.0.0.1", host.lan.server.get_local_port()) == OK, "unauthorized_probe_connects")
	var sent := false
	for tick in 180:
		unauthorized.poll()
		host.lan.poll(1.0 / 120.0)
		if not sent and unauthorized.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			var body := JSON.stringify({"kind": "auth", "ticket": "wrong"}).to_utf8_buffer()
			var frame := PackedByteArray()
			frame.resize(4)
			frame.encode_u32(0, body.size())
			frame.append_array(body)
			unauthorized.put_data(frame)
			sent = true
		await process_frame
	unauthorized.disconnect_from_host()
	check(sent and host.invites == 0, "unauthorized_tcp_cannot_create_invitation")
	check(guest.lan.search(host.lan.code), "guest_only_enters_six_digits")
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and (not host.accepted or guest.lan.joining()):
		host.lan.poll(1.0 / 120.0)
		guest.lan.poll(1.0 / 120.0)
		await process_frame
	check(host.accepted and host.invites == 1 and host.replies == 1, "automatic_offer_answer_and_single_use_reply")
	check(guest.active and not guest.lan.joining(), "client_receives_ack_without_manual_reply")
	check(host.lan.permits.is_empty(), "discovery_ticket_consumed")
	guest.lan.stop()
	host.lan.stop()
	check(host.lan.server == null and host.lan.udp == null and host.lan.peer == null, "close_releases_all_lan_sockets")
	print("LAN_SIX_PAIRING_QA COMPLETE errors=0")
	quit(0)
