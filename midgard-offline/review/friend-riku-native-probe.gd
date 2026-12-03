extends Node
## Native objects and combat in two independent disposable processes.
## Player placement is QA only. Real guest navigation and enemy death.
const Relic = preload("res://addons/svv_offline/friend_riku_quest.gd")
const Riku = preload("res://addons/svv_offline/friend_riku_native.gd")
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
	Engine.time_scale = 1.0
	print("W45_NATIVE_QA COMPLETE errors=",errors)
	get_tree().quit(0 if errors == 0 else 1)

func _watchdog() -> void:
	_check(false,"riku_native_watchdog")
	_finish()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,true,false,true).timeout

func _approach(w: World, encounter, event: String, token: String) -> bool:
	var node: Variant = encounter.sites.get(token)
	if not is_instance_valid(node):
		return false
	var target: Vector3 = node.global_position
	w.autopilot = false
	w.player.global_position = target
	var deadline: int = Time.get_ticks_msec() + 20000
	var kind := "tablet" if event == "clue" else event
	while Time.get_ticks_msec() < deadline and encounter.phase == "relic" and w.running and not w.player.downed:
		if not is_instance_valid(node):
			return false
		if encounter._nearest_token() == token and Relic.interaction_ready(encounter._evidence(node,kind,token),event,encounter.serial,encounter.stage,token):
			encounter.interact()
			return encounter.phase in ["relic","friend"] and encounter.feedback in [event,"seal_reset","seal_open"]
		await get_tree().process_frame
	print("W45_NATIVE_QA RIKU_APPROACH ",JSON.stringify({"event":event,"token":token,"phase":encounter.phase,"reason":encounter.reason,"player_distance":w.player.global_position.distance_to(target),"guest_distance":encounter.guest.global_position.distance_to(target) if is_instance_valid(encounter.guest) else -1.0}))
	return false

func _fight(w: World, encounter) -> bool:
	w.player.global_position = encounter.center
	w.autopilot = true
	Engine.time_scale = 2.0
	var deadline: int = Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline and encounter.phase == "relic" and Relic.objective(encounter.state) == "guardian" and w.running and not w.player.downed:
		if w.player.global_position.distance_to(encounter.center) > Relic.GUARD_RADIUS - 4.0:
			w.player.global_position = encounter.center
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	await get_tree().process_frame
	print("W45_NATIVE_QA RIKU_COMBAT ",JSON.stringify({"phase":encounter.phase,"objective":Relic.objective(encounter.state),"reason":encounter.reason}))
	return encounter.phase == "relic" and Relic.record(encounter.state).get("guardian_defeated",false) and encounter.sites.has(Relic.CHEST)

func _managed_adapter(w: World, expected_phase: String) -> Variant:
	var deadline: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		var runtime: Node = w.get_node_or_null("SVVW45Runtime")
		if is_instance_valid(runtime):
			var adapter: Variant = runtime.get("adapter")
			var decision: Dictionary = runtime.get("decision")
			if is_instance_valid(adapter) and adapter.get("phase") == expected_phase and adapter.get("managed_schedule") == true and not adapter.get("direct_fixture") and decision.get("job") == Relic.JOB and decision.get("stage") == Relic.STAGE and w.is_stage_unlocked(Relic.STAGE):
				return adapter
			if runtime.get("status") == "skipped":
				print("W45_NATIVE_QA REASON ",runtime.get("reason"))
				break
		await get_tree().process_frame
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var managed: bool = args.has("--riku-managed-fixture") and args.has("--friend-schedule-qa") and not args.has("--riku-direct-map-fixture")
	if not _check(Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--riku-native-qa") and (managed or args.has("--riku-direct-map-fixture")),"riku_native_isolated"):
		_finish()
		return
	if not _check(Relic.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS),"riku_native_actual_contract"):
		_finish()
		return
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY,{}),Save.setting(Quest.LEGACY_FRIENDS,[]))
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var encounter: Variant = null
	if not managed:
		encounter = Riku.new()
		add_child(encounter)
	if args.has("--riku-resume-qa"):
		var row: Dictionary = Relic.record(state)
		if not _check(RunSave.exists() and row.get("prefix",[]) == [Relic.ORDER[0]] and Relic.objective(state) == "seal","riku_native_restart_disk"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		if not _check(Relic.snapshot_matches(state,snapshot,Relic.STAGE) and snapshot.get("offline_party",[]).is_empty(),"riku_native_restart_snapshot"):
			_finish()
			return
		if not _check(RunSave.resume(w),"riku_native_resume_original_run"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		var restored := false
		if managed:
			encounter = await _managed_adapter(w,"relic")
			restored = is_instance_valid(encounter)
			var runtime: Node = w.get_node_or_null("SVVW45Runtime")
			if not _check(restored and is_instance_valid(runtime) and Quest.same(runtime.get("decision"),snapshot.get("svv_w45_schedule",{})),"riku_managed_same_decision_resume"):
				_finish()
				return
		else:
			var wrong: Dictionary = snapshot.duplicate(true)
			wrong[Relic.SNAPSHOT_KEY]["relic"]["prefix"] = []
			_check(not encounter.restore_guest(w,wrong,true) and w.heroes.size() == 1,"riku_native_stale_prefix_snapshot_rejected")
			restored = encounter.restore_guest(w,snapshot,true)
		if not _check(restored and encounter.sites.size() == 3 and not is_instance_valid(encounter.guardian) and w.heroes.size() == 2 and encounter.guest.class_id == Relic.JOB and encounter.guest.input is HeroInput.BotHero,"riku_native_restored_seals_guest"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		var saved: Dictionary = snapshot[Relic.SNAPSHOT_KEY]["hero"]
		_check(is_equal_approx(encounter.guest.hp,float(saved["offline_hp"])) and encounter.guest.level == int(saved.get("level",-1)),"riku_native_restored_hp_level")
		_check(not encounter.restore_guest(w,snapshot,not managed) and w.heroes.size() == 2,"riku_native_no_duplicate_guest")
		for token in Relic.ORDER.slice(1):
			if not _check(await _approach(w,encounter,"seal",token),"riku_native_resume_" + str(token)):
				_finish()
				return
		if not _check(Relic.objective(encounter.state) == "guardian" and is_instance_valid(encounter.guardian) and is_instance_valid(encounter.chamber) and encounter.guardian.hp > 0.0 and encounter.sites.is_empty(),"riku_native_guardian_spawned_after_seals"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		if not _check(await _fight(w,encounter),"riku_native_real_guardian_death"):
			_finish()
			return
		_check(not Save.setting(Quest.LEGACY_FRIENDS,[]).has(Relic.JOB) and Bonds.hearts(encounter.state,Relic.JOB) == 1,"riku_native_guardian_not_recruitment")
		if not _check(await _approach(w,encounter,"chest",Relic.CHEST) and encounter.phase == "friend","riku_native_final_chest"):
			_finish()
			return
		Save.flush()
		Save.load_profile()
		_check(Relic.record(Save.setting(Quest.KEY,{})).get("delivered",false) and Save.setting(Quest.LEGACY_FRIENDS,[]).count(Relic.JOB) == 1 and Bonds.hearts(encounter.state,Relic.JOB) == 2 and Save.setting("svv_offline_party",[]).is_empty() and encounter.sites.is_empty(),"riku_native_completion_persistent")
		_check(RunSave.save(w) and Relic.snapshot_matches(encounter.state,RunSave.info(),Relic.STAGE),"riku_native_completed_snapshot")
		if managed:
			_check(Quest.same(RunSave.info().get("svv_w45_schedule",{}),snapshot.get("svv_w45_schedule",{})) and Bonds.hearts(encounter.state,Relic.JOB) == 2 and encounter.phase == "friend","riku_managed_completed_snapshot")
	else:
		if not _check(not RunSave.exists() and state["active_run"].is_empty(),"riku_native_fresh_profile"):
			_finish()
			return
		w.enter_town("mage")
		await _wait(0.5)
		w.coop_classes.clear()
		w.training = false
		w.festival_mode = false
		w.set_stage(Relic.STAGE)
		w.start_run("mage")
		var deadline: int = Time.get_ticks_msec() + 25000
		while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
			await get_tree().process_frame
		w.autopilot = false
		if not _check(w.running and is_instance_valid(w.player) and w.map != null and not get_tree().paused and w.is_stage_exported(Relic.STAGE) and str(w.map.map_name) == "moc_pryd03","riku_native_direct_map"):
			_finish()
			return
		print("W45_NATIVE_QA RIKU_MAP ",JSON.stringify({"native_unlocked":w.is_stage_unlocked(Relic.STAGE),"fixture":not managed}))
		var started := false
		if managed:
			encounter = await _managed_adapter(w,"waiting")
			started = is_instance_valid(encounter)
			if not _check(started and Bonds.hearts(encounter.state,Relic.JOB) == 0 and w.heroes.size() == 1,"riku_managed_native_selection"):
				_finish()
				return
		else:
			started = encounter.begin(w,1,true)
		if not _check(started and is_instance_valid(encounter.npc) and encounter.npc.sprite is Sprite3D and encounter.npc.sprite.texture != null,"riku_native_composed_sprite"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1,"riku_native_distant_meet_rejected")
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "relic" and w.heroes.size() == 2 and encounter.guest.class_id == Relic.JOB and encounter.guest.input is HeroInput.BotHero and encounter.sites.size() == 3 and Relic.objective(encounter.state) == "clue","riku_native_guest_and_tablets"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(Relic.known_clues(encounter.state).is_empty(),"riku_native_distant_tablet_rejected")
		for token in ["riku_tablet_star","riku_tablet_moon","riku_tablet_sun"]:
			if not _check(await _approach(w,encounter,"clue",token),"riku_native_read_" + token):
				_finish()
				return
		if not _check(Relic.known_clues(encounter.state).size() == 3 and Relic.objective(encounter.state) == "seal" and encounter.sites.size() == 3 and not is_instance_valid(encounter.guardian),"riku_native_all_clues"):
			_finish()
			return
		if not _check(await _approach(w,encounter,"seal",Relic.ORDER[0]),"riku_native_initial_correct_seal"):
			_finish()
			return
		if not _check(await _approach(w,encounter,"seal",Relic.ORDER[2]) and encounter.feedback == "seal_reset" and Relic.record(encounter.state).prefix.is_empty() and Relic.known_clues(encounter.state).size() == 3,"riku_native_wrong_seal_resets"):
			_finish()
			return
		if not _check(await _approach(w,encounter,"seal",Relic.ORDER[0]) and Relic.record(encounter.state).prefix == [Relic.ORDER[0]],"riku_native_partial_seal"):
			_finish()
			return
		if _check(RunSave.save(w),"riku_native_suspend"):
			var snapshot: Dictionary = RunSave.info()
			_check(Relic.snapshot_matches(encounter.state,snapshot,Relic.STAGE) and snapshot.get("offline_party",[]).is_empty() and not Save.setting(Quest.LEGACY_FRIENDS,[]).has(Relic.JOB),"riku_native_separate_snapshot")
			if managed:
				_check(snapshot.get("svv_w45_schedule",{}).get("job") == Relic.JOB and snapshot.get("svv_w45_schedule",{}).get("serial") == encounter.serial,"riku_managed_save_bound_choice")
		Save.flush()
	_finish()
