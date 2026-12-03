extends RefCounted
## Haneul: three reaction drills, then a real scoped sparring foe.
## Pure objective rules. Native visuals, movement and callbacks must
## be supplied by a later adapter; no simulated game clear or grant.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "taekwon"
const STAGE := "turtle"
const KEY := "haneul_martial_v1"
const DRILLS := 3
const WINDUP := 2.5
const START_RADIUS := 1.5
const SAFE_RADIUS := 5.0
const MENTOR_RADIUS := 10.0
const SPAR_RADIUS := 12.0
const FOE := "heater"
const FOE_TOKEN := "haneul_sparring_heater"
const DRILL_TOKEN := "haneul_reaction_ring"

static func _num(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) >= 0.0

static func _int(v: Variant) -> bool:
	return _num(v) and float(v) == floorf(float(v)) and float(v) <= 2147483647.0

static func native_contract(stages: Dictionary, classes: Dictionary, monsters: Dictionary) -> bool:
	if Catalog.resolve(stages).is_empty() or not classes.get(JOB) is Dictionary:
		return false
	var map: Dictionary = stages[STAGE]
	var mob: Variant = monsters.get(FOE)
	if not JSON.stringify(map.get("spawns",[])).contains('"' + FOE + '"') or str(map.get("boss","")) == FOE or not mob is Dictionary:
		return false
	if mob.get("dummy",false) == true or mob.get("mvp",false) == true or not str(mob.get("boss","")).to_lower() in ["","false","0","none"]:
		return false
	var hp: Variant = mob.get("hp",mob.get("max_hp",0))
	return _num(hp) and float(hp) > 0.0

static func active(state: Dictionary, serial: int, stage: String, met: bool = true) -> bool:
	if not Bonds._valid(state) or serial <= 0 or stage != STAGE:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial",-1)) == serial and run.get("stage") == STAGE and run.get("job") == JOB and (not met or run.get("rescued") == true)

static func record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	if not state.has(KEY):
		return {"version":1,"dodges":0,"attempt":0,"pulse_id":"","sparred":false,"delivered":false}
	var row: Variant = state[KEY]
	if not row is Dictionary or row.get("version") != 1 or not _int(row.get("dodges")) or not _int(row.get("attempt")) or not row.get("pulse_id") is String or not row.get("sparred") is bool or not row.get("delivered") is bool:
		return {}
	var dodges: int = int(row["dodges"])
	var attempt: int = int(row["attempt"])
	var pulse: String = row["pulse_id"]
	if dodges > DRILLS or attempt < dodges or (row["sparred"] and dodges != DRILLS) or (row["delivered"] and not row["sparred"]):
		return {}
	if not pulse.is_empty():
		var run: Dictionary = state["active_run"]
		if not pulse.is_valid_int() or int(pulse) <= 0 or dodges == DRILLS or attempt <= dodges or not active(state,int(run.get("serial",0)),STAGE) or Bonds.profile(state,JOB).get("status") != "quest":
			return {}
	return {"version":1,"dodges":dodges,"attempt":attempt,"pulse_id":pulse,"sparred":row["sparred"],"delivered":row["delivered"]}

static func objective(state: Dictionary) -> String:
	var row := record(state)
	if row.is_empty():
		return ""
	if row["delivered"]:
		return "friend"
	if row["dodges"] < DRILLS:
		return "reaction"
	return "report" if row["sparred"] else "spar"

static func _scope(e: Dictionary, serial: int, stage: String, token: String) -> bool:
	return serial > 0 and stage == STAGE and e.get("serial") == serial and e.get("stage") == STAGE and e.get("token") == token and e.get("verified_native") == true and e.get("ordinary") == true and e.get("guest_job") == JOB and e.get("guest_instance") is int and int(e["guest_instance"]) > 0 and e.get("player_instance") is int and int(e["player_instance"]) > 0 and e.get("player_alive") == true and e.get("guest_alive") == true and _num(e.get("player_distance")) and _num(e.get("guest_distance"))

static func _ring(e: Dictionary) -> bool:
	return e.get("ring_valid") == true and e.get("ring_instance") is int and int(e["ring_instance"]) > 0 and float(e["guest_distance"]) <= MENTOR_RADIUS

static func _meet(state: Dictionary, serial: int, stage: String) -> bool:
	if not active(state,serial,stage,false):
		return false
	var row := record(state)
	var prior := Bonds.profile(state,JOB)
	if row.is_empty() or row["delivered"] or not row["pulse_id"].is_empty() or prior.get("status") == "friend" or (prior.get("status") == "quest" and not state.has(KEY)):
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
		row["pulse_id"] = ""
		state[KEY] = row
	return Bonds.finish_run(state,serial,qualified)

static func _advance(state: Dictionary, event: String, serial: int, stage: String, token: String, e: Dictionary) -> String:
	if not active(state,serial,stage) or not state.has(KEY) or Bonds.profile(state,JOB).get("status") != "quest" or not _scope(e,serial,stage,token):
		return ""
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return ""
	var feedback := event
	match event:
		"arm":
			if objective(state) != "reaction" or token != DRILL_TOKEN or not row["pulse_id"].is_empty() or not _ring(e) or float(e["player_distance"]) > START_RADIUS or not _int(e.get("attempt")) or int(e["attempt"]) != int(row["attempt"]) + 1:
				return ""
			row["attempt"] = int(e["attempt"])
			row["pulse_id"] = str(e["ring_instance"])
		"pulse":
			if objective(state) != "reaction" or token != DRILL_TOKEN or row["pulse_id"].is_empty() or not _ring(e) or str(e["ring_instance"]) != row["pulse_id"] or e.get("attempt") != row["attempt"] or e.get("clock_verified") != true or e.get("started_inside") != true or not _num(e.get("elapsed")) or float(e["elapsed"]) < WINDUP or float(e["elapsed"]) > WINDUP + 0.25:
				return ""
			row["pulse_id"] = ""
			if float(e["player_distance"]) >= SAFE_RADIUS:
				row["dodges"] += 1
				feedback = "dodge_pass"
			else:
				feedback = "dodge_retry"
		"spar":
			if objective(state) != "spar" or token != FOE_TOKEN or e.get("quest_spawn") != true or e.get("combat_death") != true or e.get("monster") != FOE or not e.get("enemy_instance") is int or int(e["enemy_instance"]) <= 0 or e.get("arena_valid") != true or float(e["player_distance"]) > SPAR_RADIUS or float(e["guest_distance"]) > SPAR_RADIUS:
				return ""
			row["sparred"] = true
		"report":
			if objective(state) != "report" or token != "haneul_report" or e.get("site_kind") != "mentor" or e.get("site_valid") != true or e.get("site_instance") != e.get("guest_instance") or float(e["player_distance"]) > 3.0 or float(e["guest_distance"]) > 3.0:
				return ""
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
					feedback = event
		"meet":
			if allowed and token.is_empty() and evidence.is_empty() and _meet(state,serial,stage):
				feedback = event
		"arm","pulse","spar","report":
			if allowed:
				feedback = _advance(state,event,serial,stage,token,evidence)
		"abandon":
			if token.is_empty() and evidence.is_empty() and finish_attempt(state,serial,stage,false):
				feedback = event
	if feedback.is_empty():
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "report" and record(state).get("delivered") == true:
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
		return "Đã hoàn thành Thử thách võ đạo của Haneul."
	var text := "Thử thách võ đạo · Turtle Island\nNé đòn: %d/3" % row["dodges"]
	match objective(state):
		"reaction":
			text += "\nĐứng vào tâm vòng luyện tập. Khi Haneul ra hiệu, rời vòng trước khi đòn đánh kết thúc sau 2,5 giây. Né hụt thì luyện lại."
		"spar":
			text += "\nCùng Haneul đánh bại Heater được đánh dấu trong khu đối luyện."
		"report":
			text += "\nĐã vượt qua đối luyện. Hãy nói chuyện với Haneul."
	return text
