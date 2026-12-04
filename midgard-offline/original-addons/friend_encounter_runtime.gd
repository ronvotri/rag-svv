extends Node
## W45-12: ordinary native adventure lifecycle, installed only in disposable QA.
## Persist the decision once before opening its encounter. Never draw on a
## resume, unlock a map, replace party members or write a normal profile.
const Scheduler = preload("friend_encounter_scheduler.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Bonds = preload("friend_bonds.gd")
const Quest = preload("friend_mira_quest.gd")
const Hunt = preload("friend_elowen_quest.gd")
const MiraNative = preload("friend_encounter_native.gd")
const ElowenNative = preload("friend_elowen_native.gd")
const Research = preload("friend_eira_quest.gd")
const EiraNative = preload("friend_eira_native.gd")
const Rescue = preload("friend_lumi_quest.gd")
const LumiNative = preload("friend_lumi_native.gd")
const LumiPet = preload("friend_lumi_pet_native.gd")
const Escort = preload("friend_nao_quest.gd")
const NaoNative = preload("friend_nao_native.gd")
const Defense = preload("friend_alden_quest.gd")
const AldenNative = preload("friend_alden_native.gd")
const Cargo = preload("friend_mino_quest.gd")
const MinoNative = preload("friend_mino_native.gd")
const Relic = preload("friend_riku_quest.gd")
const RikuNative = preload("friend_riku_native.gd")
const Bounty = preload("friend_cole_quest.gd")
const ColeNative = preload("friend_cole_native.gd")
const Intel = preload("friend_kira_quest.gd")
const KiraNative = preload("friend_kira_native.gd")
const Trial = preload("friend_haneul_quest.gd")
const HaneulNative = preload("friend_haneul_native.gd")
const SNAPSHOT_KEY := "svv_w45_schedule"
var world: World
var armed := false
var resumed := false
var snapshot: Dictionary = {}
var decision: Dictionary = {}
var adapter: CanvasLayer
var status := "idle"
var reason := ""

func arm(w: World, native_snapshot: Dictionary, is_resume: bool) -> void:
	world = w
	snapshot = native_snapshot.duplicate(true)
	resumed = is_resume
	armed = true
	status = "armed"

func _scope() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and args.has("--friend-schedule-qa")

func _ordinary() -> bool:
	return _scope() and is_instance_valid(world) and world.running and is_instance_valid(world.player) and world.map != null and not world.training and not world.festival_mode and not world.showcase and world.tower_start == 0 and not world.raid.active() and not world.morroc.active() and world.net.mode == "" and world.net.eos() == null and not world.cloud._enabled() and Catalog.STAGE_DATA.has(str(world.stage_id)) and str(world.map.map_name) == str(Catalog.STAGE_DATA[str(world.stage_id)]["map"]) and world.is_stage_exported(str(world.stage_id)) and world.is_stage_unlocked(str(world.stage_id))

func _context(serial: int) -> Dictionary:
	var companions: Array = []
	for hero in world.heroes:
		if is_instance_valid(hero) and hero != world.player:
			companions.append(str(hero.class_id))
	var enabled: Array = ["acolyte"]
	if Hunt.native_contract(GameData.STAGES, GameData.MONSTERS):
		enabled.append("archer")
	if Research.native_contract(GameData.STAGES, GameData.MONSTERS):
		enabled.append("mage")
	if LumiPet.eligible(world, serial) and not LumiPet.body_key().is_empty():
		enabled.append("doram")
	if Escort.native_contract(GameData.STAGES, GameData.CLASSES) and not SVVCompanionTown._first_original_sprite(Escort.JOB).is_empty():
		enabled.append(Escort.JOB)
	if GameData.CLASSES.has(Defense.JOB) and not Defense.native_lineup(GameData.STAGES,GameData.MONSTERS).is_empty() and not SVVCompanionTown._first_original_sprite(Defense.JOB).is_empty():
		enabled.append(Defense.JOB)
	if Cargo.native_contract(GameData.STAGES,GameData.CLASSES) and not SVVCompanionTown._first_original_sprite(Cargo.JOB).is_empty():
		enabled.append(Cargo.JOB)
	if Relic.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS) and not SVVCompanionTown._first_original_sprite(Relic.JOB).is_empty():
		enabled.append(Relic.JOB)
	if Bounty.native_contract(GameData.STAGES, GameData.CLASSES, GameData.MONSTERS) and not SVVCompanionTown._first_original_sprite(Bounty.JOB).is_empty():
		enabled.append(Bounty.JOB)
	if Intel.native_contract(GameData.STAGES, GameData.CLASSES, GameData.MONSTERS) and not SVVCompanionTown._first_original_sprite(Intel.JOB).is_empty():
		enabled.append(Intel.JOB)
	if Trial.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS) and not SVVCompanionTown._first_original_sprite(Trial.JOB).is_empty():
		enabled.append(Trial.JOB)
	return {"stage":str(world.stage_id), "ordinary":_ordinary(), "online":false, "unlocked":world.is_stage_unlocked(str(world.stage_id)), "exported":world.is_stage_exported(str(world.stage_id)), "hero_count":world.heroes.size(), "companion_jobs":companions, "stages":GameData.STAGES, "classes":GameData.CLASSES, "monsters":GameData.MONSTERS, "enabled_jobs":enabled, "run_serial":serial, "pet_evidence":LumiPet.evidence(world, serial)}

func _state() -> Dictionary:
	return Scheduler._state(Save.data)

func _stop(why: String) -> void:
	armed = false
	status = "skipped"
	reason = why
	print("W45_SCHEDULE_STATUS ", why)

func _process(_delta: float) -> void:
	if not armed or not _scope() or not is_instance_valid(world):
		return
	# Do not roll while the native opening selection or resume is paused.
	if get_tree().paused:
		return
	armed = false
	if not _ordinary():
		_stop("not_ordinary_unlocked_adventure")
		return
	_start_decision()

func _start_decision() -> void:
	var state := _state()
	if state.is_empty():
		_stop("invalid_relationship_profile")
		return
	var old := Scheduler._stored_decision(state)
	var serial: int = 0
	if resumed:
		var block: Variant = snapshot.get(SNAPSHOT_KEY, {})
		if not block is Dictionary or old.is_empty() or not Quest.same(block, old) or block.get("stage") != str(world.stage_id):
			_stop("resume_without_matching_schedule")
			return
		serial = int(old["serial"])
	else:
		# A fresh native run is different from a resume. Retire an unfinished
		# previous scheduler decision without pity; never migrate a foreign
		# or malformed active record by guessing its owner.
		if not state["active_run"].is_empty():
			if not Scheduler._same_active(state, old):
				_stop("foreign_active_run")
				return
			var ended := Scheduler.settle_finish(Save, state, int(old["serial"]), str(old["stage"]), false)
			if not ended.get("ok", false):
				_stop("old_run_close_failed")
				return
			state = ended["state"]
		serial = int(state["last_run_serial"]) + 1
	var receipt := Scheduler.settle_start(Save, state, serial, _context(serial))
	if not receipt.get("ok", false):
		_stop("scheduler_" + str(receipt.get("reason", "")))
		return
	decision = receipt["decision"]
	state = receipt["state"]
	status = str(receipt["status"])
	world.set_meta("svv_w45_run_serial", serial)
	if resumed:
		var guest_count := 0
		var owners := {MiraNative.SNAPSHOT_KEY:"acolyte", Hunt.SNAPSHOT_KEY:"archer", Research.SNAPSHOT_KEY:"mage", Rescue.SNAPSHOT_KEY:"doram", Escort.SNAPSHOT_KEY:"novice", Defense.SNAPSHOT_KEY:"swordsman", Cargo.SNAPSHOT_KEY:"merchant", Relic.SNAPSHOT_KEY:"thief", Bounty.SNAPSHOT_KEY:Bounty.JOB, Intel.SNAPSHOT_KEY:Intel.JOB, Trial.SNAPSHOT_KEY:Trial.JOB}
		for key in owners:
			if snapshot.has(key):
				guest_count += 1
				if decision["job"] != owners[key] or guest_count > 1:
					_stop("resume_guest_owner_mismatch")
					return
	if resumed and snapshot.has(MiraNative.SNAPSHOT_KEY) and decision["job"] == "acolyte":
		adapter = MiraNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest", world, state, snapshot)):
			_stop("mira_restore_failed")
		return
	if resumed and snapshot.has(Hunt.SNAPSHOT_KEY) and decision["job"] == "archer":
		adapter = ElowenNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest", world, snapshot)):
			_stop("elowen_restore_failed")
		return
	if resumed and snapshot.has(Research.SNAPSHOT_KEY) and decision["job"] == "mage":
		adapter = EiraNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest", world, snapshot)):
			_stop("eira_restore_failed")
		return
	if resumed and snapshot.has(Rescue.SNAPSHOT_KEY) and decision["job"] == "doram":
		adapter = LumiNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest", world, snapshot)):
			_stop("lumi_restore_failed")
		return
	if resumed and snapshot.has(Escort.SNAPSHOT_KEY) and decision["job"] == Escort.JOB:
		adapter = NaoNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest", world, snapshot)):
			_stop("nao_restore_failed")
		return
	if resumed and snapshot.has(Defense.SNAPSHOT_KEY) and decision["job"] == Defense.JOB:
		adapter = AldenNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest",world,snapshot,false)):
			_stop("alden_restore_failed")
		return
	if resumed and snapshot.has(Cargo.SNAPSHOT_KEY) and decision["job"] == Cargo.JOB:
		adapter = MinoNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest",world,snapshot,false)):
			_stop("mino_restore_failed")
		return
	if resumed and snapshot.has(Relic.SNAPSHOT_KEY) and decision["job"] == Relic.JOB:
		adapter = RikuNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest",world,snapshot,false)):
			_stop("riku_restore_failed")
		return
	if resumed and snapshot.has(Bounty.SNAPSHOT_KEY) and decision["job"] == Bounty.JOB:
		adapter = ColeNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest", world, snapshot)):
			_stop("cole_restore_failed")
		return
	if resumed and snapshot.has(Intel.SNAPSHOT_KEY) and decision["job"] == Intel.JOB:
		adapter = KiraNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest", world, snapshot)):
			_stop("kira_restore_failed")
		return
	if resumed and snapshot.has(Trial.SNAPSHOT_KEY) and decision["job"] == Trial.JOB:
		adapter = HaneulNative.new()
		add_child(adapter)
		if not bool(adapter.call("restore_guest",world,snapshot,false)):
			_stop("haneul_restore_failed")
		return
	if status == "closed" or str(decision["job"]).is_empty():
		return
	# An old snapshot that lacks a committed guest must not recreate a
	# later guest checkpoint as a fresh meeting. Leave progress intact.
	if resumed and state["active_run"].get("rescued") == true and Bonds.profile(state, str(decision["job"])).get("status") == "quest":
		_stop("resume_missing_guest_snapshot")
		return
	if decision["job"] == "acolyte":
		adapter = MiraNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin", world, state, serial, true)):
			_stop("mira_spawn_failed")
	elif decision["job"] == "archer":
		adapter = ElowenNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin", world, serial, false, true)):
			_stop("elowen_spawn_failed")
	elif decision["job"] == "mage":
		adapter = EiraNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin", world, serial, false, true)):
			_stop("eira_spawn_failed")
	elif decision["job"] == "doram":
		adapter = LumiNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin", world, serial, false, true)):
			_stop("lumi_spawn_failed")
	elif decision["job"] == Escort.JOB:
		adapter = NaoNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin", world, serial, true)):
			_stop("nao_spawn_failed")
	elif decision["job"] == Defense.JOB:
		adapter = AldenNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin",world,serial,false,true)):
			_stop("alden_spawn_failed")
	elif decision["job"] == Cargo.JOB:
		adapter = MinoNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin",world,serial,false,true)):
			_stop("mino_spawn_failed")
	elif decision["job"] == Relic.JOB:
		adapter = RikuNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin",world,serial,false,true)):
			_stop("riku_spawn_failed")
	elif decision["job"] == Bounty.JOB:
		adapter = ColeNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin", world, serial, false, true)):
			_stop("cole_spawn_failed")
	elif decision["job"] == Intel.JOB:
		adapter = KiraNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin", world, serial, true)):
			_stop("kira_spawn_failed")

	elif decision["job"] == Trial.JOB:
		adapter = HaneulNative.new()
		add_child(adapter)
		if not bool(adapter.call("begin",world,serial,false,true)):
			_stop("haneul_spawn_failed")

func snapshot_decision() -> Dictionary:
	if not _scope() or decision.is_empty():
		return {}
	# Snapshot identity is not objective credit. Validate against the latest
	# relationship save and retain closed decisions for completed guests.
	var current := Scheduler._stored_decision(_state())
	return decision.duplicate(true) if Quest.same(current, decision) else {}

func finish(verified_victory: bool, preserve_suspend: bool = false) -> void:
	armed = false
	if not _scope() or decision.is_empty():
		retire()
		return
	var keep: bool = false
	if preserve_suspend and RunSave.exists():
		var disk: Variant = RunSave.info().get(SNAPSHOT_KEY, {})
		keep = disk is Dictionary and Quest.same(disk, decision)
	if not keep:
		var state := _state()
		var result := Scheduler.settle_finish(Save, state, int(decision["serial"]), str(decision["stage"]), verified_victory and _ordinary())
		if not result.get("ok", false):
			reason = "finish_" + str(result.get("reason", ""))
			print("W45_SCHEDULE_STATUS ", reason)
	retire()

func retire() -> void:
	armed = false
	if is_instance_valid(adapter):
		if adapter.has_method("clear_guard"):
			adapter.call("clear_guard")
		adapter.set("phase", "ended")
		adapter.set_process(false)
		adapter.hide()
	status = "retired"
