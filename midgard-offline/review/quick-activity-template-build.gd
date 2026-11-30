extends Node
## Build-time only; isolated native snapshots, never a player profile or a
## saved Tower build. The temporary runner scene is removed before export.
const OUTPUT := "res://addons/svv_offline/quick_activity_builds.json"

func _ready() -> void:
	_run.call_deferred()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _fail(reason: String) -> void:
	print("QUICK_TEMPLATE_QA FAIL ", reason)
	get_tree().quit(1)

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if OS.has_feature("web") or Save._name != "profile_offline_test" or not args.has("--offline-test") or not args.has("--quick-template-build"):
		_fail("isolated_native_runner_required")
		return
	if RunSave.exists() or not Save.tower_builds().is_empty():
		_fail("fresh_profile_required")
		return
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var world: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await _wait(0.6)
	Engine.time_scale = 3.0
	var builds: Dictionary = {}
	var ids: Array = GameData.CLASSES.keys()
	ids.sort()
	for raw in ids:
		var cid: String = str(raw)
		world.enter_town(cid)
		await _wait(0.2)
		world.menus.auto_pick = true
		world.coop_classes.clear()
		world.training = true
		world.festival_mode = false
		world.set_stage(GameData.TRAINING_STAGE)
		world.start_run(cid)
		var deadline: int = Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < deadline and (not world.running or not is_instance_valid(world.player)):
			await get_tree().process_frame
		if not world.running or not is_instance_valid(world.player):
			_fail("native_hero_" + cid)
			return
		world.training_levels(maxi(0, int(GameData.TOWER_BUILD_MIN_LEVEL) - world.player.level), false)
		deadline = Time.get_ticks_msec() + 30000
		while Time.get_ticks_msec() < deadline and (world.player.pending_levels != 0 or int(world._training_auto) != 0):
			await get_tree().process_frame
		if world.player.pending_levels != 0 or int(world._training_auto) != 0:
			_fail("native_auto_picks_" + cid)
			return
		var snapshot: Dictionary = RunSave.hero_snapshot(world)
		if str(snapshot.get("class", "")) != cid or int(snapshot.get("level", 0)) < int(GameData.TOWER_BUILD_MIN_LEVEL):
			_fail("native_snapshot_" + cid)
			return
		builds[cid] = snapshot.duplicate(true)
		world.leave_training()
		await _wait(0.3)
		if world.running or RunSave.exists() or not Save.tower_builds().is_empty():
			_fail("native_training_cleanup_" + cid)
			return
		print("QUICK_TEMPLATE_QA PASS class=", cid)
	if builds.is_empty() or builds.size() != ids.size():
		_fail("incomplete_class_coverage")
		return
	var output := FileAccess.open(OUTPUT, FileAccess.WRITE)
	if output == null:
		_fail("cannot_write_disposable_template")
		return
	output.store_string(JSON.stringify({"schema": 1, "builds": builds}))
	output.close()
	Engine.time_scale = 1.0
	print("QUICK_TEMPLATE_QA COMPLETE errors=0 classes=", builds.size())
	get_tree().quit(0)
