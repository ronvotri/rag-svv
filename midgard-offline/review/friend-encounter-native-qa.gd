extends Node
## Native scene acceptance: QA-only fixture setup, actual rescue kills via
## the real combat engine. Never set enemy HP, invoke die(), or force victory.
const Encounter = preload("res://addons/svv_offline/friend_encounter_native.gd")
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
var errors: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, name: String) -> bool:
	print("W45_NATIVE_QA ", "PASS " if ok else "FAIL ", name)
	if not ok:
		errors.append(name)
	return ok

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _finish() -> void:
	print("W45_NATIVE_QA COMPLETE errors=", errors.size())
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if Save._name != "profile_offline_test" or not args.has("--offline-test") or not args.has("--friend-encounter-qa"):
		_check(false, "isolated_flags")
		_finish()
		return
	if not _check(not RunSave.exists(), "fresh_suspended_run_absent"):
		_finish()
		return
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var friends: Array = Save.setting("svv_offline_friends", []).duplicate(true)
	var roster: Array = Save.setting("svv_offline_party", []).duplicate(true)
	if not _check(not friends.has("acolyte") and roster.is_empty(), "fresh_friend_profile"):
		_finish()
		return
	var world: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await _wait(0.8)
	world.enter_town("mage")
	await _wait(0.5)
	world.menus.auto_pick = true
	world.coop_classes.clear()
	world.training = false
	world.festival_mode = false
	world.set_stage("prontera")
	world.start_run("mage")
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (not world.running or not is_instance_valid(world.player) or world.map == null or get_tree().paused):
		await get_tree().process_frame
	if not _check(world.running and world.map != null and is_instance_valid(world.player) and not world.training and not world.festival_mode and not get_tree().paused, "ordinary_prontera_adventure"):
		_finish()
		return
	world.autopilot = false
	var state: Dictionary = Bonds.migrate({}, friends)
	var encounter = Encounter.new()
	add_child(encounter)
	if not _check(encounter.begin(world, state, 1), "native_mira_encounter_spawn"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason)
		_finish()
		return
	_check(is_instance_valid(encounter.npc) and encounter.npc.is_inside_tree() and encounter.npc.sprite.texture != null, "native_composed_mira_visible")
	_check(str(encounter.npc.get_meta("svv_friend_head", "")).begins_with("head_f_"), "female_mira_field_identity")
	_check(Bonds.hearts(state, "acolyte") == 0, "spawn_not_meeting")
	encounter.interact()
	_check(encounter.phase == "waiting", "distant_interaction_rejected")
	# Position the QA player at the actual resolved location; this is fixture
	# setup, not evidence of manual navigation/pathfinding.
	world.player.global_position = encounter.encounter_pos
	encounter.interact()
	if not _check(encounter.phase == "defend" and encounter.enemy_ids.size() == Encounter.WAVE_SIZE, "native_three_enemy_rescue"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason)
		_finish()
		return
	_check(Bonds.hearts(state, "acolyte") == 0 and world.heroes.size() == 1, "no_friend_or_guest_before_rescue")
	# Actual attacks/AI, not forced HP or a simulated timer win.
	world.autopilot = true
	Engine.time_scale = 2.0
	deadline = Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline and encounter.phase == "defend" and world.running and not world.player.downed:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	world.autopilot = false
	if not _check(encounter.phase == "rescued" and encounter.defeated == Encounter.WAVE_SIZE and Bonds.hearts(state, "acolyte") == 1, "native_kills_rescue_one_heart"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason, " phase=", encounter.phase, " defeated=", encounter.defeated)
		_finish()
		return
	# Fixture: return to the actual NPC after battle; no fake quest credit.
	world.player.global_position = encounter.encounter_pos
	encounter.interact()
	if not _check(encounter.phase == "guest" and world.heroes.size() == 2 and is_instance_valid(encounter.guest), "actual_midrun_guest_joins"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason)
		_finish()
		return
	var mira: Player = encounter.guest
	var identity: Dictionary = SVVCompanionTown._resolved_look("acolyte")
	_check(mira.input is HeroInput.BotHero and mira.appearance.get("gender") == "f" and int(mira.appearance.get("hair", -1)) == int(identity.get("hair", -2)), "guest_native_ai_same_female_identity")
	_check(Bonds.profile(state, "acolyte").status == "quest" and Bonds.hearts(state, "acolyte") == 1, "guest_not_permanent_friend")
	_check(Save.setting("svv_offline_friends", []) == friends and Save.setting("svv_offline_party", []) == roster and world.coop_classes.is_empty(), "legacy_friend_and_party_unchanged")
	encounter.interact()
	_check(world.heroes.size() == 2, "repeat_interaction_no_duplicate_guest")
	var start: Vector3 = mira.global_position
	Input.action_press("move_right")
	await _wait(1.0)
	Input.action_release("move_right")
	await _wait(3.0)
	_check(is_instance_valid(mira) and mira.global_position.distance_to(start) > 0.05, "guest_native_ai_moves")
	# Persist just the QA relationship state using the native encrypted Save
	# interface. This is not the future production suspended-run adapter.
	Save.set_setting("svv_friend_bonds_v1", state.duplicate(true))
	Save.flush()
	Save.load_profile()
	var restored: Dictionary = Bonds.migrate(Save.setting("svv_friend_bonds_v1", {}), friends)
	_check(Bonds.hearts(restored, "acolyte") == 1 and Bonds.profile(restored, "acolyte").status == "quest", "qa_bond_state_survives_native_save_reload")
	_check(Save.setting("svv_offline_friends", []) == friends and Save.setting("svv_offline_party", []) == roster, "legacy_friend_and_party_survive_reload")
	_finish()
