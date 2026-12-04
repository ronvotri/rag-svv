extends RefCounted
## Nao, Novice / Normal. Pure escort planning; no native activation.
## A future map adapter supplies real walkable point and live guest samples.
## Never credit account kill totals, mere player proximity or a menu click.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "novice"
const NATIVE_JOB := "super_novice"
const STAGE := "prontera"
const KEY := "nao_escort_v1"
const SNAPSHOT_KEY := "svv_w45_nao_guest"
const WAYPOINTS := ["nao_rally_1", "nao_rally_2", "nao_rally_3"]
const RADIUS := 3.0
# Native BotHero naturally keeps combat formation outside the player ring.
const GUEST_RADIUS := 7.0
const HOLD_SECONDS := 2.0

static func record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	if not state.has(KEY):
		return {"version":1, "reached":[], "delivered":false}
	var raw: Variant = state[KEY]
	if not raw is Dictionary or raw.get("version") != 1 or not raw.get("delivered") is bool:
		return {}
	var reached: Variant = raw.get("reached")
	if not reached is Array or reached.size() > WAYPOINTS.size():
		return {}
	for i in reached.size():
		if not reached[i] is String or reached[i] != WAYPOINTS[i]:
			return {}
	if raw["delivered"] != (reached.size() == WAYPOINTS.size()):
		return {}
	return {"version":1,"reached":reached.duplicate(),"delivered":raw["delivered"]}

static func native_contract(stages: Dictionary, classes: Dictionary) -> bool:
	# No mandatory monster quota or synthetic monster ID. Native adapter
	# must also verify exported map, ordinary mode, body and route geometry.
	return not Catalog.resolve(stages).is_empty() and classes.has(NATIVE_JOB) and classes[NATIVE_JOB] is Dictionary

static func active(state: Dictionary, serial: int, stage: String, met: bool = true) -> bool:
	if not Bonds._valid(state) or serial <= 0 or stage != STAGE:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial",-1)) == serial and run.get("stage") == STAGE and run.get("job") == JOB and (not met or run.get("rescued") == true)

static func next_waypoint(state: Dictionary) -> String:
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return ""
	return WAYPOINTS[row["reached"].size()]

static func remaining(state: Dictionary) -> Array:
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return []
	return WAYPOINTS.slice(row["reached"].size())

static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value) >= 0.0

static func arrival_ready(evidence: Dictionary, serial: int, stage: String, token: String) -> bool:
	# The tracker creates this envelope from live position/time samples.
	# It is not a saved authorization or an input available to the UI.
	if serial <= 0 or stage != STAGE or not WAYPOINTS.has(token):
		return false
	if evidence.get("verified_native") != true or evidence.get("ordinary") != true or evidence.get("walkable") != true or evidence.get("guest_job") != JOB or evidence.get("stage") != STAGE or evidence.get("serial") != serial or evidence.get("token") != token:
		return false
	if not evidence.get("guest_instance") is int or int(evidence["guest_instance"]) <= 0 or evidence.get("player_alive") != true or evidence.get("guest_alive") != true:
		return false
	var player_distance: Variant = evidence.get("player_distance")
	var guest_distance: Variant = evidence.get("guest_distance")
	var hold: Variant = evidence.get("hold_seconds")
	if not _number(player_distance) or not _number(guest_distance) or not _number(hold):
		return false
	return float(player_distance) <= RADIUS and float(guest_distance) <= GUEST_RADIUS and float(hold) >= HOLD_SECONDS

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

static func _arrive(state: Dictionary, serial: int, stage: String, token: String, evidence: Dictionary) -> bool:
	if not active(state, serial, stage) or not state.has(KEY) or Bonds.profile(state, JOB).get("status") != "quest" or token != next_waypoint(state) or not arrival_ready(evidence, serial, stage, token):
		return false
	var row := record(state)
	row["reached"].append(token)
	if row["reached"].size() == WAYPOINTS.size():
		# Last safe arrival itself completes the rescue atomically. There is
		# no extra menu claim and no way to save a 3/3 unrecruited quest.
		if not Bonds.complete_friend_quest(state, JOB, true) or not Bonds.finish_run(state, serial, true):
			return false
		row["delivered"] = true
	state[KEY] = row
	return true

static func plan(profile: Dictionary, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, token: String = "", evidence: Dictionary = {}) -> Dictionary:
	var settings: Variant = profile.get("settings", {})
	if not settings is Dictionary:
		return Mira.reject("invalid_profile")
	var legacy: Variant = settings.get(Mira.LEGACY_FRIENDS, [])
	var old: Variant = settings.get("svv_friend_quests", {})
	if not legacy is Array or (legacy.has(JOB) or legacy.has(NATIVE_JOB)) or not old is Dictionary or old.has(JOB) or old.has(NATIVE_JOB):
		return Mira.reject("legacy_or_recruited_friend")
	var state := Bonds.migrate(settings.get(Mira.KEY, {}), legacy)
	if state.is_empty() or not Mira.same(state, expected) or record(state).is_empty() or Bonds.profile(state, JOB).get("status") == "friend":
		return Mira.reject("stale_or_invalid_checkpoint")
	var ok := false
	match event:
		"begin_fixture":
			if eligible and stage == STAGE and token.is_empty() and evidence.is_empty() and state["active_run"].is_empty():
				var chosen := Bonds.begin_run(state, serial, STAGE, {JOB:STAGE}, {STAGE:true}, 0, 0, true)
				ok = chosen.get("job") == JOB
		"meet":
			ok = eligible and token.is_empty() and evidence.is_empty() and _meet(state, serial, stage)
		"arrive":
			ok = eligible and _arrive(state, serial, stage, token, evidence)
		"abandon":
			ok = token.is_empty() and evidence.is_empty() and active(state, serial, stage, false) and Bonds.finish_run(state, serial, false)
	if not ok:
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "arrive" and record(state).get("delivered") == true:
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
		return "Đã hoàn thành Tân binh lạc đường."
	return "Tân binh lạc đường · Prontera Field\nĐiểm tập kết: %d/3\nĐưa Nao tới từng điểm theo thứ tự. Đứng trong vòng sáng, giữ Nao ở gần và cả hai còn đứng vững." % row["reached"].size()


# Native ordinary-map QA transaction only; no normal-profile access.
static func settle(save: Node, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, token: String = "", evidence: Dictionary = {}) -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var managed: bool = args.has("--friend-schedule-qa") and args.has("--friend-encounter-qa")
	var direct: bool = args.has("--nao-native-qa") and args.has("--friend-encounter-qa")
	if not is_instance_valid(save) or save.get("_name") != "profile_offline_test" or not args.has("--offline-test") or not (managed or direct):
		return Mira.reject("isolated_nao_profile_required")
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
	var receipt := plan(previous, checkpoint["expected"], event, serial, stage, eligible, token, evidence)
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
		return "escort"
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
	if not hero is Dictionary or hero.get("class") != NATIVE_JOB:
		return false
	var hp: Variant = hero.get("offline_hp")
	var downed: Variant = hero.get("offline_downed")
	var revive: Variant = hero.get("offline_revive_t")
	if not (hp is int or hp is float) or not is_finite(float(hp)) or float(hp) < 0.0 or not downed is bool:
		return false
	if not (revive is int or revive is float) or not is_finite(float(revive)) or float(revive) < 0.0:
		return false
	return downed or float(hp) > 0.0
