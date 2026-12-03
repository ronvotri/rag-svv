extends RefCounted
## Runtime clock contract, measured in active simulation seconds.
## Native adapter must bind actual guest/enemy, never reconstruct a
## running timer from a serialized object instance ID. Fail closed on
## discontinuity. Paused frames do not advance the timer.
const Bounty = preload("friend_cole_quest.gd")
const MAX_STEP := 0.25
var serial := 0
var attempt := 0
var token := ""
var guest_id := 0
var enemy_id := 0
var elapsed := 0.0
var valid := false

func clear() -> void:
	serial = 0
	attempt = 0
	token = ""
	guest_id = 0
	enemy_id = 0
	elapsed = 0.0
	valid = false

func bind(run_serial: int, number: int, key: String, guest_instance: int, enemy_instance: int) -> bool:
	clear()
	if run_serial <= 0 or number <= 0 or not Bounty.CONTRACTS.has(key) or guest_instance <= 0 or enemy_instance <= 0:
		return false
	serial = run_serial
	attempt = number
	token = key
	guest_id = guest_instance
	enemy_id = enemy_instance
	valid = true
	return true

func sample(run_serial: int, number: int, key: String, stage: String, guest_instance: int, enemy_instance: int, ordinary: bool, paused: bool, delta: float) -> Dictionary:
	if not valid:
		return {}
	if serial != run_serial or attempt != number or token != key or stage != Bounty.STAGE or guest_instance != guest_id or enemy_instance != enemy_id or not ordinary:
		valid = false
		return {}
	if not paused:
		if not is_finite(delta) or delta < 0.0 or delta > MAX_STEP:
			valid = false
			return {}
		elapsed += delta
	return {"clock_verified":true,"elapsed":elapsed,"serial":serial,"attempt":attempt,"token":token,"stage":stage,"guest_instance":guest_id,"enemy_instance":enemy_id}
