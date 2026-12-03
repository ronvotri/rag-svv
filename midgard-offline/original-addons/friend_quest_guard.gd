extends RefCounted
## Temporary navigation intent for actual quest guests, not a movement
## implementation. The native BotHero goal branch consumes this intent
## through its existing navigation and collision logic. Never moves a
## transform, changes HP, rewrites input, or grants quest progress.
const META := "svv_w45_guard_goal"
const JOB_STAGE := {"novice":"prontera","swordsman":"orc","merchant":"orc","thief":"pyramid","gunslinger":"mjolnir","taekwon":"turtle","ninja":"niflheim"}

## A freed Object can fail a typed Node3D argument before the function body.
## Accept Variant at the lifetime boundary and validate before any access.
static func clear(hero: Variant) -> void:
	if is_instance_valid(hero) and hero is Node3D and hero.has_meta(META):
		hero.remove_meta(META)

static func goal_for(hero: Variant, serial: int, stage: String) -> Vector3:
	if not is_instance_valid(hero) or not hero is Node3D or serial <= 0:
		return Vector3.INF
	var job: String = str(hero.get_meta("svv_w45_guest_job",""))
	if JOB_STAGE.get(job,"") != stage or stage.is_empty():
		return Vector3.INF
	var guard: Variant = hero.get_meta(META,{})
	if not guard is Dictionary or guard.get("serial") != serial or guard.get("stage") != stage or guard.get("job") != job or guard.get("instance") != hero.get_instance_id():
		return Vector3.INF
	var target: Variant = guard.get("point")
	return target if target is Vector3 and target.is_finite() else Vector3.INF

static func guide(hero: Variant, serial: int, stage: String, point: Vector3, trigger: float, release: float) -> bool:
	if not is_instance_valid(hero) or not hero is Node3D:
		return false
	var job: String = str(hero.get_meta("svv_w45_guest_job",""))
	if serial <= 0 or stage.is_empty() or JOB_STAGE.get(job,"") != stage or not point.is_finite() or not hero.global_position.is_finite() or not is_finite(trigger) or not is_finite(release) or trigger <= 0.0 or release < 0.0 or release >= trigger:
		clear(hero)
		return false
	var distance: float = hero.global_position.distance_to(point)
	var previous: Vector3 = goal_for(hero,serial,stage)
	# Hysteresis avoids swapping between combat and return every frame.
	var returning: bool = distance > trigger or (previous == point and distance > release)
	if not returning:
		clear(hero)
		return false
	hero.set_meta(META,{"serial":serial,"stage":stage,"job":job,"instance":hero.get_instance_id(),"point":point})
	return true
