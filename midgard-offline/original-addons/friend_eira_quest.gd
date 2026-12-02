extends RefCounted
## Eira (Mage): separate quest-only reagent pickups and verified monster
## defeats. Pure planning rules only; not installed or scheduled in native
## gameplay. The future adapter must prove actual proximity/native deaths.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "mage"
const STAGE := "pay_cave"
const KEY := "eira_research_v1"
const TARGETS := {"eira_horong_1":"horong", "eira_horong_2":"horong", "eira_skeleton":"skeleton"}
const REAGENTS := ["eira_crystal_1", "eira_crystal_2"]

static func _unique_tokens(value: Variant, allowed: Array) -> bool:
	if not value is Array:
		return false
	var seen: Array = []
	for token in value:
		if not token is String or not allowed.has(token) or seen.has(token):
			return false
		seen.append(token)
	return true

static func record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	if not state.has(KEY):
		return {"version":1, "killed":[], "collected":[], "delivered":false}
	var raw: Variant = state[KEY]
	if not raw is Dictionary or raw.get("version") != 1 or not raw.get("delivered") is bool:
		return {}
	if not _unique_tokens(raw.get("killed"), TARGETS.keys()) or not _unique_tokens(raw.get("collected"), REAGENTS):
		return {}
	if raw["delivered"] and (raw["killed"].size() != TARGETS.size() or not raw["collected"].is_empty()):
		return {}
	return {"version":1, "killed":raw["killed"].duplicate(), "collected":raw["collected"].duplicate(), "delivered":raw["delivered"]}

static func native_contract(stages: Dictionary, monsters: Dictionary) -> bool:
	if Catalog.resolve(stages).is_empty():
		return false
	var map: Dictionary = stages[STAGE]
	if str(map.get("unlock", "")) != "payon":
		return false
	var spawns: String = JSON.stringify(map.get("spawns", []))
	for token in TARGETS:
		var monster: String = TARGETS[token]
		var data: Variant = monsters.get(monster, {})
		if not data is Dictionary or float(data.get("hp", data.get("max_hp", 0))) <= 0.0 or bool(data.get("dummy", false)) or not spawns.contains('"' + monster + '"'):
			return false
	return true

static func active(state: Dictionary, serial: int, stage: String, met: bool = true) -> bool:
	if not Bonds._valid(state) or serial <= 0 or stage != STAGE:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial", -1)) == serial and run.get("stage") == STAGE and run.get("job") == JOB and (not met or run.get("rescued") == true)

static func remaining_targets(state: Dictionary) -> Dictionary:
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return {}
	var result: Dictionary = TARGETS.duplicate()
	for token in row["killed"]:
		result.erase(token)
	return result

static func remaining_reagents(state: Dictionary) -> Array:
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return []
	var result: Array = REAGENTS.duplicate()
	for token in row["collected"]:
		result.erase(token)
	return result

static func _meet(state: Dictionary, serial: int, stage: String) -> bool:
	if not active(state, serial, stage, false):
		return false
	var row := record(state)
	var prior: Dictionary = Bonds.profile(state, JOB)
	if row.is_empty() or row["delivered"] or prior.get("status") == "friend" or (prior.get("status") == "quest" and not state.has(KEY)):
		return false
	if not Bonds.complete_rescue(state, serial, JOB):
		return false
	if Bonds.profile(state, JOB).get("status") == "met" and not Bonds.accept_quest(state, JOB):
		return false
	if Bonds.profile(state, JOB).get("status") != "quest":
		return false
	state[KEY] = row
	return true

static func _objective(state: Dictionary, serial: int, stage: String, event: String, token: String, monster: String) -> bool:
	if not active(state, serial, stage) or Bonds.profile(state, JOB).get("status") != "quest" or not state.has(KEY):
		return false
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return false
	if event == "kill":
		if not TARGETS.has(token) or TARGETS[token] != monster or row["killed"].has(token):
			return false
		row["killed"].append(token)
	elif event == "collect":
		# Collection is independent of monster drops. Never treat a kill
		# token or native inventory item as a verified crystal interaction.
		if not monster.is_empty() or not REAGENTS.has(token) or row["collected"].has(token):
			return false
		row["collected"].append(token)
	else:
		return false
	state[KEY] = row
	return true

static func ready(state: Dictionary, serial: int, stage: String) -> bool:
	var row := record(state)
	return active(state, serial, stage) and Bonds.profile(state, JOB).get("status") == "quest" and not row.is_empty() and not row["delivered"] and row["killed"].size() == TARGETS.size() and row["collected"].size() == REAGENTS.size()

static func _turn_in(state: Dictionary, serial: int, stage: String) -> bool:
	if not ready(state, serial, stage):
		return false
	if not Bonds.complete_friend_quest(state, JOB, true):
		return false
	var row := record(state)
	row["delivered"] = true
	row["collected"] = []
	state[KEY] = row
	return Bonds.finish_run(state, serial, true)

# An event plans a complete profile replacement. The future adapter owns
# spatial/combat verification and save commit. No save I/O, RNG or inventory
# mutation here; a stale or rejected transaction cannot change its input.
static func plan(profile: Dictionary, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, token: String = "", monster: String = "") -> Dictionary:
	var settings: Variant = profile.get("settings", {})
	if not settings is Dictionary:
		return Mira.reject("invalid_profile")
	var legacy: Variant = settings.get(Mira.LEGACY_FRIENDS, [])
	var old: Variant = settings.get("svv_friend_quests", {})
	if not legacy is Array or legacy.has(JOB) or not old is Dictionary or old.has(JOB):
		return Mira.reject("legacy_or_recruited_friend")
	var state := Bonds.migrate(settings.get(Mira.KEY, {}), legacy)
	if state.is_empty() or not Mira.same(state, expected) or record(state).is_empty() or Bonds.profile(state, JOB).get("status") == "friend":
		return Mira.reject("stale_or_invalid_checkpoint")
	var ok := false
	match event:
		"meet":
			ok = eligible and token.is_empty() and monster.is_empty() and _meet(state, serial, stage)
		"kill", "collect":
			ok = eligible and _objective(state, serial, stage, event, token, monster)
		"turn_in":
			ok = eligible and token.is_empty() and monster.is_empty() and _turn_in(state, serial, stage)
		"abandon":
			ok = token.is_empty() and monster.is_empty() and active(state, serial, stage, false) and Bonds.finish_run(state, serial, false)
	if not ok:
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "turn_in":
		var friends: Array = legacy.duplicate()
		friends.append(JOB)
		next["settings"][Mira.LEGACY_FRIENDS] = friends
	next["settings"][Mira.KEY] = state
	return {"ok":true, "profile":next, "state":state}

static func detail(state: Dictionary) -> String:
	if not state.has(KEY):
		return ""
	var row := record(state)
	if row.is_empty():
		return ""
	if row["delivered"]:
		return "Đã hoàn thành Thí nghiệm dang dở."
	return "Thí nghiệm dang dở · Payon Cave\nTinh thể ma lực: %d/2\nQuái nhiệm vụ: %d/3\nThu thập tinh thể trong hang và cùng Eira dọn quái." % [row["collected"].size(), row["killed"].size()]
