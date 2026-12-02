extends RefCounted
## Nao, Novice / Normal. Pure escort planning; no native activation.
## A future map adapter supplies real walkable point and live guest samples.
## Never credit account kill totals, mere player proximity or a menu click.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "novice"
const STAGE := "prontera"
const KEY := "nao_escort_v1"
const WAYPOINTS := ["nao_rally_1", "nao_rally_2", "nao_rally_3"]
const RADIUS := 3.0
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
	return not Catalog.resolve(stages).is_empty() and classes.has(JOB) and classes[JOB] is Dictionary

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
	return float(player_distance) <= RADIUS and float(guest_distance) <= RADIUS and float(hold) >= HOLD_SECONDS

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
	if not legacy is Array or legacy.has(JOB) or not old is Dictionary or old.has(JOB):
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
	return "Tân binh lạc đường · Prontera Field\nĐiểm tập kết: %d/3\nĐưa Nao tới từng điểm theo thứ tự. Cả hai phải ở gần điểm an toàn và còn đứng vững." % row["reached"].size()
