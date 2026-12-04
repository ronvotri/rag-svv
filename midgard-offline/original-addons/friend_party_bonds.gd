extends RefCounted
## W46-01: pure transactional Party bond rules. No Save writes or combat hooks.
## Caller must supply a durable native adventure identity and verified FRIEND
## NPC identities (not just player/guest class IDs). No network/training credit.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Quest = preload("friend_mira_quest.gd")
const Story8 = preload("friend_story8.gd")
const KEY := "party_bond_run_v1"
const CLEAR_POINTS := 2
const FIRST_MAP_BONUS := 5
const MILESTONES := {2:"Bạn bè", 4:"Thân thiết", 6:"Ăn ý", 8:"Tri kỷ", 10:"Đồng đội tin cậy"}

static func _serial(value: Variant, minimum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= minimum and float(value) <= 9007199254740991.0

static func _jobs(values: Array) -> bool:
	if values.size() > 3:
		return false
	var seen: Array = []
	for job in values:
		if not job is String or not Bonds.JOB_RARITY.has(job) or seen.has(job):
			return false
		seen.append(job)
	return true

static func _record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	var raw: Variant = state.get(KEY, {"version":1, "last_serial":0, "active":{}, "first_clears":{}})
	if not raw is Dictionary or raw.get("version") != 1 or not _serial(raw.get("last_serial"), 0) or not raw.get("active") is Dictionary or not raw.get("first_clears") is Dictionary:
		return {}
	var active: Dictionary = raw["active"]
	if not active.is_empty():
		if not _serial(active.get("serial"), int(raw["last_serial"]) + 1) or not active.get("stage") is String or not Catalog.STAGE_DATA.has(active["stage"]) or not active.get("jobs") is Array or not _jobs(active["jobs"]):
			return {}
		if active.has("story8"):
			if not active["story8"] is Dictionary:
				return {}
			for job in active["story8"]:
				if not active["jobs"].has(job) or not _serial(active["story8"][job],0) or int(active["story8"][job]) > 1:
					return {}
	for job in raw["first_clears"]:
		var maps: Variant = raw["first_clears"][job]
		if not Bonds.JOB_RARITY.has(job) or not maps is Dictionary:
			return {}
		for stage in maps:
			if not Catalog.STAGE_DATA.has(stage) or maps[stage] != true:
				return {}
	return raw.duplicate(true)

static func _state(profile: Dictionary, expected: Dictionary) -> Dictionary:
	var settings: Variant = profile.get("settings", {})
	if not settings is Dictionary or not settings.get(Quest.LEGACY_FRIENDS, []) is Array:
		return {}
	var state := Bonds.migrate(settings.get(Quest.KEY, {}), settings.get(Quest.LEGACY_FRIENDS, []))
	if state.is_empty() or not Quest.same(state, expected) or _record(state).is_empty():
		return {}
	return state

static func _receipt(profile: Dictionary, state: Dictionary, status: String, changed: bool, awards: Dictionary = {}) -> Dictionary:
	var next := profile.duplicate(true)
	if changed:
		next["settings"] = next.get("settings", {})
		next["settings"][Quest.KEY] = state
	return {"ok":true, "profile":next, "state":state, "status":status, "changed":changed, "awards":awards}

static func plan_start(profile: Dictionary, expected: Dictionary, serial: int, stage: String, jobs: Array, native_stages: Dictionary, ordinary: bool, story8_enabled: bool = false) -> Dictionary:
	var state := _state(profile, expected)
	if state.is_empty():
		return Quest.reject("stale_or_invalid_profile")
	if not ordinary or not _serial(serial, 1) or Catalog.allowed_stages(native_stages).get(stage) != true or not _jobs(jobs):
		return Quest.reject("ineligible_party_run")
	var record := _record(state)
	var active: Dictionary = record["active"]
	if not active.is_empty():
		if int(active["serial"]) == serial and active["stage"] == stage:
			# Resume cannot add friends to the immutable starting roster.
			return _receipt(profile, state, "existing", false)
		return Quest.reject("previous_party_run_active")
	if serial <= int(record["last_serial"]):
		return Quest.reject("stale_party_serial")
	var eligible: Array = []
	for job in jobs:
		if Bonds.profile(state, job).get("status") == "friend":
			eligible.append(job)
	record["active"] = {"serial":serial, "stage":stage, "jobs":eligible}
	if story8_enabled:
		record["active"]["story8"] = Story8.capture(state,stage,eligible)
	state[KEY] = record
	return _receipt(profile, state, "new", true)

static func plan_finish(profile: Dictionary, expected: Dictionary, serial: int, stage: String, final_jobs: Array, verified_clear: bool) -> Dictionary:
	var state := _state(profile, expected)
	if state.is_empty():
		return Quest.reject("stale_or_invalid_profile")
	if not _serial(serial, 1) or not Catalog.STAGE_DATA.has(stage) or not _jobs(final_jobs):
		return Quest.reject("invalid_party_finish")
	var record := _record(state)
	var active: Dictionary = record["active"]
	if active.is_empty() or int(active["serial"]) != serial or active["stage"] != stage:
		return Quest.reject("wrong_or_closed_party_run")
	var awards: Dictionary = {}
	if verified_clear:
		for job in active["jobs"]:
			var row := Bonds.profile(state, job)
			if not final_jobs.has(job) or row.get("status") != "friend":
				continue
			var maps: Dictionary = record["first_clears"].get(job, {})
			var first := not maps.has(stage)
			var before: int = int(row["points"])
			row["points"] = mini(Bonds.MAX_POINTS, before + CLEAR_POINTS + (FIRST_MAP_BONUS if first else 0))
			maps[stage] = true
			record["first_clears"][job] = maps
			state["friends"][job] = row
			awards[job] = {"points":int(row["points"]) - before, "first_map":first, "hearts":Bonds.hearts(state, job)}
			var journey: Dictionary = active.get("story8",{})
			if journey.has(job):
				var update := Story8.advance(state,job,stage,int(journey[job]))
				if not update.is_empty():
					awards[job]["story8"] = update
					awards[job]["points"] = int(Bonds.profile(state,job)["points"]) - before
					awards[job]["hearts"] = Bonds.hearts(state,job)
	record["last_serial"] = serial
	record["active"] = {}
	state[KEY] = record
	return _receipt(profile, state, "cleared" if verified_clear else "abandoned", true, awards)

static func milestone(state: Dictionary, job: String) -> Dictionary:
	var row := Bonds.profile(state, job)
	var hearts := Bonds.hearts(state, job)
	var current := 0
	var next := 2
	if row.get("status") == "friend":
		for level in [2, 4, 6, 8, 10]:
			if hearts >= level:
				current = level
		next = 0 if current == 10 else current + 2
	return {"hearts":hearts, "points":int(row.get("points", 0)), "current":current, "title":MILESTONES.get(current, "Chưa kết bạn"), "next":next, "next_points":next * Bonds.POINTS_PER_HEART, "relationship":str(row.get("relationship", "platonic"))}

# 8-heart passive: read-only, no persisted stats, no item or charge costs.
# The native caller supplies only living recruited NPC identities.
static func guard8_count(state: Dictionary, serial: int, live_jobs: Array) -> int:
	if not _serial(serial,1) or not _jobs(live_jobs):
		return 0
	var active: Dictionary = _record(state).get("active",{})
	if active.is_empty() or int(active["serial"]) != serial:
		return 0
	var count := 0
	for job in live_jobs:
		var row := Bonds.profile(state,job)
		if active["jobs"].has(job) and row.get("status") == "friend" and int(row["points"]) >= 80:
			count += 1
	return mini(3,count)

static func guard8_damage(base: Variant, count: int) -> Variant:
	if not (base is int or base is float) or not is_finite(float(base)) or float(base) <= 0.0 or count < 1 or count > 3:
		return base
	var factor: float = 1.0 - float(count)*0.05
	return mini(int(base),maxi(1,ceili(float(base)*factor-0.000000001))) if base is int else minf(float(base),maxf(0.01,float(base)*factor))

# W46 ultimate: one shared Party activation per ordinary adventure.
# Ledger is distinct from immutable starting roster/snapshot. Reopening a
# saved run cannot restore a spent activation. Timed effects are transient.
const ULT10_KEY := "ultimate10_v1"
const ULT10_DATA := {
	"acolyte":{"name":"Mira","title":"Ánh sáng đồng hành","kind":"heal","fraction":0.35,"radius":8,"limit":4,"description":"Hồi 35% HP tối đa cho đồng đội còn sống trong bán kính 8m."},
	"swordsman":{"name":"Alden","title":"Thành lũy của hai ta","kind":"ward","fraction":0.6,"seconds":8,"description":"Giảm 60% sát thương quái lên người chơi trong 8 giây."},
	"mage":{"name":"Eira","title":"Băng trận đồng lòng","kind":"control","status":"freeze","seconds":4,"radius":6,"limit":6,"description":"Đóng băng tối đa 6 quái thường quanh người chơi trong 4 giây."},
	"archer":{"name":"Elowen","title":"Mưa tên che lối","kind":"control","status":"stun","seconds":3,"radius":10,"limit":5,"description":"Làm choáng tối đa 5 quái thường trong bán kính 10m, kéo dài 3 giây."},
	"thief":{"name":"Riku","title":"Khoảnh khắc thoát hiểm","kind":"ward","fraction":0.8,"seconds":4,"description":"Giảm 80% sát thương quái lên người chơi trong 4 giây."},
	"merchant":{"name":"Mino","title":"Chuyến tiếp tế đặc biệt","kind":"heal","fraction":0.5,"radius":8,"limit":1,"player_only":true,"description":"Hồi 50% HP tối đa cho người chơi."},
	"novice":{"name":"Nao","title":"Không bỏ ai lại","kind":"heal","fraction":0.45,"radius":8,"limit":1,"description":"Hồi 45% HP tối đa cho đồng đội còn sống có tỷ lệ HP thấp nhất. Không hồi sinh."},
	"gunslinger":{"name":"Cole","title":"Vòng hỏa lực","kind":"control","status":"stun","seconds":3,"radius":12,"limit":8,"description":"Làm choáng tối đa 8 quái thường trong bán kính 12m trong 3 giây."},
	"taekwon":{"name":"Haneul","title":"Phá vòng vây","kind":"control","status":"stun","seconds":5,"radius":4,"limit":4,"description":"Làm choáng tối đa 4 quái thường áp sát trong 5 giây."},
	"ninja":{"name":"Kira","title":"Ảnh trận băng giá","kind":"control","status":"freeze","seconds":3,"radius":8,"limit":8,"description":"Đóng băng tối đa 8 quái thường trong bán kính 8m trong 3 giây."},
	"doram":{"name":"Lumi","title":"Linh thú tụ hội","kind":"heal","fraction":0.25,"radius":10,"limit":4,"pet":true,"description":"Khi Pet thật ở gần, hồi 25% HP tối đa cho đồng đội còn sống trong bán kính 10m."},
}

static func ultimate10_record(state: Dictionary, serial: int) -> Dictionary:
	var active: Dictionary = _record(state).get("active",{})
	if not _serial(serial,1) or active.is_empty() or int(active["serial"]) != serial:
		return {}
	var raw: Variant = state.get(ULT10_KEY,{"version":1,"serial":serial,"job":""})
	if not raw is Dictionary or raw.get("version") != 1 or not _serial(raw.get("serial"),1) or int(raw["serial"]) > serial or not raw.get("job") is String or (raw["job"] != "" and not ULT10_DATA.has(raw["job"])):
		return {}
	if int(raw["serial"]) < serial:
		return {"version":1,"serial":serial,"job":""}
	if not str(raw["job"]).is_empty() and not active["jobs"].has(raw["job"]):
		return {}
	return raw.duplicate(true)

static func ultimate10_ready(state: Dictionary, serial: int, job: String, living_nearby: Array) -> bool:
	if not ULT10_DATA.has(job) or not _jobs(living_nearby) or not living_nearby.has(job):
		return false
	var record := ultimate10_record(state,serial)
	var active: Dictionary = _record(state).get("active",{})
	var row := Bonds.profile(state,job)
	return not record.is_empty() and record["job"] == "" and active.get("jobs",[]).has(job) and row.get("status") == "friend" and int(row.get("points",0)) == 100

static func plan_ultimate10(profile: Dictionary, expected: Dictionary, serial: int, job: String, living_nearby: Array) -> Dictionary:
	var state := _state(profile,expected)
	if state.is_empty() or not ultimate10_ready(state,serial,job,living_nearby) or not profile.get("settings",{}).get(Quest.LEGACY_FRIENDS,[]).has(job):
		return Quest.reject("ultimate_not_available")
	state[ULT10_KEY] = {"version":1,"serial":serial,"job":job}
	return _receipt(profile,state,"ultimate10_spent",true)

static func ultimate10_hint(state: Dictionary, job: String, recruited: bool) -> Dictionary:
	if not recruited or not ULT10_DATA.has(job) or not Bonds._valid(state) or _record(state).is_empty() or Bonds.profile(state,job).get("status") != "friend":
		return {}
	var result: Dictionary = ULT10_DATA[job].duplicate(true)
	result["ready"] = Bonds.hearts(state,job) == 10
	return result

static func ward10_damage(base: Variant, fraction: float) -> Variant:
	if not (base is int or base is float) or not is_finite(float(base)) or float(base) <= 0.0 or not is_finite(fraction) or fraction <= 0.0 or fraction > 0.80:
		return base
	return mini(int(base),maxi(1,ceili(float(base)*(1.0-fraction)-0.000000001))) if base is int else minf(float(base),maxf(0.01,float(base)*(1.0-fraction)))
