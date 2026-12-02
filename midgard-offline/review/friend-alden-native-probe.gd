extends Node
## Actual native combat and disk resume. Only player placement is fixture
## control; native AI/combat creates the deaths. Never set enemy HP/die().
const Defense = preload("res://addons/svv_offline/friend_alden_quest.gd")
const Alden = preload("res://addons/svv_offline/friend_alden_native.gd")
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
	_check(false,"alden_native_watchdog")
	_finish()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,true,false,true).timeout

func _ready_wave(w: World, encounter, expected: int) -> bool:
	w.autopilot = false
	w.player.global_position = encounter.center
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and encounter.phase == "defense" and w.running and encounter.tracker.hold < Defense.HOLD_SECONDS:
		await get_tree().process_frame
	if not _check(encounter.phase == "defense" and encounter.tracker.wave == expected and encounter.tracker.hold >= Defense.HOLD_SECONDS and encounter.targets.is_empty(), "alden_native_zone_hold" if expected == 1 else "alden_native_zone_hold_" + str(expected)):
		print("W45_NATIVE_QA REASON ",encounter.reason)
		return false
	encounter.interact()
	return _check(Defense.record(encounter.state).get("wave_open",false) and not encounter.targets.is_empty(), "alden_native_wave_started_" + str(expected))

func _fight(w: World, encounter, label: String) -> bool:
	var initial: int = encounter.targets.size()
	var wave: int = encounter.tracker.wave
	w.autopilot = true
	Engine.time_scale = 2.0
	var deadline: int = Time.get_ticks_msec() + 45000
	var reposition_count := 0
	var guard_before: int = int(encounter.guest.get_meta("svv_w45_guard_steers",0))
	# QA player movement driver only: autopilot can chase unrelated
	# mobs outside the defense zone. Return player to the verified
	# center before the boundary, without moving Alden or any enemy,
	# changing HP, relaxing the radius or granting progress.
	while Time.get_ticks_msec() < deadline and encounter.phase == "defense" and not encounter.targets.is_empty() and w.running and not w.player.downed:
		if w.player.global_position.distance_to(encounter.center) > Defense.RADIUS - 4.0:
			w.player.global_position = encounter.center
			reposition_count += 1
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	var row: Dictionary = Defense.record(encounter.state)
	print("W45_NATIVE_QA ALDEN_COMBAT ",JSON.stringify({"wave":wave,"initial_targets":initial,"remaining_spawned":encounter.targets.size(),"cleared":row.get("cleared",-1),"killed":row.get("killed",[]),"phase":encounter.phase,"reason":encounter.reason,"failure_evidence":encounter.failure_evidence,"qa_player_repositions":reposition_count,"guard_steers":int(encounter.guest.get_meta("svv_w45_guard_steers",0))-guard_before}))
	return _check(initial > 0 and encounter.targets.is_empty() and encounter.phase in ["defense","friend"],label)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _check(Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--alden-native-qa") and args.has("--alden-direct-map-fixture"),"alden_native_isolated"):
		_finish()
		return
	var lineup := Defense.native_lineup(GameData.STAGES,GameData.MONSTERS)
	if not _check(lineup == {"scout":"orc_baby","raider":"orc_lady","commander":"orc_zombie"},"alden_native_actual_lineup"):
		print("W45_NATIVE_QA ALDEN_LINEUP ",JSON.stringify(lineup))
		_finish()
		return
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY,{}),Save.setting(Quest.LEGACY_FRIENDS,[]))
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var encounter = Alden.new()
	add_child(encounter)
	var resume: bool = args.has("--alden-resume-qa")
	if resume:
		var progress: Dictionary = Defense.record(state)
		if not _check(RunSave.exists() and progress.get("wave_open",false) and progress.get("cleared",-1) == 0 and Defense.remaining_targets(state).size() == 1,"alden_native_restart_disk"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		if not _check(Defense.snapshot_matches(state,snapshot,"orc") and snapshot.get("offline_party",[]).is_empty(),"alden_native_restart_snapshot"):
			_finish()
			return
		if not _check(RunSave.resume(w),"alden_native_resume_original_run"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		var wrong: Dictionary = snapshot.duplicate(true)
		wrong[Defense.SNAPSHOT_KEY]["serial"] = 99
		_check(not encounter.restore_guest(w,wrong,true) and w.heroes.size() == 1,"alden_native_wrong_serial_rejected")
		if not _check(encounter.restore_guest(w,snapshot,true) and encounter.targets.size() == 1 and encounter.tracker.wave == 1 and encounter.tracker.hold == 0.0,"alden_native_resume_one_missing_target"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		var saved: Dictionary = snapshot[Defense.SNAPSHOT_KEY]["hero"]
		_check(encounter.guest.class_id == Defense.JOB and encounter.guest.input is HeroInput.BotHero and is_equal_approx(encounter.guest.hp,float(saved["offline_hp"])) and encounter.guest.level == int(saved.get("level",-1)),"alden_native_restore_hp_level")
		_check(not encounter.restore_guest(w,snapshot,true) and w.heroes.size() == 2,"alden_native_restore_replay_rejected")
		if not await _fight(w,encounter,"alden_native_remaining_first_death"):
			_finish()
			return
		if not _check(Defense.record(encounter.state).get("cleared",-1) == 1 and not Defense.record(encounter.state).get("wave_open",true),"alden_native_first_wave_clear"):
			_finish()
			return
		for wave in [2,3]:
			if not await _ready_wave(w,encounter,wave):
				_finish()
				return
			if not _check(encounter.targets.size() == 3,"alden_native_wave_three_targets_" + str(wave)):
				_finish()
				return
			if not await _fight(w,encounter,"alden_native_real_deaths_" + str(wave)):
				_finish()
				return
			if not _check(Defense.record(encounter.state).get("cleared",-1) == wave,"alden_native_second_wave_clear" if wave == 2 else "alden_native_third_wave_clear"):
				_finish()
				return
			if wave == 2:
				_check(not Save.setting(Quest.LEGACY_FRIENDS,[]).has(Defense.JOB) and Bonds.hearts(encounter.state,Defense.JOB) == 1,"alden_native_two_waves_not_friend")
		Save.flush()
		_check(encounter.phase == "friend" and Defense.record(Save.setting(Quest.KEY,{})).get("delivered",false) and Save.setting(Quest.LEGACY_FRIENDS,[]).count(Defense.JOB) == 1 and Bonds.hearts(encounter.state,Defense.JOB) == 2 and Save.setting("svv_offline_party",[]).is_empty(),"alden_native_completion_persistent")
		_check(RunSave.save(w) and Defense.snapshot_matches(encounter.state,RunSave.info(),"orc"),"alden_native_completed_snapshot")
	else:
		if not _check(not RunSave.exists() and state["active_run"].is_empty(),"alden_native_fresh_profile"):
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
		if not _check(w.running and is_instance_valid(w.player) and w.map != null and not get_tree().paused and w.is_stage_exported("orc") and str(w.map.map_name) == "gef_fild14","alden_native_direct_map"):
			_finish()
			return
		print("W45_NATIVE_QA ALDEN_MAP ",JSON.stringify({"native_unlocked":w.is_stage_unlocked("orc"),"fixture":true}))
		if not _check(encounter.begin(w,1,true) and is_instance_valid(encounter.npc) and encounter.npc.sprite is Sprite3D and encounter.npc.sprite.texture != null,"alden_native_composed_sprite"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1,"alden_native_distant_meet_rejected")
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "defense" and is_instance_valid(encounter.zone) and w.heroes.size() == 2 and encounter.guest.class_id == Defense.JOB and encounter.guest.input is HeroInput.BotHero and Bonds.hearts(encounter.state,Defense.JOB) == 1,"alden_native_guest_identity"):
			print("W45_NATIVE_QA REASON ",encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(encounter.targets.is_empty() and not Defense.record(encounter.state).get("wave_open",true),"alden_native_no_instant_wave")
		if not await _ready_wave(w,encounter,1):
			_finish()
			return
		if not _check(encounter.targets.size() == 1 and Defense.remaining_targets(encounter.state).size() == 2,"alden_native_partial_spawn_fixture"):
			_finish()
			return
		if not await _fight(w,encounter,"alden_native_first_real_death"):
			_finish()
			return
		if not _check(Defense.remaining_targets(encounter.state).size() == 1 and Defense.record(encounter.state).get("cleared",-1) == 0,"alden_native_partial_wave_progress"):
			_finish()
			return
		if _check(RunSave.save(w),"alden_native_suspend"):
			var snapshot: Dictionary = RunSave.info()
			_check(Defense.snapshot_matches(encounter.state,snapshot,"orc") and snapshot.get("offline_party",[]).is_empty() and not Save.setting(Quest.LEGACY_FRIENDS,[]).has(Defense.JOB),"alden_native_separate_snapshot")
		Save.flush()
	_finish()
