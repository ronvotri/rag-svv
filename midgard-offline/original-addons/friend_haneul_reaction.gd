extends RefCounted
## Runtime witness for one warning pulse, not a damage/movement system.
## Bind a real ring, actual player and mentor, fixed map point and
## attempt. Only the final active-simulation sample may emit a receipt.
const Trial = preload("friend_haneul_quest.gd")
const MAX_STEP := 0.25
var serial := 0
var attempt := 0
var ring_id := 0
var player_id := 0
var guest_id := 0
var center := Vector3.ZERO
var elapsed := 0.0
var valid := false
var invalid_reason := ""

func clear() -> void:
	serial = 0
	attempt = 0
	ring_id = 0
	player_id = 0
	guest_id = 0
	center = Vector3.ZERO
	elapsed = 0.0
	valid = false
	invalid_reason = ""

func bind(run_serial: int, number: int, ring: int, player: int, guest: int, point: Vector3, player_at: Vector3, guest_at: Vector3) -> bool:
	clear()
	if run_serial <= 0 or number <= 0 or ring <= 0 or player <= 0 or guest <= 0 or player == guest or not point.is_finite() or not player_at.is_finite() or not guest_at.is_finite():
		return false
	if player_at.distance_to(point) > Trial.START_RADIUS or guest_at.distance_to(point) > Trial.MENTOR_RADIUS:
		return false
	serial = run_serial
	attempt = number
	ring_id = ring
	player_id = player
	guest_id = guest
	center = point
	valid = true
	return true

func sample(run_serial: int, number: int, stage: String, ring: int, player: int, guest: int, ordinary: bool, paused: bool, player_alive: bool, guest_alive: bool, delta: float, player_at: Vector3, guest_at: Vector3) -> Dictionary:
	if not valid:
		return {}
	if serial != run_serial or attempt != number or stage != Trial.STAGE or ring_id != ring or player_id != player or guest_id != guest or not ordinary:
		invalid_reason = "identity_or_scope"
	elif not player_alive or not guest_alive:
		invalid_reason = "hero_downed"
	elif not player_at.is_finite() or not guest_at.is_finite():
		invalid_reason = "invalid_position"
	elif guest_at.distance_to(center) > Trial.MENTOR_RADIUS:
		invalid_reason = "mentor_outside"
	if not invalid_reason.is_empty():
		valid = false
		return {}
	if paused:
		return {}
	if not is_finite(delta) or delta < 0.0 or delta > MAX_STEP:
		invalid_reason = "clock_discontinuity"
		valid = false
		return {}
	elapsed += delta
	if elapsed < Trial.WINDUP:
		return {}
	valid = false
	return {"clock_verified":true,"started_inside":true,"elapsed":elapsed,"serial":serial,"stage":stage,"token":Trial.DRILL_TOKEN,"attempt":attempt,"ring_instance":ring_id,"player_instance":player_id,"guest_instance":guest_id,"player_distance":player_at.distance_to(center),"guest_distance":guest_at.distance_to(center)}
