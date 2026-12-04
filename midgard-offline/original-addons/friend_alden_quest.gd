extends RefCounted
## Alden — sequential defense, not a global kill-count quest.
## Pure transaction planner; never enabled until native spawn/death/zone QA.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "swordsman"
const STAGE := "orc"
const KEY := "alden_defense_v1"
const SNAPSHOT_KEY := "svv_w45_alden_guest"
const RADIUS := 12.0
const HOLD_SECONDS := 2.0
const WAVE_COUNT := 3
const WAVES := [
	{"alden_scout_1":"scout", "alden_scout_2":"scout"},
	{"alden_raider_1":"raider", "alden_raider_2":"raider", "alden_scout_3":"scout"},
	{"alden_commander":"commander", "alden_raider_3":"raider", "alden_raider_4":"raider"},
]

static func _finite_nonnegative(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0

static func native_lineup(stages: Dictionary, monsters: Dictionary) -> Dictionary:
	if Catalog.resolve(stages).is_empty():
		return {}
	var map: Dictionary = stages[STAGE]
	if str(map.get("unlock", "")) != "pay_cave":
		return {}
	# Match exact quoted monster IDs in the evaluated original spawn table.
	# Never accept a boss merely because the same map references it.
	var spawns: String = JSON.stringify(map.get("spawns", []))
	var candidates: Array[Dictionary] = []
	for id in monsters:
		if not id is String or id.is_empty() or not spawns.contains('"' + id + '"') or id == str(map.get("boss", "")):
			continue
		var mob: Variant = monsters[id]
		if not mob is Dictionary or mob.get("dummy", false) == true or mob.get("mvp", false) == true:
			continue
		if not str(mob.get("boss", "")).to_lower() in ["", "false", "0", "none"]:
			continue
		var hp: Variant = mob.get("hp", mob.get("max_hp", 0))
		if not _finite_nonnegative(hp) or float(hp) <= 0.0:
			continue
		candidates.append({"id":id,"hp":float(hp)})
	if candidates.size() < 3:
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.id) < str(b.id) if float(a.hp) == float(b.hp) else float(a.hp) < float(b.hp))
	# Commander is a quest role assigned to a strong ordinary monster.
	# No altered MVP, invented species, stat buff, reward or drop mutation.
	return {"scout":candidates[0].id, "raider":candidates[candidates.size() / 2].id, "commander":candidates.back().id}

static func _valid_lineup(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 3:
		return false
	var seen: Array = []
	for role in ["scout","raider","commander"]:
		var id: Variant = value.get(role)
		if not id is String or id.is_empty() or seen.has(id):
			return false
		seen.append(id)
	return true

static func _fresh_record() -> Dictionary:
	return {"version":1,"lineup":{},"cleared":0,"wave_open":false,"killed":[],"delivered":false}

static func record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	if not state.has(KEY):
		return _fresh_record()
	var row: Variant = state[KEY]
	if not row is Dictionary or row.get("version") != 1 or not _valid_lineup(row.get("lineup")) or not row.get("wave_open") is bool or not row.get("delivered") is bool:
		return {}
	var cleared: Variant = row.get("cleared")
	if not _finite_nonnegative(cleared) or float(cleared) != floorf(float(cleared)) or int(cleared) > WAVE_COUNT:
		return {}
	var count: int = int(cleared)
	var killed: Variant = row.get("killed")
	if not killed is Array or row["delivered"] != (count == WAVE_COUNT):
		return {}
	if (not row["wave_open"] or count == WAVE_COUNT) and not killed.is_empty():
		return {}
	if count == WAVE_COUNT and row["wave_open"]:
		return {}
	if count < WAVE_COUNT:
		var seen: Array = []
		for token in killed:
			if not token is String or not WAVES[count].has(token) or seen.has(token):
				return {}
			seen.append(token)
		# A cleared wave must advance atomically; no all-dead open wave.
		if killed.size() >= WAVES[count].size():
			return {}
	return {"version":1,"lineup":row["lineup"].duplicate(true),"cleared":count,"wave_open":row["wave_open"],"killed":killed.duplicate(),"delivered":row["delivered"]}

static func active(state: Dictionary, serial: int, stage: String, met: bool = true) -> bool:
	if not Bonds._valid(state) or serial <= 0 or stage != STAGE:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial",-1)) == serial and run.get("stage") == STAGE and run.get("job") == JOB and (not met or run.get("rescued") == true)

static func remaining_targets(state: Dictionary) -> Dictionary:
	var row := record(state)
	if row.is_empty() or row["delivered"] or not row["wave_open"] or not _valid_lineup(row["lineup"]):
		return {}
	var result: Dictionary = {}
	for token in WAVES[row["cleared"]]:
		if not row["killed"].has(token):
			result[token] = row["lineup"][WAVES[row["cleared"]][token]]
	return result

static func _zone_scope(evidence: Dictionary, serial: int, stage: String, wave: int) -> bool:
	return serial > 0 and stage == STAGE and evidence.get("verified_native") == true and evidence.get("ordinary") == true and evidence.get("zone_valid") == true and evidence.get("serial") == serial and evidence.get("stage") == STAGE and evidence.get("wave") == wave and evidence.get("guest_job") == JOB and evidence.get("guest_instance") is int and int(evidence["guest_instance"]) > 0

static func zone_ready(evidence: Dictionary, serial: int, stage: String, wave: int) -> bool:
	if not _zone_scope(evidence, serial, stage, wave) or evidence.get("player_alive") != true or evidence.get("guest_alive") != true:
		return false
	for key in ["player_distance","guest_distance"]:
		var distance: Variant = evidence.get(key)
		if not _finite_nonnegative(distance) or float(distance) > RADIUS:
			return false
	return true

static func _meet(state: Dictionary, serial: int, stage: String, lineup: Dictionary) -> bool:
	if not active(state, serial, stage, false) or not _valid_lineup(lineup):
		return false
	var row := record(state)
	var prior := Bonds.profile(state, JOB)
	if row.is_empty() or row["delivered"] or prior.get("status") == "friend" or (prior.get("status") == "quest" and not state.has(KEY)):
		return false
	if not row["lineup"].is_empty() and not Mira.same(row["lineup"], lineup):
		return false
	if not Bonds.complete_rescue(state, serial, JOB):
		return false
	if Bonds.profile(state, JOB).get("status") == "met" and not Bonds.accept_quest(state, JOB):
		return false
	if Bonds.profile(state, JOB).get("status") != "quest":
		return false
	row["lineup"] = lineup.duplicate(true)
	# A new encounter starts the missing wave, not its old partial kills.
	row["wave_open"] = false
	row["killed"] = []
	state[KEY] = row
	return true

static func _open_wave(state: Dictionary, serial: int, stage: String, evidence: Dictionary) -> bool:
	var row := record(state)
	if not active(state, serial, stage) or not state.has(KEY) or row.is_empty() or row["delivered"] or row["wave_open"] or Bonds.profile(state, JOB).get("status") != "quest":
		return false
	var hold: Variant = evidence.get("hold_seconds")
	if not zone_ready(evidence, serial, stage, int(row["cleared"]) + 1) or not _finite_nonnegative(hold) or float(hold) < HOLD_SECONDS:
		return false
	row["wave_open"] = true
	state[KEY] = row
	return true

static func _kill(state: Dictionary, serial: int, stage: String, token: String, monster: String, evidence: Dictionary) -> bool:
	var row := record(state)
	if not active(state, serial, stage) or not state.has(KEY) or row.is_empty() or row["delivered"] or not row["wave_open"] or Bonds.profile(state, JOB).get("status") != "quest":
		return false
	if not zone_ready(evidence, serial, stage, int(row["cleared"]) + 1) or evidence.get("combat_death") != true or evidence.get("quest_spawn") != true or evidence.get("token") != token or evidence.get("monster") != monster or not evidence.get("enemy_instance") is int or int(evidence["enemy_instance"]) <= 0:
		return false
	var targets := remaining_targets(state)
	if not targets.has(token) or targets[token] != monster:
		return false
	row["killed"].append(token)
	if row["killed"].size() == WAVES[row["cleared"]].size():
		row["cleared"] += 1
		row["killed"] = []
		row["wave_open"] = false
		if row["cleared"] == WAVE_COUNT:
			if not Bonds.complete_friend_quest(state, JOB, true) or not Bonds.finish_run(state, serial, true):
				return false
			row["delivered"] = true
	state[KEY] = row
	return true

static func finish_attempt(state: Dictionary, serial: int, stage: String, qualified: bool) -> bool:
	if not active(state, serial, stage, false):
		return false
	if state.has(KEY):
		var row := record(state)
		if row.is_empty() or row["delivered"]:
			return false
		row["wave_open"] = false
		row["killed"] = []
		state[KEY] = row
	return Bonds.finish_run(state, serial, qualified)

static func _retire(state: Dictionary, serial: int, stage: String) -> bool:
	return finish_attempt(state,serial,stage,false)

static func plan(profile: Dictionary, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, stages: Dictionary, monsters: Dictionary, token: String = "", monster: String = "", evidence: Dictionary = {}) -> Dictionary:
	var settings: Variant = profile.get("settings", {})
	if not settings is Dictionary:
		return Mira.reject("invalid_profile")
	var legacy: Variant = settings.get(Mira.LEGACY_FRIENDS, [])
	var old: Variant = settings.get("svv_friend_quests", {})
	if not legacy is Array or legacy.has(JOB) or not old is Dictionary or old.has(JOB):
		return Mira.reject("legacy_or_recruited_friend")
	var state := Bonds.migrate(settings.get(Mira.KEY, {}), legacy)
	var row := record(state)
	if state.is_empty() or not Mira.same(state, expected) or row.is_empty() or Bonds.profile(state, JOB).get("status") == "friend":
		return Mira.reject("stale_or_invalid_checkpoint")
	# Abandon remains possible even when the installed data contract changes.
	# Every positive objective revalidates the native deterministic lineup.
	var lineup: Dictionary = native_lineup(stages, monsters)
	var allowed: bool = eligible and _valid_lineup(lineup) and (row["lineup"].is_empty() or Mira.same(row["lineup"],lineup))
	var ok := false
	match event:
		"begin_fixture":
			if allowed and stage == STAGE and token.is_empty() and monster.is_empty() and evidence.is_empty() and state["active_run"].is_empty():
				var chosen := Bonds.begin_run(state, serial, STAGE, {JOB:STAGE}, {STAGE:true}, 0, 0, true)
				ok = chosen.get("job") == JOB
		"meet":
			ok = allowed and token.is_empty() and monster.is_empty() and evidence.is_empty() and _meet(state, serial, stage, lineup)
		"open_wave":
			ok = allowed and token.is_empty() and monster.is_empty() and _open_wave(state, serial, stage, evidence)
		"kill":
			ok = allowed and _kill(state, serial, stage, token, monster, evidence)
		"abandon":
			ok = token.is_empty() and monster.is_empty() and evidence.is_empty() and _retire(state, serial, stage)
	if not ok:
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "kill" and record(state).get("delivered") == true:
		var friends: Array = legacy.duplicate()
		friends.append(JOB)
		next["settings"][Mira.LEGACY_FRIENDS] = friends
	next["settings"][Mira.KEY] = state
	return {"ok":true,"profile":next,"state":state}

static func detail(state: Dictionary) -> String:
	if not state.has(KEY):
		return ""
	var row := record(state)
	if row.is_empty():
		return ""
	if row["delivered"]:
		return "Đã hoàn thành Phòng tuyến cuối cùng."
	var text := "Phòng tuyến cuối cùng · Orc Village\nĐợt đã giữ: %d/3" % int(row["cleared"])
	if row["wave_open"]:
		text += "\nĐợt hiện tại: %d/%d mục tiêu đã hạ." % [row["killed"].size(), WAVES[row["cleared"]].size()]
	else:
		text += "\nTập hợp với Alden trong vùng phòng thủ để bắt đầu đợt tiếp theo."
	return text + "\nGiữ cả hai còn sống và ở trong phòng tuyến. Bỏ dở chỉ giữ các đợt đã hoàn thành."


# QA-only encrypted save transaction and guest snapshot contract.
static func settle(save: Node, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, stages: Dictionary, monsters: Dictionary, token: String = "", monster: String = "", evidence: Dictionary = {}) -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var managed: bool = args.has("--friend-schedule-qa") and args.has("--friend-encounter-qa")
	var direct: bool = args.has("--alden-native-qa") and args.has("--alden-direct-map-fixture") and args.has("--friend-encounter-qa")
	if not is_instance_valid(save) or save.get("_name") != "profile_offline_test" or not args.has("--offline-test") or not (managed or direct):
		return Mira.reject("isolated_alden_profile_required")
	# Scheduler owns normal retirement; an explicit task failure can
	# close its own encounter without pity. Scheduler finish is idempotent.
	if managed and (event == "begin_fixture" or not active(expected,serial,stage,false) or expected["active_run"].get("scheduler_version") != 1):
		return Mira.reject("managed_scheduler_owns_run")
	var importer: Node = save.get_node_or_null("/root/SVVSaveManager")
	if is_instance_valid(importer) and importer.get("import_in_progress") == true:
		return Mira.reject("import_in_progress")
	save.call("flush")
	if save.get("_dirty") == true or not save.get("data") is Dictionary:
		return Mira.reject("save_not_ready")
	var previous: Dictionary = save.get("data").duplicate(true)
	var checkpoint := Mira.persisted_guest_checkpoint(previous,expected,expected,JOB)
	if checkpoint.is_empty():
		return Mira.reject("stale_checkpoint")
	var receipt := plan(previous, checkpoint["expected"], event, serial, stage, eligible, stages, monsters, token, monster, evidence)
	if not receipt.get("ok", false):
		return receipt
	save.set("data", receipt["profile"])
	save.set("_dirty", true)
	save.call("flush")
	if save.get("_dirty") == true:
		save.set("data", previous)
		return Mira.reject("save_failed")
	if save.has_signal("changed"):
		save.emit_signal("changed")
	receipt.erase("profile")
	return receipt

static func snapshot_phase(state: Dictionary, serial: int, stage: String) -> String:
	if not Bonds._valid(state) or not state.has(KEY) or serial <= 0 or stage != STAGE:
		return ""
	var row := record(state)
	if row.is_empty():
		return ""
	var status: String = str(Bonds.profile(state, JOB).get("status", ""))
	if active(state, serial, stage) and status == "quest" and not row["delivered"]:
		return "defense"
	if state["active_run"].is_empty() and int(state["last_run_serial"]) == serial and status == "friend" and row["delivered"]:
		return "friend"
	return ""

static func snapshot_matches(state: Dictionary, snapshot: Dictionary, stage: String) -> bool:
	var block: Variant = snapshot.get(SNAPSHOT_KEY, {})
	if not block is Dictionary or block.get("schema") != 1 or block.get("stage") != STAGE or stage != STAGE:
		return false
	var number: Variant = block.get("serial")
	if not (number is int or number is float) or not is_finite(float(number)) or float(number) != floorf(float(number)) or float(number) <= 0.0:
		return false
	var expected := snapshot_phase(state, int(number), stage)
	if expected.is_empty() or block.get("phase") != expected:
		return false
	var hero: Variant = block.get("hero")
	if not hero is Dictionary or hero.get("class") != JOB:
		return false
	var hp: Variant = hero.get("offline_hp")
	var downed: Variant = hero.get("offline_downed")
	var revive: Variant = hero.get("offline_revive_t")
	if not (hp is int or hp is float) or not is_finite(float(hp)) or float(hp) < 0.0 or not downed is bool:
		return false
	if not (revive is int or revive is float) or not is_finite(float(revive)) or float(revive) < 0.0:
		return false
	return downed or float(hp) > 0.0
