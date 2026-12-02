extends Node
## Live map and BotHero interactions, two independent processes.
## QA repositions the player only at verified native quest sites.
## No fake crate credit, guest teleport, normal inventory or unlock grant.
const Cargo = preload("res://addons/svv_offline/friend_mino_quest.gd")
const Mino = preload("res://addons/svv_offline/friend_mino_native.gd")
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
const Quest = preload("res://addons/svv_offline/friend_mira_quest.gd")
var errors := 0

func _ready() -> void:
	get_tree().create_timer(240.0,true,false,true).timeout.connect(_watchdog)
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	print("W45_NATIVE_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1
	return ok

func _finish() -> void:
	print("W45_NATIVE_QA COMPLETE errors=",errors)
	get_tree().quit(0 if errors == 0 else 1)

func _watchdog() -> void:
	_check(false,"mino_native_watchdog")
	_finish()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,true,false,true).timeout

func _approach(w: World, encounter, node: Node3D, event: String, token: String) -> bool:
	if not is_instance_valid(node):
		return false
	var target: Vector3 = node.global_position
	w.autopilot = false
	w.player.global_position = target
	var deadline: int = Time.get_ticks_msec() + 35000
	var kind: String = "crate" if event == "pickup" else "wagon"
	while Time.get_ticks_msec() < deadline and encounter.phase == "cargo" and w.running and not w.player.downed:
		if not is_instance_valid(node):
			return false
		if Cargo.interaction_ready(encounter._evidence(node,kind,token),event,encounter.serial,encounter.stage,token):
			encounter.interact()
			return Cargo.carrying_token(encounter.state) == token if event == "pickup" else Cargo.record(encounter.state).get("returned",[]).has(token)
		await get_tree().process_frame
	print("W45_NATIVE_QA MINO_APPROACH ",JSON.stringify({"event":event,"token":token,"phase":encounter.phase,"reason":encounter.reason,"player_distance":w.player.global_position.distance_to(target),"guest_distance":encounter.guest.global_position.distance_to(target) if is_instance_valid(encounter.guest) else -1.0}))
	return false

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--orc-locked-schedule-qa"):
		await _locked_schedule()
		_finish()
		return
	if not _check(Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--mino-native-qa") and args.has("--mino-direct-map-fixture"),"mino_native_isolated"):
		_finish()
		return
	if not _check(Cargo.native_contract(GameData.STAGES,GameData.CLASSES),"mino_native_actual_contract"):
		_finish()
		return
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY,{}),Save.setting(Quest.LEGACY_FRIENDS,[]))
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var encounter = Mino.new()
	add_child(encounter)
	var resume: bool = args.has("--mino-resume-qa")
	if resume:
		var row: Dictionary = Cargo.record(state)
		if not _check(RunSave.exists() and row.get("returned",[]) == [Cargo.CRATES[0]] and row.get("carrying") == Cargo.CRATES[1],"mino_native_restart_disk"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		if not _check(Cargo.snapshot_matches(state,snapshot,"orc") and snapshot.get("offline_party",[]).is_empty(),"mino_native_restart_snapshot"):
			_finish()
			return
		if not _check(RunSave.resume(w),"mino_native_resume_original_run"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		var wrong: Dictionary = snapshot.duplicate(true)
		wrong[Cargo.SNAPSHOT_KEY]["cargo"]["carrying"] = ""
		_check(not encounter.restore_guest(w,wrong,true) and w.heroes.size() == 1,"mino_native_wrong_cargo_snapshot_rejected")
		if not _check(encounter.restore_guest(w,snapshot,true) and encounter.crates.keys() == [Cargo.CRATES[2]] and is_instance_valid(encounter.carry_visual) and is_instance_valid(encounter.wagon),"mino_native_restore_carry_and_missing_sites"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		var saved: Dictionary = snapshot[Cargo.SNAPSHOT_KEY]["hero"]
		var look: Dictionary = SVVCompanionTown._resolved_look(Cargo.JOB)
		_check(encounter.guest.class_id == Cargo.JOB and encounter.guest.input is HeroInput.BotHero and str(encounter.guest.appearance.get("gender")) == look.get("gender") and int(encounter.guest.appearance.get("hair",-1)) == int(look.get("hair",-2)) and is_equal_approx(encounter.guest.hp,float(saved["offline_hp"])) and encounter.guest.level == int(saved.get("level",-1)),"mino_native_restore_identity_hp")
		_check(not encounter.restore_guest(w,snapshot,true) and w.heroes.size() == 2,"mino_native_restore_replay_rejected")
		if not _check(await _approach(w,encounter,encounter.wagon,"return",Cargo.CRATES[1]),"mino_native_second_delivery"):
			_finish()
			return
		if not _check(await _approach(w,encounter,encounter.crates.get(Cargo.CRATES[2]),"pickup",Cargo.CRATES[2]),"mino_native_last_pickup"):
			_finish()
			return
		if not _check(await _approach(w,encounter,encounter.wagon,"return",Cargo.CRATES[2]),"mino_native_final_delivery"):
			_finish()
			return
		Save.flush()
		Save.load_profile()
		_check(encounter.phase == "friend" and Cargo.record(Save.setting(Quest.KEY,{})).get("delivered",false) and Save.setting(Quest.LEGACY_FRIENDS,[]).count(Cargo.JOB) == 1 and Bonds.hearts(encounter.state,Cargo.JOB) == 2 and Save.setting("svv_offline_party",[]).is_empty() and encounter.crates.is_empty(),"mino_native_completion_persistent")
		_check(RunSave.save(w) and Cargo.snapshot_matches(encounter.state,RunSave.info(),"orc"),"mino_native_completed_snapshot")
	else:
		if not _check(not RunSave.exists() and state["active_run"].is_empty(),"mino_native_fresh_profile"):
			_finish()
			return
		w.enter_town("mage")
		await _wait(0.5)
		w.coop_classes.clear()
		w.training = false
		w.festival_mode = false
		w.set_stage("orc")
		w.start_run("mage")
		var deadline: int = Time.get_ticks_msec() + 25000
		while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
			await get_tree().process_frame
		w.autopilot = false
		if not _check(w.running and is_instance_valid(w.player) and w.map != null and not get_tree().paused and w.is_stage_exported("orc") and str(w.map.map_name) == "gef_fild14","mino_native_direct_map"):
			_finish()
			return
		print("W45_NATIVE_QA MINO_MAP ",JSON.stringify({"native_unlocked":w.is_stage_unlocked("orc"),"fixture":true}))
		if not _check(encounter.begin(w,1,true) and is_instance_valid(encounter.npc) and encounter.npc.sprite is Sprite3D and encounter.npc.sprite.texture != null,"mino_native_composed_sprite"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1,"mino_native_distant_meet_rejected")
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "cargo" and w.heroes.size() == 2 and encounter.guest.class_id == Cargo.JOB and encounter.guest.input is HeroInput.BotHero and is_instance_valid(encounter.wagon) and encounter.crates.size() == 3 and Cargo.layout_valid(encounter.center,encounter.sites,Cargo.CRATES) and Bonds.hearts(encounter.state,Cargo.JOB) == 1,"mino_native_guest_and_sites"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(Cargo.carrying_token(encounter.state).is_empty(),"mino_native_distant_pickup_rejected")
		if not _check(await _approach(w,encounter,encounter.crates.get(Cargo.CRATES[0]),"pickup",Cargo.CRATES[0]),"mino_native_first_pickup"):
			_finish()
			return
		_check(is_instance_valid(encounter.carry_visual) and encounter.crates.size() == 2 and Cargo.record(encounter.state).get("returned",[]).is_empty(),"mino_native_pickup_not_delivery")
		if not _check(await _approach(w,encounter,encounter.wagon,"return",Cargo.CRATES[0]),"mino_native_first_delivery"):
			_finish()
			return
		if not _check(await _approach(w,encounter,encounter.crates.get(Cargo.CRATES[1]),"pickup",Cargo.CRATES[1]),"mino_native_second_pickup"):
			_finish()
			return
		_check(Cargo.record(encounter.state).get("returned",[]) == [Cargo.CRATES[0]] and Cargo.carrying_token(encounter.state) == Cargo.CRATES[1] and not Save.setting(Quest.LEGACY_FRIENDS,[]).has(Cargo.JOB) and encounter.crates.size() == 1,"mino_native_carry_not_delivery")
		if _check(RunSave.save(w),"mino_native_suspend"):
			var snapshot: Dictionary = RunSave.info()
			_check(Cargo.snapshot_matches(encounter.state,snapshot,"orc") and snapshot.get("offline_party",[]).is_empty(),"mino_native_separate_snapshot")
		Save.flush()
	_finish()


func _locked_schedule() -> void:
	# Deliberately load the locked native stage on a disposable save to
	# prove the managed runtime refuses it. This is NOT an unlock fixture.
	if not _check(Save._name == "profile_offline_test" and OS.get_cmdline_user_args().has("--friend-schedule-qa"),"orc_locked_scope"):
		return
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	var original: Dictionary = Bonds.migrate(Save.setting(Quest.KEY,{}),Save.setting(Quest.LEGACY_FRIENDS,[]))
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	w.enter_town("mage")
	await _wait(0.5)
	w.coop_classes.clear()
	if not _check(not w.is_stage_unlocked("orc") and w.is_stage_exported("orc"),"orc_locked_native_gate"):
		return
	w.training = false
	w.festival_mode = false
	w.set_stage("orc")
	w.start_run("mage")
	var deadline: int = Time.get_ticks_msec() + 25000
	var runtime: Node = null
	while Time.get_ticks_msec() < deadline:
		runtime = w.get_node_or_null("SVVW45Runtime")
		if is_instance_valid(runtime) and str(runtime.get("status")) == "skipped":
			break
		await get_tree().process_frame
	w.autopilot = false
	_check(is_instance_valid(runtime) and runtime.get("reason") == "not_ordinary_unlocked_adventure" and runtime.get("adapter") == null,"orc_locked_managed_runtime_rejects")
	_check(Quest.same(Bonds.migrate(Save.setting(Quest.KEY,{}),Save.setting(Quest.LEGACY_FRIENDS,[])),original) and w.heroes.size() == 1,"orc_locked_no_guest_or_relationship_write")
