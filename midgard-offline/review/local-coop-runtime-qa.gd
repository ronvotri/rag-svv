extends Node
## Two actual processes, native WebRTC + native NetSync; exchange only QA files.
var world: World
var side := ""
var folder := ""
var activity := "adventure"
var errors := 0
var _selected := false
var raid_outcome := ""
var attempt := 0

func check(ok: bool, label: String) -> void:
	print("COOP_RUNTIME_QA ", side, " ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1

func wait_for(predicate: Callable, seconds: float = 35.0) -> bool:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if predicate.call():
			return true
		await get_tree().create_timer(0.05, true, false, true).timeout
	return false

func write_file(name: String, value: String) -> void:
	var file := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	file.store_string(value)
	file.close()

func read_file(name: String) -> String:
	return FileAccess.get_file_as_string(folder.path_join(name))

func diagnostics() -> void:
	for id in SVVLocalCoop.connections:
		var pc: WebRTCPeerConnection = SVVLocalCoop.connections[id]
		print("COOP_RUNTIME_QA STATE peer=", id, " rtc=", SVVLocalCoop.rtc.get_connection_status(), " pc=", pc.get_connection_state(), " ice=", pc.get_gathering_state(), " signal=", pc.get_signaling_state())
	print("COOP_RUNTIME_QA STATUS ", SVVLocalCoop.status, " mode=", world.net.mode)

# Reward-owned fields only. Entry branch consumption and unrelated menu
# preferences are intentionally outside this snapshot.
func reward_progress() -> Dictionary:
	return JSON.parse_string(JSON.stringify({"zeny":Save.zeny(),"materials":Save.materials(),"ledger":Save.setting(SVVCoopActivities.Rewards.KEY,{})}))

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--coop-side="): side = arg.trim_prefix("--coop-side=")
		if arg.begins_with("--coop-files="): folder = arg.trim_prefix("--coop-files=")
		if arg.begins_with("--coop-activity="): activity = arg.trim_prefix("--coop-activity=")
		if arg.begins_with("--coop-attempt="): attempt = int(arg.trim_prefix("--coop-attempt="))
	if side not in ["host", "guest"] or folder.is_empty() or Save._name != "profile_offline_test":
		get_tree().quit(2)
		return
	# Reproducible initial training rolls in isolated QA profiles only.
	seed((46018 if side == "host" else 46019) + 2 * attempt)
	Save.set_setting("onboarded", true)
	Save.set_setting("privacy_seen", true)
	world = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await get_tree().create_timer(0.6).timeout
	world.menus.auto_pick = true
	var cid: String = "mage" if side == "host" else "archer"
	world.enter_town(cid)
	await get_tree().create_timer(0.3).timeout
	world.coop_classes.assign(["swordsman", "acolyte", "thief"])
	Save.set_setting("svv_offline_friends", ["swordsman", "acolyte", "thief"])
	if activity != "adventure":
		world.training = true
		world.start_run(cid)
		world.menus.auto_pick = true
		world.training_levels(maxi(0, int(GameData.TOWER_BUILD_MIN_LEVEL) + 1 - world.player.level), false)
		check(await wait_for(func(): return world.player.pending_levels == 0 and int(world._training_auto) == 0, 45), "native_training_picks_applied")
		world.menus.auto_pick = true
		for repeat in range(19):
			world.player.add_skill("fire_bolt" if cid == "mage" else "double_strafe")
		world.player.recompute()
		Save.add_tower_build(RunSave.hero_snapshot(world))
		world.enter_town(cid)
		await get_tree().create_timer(0.3).timeout
		check(Save.tower_builds().size() == 1, "native_build_fixture")
	var before_rewards: Dictionary = reward_progress()
	if side == "host":
		if activity == "world_boss":
			# Isolated eligibility fixture only, not proof of real pickup.
			check(not SVVCoopActivities.start_activity("world_boss", "baphomet", 0), "locked_mvp_rejected")
			Save.set_setting(SVVCoopActivities.ENTRY_KEY, {"day": SVVCoopActivities.Entry.today(), "emp": 0, "branches": 1, "last_token": ""})
			Save.flush()
		SVVLocalCoop.open_from_lydia("host")
		check(SVVLocalCoop.active and SVVLocalCoop.role == "host" and SVVLocalCoop.dialog.visible, "lydia_create_room")
		check(SVVLocalCoop.active and SVVLocalCoop.role == "host", "create_room")
		SVVLocalCoop.dialog.hide()
		if OS.get_cmdline_user_args().has("--six-digit-pairing"):
			check(SVVLocalCoop.lan.hosting() and SVVLocalCoop.Lan.valid_code(SVVLocalCoop.lan.code), "native_host_six_digits")
			# Only these six characters stand in for the user's input. No SDP,
			# IP address or answer is exchanged through the fixture files.
			write_file("room-six.txt", SVVLocalCoop.lan.code)
		else:
			check(SVVLocalCoop.invite(), "create_invitation")
			check(await wait_for(func(): return not SVVLocalCoop.output_code.is_empty()), "offer_gathered")
			if SVVLocalCoop.output_code.is_empty():
				get_tree().quit(1)
				return
			write_file("offer.txt", SVVLocalCoop.output_code)
			check(await wait_for(func(): return FileAccess.file_exists(folder.path_join("answer.txt"))), "answer_received")
			check(SVVLocalCoop.accept_answer(read_file("answer.txt")), "accept_reply")
			check(not SVVLocalCoop.accept_answer(read_file("answer.txt")), "reply_single_use")
		check(await wait_for(func(): return world.net.ready_peers().size() == 1), "native_hello_roster")
		if world.net.ready_peers().is_empty():
			diagnostics()
			get_tree().quit(1)
			return
		if activity == "adventure":
			world.set_stage("prontera")
			world.start_run(cid)
		else:
			check(SVVCoopActivities.start_activity(activity, "baphomet", 0), "request_activity")
			check(await wait_for(func(): return world.net.tower_ready(), 60), "guest_own_build_ready")
			SVVCoopActivities._launch()
	else:
		if OS.get_cmdline_user_args().has("--six-digit-pairing"):
			check(await wait_for(func(): return FileAccess.file_exists(folder.path_join("room-six.txt"))), "six_digits_received")
			check(SVVLocalCoop.join_short(read_file("room-six.txt")), "join_with_six_digits_only")
		else:
			check(await wait_for(func(): return FileAccess.file_exists(folder.path_join("offer.txt"))), "offer_received")
			check(SVVLocalCoop.join_offer(read_file("offer.txt")), "join_offer")
			check(await wait_for(func(): return not SVVLocalCoop.output_code.is_empty()), "answer_gathered")
			if SVVLocalCoop.output_code.is_empty():
				get_tree().quit(1)
				return
			write_file("answer.txt", SVVLocalCoop.output_code)
		check(await wait_for(func(): return world.net.mode == "client" and world.net._welcomed), "native_welcome")
		if not world.net._welcomed:
			diagnostics()
			get_tree().quit(1)
			return
		if activity != "adventure":
			check(await wait_for(func(): return world.menus._mode == "tower_join"), "native_build_picker")
			world.menus._festival_join_pick(0)
	check(await wait_for(func(): return world.running and world.heroes.size() == 4, 60), "native_four_heroes")
	if not world.running or world.heroes.size() != 4:
		get_tree().quit(1)
		return
	check(str(world.player.class_id) == cid, "own_class_preserved")
	if side == "host":
		var bots := 0
		var remote := 0
		for hero in world.heroes:
			if hero.input is HeroInput.BotHero: bots += 1
			if hero.input is HeroInput.Remote: remote += 1
		check(bots == 2 and remote == 1, "humans_replace_bot_slots")
		check(world.coop_classes.size() == 3, "saved_bot_roster_preserved")
	if OS.get_cmdline_user_args().has("--coop-disconnect-test") and activity != "adventure":
		check(await wait_for(func(): return SVVCoopActivities.active), "activity_ready_before_disconnect")
		if side == "host":
			check(await wait_for(func(): return FileAccess.file_exists(folder.path_join("guest-awaits-disconnect.txt"))), "guest_ready_for_disconnect")
			print("COOP_RUNTIME_QA COMPLETE host errors=", errors)
			get_tree().quit(0 if errors == 0 else 1)
			return
		var before: int = Save.zeny()
		write_file("guest-awaits-disconnect.txt", "1")
		check(await wait_for(func(): return world.net.mode == "" and not world.running), "host_loss_ends_activity")
		check(not get_tree().paused and Save.zeny() == before and not SVVCoopActivities.last_receipt.get("ok", false), "disconnect_no_reward_or_stuck_pause")
		check(await wait_for(func(): return is_instance_valid(SVVCoopActivities._receipt_dialog) and SVVCoopActivities._receipt_dialog.visible), "disconnect_result_visible")
		if is_instance_valid(SVVCoopActivities._receipt_dialog):
			SVVCoopActivities._receipt_dialog.confirmed.emit()
		check(await wait_for(func(): return is_instance_valid(world.town) and not world.running), "disconnect_can_return_prontera")
		print("COOP_RUNTIME_QA COMPLETE guest errors=", errors)
		get_tree().quit(0 if errors == 0 else 1)
		return
	if activity == "adventure":
		var initial: Vector3 = world.player.position
		if side == "guest":
			var event := InputEventKey.new()
			event.physical_keycode = KEY_D
			event.keycode = KEY_D
			event.pressed = true
			Input.parse_input_event(event)
			await get_tree().create_timer(2.0).timeout
			event.pressed = false
			Input.parse_input_event(event)
			check(world.player.position.distance_to(initial) > 0.2, "remote_movement_reaches_client")
			write_file("guest-moved.json", JSON.stringify([world.player.position.x, world.player.position.z]))
		else:
			check(await wait_for(func(): return FileAccess.file_exists(folder.path_join("guest-moved.json"))), "guest_moved")
			var peer: Dictionary = world.net.peers[world.net.ready_peers()[0]]
			var remote: Player = peer.hero
			var pos: Array = JSON.parse_string(read_file("guest-moved.json"))
			check(remote.position.distance_to(Vector3(float(pos[0]), remote.position.y, float(pos[1]))) < 4.0, "host_authoritative_position")
	else:
		check(await wait_for(func(): return not SVVCoopActivities.token.is_empty()), "activity_marker")
		check(SVVCoopActivities.kind == activity, "correct_activity")
		check(world.player.level >= GameData.TOWER_BUILD_MIN_LEVEL, "personal_build_loaded")
		world.autopilot = true
		world.menus.close()
		Engine.time_scale = 3.0
		if activity == "festival":
			check(await wait_for(func(): return is_instance_valid(world.festival)), "native_festival_ready")
			if side == "host":
				world.festival.begin()
			check(await wait_for(func(): return not SVVCoopActivities.last_receipt.is_empty(), 90), "festival_completed_and_settled")
		if activity == "world_boss":
			check(await wait_for(func(): return is_instance_valid(world.raid.boss) and world.raid.state == "fight", 75), "real_boss_on_original_arena")
			if side == "guest" and OS.get_cmdline_user_args().has("--coop-result-reorder-test"):
				check(await wait_for(func(): return SVVCoopActivities._guest_result_deadline_ms > 0 or not SVVCoopActivities.last_receipt.is_empty(), 150), "native_end_notification_seen")
				check(SVVCoopActivities._guest_result_deadline_ms > 0 and SVVCoopActivities.last_receipt.is_empty(), "host_end_before_receipt")
			# A stopped world is not necessarily a settled personal receipt.
			check(await wait_for(func(): return not SVVCoopActivities.last_receipt.is_empty(), 150), "native_boss_combat_finished")
		if not SVVCoopActivities.last_receipt.is_empty():
			var diagnostic: Dictionary = SVVCoopActivities._last_native_result
			# Only receipt reasons and proof flags, never room tokens or saves.
			print("COOP_RUNTIME_QA ",side," REWARD_DIAGNOSTIC ",JSON.stringify({"ok":SVVCoopActivities.last_receipt.get("ok",false),"reason":SVVCoopActivities.last_receipt.get("reason",""),"victory":diagnostic.get("victory",false),"native_death":diagnostic.get("native_death",false),"player_alive":diagnostic.get("player_alive",false),"proof_present":not diagnostic.is_empty()}))
			# Use the original authoritative native result. A successful
			# raid with a downed hero must NOT pay that hero. This is a
			# distinct legitimate outcome, never a substitute for paid QA.
			var proof: Dictionary = diagnostic.duplicate(true)
			var receipt: Dictionary = SVVCoopActivities.last_receipt.duplicate(true)
			var downed: bool
			# Require exact native roster and genuine death evidence, including
			# numeric HP (the encrypted JSON representation may normalize it).
			downed = activity == "world_boss" and proof.get("victory") == true and proof.get("native_death") == true and proof.get("player_alive") is bool and proof.get("player_alive") == false and proof.get("boss_id") == "baphomet" and SVVCoopActivities.Rewards._number(proof.get("boss_hp")) and float(proof.get("boss_hp")) <= 0.0 and proof.get("humans") == 2 and proof.get("bots") == 2 and not proof.get("cancelled",false)
			if downed:
				check(not receipt.get("ok",false) and receipt.get("reason","")=="incomplete_native_result" and not SVVCoopActivities.Rewards._valid_result(activity,proof),"downed_native_result_denied")
				check(reward_progress()==before_rewards,"downed_no_wallet_materials_or_receipt")
				Save.flush()
				Save.load_profile()
				check(reward_progress()==before_rewards,"downed_no_reward_after_encrypted_reload")
				var denied: Dictionary=SVVCoopActivities.Rewards.settle(Save,activity,SVVCoopActivities.token,proof)
				check(not denied.get("ok",false) and denied.get("reason","")=="incomplete_native_result" and reward_progress()==before_rewards,"downed_replay_cannot_pay")
				raid_outcome="downed"
			else:
				check(receipt.get("ok", false), "personal_reward_saved")
				check(SVVCoopActivities.Rewards._valid_result(activity, proof), "replay_uses_native_completed_result")
				var wallet: int = Save.zeny()
				Save.load_profile()
				check(Save.zeny() == wallet and wallet > 0, "encrypted_reward_survives_reload")
				var repeated: Dictionary = SVVCoopActivities.Rewards.settle(Save, activity, SVVCoopActivities.token, proof)
				check(repeated.get("reason", "") == "already_settled" and Save.zeny() == wallet, "result_cannot_pay_twice")
				if activity=="world_boss" and receipt.get("ok",false):
					raid_outcome="paid"
		else:
			check(false, "real_victory_reward_required")
		Engine.time_scale = 1.0
	write_file(side + "-done.txt", str(errors))
	check(await wait_for(func(): return FileAccess.file_exists(folder.path_join(("guest" if side == "host" else "host") + "-done.txt"))), "other_peer_completed")
	if activity=="world_boss" and errors==0:
		check(raid_outcome in ["paid","downed"],"native_raid_outcome_classified")
		if errors==0:
			print("COOP_RUNTIME_QA ",side," RAID_OUTCOME ",raid_outcome)
	print("COOP_RUNTIME_QA COMPLETE ", side, " errors=", errors)
	get_tree().quit(0 if errors == 0 else 1)
