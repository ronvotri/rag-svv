extends RefCounted
## Shared encounter scheduler, independent of the combat adapter.
## The native run hook will supply the actual stage, serial and eligibility.
## No ordinary-profile activation or autoload in this checkpoint.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Mira = preload("friend_mira_quest.gd")
const Hunt = preload("friend_elowen_quest.gd")
const KEY := "encounter_schedule_v1"
const Research = preload("friend_eira_quest.gd")
const Rescue = preload("friend_lumi_quest.gd")
const Escort = preload("friend_nao_quest.gd")
const Defense = preload("friend_alden_quest.gd")
const Cargo = preload("friend_mino_quest.gd")
const Relic = preload("friend_riku_quest.gd")
const Bounty = preload("friend_cole_quest.gd")
const Intel = preload("friend_kira_quest.gd")
const Trial = preload("friend_haneul_quest.gd")
const IMPLEMENTED := ["acolyte", "archer", "mage", "doram", "novice", "swordsman", "merchant", "thief", "gunslinger", "ninja", "taekwon"]
const OLD_QUESTS := "svv_friend_quests"

static func _state(profile: Dictionary) -> Dictionary:
	var settings: Variant = profile.get("settings", {})
	if not settings is Dictionary:
		return {}
	var legacy: Variant = settings.get(Mira.LEGACY_FRIENDS, [])
	var old: Variant = settings.get(OLD_QUESTS, {})
	if not legacy is Array or not old is Dictionary:
		return {}
	return Bonds.migrate(settings.get(Mira.KEY, {}), legacy)

static func _map_ok(context: Dictionary, stage: String) -> bool:
	if context.get("ordinary") != true or context.get("online") != false or context.get("unlocked") != true or context.get("exported") != true:
		return false
	var native: Variant = context.get("stages")
	var classes: Variant = context.get("classes")
	var enabled: Variant = context.get("enabled_jobs")
	var members: Variant = context.get("companion_jobs")
	var count: Variant = context.get("hero_count")
	if not native is Dictionary or not classes is Dictionary or not enabled is Array or not members is Array or not count is int:
		return false
	return count >= 1 and count <= 4 and members.size() == count - 1 and Catalog.allowed_stages(native).get(stage) == true

static func assignments(state: Dictionary, profile: Dictionary, context: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if not Bonds._valid(state):
		return result
	var stage: String = str(context.get("stage", ""))
	if not _map_ok(context, stage) or int(context["hero_count"]) >= 4:
		return result
	var settings: Variant = profile.get("settings", {})
	if not settings is Dictionary:
		return result
	var old: Variant = settings.get(OLD_QUESTS, {})
	if not old is Dictionary:
		return result
	var classes: Dictionary = context["classes"]
	var enabled: Array = context["enabled_jobs"]
	var members: Array = context["companion_jobs"]
	for job in IMPLEMENTED:
		var native_id: String = Catalog.native_job(job)
		if not enabled.has(job) or not classes.has(native_id) or members.has(job) or members.has(native_id) or old.has(job) or old.has(native_id):
			continue
		var row := Bonds.profile(state, job)
		if row.get("status") == "friend":
			continue
		if job == Mira.JOB:
			if state.has(Mira.QUEST) and Mira.record(state).is_empty():
				continue
			if row.get("status") == "quest" and Mira.record(state).is_empty():
				continue
			result[job] = Mira.STAGE
		elif job == Hunt.JOB:
			var target := Hunt.stage_for(state)
			if not target.is_empty():
				result[job] = target
		elif job == Research.JOB:
			var research := Research.record(state)
			if research.is_empty() or research.get("delivered", false) or (row.get("status") == "quest" and not state.has(Research.KEY)):
				continue
			result[job] = Research.STAGE
		elif job == Rescue.JOB:
			# Pet evidence belongs to this actual proposed run. No saved pet,
			# summons, or arbitrary profile key substitutes for the follower.
			var pet: Variant = context.get("pet_evidence", {})
			var serial: int = int(context.get("run_serial", 0))
			if not pet is Dictionary or not Rescue.pet_ready(pet, serial, stage):
				continue
			var rescue := Rescue.record(state)
			if rescue.is_empty() or rescue.get("delivered", false) or (row.get("status") == "quest" and not state.has(Rescue.KEY)):
				continue
			result[job] = Rescue.STAGE
		elif job == Escort.JOB:
			var escort := Escort.record(state)
			var legacy: Variant = settings.get(Mira.LEGACY_FRIENDS, [])
			if not legacy is Array or legacy.has(Escort.NATIVE_JOB) or escort.is_empty() or escort.get("delivered", false) or (row.get("status") == "quest" and not state.has(Escort.KEY)) or not Escort.native_contract(context["stages"], classes):
				continue
			result[job] = Escort.STAGE
		elif job == Defense.JOB:
			var monsters: Variant = context.get("monsters",{})
			if not monsters is Dictionary:
				continue
			var lineup := Defense.native_lineup(context["stages"],monsters)
			var defense := Defense.record(state)
			if lineup.is_empty() or defense.is_empty() or defense.get("delivered",false) or (row.get("status") == "quest" and not state.has(Defense.KEY)) or (not defense["lineup"].is_empty() and not Mira.same(defense["lineup"],lineup)):
				continue
			result[job] = Defense.STAGE
		elif job == Cargo.JOB:
			var cargo := Cargo.record(state)
			if cargo.is_empty() or cargo.get("delivered",false) or (row.get("status") == "quest" and not state.has(Cargo.KEY)) or not Cargo.native_contract(context["stages"],classes):
				continue
			result[job] = Cargo.STAGE
		elif job == Relic.JOB:
			var monsters: Variant = context.get("monsters",{})
			var relic := Relic.record(state)
			if not monsters is Dictionary or not Relic.native_contract(context["stages"],classes,monsters) or relic.is_empty() or relic.get("delivered",false) or (row.get("status") == "quest" and not state.has(Relic.KEY)):
				continue
			result[job] = Relic.STAGE
		elif job == Bounty.JOB:
			var monsters: Variant = context.get("monsters", {})
			var bounty := Bounty.record(state)
			if not monsters is Dictionary or not Bounty.native_contract(context["stages"], classes, monsters) or bounty.is_empty() or bounty["delivered"] or (row.get("status") == "quest" and not state.has(Bounty.KEY)):
				continue
			result[job] = Bounty.STAGE
		elif job == Trial.JOB:
			var monsters: Variant = context.get("monsters", {})
			var martial := Trial.record(state)
			if not monsters is Dictionary or not Trial.native_contract(context["stages"],classes,monsters) or martial.is_empty() or martial["delivered"] or (row.get("status") == "quest" and not state.has(Trial.KEY)):
				continue
			result[job] = Trial.STAGE
		elif job == Intel.JOB:
			var monsters: Variant = context.get("monsters", {})
			var intelligence := Intel.record(state)
			if not monsters is Dictionary or not Intel.native_contract(context["stages"], classes, monsters) or intelligence.is_empty() or intelligence["delivered"] or (row.get("status") == "quest" and not state.has(Intel.KEY)):
				continue
			result[job] = Intel.STAGE
	return result

static func _receipt(profile: Dictionary, state: Dictionary, decision: Dictionary, status: String, changed: bool) -> Dictionary:
	var next: Dictionary = profile.duplicate(true)
	if changed:
		next["settings"][Mira.KEY] = state
	return {"ok":true, "profile":next, "state":state, "decision":decision.duplicate(true), "status":status, "changed":changed}

static func _stored_decision(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get(KEY, {})
	if not raw is Dictionary or raw.get("version") != 1:
		return {}
	var number: Variant = raw.get("serial")
	if not (number is int or number is float) or not is_finite(float(number)) or float(number) != floorf(float(number)) or float(number) <= 0.0:
		return {}
	if not raw.get("stage") is String or not Catalog.STAGE_DATA.has(raw["stage"]) or not raw.get("job") is String:
		return {}
	if not str(raw["job"]).is_empty() and not IMPLEMENTED.has(raw["job"]):
		return {}
	return raw.duplicate(true)

static func _same_active(state: Dictionary, decision: Dictionary) -> bool:
	var active: Dictionary = state["active_run"]
	return not decision.is_empty() and int(active.get("serial", -1)) == int(decision["serial"]) and active.get("stage") == decision["stage"] and active.get("job") == decision["job"] and active.get("scheduler_version") == 1

static func plan_start(profile: Dictionary, expected: Dictionary, serial: int, context: Dictionary, roll: int, pick: int) -> Dictionary:
	var state := _state(profile)
	var stage: String = str(context.get("stage", ""))
	if state.is_empty() or not Mira.same(state, expected):
		return Mira.reject("stale_or_invalid_profile")
	if not _map_ok(context, stage) or serial <= 0 or roll < 0 or roll >= 100 or pick < 0:
		return Mira.reject("ineligible_run")
	var old := _stored_decision(state)
	if state.has(KEY) and old.is_empty():
		return Mira.reject("invalid_schedule")
	var active: Dictionary = state["active_run"]
	if not active.is_empty():
		if not _same_active(state, old) or int(old["serial"]) != serial or old["stage"] != stage:
			return Mira.reject("previous_run_active")
		# Same native run after a reload: never draw a second encounter.
		return _receipt(profile, state, old, "existing", false)
	if not old.is_empty() and int(old["serial"]) == serial and old["stage"] == stage and int(state["last_run_serial"]) == serial:
		# Elowen's turn-in may close the quest before the adventure ends.
		return _receipt(profile, state, old, "closed", false)
	if serial <= int(state["last_run_serial"]):
		return Mira.reject("stale_serial")
	# Bind pet eligibility to the serial supplied by the scheduler caller.
	var actual: Dictionary = context.duplicate(true)
	actual["run_serial"] = serial
	var chosen := Bonds.begin_run(state, serial, stage, assignments(state, profile, actual), Catalog.allowed_stages(context["stages"]), roll, pick, true)
	if chosen.is_empty():
		return Mira.reject("roll_rejected")
	var job: String = str(chosen["job"])
	# Elowen's existing quest adapter can adopt this durable choice instead
	# of running its fixture-only roll. Initialise only her own quest row.
	if job == Hunt.JOB:
		var hunt := Hunt.record(state)
		if hunt.is_empty():
			return Mira.reject("invalid_hunt")
		state[Hunt.KEY] = hunt
	elif job == Research.JOB:
		var research := Research.record(state)
		if research.is_empty() or research.get("delivered", false):
			return Mira.reject("invalid_research")
		state[Research.KEY] = research
	elif job == Rescue.JOB:
		var rescue := Rescue.record(state)
		if rescue.is_empty() or rescue.get("delivered", false):
			return Mira.reject("invalid_rescue")
		state[Rescue.KEY] = rescue
	elif job == Escort.JOB:
		var escort := Escort.record(state)
		if escort.is_empty() or escort.get("delivered", false):
			return Mira.reject("invalid_escort")
		state[Escort.KEY] = escort
	elif job == Defense.JOB:
		var defense := Defense.record(state)
		var lineup := Defense.native_lineup(context["stages"],context.get("monsters",{}))
		if defense.is_empty() or defense.get("delivered",false) or lineup.is_empty():
			return Mira.reject("invalid_defense")
		defense["lineup"] = lineup
		state[Defense.KEY] = defense
	elif job == Cargo.JOB:
		var cargo := Cargo.record(state)
		if cargo.is_empty() or cargo.get("delivered",false):
			return Mira.reject("invalid_cargo")
		state[Cargo.KEY] = cargo
	elif job == Relic.JOB:
		var relic := Relic.record(state)
		if relic.is_empty() or relic.get("delivered",false):
			return Mira.reject("invalid_relic")
		state[Relic.KEY] = relic
	elif job == Bounty.JOB:
		var bounty := Bounty.record(state)
		if bounty.is_empty() or bounty["delivered"]:
			return Mira.reject("invalid_bounty")
		state[Bounty.KEY] = bounty
	elif job == Trial.JOB:
		var martial := Trial.record(state)
		if martial.is_empty() or martial["delivered"] or not martial["pulse_id"].is_empty():
			return Mira.reject("invalid_martial")
		state[Trial.KEY] = martial
	elif job == Intel.JOB:
		var intelligence := Intel.record(state)
		if intelligence.is_empty() or intelligence["delivered"]:
			return Mira.reject("invalid_intelligence")
		state[Intel.KEY] = intelligence
	state["active_run"]["scheduler_version"] = 1
	var decision := {"version":1, "serial":serial, "stage":stage, "job":job}
	state[KEY] = decision
	return _receipt(profile, state, decision, "new", true)

static func plan_finish(profile: Dictionary, expected: Dictionary, serial: int, stage: String, verified_clear: bool) -> Dictionary:
	var state := _state(profile)
	if state.is_empty() or not Mira.same(state, expected):
		return Mira.reject("stale_or_invalid_profile")
	var decision := _stored_decision(state)
	if decision.is_empty() or int(decision["serial"]) != serial or decision["stage"] != stage:
		return Mira.reject("wrong_run")
	if state["active_run"].is_empty() and int(state["last_run_serial"]) == serial:
		return _receipt(profile, state, decision, "closed", false)
	if not _same_active(state, decision):
		return Mira.reject("finish_rejected")
	var job: String = str(decision["job"])
	var finished: bool
	if job == Defense.JOB:
		finished = Defense.finish_attempt(state,serial,stage,verified_clear)
	elif job == Cargo.JOB:
		finished = Cargo.finish_attempt(state,serial,stage,verified_clear)
	elif job == Relic.JOB:
		finished = Relic.finish_attempt(state,serial,stage,verified_clear)
	elif job == Bounty.JOB:
		finished = Bounty.finish_attempt(state, serial, stage, verified_clear)
	elif job == Trial.JOB:
		finished = Trial.finish_attempt(state, serial, stage, verified_clear)
	elif job == Intel.JOB:
		finished = Intel.finish_attempt(state, serial, stage, verified_clear)
	else:
		finished = Bonds.finish_run(state,serial,verified_clear)
	if not finished:
		return Mira.reject("finish_rejected")
	return _receipt(profile, state, decision, "closed", true)

# These persistence methods remain locked to isolated QA. The future runtime
# must obtain the serial from the native run lifecycle, not from each menu visit.
static func _save_ready(save: Node) -> bool:
	if not is_instance_valid(save) or save.get("_name") != "profile_offline_test" or not OS.get_cmdline_user_args().has("--offline-test") or not OS.get_cmdline_user_args().has("--friend-schedule-qa"):
		return false
	var importer: Node = save.get_node_or_null("/root/SVVSaveManager")
	if is_instance_valid(importer) and importer.get("import_in_progress") == true:
		return false
	save.call("flush")
	return save.get("_dirty") != true and save.get("data") is Dictionary

static func _commit(save: Node, receipt: Dictionary, before: Dictionary) -> Dictionary:
	if not receipt.get("ok", false):
		return receipt
	if receipt.get("changed", false):
		save.set("data", receipt["profile"])
		save.set("_dirty", true)
		save.call("flush")
		if save.get("_dirty") == true:
			save.set("data", before)
			return Mira.reject("save_failed")
		if save.has_signal("changed"):
			save.emit_signal("changed")
	receipt.erase("profile")
	return receipt

static func settle_start(save: Node, expected: Dictionary, serial: int, context: Dictionary) -> Dictionary:
	if not _save_ready(save):
		return Mira.reject("isolated_save_required")
	var before: Dictionary = save.get("data").duplicate(true)
	# For a resumed run the stored decision wins, regardless of these draws.
	var roll := randi_range(0, 99)
	var pick := randi_range(0, 2147483647)
	# Named deterministic fixture exercises the actual native lifecycle
	# without probabilistic CI failures. _save_ready already requires the
	# disposable profile and scheduler QA; never affects ordinary saves.
	var args := OS.get_cmdline_user_args()
	if args.has("--nao-managed-fixture") and args.has("--nao-native-qa") and args.has("--friend-encounter-qa") and context.get("stage") == Escort.STAGE:
		var eligible := assignments(expected,before,context)
		if eligible.has(Escort.JOB) and not eligible.has(Mira.JOB):
			roll = 0
			pick = 0
	if args.has("--riku-managed-fixture") and args.has("--riku-native-qa") and args.has("--friend-encounter-qa") and context.get("stage") == Relic.STAGE and assignments(expected,before,context).has(Relic.JOB):
		roll = 0
		pick = 0
	if args.has("--cole-managed-fixture") and args.has("--cole-native-qa") and args.has("--friend-encounter-qa") and context.get("stage") == Bounty.STAGE and assignments(expected, before, context).has(Bounty.JOB):
		roll = 0
		pick = 0
	if args.has("--kira-managed-fixture") and args.has("--kira-native-qa") and args.has("--friend-encounter-qa") and context.get("stage") == Intel.STAGE and assignments(expected, before, context).has(Intel.JOB):
		roll = 0
		pick = 0
	if args.has("--haneul-managed-fixture") and args.has("--haneul-native-qa") and args.has("--friend-encounter-qa") and context.get("stage") == Trial.STAGE and assignments(expected,before,context).has(Trial.JOB):
		roll = 0
		pick = 0
	return _commit(save, plan_start(before, expected, serial, context, roll, pick), before)

static func settle_finish(save: Node, expected: Dictionary, serial: int, stage: String, verified_clear: bool) -> Dictionary:
	if not _save_ready(save):
		return Mira.reject("isolated_save_required")
	var before: Dictionary = save.get("data").duplicate(true)
	return _commit(save, plan_finish(before, expected, serial, stage, verified_clear), before)
