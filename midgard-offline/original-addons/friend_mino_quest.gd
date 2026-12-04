extends RefCounted
## Mino: recover scattered cargo, carry one crate at a time and deliver it
## to a fixed wagon. Pure transaction planner. No native activation.
## A future adapter owns map placement, real guest identity and interaction
## evidence. Cargo never enters or consumes normal player inventory.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "merchant"
const STAGE := "orc"
const KEY := "mino_cargo_v1"
const SNAPSHOT_KEY := "svv_w45_mino_guest"
const CRATES := ["mino_cargo_1", "mino_cargo_2", "mino_cargo_3"]
const PICKUP_RADIUS := 2.5
const WAGON_RADIUS := 3.0
const GUEST_RADIUS := 7.0
const MIN_CAMP_DISTANCE := 8.0
const MAX_CAMP_DISTANCE := 28.0
const MIN_CRATE_SPACING := 7.0

static func native_contract(stages: Dictionary, classes: Dictionary) -> bool:
	if Catalog.resolve(stages).is_empty() or not classes.has(JOB) or not classes[JOB] is Dictionary:
		return false
	return str(stages[STAGE].get("unlock", "")) == "pay_cave"

static func active(state: Dictionary, serial: int, stage: String, met: bool = true) -> bool:
	if not Bonds._valid(state) or serial <= 0 or stage != STAGE:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial",-1)) == serial and run.get("stage") == STAGE and run.get("job") == JOB and (not met or run.get("rescued") == true)

static func record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	if not state.has(KEY):
		return {"version":1,"returned":[],"carrying":"","delivered":false}
	var row: Variant = state[KEY]
	if not row is Dictionary or row.get("version") != 1 or not row.get("delivered") is bool:
		return {}
	var returned: Variant = row.get("returned")
	var carrying: Variant = row.get("carrying")
	if not returned is Array or returned.size() > CRATES.size() or not carrying is String:
		return {}
	var seen: Array = []
	for token in returned:
		if not token is String or not CRATES.has(token) or seen.has(token):
			return {}
		seen.append(token)
	if not carrying.is_empty():
		if not CRATES.has(carrying) or seen.has(carrying):
			return {}
		var run: Dictionary = state["active_run"]
		if not active(state,int(run.get("serial",0)),STAGE) or Bonds.profile(state,JOB).get("status") != "quest":
			return {}
	if row["delivered"] != (seen.size() == CRATES.size()) or (row["delivered"] and not carrying.is_empty()):
		return {}
	return {"version":1,"returned":returned.duplicate(),"carrying":carrying,"delivered":row["delivered"]}

static func remaining(state: Dictionary) -> Array:
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return []
	var result: Array = CRATES.duplicate()
	for token in row["returned"]:
		result.erase(token)
	return result

static func ground_tokens(state: Dictionary) -> Array:
	var row := record(state)
	if row.is_empty():
		return []
	var result := remaining(state)
	result.erase(row["carrying"])
	return result

static func carrying_token(state: Dictionary) -> String:
	return str(record(state).get("carrying",""))

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0

static func layout_valid(camp: Vector3, sites: Dictionary, expected: Array) -> bool:
	# Geometry only. A native adapter must check walkable/reachable map
	# locations and bind the real marker nodes. Do not serialize coordinates.
	if not camp.is_finite() or sites.size() != expected.size():
		return false
	var seen: Array[Vector3] = []
	var tokens: Array = []
	for token in expected:
		if not token is String or not CRATES.has(token) or tokens.has(token) or not sites.has(token):
			return false
		tokens.append(token)
		var at: Variant = sites[token]
		if not at is Vector3 or not at.is_finite():
			return false
		var d: float = camp.distance_to(at)
		if d < MIN_CAMP_DISTANCE or d > MAX_CAMP_DISTANCE:
			return false
		for prior in seen:
			if at.distance_to(prior) < MIN_CRATE_SPACING:
				return false
		seen.append(at)
	return true

static func _scope(evidence: Dictionary, serial: int, stage: String, token: String) -> bool:
	return serial > 0 and stage == STAGE and CRATES.has(token) and evidence.get("verified_native") == true and evidence.get("ordinary") == true and evidence.get("serial") == serial and evidence.get("stage") == STAGE and evidence.get("token") == token and evidence.get("guest_job") == JOB and evidence.get("guest_instance") is int and int(evidence["guest_instance"]) > 0

static func interaction_ready(evidence: Dictionary, event: String, serial: int, stage: String, token: String) -> bool:
	if not _scope(evidence,serial,stage,token) or evidence.get("player_alive") != true or evidence.get("guest_alive") != true or evidence.get("site_valid") != true or not evidence.get("site_instance") is int or int(evidence["site_instance"]) <= 0:
		return false
	var pd: Variant = evidence.get("player_distance")
	var gd: Variant = evidence.get("guest_distance")
	if not _number(pd) or not _number(gd):
		return false
	# Pickup evidence refers to a physical crate; return evidence refers
	# to the fixed wagon. Guest distance is measured to that same site.
	if event == "pickup":
		return evidence.get("site_kind") == "crate" and float(pd) <= PICKUP_RADIUS and float(gd) <= GUEST_RADIUS
	if event == "return":
		return evidence.get("site_kind") == "wagon" and float(pd) <= WAGON_RADIUS and float(gd) <= GUEST_RADIUS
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
	row["carrying"] = ""
	state[KEY] = row
	return true

static func _cargo(state: Dictionary, event: String, serial: int, stage: String, token: String, evidence: Dictionary) -> bool:
	if not active(state,serial,stage) or not state.has(KEY) or Bonds.profile(state,JOB).get("status") != "quest":
		return false
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return false
	if event == "drop":
		# Losing a crate grants no credit. Require the current carry token
		# and verified downed evidence, not a remote UI grant or replay.
		if row["carrying"] != token or not _scope(evidence,serial,stage,token):
			return false
		if evidence.get("player_alive") != false and evidence.get("guest_alive") != false:
			return false
		row["carrying"] = ""
	elif event == "pickup":
		if not row["carrying"].is_empty() or not ground_tokens(state).has(token) or not interaction_ready(evidence,event,serial,stage,token):
			return false
		row["carrying"] = token
	elif event == "return":
		if row["carrying"] != token or not interaction_ready(evidence,event,serial,stage,token):
			return false
		row["returned"].append(token)
		row["carrying"] = ""
		if row["returned"].size() == CRATES.size():
			if not Bonds.complete_friend_quest(state,JOB,true) or not Bonds.finish_run(state,serial,true):
				return false
			row["delivered"] = true
	else:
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
		row["carrying"] = ""
		state[KEY] = row
	return Bonds.finish_run(state, serial, qualified)

static func _retire(state: Dictionary, serial: int, stage: String) -> bool:
	return finish_attempt(state,serial,stage,false)

static func plan(profile: Dictionary, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, token: String = "", evidence: Dictionary = {}) -> Dictionary:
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
	var ok := false
	match event:
		"begin_fixture":
			if eligible and stage == STAGE and token.is_empty() and evidence.is_empty() and state["active_run"].is_empty():
				var chosen := Bonds.begin_run(state,serial,STAGE,{JOB:STAGE},{STAGE:true},0,0,true)
				ok = chosen.get("job") == JOB
		"meet":
			ok = eligible and token.is_empty() and evidence.is_empty() and _meet(state,serial,stage)
		"pickup","return","drop":
			ok = eligible and _cargo(state,event,serial,stage,token,evidence)
		"abandon":
			ok = token.is_empty() and evidence.is_empty() and _retire(state,serial,stage)
	if not ok:
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "return" and record(state).get("delivered") == true:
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
		return "Đã hoàn thành Chuyến hàng thất lạc."
	var text := "Chuyến hàng thất lạc · Orc Village\nĐã giao: %d/3 kiện hàng" % row["returned"].size()
	if row["carrying"].is_empty():
		text += "\nTìm một kiện hàng cùng Mino."
	else:
		text += "\nĐang mang một kiện hàng. Đưa về xe hàng trước khi nhặt kiện tiếp theo."
	return text + "\nGiữ Mino an toàn; bỏ chuyến hoặc bị hạ gục sẽ mất kiện đang mang, không mất hàng đã giao."


# Isolated native checkpoint transactions. No ordinary profile activation.
static func settle(save: Node, expected: Dictionary, event: String, serial: int, stage: String, eligible: bool, token: String = "", evidence: Dictionary = {}) -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var managed: bool = args.has("--friend-schedule-qa") and args.has("--friend-encounter-qa")
	var direct: bool = args.has("--mino-native-qa") and args.has("--mino-direct-map-fixture") and args.has("--friend-encounter-qa")
	if not is_instance_valid(save) or save.get("_name") != "profile_offline_test" or not args.has("--offline-test") or not (managed or direct):
		return Mira.reject("isolated_mino_profile_required")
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
		return "cargo"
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
	if not Mira.same(block.get("cargo",{}),record(state)):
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
