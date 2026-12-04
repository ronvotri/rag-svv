extends RefCounted
## Riku: discover inscriptions, solve ordered seals, defeat an ordinary
## native guardian, recover quest relic. Pure rules, no native activation.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "thief"
const STAGE := "pyramid"
const KEY := "riku_relic_v1"
const SNAPSHOT_KEY := "svv_w45_riku_guest"
const GUARDIAN := "minorous"
const GUARDIAN_TOKEN := "riku_relic_guardian"
const CHEST := "riku_relic_chest"
const CLUES := {
	"riku_tablet_moon":"Thứ soi đường trong đêm rằm phải được đánh thức đầu tiên.",
	"riku_tablet_sun":"Ánh sáng sưởi ấm vạn vật nằm giữa hai dấu ấn còn lại.",
	"riku_tablet_star":"Ánh sáng xa xôi trên trời đêm là dấu ấn cuối cùng."
}
const SEALS := {"riku_moon":"Mặt trăng","riku_sun":"Mặt trời","riku_star":"Ngôi sao"}
const ORDER := ["riku_moon","riku_sun","riku_star"]
const TOUCH_RADIUS := 3.0
const GUEST_RADIUS := 7.0
const GUARD_RADIUS := 12.0

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0

static func native_contract(stages: Dictionary, classes: Dictionary, monsters: Dictionary) -> bool:
	if Catalog.resolve(stages).is_empty() or not classes.get(JOB) is Dictionary:
		return false
	var map: Dictionary = stages[STAGE]
	if not JSON.stringify(map.get("spawns",[])).contains('"' + GUARDIAN + '"') or str(map.get("boss","")) == GUARDIAN:
		return false
	var mob: Variant = monsters.get(GUARDIAN)
	if not mob is Dictionary or mob.get("dummy",false) == true or mob.get("mvp",false) == true:
		return false
	if not str(mob.get("boss","")).to_lower() in ["","false","0","none"]:
		return false
	var hp: Variant = mob.get("hp",mob.get("max_hp",0))
	return _number(hp) and float(hp) > 0.0

static func active(state: Dictionary, serial: int, stage: String, met: bool = true) -> bool:
	if not Bonds._valid(state) or serial <= 0 or stage != STAGE:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial",-1)) == serial and run.get("stage") == STAGE and run.get("job") == JOB and (not met or run.get("rescued") == true)

static func record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	if not state.has(KEY):
		return {"version":1,"clues":[],"prefix":[],"opened":false,"guardian_defeated":false,"delivered":false}
	var row: Variant = state[KEY]
	if not row is Dictionary or row.get("version") != 1:
		return {}
	for flag in ["opened","guardian_defeated","delivered"]:
		if not row.get(flag) is bool:
			return {}
	var clues: Variant = row.get("clues")
	var prefix: Variant = row.get("prefix")
	if not clues is Array or clues.size() > CLUES.size() or not prefix is Array or prefix.size() > ORDER.size():
		return {}
	var seen: Array = []
	for token in clues:
		if not token is String or not CLUES.has(token) or seen.has(token):
			return {}
		seen.append(token)
	for index in range(prefix.size()):
		if prefix[index] != ORDER[index]:
			return {}
	if not prefix.is_empty() and seen.size() != CLUES.size():
		return {}
	if row["opened"] != (prefix.size() == ORDER.size()) or (row["guardian_defeated"] and not row["opened"]) or (row["delivered"] and not row["guardian_defeated"]):
		return {}
	if not prefix.is_empty() and not row["opened"]:
		var run: Dictionary = state["active_run"]
		if not active(state,int(run.get("serial",0)),STAGE) or Bonds.profile(state,JOB).get("status") != "quest":
			return {}
	return {"version":1,"clues":clues.duplicate(),"prefix":prefix.duplicate(),"opened":row["opened"],"guardian_defeated":row["guardian_defeated"],"delivered":row["delivered"]}

static func missing_clues(state: Dictionary) -> Array:
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return []
	var missing: Array = CLUES.keys()
	for token in row["clues"]:
		missing.erase(token)
	return missing

static func known_clues(state: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var row := record(state)
	if row.is_empty():
		return result
	# Only discovered inscriptions are shown; never show the seal solution.
	for token in row["clues"]:
		result.append(str(CLUES[token]))
	return result

static func objective(state: Dictionary) -> String:
	var row := record(state)
	if row.is_empty():
		return ""
	if row["delivered"]:
		return "friend"
	if row["clues"].size() < CLUES.size():
		return "clue"
	if not row["opened"]:
		return "seal"
	if not row["guardian_defeated"]:
		return "guardian"
	return "chest"

static func _scope(evidence: Dictionary, serial: int, stage: String, token: String) -> bool:
	return serial > 0 and stage == STAGE and evidence.get("verified_native") == true and evidence.get("ordinary") == true and evidence.get("serial") == serial and evidence.get("stage") == STAGE and evidence.get("token") == token and evidence.get("guest_job") == JOB and evidence.get("guest_instance") is int and int(evidence["guest_instance"]) > 0 and evidence.get("player_alive") == true and evidence.get("guest_alive") == true

static func interaction_ready(evidence: Dictionary, event: String, serial: int, stage: String, token: String) -> bool:
	if not _scope(evidence,serial,stage,token):
		return false
	var pd: Variant = evidence.get("player_distance")
	var gd: Variant = evidence.get("guest_distance")
	if not _number(pd) or not _number(gd):
		return false
	if event == "guardian":
		return token == GUARDIAN_TOKEN and evidence.get("combat_death") == true and evidence.get("quest_spawn") == true and evidence.get("monster") == GUARDIAN and evidence.get("enemy_instance") is int and int(evidence["enemy_instance"]) > 0 and evidence.get("chamber_valid") == true and float(pd) <= GUARD_RADIUS and float(gd) <= GUARD_RADIUS
	if not evidence.get("site_valid") == true or not evidence.get("site_instance") is int or int(evidence["site_instance"]) <= 0 or float(pd) > TOUCH_RADIUS or float(gd) > GUEST_RADIUS:
		return false
	match event:
		"clue":
			return CLUES.has(token) and evidence.get("site_kind") == "tablet"
		"seal":
			return SEALS.has(token) and evidence.get("site_kind") == "seal"
		"chest":
			return token == CHEST and evidence.get("site_kind") == "chest"
	return false

static func _meet(state: Dictionary, serial: int, stage: String) -> bool:
	if not active(state,serial,stage,false):
		return false
	var row := record(state)
	var prior := Bonds.profile(state,JOB)
	if row.is_empty() or row["delivered"] or prior.get("status") == "friend" or (prior.get("status") == "quest" and not state.has(KEY)):
		return false
	if not Bonds.complete_rescue(state,serial,JOB):
		return false
	if Bonds.profile(state,JOB).get("status") == "met" and not Bonds.accept_quest(state,JOB):
		return false
	if Bonds.profile(state,JOB).get("status") != "quest":
		return false
	state[KEY] = row
	return true

static func finish_attempt(state: Dictionary, serial: int, stage: String, qualified: bool) -> bool:
	if not active(state,serial,stage,false):
		return false
	if state.has(KEY):
		var row := record(state)
		if row.is_empty() or row["delivered"]:
			return false
		# Fully solved puzzle is a durable milestone. Only unfinished input
		# is cleared when retiring a run; discovered inscriptions remain.
		if not row["opened"]:
			row["prefix"] = []
		state[KEY] = row
	return Bonds.finish_run(state,serial,qualified)

static func _advance(state: Dictionary, event: String, serial: int, stage: String, token: String, evidence: Dictionary) -> String:
	if not active(state,serial,stage) or not state.has(KEY) or Bonds.profile(state,JOB).get("status") != "quest" or objective(state) != event or not interaction_ready(evidence,event,serial,stage,token):
		return ""
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return ""
	var feedback := event
	match event:
		"clue":
			if row["clues"].has(token):
				return ""
			row["clues"].append(token)
		"seal":
			if token != ORDER[row["prefix"].size()]:
				# Wrong seal is a real accepted input, but grants no progress.
				row["prefix"] = []
				feedback = "seal_reset"
			else:
				row["prefix"].append(token)
				if row["prefix"].size() == ORDER.size():
					row["opened"] = true
					feedback = "seal_open"
		"guardian":
			row["guardian_defeated"] = true
		"chest":
			if not Bonds.complete_friend_quest(state,JOB,true) or not Bonds.finish_run(state,serial,true):
				return ""
			row["delivered"] = true
		_:
			return ""
	state[KEY] = row
	return feedback

static func plan(profile: Dictionary, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, stages: Dictionary, classes: Dictionary, monsters: Dictionary, token: String = "", evidence: Dictionary = {}) -> Dictionary:
	var settings: Variant = profile.get("settings",{})
	if not settings is Dictionary:
		return Mira.reject("invalid_profile")
	var legacy: Variant = settings.get(Mira.LEGACY_FRIENDS,[])
	var old: Variant = settings.get("svv_friend_quests",{})
	if not legacy is Array or legacy.has(JOB) or not old is Dictionary or old.has(JOB):
		return Mira.reject("legacy_or_recruited_friend")
	var state := Bonds.migrate(settings.get(Mira.KEY,{}),legacy)
	if state.is_empty() or not Mira.same(state,expected) or record(state).is_empty() or Bonds.profile(state,JOB).get("status") == "friend":
		return Mira.reject("stale_or_invalid_checkpoint")
	var allowed: bool = eligible and native_contract(stages,classes,monsters)
	var feedback := ""
	match event:
		"begin_fixture":
			if allowed and stage == STAGE and token.is_empty() and evidence.is_empty() and state["active_run"].is_empty():
				var chosen := Bonds.begin_run(state,serial,STAGE,{JOB:STAGE},{STAGE:true},0,0,true)
				if chosen.get("job") == JOB:
					feedback = "begin_fixture"
		"meet":
			if allowed and token.is_empty() and evidence.is_empty() and _meet(state,serial,stage):
				feedback = "meet"
		"clue","seal","guardian","chest":
			if allowed:
				feedback = _advance(state,event,serial,stage,token,evidence)
		"abandon":
			if token.is_empty() and evidence.is_empty() and finish_attempt(state,serial,stage,false):
				feedback = "abandon"
	if feedback.is_empty():
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "chest" and record(state).get("delivered") == true:
		var friends: Array = legacy.duplicate()
		friends.append(JOB)
		next["settings"][Mira.LEGACY_FRIENDS] = friends
	next["settings"][Mira.KEY] = state
	return {"ok":true,"profile":next,"state":state,"feedback":feedback}

static func detail(state: Dictionary) -> String:
	if not state.has(KEY):
		return ""
	var row := record(state)
	if row.is_empty():
		return ""
	if row["delivered"]:
		return "Đã hoàn thành Bí mật kho báu Pyramid."
	var text := "Bí mật kho báu Pyramid\nBia đá đã đọc: %d/3" % row["clues"].size()
	for clue in known_clues(state):
		text += "\n• " + clue
	match objective(state):
		"clue":
			text += "\nCùng Riku tìm những bia đá còn thiếu."
		"seal":
			text += "\nKích hoạt đúng thứ tự ba dấu ấn (%d/3). Sai thứ tự sẽ bắt đầu lại, không mất manh mối." % row["prefix"].size()
		"guardian":
			text += "\nPhong ấn đã mở. Cùng Riku đánh bại Minorous canh giữ kho báu."
		"chest":
			text += "\nVệ binh đã bị hạ. Hãy cùng Riku mở rương bảo vật."
	return text


# Native disposable checkpoint transaction and exact progress snapshot.
static func settle(save: Node, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, stages: Dictionary, classes: Dictionary, monsters: Dictionary, token: String = "", evidence: Dictionary = {}) -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var managed: bool = args.has("--friend-schedule-qa") and args.has("--friend-encounter-qa")
	var direct: bool = args.has("--riku-native-qa") and args.has("--riku-direct-map-fixture") and args.has("--friend-encounter-qa") and not managed
	if not is_instance_valid(save) or save.get("_name") != "profile_offline_test" or not args.has("--offline-test") or not (direct or managed):
		return Mira.reject("isolated_riku_profile_required")
	if managed and (event in ["begin_fixture","abandon"] or not active(expected,serial,stage,false) or expected["active_run"].get("scheduler_version") != 1):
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
	var receipt := plan(previous, checkpoint["expected"], event, serial, stage, eligible, stages, classes, monsters, token, evidence)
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
		return "relic"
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
	if not Mira.same(block.get("relic",{}),record(state)):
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
