extends RefCounted
## Two-chapter hunt; all progress comes from the scoped native encounter.
## The legacy saved party is never modified by quest settlement.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "archer"
const KEY := "elowen_hunt_v1"
const SNAPSHOT_KEY := "svv_w45_elowen_guest"
const STAGES := ["payon", "pay_cave"]
const TARGETS := [
	{"forest_wolf_1":"wolf", "forest_wolf_2":"wolf", "forest_spore":"spore"},
	{"cave_skeleton_1":"skeleton", "cave_skeleton_2":"skeleton", "cave_zombie":"zombie"},
]

static func record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	if not state.has(KEY):
		return {"version":1, "chapter":0, "killed":[], "forest_run":0}
	var raw: Variant = state[KEY]
	if not raw is Dictionary or raw.get("version") != 1:
		return {}
	var chapter: Variant = raw.get("chapter")
	var forest_run: Variant = raw.get("forest_run")
	var killed: Variant = raw.get("killed")
	if not chapter is int and not chapter is float:
		return {}
	if not forest_run is int and not forest_run is float:
		return {}
	if not is_finite(float(chapter)) or float(chapter) != floorf(float(chapter)) or int(chapter) < 0 or int(chapter) > 2:
		return {}
	if not is_finite(float(forest_run)) or float(forest_run) != floorf(float(forest_run)) or int(forest_run) < 0 or not killed is Array:
		return {}
	var leg := int(chapter)
	if (leg == 0 and int(forest_run) != 0) or (leg > 0 and int(forest_run) <= 0):
		return {}
	if leg == 2 and not killed.is_empty():
		return {}
	var seen: Array = []
	for token in killed:
		if leg >= 2 or not token is String or not TARGETS[leg].has(token) or seen.has(token):
			return {}
		seen.append(token)
	return {"version":1, "chapter":leg, "killed":killed.duplicate(), "forest_run":int(forest_run)}

static func stage_for(state: Dictionary) -> String:
	var row := record(state)
	var leg: int = int(row.get("chapter", 2))
	return str(STAGES[leg]) if leg < 2 else ""

static func remaining(state: Dictionary) -> Dictionary:
	var row := record(state)
	var leg: int = int(row.get("chapter", 2))
	if leg >= 2:
		return {}
	var result: Dictionary = TARGETS[leg].duplicate()
	for token in row["killed"]:
		result.erase(token)
	return result

static func native_contract(stages: Dictionary, monsters: Dictionary) -> bool:
	if Catalog.resolve(stages).is_empty():
		return false
	for leg in range(STAGES.size()):
		var stage: Dictionary = stages[STAGES[leg]]
		var prerequisite: String = "prontera" if leg == 0 else "payon"
		if str(stage.get("unlock", "")) != prerequisite:
			return false
		var spawns: String = JSON.stringify(stage.get("spawns", []))
		for token in TARGETS[leg]:
			var id: String = TARGETS[leg][token]
			var monster: Variant = monsters.get(id, {})
			if not monster is Dictionary or float(monster.get("hp", monster.get("max_hp", 0))) <= 0.0 or bool(monster.get("dummy", false)) or not spawns.contains('"' + id + '"'):
				return false
	return true

static func active(state: Dictionary, serial: int, stage: String, met: bool = true) -> bool:
	if not Bonds._valid(state) or not STAGES.has(stage) or serial <= 0 or stage_for(state) != stage:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial", -1)) == serial and run.get("stage") == stage and run.get("job") == JOB and (not met or run.get("rescued") == true)

static func begin(state: Dictionary, serial: int, stage: String, eligible: bool, roll: int = 0) -> bool:
	if not eligible or stage_for(state) != stage or stage.is_empty() or not state["active_run"].is_empty():
		return false
	if Bonds.profile(state, JOB).get("status") == "friend":
		return false
	var row := record(state)
	if serial <= int(row["forest_run"]):
		return false
	var next: Dictionary = state.duplicate(true)
	var chosen := Bonds.begin_run(next, serial, stage, {JOB:stage}, {stage:true}, roll, 0, true)
	if chosen.get("job", "") != JOB:
		return false
	next[KEY] = row
	state.clear()
	state.merge(next, true)
	return true

static func meet(state: Dictionary, serial: int, stage: String) -> bool:
	if not active(state, serial, stage, false):
		return false
	var next: Dictionary = state.duplicate(true)
	if not Bonds.complete_rescue(next, serial, JOB):
		return false
	if Bonds.profile(next, JOB).get("status") == "met":
		if not Bonds.accept_quest(next, JOB):
			return false
	if Bonds.profile(next, JOB).get("status") != "quest":
		return false
	state.clear()
	state.merge(next, true)
	return true

static func kill(state: Dictionary, serial: int, stage: String, token: String, monster: String) -> bool:
	if not active(state, serial, stage) or Bonds.profile(state, JOB).get("status") != "quest":
		return false
	var left := remaining(state)
	if not left.has(token) or left[token] != monster:
		return false
	var row := record(state)
	row["killed"].append(token)
	state[KEY] = row
	return true

static func ready(state: Dictionary, serial: int, stage: String) -> bool:
	return active(state, serial, stage) and Bonds.profile(state, JOB).get("status") == "quest" and remaining(state).is_empty()

static func turn_in(state: Dictionary, serial: int, stage: String) -> bool:
	if not ready(state, serial, stage):
		return false
	var next: Dictionary = state.duplicate(true)
	var row := record(next)
	var chapter: int = int(row["chapter"])
	if chapter == 0:
		row["forest_run"] = serial
	elif not Bonds.complete_friend_quest(next, JOB, true):
		return false
	row["chapter"] = chapter + 1
	row["killed"] = []
	next[KEY] = row
	if not Bonds.finish_run(next, serial, true):
		return false
	state.clear()
	state.merge(next, true)
	return true

static func abandon(state: Dictionary, serial: int, stage: String) -> bool:
	# A new adventure can resume confirmed kills; an abandoned run grants no
	# friend or pity. The stale serial cannot be replayed.
	return active(state, serial, stage, false) and Bonds.finish_run(state, serial, false)

static func plan(profile: Dictionary, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool = false, token: String = "", monster: String = "") -> Dictionary:
	var settings: Variant = profile.get("settings", {})
	if not settings is Dictionary:
		return Mira.reject("invalid_profile")
	var legacy: Variant = settings.get(Mira.LEGACY_FRIENDS, [])
	if not legacy is Array or legacy.has(JOB):
		return Mira.reject("already_friend_or_invalid_legacy")
	var state: Dictionary = Bonds.migrate(settings.get(Mira.KEY, {}), legacy)
	if state.is_empty() or not Mira.same(state, expected) or record(state).is_empty() or Bonds.profile(state, JOB).get("status") == "friend":
		return Mira.reject("stale_or_invalid_checkpoint")
	var ok := false
	match event:
		"begin": ok = begin(state, serial, stage, eligible)
		"meet": ok = eligible and meet(state, serial, stage)
		"kill": ok = eligible and kill(state, serial, stage, token, monster)
		"turn_in": ok = eligible and turn_in(state, serial, stage)
		"abandon": ok = abandon(state, serial, stage)
	if not ok:
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "turn_in" and record(state).get("chapter") == 2:
		var friends: Array = legacy.duplicate()
		friends.append(JOB)
		next["settings"][Mira.LEGACY_FRIENDS] = friends
	next["settings"][Mira.KEY] = state
	return {"ok":true, "profile":next, "state":state}

static func settle(save: Node, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool = false, token: String = "", monster: String = "") -> Dictionary:
	if not is_instance_valid(save) or save.get("_name") != "profile_offline_test" or not OS.get_cmdline_user_args().has("--offline-test") or not (OS.get_cmdline_user_args().has("--elowen-native-qa") or OS.get_cmdline_user_args().has("--friend-schedule-qa")):
		return Mira.reject("isolated_profile_required")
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
	var receipt := plan(previous, checkpoint["expected"], event, serial, stage, eligible, token, monster)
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

# Guest snapshots contain identity and native combat state, never quest
# credit. The committed relationship profile is authoritative.
static func snapshot_phase(state: Dictionary, serial: int, stage: String) -> String:
	if not state.has(KEY) or serial <= 0 or not STAGES.has(stage):
		return ""
	var row := record(state)
	if row.is_empty():
		return ""
	var status: String = str(Bonds.profile(state, JOB).get("status", ""))
	if active(state, serial, stage) and status == "quest":
		return "hunt"
	if not state["active_run"].is_empty() or int(state["last_run_serial"]) != serial:
		return ""
	if stage == "payon" and row["chapter"] == 1 and int(row["forest_run"]) == serial and status == "quest":
		return "chapter_done"
	if stage == "pay_cave" and row["chapter"] == 2 and int(row["forest_run"]) < serial and status == "friend":
		return "chapter_done"
	return ""

static func snapshot_matches(state: Dictionary, snapshot: Dictionary, stage: String) -> bool:
	var block: Variant = snapshot.get(SNAPSHOT_KEY, {})
	if not block is Dictionary or block.get("schema") != 1 or block.get("stage") != stage:
		return false
	var value: Variant = block.get("serial")
	if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floorf(float(value)) or float(value) <= 0.0:
		return false
	var expected := snapshot_phase(state, int(value), stage)
	if expected.is_empty() or block.get("phase") != expected:
		return false
	var hero: Variant = block.get("hero")
	if not hero is Dictionary or hero.get("class") != JOB:
		return false
	var hp: Variant = hero.get("offline_hp")
	var downed: Variant = hero.get("offline_downed")
	var revive: Variant = hero.get("offline_revive_t")
	if not (hp is float or hp is int) or not is_finite(float(hp)) or float(hp) < 0.0 or not downed is bool:
		return false
	if not (revive is float or revive is int) or not is_finite(float(revive)) or float(revive) < 0.0:
		return false
	return downed or float(hp) > 0.0

static func detail(state: Dictionary) -> String:
	var row := record(state)
	if not state.has(KEY) or row.is_empty():
		return ""
	match int(row["chapter"]):
		0: return "Cuộc săn trong rừng · Payon Forest\nQuái nhiệm vụ: %d/3\nGặp Elowen và săn cùng cô." % row["killed"].size()
		1: return "Đã hoàn thành cuộc săn trong rừng.\nGặp lại Elowen ở Payon Cave sau khi mở bản đồ.\nQuái nhiệm vụ: %d/3" % row["killed"].size()
		_: return "Đã hoàn thành Cuộc săn trong rừng."
