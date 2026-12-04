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
