extends Node
## Real original-client Nao probe. Only the test driver may reposition the
## player at a native point. The guest is never repositioned or granted credit;
## the live BotHero and actual frame/position tracker must earn each arrival.
const Escort = preload("res://addons/svv_offline/friend_nao_quest.gd")
const Tracker = preload("res://addons/svv_offline/friend_nao_escort_tracker.gd")
const Nao = preload("res://addons/svv_offline/friend_nao_native.gd")
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
const Quest = preload("res://addons/svv_offline/friend_mira_quest.gd")
const Scheduler = preload("res://addons/svv_offline/friend_encounter_scheduler.gd")
var errors := 0

func _ready() -> void:
	get_tree().create_timer(240.0, true, false, true).timeout.connect(_watchdog)
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	print("W45_NATIVE_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1
	return ok

func _finish() -> void:
	print("W45_NATIVE_QA COMPLETE errors=", errors)
	get_tree().quit(0 if errors == 0 else 1)

func _watchdog() -> void:
	_check(false, "nao_native_watchdog")
	_finish()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _reach(w: World, encounter, label: String) -> bool:
	var remaining: int = Escort.remaining(encounter.state).size()
	if remaining < 1 or not is_instance_valid(encounter.waypoint) or not is_instance_valid(encounter.guest):
		return _check(false, label)
	var at: Vector3 = encounter.waypoint.global_position
	var start: Vector3 = encounter.guest.global_position
	# QA player placement only. No teleport or input mutation of the guest.
	w.player.global_position = at
	var immediate: bool = Escort.remaining(encounter.state).size() == remaining
	_check(immediate, label + "_player_alone_no_instant_credit")
	var deadline: int = Time.get_ticks_msec() + 45000
	var closest: float = start.distance_to(at)
	var movement: float = 0.0
	var guard_before: int = int(encounter.guest.get_meta("svv_w45_guard_steers",0))
	var min_player_distance: float = w.player.global_position.distance_to(at)
	var max_hold: float = 0.0
	var previous: Vector3 = start
	while Time.get_ticks_msec() < deadline and encounter.phase == "escort" and Escort.remaining(encounter.state).size() == remaining and w.running and not w.player.downed:
		await get_tree().process_frame
		if not is_instance_valid(encounter.guest):
			break
		var now: Vector3 = encounter.guest.global_position
		movement += now.distance_to(previous)
		previous = now
		closest = minf(closest, now.distance_to(at))
		min_player_distance = minf(min_player_distance, w.player.global_position.distance_to(at))
		max_hold = maxf(max_hold, encounter.tracker.hold)
	var advanced: bool = Escort.remaining(encounter.state).size() == remaining - 1
	print("W45_NATIVE_QA NAO_ARRIVAL ", JSON.stringify({"label":label,"advanced":advanced,"guest_start_distance":start.distance_to(at),"closest_guest_distance":closest,"min_player_distance":min_player_distance,"max_hold":max_hold,"guest_movement":movement,"guard_steers":int(encounter.guest.get_meta("svv_w45_guard_steers",0))-guard_before,"phase":encounter.phase,"reason":encounter.reason,"guest_downed":encounter.guest.downed if is_instance_valid(encounter.guest) else true}))
	return _check(advanced and movement > 0.05 and closest <= Escort.GUEST_RADIUS, label)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _check(Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--nao-native-qa"), "nao_native_isolated"):
		_finish()
		return
	if args.has("--nao-managed-fixture"):
		await _run_managed(args.has("--nao-resume-qa"))
		_finish()
		return
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY, {}), Save.setting(Quest.LEGACY_FRIENDS, []))
	if not _check(Escort.native_contract(GameData.STAGES, GameData.CLASSES), "nao_native_map_class_contract"):
		_finish()
		return
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var encounter = Nao.new()
	add_child(encounter)
	var resume: bool = args.has("--nao-resume-qa")
	var before_party: Array = Save.setting("svv_offline_party", []).duplicate()
	if resume:
		if not _check(RunSave.exists() and Escort.remaining(state).size() == 2 and Bonds.hearts(state,"novice") == 1, "nao_native_restart_disk"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		var block: Dictionary = snapshot.get(Escort.SNAPSHOT_KEY, {})
		if not _check(Escort.snapshot_matches(state, snapshot, "prontera") and snapshot.get("offline_party", []).is_empty(), "nao_native_restart_snapshot"):
			_finish()
			return
		if not _check(RunSave.resume(w), "nao_native_resume_original_route"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		var wrong: Dictionary = snapshot.duplicate(true)
		wrong[Escort.SNAPSHOT_KEY]["serial"] = 99
		_check(not encounter.restore_guest(w, wrong) and w.heroes.size() == 1, "nao_native_wrong_serial_rejected")
		if not _check(encounter.restore_guest(w, snapshot) and encounter.route.size() == 2 and encounter.tracker.token == Escort.WAYPOINTS[1] and encounter.tracker.hold == 0.0, "nao_native_remaining_route_only"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		var saved: Dictionary = block["hero"]
		var look: Dictionary = SVVCompanionTown._resolved_look("novice")
		_check(w.heroes.size() == 2 and encounter.guest.input is HeroInput.BotHero and str(encounter.guest.appearance.get("gender")) == look.get("gender") and int(encounter.guest.appearance.get("hair",-1)) == int(look.get("hair",-2)) and is_equal_approx(encounter.guest.hp,float(saved["offline_hp"])) and encounter.guest.level == int(saved.get("level",-1)), "nao_native_restored_identity_hp")
		_check(not encounter.restore_guest(w, snapshot) and w.heroes.size() == 2, "nao_native_resume_replay_rejected")
		if not await _reach(w, encounter, "nao_native_second_arrival"):
			_finish()
			return
		if not await _reach(w, encounter, "nao_native_final_arrival"):
			_finish()
			return
		_check(encounter.phase == "friend" and not is_instance_valid(encounter.waypoint) and Save.setting(Quest.LEGACY_FRIENDS, []).has("novice") and Bonds.hearts(encounter.state,"novice") == 2, "nao_native_recruits_two_hearts")
		var completed_state: Dictionary = Save.setting(Quest.KEY,{}).duplicate(true)
		_check(encounter.panel.visible and encounter.completion_notice_left > 0.0,"nao_completion_notice_initially_visible")
		# Exercise the real process with elapsed time; no quest evidence or
		# reward state is fabricated. The companion must remain in the party.
		encounter._process(encounter.COMPLETION_NOTICE_SECONDS + 0.1)
		_check(not encounter.panel.visible and encounter.phase=="friend" and is_instance_valid(encounter.guest) and w.heroes.has(encounter.guest) and Quest.same(completed_state,Save.setting(Quest.KEY,{})),"nao_completion_notice_hides_preserving_guest_and_save")
		Save.flush()
		Save.load_profile()
		_check(Escort.record(Save.setting(Quest.KEY,{})).get("delivered") == true and Save.setting(Quest.LEGACY_FRIENDS, []).has("novice") and Save.setting("svv_offline_party",[]) == before_party, "nao_native_persistent_completion")
		if _check(RunSave.save(w) and Escort.snapshot_matches(encounter.state, RunSave.info(),"prontera"), "nao_native_completed_snapshot"):
			await _invite_recruited(w, before_party)
			# The original town transition frees run_root and the guest.
			# Keep the former adapter alive for several frames and verify
			# cleanup is safe, including a repeated explicit retirement.
			await _wait(0.2)
			encounter.clear_guard()
			encounter.clear_guard()
			_check(encounter.phase == "ended" and not is_instance_valid(encounter.guest) and not encounter.is_processing(),"nao_native_town_retires_freed_guest")
	else:
		if not _check(not RunSave.exists() and state["active_run"].is_empty(), "nao_native_fresh_profile"):
			_finish()
			return
		w.enter_town("mage")
		await _wait(0.5)
		w.coop_classes.clear()
		w.training = false
		w.festival_mode = false
		w.set_stage("prontera")
		w.start_run("mage")
		var deadline: int = Time.get_ticks_msec() + 25000
		while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
			await get_tree().process_frame
		w.autopilot = false
		if not _check(w.running and is_instance_valid(w.player) and w.map != null and not get_tree().paused and w.is_stage_unlocked("prontera") and w.is_stage_exported("prontera"), "nao_native_unlocked_prontera"):
			_finish()
			return
		if not _check(encounter.begin(w,1) and is_instance_valid(encounter.npc) and encounter.npc.sprite is Sprite3D and encounter.npc.sprite.texture != null and not str(encounter.npc.get_meta("svv_friend_head","")).is_empty(), "nao_native_composed_sprite"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1, "nao_native_distant_meet_rejected")
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "escort" and w.heroes.size() == 2 and encounter.guest.input is HeroInput.BotHero and encounter.guest.class_id == Escort.NATIVE_JOB and Bonds.hearts(encounter.state,"novice") == 1, "nao_native_guest_identity"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		_check(encounter.route.size() == 3 and Tracker.route_valid(encounter.route_origin, encounter.route), "nao_native_three_distinct_map_points")
		_check(not Save.setting(Quest.LEGACY_FRIENDS, []).has("novice"), "nao_native_not_recruited_at_meet")
		# No accumulation while native menu pauses gameplay.
		get_tree().paused = true
		await _wait(0.4)
		_check(encounter.tracker.hold == 0.0, "nao_native_pause_resets_hold")
		get_tree().paused = false
		if not await _reach(w, encounter, "nao_native_first_arrival"):
			_finish()
			return
		_check(Escort.remaining(encounter.state).size() == 2 and not Save.setting(Quest.LEGACY_FRIENDS, []).has("novice") and w.coop_classes.is_empty(), "nao_native_one_point_not_friend")
		if _check(RunSave.save(w), "nao_native_suspend"):
			var snapshot: Dictionary = RunSave.info()
			_check(Escort.snapshot_matches(encounter.state, snapshot, "prontera") and snapshot.get("offline_party",[]).is_empty() and not snapshot[Escort.SNAPSHOT_KEY].has("route"), "nao_native_separate_snapshot")
		Save.flush()
	_finish()


func _invite_recruited(w: World, before_party: Array) -> void:
	# Third part of the native acceptance, only after real escort success.
	# No fixture grant of friendship or use of a fake class.
	RunSave.clear()
	w.enter_town("mage")
	await _wait(0.5)
	w.menus.show_friends()
	await _wait(0.3)
	var button: Button = null
	for child in SVVAssistant.friend_list.get_children():
		if str(child.get_meta("friend_job", "")) == Escort.JOB:
			button = child.get_meta("select_button", null) as Button
			break
	if not _check(SVVAssistant.panel.visible and is_instance_valid(button), "nao_native_recruited_journal_row"):
		return
	button.pressed.emit()
	var row: Dictionary = SVVAssistant._journal_selected()
	if not _check(row.get("native_available") == true and row.get("action") == "party" and int(row.get("hearts",0)) == 2 and not SVVAssistant.friend_action.disabled, "nao_native_recruited_invitable"):
		return
	SVVAssistant.friend_action.pressed.emit()
	await _wait(0.2)
	_check(Save.setting("svv_offline_party",[]) == [Escort.JOB] and w.coop_classes == [Escort.NATIVE_JOB] and SVVAssistant.friend_action.text == "Rời tổ đội", "nao_native_invite_canonical_save_actual_engine_id")
	SVVAssistant.friend_action.pressed.emit()
	await _wait(0.2)
	_check(Save.setting("svv_offline_party",[]) == before_party and w.coop_classes.is_empty() and Save.setting(Quest.LEGACY_FRIENDS,[]).count(Escort.JOB) == 1, "nao_native_remove_preserves_friend")
	SVVAssistant.back_button.pressed.emit()


func _run_managed(resume: bool) -> void:
	# Explicit disposable fixture: prior Mira friendship is seeded only
	# to isolate Nao's random selection. Actual encounter and escort are
	# earned through the native lifecycle, not seeded as completed.
	if not _check(OS.get_cmdline_user_args().has("--friend-schedule-qa") and Save._name == "profile_offline_test", "nao_managed_scope"):
		return
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	if not resume:
		if not _check(not RunSave.exists() and Save.setting(Quest.LEGACY_FRIENDS,[]).is_empty(), "nao_managed_fresh_fixture"):
			return
		Save.set_setting(Quest.LEGACY_FRIENDS,["acolyte"])
		Save.flush()
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY,{}),Save.setting(Quest.LEGACY_FRIENDS,[]))
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var saved_decision: Dictionary = {}
	if resume:
		if not _check(RunSave.exists() and Escort.remaining(state).size() == 2 and Bonds.hearts(state,Escort.JOB) == 1, "nao_managed_partial_disk"):
			return
		var snapshot: Dictionary = RunSave.info()
		saved_decision = snapshot.get("svv_w45_schedule",{})
		if not _check(saved_decision.get("job") == Escort.JOB and Escort.snapshot_matches(state,snapshot,"prontera"), "nao_managed_bound_snapshot"):
			return
		if not _check(RunSave.resume(w),"nao_managed_native_resume"):
			return
		w.menus.close()
		get_tree().paused = false
	else:
		w.enter_town("mage")
		await _wait(0.5)
		w.coop_classes.clear()
		w.training = false
		w.festival_mode = false
		w.set_stage("prontera")
		w.start_run("mage")
	var deadline: int = Time.get_ticks_msec() + 25000
	var runtime: Node = null
	var encounter: Variant = null
	while Time.get_ticks_msec() < deadline:
		if w.running and not get_tree().paused:
			runtime = w.get_node_or_null("SVVW45Runtime")
			if is_instance_valid(runtime):
				encounter = runtime.get("adapter")
				if is_instance_valid(encounter) and str(encounter.get("phase")) in ["waiting","escort"]:
					break
		await get_tree().process_frame
	w.autopilot = false
	if not _check(is_instance_valid(runtime) and is_instance_valid(encounter) and encounter.get("managed_schedule") == true and w.is_stage_unlocked("prontera"),"nao_managed_lifecycle_adapter"):
		print("W45_NATIVE_QA REASON ",str(runtime.get("reason")) if is_instance_valid(runtime) else "runtime_missing")
		return
	var decision: Dictionary = runtime.get("decision")
	if not _check(decision.get("job") == Escort.JOB and decision.get("stage") == "prontera", "nao_managed_persisted_selection"):
		return
	if resume:
		if not _check(Quest.same(decision,saved_decision) and encounter.phase == "escort" and encounter.route.size() == 2 and w.heroes.size() == 2,"nao_managed_same_choice_and_guest"):
			return
		if not await _reach(w,encounter,"nao_managed_second_arrival"):
			return
		if not await _reach(w,encounter,"nao_managed_final_arrival"):
			return
		_check(encounter.phase == "friend" and Bonds.hearts(encounter.state,Escort.JOB) == 2 and Save.setting(Quest.LEGACY_FRIENDS,[]).count(Escort.JOB) == 1,"nao_managed_recruits")
		var completed_state: Dictionary = Save.setting(Quest.KEY,{}).duplicate(true)
		_check(encounter.panel.visible and encounter.completion_notice_left > 0.0,"nao_managed_completion_notice_visible")
		encounter._process(encounter.COMPLETION_NOTICE_SECONDS + 0.1)
		_check(not encounter.panel.visible and encounter.phase=="friend" and is_instance_valid(encounter.guest) and w.heroes.has(encounter.guest) and Quest.same(completed_state,Save.setting(Quest.KEY,{})),"nao_managed_notice_hides_preserving_guest_and_save")
		_check(RunSave.save(w) and Quest.same(RunSave.info().get("svv_w45_schedule",{}),decision) and Escort.snapshot_matches(encounter.state,RunSave.info(),"prontera"),"nao_managed_completed_snapshot")
	else:
		if not _check(encounter.phase == "waiting" and Bonds.hearts(encounter.state,Escort.JOB) == 0 and w.heroes.size() == 1, "nao_managed_no_menu_grant"):
			return
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "escort" and w.heroes.size() == 2 and encounter.guest.class_id == Escort.NATIVE_JOB, "nao_managed_real_guest"):
			return
		if not await _reach(w,encounter,"nao_managed_first_arrival"):
			return
		_check(RunSave.save(w) and Quest.same(RunSave.info().get("svv_w45_schedule",{}),decision) and Escort.snapshot_matches(encounter.state,RunSave.info(),"prontera"), "nao_managed_save_decision_guest")
	Save.flush()
