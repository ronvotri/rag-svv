extends Node
## Test controls move the player and separate targets. Native attacks and death
## observers provide all combat credit.
const Intel = preload("res://addons/svv_offline/friend_kira_quest.gd")
const Kira = preload("res://addons/svv_offline/friend_kira_native.gd")
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
const Quest = preload("res://addons/svv_offline/friend_mira_quest.gd")

var errors := 0

func _ready() -> void:
	get_tree().create_timer(240.0, true, false, true).timeout.connect(_watchdog)
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	print("W45_NATIVE_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1
	return ok

func _finish(encounter: CanvasLayer = null) -> void:
	Engine.time_scale = 1.0
	if errors > 0 and is_instance_valid(encounter):
		print("W45_NATIVE_QA KIRA_STATE ", JSON.stringify({"phase":encounter.get("phase"), "reason":encounter.get("reason"), "record":Intel.record(encounter.get("state"))}))
	print("W45_NATIVE_QA COMPLETE errors=", errors)
	get_tree().quit(0 if errors == 0 else 1)

func _watchdog() -> void:
	_check(false, "kira_native_watchdog")
	_finish()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _approach(w: World, encounter: CanvasLayer) -> bool:
	var site: Node3D = encounter.get("site")
	if not is_instance_valid(site):
		return false
	w.autopilot = false
	w.player.global_position = site.global_position
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and w.running and not w.player.downed:
		var guest: Player = encounter.get("guest")
		if is_instance_valid(guest) and not guest.downed and guest.global_position.distance_to(site.global_position) <= Intel.GUEST_RADIUS:
			return true
		await get_tree().physics_frame
	return false

func _start_hold(w: World, encounter: CanvasLayer, tracker: RefCounted) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and float(tracker.get("hold")) < 0.3 and not w.player.downed:
		var site: Node3D = encounter.get("site")
		if not is_instance_valid(site):
			return false
		w.player.global_position = site.global_position
		w.autopilot = false
		_clear_ambient_wave(w)
		await get_tree().physics_frame
	return float(tracker.get("hold")) >= 0.3

func _interruptions(w: World, encounter: CanvasLayer) -> bool:
	if not await _approach(w, encounter):
		return false
	var tracker: RefCounted = encounter.get("tracker")
	if not await _start_hold(w, encounter, tracker):
		return false
	get_tree().paused = true
	await _wait(0.2)
	_check(float(tracker.get("hold")) == 0.0 and Intel.record(encounter.get("state")).decoded.is_empty(), "kira_native_pause_reset")
	get_tree().paused = false
	if not await _start_hold(w, encounter, tracker):
		return false
	var site: Node3D = encounter.get("site")
	var before: Array = w.enemies.duplicate()
	w.spawn_enemy("quve", site.global_position, false)
	var threat: Enemy
	for enemy in w.enemies:
		if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
			threat = enemy
			break
	var count: int = encounter.call("_scan_threats", site.global_position)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(is_instance_valid(threat) and count > 0 and float(tracker.get("hold")) == 0.0 and Intel.record(encounter.get("state")).decoded.is_empty(), "kira_native_hostile_interrupt")
	if is_instance_valid(threat):
		threat.global_position += Vector3(35.0, 0.0, 0.0)
	return true

func _decode(w: World, encounter: CanvasLayer, count: int) -> bool:
	# The interruption case already uses a live hostile. For the successful
	# window, move unrelated mobs out of the perimeter so random wave
	# arrivals cannot invalidate the timer assertion.
	var deadline := Time.get_ticks_msec() + 30000
	var max_hold := 0.0
	var tracker: RefCounted = encounter.get("tracker")
	while Time.get_ticks_msec() < deadline and w.running and not w.player.downed:
		if Intel.record(encounter.get("state")).decoded.size() == count:
			return true
		var site: Node3D = encounter.get("site")
		if encounter.get("phase") != "intel" or not is_instance_valid(site):
			break
		var center := site.global_position
		w.player.global_position = center
		w.autopilot = false
		for enemy in w.enemies:
			if is_instance_valid(enemy) and enemy is Enemy and not enemy.dead and enemy.hp > 0.0 and enemy.global_position.distance_to(center) <= Intel.THREAT_RADIUS + 2.0:
				var away := center + Vector3(14.0, 0.0, 0.0)
				away.y = w.map.height_at(away)
				enemy.global_position = away
		max_hold = maxf(max_hold, float(tracker.get("hold")))
		await get_tree().physics_frame
	var site: Node3D = encounter.get("site")
	var guest: Player = encounter.get("guest")
	var diagnostic := {"count":count, "max_hold":max_hold, "tracker_valid":tracker.get("valid"), "running":w.running, "paused":get_tree().paused}
	if is_instance_valid(site) and is_instance_valid(guest):
		diagnostic.merge({"guest_distance":guest.global_position.distance_to(site.global_position),
			"guest_hp":guest.hp, "guest_downed":guest.downed, "threats":encounter.call("_scan_threats", site.global_position)})
	if is_instance_valid(w.player):
		diagnostic.merge({"player_hp":w.player.hp, "player_downed":w.player.downed})
	print("W45_NATIVE_QA KIRA_DECODE ", JSON.stringify(diagnostic))
	return false

func _clear_ambient_wave(w: World) -> void:
	# The fresh native wave can fill the spawner while we stage the ambush.
	# Dispose of ambient actors through the native removal path. The marked
	# encounter targets are left entirely to native combat below.
	for enemy in w.enemies.duplicate():
		if not is_instance_valid(enemy) or not enemy is Enemy or enemy.dead or enemy.has_meta(Kira.ENEMY_META):
			continue
		w.enemies.erase(enemy)
		w._grid_fresh = false
		w._clear_marks(enemy)
		enemy.die()

func _await_targets(w: World, encounter: CanvasLayer, expected: Dictionary) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and w.running and not w.player.downed and encounter.get("phase") == "intel":
		var targets: Dictionary = encounter.get("targets")
		if targets.size() == expected.size() and expected.keys().all(func(token): return targets.has(token)):
			w.autopilot = false
			return true
		var site: Node3D = encounter.get("site")
		if not is_instance_valid(site):
			break
		w.player.global_position = site.global_position
		w.autopilot = false
		_clear_ambient_wave(w)
		await get_tree().physics_frame
	w.autopilot = false
	var guest: Player = encounter.get("guest")
	print("W45_NATIVE_QA KIRA_SPAWN ", JSON.stringify({"attempts":encounter.get("spawn_attempt"),
		"enemies":w.enemies.size(), "targets":encounter.get("targets").keys(), "paused":get_tree().paused, "running":w.running,
		"player_hp":w.player.hp, "player_downed":w.player.downed, "guest_hp":guest.hp, "guest_downed":guest.downed}))
	return false

func _fight(w: World, encounter: CanvasLayer, token: String) -> bool:
	var guest: Player = encounter.get("guest")
	# Restored HP is checked separately before this controlled combat.
	# Start this fight with both participants alive and full health.
	if w.player.downed or guest.downed:
		return false
	w.player.hp = w.player.max_hp
	guest.hp = guest.max_hp
	_clear_ambient_wave(w)
	w.autopilot = true
	Engine.time_scale = 2.0
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline and w.running and not w.player.downed and encounter.get("phase") == "intel":
		if Intel.record(encounter.get("state")).defeated.has(token):
			break
		var targets: Dictionary = encounter.get("targets")
		var target: Variant = targets.get(token)
		var site: Node3D = encounter.get("site")
		if is_instance_valid(target) and is_instance_valid(site):
			var offset: Vector3 = (target.global_position - site.global_position).limit_length(Intel.AMBUSH_RADIUS - 2.0)
			w.player.global_position = site.global_position + offset
		_clear_ambient_wave(w)
		await get_tree().physics_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	var defeated: bool = Intel.record(encounter.get("state")).defeated.has(token)
	if not defeated:
		var target: Variant = encounter.get("targets").get(token)
		print("W45_NATIVE_QA KIRA_FIGHT ", JSON.stringify({"token":token,"paused":get_tree().paused,"running":w.running,
			"player_hp":w.player.hp,"player_downed":w.player.downed,
			"target_hp":target.hp if is_instance_valid(target) else -1.0,"guest_hp":guest.hp,"guest_downed":guest.downed}))
	return defeated

func _scheduled_adapter(w: World, expected_phase: String) -> Kira:
	var deadline := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		var runtime: Node = w.get_node_or_null("SVVW45Runtime")
		if is_instance_valid(runtime):
			var adapter: Kira = runtime.get("adapter") as Kira
			var decision: Dictionary = runtime.get("decision")
			if is_instance_valid(adapter) and adapter.phase == expected_phase and adapter.managed_schedule and decision.get("job") == Intel.JOB and decision.get("stage") == Intel.STAGE:
				return adapter
			if runtime.get("status") == "skipped":
				print("W45_NATIVE_QA KIRA_SCHEDULER ", runtime.get("reason"))
				break
		await get_tree().process_frame
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var managed := args.has("--kira-managed-fixture") and args.has("--friend-schedule-qa") and not args.has("--kira-direct-map-fixture")
	if not _check(Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--kira-native-qa") and (managed or args.has("--kira-direct-map-fixture")), "kira_native_isolated"):
		_finish()
		return
	if not _check(Intel.native_contract(GameData.STAGES, GameData.CLASSES, GameData.MONSTERS), "kira_native_actual_contract"):
		_finish()
		return
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY, {}), Save.setting(Quest.LEGACY_FRIENDS, []))
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var encounter: Kira
	if not managed:
		encounter = Kira.new()
		add_child(encounter)

	if args.has("--kira-resume-qa"):
		var snapshot: Dictionary = RunSave.info()
		var remaining := Intel.remaining_targets(state)
		if not _check(RunSave.exists() and remaining.size() == 1 and Intel.snapshot_matches(state, snapshot, Intel.STAGE) and RunSave.resume(w), "kira_native_restart_disk"):
			_finish(encounter)
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		var restored := false
		if managed:
			encounter = await _scheduled_adapter(w, "intel")
			var runtime: Node = w.get_node_or_null("SVVW45Runtime")
			restored = is_instance_valid(encounter) and is_instance_valid(runtime) and Quest.same(runtime.get("decision"), snapshot.get("svv_w45_schedule", {}))
			_check(restored, "kira_managed_same_decision_resume")
		else:
			var wrong := snapshot.duplicate(true)
			wrong[Intel.SNAPSHOT_KEY]["intel"]["defeated"] = []
			_check(not encounter.restore_guest(w, wrong) and w.heroes.size() == 1, "kira_native_stale_snapshot_rejected")
			restored = encounter.restore_guest(w, snapshot)
		if not _check(restored and w.heroes.size() == 2 and encounter.guest.class_id == Intel.JOB and encounter.guest.input is HeroInput.BotHero and await _await_targets(w, encounter, remaining), "kira_native_only_missing_target"):
			_finish(encounter)
			return
		var saved_hero: Dictionary = snapshot[Intel.SNAPSHOT_KEY]["hero"]
		_check(is_equal_approx(encounter.guest.hp, float(saved_hero["offline_hp"])) and encounter.guest.level == int(saved_hero.get("level", -1)), "kira_native_restored_hp_level")
		_check(not encounter.restore_guest(w, snapshot) and w.heroes.size() == 2, "kira_native_no_duplicate_guest")
		var token: String = remaining.keys()[0]
		if not _check(await _approach(w, encounter), "kira_native_recovered_ambush_approach"):
			_finish(encounter)
			return
		if not _check(await _fight(w, encounter, token) and Intel.objective(encounter.state) == "report", "kira_native_final_ambush_death"):
			_finish(encounter)
			return
		_check(not Save.setting(Quest.LEGACY_FRIENDS, []).has(Intel.JOB), "kira_native_combat_not_recruitment")
		w.player.global_position = encounter.guest.global_position
		encounter.interact()
		Save.flush()
		Save.load_profile()
		_check(encounter.phase == "friend" and Save.setting(Quest.LEGACY_FRIENDS, []).count(Intel.JOB) == 1 and Bonds.hearts(encounter.state, Intel.JOB) == 2 and Save.setting("svv_offline_party", []).is_empty(), "kira_native_report_persistent")
		_check(RunSave.save(w) and Intel.snapshot_matches(encounter.state, RunSave.info(), Intel.STAGE), "kira_native_completed_snapshot")
		_check(encounter.panel.visible and not encounter.action.visible, "w47_kira_completion_visible_once")
		var was_paused := get_tree().paused
		get_tree().paused = true
		await _wait(4.3)
		get_tree().paused = was_paused
		_check(not encounter.panel.visible and encounter.phase == "friend" and is_instance_valid(encounter.guest) and w.heroes.has(encounter.guest) and Bonds.hearts(encounter.state, Intel.JOB) == 2 and Save.setting(Quest.LEGACY_FRIENDS, []).count(Intel.JOB) == 1, "w47_kira_completion_auto_hide_preserves_guest")
		if managed:
			_check(Quest.same(RunSave.info().get("svv_w45_schedule", {}), snapshot.get("svv_w45_schedule", {})), "kira_managed_completed_snapshot")
	else:
		w.enter_town("mage")
		await _wait(0.5)
		w.coop_classes.clear()
		w.training = false
		w.festival_mode = false
		w.set_stage(Intel.STAGE)
		w.start_run("mage")
		var deadline := Time.get_ticks_msec() + 25000
		while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
			await get_tree().process_frame
		w.autopilot = false
		var started := false
		if managed:
			encounter = await _scheduled_adapter(w, "waiting")
			started = is_instance_valid(encounter)
			_check(started and Bonds.hearts(encounter.state, Intel.JOB) == 0 and w.heroes.size() == 1, "kira_managed_native_selection")
		else:
			started = encounter.begin(w, 1)
		if not _check(started and is_instance_valid(encounter.npc) and encounter.npc.sprite is Sprite3D and encounter.npc.sprite.texture != null, "kira_native_composed_sprite"):
			_finish(encounter)
			return
		var look: Dictionary = SVVCompanionTown._resolved_look(Intel.JOB)
		var sprite: String = SVVCompanionTown._first_original_sprite(Intel.JOB)
		_check(look.get("gender") == "f" and sprite == "ninja_f" and str(look.get("head_key", "")).begins_with("head_f_"), "kira_native_portrait_identity")
		print("W45_NATIVE_QA KIRA_ART ", JSON.stringify({"sprite":sprite, "head":look.get("head_key", ""), "hair_color":look.get("hair_color", 0)}))
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1, "kira_native_distant_meet_rejected")
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "intel" and w.heroes.size() == 2 and encounter.guest.class_id == Intel.JOB and encounter.guest.input is HeroInput.BotHero and Bonds.hearts(encounter.state, Intel.JOB) == 1, "kira_native_guest"):
			_finish(encounter)
			return
		if not _check(await _interruptions(w, encounter), "kira_native_interruptions_setup"):
			_finish(encounter)
			return
		for count in range(1, 4):
			if not _check(await _decode(w, encounter, count), "kira_native_decode_%d" % count):
				_finish(encounter)
				return
		_check(Intel.record(encounter.state).decoded == Intel.CACHES, "kira_native_three_caches")
		if not _check(await _approach(w, encounter), "kira_native_ambush_approach"):
			_finish(encounter)
			return
		_clear_ambient_wave(w)
		encounter.interact()
		if not _check(Intel.objective(encounter.state) == "ambush" and await _await_targets(w, encounter, Intel.TARGETS), "kira_native_two_exact_targets"):
			_finish(encounter)
			return
		var second: Enemy = encounter.targets["kira_ambush_hylozoist"]
		second.global_position += Vector3(36.0, 0.0, 0.0)
		if not _check(await _fight(w, encounter, "kira_ambush_gibbet") and Intel.remaining_targets(encounter.state) == {"kira_ambush_hylozoist":"hylozoist"}, "kira_native_first_ambush_death"):
			_finish(encounter)
			return
		_check(RunSave.save(w) and Intel.snapshot_matches(encounter.state, RunSave.info(), Intel.STAGE) and RunSave.info().get("offline_party", []).is_empty(), "kira_native_separate_snapshot")
		if managed:
			var decision: Dictionary = RunSave.info().get("svv_w45_schedule", {})
			_check(decision.get("job") == Intel.JOB and decision.get("serial") == encounter.serial, "kira_managed_save_bound_choice")
	_finish(encounter)
