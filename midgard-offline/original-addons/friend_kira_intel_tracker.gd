extends RefCounted
## Witness for continuous safe decoding, not a fake stealth stat.
## Native adapter must enumerate living hostile enemies near the
## bound cache and provide exact marker/player/guest identities.
const Intel = preload("friend_kira_quest.gd")
const MAX_STEP := 0.25
var serial := 0
var token := ""
var site_id := 0
var player_id := 0
var guest_id := 0
var center := Vector3.ZERO
var hold := 0.0
var valid := false

func clear() -> void:
	serial = 0
	token = ""
	site_id = 0
	player_id = 0
	guest_id = 0
	center = Vector3.ZERO
	hold = 0.0
	valid = false

func bind(run_serial: int, key: String, site: int, player: int, guest: int, at: Vector3) -> bool:
	clear()
	if run_serial <= 0 or not Intel.CACHES.has(key) or site <= 0 or player <= 0 or guest <= 0 or player == guest or not at.is_finite():
		return false
	serial = run_serial
	token = key
	site_id = site
	player_id = player
	guest_id = guest
	center = at
	valid = true
	return true

func sample(run_serial: int, key: String, stage: String, site: int, player: int, guest: int, ordinary: bool, paused: bool, alive: bool, guest_alive: bool, delta: float, player_at: Vector3, guest_at: Vector3, scan_verified: bool, threat_count: int) -> Dictionary:
	if not valid:
		return {}
	if run_serial != serial or key != token or stage != Intel.STAGE or site != site_id or player != player_id or guest != guest_id or not ordinary:
		clear()
		return {}
	if paused or not alive or not guest_alive or not scan_verified or threat_count != 0 or not is_finite(delta) or delta < 0.0 or delta > MAX_STEP or not player_at.is_finite() or not guest_at.is_finite() or player_at.distance_to(center) > Intel.READ_RADIUS or guest_at.distance_to(center) > Intel.GUEST_RADIUS:
		hold = 0.0
		return {}
	hold += delta
	if hold < Intel.HOLD:
		return {}
	valid = false
	return {"serial":serial,"stage":stage,"token":token,"site_instance":site_id,"player_instance":player_id,"guest_instance":guest_id,"site_valid":true,"site_kind":"cache","scan_verified":true,"threat_count":0,"threat_radius":Intel.THREAT_RADIUS,"hold":hold,"player_distance":player_at.distance_to(center),"guest_distance":guest_at.distance_to(center)}
