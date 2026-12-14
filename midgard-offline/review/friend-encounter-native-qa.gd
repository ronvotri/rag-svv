extends Node
## Native scene acceptance: QA-only fixture setup, actual rescue kills via
## the real combat engine. Never set enemy HP, invoke die(), or force victory.
const Encounter = preload("res://addons/svv_offline/friend_encounter_native.gd")
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
const Catalog = preload("res://addons/svv_offline/friend_encounter_catalog.gd")
const Quest = preload("res://addons/svv_offline/friend_mira_quest.gd")
const Hunt = preload("res://addons/svv_offline/friend_elowen_quest.gd")
const Elowen = preload("res://addons/svv_offline/friend_elowen_native.gd")
const Scheduler = preload("res://addons/svv_offline/friend_encounter_scheduler.gd")
const Research = preload("res://addons/svv_offline/friend_eira_quest.gd")
const Eira = preload("res://addons/svv_offline/friend_eira_native.gd")
const SCHEDULE_SNAPSHOT_KEY := "svv_w45_schedule"
var errors: Array[String] = []

func _ready() -> void:
	# Keep the original process deadline authoritative; if a coroutine
	# errors out before _finish, report a useful bounded failure marker.
	get_tree().create_timer(270.0, true, false, true).timeout.connect(_watchdog)
	print("W45_NATIVE_QA BOOT")
	_run.call_deferred()

func _watchdog() -> void:
	_check(false, "native_qa_watchdog")
	_finish()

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
	if args.has("--eira-native-qa"):
		await _eira_native(args.has("--eira-resume-qa"))
		return
	if args.has("--friend-schedule-qa"):
		await _schedule_native(args.has("--friend-schedule-resume-qa"))
		return
	if args.has("--elowen-resume-qa"):
		await _elowen_resume()
		return
	if args.has("--elowen-native-qa"):
		await _elowen_leg("pay_cave" if args.has("--elowen-cave-qa") else "payon")
		return
	if args.has("--friend-journal-final-qa"):
		await _journal_final()
		return
	if args.has("--friend-resume-qa"):
		await _resume_run()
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
	await _journal_inspect(world, 0)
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
	# Do not press the general action here: in W45-03 it now starts the
	# supply hunt. Replay the join operation itself; it must do nothing.
	encounter._join_guest()
	_check(world.heroes.size() == 2 and not encounter.supply_started, "repeat_interaction_no_duplicate_guest")
	var start: Vector3 = mira.global_position
	Input.action_press("move_right")
	await _wait(1.0)
	Input.action_release("move_right")
	await _wait(3.0)
	_check(is_instance_valid(mira) and mira.global_position.distance_to(start) > 0.05, "guest_native_ai_moves")
	# The event now writes checkpoints itself; no fixture grant of quest progress.
	Save.flush()
	Save.load_profile()
	var restored: Dictionary = Bonds.migrate(Save.setting(Quest.KEY, {}), friends)
	_check(Bonds.hearts(restored, "acolyte") == 1 and Bonds.profile(restored, "acolyte").status == "quest", "qa_bond_state_survives_native_save_reload")
	_check(Save.setting("svv_offline_friends", []) == friends and Save.setting("svv_offline_party", []) == roster, "legacy_friend_and_party_survive_reload")
	# A controlled injured-player fixture proves the actual HP/interval guard,
	# not natural damage or an entire combat balance test.
	world.player.global_position = mira.global_position
	world.player.hp = world.player.max_hp * 0.5
	mira.hp = mira.max_hp
	encounter.heal_cooldown = 0.0
	var injured: float = world.player.hp
	var recovered: float = minf(world.player.max_hp - injured, ceilf(world.player.max_hp * 0.17))
	_check(encounter._try_guest_heal() and is_equal_approx(world.player.hp, injured + recovered), "guest_support_heals_actual_player_hp")
	_check(not encounter._try_guest_heal() and encounter.heal_cooldown > 0.0, "guest_support_cooldown_blocks_repeat")
	_check(not encounter._turn_in() and Bonds.hearts(state, "acolyte") == 1, "no_recruit_before_supply_objectives")
	_check(not encounter.supply_started and Quest.kills(state) == 0 and Quest.bags(state) == 0, "supply_not_started_before_request")
	encounter.interact()
	if not _check(encounter.supply_started and encounter.supply_targets.size() == Quest.TOKENS.size(), "native_supply_enemies_spawned"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason)
		_finish()
		return
	_check(Quest.kills(state) == 0 and Quest.bags(state) == 0, "spawn_does_not_grant_supply")
	encounter.interact()
	_check(world.heroes.size() == 2 and encounter.supply_targets.size() == Quest.TOKENS.size(), "repeat_supply_start_no_duplicate_wave")
	world.autopilot = true
	Engine.time_scale = 2.0
	deadline = Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline and encounter.phase == "guest" and world.running and not world.player.downed:
		if Quest.kills(state) == 3 and encounter.supply_nodes.size() == 3:
			break
		await get_tree().process_frame
	Engine.time_scale = 1.0
	world.autopilot = false
	if not _check(Quest.kills(state) == 3 and encounter.supply_nodes.size() == 3 and Quest.bags(state) == 0, "actual_native_deaths_drop_three_quest_bags"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason, " kills=", Quest.kills(state))
		_finish()
		return
	_check(not encounter._turn_in(), "kills_alone_cannot_recruit")
	var first_token: String = Quest.TOKENS[0]
	var first_bag: Node3D = encounter.supply_nodes[first_token]
	await _wait(0.35)
	var marked: bool = true
	for token in encounter.supply_nodes:
		var parcel: Node3D = encounter.supply_nodes[token]
		var beacon := parcel.get_node_or_null("SVVQuestBeacon") as Node3D
		var sign := beacon.get_node_or_null("QuestSign") as Label3D if is_instance_valid(beacon) else null
		marked = marked and is_instance_valid(sign) and sign.font_size >= 44 and sign.no_depth_test and beacon.has_node("QuestHalo") and beacon.visible
	var objective_hint := encounter.panel.find_child("FriendObjectiveHint",true,false) as Label
	_check(marked and is_instance_valid(objective_hint) and objective_hint.is_visible_in_tree() and objective_hint.text.contains("Túi tiếp tế"),"w49_real_bags_beacon_and_hint")
	# Test direct interaction range against the real parcel, then place the
	# QA avatar at the parcel. Actual manual navigation is not claimed.
	world.player.global_position = first_bag.global_position + Vector3(20.0, 0.0, 0.0)
	_check(not encounter._collect_bag(first_token) and Quest.bags(state) == 0, "distant_bag_pickup_rejected")
	world.player.global_position = first_bag.global_position
	await _wait(0.15)
	first_token = encounter._nearest_bag()
	await _journal_press_pad(JOY_BUTTON_A)
	_check(not first_token.is_empty() and Quest.bags(state) == 1, "w47_interaction_pad_pickup")
	if not _check(Quest.bags(state) == 1, "first_real_quest_pickup"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason)
		_finish()
		return
	_check(not encounter._collect_bag(first_token), "pickup_replay_rejected")
	await _wait(0.3)
	var remaining_beacons: int = 0
	for marker in get_tree().get_nodes_in_group(SVVUIAccess.FRIEND_OBJECTIVE_GROUP):
		if is_instance_valid(marker) and marker.get_meta("svv_objective_owner").get_ref() == encounter:
			remaining_beacons += 1
	_check(remaining_beacons == 2 and not encounter.supply_nodes.has(first_token),"w49_real_bag_pickup_removes_beacon")
	Save.flush()
	Save.load_profile()
	restored = Bonds.migrate(Save.setting(Quest.KEY, {}), friends)
	_check(Quest.kills(restored) == 3 and Quest.bags(restored) == 1 and Bonds.hearts(restored, "acolyte") == 1, "partial_supply_progress_survives_encrypted_reload")
	# Suspend the real native run. The new guest record is separate from
	# offline_party; the native save still contains the regular player.
	_check(world.running and is_instance_valid(mira) and mira.hp > 0.0, "live_guest_at_suspend")
	if not _check(RunSave.save(world), "native_suspend_writes_run"):
		_finish()
		return
	var suspended: Dictionary = RunSave.info()
	var transient: Dictionary = suspended.get(Encounter.SNAPSHOT_KEY, {})
	_check(suspended.get("offline_party", []).is_empty() and transient.get("serial", 0) == 1, "snapshot_guest_separate_from_party")
	_check(transient.get("hero", {}).get("class") == "acolyte" and is_equal_approx(float(transient.get("hero", {}).get("offline_hp", -1)), mira.hp), "snapshot_guest_native_hp")
	_check(Save.setting("svv_offline_party", []) == roster and not Save.setting(Quest.LEGACY_FRIENDS, []).has("acolyte"), "suspend_does_not_recruit_guest")
	Save.flush()
	# Stop the process here. The Python runner starts a second process
	# against the same isolated save path, not the same Node instances.
	_finish()


func _resume_run() -> void:
	if not _check(RunSave.exists(), "restart_native_snapshot_exists"):
		_finish()
		return
	var friends: Array = Save.setting(Quest.LEGACY_FRIENDS, []).duplicate(true)
	var roster: Array = Save.setting("svv_offline_party", []).duplicate(true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY, {}), friends)
	if not _check(Quest.kills(state) == 3 and Quest.bags(state) == 1 and Bonds.hearts(state, "acolyte") == 1, "restart_partial_quest_from_disk"):
		_finish()
		return
	var suspended: Dictionary = RunSave.info()
	var transient: Dictionary = suspended.get(Encounter.SNAPSHOT_KEY, {})
	var world: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await _wait(0.8)
	await _journal_inspect(world, 1)
	world.menus.auto_pick = true
	if not _check(RunSave.resume(world), "native_run_resume_after_process_restart"):
		_finish()
		return
	# Same single explicit continuation action as existing offline smoke;
	# no frame-by-frame force-close/unpause or replacement of the native run.
	world.menus.close()
	get_tree().paused = false
	world.autopilot = false
	if not _check(world.running and world.heroes.size() == 1 and world.coop_classes.is_empty(), "native_resume_regular_roster_without_guest"):
		_finish()
		return
	var encounter = Encounter.new()
	add_child(encounter)
	var wrong_snapshot: Dictionary = suspended.duplicate(true)
	wrong_snapshot[Encounter.SNAPSHOT_KEY]["serial"] = 99
	_check(not encounter.restore_guest(world, state, wrong_snapshot) and world.heroes.size() == 1, "wrong_run_serial_cannot_restore_guest")
	if not _check(encounter.restore_guest(world, state, suspended), "restore_native_guest_after_restart"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason)
		_finish()
		return
	var mira: Player = encounter.guest
	var saved: Dictionary = transient["hero"]
	_check(world.heroes.size() == 2 and world.coop_classes.is_empty() and mira.input is HeroInput.BotHero and mira.appearance.get("gender") == "f", "restored_guest_ai_identity_no_roster_change")
	_check(mira.level == int(saved.get("level", -1)) and is_equal_approx(mira.hp, float(saved.get("offline_hp", -1))), "restored_guest_level_and_hp")
	_check(not encounter.restore_guest(world, state, suspended) and world.heroes.size() == 2, "guest_restore_replay_rejected")
	_check(not encounter._collect_bag(Quest.TOKENS[0]) and Quest.bags(state) == 1, "collected_bag_cannot_respawn")
	# Start the remaining objective via proximity; only two uncollected
	# bags return because all three native kills were already committed.
	world.player.global_position = mira.global_position
	encounter.interact()
	if not _check(encounter.supply_started and encounter.supply_targets.is_empty() and encounter.supply_nodes.size() == 2 and not encounter.supply_nodes.has(Quest.TOKENS[0]), "restore_only_uncollected_bags_no_repeat_kills"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason)
		_finish()
		return
	var restored: Dictionary = {}
	for token in Quest.TOKENS.slice(1):
		if not _check(encounter.supply_nodes.has(token), "remaining_bag_exists_" + token):
			_finish()
			return
		var bag: Node3D = encounter.supply_nodes[token]
		world.player.global_position = bag.global_position
		if not _check(encounter._collect_bag(token), "real_pickup_" + token):
			_finish()
			return
	world.player.global_position = mira.global_position
	_check(Quest.ready(state, 1) and not Save.setting(Quest.LEGACY_FRIENDS, []).has("acolyte"), "three_bags_ready_not_yet_friend")
	encounter.interact()
	if not _check(encounter.phase == "friend" and Bonds.hearts(state, "acolyte") == 2 and Quest.bags(state) == 0, "turn_in_unlocks_two_hearts_consumes_bags"):
		print("W45_NATIVE_QA REASON ", encounter.error_reason)
		_finish()
		return
	_check(not encounter._turn_in() and world.heroes.size() == 2, "turn_in_replay_no_duplicate")
	Save.flush()
	Save.load_profile()
	var recruited: Array = Save.setting(Quest.LEGACY_FRIENDS, [])
	restored = Bonds.migrate(Save.setting(Quest.KEY, {}), recruited)
	_check(recruited.count("acolyte") == 1 and Quest.record(restored).get("delivered") == true and Bonds.hearts(restored, "acolyte") == 2, "atomic_recruitment_survives_native_save_reload")
	_check(Save.setting("svv_offline_party", []) == roster and world.coop_classes.is_empty(), "recruitment_does_not_autoequip_saved_party")
	_finish()


# W45-06: exercise the actual shared native Friends modal against the disk
# profile, not a second mock UI. No fixture grants quest progress.
func _journal_button(job: String) -> Button:
	for child in SVVAssistant.friend_list.get_children():
		if str(child.get_meta("friend_job", "")) == job:
			return child.get_meta("select_button", null) as Button
	return null


func _journal_select(job: String) -> bool:
	var button: Button = _journal_button(job)
	if not is_instance_valid(button):
		return false
	button.pressed.emit()
	return SVVAssistant.selected_class == job


func _journal_press_key(code: int) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
	await _wait(0.1)


func _journal_press_pad(button: int) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
	await _wait(0.1)


func _journal_inspect(w: World, expected: int) -> void:
	var prefix: String = "journal_%d_" % expected
	var prior_pause: bool = get_tree().paused
	var before_friends: Variant = Save.setting(Quest.LEGACY_FRIENDS, []).duplicate(true)
	var before_quests: Variant = Save.setting("svv_friend_quests", {}).duplicate(true)
	var before_party: Variant = Save.setting("svv_offline_party", []).duplicate(true)
	var before_bonds: Variant = Save.setting(Quest.KEY, {}).duplicate(true)
	w.menus.show_friends()
	await _wait(0.3)
	if not _check(SVVAssistant.panel.visible and SVVUIAccess.modal_root() == SVVAssistant.panel and get_tree().paused, prefix + "native_entry_opens_journal"):
		return
	var canonical: Array[String] = []
	var native_missing: Array[String] = []
	var complete_atlas := true
	for job in SVVAssistant.FRIEND_PROFILES:
		if not GameData.CLASSES.has(Catalog.native_job(str(job))):
			native_missing.append(job)
		if is_instance_valid(_journal_button(job)):
			canonical.append(job)
			complete_atlas = complete_atlas and SVVAssistant._portrait_texture(job) != null
	print("W45_NATIVE_QA ROSTER ", JSON.stringify({"visible":canonical,"native_missing":native_missing,"rows":SVVAssistant.friend_list.get_child_count()}))
	_check(canonical.size() == 11 and SVVAssistant.friend_list.get_child_count() == 11 and complete_atlas, prefix + "actual_eleven_portrait_rows")
	for job in native_missing:
		if _journal_select(job):
			var unavailable: Dictionary = SVVAssistant._journal_selected()
			_check(unavailable.get("native_available") == false and unavailable.get("active") == false and SVVAssistant.friend_action.disabled, prefix + "missing_class_locked_" + job)
		else:
			_check(false, prefix + "missing_class_profile_absent_" + job)
	# The canonical Nao profile is backed by the verified Super Novice
	# class. Native availability does not imply quest activation/recruitment.
	if _check(_journal_select("novice"), prefix + "native_select_nao"):
		var nao: Dictionary = SVVAssistant._journal_selected()
		_check(GameData.CLASSES.has("super_novice") and not GameData.CLASSES.has("novice") and nao.get("native_available") == true and nao.get("active") == false and nao.get("hidden") == true and SVVAssistant.friend_action.disabled, prefix + "nao_native_alias_available_event_locked")
		SVVAssistant._friend_action_pressed()
		_check(Save.setting("svv_friend_quests", {}) == before_quests and Save.setting(Quest.LEGACY_FRIENDS, []) == before_friends, prefix + "nao_unmet_no_menu_recruit")
	if _check(_journal_select("archer"), prefix + "native_select_elowen"):
		await _wait(0.15)
		var elowen: Dictionary = SVVAssistant._journal_selected()
		_check(elowen.get("location") == "Payon Forest" and elowen.get("hidden") == true and SVVAssistant.friend_details.text.contains("Đã gặp 0/2"), prefix + "payon_hint_two_unmet")
		_check(SVVAssistant.friend_details.text.contains("chưa thể săn gặp") and SVVAssistant.friend_action.disabled, prefix + "payon_unimplemented_not_falsely_available")
		var face: TextureRect = SVVAssistant.friend_portrait
		_check(face.texture != null and face.modulate.r < 0.3, prefix + "native_atlas_dimmed_before_meeting")
		# Even direct action calls cannot start the old global-stat quest.
		SVVAssistant._friend_action_pressed()
		_check(Save.setting("svv_friend_quests", {}) == before_quests, prefix + "unmet_menu_cannot_start_old_quest")
		_check(SVVAssistant.journal_stage_caption("payon").contains("2 nhân vật chưa mở sự kiện") and SVVAssistant.journal_stage_caption("unknown_stage").is_empty(), prefix + "verified_stage_caption_api")
	if _check(_journal_select("acolyte"), prefix + "native_select_mira"):
		await _wait(0.15)
		var row: Dictionary = SVVAssistant._journal_selected()
		_check(int(row.get("hearts", -1)) == expected and SVVAssistant.friend_details.text.contains("%d/10 tim" % expected), prefix + "actual_ten_heart_detail")
		if expected == 0:
			_check(row.get("name") == "???" and SVVAssistant.friend_action.disabled and SVVAssistant.friend_portrait.modulate.r < 0.3, prefix + "unmet_identity_hidden")
		elif expected == 1:
			_check(row.get("name") == "Mira" and row.get("status") == "quest" and SVVAssistant.friend_details.text.contains("Hạ quái: 3/3") and SVVAssistant.friend_details.text.contains("Túi tiếp tế: 1/3"), prefix + "actual_partial_quest_from_disk")
			_check(SVVAssistant.friend_action.disabled and SVVAssistant.friend_portrait.modulate == Color.WHITE, prefix + "guest_not_menu_recruitable")
			SVVAssistant._friend_action_pressed()
		else:
			_check(row.get("name") == "Mira" and row.get("recruited") == true and not SVVAssistant.friend_action.disabled and SVVAssistant.friend_action.text == "Mời vào tổ đội", prefix + "recruited_mira_invitable")
	_check(Save.setting(Quest.LEGACY_FRIENDS, []) == before_friends and Save.setting("svv_offline_party", []) == before_party and Save.setting("svv_friend_quests", {}) == before_quests and Save.setting(Quest.KEY, {}) == before_bonds, prefix + "read_only_render_and_blocked_actions")
	_check(SVVAssistant.back_button.is_visible_in_tree() and SVVAssistant.panel.get_global_rect().encloses(SVVAssistant.back_button.get_global_rect()), prefix + "fixed_back_inside_modal")
	if expected == 0:
		SVVAssistant.entry.grab_focus()
		await _journal_press_key(KEY_ESCAPE)
	elif expected == 1:
		SVVAssistant.back_button.pressed.emit()
	else:
		var pad: Node = w.get_meta("gamepad") as Node
		if is_instance_valid(pad):
			pad.set("test_pad", true)
			var targets: Array = pad.call("_targets")
			var target_paths: Array[String] = []
			for control in targets:
				if is_instance_valid(control):
					target_paths.append(str(control.get_path()))
			var modal: Node = SVVUIAccess.modal_root()
			print("W45_NATIVE_QA CONTROLLER ", JSON.stringify({"modal":str(modal.get_path()) if is_instance_valid(modal) else "", "targets":target_paths, "selected":SVVAssistant.selected_class}))
			_check(not targets.is_empty() and targets.all(func(c): return is_instance_valid(c) and SVVAssistant.panel.is_ancestor_of(c)), prefix + "controller_focus_trapped_in_journal")
			var all_rows := true
			for job in SVVAssistant.FRIEND_PROFILES:
				var row_button: Button = _journal_button(job)
				all_rows = all_rows and is_instance_valid(row_button) and targets.has(row_button)
			_check(all_rows and targets.has(SVVAssistant.back_button) and targets.has(SVVAssistant.friend_action), prefix + "controller_all_rows_back_and_invite")
			# Change selection first, so A must actually select Mira.
			_journal_select("archer")
			await _wait(0.15)
			if is_instance_valid(_journal_button("acolyte")):
				pad.call("_go_to", _journal_button("acolyte"))
				await _journal_press_pad(JOY_BUTTON_A)
				_check(SVVAssistant.selected_class == "acolyte", prefix + "controller_selects_native_row")
			await _journal_press_pad(JOY_BUTTON_DPAD_DOWN)
			var focus: Control = get_viewport().gui_get_focus_owner()
			_check(is_instance_valid(focus) and SVVAssistant.panel.is_ancestor_of(focus), prefix + "controller_dpad_stays_inside")
			await _journal_press_pad(JOY_BUTTON_B)
		else:
			_check(false, prefix + "native_controller_missing")
	_check(not SVVAssistant.panel.visible and get_tree().paused == prior_pause, prefix + "modal_close_restores_pause")
	# Only recover from a failed UI probe so the existing gameplay tests can
	# still emit diagnostics. Failure remains recorded and fails the job.
	if SVVAssistant.panel.visible:
		SVVAssistant._close()


func _journal_final() -> void:
	var friends: Array = Save.setting(Quest.LEGACY_FRIENDS, [])
	var roster: Array = Save.setting("svv_offline_party", [])
	if not _check(friends.count("acolyte") == 1 and roster.is_empty(), "journal_final_loads_real_recruited_profile"):
		_finish()
		return
	# Clear the finished QA adventure snapshot only in this third disposable
	# process, then enter actual town to exercise normal party setup.
	RunSave.clear()
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.enter_town("mage")
	await _wait(0.5)
	await _journal_inspect(w, 2)
	w.menus.show_friends()
	await _wait(0.2)
	if not _check(SVVAssistant.panel.visible and _journal_select("acolyte"), "journal_final_reopen_mira"):
		_finish()
		return
	SVVAssistant.friend_action.pressed.emit()
	await _wait(0.2)
	_check(Save.setting("svv_offline_party", []) == ["acolyte"] and w.coop_classes == ["acolyte"] and SVVAssistant.friend_action.text == "Rời tổ đội", "journal_real_invite_updates_native_party")
	SVVAssistant.friend_action.pressed.emit()
	await _wait(0.2)
	_check(Save.setting("svv_offline_party", []) == [] and w.coop_classes.is_empty() and Save.setting(Quest.LEGACY_FRIENDS, []).count("acolyte") == 1, "journal_remove_keeps_friendship")
	SVVAssistant.back_button.pressed.emit()
	await _check_preparation_captions(w)
	# Prepare next encounter without inventing monster IDs or replacing art.
	var stage: Dictionary = GameData.STAGES["payon"]
	var stage_json: String = JSON.stringify(stage)
	var mob_ids: Array[String] = []
	for id in GameData.MONSTERS:
		var monster: Variant = GameData.MONSTERS[id]
		if monster is Dictionary and stage_json.contains('"' + str(id) + '"') \
			and float(monster.get("hp", monster.get("max_hp", 0))) > 0.0 and not monster.get("dummy", false):
			mob_ids.append(str(id))
	mob_ids.sort()
	var look: Dictionary = SVVCompanionTown._resolved_look("archer")
	var sprite_id: String = SVVCompanionTown._first_original_sprite("archer")
	var sprite: RoSprite = SVVCompanionTown._composed_original_sprite("archer", sprite_id) if not sprite_id.is_empty() else null
	_check(not mob_ids.is_empty() and str(stage.get("map", "")) == "pay_fild07", "elowen_payon_native_monster_candidates")
	_check(sprite != null and look.get("gender") == "f" and str(look.get("head_key", "")).begins_with("head_f_"), "elowen_native_female_composed_asset")
	print("W45_NATIVE_QA ELOWEN_CONTRACT ", JSON.stringify({"stage":"payon","map":"pay_fild07","monster_candidates":mob_ids.slice(0, 20),"body":sprite_id,"head":str(look.get("head_key", "")),"scope":"asset and stage data only, no encounter"}))
	# Read the second native map and distinguish ordinary spawn IDs from
	# other references (MVP, loot, etc.) before authoring combat objectives.
	for stage_id in ["payon", "pay_cave"]:
		var native_stage: Dictionary = GameData.STAGES.get(stage_id, {})
		var spawn_text: String = JSON.stringify(native_stage.get("spawns", []))
		var ordinary: Array[String] = []
		for id in GameData.MONSTERS:
			var row: Variant = GameData.MONSTERS[id]
			if row is Dictionary and float(row.get("hp", row.get("max_hp", 0))) > 0.0 and not row.get("dummy", false) and spawn_text.contains('"' + str(id) + '"'):
				ordinary.append(str(id))
		ordinary.sort()
		print("W45_NATIVE_QA ELOWEN_LEG ", JSON.stringify({"stage":stage_id,"map":str(native_stage.get("map","")),"unlock":str(native_stage.get("unlock","")),"spawn_candidates":ordinary,"scope":"ordinary stage spawn table; no objective or recruitment"}))
		var expected_map: String = "pay_fild07" if stage_id == "payon" else "pay_dun04"
		_check(str(native_stage.get("map","")) == expected_map and not ordinary.is_empty(), "elowen_native_spawn_contract_" + stage_id)
	_check(Hunt.native_contract(GameData.STAGES, GameData.MONSTERS), "elowen_exact_native_quest_targets")
	Save.flush()
	_finish()


func _check_preparation_captions(w: World) -> void:
	# Use the audited original menu route; no save edit to unlock Payon.
	# This is explicit preparation-screen QA, not a claim that a locked
	# stage can be chosen through ordinary map progression.
	var before: Dictionary = Save.data.duplicate(true)
	w.menus.show_server_select("mage")
	await _wait(0.4)
	var visible_grid: Dictionary = {}
	var visible_previews: Array[String] = []
	var screen_scripts: Array[String] = []
	for node in w.menus.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree():
			continue
		if node.has_meta("svv_friend_grid_counters"):
			visible_grid.merge(node.get_meta("svv_friend_grid_counters"), true)
		if node.name == "SVVFriendPreviewCaption":
			visible_previews.append(str(node.get_meta("svv_friend_stage", "")))
		var script: Script = node.get_script()
		if script != null and not screen_scripts.has(script.resource_path):
			screen_scripts.append(script.resource_path)
	print("W45_NATIVE_QA SELECTOR ", JSON.stringify({"grid":visible_grid,"previews":visible_previews,"visible_script_paths":screen_scripts.slice(0,30)}))
	var real_world_selector: Control
	for node in w.menus.find_children("*", "Control", true, false):
		var script: Script = node.get_script()
		if node.is_visible_in_tree() and script != null and script.resource_path == "res://scripts/ui/world_select.gd":
			real_world_selector = node as Control
			break
	if _check(is_instance_valid(real_world_selector), "native_actual_world_selector"):
		var prontera_visible := false
		for node in real_world_selector.find_children("*", "Label", true, false):
			if node.is_visible_in_tree() and node.get_meta("svv_friend_stage", "") == "prontera":
				prontera_visible = node.get_meta("svv_friend_count", "") == "Bạn 1/2" and node.text.begins_with("Bạn 1/2 · ") and node.size.x > 0.0 and node.size.y > 0.0 and node.mouse_filter == Control.MOUSE_FILTER_IGNORE
		_check(prontera_visible, "native_selector_visible_prontera_counter")
		# Exercise the actual card factory for locked Payon without modifying
		# native map unlocks or simulating a successful region navigation.
		var payon_card: Control = real_world_selector.call("_map_card", "payon")
		if _check(is_instance_valid(payon_card), "native_selector_payon_card_factory"):
			var counter: Label = payon_card.find_child("SVVFriendMapCounter", true, false) as Label
			_check(is_instance_valid(counter) and counter.text.begins_with("Bạn 0/2 · ") and counter.get_meta("svv_friend_stage", "") == "payon", "native_selector_payon_card_counter")
			payon_card.free()
	for stage in ["prontera", "payon"]:
		w.menus.show_prep(stage)
		await _wait(0.3)
		var captions: Array[Node] = w.menus.find_children("SVVFriendStageCaption", "Label", true, false)
		var shown: Array[Label] = []
		for node in captions:
			if node.is_visible_in_tree():
				shown.append(node as Label)
		if not _check(shown.size() == 1, "native_prep_one_caption_" + stage):
			continue
		var caption: Label = shown[0]
		_check(caption.get_meta("svv_friend_stage", "") == stage and caption.text == SVVAssistant.journal_stage_caption(stage),
			"native_prep_correct_stage_" + stage)
		var expected := "Bạn bè: 1/2 · Đã gặp: 1/2" if stage == "prontera" else "Bạn bè: 0/2 · Đã gặp: 0/2"
		_check(caption.text.contains(expected), "native_prep_counts_" + stage)
		_check(caption.size.x > 0.0 and caption.size.y > 0.0 and caption.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"native_prep_layout_" + stage)
		# Return through native map selector before testing another map.
		w.menus.show_server_select("mage")
		await _wait(0.2)
	w.menus.close()
	await _wait(0.2)
	w.menus.show_teleporter("mage")
	await _wait(0.3)
	var misplaced := false
	for node in w.menus.find_children("SVVFriendStageCaption", "Label", true, false):
		if node.is_visible_in_tree():
			misplaced = true
	_check(not misplaced, "native_training_teleporter_no_friend_caption")
	_check(Save.setting(Quest.KEY, {}) == before.get("settings", {}).get(Quest.KEY, {}) and
		Save.setting(Quest.LEGACY_FRIENDS, []) == before.get("settings", {}).get(Quest.LEGACY_FRIENDS, []),
		"native_prep_read_only_relationship")
	w.menus.close()


func _elowen_leg(stage: String) -> void:
	# Separate QA disk profile: direct map startup, not proof of completing
	# native unlock requirements. No stage-clear flag or enemy HP is edited.
	RunSave.clear()
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var start: Dictionary = Bonds.migrate(Save.setting(Quest.KEY, {}), Save.setting(Quest.LEGACY_FRIENDS, []))
	var leg: int = 1 if stage == "payon" else 2
	if not _check(Hunt.stage_for(start) == stage and (leg == 1 or Hunt.record(start).get("chapter") == 1), "elowen_disk_chapter_" + stage):
		_finish()
		return
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.enter_town("mage")
	await _wait(0.5)
	w.menus.auto_pick = true
	w.coop_classes.clear()
	w.training = false
	w.festival_mode = false
	w.set_stage(stage)
	w.start_run("mage")
	var deadline: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
		await get_tree().process_frame
	if not _check(w.running and is_instance_valid(w.player) and w.map != null and str(w.stage_id) == stage and not get_tree().paused, "elowen_real_adventure_" + stage):
		_finish()
		return
	print("W45_NATIVE_QA ELOWEN_MAP_FIXTURE ", JSON.stringify({"stage":stage,"native_unlocked":w.is_stage_unlocked(stage),"direct":true}))
	w.autopilot = false
	var encounter = Elowen.new()
	add_child(encounter)
	if not _check(encounter.begin(w, leg, true), "elowen_native_encounter_" + stage):
		print("W45_NATIVE_QA REASON ", encounter.reason)
		_finish()
		return
	_check(is_instance_valid(encounter.npc) and encounter.npc.sprite.texture != null and str(encounter.npc.get_meta("svv_friend_head", "")).begins_with("head_f_"), "elowen_native_sprite_" + stage)
	encounter.interact()
	_check(encounter.phase == "waiting", "elowen_distant_interaction_" + stage)
	w.player.global_position = encounter.point
	encounter.interact()
	var partial: bool = OS.get_cmdline_user_args().has("--elowen-partial-spawn-fixture")
	var expected_targets: int = 1 if partial else 3
	if not _check(encounter.phase == "hunt" and encounter.targets.size() == expected_targets and is_instance_valid(encounter.guest) and w.heroes.size() == 2, "elowen_guest_and_targets_" + stage):
		print("W45_NATIVE_QA REASON ", encounter.reason)
		_finish()
		return
	var look: Dictionary = SVVCompanionTown._resolved_look("archer")
	_check(encounter.guest.input is HeroInput.BotHero and encounter.guest.appearance.get("gender") == "f" and int(encounter.guest.appearance.get("hair", -1)) == int(look.get("hair", -2)), "elowen_guest_native_identity_" + stage)
	_check(not Save.setting(Quest.LEGACY_FRIENDS, []).has("archer") and Save.setting("svv_offline_party", []).is_empty() and w.coop_classes.is_empty(), "elowen_guest_not_friend_" + stage)
	w.autopilot = true
	Engine.time_scale = 2.0
	deadline = Time.get_ticks_msec() + 100000
	while Time.get_ticks_msec() < deadline and encounter.phase == "hunt" and not encounter.targets.is_empty() and w.running and not w.player.downed:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	if partial:
		if not _check(stage == "payon" and encounter.phase == "hunt" and encounter.targets.is_empty() and Hunt.remaining(encounter.state).size() == 2 and not Hunt.ready(encounter.state, leg, stage), "elowen_real_first_kill_before_suspend"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		if not _check(RunSave.save(w), "elowen_native_suspend_writes_run"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		var block: Dictionary = snapshot.get(Hunt.SNAPSHOT_KEY, {})
		_check(Hunt.snapshot_matches(encounter.state, snapshot, stage) and snapshot.get("offline_party", []).is_empty() and is_equal_approx(float(block.get("hero", {}).get("offline_hp", -1)), encounter.guest.hp), "elowen_snapshot_separate_native_hp")
		_check(not Save.setting(Quest.LEGACY_FRIENDS, []).has("archer") and Save.setting("svv_offline_party", []).is_empty(), "elowen_suspend_not_recruited")
		Save.flush()
		_finish()
		return
	if not _check(Hunt.ready(encounter.state, leg, stage) and encounter.targets.is_empty(), "elowen_real_native_kills_" + stage):
		print("W45_NATIVE_QA REASON ", encounter.reason, " phase=", encounter.phase, " remaining=", Hunt.remaining(encounter.state))
		_finish()
		return
	w.player.global_position = encounter.guest.global_position
	encounter.interact()
	_check(encounter.phase == "chapter_done" and Hunt.record(encounter.state).get("chapter") == leg, "elowen_turn_in_" + stage)
	var legacy: Array = Save.setting(Quest.LEGACY_FRIENDS, [])
	_check(legacy.has("archer") == (leg == 2) and Bonds.hearts(encounter.state, "archer") == leg and Save.setting("svv_offline_party", []).is_empty(), "elowen_correct_friend_boundary_" + stage)
	_check(Hunt.record(Save.setting(Quest.KEY, {})).get("chapter") == leg, "elowen_persistent_chapter_" + stage)
	Save.flush()
	_finish()


func _elowen_resume() -> void:
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY, {}), Save.setting(Quest.LEGACY_FRIENDS, []))
	if not _check(RunSave.exists() and Hunt.remaining(state).size() == 2 and Hunt.active(state, 1, "payon"), "elowen_restart_partial_disk"):
		_finish()
		return
	var snapshot: Dictionary = RunSave.info()
	var block: Dictionary = snapshot.get(Hunt.SNAPSHOT_KEY, {})
	if not _check(Hunt.snapshot_matches(state, snapshot, "payon"), "elowen_restart_snapshot_matches"):
		_finish()
		return
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	if not _check(RunSave.resume(w), "elowen_native_resume_after_restart"):
		_finish()
		return
	w.menus.close()
	get_tree().paused = false
	w.autopilot = false
	if not _check(w.running and str(w.stage_id) == "payon" and w.heroes.size() == 1 and w.coop_classes.is_empty(), "elowen_resume_regular_roster"):
		_finish()
		return
	var encounter = Elowen.new()
	add_child(encounter)
	var wrong: Dictionary = snapshot.duplicate(true)
	wrong[Hunt.SNAPSHOT_KEY]["serial"] = 99
	_check(not encounter.restore_guest(w, wrong, true) and w.heroes.size() == 1, "elowen_wrong_snapshot_serial_rejected")
	if not _check(encounter.restore_guest(w, snapshot, true), "elowen_restore_native_guest"):
		print("W45_NATIVE_QA REASON ", encounter.reason)
		_finish()
		return
	var guest: Player = encounter.guest
	var hero: Dictionary = block["hero"]
	_check(w.heroes.size() == 2 and w.coop_classes.is_empty() and guest.input is HeroInput.BotHero and guest.appearance.get("gender") == "f" and guest.level == int(hero.get("level", -1)) and is_equal_approx(guest.hp, float(hero.get("offline_hp", -1))), "elowen_restored_guest_identity_hp")
	_check(not encounter.restore_guest(w, snapshot, true) and w.heroes.size() == 2, "elowen_restore_replay_rejected")
	var left: Dictionary = Hunt.remaining(state)
	var matches: bool = encounter.targets.size() == 2
	for token in encounter.targets:
		matches = matches and left.has(token)
	_check(matches, "elowen_only_two_missing_targets_respawn")
	w.autopilot = true
	Engine.time_scale = 2.0
	var deadline: int = Time.get_ticks_msec() + 100000
	while Time.get_ticks_msec() < deadline and encounter.phase == "hunt" and not encounter.targets.is_empty() and w.running and not w.player.downed:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	if not _check(Hunt.ready(encounter.state, 1, "payon") and encounter.targets.is_empty(), "elowen_real_native_kills_payon"):
		print("W45_NATIVE_QA REASON ", encounter.reason, " remaining=", Hunt.remaining(encounter.state))
		_finish()
		return
	w.player.global_position = guest.global_position
	encounter.interact()
	_check(encounter.phase == "chapter_done" and Hunt.record(encounter.state).get("chapter") == 1, "elowen_turn_in_payon")
	_check(not Save.setting(Quest.LEGACY_FRIENDS, []).has("archer") and Bonds.hearts(encounter.state, "archer") == 1 and Save.setting("svv_offline_party", []).is_empty(), "elowen_correct_friend_boundary_payon")
	_check(Hunt.record(Save.setting(Quest.KEY, {})).get("chapter") == 1, "elowen_persistent_chapter_payon")
	if _check(RunSave.save(w), "elowen_completed_chapter_snapshot"):
		_check(Hunt.snapshot_matches(encounter.state, RunSave.info(), "payon"), "elowen_completed_snapshot_does_not_restart_hunt")
	Save.flush()
	_finish()


# Object.get accepts only the property name. Dictionary.get may also take
# a default. Keep these APIs distinct and validate the retrieved payload.
func _runtime_decision(runtime: Node) -> Dictionary:
	if not is_instance_valid(runtime):
		return {}
	var value: Variant = runtime.get("decision")
	return value if value is Dictionary else {}


func _wait_schedule_runtime(w: World) -> Node:
	var deadline: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		var runtime: Node = w.get_node_or_null("SVVW45Runtime")
		if is_instance_valid(runtime) and runtime.get("status") not in ["idle", "armed"]:
			return runtime
		await get_tree().process_frame
	return null


func _schedule_native(resume: bool) -> void:
	# Native lifecycle tests use an independent disk profile. Do not force
	# map unlock, encounter roll or combat outcomes.
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	if resume:
		if not _check(RunSave.exists(), "schedule_native_restart_has_run"):
			_finish()
			return
		var before: Dictionary = RunSave.info()
		var old: Dictionary = before.get(SCHEDULE_SNAPSHOT_KEY, {})
		if not _check(not old.is_empty() and old.get("job") == "acolyte" and int(old.get("serial", 0)) == 1, "schedule_native_restart_saved_decision"):
			_finish()
			return
		if not _check(RunSave.resume(w), "schedule_native_resume_original_route"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		var runtime: Node = await _wait_schedule_runtime(w)
		if not _check(is_instance_valid(runtime) and runtime.get("status") == "existing" and Quest.same(_runtime_decision(runtime), old), "schedule_native_resume_same_decision"):
			_finish()
			return
		var adapter: Node = runtime.get("adapter")
		_check(is_instance_valid(adapter) and adapter.get("phase") == "waiting" and is_instance_valid(adapter.get("npc")) and w.heroes.size() == 1, "schedule_native_resume_same_npc_no_guest")
		# Explicitly discard the old suspended run, then leave through town.
		RunSave.clear()
		w.enter_town("mage")
		await _wait(0.4)
		var state := Scheduler._state(Save.data)
		_check(state["active_run"].is_empty() and int(state["last_run_serial"]) == 1 and state["misses"].is_empty(), "schedule_native_town_abandon_no_pity")
		w.menus.auto_pick = true
		w.training = false
		w.festival_mode = false
		w.set_stage("prontera")
		w.start_run("mage")
		runtime = await _wait_schedule_runtime(w)
		_check(is_instance_valid(runtime) and runtime.get("status") == "new" and int(_runtime_decision(runtime).get("serial", 0)) == 2 and _runtime_decision(runtime).get("job") == "acolyte", "schedule_native_new_adventure_next_serial")
		Save.flush()
		_finish()
		return
	if not _check(not RunSave.exists() and Scheduler._state(Save.data).get("active_run", {}).is_empty(), "schedule_native_fresh_profile"):
		_finish()
		return
	w.enter_town("mage")
	await _wait(0.4)
	w.menus.auto_pick = true
	w.coop_classes.clear()
	w.training = false
	w.festival_mode = false
	w.set_stage("prontera")
	w.start_run("mage")
	var runtime: Node = await _wait_schedule_runtime(w)
	if not _check(is_instance_valid(runtime) and runtime.get("status") == "new" and _runtime_decision(runtime).get("job") == "acolyte", "schedule_native_start_automatically_spawns"):
		if is_instance_valid(runtime):
			print("W45_NATIVE_QA REASON ", runtime.get("reason"))
		_finish()
		return
	var adapter: Node = runtime.get("adapter")
	_check(is_instance_valid(adapter) and adapter.get("phase") == "waiting" and is_instance_valid(adapter.get("npc")) and w.heroes.size() == 1, "schedule_native_waiting_real_npc")
	var state := Scheduler._state(Save.data)
	_check(Bonds.hearts(state, "acolyte") == 0 and state["active_run"].get("scheduler_version") == 1 and int(state["active_run"].get("serial", 0)) == 1, "schedule_native_persisted_before_meeting")
	w.autopilot = false
	if _check(RunSave.save(w), "schedule_native_waiting_suspend"):
		_check(Quest.same(RunSave.info().get(SCHEDULE_SNAPSHOT_KEY, {}), _runtime_decision(runtime)), "schedule_native_snapshot_durable_decision")
	Save.flush()
	_finish()


func _eira_native(resume: bool) -> void:
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY, {}), Save.setting(Quest.LEGACY_FRIENDS, []))
	if not _check(Research.native_contract(GameData.STAGES, GameData.MONSTERS), "eira_actual_native_target_contract"):
		_finish()
		return
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var encounter = Eira.new()
	add_child(encounter)
	var deadline: int
	if resume:
		if not _check(RunSave.exists() and Research.remaining_targets(state).size() == 2 and Research.remaining_reagents(state).size() == 1, "eira_restart_partial_disk"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		var block: Dictionary = snapshot.get(Research.SNAPSHOT_KEY, {})
		if not _check(Research.snapshot_matches(state, snapshot, "pay_cave") and snapshot.get("offline_party", []).is_empty(), "eira_snapshot_separate_guest"):
			_finish()
			return
		if not _check(RunSave.resume(w), "eira_resume_native_route"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		var wrong: Dictionary = snapshot.duplicate(true)
		wrong[Research.SNAPSHOT_KEY]["serial"] = 99
		_check(not encounter.restore_guest(w, wrong, true) and w.heroes.size() == 1, "eira_wrong_serial_no_guest")
		if not _check(encounter.restore_guest(w, snapshot, true) and encounter.targets.size() == 2 and encounter.crystals.size() == 1, "eira_restore_only_missing_objectives"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		var saved_hero: Dictionary = block["hero"]
		_check(w.heroes.size() == 2 and encounter.guest.input is HeroInput.BotHero and encounter.guest.level == int(saved_hero.get("level", -1)) and is_equal_approx(encounter.guest.hp, float(saved_hero["offline_hp"])), "eira_restored_native_hp_level")
		_check(not encounter.restore_guest(w, snapshot, true) and w.heroes.size() == 2, "eira_restore_replay_rejected")
	else:
		if not _check(not RunSave.exists() and state["active_run"].is_empty(), "eira_fresh_isolated_profile"):
			_finish()
			return
		w.enter_town("mage")
		await _wait(0.5)
		w.menus.auto_pick = true
		w.coop_classes.clear()
		w.training = false
		w.festival_mode = false
		w.set_stage("pay_cave")
		w.start_run("mage")
		deadline = Time.get_ticks_msec() + 25000
		while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
			await get_tree().process_frame
		if not _check(w.running and is_instance_valid(w.player) and w.map != null and str(w.stage_id) == "pay_cave" and not get_tree().paused, "eira_real_pay_cave_fixture"):
			_finish()
			return
		print("W45_NATIVE_QA EIRA_MAP_FIXTURE ", JSON.stringify({"stage":"pay_cave","native_unlocked":w.is_stage_unlocked("pay_cave"),"direct":true}))
		w.autopilot = false
		if not _check(encounter.begin(w, 1, true), "eira_native_encounter"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		_check(is_instance_valid(encounter.npc) and encounter.npc.sprite.texture != null and str(encounter.npc.get_meta("svv_friend_head", "")).begins_with("head_f_"), "eira_native_composed_sprite")
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1, "eira_distant_interaction_rejected")
		w.player.global_position = encounter.point
		encounter.interact()
		if not _check(encounter.phase == "research" and encounter.targets.size() == 1 and encounter.crystals.size() == 2 and w.heroes.size() == 2, "eira_guest_real_crystals_and_target"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		var look: Dictionary = SVVCompanionTown._resolved_look("mage")
		_check(encounter.guest.input is HeroInput.BotHero and encounter.guest.appearance.get("gender") == "f" and int(encounter.guest.appearance.get("hair", -1)) == int(look.get("hair", -2)), "eira_native_guest_identity")
		_check(Bonds.hearts(encounter.state, "mage") == 1 and not Save.setting(Quest.LEGACY_FRIENDS, []).has("mage"), "eira_guest_not_permanent_friend")
		var token: String = str(encounter.crystals.keys()[0])
		_check(not encounter._collect_crystal(token), "eira_distant_crystal_rejected")
		var crystal: Node3D = encounter.crystals[token]
		w.player.global_position = crystal.global_position
		if not _check(encounter._collect_crystal(token) and Research.remaining_reagents(encounter.state).size() == 1 and Research.remaining_targets(encounter.state).size() == 3, "eira_independent_real_crystal_pickup"):
			_finish()
			return
		_check(not encounter._collect_crystal(token), "eira_crystal_replay_rejected")
	w.autopilot = true
	Engine.time_scale = 2.0
	deadline = Time.get_ticks_msec() + 100000
	while Time.get_ticks_msec() < deadline and encounter.phase == "research" and not encounter.targets.is_empty() and w.running and not w.player.downed:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	var left: int = 0 if resume else 2
	if not _check(encounter.phase == "research" and encounter.targets.is_empty() and Research.remaining_targets(encounter.state).size() == left, "eira_real_remaining_kills" if resume else "eira_real_first_kill"):
		print("W45_NATIVE_QA REASON ", encounter.reason)
		_finish()
		return
	if not resume:
		if _check(RunSave.save(w), "eira_native_suspend"):
			_check(Research.snapshot_matches(encounter.state, RunSave.info(), "pay_cave") and not Save.setting(Quest.LEGACY_FRIENDS, []).has("mage"), "eira_native_suspend_guest_not_recruited")
		Save.flush()
		_finish()
		return
	w.player.global_position = encounter.guest.global_position
	_check(not Research.ready(encounter.state, 1, "pay_cave"), "eira_kills_missing_crystal_not_ready")
	var last_token: String = str(encounter.crystals.keys()[0])
	var last_crystal: Node3D = encounter.crystals[last_token]
	w.player.global_position = last_crystal.global_position
	if not _check(encounter._collect_crystal(last_token) and Research.ready(encounter.state, 1, "pay_cave"), "eira_final_real_crystal_ready"):
		_finish()
		return
	w.player.global_position = encounter.guest.global_position
	encounter.interact()
	_check(encounter.phase == "friend" and Save.setting(Quest.LEGACY_FRIENDS, []).has("mage") and Bonds.hearts(encounter.state, "mage") == 2 and Research.record(encounter.state).get("collected", []).is_empty() and Save.setting("svv_offline_party", []).is_empty(), "eira_native_turn_in_recruits")
	Save.flush()
	_check(Research.record(Save.setting(Quest.KEY, {})).get("delivered") == true, "eira_native_persistent_completion")
	if _check(RunSave.save(w), "eira_completed_snapshot"):
		_check(Research.snapshot_matches(encounter.state, RunSave.info(), "pay_cave"), "eira_completed_snapshot_matches")
	_finish()
