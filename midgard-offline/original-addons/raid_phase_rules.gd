extends RefCounted
## Mandatory shield waves, driven by native HP and confirmed native kills.
const FIRST_FLOOR := 0.70
const SECOND_FLOOR := 0.35
const WARNING_SECONDS := 2.5
const FINAL_INTERVAL := 15.0
const FINAL_RETRY_SECONDS := 2.0
var phase := 1
var state := "fight"
var remaining := 0
var warning_left := 0.0
var next_wave := 0.0
var requested := 0

func floor_ratio() -> float:
	if phase == 1 or (phase == 2 and state != "fight"):
		return FIRST_FLOOR
	if phase == 2 or (phase == 3 and state != "fight"):
		return SECOND_FLOOR
	return 0.0

func observe_hp(ratio: float) -> void:
	if state == "fight" and phase < 3 and is_finite(ratio) and ratio <= floor_ratio() + 0.00001:
		phase += 1
		state = "warning"
		warning_left = WARNING_SECONDS
		requested = 3 if phase == 2 else 4

func tick(delta: float) -> int:
	if not is_finite(delta) or delta <= 0.0:
		return 0
	if state == "warning":
		warning_left = maxf(0.0, warning_left - delta)
		if warning_left <= 0.0:
			state = "spawning"
			return requested
	elif phase == 3 and state == "fight":
		next_wave = maxf(0.0, next_wave - delta)
		if next_wave <= 0.0 and remaining == 0:
			next_wave = FINAL_INTERVAL
			return 2
	return 0

func wave_started(count: int) -> bool:
	if state == "spawning" and count == requested:
		remaining = count
		state = "shield"
		return true
	if phase == 3 and state == "fight" and remaining == 0 and count == 2:
		remaining = count
		return true
	return false

# Only optional final reinforcements can be deferred/partially registered.
# The two shield waves must still use wave_started with the exact requested
# count. Zero native spawns grant no kill, no reward and no phase progress.
func reinforcement_deferred(actual: int) -> bool:
	if phase != 3 or state != "fight" or remaining != 0 or actual < 0 or actual >= 2:
		return false
	remaining = actual
	next_wave = FINAL_RETRY_SECONDS
	return true

func add_defeated() -> bool:
	if remaining <= 0:
		return false
	remaining -= 1
	if remaining == 0 and state == "shield":
		state = "fight"
		if phase == 3:
			next_wave = FINAL_INTERVAL
	return true

func can_finish() -> bool:
	return phase == 3 and state == "fight"

func text() -> String:
	if state == "warning" or state == "spawning":
		return "Giai đoạn %d/3 · Boss dựng khiên!\nGọi đệ sau %d giây" % [phase, ceili(warning_left)]
	if state == "shield":
		return "Giai đoạn %d/3 · Phá khiên\nHạ %d đệ còn lại để tiếp tục đánh boss." % [phase, remaining]
	if phase == 3:
		return "Giai đoạn 3/3 · Cuồng nộ\n%s" % ("Viện binh: %d đệ" % remaining if remaining > 0 else "Đợt viện binh kế: %d giây" % ceili(next_wave))
	return "Giai đoạn %d/3 · Giao chiến\nBoss dựng khiên ở %d%% HP." % [phase, int(floor_ratio() * 100.0)]
