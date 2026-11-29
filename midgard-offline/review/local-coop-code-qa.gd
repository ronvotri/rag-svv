extends SceneTree
const Code = preload("res://addons/svv_offline/local_coop_code.gd")
var errors := 0

func check(ok: bool, label: String) -> void:
	print("COOP_CODE_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1

func _init() -> void:
	var offer := {"protocol": Code.PROTOCOL, "build": Code.build_id(), "kind": "offer", "room": "a".repeat(32), "nonce": "b".repeat(32),
		"peer": 2, "expires": 1100, "description": {"type": "offer", "sdp": "v=0\r\ns=fixture"},
		"candidates": [["0", 0, "candidate:fixture"]]}
	check(not Code.decode(Code.encode(offer), "offer", 1000).is_empty(), "round_trip")
	check(Code.decode(Code.encode(offer), "offer", 1101).is_empty(), "expired")
	check(Code.decode(Code.encode(offer), "answer", 1000).is_empty(), "wrong_kind")
	check(Code.decode("PKMWIFI1." + Code.encode(offer), "offer", 1000).is_empty(), "foreign_game")
	check(Code.decode("SVVWIFI1." + "a".repeat(100000), "offer", 1000).is_empty(), "size_bound")
	for change in [{"peer": 1}, {"peer": 5}, {"peer": 2.5}, {"peer": "2"}, {"expires": 99999999},
		{"description": {"type": "offer", "sdp": "bad"}}, {"candidates": [["0", -1, "bad"]]},
		{"candidates": [["0", "0", "bad"]]}, {"candidates": range(65)}, {"nonce": "x".repeat(32)},
		{"protocol": "other-build"}, {"build": "other-version"}]:
		var bad: Dictionary = offer.duplicate(true)
		bad.merge(change, true)
		check(Code.decode(Code.encode(bad), "offer", 1000).is_empty(), "reject_" + str(change.keys()[0]))
	var answer: Dictionary = offer.duplicate(true)
	answer.kind = "answer"
	answer.description.type = "answer"
	check(Code.matches(answer, offer), "matching_reply")
	answer.nonce = "c".repeat(32)
	check(not Code.matches(answer, offer), "other_invitation_reply")
	print("COOP_CODE_QA COMPLETE errors=", errors)
	quit(0 if errors == 0 else 1)
