extends RefCounted
## Cole: select two distinct contracts out of three native ordinary
## species. Contact starts a timed hunt; actual scoped death earns
## proof; only returning to Cole confirms a contract. Pure rules.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "gunslinger"
const STAGE := "mjolnir"
const KEY := "cole_bounty_v1"
const CONTRACTS := {"cole_argos":"argos","cole_iron_fist":"iron_fist","cole_skel_worker":"skel_worker"}
const LABELS := {"cole_argos":"Argos","cole_iron_fist":"Iron Fist","cole_skel_worker":"Skel Worker"}
const REQUIRED := 2
const LIMIT := 45.0
const CONTACT_RADIUS := 8.0
const HUNT_RADIUS := 12.0
const RETURN_RADIUS := 3.0

static func _number(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) >= 0.0

static func _counter(v: Variant) -> bool:
	return _number(v) and float(v) == floorf(float(v)) and float(v) <= 2147483647.0

static func native_contract(stages: Dictionary, classes: Dictionary, monsters: Dictionary) -> bool:
	if Catalog.resolve(stages).is_empty() or not classes.get(JOB) is Dictionary:
		return false
	var map: Dictionary = stages[STAGE]
	var spawns: String = JSON.stringify(map.get("spawns",[]))
	for token in CONTRACTS:
		var id: String = CONTRACTS[token]
		var mob: Variant = monsters.get(id)
		if not spawns.contains('"' + id + '"') or str(map.get("boss","")) == id or not mob is Dictionary or mob.get("dummy",false) == true or mob.get("mvp",false) == true:
			return false
		if not str(mob.get("boss","")).to_lower() in ["","false","0","none"]:
			return false
		var hp: Variant = mob.get("hp",mob.get("max_hp",0))
		if not _number(hp) or float(hp) <= 0.0:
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
		return {"version":1,"claimed":[],"selected":"","phase":"idle","attempt":0,"enemy_id":"","delivered":false}
	var row: Variant = state[KEY]
	if not row is Dictionary or row.get("version") != 1 or not row.get("delivered") is bool:
		return {}
	var claimed: Variant = row.get("claimed")
	var selected: Variant = row.get("selected")
	var phase: Variant = row.get("phase")
	var attempt: Variant = row.get("attempt")
	var enemy_id: Variant = row.get("enemy_id")
	if not claimed is Array or claimed.size() > REQUIRED or not selected is String or not phase is String or not phase in ["idle","tracking","hunt","proof"] or not _counter(attempt) or not enemy_id is String:
		return {}
	var seen: Array = []
	for token in claimed:
		if not token is String or not CONTRACTS.has(token) or seen.has(token):
			return {}
		seen.append(token)
	if int(attempt) < seen.size() or row["delivered"] != (seen.size() == REQUIRED):
		return {}
	if phase == "idle":
		if not selected.is_empty() or not enemy_id.is_empty():
			return {}
	else:
		var run: Dictionary = state["active_run"]
		if row["delivered"] or not CONTRACTS.has(selected) or seen.has(selected) or int(attempt) <= seen.size() or not active(state,int(run.get("serial",0)),STAGE) or Bonds.profile(state,JOB).get("status") != "quest":
			return {}
		if phase == "hunt":
			if not enemy_id.is_valid_int() or int(enemy_id) <= 0:
				return {}
		elif not enemy_id.is_empty():
			return {}
	return {"version":1,"claimed":claimed.duplicate(),"selected":selected,"phase":phase,"attempt":int(attempt),"enemy_id":enemy_id,"delivered":row["delivered"]}

static func available(state: Dictionary) -> Array:
	var row := record(state)
	if row.is_empty() or row["delivered"] or row["phase"] != "idle":
		return []
	var result: Array = CONTRACTS.keys()
	for token in row["claimed"]:
		result.erase(token)
	return result

static func _scope(e: Dictionary, serial: int, stage: String, token: String, attempt: int) -> bool:
	return serial > 0 and stage == STAGE and CONTRACTS.has(token) and attempt > 0 and e.get("verified_native") == true and e.get("ordinary") == true and e.get("serial") == serial and e.get("stage") == STAGE and e.get("token") == token and e.get("attempt") == attempt and e.get("guest_job") == JOB and e.get("guest_instance") is int and int(e["guest_instance"]) > 0

static func _near(e: Dictionary, pd_limit: float, gd_limit: float) -> bool:
	var pd: Variant = e.get("player_distance")
	var gd: Variant = e.get("guest_distance")
	return e.get("player_alive") == true and e.get("guest_alive") == true and _number(pd) and _number(gd) and float(pd) <= pd_limit and float(gd) <= gd_limit

static func _cole_site(e: Dictionary) -> bool:
	# A real interaction with the guest itself, not a detached UI grant.
	return e.get("site_kind") == "cole" and e.get("site_valid") == true and e.get("site_instance") == e.get("guest_instance") and _near(e,RETURN_RADIUS,RETURN_RADIUS)

static func _quarry(e: Dictionary, token: String) -> bool:
	return e.get("quest_spawn") == true and e.get("monster") == CONTRACTS.get(token) and e.get("enemy_instance") is int and int(e["enemy_instance"]) > 0

static func _meet(state: Dictionary, serial: int, stage: String) -> bool:
	if not active(state,serial,stage,false):
		return false
	var row := record(state)
	var prior := Bonds.profile(state,JOB)
	if row.is_empty() or row["delivered"] or row["phase"] != "idle" or prior.get("status") == "friend" or (prior.get("status") == "quest" and not state.has(KEY)):
		return false
	if not Bonds.complete_rescue(state,serial,JOB):
		return false
	if Bonds.profile(state,JOB).get("status") == "met" and not Bonds.accept_quest(state,JOB):
		return false
	if Bonds.profile(state,JOB).get("status") != "quest":
		return false
	state[KEY] = row
	return true

static func _clear_attempt(row: Dictionary) -> void:
	row["selected"] = ""
	row["phase"] = "idle"
	row["enemy_id"] = ""

static func finish_attempt(state: Dictionary, serial: int, stage: String, qualified: bool) -> bool:
	if not active(state,serial,stage,false):
		return false
	if state.has(KEY):
		var row := record(state)
		if row.is_empty() or row["delivered"]:
			return false
		_clear_attempt(row)
		state[KEY] = row
	return Bonds.finish_run(state,serial,qualified)

static func _advance(state: Dictionary, event: String, serial: int, stage: String, token: String, e: Dictionary) -> bool:
	if not active(state,serial,stage) or not state.has(KEY) or Bonds.profile(state,JOB).get("status") != "quest":
		return false
	var row := record(state)
	if row.is_empty() or row["delivered"]:
		return false
	var attempt: int = row["attempt"] + 1 if event == "select" else row["attempt"]
	if not _counter(attempt) or not _scope(e,serial,stage,token,attempt):
		return false
	if event == "select":
		if not available(state).has(token) or not _cole_site(e):
			return false
		row["attempt"] = attempt
		row["selected"] = token
		row["phase"] = "tracking"
	elif row["selected"] != token:
		return false
	elif event == "contact":
		if row["phase"] != "tracking" or not _quarry(e,token) or e.get("enemy_alive") != true or not _near(e,CONTACT_RADIUS,HUNT_RADIUS):
			return false
		row["enemy_id"] = str(e["enemy_instance"])
		row["phase"] = "hunt"
	elif event == "kill" or event == "expire":
		if row["phase"] != "hunt" or not _quarry(e,token) or str(e["enemy_instance"]) != row["enemy_id"] or e.get("clock_verified") != true or not _number(e.get("elapsed")):
			return false
		var elapsed: float = float(e["elapsed"])
		if event == "expire":
			if elapsed <= LIMIT:
				return false
			return finish_attempt(state,serial,stage,false)
		if elapsed > LIMIT or e.get("combat_death") != true or not _near(e,HUNT_RADIUS,HUNT_RADIUS):
			return false
		row["enemy_id"] = ""
		row["phase"] = "proof"
	elif event == "claim":
		if row["phase"] != "proof" or not _cole_site(e):
			return false
		row["claimed"].append(token)
		_clear_attempt(row)
		if row["claimed"].size() == REQUIRED:
			if not Bonds.complete_friend_quest(state,JOB,true) or not Bonds.finish_run(state,serial,true):
				return false
			row["delivered"] = true
	else:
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
		"select","contact","kill","claim","expire":
			ok = allowed and _advance(state,event,serial,stage,token,evidence)
		"abandon":
			ok = token.is_empty() and evidence.is_empty() and finish_attempt(state,serial,stage,false)
	if not ok:
		return Mira.reject("event_rejected")
	var next: Dictionary = profile.duplicate(true)
	if event == "claim" and record(state).get("delivered") == true:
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
		return "Đã hoàn thành Hợp đồng săn thưởng của Cole."
	var text := "Hợp đồng săn thưởng · Mjolnir Dead Pit\nĐã xác nhận: %d/2 hợp đồng" % row["claimed"].size()
	for token in row["claimed"]:
		text += "\n✓ " + str(LABELS[token])
	match row["phase"]:
		"idle":
			text += "\nChọn một mục tiêu chưa hoàn thành khi ở gần Cole."
		"tracking":
			text += "\nTiếp cận mục tiêu truy nã: " + str(LABELS[row["selected"]])
		"hunt":
			text += "\nHạ mục tiêu đã đánh dấu trong 45 giây kể từ khi tiếp cận. Cả hai phải còn sống và ở gần mục tiêu."
		"proof":
			text += "\nĐã hạ mục tiêu. Trở về gần Cole để xác nhận hợp đồng."
	return text
