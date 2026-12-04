extends Node
## Native ring, actual guest and Heater combat, two disposable processes.
## QA places only the player at validated map points to exercise the
## time/position gates. Not a proof of manual movement accessibility.
const Trial = preload("res://addons/svv_offline/friend_haneul_quest.gd")
const Haneul = preload("res://addons/svv_offline/friend_haneul_native.gd")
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
	get_tree().paused = false
	print("W45_NATIVE_QA COMPLETE errors=",errors)
	get_tree().quit(0 if errors == 0 else 1)

func _watchdog() -> void:
	_check(false,"haneul_native_watchdog")
	_finish()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,true,false,true).timeout

func _arm(w: World, encounter) -> bool:
	w.autopilot = false
	w.player.global_position = encounter.center
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and encounter.phase == "martial" and w.running and not w.player.downed:
		if encounter._arm():
			return encounter.reaction.valid and encounter.reaction.elapsed == 0.0 and not Trial.record(encounter.state).pulse_id.is_empty() and encounter.guest.global_position.distance_to(encounter.center) <= 4.0
		await get_tree().process_frame
	print("W45_NATIVE_QA REASON ",encounter.reason)
	return false

func _safe_point(encounter) -> Variant:
	for retry in range(24):
		var at: Variant = encounter._point_near(encounter.center,6.0+float(retry%3))
		if at is Vector3 and at.distance_to(encounter.center) >= Trial.SAFE_RADIUS+0.25 and at.distance_to(encounter.center) <= 9.0:
			return at
	return null

func _drill(w: World, encounter, safe: bool, pause_test: bool = false) -> bool:
	var previous: int = Trial.record(encounter.state).dodges
	var at: Variant = _safe_point(encounter) if safe else encounter.center
	if not at is Vector3 or not await _arm(w,encounter):
		return false
	if pause_test:
		get_tree().paused = true
		var elapsed: float = encounter.reaction.elapsed
		await _wait(0.5)
		var held: bool = encounter.reaction.valid and is_equal_approx(encounter.reaction.elapsed,elapsed) and Trial.record(encounter.state).dodges == previous
		get_tree().paused = false
		_check(held,"haneul_native_pause_freezes_clock")
	# Real adapter samples active simulation positions, not fabricated
	# evidence. QA controls player placement only, never guest movement.
	w.player.global_position = at
	var deadline: int = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline and encounter.phase == "martial" and not Trial.record(encounter.state).pulse_id.is_empty() and w.running:
		await get_tree().process_frame
	var row: Dictionary = Trial.record(encounter.state)
	print("W45_NATIVE_QA HANEUL_DRILL ",JSON.stringify({"safe_requested":safe,"phase":encounter.phase,"feedback":encounter.feedback,"record":row,"reason":encounter.reason}))
	return encounter.phase == "martial" and row.pulse_id.is_empty() and row.dodges == previous+(1 if safe else 0) and encounter.feedback == ("dodge_pass" if safe else "dodge_retry")

func _fight(w: World, encounter) -> bool:
	w.player.global_position = encounter.center
	w.autopilot = true
	Engine.time_scale = 2.0
	var deadline: int = Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline and encounter.phase == "martial" and Trial.objective(encounter.state) == "spar" and w.running and not w.player.downed:
		if w.player.global_position.distance_to(encounter.center) > Trial.SPAR_RADIUS-4.0:
			w.player.global_position = encounter.center
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	await get_tree().process_frame
	print("W45_NATIVE_QA HANEUL_SPAR ",JSON.stringify({"phase":encounter.phase,"objective":Trial.objective(encounter.state),"reason":encounter.reason}))
	return encounter.phase == "martial" and Trial.objective(encounter.state) == "report" and not is_instance_valid(encounter.foe)

func _managed_adapter(w: World, expected: String) -> Haneul:
	var deadline := Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline:
		for child in w.get_children():
			if not child.has_method("snapshot_decision") or not child.has_method("_start_decision"):
				continue
			var adapter: Variant = child.get("adapter")
			var decision: Dictionary = child.get("decision")
			if is_instance_valid(adapter) and adapter is Haneul and adapter.phase == expected and adapter.managed_schedule and decision.get("job") == Trial.JOB:
				return adapter
		await get_tree().process_frame
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var managed := args.has("--haneul-managed-fixture") and args.has("--friend-schedule-qa") and not args.has("--haneul-direct-map-fixture")
	if not _check(Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--haneul-native-qa") and (managed or args.has("--haneul-direct-map-fixture")),"haneul_native_isolated"):
		_finish()
		return
	if not _check(Trial.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS),"haneul_native_actual_contract"):
		_finish()
		return
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY,{}),Save.setting(Quest.LEGACY_FRIENDS,[]))
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var encounter: Haneul
	if not managed:
		encounter = Haneul.new()
		add_child(encounter)
	if args.has("--haneul-resume-qa"):
		var row: Dictionary = Trial.record(state)
		if not _check(RunSave.exists() and row.dodges == 1 and row.attempt == 3 and not row.pulse_id.is_empty(),"haneul_native_restart_disk"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		if not _check(Trial.snapshot_matches(state,snapshot,Trial.STAGE) and snapshot.get("offline_party",[]).is_empty(),"haneul_native_restart_snapshot"):
			_finish()
			return
		if not _check(RunSave.resume(w),"haneul_native_resume_original_run"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		var restored := false
		if managed:
			encounter = await _managed_adapter(w,"martial")
			restored = is_instance_valid(encounter) and Quest.same(RunSave.info().get("svv_w45_schedule",{}),snapshot.get("svv_w45_schedule",{}))
			_check(restored,"haneul_managed_same_decision_resume")
		else:
			var wrong: Dictionary = snapshot.duplicate(true)
			wrong[Trial.SNAPSHOT_KEY]["martial"]["pulse_id"] = "999"
			_check(not encounter.restore_guest(w,wrong,true) and w.heroes.size() == 1,"haneul_native_wrong_pulse_snapshot_rejected")
			restored = encounter.restore_guest(w,snapshot,true)
		if not _check(restored and encounter.resumed_cancelled and Trial.record(encounter.state).dodges == 1 and Trial.record(encounter.state).attempt == 3 and Trial.record(encounter.state).pulse_id.is_empty() and not encounter.reaction.valid and is_instance_valid(encounter.ring) and not is_instance_valid(encounter.foe) and Trial.snapshot_matches(encounter.state,RunSave.info(),Trial.STAGE),"haneul_native_restore_cancels_pulse"):
			if is_instance_valid(encounter):
				print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		var saved: Dictionary = snapshot[Trial.SNAPSHOT_KEY]["hero"]
		_check(encounter.guest.class_id == Trial.JOB and encounter.guest.input is HeroInput.BotHero and is_equal_approx(encounter.guest.hp,float(saved["offline_hp"])) and encounter.guest.level == int(saved.get("level",-1)),"haneul_native_restored_identity_hp")
		_check(not encounter.restore_guest(w,snapshot,true) and w.heroes.size() == 2,"haneul_native_no_duplicate_guest")
		if not _check(await _drill(w,encounter,true) and Trial.record(encounter.state).dodges == 2,"haneul_native_second_dodge"):
			_finish()
			return
		var third_dodge := false
		for retry in range(3):
			third_dodge = await _drill(w,encounter,true)
			if third_dodge or encounter.feedback != "pulse_retry" or Trial.record(encounter.state).dodges != 2:
				break
		if not _check(third_dodge and Trial.objective(encounter.state) == "spar" and is_instance_valid(encounter.foe) and encounter.foe.hp > 0.0 and encounter._ring_valid("spar"),"haneul_native_third_dodge_spawns_foe"):
			_finish()
			return
		if not _check(await _fight(w,encounter),"haneul_native_real_spar_death"):
			_finish()
			return
		_check(not Save.setting(Quest.LEGACY_FRIENDS,[]).has(Trial.JOB) and Bonds.hearts(encounter.state,Trial.JOB) == 1,"haneul_native_spar_not_recruitment")
		w.player.global_position = encounter.guest.global_position
		encounter.interact()
		if not _check(encounter.phase == "friend" and Trial.record(encounter.state).delivered,"haneul_native_final_report"):
			_finish()
			return
		Save.flush()
		Save.load_profile()
		_check(Trial.record(Save.setting(Quest.KEY,{})).get("delivered",false) and Save.setting(Quest.LEGACY_FRIENDS,[]).count(Trial.JOB) == 1 and Bonds.hearts(encounter.state,Trial.JOB) == 2 and Save.setting("svv_offline_party",[]).is_empty(),"haneul_native_completion_persistent")
		_check(RunSave.save(w) and Trial.snapshot_matches(encounter.state,RunSave.info(),Trial.STAGE),"haneul_native_completed_snapshot")
		if managed:
			_check(Quest.same(RunSave.info().get("svv_w45_schedule",{}),snapshot.get("svv_w45_schedule",{})),"haneul_managed_completed_snapshot")
	else:
		if not _check(not RunSave.exists() and state["active_run"].is_empty(),"haneul_native_fresh_profile"):
			_finish()
			return
		w.enter_town("mage")
		await _wait(0.5)
		w.coop_classes.clear()
		w.training = false
		w.festival_mode = false
		if managed and not w.is_stage_unlocked(Trial.STAGE):
			var prerequisite: Variant = GameData.STAGES[Trial.STAGE].get("unlock","")
			if not _check(prerequisite is String and GameData.STAGES.has(prerequisite) and prerequisite != Trial.STAGE,"haneul_managed_unlock_fixture_contract"):
				_finish()
				return
			Save.clear_stage(str(prerequisite))
			Save.flush()
		if managed and not _check(w.is_stage_unlocked(Trial.STAGE),"haneul_managed_unlocked_native"):
			_finish()
			return
		w.set_stage(Trial.STAGE)
		w.start_run("mage")
		var deadline: int = Time.get_ticks_msec() + 25000
		while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
			await get_tree().process_frame
		w.autopilot = false
		if not _check(w.running and is_instance_valid(w.player) and w.map != null and not get_tree().paused and w.is_stage_exported(Trial.STAGE) and str(w.map.map_name) == "tur_dun02","haneul_native_direct_map"):
			_finish()
			return
		print("W45_NATIVE_QA HANEUL_MAP ",JSON.stringify({"native_unlocked":w.is_stage_unlocked(Trial.STAGE),"fixture":true}))
		var started := false
		if managed:
			encounter = await _managed_adapter(w,"waiting")
			started = is_instance_valid(encounter)
			_check(started and w.heroes.size() == 1 and Bonds.hearts(encounter.state,Trial.JOB) == 0,"haneul_managed_native_selection")
		else:
			started = encounter.begin(w,1,true)
		if not _check(started and is_instance_valid(encounter.npc) and encounter.npc.sprite is Sprite3D and encounter.npc.sprite.texture != null,"haneul_native_composed_sprite"):
			if is_instance_valid(encounter):
				print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1,"haneul_native_distant_meet_rejected")
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "martial" and w.heroes.size() == 2 and encounter.guest.class_id == Trial.JOB and encounter.guest.input is HeroInput.BotHero and encounter._ring_valid("reaction") and not is_instance_valid(encounter.foe) and Bonds.hearts(encounter.state,Trial.JOB) == 1,"haneul_native_guest_ring"):
			_finish()
			return
		var far: Variant = _safe_point(encounter)
		if not _check(far is Vector3,"haneul_native_safe_point"):
			_finish()
			return
		w.player.global_position = far
		_check(not encounter._arm() and Trial.record(encounter.state).attempt == 0,"haneul_native_outside_arm_rejected")
		if not _check(await _drill(w,encounter,false) and Trial.record(encounter.state).dodges == 0,"haneul_native_failed_dodge"):
			_finish()
			return
		if not _check(await _drill(w,encounter,true,true) and Trial.record(encounter.state).dodges == 1,"haneul_native_first_dodge"):
			_finish()
			return
		if not _check(await _arm(w,encounter),"haneul_native_arm_before_save"):
			_finish()
			return
		if _check(RunSave.save(w),"haneul_native_suspend_active_pulse"):
			var snapshot: Dictionary = RunSave.info()
			_check(Trial.snapshot_matches(encounter.state,snapshot,Trial.STAGE) and snapshot.get("offline_party",[]).is_empty() and not Trial.record(encounter.state).pulse_id.is_empty(),"haneul_native_separate_snapshot")
			if managed:
				_check(snapshot.get("svv_w45_schedule",{}).get("job") == Trial.JOB and int(snapshot.get("svv_w45_schedule",{}).get("serial",0)) == encounter.serial,"haneul_managed_save_bound_choice")
		Save.flush()
	_finish()
