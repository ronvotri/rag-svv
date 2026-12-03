extends RefCounted
## Kira: decode sequential field caches without nearby hostile mobs,
## defeat a scoped two-target ambush, return the intelligence.
## Pure rules only; native scanning and exact object/death ownership
## must be provided by the future map adapter.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "ninja"
const STAGE := "niflheim"
const KEY := "kira_intelligence_v1"
const CACHES := ["kira_cache_1","kira_cache_2","kira_cache_3"]
const MESSAGES := {"kira_cache_1":"Mật thư đầu: có kẻ theo dõi những lối đi trong sương.","kira_cache_2":"Mật thư thứ hai: hai kẻ canh giữ đang chờ ở điểm giao nhận.","kira_cache_3":"Mật thư cuối: Gibbet và Hylozoist. Đừng để chúng áp sát khi chưa sẵn sàng."}
const TARGETS := {"kira_ambush_gibbet":"gibbet","kira_ambush_hylozoist":"hylozoist"}
const HOLD := 3.0
const READ_RADIUS := 2.5
const GUEST_RADIUS := 7.0
const THREAT_RADIUS := 5.0
const AMBUSH_RADIUS := 12.0

static func _num(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) >= 0.0

static func native_contract(stages: Dictionary, classes: Dictionary, monsters: Dictionary) -> bool:
	if Catalog.resolve(stages).is_empty() or not classes.get(JOB) is Dictionary:
		return false
	var map: Dictionary = stages[STAGE]
	var spawns: String = JSON.stringify(map.get("spawns",[]))
	for token in TARGETS:
		var id: String = TARGETS[token]
		var mob: Variant = monsters.get(id)
		if not spawns.contains('"' + id + '"') or str(map.get("boss","")) == id or not mob is Dictionary or mob.get("dummy",false) == true or mob.get("mvp",false) == true:
			return false
		if not str(mob.get("boss","")).to_lower() in ["","false","0","none"]:
			return false
		var hp: Variant = mob.get("hp",mob.get("max_hp",0))
		if not _num(hp) or float(hp) <= 0.0:
			return false
	return true

static func active(state: Dictionary, serial: int, stage: String, met: bool = true) -> bool:
	if not Bonds._valid(state) or serial <= 0 or stage != STAGE:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial",-1)) == serial and run.get("stage") == STAGE and run.get("job") == JOB and (not met or run.get("rescued") == true)

static func record(state: Dictionary) -> Dictionary:
	if not Bonds._valid(state):
		return {}
	if not state.has(KEY):
		return {"version":1,"decoded":[],"ambush_open":false,"defeated":[],"delivered":false}
	var row: Variant = state[KEY]
	if not row is Dictionary or row.get("version") != 1 or not row.get("ambush_open") is bool or not row.get("delivered") is bool:
		return {}
	var decoded: Variant = row.get("decoded")
	var defeated: Variant = row.get("defeated")
	if not decoded is Array or decoded.size() > CACHES.size() or not defeated is Array or defeated.size() > TARGETS.size():
		return {}
	for index in range(decoded.size()):
		if decoded[index] != CACHES[index]:
			return {}
	var seen: Array = []
	for token in defeated:
		if not token is String or not TARGETS.has(token) or seen.has(token):
			return {}
		seen.append(token)
	if row["ambush_open"] and decoded.size() != CACHES.size():
		return {}
	if not seen.is_empty() and not row["ambush_open"]:
		return {}
	if row["delivered"] and seen.size() != TARGETS.size():
		return {}
	# Partial ambush exists only in an active met encounter. A completed
	# ambush is a durable milestone; unfinished kills reset on retirement.
	if row["ambush_open"] and seen.size() < TARGETS.size():
		var run: Dictionary = state["active_run"]
		if not active(state,int(run.get("serial",0)),STAGE) or Bonds.profile(state,JOB).get("status") != "quest":
			return {}
	return {"version":1,"decoded":decoded.duplicate(),"ambush_open":row["ambush_open"],"defeated":defeated.duplicate(),"delivered":row["delivered"]}

static func objective(state: Dictionary) -> String:
	var row := record(state)
	if row.is_empty():
		return ""
	if row["delivered"]:
		return "friend"
	if row["decoded"].size() < CACHES.size():
		return "decode"
	if not row["ambush_open"]:
		return "ambush_start"
	if row["defeated"].size() < TARGETS.size():
		return "ambush"
	return "report"

static func next_cache(state: Dictionary) -> String:
	var row := record(state)
	return str(CACHES[row["decoded"].size()]) if objective(state) == "decode" else ""

static func remaining_targets(state: Dictionary) -> Dictionary:
	var row := record(state)
	if objective(state) != "ambush":
		return {}
	var remaining: Dictionary = TARGETS.duplicate()
	for token in row["defeated"]:
		remaining.erase(token)
	return remaining

static func _scope(e: Dictionary, serial: int, stage: String, token: String) -> bool:
	return serial > 0 and stage == STAGE and e.get("serial") == serial and e.get("stage") == STAGE and e.get("token") == token and e.get("verified_native") == true and e.get("ordinary") == true and e.get("guest_job") == JOB and e.get("guest_instance") is int and int(e["guest_instance"]) > 0 and e.get("player_instance") is int and int(e["player_instance"]) > 0 and e["guest_instance"] != e["player_instance"] and e.get("player_alive") == true and e.get("guest_alive") == true and _num(e.get("player_distance")) and _num(e.get("guest_distance"))

static func interaction_ready(e: Dictionary, event: String, serial: int, stage: String, token: String) -> bool:
	if not _scope(e,serial,stage,token):
		return false
	if event == "ambush":
		return TARGETS.has(token) and e.get("quest_spawn") == true and e.get("combat_death") == true and e.get("monster") == TARGETS[token] and e.get("enemy_instance") is int and int(e["enemy_instance"]) > 0 and e.get("zone_valid") == true and float(e["player_distance"]) <= AMBUSH_RADIUS and float(e["guest_distance"]) <= AMBUSH_RADIUS
	if not e.get("site_valid") == true or not e.get("site_instance") is int or int(e["site_instance"]) <= 0:
		return false
	if event == "decode":
		return CACHES.has(token) and e.get("site_kind") == "cache" and e.get("scan_verified") == true and e.get("threat_count") == 0 and e.get("threat_radius") == THREAT_RADIUS and _num(e.get("hold")) and float(e["hold"]) >= HOLD and float(e["player_distance"]) <= READ_RADIUS and float(e["guest_distance"]) <= GUEST_RADIUS
	if event == "ambush_start":
		return token == "kira_ambush_site" and e.get("site_kind") == "ambush" and float(e["player_distance"]) <= READ_RADIUS and float(e["guest_distance"]) <= GUEST_RADIUS
	if event == "report":
		return token == "kira_report" and e.get("site_kind") == "guest" and e.get("site_instance") == e.get("guest_instance") and float(e["player_distance"]) <= 3.0 and float(e["guest_distance"]) <= 3.0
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
		if row["defeated"].size() < TARGETS.size():
			row["ambush_open"] = false
			row["defeated"] = []
		state[KEY] = row
	return Bonds.finish_run(state,serial,qualified)

static func _advance(state: Dictionary, event: String, serial: int, stage: String, token: String, e: Dictionary) -> bool:
	if not active(state,serial,stage) or not state.has(KEY) or Bonds.profile(state,JOB).get("status") != "quest" or objective(state) != event or not interaction_ready(e,event,serial,stage,token):
		return false
	var row := record(state)
	match event:
		"decode":
			if token != next_cache(state):
				return false
			row["decoded"].append(token)
		"ambush_start":
			row["ambush_open"] = true
		"ambush":
			if not remaining_targets(state).has(token):
				return false
			row["defeated"].append(token)
		"report":
			if not Bonds.complete_friend_quest(state,JOB,true) or not Bonds.finish_run(state,serial,true):
				return false
			row["delivered"] = true
		_:
			return false
	state[KEY] = row
	return true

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
	var ok := false
	match event:
		"begin_fixture":
			if allowed and stage == STAGE and token.is_empty() and evidence.is_empty() and state["active_run"].is_empty():
				var chosen := Bonds.begin_run(state,serial,STAGE,{JOB:STAGE},{STAGE:true},0,0,true)
				ok = chosen.get("job") == JOB
		"meet":
			ok = allowed and token.is_empty() and evidence.is_empty() and _meet(state,serial,stage)
		"decode","ambush_start","ambush","report":
			ok = allowed and _advance(state,event,serial,stage,token,evidence)
		"abandon":
			ok = token.is_empty() and evidence.is_empty() and finish_attempt(state,serial,stage,false)
	if not ok:
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "report" and record(state).get("delivered") == true:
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
		return "Đã hoàn thành Bí mật trong màn sương của Kira."
	var text := "Bí mật trong màn sương · Niflheim\nMật thư: %d/3" % row["decoded"].size()
	for token in row["decoded"]:
		text += "\n• " + str(MESSAGES[token])
	match objective(state):
		"decode":
			text += "\nTìm điểm mật thư tiếp theo. Dọn quái trong phạm vi 5m và ở gần Kira đủ 3 giây để đọc."
		"ambush_start":
			text += "\nĐến điểm giao nhận cùng Kira khi đã sẵn sàng."
		"ambush":
			text += "\nPhá phục kích: %d/2 mục tiêu." % row["defeated"].size()
		"report":
			text += "\nĐưa tin tình báo về cho Kira."
	return text
