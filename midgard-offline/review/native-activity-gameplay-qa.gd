extends Node
## Disposable real-engine acceptance probe. Requires a fresh isolated QA profile.
## A Festival fixture is generated from an actual training hero through the
## publisher's training controls and RunSave.hero_snapshot; no player profile,
## enemy HP, damage result or Festival timer is fabricated.
var errors: Array[String] = []
var output_dir := ""
var festival_checks := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("NATIVE_ACTIVITY_GAMEPLAY_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors.append(label)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _capture(name: String) -> void:
	if output_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var picture: Image = get_viewport().get_texture().get_image()
	_check(picture != null and not picture.is_empty() and picture.save_png(output_dir.path_join(name + ".png")) == OK, "capture_" + name)


func _card(node: Node, activity: String) -> Button:
	if node is Button and node.is_visible_in_tree() and str(node.get_meta("svv_destination", "")) == activity:
		return node as Button
	for child in node.get_children():
		var found: Button = _card(child, activity)
		if is_instance_valid(found):
			return found
	return null


func _button(node: Node, captions: Array[String]) -> Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled:
		if str(node.text).strip_edges().to_lower() in captions or tr(str(node.text)).strip_edges().to_lower() in captions:
			return node as Button
	for child in node.get_children():
		var found: Button = _button(child, captions)
		if is_instance_valid(found):
			return found
	return null


func _texts(node: Node) -> String:
	var result := ""
	if (node is Label or node is Button or node is RichTextLabel) and node.is_visible_in_tree():
		result = str(node.text) + " " + tr(str(node.text))
	for child in node.get_children():
		result += " " + _texts(child)
	return result.to_lower()


func _stable_progress() -> Dictionary:
	var result: Dictionary = {}
	# Excludes settings: native menus remember graphics/last-choice preferences,
	# and the addon stores independent local records under settings.
	for key in ["zeny", "coins", "classes", "upgrades", "cards", "card_slots", "pets", "pet", "storage", "materials", "stats"]:
		var value: Variant = Save.data.get(key)
		result[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	return JSON.parse_string(JSON.stringify(result)) as Dictionary


func _open_card(world: World, activity: String, cid: String) -> bool:
	world.menus.show_teleporter(cid)
	await _wait(0.2)
	var button: Button = _card(world.menus, activity)
	_check(is_instance_valid(button) and not button.disabled, activity + "_real_card_enabled")
	if not is_instance_valid(button) or button.disabled:
		return false
	button.pressed.emit()
	return true


func _await_training(world: World, class_id: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if world.running and world.training and not world.festival_mode and is_instance_valid(world.player) and world.map != null and world.menus._mode in ["", "closed"] and not get_tree().paused:
			break
		await get_tree().process_frame
	var entered: bool = world.running and world.training and not world.festival_mode and is_instance_valid(world.player) and world.map != null
	_check(entered, "training_native_map_hero")
	if entered:
		_check(world.player.class_id == class_id and world.map.map_name == str(GameData.STAGES[GameData.TRAINING_STAGE].map), "training_current_class_and_original_map")
	return entered


func _training(world: World, cid: String) -> Dictionary:
	if not await _open_card(world, "training", cid) or not await _await_training(world, cid):
		return {}
	_check(world.heroes.size() == 3 and world.heroes[1].input is HeroInput.BotHero and world.heroes[2].input is HeroInput.BotHero, "training_native_ai_companions_join")
	world.autopilot = false
	var position_before: Vector3 = world.player.position
	Input.action_press("move_right")
	await _wait(0.5)
	Input.action_release("move_right")
	_check(world.player.position.distance_to(position_before) > 0.05, "training_native_movement")
	# These are the same controls exposed by the native training panel.
	world.training_dummies(1)
	await _wait(0.2)
	var dummy: Enemy
	for enemy in world.enemies:
		if is_instance_valid(enemy) and not enemy.dead and enemy.max_hp > 0.0 and bool(enemy.def.get("dummy", false)):
			dummy = enemy
			break
	_check(is_instance_valid(dummy) and dummy.max_hp > 0.0, "training_real_dummy_spawned")
	if not is_instance_valid(dummy):
		return {}
	var dummy_hp: float = dummy.hp
	dummy.set_meta("svv_activity_target", true)
	world.player.add_skill("fire_bolt")
	world.player.recompute()
	world.reset_meter()
	world.autopilot = false
	var deadline: int = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and (not dummy.has_meta("svv_activity_hit_hp") or float(world.meter_stats.get("total", 0.0)) <= 0.0):
		await get_tree().process_frame
	# Immortal native dummies reset their HP after every hit. The review-only
	# observer records the real post-hurt HP before that reset, without changing
	# damage or HP. The actual native meter must independently count the hit.
	_check(dummy.has_meta("svv_activity_hit_hp") and float(dummy.get_meta("svv_activity_hit_hp", dummy_hp)) < dummy_hp and float(dummy.get_meta("svv_activity_received_damage", 0.0)) > 0.0 and float(world.meter_stats.get("total", 0.0)) > 0.0, "training_real_combat_and_damage_meter")
	print("NATIVE_ACTIVITY_GAMEPLAY_QA DAMAGE_OBSERVED ", JSON.stringify({"dummy_hp_before": dummy_hp, "real_hurt_hp": dummy.get_meta("svv_activity_hit_hp", dummy_hp), "native_meter": world.meter_stats.get("total", 0.0)}))
	if str(world.menus._mode) == "armory":
		world.menus.close()
	await _capture("training-real-map")
	# Isolated QA fixture, analogous to the publisher's own _festival_test.
	# The hero/build is produced by the native engine, not a handwritten save.
	world.training_levels(maxi(0, int(GameData.TOWER_BUILD_MIN_LEVEL) + 1 - world.player.level), true)
	for repeat in range(19):
		world.player.add_skill("fire_bolt")
	world.player.pending_levels = 0
	world.player.recompute()
	var fixture: Dictionary = RunSave.hero_snapshot(world)
	_check(str(fixture.get("class", "")) == cid and int(fixture.get("level", 0)) >= GameData.TOWER_BUILD_MIN_LEVEL, "festival_fixture_from_native_training_hero")
	world.leave_training()
	await _wait(0.5)
	_check(not world.running and is_instance_valid(world.town) and str(world.get_meta("svv_offline_town_class", "")) == cid, "training_returns_to_same_class_town")
	# Re-enter through the card, not a hand-created map or player instance.
	if await _open_card(world, "training", cid) and await _await_training(world, cid):
		world.leave_training()
		await _wait(0.5)
		_check(not world.running and is_instance_valid(world.town), "training_can_repeat_and_return")
	return fixture


func _festival(world: World, cid: String, fixture: Dictionary) -> void:
	# A real player with no saved builds must now reach both native arenas.
	_check(Save.tower_builds().is_empty(), "fresh_qa_has_no_fabricated_builds")
	var saved_party: Array = Save.setting("svv_offline_party", []).duplicate(true)
	var empty_progress: Dictionary = _stable_progress()
	# Test the real entry at normal speed with normal player menu settings.
	Engine.time_scale = 1.0
	world.menus.auto_pick = false
	world.coop_classes.clear()
	if await _open_card(world, "festival", cid):
		var fresh_deadline: int = Time.get_ticks_msec() + 25000
		var training_seen := false
		while Time.get_ticks_msec() < fresh_deadline and (not world.running or not world.festival_mode or not is_instance_valid(world.festival) or SVVCoopActivities._launching):
			training_seen = training_seen or (world.running and world.training and not world.festival_mode)
			await get_tree().process_frame
		_check(not training_seen, "quick_emp_no_intermediate_training_at_normal_speed")
		_check(world.running and world.festival_mode and is_instance_valid(world.festival), "quick_emp_without_saved_build_enters_native_arena")
		_check(world.heroes.size() == 4 and str(world.player.class_id) == cid, "quick_emp_matches_three_native_npcs")
		_check(Save.tower_builds().is_empty(), "quick_emp_temporary_build_not_persisted")
		_check(int(SVVCoopActivities.entry_balance().emp) == 2, "quick_emp_one_attempt_consumed")
		if world.running:
			world.leave_training()
		await _wait(0.5)
		_check(not world.running and not SVVCoopActivities.active, "quick_emp_can_return_without_reward")
	_check(Save.setting("svv_offline_party", []) == saved_party and _stable_progress() == empty_progress, "quick_emp_keeps_saved_roster_and_progress")
	world.coop_classes.clear()
	_check(not SVVCoopActivities.boss_unlocked("baphomet"), "quick_world_boss_new_profile_locked")
	_check(not SVVCoopActivities.start_activity("world_boss", "baphomet", -1) and not world.running, "quick_world_boss_locked_entry_rejected")
	# Isolated eligibility fixture ONLY; actual pickup integration must be
	# verified independently before candidate approval.
	Save.set_setting(SVVCoopActivities.ENTRY_KEY, {"day": SVVCoopActivities.Entry.today(), "emp": 1, "branches": 1, "last_token": ""})
	Save.flush()
	Save.load_profile()
	_check(SVVCoopActivities.boss_unlocked("baphomet") and SVVCoopActivities.boss_unlocked("osiris"), "quick_world_boss_branch_survives_reload")
	if await _open_card(world, "world_boss", cid):
		await _wait(0.3)
		var picker: ConfirmationDialog = SVVCoopActivities._quick_boss_dialog
		_check(is_instance_valid(picker) and picker.visible, "quick_world_boss_direct_picker")
		if is_instance_valid(picker) and picker.visible:
			picker.confirmed.emit()
			picker.hide()
			var boss_deadline: int = Time.get_ticks_msec() + 35000
			var training_seen := false
			while Time.get_ticks_msec() < boss_deadline and (not world.running or SVVCoopActivities._launching or not is_instance_valid(world.raid.boss) or world.raid.state != "fight"):
				training_seen = training_seen or (world.running and world.training and not world.festival_mode)
				await get_tree().process_frame
			_check(not training_seen, "quick_world_boss_no_intermediate_training_at_normal_speed")
			_check(world.running and is_instance_valid(world.raid.boss) and world.raid.state == "fight", "quick_world_boss_without_saved_build_spawns_native_mvp")
			_check(is_instance_valid(world.raid.boss) and is_equal_approx(float(world.raid.boss.get_meta("svv_raid_health_multiplier", 0.0)), SVVCoopActivities.WORLD_BOSS_HEALTH_MULTIPLIER), "quick_world_boss_native_health_multiplier_applied")
			_check(world.heroes.size() == 4 and str(world.player.class_id) == cid, "quick_world_boss_matches_three_native_npcs")
			_check(Save.tower_builds().is_empty(), "quick_world_boss_temporary_build_not_persisted")
			_check(int(SVVCoopActivities.entry_balance().branches) == 0, "quick_world_boss_one_branch_consumed")
			# This is the cancellation regression, not a timed combat test.
			# Cancel an actual entered raid before its result, without altering
			# HP/damage. The independent full playtest below checks duration.
			_check(world.running and SVVCoopActivities.last_receipt.is_empty(), "quick_world_boss_cancel_before_result")
			if world.running and SVVCoopActivities.is_current("world_boss"):
				world._end_run(false)
				await _wait(0.5)
			_check(not bool(SVVCoopActivities.last_receipt.get("ok", false)), "quick_world_boss_cancel_no_reward")
			# Always close the terminal receipt, including a natural defeat.
			# Previously the early-ending path skipped the town cleanup.
			SVVCoopActivities._receipt_closed()
			await _wait(0.5)
			_check(not world.running and not SVVCoopActivities.active, "quick_world_boss_can_return_without_reward")
	var after_raid: Dictionary = _stable_progress()
	var changed_fields: Array[String] = []
	for key in empty_progress:
		if after_raid.get(key) != empty_progress[key]:
			changed_fields.append(str(key))
	var changed_stats: Array[String] = []
	var old_stats: Variant = empty_progress.get("stats")
	var new_stats: Variant = after_raid.get("stats")
	if old_stats is Dictionary and new_stats is Dictionary:
		for key in new_stats:
			if old_stats.get(key) != new_stats.get(key):
				changed_stats.append(str(key))
	print("NATIVE_ACTIVITY_GAMEPLAY_QA RAID_PROGRESS ", JSON.stringify({"fields": changed_fields, "stat_keys": changed_stats, "saved_roster_unchanged": Save.setting("svv_offline_party", []) == saved_party, "receipt_ok": bool(SVVCoopActivities.last_receipt.get("ok", false))}))
	_check(Save.setting("svv_offline_party", []) == saved_party and after_raid == empty_progress, "quick_world_boss_keeps_saved_roster_and_progress")
	world.coop_classes.assign(saved_party)
	world.menus.auto_pick = true
	Engine.time_scale = 3.0
	world.menus.close()
	if fixture.is_empty():
		_check(false, "festival_fixture_available")
		return
	Save.add_tower_build(fixture)
	var builds_before: Array = JSON.parse_string(JSON.stringify(Save.tower_builds())) as Array
	if not await _open_card(world, "festival", cid):
		return
	await _wait(0.2)
	# The quick route reuses the strongest saved build of the current class.
	_check(SVVCoopActivities._build_index == 0, "quick_emp_reuses_current_class_saved_build")
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (not world.running or not is_instance_valid(world.festival)):
		await get_tree().process_frame
	_check(world.running and world.festival_mode and is_instance_valid(world.festival) and world.map != null, "festival_native_arena_entered")
	if not world.running or not is_instance_valid(world.festival):
		return
	_check(world.heroes.size() == 4 and str(world.player.class_id) == cid, "festival_party_uses_saved_build_class")
	var party: Array[String] = []
	for ally in world.heroes:
		if ally != world.player:
			_check(ally.input is HeroInput.BotHero, "festival_companion_has_native_ai")
			party.append(str(ally.class_id))
	party.sort()
	_check(party.size() == 3 and party.has("acolyte") and party.has("archer") and Save.setting("svv_offline_party", []) == saved_party, "festival_selected_companion_classes_preserved_and_random_slot_filled")
	var record_key: String = cid + "+ai:" + ",".join(party)
	_check(world.map.map_name == str(GameData.FESTIVAL_STAGE.map), "festival_original_comodo_map")
	var encounter: Node = world.festival
	# begin() is the native nearQ ready-button callback; the native countdown,
	# full fight duration and damage/Emperium rebirth logic run unmodified.
	world.menus.close()
	encounter.call("begin")
	deadline = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (str(encounter.get("state")) != "fight" or not is_instance_valid(encounter.get("emperium"))):
		await get_tree().process_frame
	var emperium: Enemy = encounter.get("emperium")
	_check(is_instance_valid(emperium) and emperium.max_hp > 0.0, "festival_real_emperium_spawned")
	if not is_instance_valid(emperium):
		return
	var initial_hp: float = emperium.hp
	var initial_left: float = float(encounter.get("left"))
	world.autopilot = true
	deadline = Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline and is_instance_valid(encounter) and str(encounter.get("state")) != "done":
		if str(encounter.get("state")) == "fight" and float(encounter.call("score")) > 0.0 and not encounter.has_meta("svv_qa_combat_shot"):
			encounter.set_meta("svv_qa_combat_shot", true)
			await _capture("festival-real-combat")
		await get_tree().process_frame
	_check(is_instance_valid(encounter) and str(encounter.get("state")) == "done", "festival_full_native_timer_finished")
	if not is_instance_valid(encounter):
		return
	var damage: float = float(encounter.call("score"))
	var checks: int = int(encounter.get("checks"))
	festival_checks = checks
	var bot_damage := 0.0
	for slot in range(1, world.meter_hero.size()):
		for row in world.meter_hero[slot].values():
			if row is Dictionary:
				bot_damage += float(row.get("dmg", 0.0))
	print("NATIVE_ACTIVITY_GAMEPLAY_QA BOT_METERS ", JSON.stringify(world.meter_hero))
	_check(bot_damage > 0.0, "festival_ai_deals_real_combat_damage")
	_check(damage > 0.0 and (checks > 0 or (is_instance_valid(emperium) and emperium.hp < initial_hp)), "festival_real_combat_score")
	_check(initial_left > GameData.FESTIVAL_TIME - 1.0 and float(encounter.get("left")) == 0.0, "festival_sixty_second_timer_not_shortened")
	await _wait(1.0)
	deadline = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline and str(world.menus._mode) != "festival_result":
		await get_tree().process_frame
	_check(world.menus._mode == "festival_result", "festival_native_result_screen")
	await _capture("festival-native-result")
	var records: Dictionary = Save.setting("svv_native_festival_records", {})
	_check(records.has(record_key) and is_equal_approx(float(records.get(record_key, {}).get("damage", 0.0)), damage) and not records.has(cid), "festival_local_record_matches_native_score")
	var stored_before: Dictionary = records.duplicate(true)
	var result_label: Label = Label.new()
	world.menus._festival_submit({"dmg": damage, "checks": checks}, result_label)
	result_label.queue_free()
	_check(Save.setting("svv_native_festival_records", {}) == stored_before, "festival_result_cannot_settle_twice")
	_check(JSON.parse_string(JSON.stringify(Save.tower_builds())) == builds_before, "festival_saved_build_not_consumed_or_changed")
	# Use the active translation, including the selected town, as the menu does.
	var home_caption := (tr("Volver a %s") % Town.here_name()).strip_edges().to_lower()
	var home: Button = _button(world.menus, [home_caption])
	_check(is_instance_valid(home), "festival_native_home_button")
	if is_instance_valid(home):
		home.pressed.emit()
		await _wait(0.5)
	_check(not world.running and is_instance_valid(world.town), "festival_returns_to_prontera")
	Save.flush()
	Save.load_profile()
	var stored_after: Dictionary = JSON.parse_string(JSON.stringify(Save.setting("svv_native_festival_records", {}))) as Dictionary
	var expected: Dictionary = JSON.parse_string(JSON.stringify(stored_before)) as Dictionary
	_check(stored_after == expected and JSON.parse_string(JSON.stringify(Save.tower_builds())) == builds_before, "festival_record_and_build_survive_profile_reload")
	if stored_after != expected:
		print("NATIVE_ACTIVITY_GAMEPLAY_QA RECORD_DIFF ", JSON.stringify({"before": expected, "after": stored_after}))


# Native acceptance is deliberately separate from the seeded admission/UI
# fixtures. Observe a real fight, never alter HP, damage, timer or phase.
func _raid_phase_playtest(world: World, cid: String) -> String:
	var all_rosters := true
	for id in SVVCoopActivities.BOSSES:
		var roster: Dictionary = SVVCoopActivities.RaidPhases.resolve(id)
		all_rosters = all_rosters and not roster.is_empty()
		_check(not roster.is_empty(), "raid_roster_resolved_" + id)
		if not roster.is_empty():
			print("NATIVE_ACTIVITY_GAMEPLAY_QA RAID_ROSTER ", JSON.stringify({"boss": id, "table": roster.name, "ids": roster.ids}))
	# Continue collecting real phase evidence even if the earlier opening
	# failed; earlier failures remain fatal to the entire candidate.
	if not all_rosters or world.running:
		return "failed"
	var previous_party: Array[String] = []
	previous_party.assign(world.coop_classes)
	world.coop_classes.assign(["swordsman", "acolyte", "archer"])
	world.menus.close()
	Engine.time_scale = 1.0
	# Explicit isolated admission fixture; NOT proof of real branch pickup.
	var balance: Dictionary = SVVCoopActivities.entry_balance()
	Save.set_setting(SVVCoopActivities.ENTRY_KEY, {"day": SVVCoopActivities.Entry.today(), "emp": 3 - int(balance.emp), "branches": 1, "last_token": ""})
	Save.flush()
	var before_profile: Dictionary = Save.data.duplicate(true)
	var before_progress: Dictionary = _stable_progress()
	var before_builds: Array = JSON.parse_string(JSON.stringify(Save.tower_builds()))
	var before_roster: Array = Save.setting("svv_offline_party", []).duplicate(true)
	var started: bool = SVVCoopActivities.start_activity("world_boss", "baphomet", SVVCoopActivities._quick_build_index(world))
	_check(started, "raid_phase_native_entry")
	if not started:
		world.coop_classes.assign(previous_party)
		return "failed"
	var deadline: int = Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline and (not world.running or not is_instance_valid(world.raid.boss) or world.raid.state != "fight" or SVVCoopActivities._raid_phases == null):
		await get_tree().process_frame
	var encounter = SVVCoopActivities._raid_phases
	var ready: bool = world.running and is_instance_valid(world.raid.boss) and encounter != null
	_check(ready, "raid_phase_controller_attached_to_native_boss")
	if not ready:
		world.coop_classes.assign(previous_party)
		return "failed"
	var before_hp: float = world.raid.boss.hp
	var min_hp: float = before_hp
	var min_player_hp: float = world.player.hp
	var member_hp: Dictionary = {}
	var party_hp_lost := 0.0
	for member in world.heroes:
		if is_instance_valid(member):
			member_hp[member.get_instance_id()] = float(member.hp)
	var previous_auto: bool = world.autopilot
	world.autopilot = true
	var start_ms: int = Time.get_ticks_msec()
	var floor_respected := true
	var observed_shield := false
	while Time.get_ticks_msec() - start_ms < 265000 and world.running and not encounter.failed:
		if is_instance_valid(world.raid.boss):
			var enemy: Enemy = world.raid.boss
			min_hp = minf(min_hp, enemy.hp)
			var floor_hp: float = float(enemy.get_meta("svv_raid_hp_floor", 0.0))
			if floor_hp > 0.0 and enemy.hp + 0.1 < floor_hp:
				floor_respected = false
			if encounter.rules.state == "shield" and encounter.summons.size() > 0:
				observed_shield = true
		if is_instance_valid(world.player):
			min_player_hp = minf(min_player_hp, world.player.hp)
		for member in world.heroes:
			if is_instance_valid(member) and member_hp.has(member.get_instance_id()):
				var key: int = member.get_instance_id()
				party_hp_lost += maxf(0.0, float(member_hp[key]) - float(member.hp))
				member_hp[key] = float(member.hp)
		await get_tree().process_frame
	var elapsed: float = float(Time.get_ticks_msec() - start_ms) / 1000.0
	var ended: bool = not world.running
	var final_result: Dictionary = SVVCoopActivities._last_native_result.duplicate(true)
	print("NATIVE_ACTIVITY_GAMEPLAY_QA RAID_TERMINAL ", JSON.stringify(SVVCoopActivities._raid_terminal_detail))
	var receipt: Dictionary = SVVCoopActivities.last_receipt.duplicate(true)
	_check(ended and not encounter.failed, "raid_native_terminal_without_adapter_failure")
	_check(elapsed >= 15.0 and min_hp < before_hp, "raid_real_combat_not_instant")
	_check(party_hp_lost > 0.0, "raid_native_enemy_pressure_observed")
	_check(observed_shield and floor_respected, "raid_native_shield_damage_floor")
	_check(encounter.total_spawned >= 7 and encounter.total_defeated >= 7 and encounter.rules.can_finish(), "raid_both_mandatory_waves_defeated")
	var expected_progress: Dictionary = before_progress.duplicate(true)
	var victory: bool = bool(final_result.get("victory", false))
	var alive: bool = final_result.get("player_alive",false) == true
	var outcome := "failed"
	if victory:
		_check(elapsed >= 45.0 and elapsed <= 245.0, "raid_victory_duration_within_initial_balance_gate")
	if victory and alive:
		_check(bool(receipt.get("ok", false)), "raid_native_victory_settled")
		var planned: Dictionary = SVVCoopActivities.Rewards.plan(before_profile, "world_boss", SVVCoopActivities.token, final_result, SVVCoopActivities.Rewards.utc_day())
		_check(bool(planned.get("ok", false)) and planned.get("reward", {}) == receipt.get("reward", {}), "raid_reward_matches_independent_prebattle_plan")
		if bool(planned.get("ok", false)):
			for key in expected_progress:
				expected_progress[key] = planned.profile.get(key)
		var duplicate_receipt: Dictionary = SVVCoopActivities.Rewards.plan(Save.data, "world_boss", SVVCoopActivities.token, final_result, SVVCoopActivities.Rewards.utc_day())
		_check(str(duplicate_receipt.get("reason", "")) == "already_settled", "raid_reward_replay_rejected")
		if bool(receipt.get("ok",false)) and bool(planned.get("ok",false)):
			outcome = "paid"
	elif victory and final_result.get("native_death") == true and final_result.get("player_alive") == false:
		# A team win while our hero is downed is not a personal paid win.
		# Prove rejection and unchanged progression instead of treating the
		# correct no-reward rule as a save bug. Still require a separate real
		# surviving victory below; this never substitutes for reward QA.
		var denied: Dictionary = SVVCoopActivities.Rewards.plan(before_profile,"world_boss",SVVCoopActivities.token,final_result,SVVCoopActivities.Rewards.utc_day())
		var repeat_denied: Dictionary = SVVCoopActivities.Rewards.plan(Save.data,"world_boss",SVVCoopActivities.token,final_result,SVVCoopActivities.Rewards.utc_day())
		var rejected: bool = not receipt.get("ok",false) and receipt.get("reason","") == "incomplete_native_result" and not denied.get("ok",false) and denied.get("reason","") == "incomplete_native_result" and not repeat_denied.get("ok",false) and repeat_denied.get("reason","") == "incomplete_native_result"
		_check(rejected,"raid_downed_team_win_no_reward_or_replay")
		if rejected:
			outcome = "downed"
	else:
		_check(not bool(receipt.get("ok", false)), "raid_defeat_no_reward")
	print("NATIVE_ACTIVITY_GAMEPLAY_QA RAID_BALANCE ", JSON.stringify({"boss": "baphomet", "elapsed_seconds": elapsed, "min_boss_hp": min_hp, "initial_boss_hp": before_hp, "min_player_hp": min_player_hp, "party_hp_lost": party_hp_lost, "phase": encounter.rules.phase, "spawned": encounter.total_spawned, "defeated": encounter.total_defeated, "victory": victory, "player_alive": alive, "receipt_ok": bool(receipt.get("ok", false)), "receipt_reason": str(receipt.get("reason","")), "outcome":outcome}))
	world.autopilot = previous_auto
	if world.running and SVVCoopActivities.is_current("world_boss"):
		world._end_run(false)
		await _wait(0.5)
	SVVCoopActivities._receipt_closed()
	await _wait(0.5)
	world.coop_classes.assign(previous_party)
	expected_progress = JSON.parse_string(JSON.stringify(expected_progress)) as Dictionary
	_check(_stable_progress() == expected_progress, "raid_progress_changes_only_by_verified_reward")
	Save.flush()
	Save.load_profile()
	_check(_stable_progress() == expected_progress, "raid_reward_survives_encrypted_reload")
	_check(JSON.parse_string(JSON.stringify(Save.tower_builds())) == before_builds and Save.setting("svv_offline_party", []) == before_roster, "raid_saved_builds_and_roster_preserved")
	return outcome



# The builder adds a temporary helper using the exact native _drop_specials
# -> _drop_item arguments. It forces only which item drops for this QA,
# not the collection, summon, entry balance, persistence or result.
func _branch_native_pickup(world: World, cid: String) -> void:
	_check(not world.running and not SVVCoopActivities.active and not RunSave.exists(), "branch_native_fresh_adventure_ready")
	_check(world.has_method("_svv_qa_spawn_native_branch"), "branch_native_fixture_available")
	if world.running or SVVCoopActivities.active or RunSave.exists() or not world.has_method("_svv_qa_spawn_native_branch"):
		return
	var starting: int = int(SVVCoopActivities.entry_balance().branches)
	world.enter_town(cid)
	await _wait(0.3)
	world.menus.auto_pick = true
	world.coop_classes.clear()
	world.training = false
	world.festival_mode = false
	world.set_stage("prontera")
	world.start_run(cid)
	Engine.time_scale = 1.0
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (not world.running or not is_instance_valid(world.player) or world.map == null or get_tree().paused):
		await get_tree().process_frame
	var entered: bool = world.running and is_instance_valid(world.player) and not world.training and not world.festival_mode and world.net.mode == ""
	_check(entered, "branch_native_adventure_entered")
	if not entered:
		return
	world.autopilot = false
	for kind in ["dead", "bloody"]:
		var before_count: int = world.pickups.size()
		var before_credit: int = int(SVVCoopActivities.entry_balance().branches)
		var dropped: bool = bool(world.call("_svv_qa_spawn_native_branch", kind))
		_check(dropped and world.pickups.size() == before_count + 1, "branch_native_" + kind + "_drop_created")
		_check(int(SVVCoopActivities.entry_balance().branches) == before_credit, "branch_native_" + kind + "_drop_alone_no_credit")
		if not dropped or world.pickups.size() != before_count + 1:
			return
		var pickup: Variant = world.pickups.back()
		deadline = Time.get_ticks_msec() + 15000
		var collected := false
		while Time.get_ticks_msec() < deadline and world.running:
			var found := false
			for current in world.pickups:
				if is_same(current, pickup):
					found = true
					break
			if not found:
				collected = true
				break
			await get_tree().process_frame
		_check(collected, "branch_native_" + kind + "_actual_pickup_removed")
		await _wait(0.8)
		var expected: int = before_credit + (1 if kind == "bloody" else 0)
		_check(int(SVVCoopActivities.entry_balance().branches) == expected, "branch_native_" + kind + "_exact_credit")
		if not collected or not world.running:
			return
	await _wait(0.5)
	_check(int(SVVCoopActivities.entry_balance().branches) == starting + 1, "branch_native_no_duplicate_credit")
	Save.flush()
	Save.load_profile()
	_check(int(SVVCoopActivities.entry_balance().branches) == starting + 1, "branch_native_pickup_survives_reload")
	_check(SVVCoopActivities.boss_unlocked("baphomet"), "branch_native_earned_admission_unlocks_picker")
	print("NATIVE_ACTIVITY_GAMEPLAY_QA BRANCH_NATIVE_RESULT ", JSON.stringify({"controlled_native_drop": true, "actual_pickup": true, "before": starting, "after_reload": int(SVVCoopActivities.entry_balance().branches)}))


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if Save._name != "profile_offline_test" or not args.has("--offline-test") or not args.has("--offline-native-destinations") or not args.has("--native-activity-gameplay-qa"):
		print("NATIVE_ACTIVITY_GAMEPLAY_QA BLOCKED explicit_isolated_flags_required")
		get_tree().quit(2)
		return
	for arg in args:
		if arg.begins_with("--activity-output="):
			output_dir = arg.substr(18)
	if not output_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(output_dir)
	_check(not RunSave.exists() and Save.tower_builds().is_empty(), "fresh_isolated_profile")
	if not errors.is_empty():
		get_tree().quit(1)
		return
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var packed: PackedScene = load("res://scenes/main.tscn")
	var world: World = packed.instantiate() as World
	get_tree().root.add_child(world)
	await _wait(1.0)
	# 0.2.11 predates the optional C++ core and has no _core_on property.
	var core_enabled: bool = world.get("_core_on") == true
	_check(not core_enabled, "web_equivalent_gdscript_combat_fallback")
	if core_enabled:
		get_tree().quit(1)
		return
	world.menus.auto_pick = true
	world.enter_town("mage")
	await _wait(0.5)
	# Recruited companions exist only in this isolated acceptance profile.
	Save.set_setting("svv_offline_friends", ["archer", "acolyte"])
	Save.set_setting("svv_offline_party", ["archer", "acolyte"])
	world.coop_classes.assign(["archer", "acolyte"])
	# This native accessor lazily materializes an empty material bag. Initialize
	# it before the baseline so creating that empty container on the first visit
	# is not confused with adding/removing inventory; quantities still compare.
	Save.materials()
	var before: Dictionary = _stable_progress()
	Engine.time_scale = 3.0
	var fixture: Dictionary = await _training(world, "mage")
	await _festival(world, "mage", fixture)
	Engine.time_scale = 1.0
	var after: Dictionary = _stable_progress()
	var expected: Dictionary = before.duplicate(true)
	if festival_checks > 0:
		_check(SVVCoopActivities.last_receipt.get("ok", false), "festival_verified_completion_receives_reward")
		var score: int = clampi(festival_checks, 1, 10)
		var quoted_zeny: int = 9000 + 2000 * mini(score, 6)
		var quoted_ores: int = mini(score, 6)
		expected.zeny = int(expected.zeny) + quoted_zeny
		for material in ["oridecon", "elunium"]:
			expected.materials[material] = int(expected.materials.get(material, 0)) + quoted_ores
		expected.stats["zeny_earned"] = int(expected.stats.get("zeny_earned", 0)) + quoted_zeny
		_check(SVVCoopActivities.Rewards.emp_points(Save.data) == 10 * score, "quick_emp_score_points_survive_reload")
	else:
		_check(not SVVCoopActivities.last_receipt.get("ok", false), "festival_no_objective_no_reward")
	# JSON round-trip matches the native profile reader's numeric types, including
	# nested material/stat dictionaries after an encrypted save reload.
	expected = JSON.parse_string(JSON.stringify(expected)) as Dictionary
	_check(after == expected, "activities_preserve_progress_except_verified_reward")
	for key in expected:
		if expected[key] != after[key]:
			print("NATIVE_ACTIVITY_GAMEPLAY_QA PROGRESS_DIFF ", JSON.stringify({"field": key, "expected": expected[key], "after": after[key]}))
	var raid_error_count: int = errors.size()
	var raid_outcome: String = await _raid_phase_playtest(world, "mage")
	if raid_outcome == "downed" and errors.size() == raid_error_count:
		# One bounded fresh native battle in the isolated profile; no HP,
		# damage, timer, phase, save receipt or reward override. The normal
		# entry fixture supplies only the next test admission.
		print("NATIVE_ACTIVITY_GAMEPLAY_QA RAID_RETRY valid_downed_win_requires_paid_victory")
		raid_outcome = await _raid_phase_playtest(world, "mage")
	_check(raid_outcome == "paid","raid_required_surviving_victory")
	await _branch_native_pickup(world, "mage")
	_check(world.net.mode == "" and world.net.eos() == null and not world.cloud._enabled() and not Leaderboard.enabled(), "all_activities_remain_offline")
	print("NATIVE_ACTIVITY_GAMEPLAY_QA COMPLETE errors=", errors.size())
	get_tree().quit(0 if errors.is_empty() else 1)
