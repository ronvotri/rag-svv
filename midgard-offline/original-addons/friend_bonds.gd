extends RefCounted
## Wave 45 foundation. Pure relationship and per-map encounter state.
## No world spawning, Save writes, party mutation or romance events here.
## The runtime adapter must supply verified native stage IDs, real adventure
## serials and callbacks from actual rescue/quest events before enabling this.

const SCHEMA := 1
const MAX_HEARTS := 10
const POINTS_PER_HEART := 10
const MAX_POINTS := MAX_HEARTS * POINTS_PER_HEART
const JOB_RARITY := {
	"acolyte": "Normal", "swordsman": "Normal", "mage": "Normal",
	"archer": "Normal", "thief": "Normal", "merchant": "Normal",
	"novice": "Normal", "gunslinger": "Rare", "taekwon": "Rare",
	"ninja": "Ultra Rare", "doram": "Ultra Rare",
}
# Disjoint rarity bands, not independent rolls per NPC.
# Provisional balancing: base 20/8/2, capped at 35/25/15 with pity.
const RARITY_ORDER := ["Ultra Rare", "Rare", "Normal"]
const BASE_CHANCE := {"Normal": 20, "Rare": 8, "Ultra Rare": 2}
const MAX_CHANCE := {"Normal": 35, "Rare": 25, "Ultra Rare": 15}
const STATUS_ORDER := ["unmet", "met", "quest", "friend"]

static func fresh() -> Dictionary:
	return {"version": SCHEMA, "friends": {}, "misses": {},
		"active_run": {}, "last_run_serial": 0}


static func _valid(state: Dictionary) -> bool:
	return state.get("version") == SCHEMA and state.get("friends") is Dictionary \
		and state.get("misses") is Dictionary and state.get("active_run") is Dictionary \
		and (state.get("last_run_serial") is int or state.get("last_run_serial") is float)


static func profile(state: Dictionary, job: String) -> Dictionary:
	if not _valid(state) or not JOB_RARITY.has(job):
		return {}
	var stored: Variant = state["friends"].get(job, {})
	var row: Dictionary = stored.duplicate(true) if stored is Dictionary else {}
	var status: String = str(row.get("status", "unmet"))
	row["status"] = status if STATUS_ORDER.has(status) else "unmet"
	row["points"] = clampi(int(row.get("points", 0)), 0, MAX_POINTS)
	# The relationship is explicitly chosen in a later wave, never inferred
	# from points. Preserve existing fields for forwards-compatible saves.
	if not row.has("relationship"):
		row["relationship"] = "platonic"
	if not row.get("story_awards", {}) is Dictionary:
		row["story_awards"] = {}
	return row


static func migrate(raw: Variant, legacy_friends: Array) -> Dictionary:
	# Read-only migration: caller decides whether/how to persist. Invalid or
	# future schema returns empty sentinel; never overwrite the old data.
	if not raw is Dictionary:
		return {}
	var result: Dictionary = fresh() if raw.is_empty() else raw.duplicate(true)
	if not _valid(result):
		return {}
	for entry in legacy_friends:
		var job: String = str(entry)
		if not JOB_RARITY.has(job):
			continue
		var row: Dictionary = profile(result, job)
		row["status"] = "friend"
		row["points"] = maxi(20, int(row["points"]))
		result["friends"][job] = row
	return result


static func hearts(state: Dictionary, job: String) -> int:
	var row: Dictionary = profile(state, job)
	return floori(float(row.get("points", 0)) / float(POINTS_PER_HEART))


static func validate_bindings(assignments: Dictionary, native_stages: Dictionary) -> bool:
	# An empty stage binding is not treated as an eligible map. Runtime must
	# resolve its IDs against verified native adventure stages, not UI text.
	for job in assignments:
		if not job is String or not JOB_RARITY.has(job):
			return false
		var stage: Variant = assignments[job]
		if not stage is String or stage.is_empty() or not native_stages.has(stage):
			return false
		if native_stages[stage] != true:
			return false
	return true


static func map_summary(state: Dictionary, stage: String, assignments: Dictionary) -> Dictionary:
	var result := {"total": 0, "met": 0, "friends": 0, "unmet": 0, "quests": 0}
	if not _valid(state) or stage.is_empty():
		return result
	for job in JOB_RARITY:
		if str(assignments.get(job, "")) != stage:
			continue
		result["total"] += 1
		var status: String = str(profile(state, job).get("status", "unmet"))
		if status == "unmet":
			result["unmet"] += 1
		else:
			result["met"] += 1
		if status == "friend":
			result["friends"] += 1
		elif status == "quest":
			result["quests"] += 1
	return result


static func _eligible(state: Dictionary, stage: String, assignments: Dictionary) -> Dictionary:
	var groups := {"Normal": [], "Rare": [], "Ultra Rare": []}
	# Dictionary order is authored/stable; no dependency on save ordering.
	for job in JOB_RARITY:
		if str(assignments.get(job, "")) != stage:
			continue
		if profile(state, job).get("status") == "friend":
			continue
		groups[JOB_RARITY[job]].append(job)
	return groups


static func _miss_count(state: Dictionary, stage: String, rarity: String) -> int:
	var counters: Variant = state["misses"].get(stage, {})
	return clampi(int(counters.get(rarity, 0)), 0, 100) if counters is Dictionary else 0


static func chance(state: Dictionary, stage: String, rarity: String) -> int:
	if not _valid(state) or not BASE_CHANCE.has(rarity):
		return 0
	return mini(int(MAX_CHANCE[rarity]), int(BASE_CHANCE[rarity]) + _miss_count(state, stage, rarity))


static func begin_run(state: Dictionary, serial: int, stage: String, assignments: Dictionary,
		native_stages: Dictionary, roll: int, pick: int, ordinary_adventure: bool) -> Dictionary:
	# serial is monotonic in the future save adapter; a resumed run uses its
	# original serial. Empty return is invalid, not a successful empty roll.
	if not ordinary_adventure or not _valid(state) or serial <= 0 or stage.is_empty() or roll < 0 or roll >= 100 or pick < 0:
		return {}
	if not validate_bindings(assignments, native_stages) or native_stages.get(stage) != true:
		return {}
	var active: Dictionary = state["active_run"]
	if not active.is_empty():
		if int(active.get("serial", -1)) == serial and active.get("stage") == stage:
			return active.duplicate(true)
		return {}
	if serial <= int(state["last_run_serial"]):
		return {}
	var groups: Dictionary = _eligible(state, stage, assignments)
	var chosen := ""
	var rarities: Array[String] = []
	for rarity in RARITY_ORDER:
		if not groups[rarity].is_empty():
			rarities.append(rarity)
	# Mira remains guaranteed until friendship on her eligible map.
	if groups["Normal"].has("acolyte"):
		chosen = "acolyte"
	else:
		# Give discovered unfinished quests priority, rotate the least recently
		# offered first. The native/map/pet/party eligibility gates still apply.
		var served_raw: Variant = state.get("retry_last_served_v1",{})
		var served: Dictionary = served_raw.duplicate(true) if served_raw is Dictionary else {}
		var oldest: int = 0
		for job in JOB_RARITY:
			if not groups[JOB_RARITY[job]].has(job) or profile(state,job).get("status") not in ["met","quest"]:
				continue
			var raw: Variant = served.get(job,0)
			var previous: int = clampi(int(raw),0,serial) if (raw is int or raw is float) and is_finite(float(raw)) else 0
			if chosen.is_empty() or previous < oldest:
				chosen = job
				oldest = previous
		if not chosen.is_empty():
			served[chosen] = serial
			state["retry_last_served_v1"] = served
	if chosen.is_empty():
		var edge := 0
		for rarity in rarities:
			edge += chance(state, stage, rarity)
			if roll < edge:
				var group: Array = groups[rarity]
				chosen = str(group[pick % group.size()])
				break
	var next := {"serial": serial, "stage": stage, "job": chosen,
		"eligible_rarities": rarities, "rescued": false}
	state["active_run"] = next
	return next.duplicate(true)


static func complete_rescue(state: Dictionary, serial: int, job: String) -> bool:
	if not _valid(state) or not JOB_RARITY.has(job):
		return false
	var active: Dictionary = state["active_run"]
	if int(active.get("serial", -1)) != serial or active.get("job") != job or bool(active.get("rescued", false)):
		return false
	var row: Dictionary = profile(state, job)
	if row.get("status") == "friend":
		return false
	if row.get("status") == "unmet":
		row["status"] = "met"
		row["points"] = maxi(10, int(row["points"]))
	state["friends"][job] = row
	active["rescued"] = true
	return true


static func accept_quest(state: Dictionary, job: String) -> bool:
	if not _valid(state) or not JOB_RARITY.has(job):
		return false
	var row: Dictionary = profile(state, job)
	if row.get("status") != "met":
		return false
	row["status"] = "quest"
	state["friends"][job] = row
	return true


static func complete_friend_quest(state: Dictionary, job: String, verified_objectives: bool) -> bool:
	# Only the future native objective adapter may call this after real
	# map/kill/item/pet conditions pass. No automatic account-stat unlock.
	if not verified_objectives or not _valid(state) or not JOB_RARITY.has(job):
		return false
	var row: Dictionary = profile(state, job)
	if row.get("status") != "quest":
		return false
	row["status"] = "friend"
	row["points"] = maxi(20, int(row["points"]))
	state["friends"][job] = row
	return true


static func award_story_bond(state: Dictionary, job: String, event_id: String, points: int) -> bool:
	# Only one award per verified authored event. Repeatable adventure bond
	# awards require separate run-serial and balance rules in a later wave.
	if not _valid(state) or not JOB_RARITY.has(job) or event_id.is_empty() or points <= 0:
		return false
	var row: Dictionary = profile(state, job)
	if row.get("status") != "friend":
		return false
	var awards: Dictionary = row.get("story_awards", {}).duplicate(true)
	if awards.has(event_id):
		return false
	awards[event_id] = true
	row["story_awards"] = awards
	row["points"] = mini(MAX_POINTS, int(row["points"]) + mini(points, MAX_POINTS))
	state["friends"][job] = row
	return true


static func finish_run(state: Dictionary, serial: int, qualified: bool) -> bool:
	if not _valid(state):
		return false
	var active: Dictionary = state["active_run"]
	if int(active.get("serial", -1)) != serial or serial <= int(state["last_run_serial"]):
		return false
	if qualified:
		var stage: String = str(active["stage"])
		var stored: Variant = state["misses"].get(stage, {})
		var counters: Dictionary = stored.duplicate(true) if stored is Dictionary else {}
		var job: String = str(active.get("job", ""))
		var encountered: String = str(JOB_RARITY.get(job, ""))
		for rarity in active.get("eligible_rarities", []):
			if BASE_CHANCE.has(rarity):
				# Pity is per map/rarity, based on encounter roll, not reward.
				counters[rarity] = 0 if rarity == encountered else mini(100, _miss_count(state, stage, rarity) + 1)
		state["misses"][stage] = counters
	state["last_run_serial"] = serial
	state["active_run"] = {}
	return true
