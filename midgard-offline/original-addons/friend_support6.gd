extends RefCounted
## W46-06A: limited combat support, independent from story and recruitment.
const Bonds = preload("friend_bonds.gd")
const Party = preload("friend_party_bonds.gd")
const Quest = preload("friend_mira_quest.gd")
const KEY := "support6_v1"
const MIN_POINTS := 60
const CHARGES := 2
const COOLDOWN := 30.0
const DATA := {
	"acolyte":{"title":"Hồi phục khẩn cấp","description":"Khi đồng đội còn không quá 35% HP và ở gần, nâng lượng hồi của Mira từ 17% lên 30% HP tối đa."},
	"archer":{"title":"Dấu ngắm đồng đội","description":"Elowen đánh dấu quái vừa bắn trúng; đòn tiếp theo của người chơi trong 8 giây được cộng 20% sát thương."},
}

static func _record(state: Dictionary, serial: int) -> Dictionary:
	var party := Party._record(state)
	if party.is_empty() or not Party._serial(serial, 1):
		return {}
	var active: Dictionary = party["active"]
	if active.is_empty() or int(active["serial"]) != serial:
		return {}
	var raw: Variant = state.get(KEY, {"version":1,"serial":serial,"counts":{}})
	if not raw is Dictionary or raw.get("version") != 1 or not Party._serial(raw.get("serial"), 1) or not raw.get("counts") is Dictionary or int(raw["serial"]) > serial:
		return {}
	for job in raw["counts"]:
		if not DATA.has(job) or not Party._serial(raw["counts"][job], 0) or int(raw["counts"][job]) > CHARGES:
			return {}
	if int(raw["serial"]) < serial:
		return {"version":1,"serial":serial,"counts":{}}
	return raw.duplicate(true)

static func available(state: Dictionary, serial: int, job: String, live_jobs: Array, recruited: bool) -> bool:
	if not recruited or not DATA.has(job) or not Party._jobs(live_jobs) or not live_jobs.has(job):
		return false
	var row := Bonds.profile(state, job)
	if row.get("status") != "friend" or int(row.get("points",0)) < MIN_POINTS:
		return false
	var record := _record(state, serial)
	if record.is_empty():
		return false
	var active: Dictionary = Party._record(state)["active"]
	return active["jobs"].has(job) and int(record["counts"].get(job,0)) < CHARGES

static func spent(state: Dictionary, serial: int, job: String) -> int:
	var record := _record(state, serial)
	return CHARGES if record.is_empty() else int(record["counts"].get(job,0))

static func plan_spend(profile: Dictionary, expected: Dictionary, serial: int, job: String, live_jobs: Array) -> Dictionary:
	var state := Party._state(profile, expected)
	if state.is_empty():
		return Quest.reject("stale_or_invalid_profile")
	var legacy: Array = profile.get("settings",{}).get(Quest.LEGACY_FRIENDS,[])
	if not available(state, serial, job, live_jobs, legacy.has(job)):
		return Quest.reject("support_not_available")
	var record := _record(state, serial)
	record["counts"][job] = int(record["counts"].get(job,0)) + 1
	state[KEY] = record
	return Party._receipt(profile,state,"support_spent",true,{})

static func mira_heal(hp: float, max_hp: float, base: float, distance: float) -> float:
	if not is_finite(hp) or not is_finite(max_hp) or not is_finite(base) or not is_finite(distance) or max_hp <= 0.0 or hp <= 0.0 or hp / max_hp > 0.35 or base <= 0.0 or distance < 0.0 or distance > 8.0:
		return base
	return maxf(base, minf(max_hp - hp, ceilf(max_hp * 0.30)))

static func marked_damage(base: Variant) -> Variant:
	if not (base is float or base is int) or not is_finite(float(base)) or float(base) <= 0.0:
		return base
	return base + floori(float(base) * 0.20) if base is int else float(base) * 1.20

static func journal_hint(state: Dictionary, job: String, recruited: bool) -> Dictionary:
	if not recruited or not DATA.has(job) or not Bonds._valid(state) or Party._record(state).is_empty() or Bonds.profile(state,job).get("status") != "friend":
		return {}
	var result: Dictionary = DATA[job].duplicate(true)
	result["ready"] = Bonds.hearts(state,job) >= 6
	return result
