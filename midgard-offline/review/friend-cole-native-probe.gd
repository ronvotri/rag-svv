extends Node
## Actual native quarry deaths, separate process save/reload. Player
## placements are test controls only; no forced enemy death or guest teleport.
const Bounty = preload("res://addons/svv_offline/friend_cole_quest.gd")
const Cole = preload("res://addons/svv_offline/friend_cole_native.gd")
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
	_check(false,"cole_native_watchdog")
	_finish()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,true,false,true).timeout

func _select(w: World, encounter, token: String) -> bool:
	if not is_instance_valid(encounter.guest):
		return false
	w.autopilot = false
	w.player.global_position = encounter.guest.global_position
	return encounter.select_contract(token) and Bounty.record(encounter.state).phase == "tracking" and is_instance_valid(encounter.marker) and not is_instance_valid(encounter.quarry) and not encounter.clock.valid

func _contact(w: World, encounter) -> bool:
	if not is_instance_valid(encounter.marker):
		return false
	w.player.global_position = encounter.marker.global_position
	var deadline: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline and encounter.phase == "bounty" and w.running and not w.player.downed:
		if encounter._contact():
			var row: Dictionary = Bounty.record(encounter.state)
			return row.phase == "hunt" and is_instance_valid(encounter.quarry) and encounter.clock.valid and row.enemy_id == str(encounter.quarry.get_instance_id()) and encounter.clock.elapsed == 0.0
		await get_tree().process_frame
	print("W45_NATIVE_QA REASON ",encounter.reason if is_instance_valid(encounter) else "missing_adapter")
	return false

func _fight(w: World, encounter) -> bool:
	w.autopilot = true
	Engine.time_scale = 2.0
	var deadline: int = Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < deadline and encounter.phase == "bounty" and Bounty.record(encounter.state).phase == "hunt" and w.running and not w.player.downed:
		if is_instance_valid(encounter.quarry) and w.player.global_position.distance_to(encounter.quarry.global_position) > Bounty.HUNT_RADIUS-4.0:
			w.player.global_position = encounter.quarry.global_position
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	print("W45_NATIVE_QA COLE_COMBAT ",JSON.stringify({"phase":encounter.phase,"record":Bounty.record(encounter.state),"reason":encounter.reason}))
	return encounter.phase == "bounty" and Bounty.record(encounter.state).phase == "proof" and not is_instance_valid(encounter.quarry)

func _claim(w: World, encounter, token: String) -> bool:
	if not is_instance_valid(encounter.guest):
		return false
	w.autopilot = false
	w.player.global_position = encounter.guest.global_position
	encounter.interact()
	return Bounty.record(encounter.state).claimed.has(token)

func _managed_adapter(w: World, expected_phase: String) -> Variant:
	var deadline: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		var runtime: Node = w.get_node_or_null("SVVW45Runtime")
		if is_instance_valid(runtime):
			var adapter: Variant = runtime.get("adapter")
			var decision: Dictionary = runtime.get("decision")
			if is_instance_valid(adapter) and adapter.get("phase") == expected_phase and adapter.get("managed_schedule") == true and not adapter.get("direct_fixture") and decision.get("job") == Bounty.JOB and decision.get("stage") == Bounty.STAGE and w.is_stage_unlocked(Bounty.STAGE):
				return adapter
			if runtime.get("status") == "skipped":
				print("W45_NATIVE_QA REASON ",runtime.get("reason"))
				break
		await get_tree().process_frame
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var managed := args.has("--cole-managed-fixture") and args.has("--friend-schedule-qa") and not args.has("--cole-direct-map-fixture")
	if not _check(Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--cole-native-qa") and (managed or args.has("--cole-direct-map-fixture")),"cole_native_isolated"):
		_finish()
		return
	if not _check(Bounty.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS),"cole_native_actual_contract"):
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
		encounter = Cole.new()
		add_child(encounter)
	if args.has("--cole-resume-qa"):
		var row: Dictionary = Bounty.record(state)
		if not _check(RunSave.exists() and row.claimed == ["cole_argos"] and row.phase == "hunt" and row.selected == "cole_iron_fist","cole_native_restart_disk"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		if not _check(Bounty.snapshot_matches(state,snapshot,Bounty.STAGE) and snapshot.get("offline_party",[]).is_empty(),"cole_native_restart_snapshot"):
			_finish()
			return
		if not _check(RunSave.resume(w),"cole_native_resume_original_run"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		var restored := false
		if managed:
			encounter = await _managed_adapter(w,"bounty")
			var runtime: Node = w.get_node_or_null("SVVW45Runtime")
			restored = is_instance_valid(encounter) and is_instance_valid(runtime) and Quest.same(runtime.get("decision"),snapshot.get("svv_w45_schedule",{}))
			_check(restored,"cole_managed_same_decision_resume")
		else:
			var wrong: Dictionary = snapshot.duplicate(true)
			wrong[Bounty.SNAPSHOT_KEY]["bounty"]["enemy_id"] = "999"
			_check(not encounter.restore_guest(w,wrong,true) and w.heroes.size() == 1,"cole_native_stale_snapshot_rejected")
			restored = encounter.restore_guest(w,snapshot,true)
		if not _check(restored and encounter.resumed_cancelled and Bounty.record(encounter.state).phase == "idle" and Bounty.record(encounter.state).claimed == ["cole_argos"] and Bounty.record(encounter.state).attempt == 2 and not is_instance_valid(encounter.quarry) and not encounter.clock.valid,"cole_native_cancel_unconfirmed_on_restore"):
			print("W45_NATIVE_QA REASON ",encounter.reason if is_instance_valid(encounter) else "missing_adapter")
			_finish()
			return
		_check(Bounty.snapshot_matches(encounter.state,RunSave.info(),Bounty.STAGE),"cole_native_refreshed_snapshot")
		var saved: Dictionary = snapshot[Bounty.SNAPSHOT_KEY]["hero"]
		_check(encounter.guest.class_id == Bounty.JOB and encounter.guest.input is HeroInput.BotHero and is_equal_approx(encounter.guest.hp,float(saved["offline_hp"])) and encounter.guest.level == int(saved.get("level",-1)),"cole_native_restored_identity_hp")
		_check(not encounter.restore_guest(w,snapshot,true) and w.heroes.size() == 2,"cole_native_no_duplicate_guest")
		if not _check(_select(w,encounter,"cole_skel_worker") and Bounty.record(encounter.state).attempt == 3,"cole_native_alternative_selection"):
			_finish()
			return
		if not _check(await _contact(w,encounter),"cole_native_alternative_contact"):
			_finish()
			return
		if not _check(await _fight(w,encounter),"cole_native_real_alternative_death"):
			_finish()
			return
		if not _check(_claim(w,encounter,"cole_skel_worker") and encounter.phase == "friend","cole_native_final_claim"):
			_finish()
			return
		Save.flush()
		Save.load_profile()
		_check(Bounty.record(Save.setting(Quest.KEY,{})).get("delivered",false) and Save.setting(Quest.LEGACY_FRIENDS,[]).count(Bounty.JOB) == 1 and Bonds.hearts(encounter.state,Bounty.JOB) == 2 and Save.setting("svv_offline_party",[]).is_empty(),"cole_native_completion_persistent")
		_check(RunSave.save(w) and Bounty.snapshot_matches(encounter.state,RunSave.info(),Bounty.STAGE),"cole_native_completed_snapshot")
	else:
		if not _check(not RunSave.exists() and state["active_run"].is_empty(),"cole_native_fresh_profile"):
			_finish()
			return
		w.enter_town("mage")
		await _wait(0.5)
		w.coop_classes.clear()
		w.training = false
		w.festival_mode = false
		w.set_stage(Bounty.STAGE)
		w.start_run("mage")
		var deadline: int = Time.get_ticks_msec() + 25000
		while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
			await get_tree().process_frame
		w.autopilot = false
		if not _check(w.running and is_instance_valid(w.player) and w.map != null and not get_tree().paused and w.is_stage_exported(Bounty.STAGE) and str(w.map.map_name) == "mjo_dun01","cole_native_direct_map"):
			_finish()
			return
		print("W45_NATIVE_QA COLE_MAP ",JSON.stringify({"native_unlocked":w.is_stage_unlocked(Bounty.STAGE),"fixture":true}))
		var native_body: String = SVVCompanionTown._native_friend_body(Bounty.JOB)
		var sprite_id: String = SVVCompanionTown._first_original_sprite(Bounty.JOB)
		var look: Dictionary = SVVCompanionTown._resolved_look(Bounty.JOB)
		print("W45_NATIVE_QA COLE_ART ",JSON.stringify({"body":native_body,"sprite":sprite_id,"head":look.get("head_key",""),"weapon":SVVCompanionTown._portrait_weapon(Bounty.JOB,look)}))
		_check(not native_body.is_empty() and not sprite_id.is_empty() and RoAssets.has_sprite(sprite_id) and not look.is_empty(),"cole_native_exact_class_asset")
		var started := false
		if managed:
			encounter = await _managed_adapter(w,"waiting")
			started = is_instance_valid(encounter)
			_check(started,"cole_managed_native_selection")
		else:
			started = encounter.begin(w,1,true)
		if not _check(started and is_instance_valid(encounter.npc) and encounter.npc.sprite is Sprite3D and encounter.npc.sprite.texture != null,"cole_native_composed_sprite"):
			print("W45_NATIVE_QA REASON ",encounter.reason if is_instance_valid(encounter) else "missing_adapter")
			_finish()
			return
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1,"cole_native_distant_meet_rejected")
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "bounty" and w.heroes.size() == 2 and encounter.guest.class_id == Bounty.JOB and encounter.guest.input is HeroInput.BotHero and Bonds.hearts(encounter.state,Bounty.JOB) == 1 and Bounty.available(encounter.state).size() == 3,"cole_native_guest"):
			_finish()
			return
		if not _check(_select(w,encounter,"cole_argos"),"cole_native_first_selection"):
			_finish()
			return
		_check(not encounter._contact() and not encounter.clock.valid and not is_instance_valid(encounter.quarry),"cole_native_distant_contact_rejected")
		if not _check(await _contact(w,encounter),"cole_native_contact_binds_clock"):
			_finish()
			return
		if not _check(await _fight(w,encounter),"cole_native_real_first_death"):
			_finish()
			return
		_check(Bounty.record(encounter.state).claimed.is_empty() and not Save.setting(Quest.LEGACY_FRIENDS,[]).has(Bounty.JOB),"cole_native_death_not_claim")
		if not _check(_claim(w,encounter,"cole_argos") and Bounty.available(encounter.state).size() == 2 and Bonds.hearts(encounter.state,Bounty.JOB) == 1,"cole_native_first_claim"):
			_finish()
			return
		if not _check(_select(w,encounter,"cole_iron_fist") and await _contact(w,encounter),"cole_native_second_contact"):
			_finish()
			return
		if _check(RunSave.save(w),"cole_native_second_hunt_saved"):
			var snapshot: Dictionary = RunSave.info()
			if managed:
				var decision: Dictionary = snapshot.get("svv_w45_schedule",{})
				_check(decision.get("job") == Bounty.JOB and decision.get("serial") == encounter.serial,"cole_managed_save_bound_choice")
			_check(Bounty.snapshot_matches(encounter.state,snapshot,Bounty.STAGE) and snapshot.get("offline_party",[]).is_empty() and Bounty.record(encounter.state).phase == "hunt","cole_native_separate_snapshot")
		Save.flush()
	_finish()
