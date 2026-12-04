extends Node
## W46 native acceptance adapter. Installed only in disposable QA projects.
## Separate lifecycle from quest/encounter settlement; no real profile writes.
const Party = preload("friend_party_bonds.gd")
const Bonds = preload("friend_bonds.gd")
const Quest = preload("friend_mira_quest.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const SNAPSHOT_KEY := "svv_w46_party_bond"
var world: World
var armed := false
var resumed := false
var snapshot: Dictionary = {}
var decision: Dictionary = {}
var status := "idle"
var reason := ""
var awards: Dictionary = {}
var story_ui: CanvasLayer
var support6: Node

func arm(w: World, data: Dictionary, is_resume: bool) -> void:
	world = w
	snapshot = data.duplicate(true)
	resumed = is_resume
	armed = true
	status = "armed"

func _scope() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-party-bonds-qa")

func _ordinary() -> bool:
	return _scope() and is_instance_valid(world) and world.running and is_instance_valid(world.player) and world.map != null and not world.training and not world.festival_mode and not world.showcase and world.tower_start == 0 and not world.raid.active() and not world.morroc.active() and world.net.mode == "" and world.net.eos() == null and not world.cloud._enabled() and Catalog.STAGE_DATA.has(str(world.stage_id)) and str(world.map.map_name) == str(Catalog.STAGE_DATA[str(world.stage_id)]["map"]) and world.is_stage_exported(str(world.stage_id)) and world.is_stage_unlocked(str(world.stage_id))

func _state() -> Dictionary:
	var legacy: Variant = Save.setting(Quest.LEGACY_FRIENDS, [])
	return Bonds.migrate(Save.setting(Quest.KEY, {}), legacy) if legacy is Array else {}

func _ready_save() -> bool:
	if not _scope():
		return false
	var importer := get_node_or_null("/root/SVVSaveManager")
	if is_instance_valid(importer) and importer.get("import_in_progress") == true:
		return false
	Save.flush()
	return not Save._dirty and Save.data is Dictionary

func _commit(receipt: Dictionary) -> bool:
	if not receipt.get("ok", false):
		reason = str(receipt.get("reason", "rejected"))
		return false
	if receipt.get("changed", false):
		var previous: Dictionary = Save.data.duplicate(true)
		Save.data = receipt["profile"]
		Save._dirty = true
		Save.flush()
		if Save._dirty:
			Save.data = previous
			reason = "save_failed"
			return false
		Save.emit_signal("changed")
	return true

static func canonical(native_job: String) -> String:
	return "novice" if native_job == "super_novice" else native_job

func _roster() -> Dictionary:
	var jobs: Array = []
	var legacy: Variant = Save.setting(Quest.LEGACY_FRIENDS, [])
	if not legacy is Array:
		return {}
	for hero in world.heroes:
		if not is_instance_valid(hero) or hero == world.player:
			continue
		if hero.has_meta("svv_w45_guest_job"):
			continue
		# Never fall back to runtime class_id or slot position.
		if not hero.input is HeroInput.BotHero or not hero.has_meta("svv_bot_class"):
			return {}
		var job := canonical(str(hero.get_meta("svv_bot_class")))
		if not Bonds.JOB_RARITY.has(job) or not legacy.has(job) or jobs.has(job):
			return {}
		jobs.append(job)
	return {"jobs":jobs} if Party._jobs(jobs) else {}

func _snapshot_jobs(data: Dictionary) -> Dictionary:
	var rows: Variant = data.get("offline_party")
	if not rows is Array:
		return {}
	var jobs: Array = []
	for row in rows:
		if not row is Dictionary or not row.get("class") is String:
			return {}
		jobs.append(canonical(row["class"]))
	return {"jobs":jobs} if Party._jobs(jobs) else {}

func _stop(why: String) -> void:
	armed = false
	status = "skipped"
	reason = why
	print("W46_PARTY_STATUS ", why)

func _process(_delta: float) -> void:
	if not armed or not _scope() or get_tree().paused:
		return
	armed = false
	if not _ordinary() or not _ready_save():
		_stop("ineligible_or_save_not_ready")
		return
	var state := _state()
	var record := Party._record(state)
	var roster := _roster()
	if record.is_empty() or roster.is_empty():
		_stop("invalid_state_or_roster")
		return
	var active: Dictionary = record["active"]
	var stage := str(world.stage_id)
	var serial: int
	if resumed:
		var block: Variant = snapshot.get(SNAPSHOT_KEY)
		var restored := _snapshot_jobs(snapshot)
		if not block is Dictionary or active.is_empty() or not Quest.same(block, active) or active["stage"] != stage or restored.is_empty() or restored["jobs"] != roster["jobs"]:
			_stop("resume_identity_mismatch")
			return
		serial = int(active["serial"])
	else:
		var selected: Variant = Save.setting("svv_offline_party", [])
		if not selected is Array:
			_stop("invalid_selected_party")
			return
		for job in roster["jobs"]:
			if not selected.has(job):
				_stop("unselected_companion")
				return
		if not active.is_empty():
			var abandoned := Party.plan_finish(Save.data, state, int(active["serial"]), str(active["stage"]), [], false)
			if not _commit(abandoned):
				_stop("old_run_close_failed")
				return
			state = _state()
			record = Party._record(state)
		serial = int(record["last_serial"]) + 1
	var receipt := Party.plan_start(Save.data, state, serial, stage, roster["jobs"], GameData.STAGES, true, OS.get_cmdline_user_args().has("--friend-story8-qa"))
	if not _commit(receipt):
		_stop("start_" + reason)
		return
	decision = Party._record(_state()).get("active", {}).duplicate(true)
	status = str(receipt["status"])
	if OS.get_cmdline_user_args().has("--friend-story-qa"):
		var story_script: Script = load("res://addons/svv_offline/friend_story4_native.gd")
		if story_script != null and story_script.can_instantiate():
			story_ui = story_script.new()
			story_ui.name = "SVVW46Story"
			add_child(story_ui)
			story_ui.call("arm", world, self)
	if OS.get_cmdline_user_args().has("--friend-support6-qa"):
		var support_script: Script = load("res://addons/svv_offline/friend_support6_native.gd")
		if support_script != null and support_script.can_instantiate():
			support6 = support_script.new()
			support6.name = "SVVW46Support6"
			add_child(support6)
			support6.call("arm", world, self)

func snapshot_decision() -> Dictionary:
	if not _scope() or decision.is_empty():
		return {}
	var active: Dictionary = Party._record(_state()).get("active", {})
	return decision.duplicate(true) if Quest.same(active, decision) else {}

func finish(victory: bool, preserve_suspend: bool) -> void:
	armed = false
	if is_instance_valid(story_ui):
		story_ui.call("retire")
	if is_instance_valid(support6):
		support6.call("retire")
	if not _scope() or decision.is_empty() or not _ready_save():
		return
	if preserve_suspend and RunSave.exists():
		var block: Variant = RunSave.info().get(SNAPSHOT_KEY)
		if block is Dictionary and Quest.same(block, decision):
			status = "suspended"
			return
	var state := _state()
	var active: Dictionary = Party._record(state).get("active", {})
	if not Quest.same(active, decision):
		_stop("finish_identity_mismatch")
		return
	var roster := _roster()
	var cleared := victory and _ordinary() and not roster.is_empty()
	var receipt := Party.plan_finish(Save.data, state, int(decision["serial"]), str(decision["stage"]), roster.get("jobs", []), cleared)
	if not _commit(receipt):
		_stop("finish_" + reason)
		return
	awards = receipt["awards"]
	status = str(receipt["status"])
	decision = {}
	print("W46_PARTY_FINISH ", status, " ", JSON.stringify(awards))

func retire() -> void:
	armed = false
	if is_instance_valid(story_ui):
		story_ui.call("retire")
	if is_instance_valid(support6):
		support6.call("retire")
