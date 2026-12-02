extends RefCounted
## Pure continuous zone readiness tracker. Native adapter must use a
## real map point and real heroes; no persisted elapsed time or UI grants.
const Defense = preload("friend_alden_quest.gd")
const MAX_SAMPLE := 0.25
var serial := 0
var guest_instance := 0
var wave := 0
var point := Vector3.ZERO
var hold := 0.0

func clear() -> void:
	serial = 0
	guest_instance = 0
	wave = 0
	point = Vector3.ZERO
	hold = 0.0

func bind(run_serial: int, instance: int, next_wave: int, center: Vector3, native_zone: bool) -> bool:
	clear()
	if run_serial <= 0 or instance <= 0 or next_wave < 1 or next_wave > Defense.WAVE_COUNT or not center.is_finite() or not native_zone:
		return false
	serial = run_serial
	guest_instance = instance
	wave = next_wave
	point = center
	return true

func sample(run_serial: int, instance: int, stage: String, player_at: Vector3, guest_at: Vector3, player_alive: bool, guest_alive: bool, ordinary: bool, delta: float) -> Dictionary:
	if serial <= 0 or run_serial != serial or instance != guest_instance or stage != Defense.STAGE or not ordinary or not player_alive or not guest_alive or not player_at.is_finite() or not guest_at.is_finite() or not is_finite(delta) or delta <= 0.0 or delta > MAX_SAMPLE:
		hold = 0.0
		return {}
	var pd: float = player_at.distance_to(point)
	var gd: float = guest_at.distance_to(point)
	if pd > Defense.RADIUS or gd > Defense.RADIUS:
		hold = 0.0
		return {}
	hold = minf(Defense.HOLD_SECONDS, hold + delta)
	return {"verified_native":true,"ordinary":true,"zone_valid":true,"serial":serial,"stage":stage,"wave":wave,
		"guest_job":Defense.JOB,"guest_instance":guest_instance,"player_alive":true,"guest_alive":true,
		"player_distance":pd,"guest_distance":gd,"hold_seconds":hold}
