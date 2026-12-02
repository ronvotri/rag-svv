extends RefCounted
## Lumi, Doram / Ultra Rare. Pure quest transaction rules, no native
## activation. A native adapter must construct pet evidence from a real
## owned, currently active companion; never from UI input or a save claim.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "doram"
const STAGE := "payon"
const KEY := "lumi_rescue_v1"
const TARGETS := {"lumi_wolf_1":"wolf", "lumi_wolf_2":"wolf", "lumi_spore":"spore"}
const HERBS := ["lumi_herb_1", "lumi_herb_2"]

# The pet id is opaque until the original pet catalog is audited. Require
# ownership, active native entity, alive state and this exact run serial.
# No species restrictions, no payment/consumption of the pet.
static func pet_ready(evidence: Dictionary, serial: int, stage: String) -> bool:
	var pet_id: Variant = evidence.get("pet_id")
	return serial > 0 and stage == STAGE and evidence.get("verified_native") == true and pet_id is String and not str(pet_id).is_empty() and evidence.get("owned") == true and evidence.get("active") == true and evidence.get("alive") == true and evidence.get("stage") == STAGE and evidence.get("serial") == serial

static func _tokens(value: Variant, allowed: Array) -> bool:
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
		return {"version":1, "killed":[], "herbs":[], "rescued":false, "delivered":false}
	var raw: Variant = state[KEY]
	if not raw is Dictionary or raw.get("version") != 1 or not raw.get("rescued") is bool or not raw.get("delivered") is bool:
		return {}
	if not _tokens(raw.get("killed"), TARGETS.keys()) or not _tokens(raw.get("herbs"), HERBS):
		return {}
	if raw["rescued"] != raw["delivered"]:
		return {}
	if raw["delivered"] and (raw["killed"].size() != TARGETS.size() or not raw["herbs"].is_empty()):
		return {}
	return {"version":1, "killed":raw["killed"].duplicate(), "herbs":raw["herbs"].duplicate(), "rescued":raw["rescued"], "delivered":raw["delivered"]}

static func native_map_contract(stages: Dictionary, monsters: Dictionary) -> bool:
	if Catalog.resolve(stages).is_empty():
		return false
	var data: Dictionary = stages[STAGE]
	if str(data.get("unlock", "")) != "prontera":
		return false
	var spawns: String = JSON.stringify(data.get("spawns", []))
	for token in TARGETS:
		var id: String = TARGETS[token]
		var mob: Variant = monsters.get(id, {})
		if not mob is Dictionary or float(mob.get("hp", mob.get("max_hp", 0))) <= 0.0 or bool(mob.get("dummy", false)) or not spawns.contains('"' + id + '"'):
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

static func remaining_herbs(state: Dictionary) -> Array:
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return []
	var result: Array = HERBS.duplicate()
	for token in row["herbs"]:
		result.erase(token)
	return result

static func _meet(state: Dictionary, serial: int, stage: String) -> bool:
	if not active(state, serial, stage, false):
		return false
	var row := record(state)
	var prior := Bonds.profile(state, JOB)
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
	match event:
		"kill":
			if not TARGETS.has(token) or TARGETS[token] != monster or row["killed"].has(token):
				return false
			row["killed"].append(token)
		"collect":
			if not monster.is_empty() or not HERBS.has(token) or row["herbs"].has(token):
				return false
			row["herbs"].append(token)
		_:
			return false
	state[KEY] = row
	return true

static func ready(state: Dictionary, serial: int, stage: String, pet: Dictionary) -> bool:
	var row := record(state)
	return active(state, serial, stage) and Bonds.profile(state, JOB).get("status") == "quest" and not row.is_empty() and not row["delivered"] and row["killed"].size() == TARGETS.size() and row["herbs"].size() == HERBS.size() and pet_ready(pet, serial, stage)

static func _turn_in(state: Dictionary, serial: int, stage: String, pet: Dictionary) -> bool:
	if not ready(state, serial, stage, pet) or not Bonds.complete_friend_quest(state, JOB, true):
		return false
	var row := record(state)
	row["rescued"] = true
	row["delivered"] = true
	row["herbs"] = []
	state[KEY] = row
	return Bonds.finish_run(state, serial, true)

# Never modify a native inventory/pet record. A QA-only native transaction
# will be added only after the original pet API has been inspected.
static func plan(profile: Dictionary, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, pet: Dictionary, token: String = "", monster: String = "") -> Dictionary:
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
	# Losing/dismissing a pet pauses quest credit. Abandon stays possible
	# without a pet and retains confirmed objectives; no pity awarded.
	var may_progress := eligible and pet_ready(pet, serial, stage)
	match event:
		"meet":
			ok = may_progress and token.is_empty() and monster.is_empty() and _meet(state, serial, stage)
		"kill", "collect":
			ok = may_progress and _objective(state, serial, stage, event, token, monster)
		"turn_in":
			ok = may_progress and token.is_empty() and monster.is_empty() and _turn_in(state, serial, stage, pet)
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
		return "Đã hoàn thành Cứu lấy Cục Bông."
	return "Cứu lấy Cục Bông · Payon Forest\nThú cưng cần đang đồng hành\nThảo dược: %d/2 · Quái nhiệm vụ: %d/3\nCùng Lumi cứu sinh vật bị thương." % [row["herbs"].size(), row["killed"].size()]
