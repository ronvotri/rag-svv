extends RefCounted
## Spatial/time gate for Nao escort. Pure reusable tracker, not a World
## adapter. The caller must bind verified native walkable points and sample
## real player/guest positions every active frame. Never serialize credit.
const Quest = preload("friend_nao_quest.gd")
const MIN_LEG := 6.5
const MAX_LEG := 18.0
const MAX_SAMPLE := 0.25
var serial := 0
var guest_instance := 0
var token := ""
var point := Vector3.ZERO
var hold := 0.0

static func route_valid(origin: Vector3, points: Array) -> bool:
	# Only a geometric sanity check; map navigation still must verify every
	# point. New runs build the missing suffix, not old world coordinates.
	if not origin.is_finite() or points.is_empty() or points.size() > Quest.WAYPOINTS.size():
		return false
	var seen: Array = [origin]
	var previous: Vector3 = origin
	for value in points:
		if not value is Vector3 or not value.is_finite():
			return false
		var leg: float = previous.distance_to(value)
		if leg < MIN_LEG or leg > MAX_LEG:
			return false
		for old in seen:
			if value.distance_to(old) < MIN_LEG:
				return false
		seen.append(value)
		previous = value
	return true

func clear() -> void:
	serial = 0
	guest_instance = 0
	token = ""
	point = Vector3.ZERO
	hold = 0.0

func bind(run_serial: int, instance: int, next_token: String, at: Vector3, native_walkable: bool) -> bool:
	clear()
	if run_serial <= 0 or instance <= 0 or not Quest.WAYPOINTS.has(next_token) or not at.is_finite() or not native_walkable:
		return false
	serial = run_serial
	guest_instance = instance
	token = next_token
	point = at
	return true

func sample(run_serial: int, instance: int, stage: String, player_at: Vector3, guest_at: Vector3, player_alive: bool, guest_alive: bool, ordinary: bool, delta: float) -> Dictionary:
	# A paused, stalled, invalid, distant, downed or different-guest sample
	# breaks continuous arrival time. A single oversized delta cannot grant
	# two seconds of arrival credit. The caller samples in active gameplay.
	if token.is_empty() or serial != run_serial or instance != guest_instance or stage != Quest.STAGE or not ordinary or not player_alive or not guest_alive or not player_at.is_finite() or not guest_at.is_finite() or not is_finite(delta) or delta <= 0.0 or delta > MAX_SAMPLE:
		hold = 0.0
		return {}
	var pd: float = player_at.distance_to(point)
	var gd: float = guest_at.distance_to(point)
	if pd > Quest.RADIUS or gd > Quest.GUEST_RADIUS:
		hold = 0.0
		return {}
	hold = minf(Quest.HOLD_SECONDS, hold + delta)
	if hold < Quest.HOLD_SECONDS:
		return {}
	return {"verified_native":true,"ordinary":true,"walkable":true,"guest_job":Quest.JOB,
		"stage":Quest.STAGE,"serial":serial,"token":token,"guest_instance":guest_instance,
		"player_alive":true,"guest_alive":true,"player_distance":pd,"guest_distance":gd,
		"hold_seconds":hold}
