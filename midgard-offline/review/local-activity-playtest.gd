extends Node
## Real-engine, real-time combat observation on a disposable admission fixture.
## No combat stats, HP, timers, native attacks or outcomes are modified.
var w: World
var activity := "festival"
var boss_id := "baphomet"
var cid := "swordsman"
var idle := false

func _ready() -> void:
	get_tree().root.close_requested.connect(func(): print("LOCAL_PLAYTEST_INTERRUPTED window_close_requested"))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="):
			activity = arg.trim_prefix("--case=")
		if arg.begins_with("--boss="):
			boss_id = arg.trim_prefix("--boss=")
		if arg.begins_with("--class="):
			cid = arg.trim_prefix("--class=")
		if arg == "--idle":
			idle = true
	run.call_deferred()

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func fail(reason: String) -> void:
	print("LOCAL_PLAYTEST_FAIL ", reason)
	get_tree().quit(1)

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SVV_PLAYTEST_OUTPUT").path_join(name + ".png"))

func run() -> void:
	if Save._name != "profile_offline_test" or not OS.get_cmdline_user_args().has("--offline-test") or OS.get_environment("SVV_PLAYTEST_OUTPUT").is_empty():
		fail("isolated_profile_required")
		return
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	w = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await wait(0.8)
	w.enter_town(cid)
	await wait(0.8)
	get_window().title = "Votri Valley - QA tu chay - " + ("Emp" if activity == "festival" else boss_id) + " - " + cid
	w.menus.close()
	w.coop_classes.assign(["swordsman", "acolyte", "archer"] if cid == "mage" else ["mage", "acolyte", "archer"])
	var missing_branch_blocked := false
	if activity == "world_boss":
		var empty_balance: Dictionary = SVVCoopActivities.entry_balance().duplicate(true)
		missing_branch_blocked = int(empty_balance.branches) == 0 and not SVVCoopActivities.start_activity(activity, boss_id, -1)
		if not missing_branch_blocked or SVVCoopActivities.entry_balance() != empty_balance:
			fail("missing_branch_admission_or_balance_changed")
			return
		print("LOCAL_PLAYTEST_ADMISSION missing_branch_blocked=true balance_unchanged=true")
	# Admission is explicitly seeded ONLY in this fresh QA save. This is not
	# a natural Bloody Branch drop test or a path installed in shipped builds.
	Save.set_setting(SVVCoopActivities.ENTRY_KEY, {"day": SVVCoopActivities.Entry.today(), "emp": 0, "branches": 1, "last_token": ""})
	Save.flush()
	Engine.time_scale = 1.0
	if not SVVCoopActivities.start_activity(activity, boss_id, -1):
		fail("entry: " + SVVCoopActivities.last_summary)
		return
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline and not w.running:
		await get_tree().process_frame
	if not w.running:
		fail("loading_timeout")
		return
	if activity == "world_boss" and int(SVVCoopActivities.entry_balance().branches) != 0:
		fail("one_branch_not_debited_at_real_launch")
		return
	deadline = Time.get_ticks_msec() + 30000
	if activity == "festival":
		while Time.get_ticks_msec() < deadline and not is_instance_valid(w.festival):
			await get_tree().process_frame
		if not is_instance_valid(w.festival):
			fail("missing_native_festival")
			return
		w.menus.close()
		w.festival.begin()
	else:
		while Time.get_ticks_msec() < deadline and (not is_instance_valid(w.raid.boss) or w.raid.state != "fight"):
			await get_tree().process_frame
	w.autopilot = not idle
	var started := Time.get_ticks_msec()
	var min_hp: float = w.player.hp
	var lost := 0.0
	var member_hp := {}
	var casts := {}
	var phases := {}
	var peak_enemies := 0
	var fight_hp := 0.0
	var encounter = SVVCoopActivities._raid_phases
	if is_instance_valid(w.raid.boss):
		fight_hp = w.raid.boss.max_hp
	for hero in w.heroes:
		member_hp[hero.get_instance_id()] = hero.hp
	var last_cast := ""
	var observed_phase := -1
	var observed_targets := {}
	var target_positions: Array[Vector3] = []
	while Time.get_ticks_msec() - started < 275000 and w.running:
		peak_enemies = maxi(peak_enemies, w.enemies.size())
		if is_instance_valid(w.player):
			min_hp = minf(min_hp, w.player.hp)
		for hero in w.heroes:
			var id: int = hero.get_instance_id()
			lost += maxf(0.0, float(member_hp.get(id, hero.hp)) - hero.hp)
			member_hp[id] = hero.hp
		if activity == "festival" and is_instance_valid(w.festival) and w.festival.state == "done":
			break
		if activity == "festival" and is_instance_valid(w.festival.emperium):
			var id: int = w.festival.emperium.get_instance_id()
			if not observed_targets.has(id):
				observed_targets[id] = true
				target_positions.append(w.festival.emperium.position)
				if target_positions.size() <= 3:
					await capture("emp-target-%d" % target_positions.size())
		if activity == "world_boss":
			phases[str(w.raid.phase)] = true
			if observed_phase != w.raid.phase:
				observed_phase = w.raid.phase
				await capture("raid-phase-%d" % (observed_phase + 1))
			var current: String = str(w.raid._cast.get("ab", {}).get("id", ""))
			if not current.is_empty() and current != last_cast:
				casts[current] = int(casts.get(current, 0)) + 1
				if casts.size() <= 3 and int(casts[current]) == 1:
					await capture("raid-cast-" + current)
			last_cast = current
		await get_tree().process_frame
	var report := {"activity": activity, "boss": boss_id, "class": cid, "idle": idle,
		"terminal_completed": (is_instance_valid(w.festival) and w.festival.state == "done") if activity == "festival" else not w.running,
		"missing_branch_blocked": missing_branch_blocked,
		"remaining_branches": SVVCoopActivities.entry_balance().branches,
		"elapsed_seconds": float(Time.get_ticks_msec() - started) / 1000.0,
		"min_player_hp": min_hp, "party_hp_lost": lost, "initial_boss_hp": fight_hp,
		"native_casts": casts, "native_phases": phases.keys(), "peak_enemies": peak_enemies,
		"native_failures": w.raid.stats.fails, "gentle": w.raid.gentle,
		"result": SVVCoopActivities._last_native_result.duplicate(true),
		"receipt": SVVCoopActivities.last_receipt.duplicate(true), "time_scale": Engine.time_scale}
	if activity == "festival" and is_instance_valid(w.festival):
		report["checks"] = w.festival.checks
		report["damage"] = w.festival.score()
		report["timer_left"] = w.festival.left
		report["target_positions"] = target_positions
		report["native_targets_spawned"] = observed_targets.size()
	if encounter != null:
		report["adds_spawned"] = encounter.total_spawned
		report["adds_defeated"] = encounter.total_defeated
		report["adapter_failure"] = encounter.failure_reason
	await wait(2.0)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SVV_PLAYTEST_OUTPUT").path_join("terminal.png"))
	var file := FileAccess.open(OS.get_environment("SVV_PLAYTEST_OUTPUT").path_join("combat.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print("LOCAL_PLAYTEST_RESULT ", JSON.stringify(report))
	get_tree().quit(0 if report.terminal_completed else 1)
