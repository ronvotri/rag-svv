extends Node
## Controlled native lifecycle test; victory is injected through the original
## end-run method, not represented as a naturally won combat session.
const Party = preload("res://addons/svv_offline/friend_party_bonds.gd")
const Story = preload("res://addons/svv_offline/friend_story4.gd")
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
const Quest = preload("res://addons/svv_offline/friend_mira_quest.gd")
var errors := 0

func _ready() -> void:
	get_tree().create_timer(150.0, true, false, true).timeout.connect(_watchdog)
	_run.call_deferred()

func _watchdog() -> void:
	_check(false, "w46_watchdog")
	_finish()

func _check(ok: bool, label: String) -> bool:
	print("W45_NATIVE_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1
	return ok

func _finish() -> void:
	print("W45_NATIVE_QA COMPLETE errors=", errors)
	get_tree().quit(0 if errors == 0 else 1)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _state() -> Dictionary:
	return Bonds.migrate(Save.setting(Quest.KEY, {}), Save.setting(Quest.LEGACY_FRIENDS, []))

func _runtime(w: World) -> Node:
	var deadline := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		var n := w.get_node_or_null("SVVW46Party")
		if is_instance_valid(n) and str(n.get("status")) in ["new","existing","skipped"]:
			print("W46_PARTY_STATUS ", n.get("status"), " ", n.get("reason"))
			return n
		await get_tree().process_frame
	return null

func _run() -> void:
	if not _check(Save._name == "profile_offline_test", "w46_disposable_profile"):
		_finish()
		return
	if OS.get_cmdline_user_args().has("--friend-story-qa"):
		await _story_run()
		return
	var resume := OS.get_cmdline_user_args().has("--party-bond-resume-qa")
	if not resume:
		Save.set_setting("privacy_seen", true)
		Save.set_setting("onboarded", true)
		Save.set_setting(Quest.LEGACY_FRIENDS, ["acolyte","archer"])
		Save.set_setting("svv_offline_party", ["acolyte","archer"])
		Save.flush()
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	if resume:
		if not _check(RunSave.resume(w), "w46_native_resume"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
	else:
		w.enter_town("mage")
		await _wait(0.5)
		w.menus.auto_pick = true
		w.coop_classes.assign(["acolyte","archer"])
		w.training = false
		w.festival_mode = false
		w.set_stage("prontera")
		w.start_run("mage")
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == ("existing" if resume else "new"), "w46_native_existing" if resume else "w46_native_start"):
		_finish()
		return
	var decision: Dictionary = rt.get("decision")
	_check(decision.get("serial") == 1 and decision.get("jobs") == ["acolyte","archer"] and w.heroes.size() == 3, "w46_resume_same_roster" if resume else "w46_native_party_identity")
	_check(Bonds.profile(_state(),"acolyte")["points"] == 20 and Bonds.profile(_state(),"archer")["points"] == 20, "w46_no_early_award_resume" if resume else "w46_no_early_award")
	if not resume:
		_check(RunSave.save(w), "w46_suspend_native")
		var disk: Dictionary = RunSave.info()
		var block: Variant = disk.get("svv_w46_party_bond", {})
		_check(block is Dictionary and Quest.same(block, decision), "w46_snapshot_binds_serial")
		_check(disk.get("offline_party", []).size() == 2, "w46_regular_party_snapshot")
		Save.flush()
		_finish()
		return
	# Use actual native end_run hook with a controlled victory boolean.
	w.call("_end_run", true)
	await _wait(0.4)
	var s := _state()
	_check(Bonds.profile(s,"acolyte")["points"] == 27 and Bonds.profile(s,"archer")["points"] == 27, "w46_native_victory_points")
	_check(Party._record(s)["active"].is_empty() and int(Party._record(s)["last_serial"]) == 1, "w46_native_closed_serial")
	rt.call("finish", true, false)
	Save.flush()
	Save.load_profile()
	s = _state()
	_check(Bonds.profile(s,"acolyte")["points"] == 27 and Bonds.profile(s,"archer")["points"] == 27, "w46_replay_and_disk_points")
	_check(Save.setting("svv_offline_party", []) == ["acolyte","archer"], "w46_keeps_saved_roster")
	w.enter_town("mage")
	await _wait(0.5)
	var before: Dictionary = _state().duplicate(true)
	w.menus.show_friends()
	await _wait(0.3)
	if _check(SVVAssistant.panel.visible, "w46_native_journal_opens"):
		SVVAssistant._select_friend("acolyte")
		await _wait(0.2)
		var row: Dictionary = SVVAssistant._journal_selected()
		_check(row.get("bond", {}).get("points") == 27 and SVVAssistant.friend_details.text.contains("27/100 điểm tình bạn") and SVVAssistant.friend_details.text.contains("Mốc 4 tim: còn 13 điểm"), "w46_native_journal_saved_points")
		_check(SVVAssistant.friend_details.text.contains("Quyền lợi dự kiến (chưa mở)") and SVVAssistant.friend_action.text == "Rời tổ đội", "w46_native_journal_honest_perks")
		_check(Quest.same(_state(),before), "w46_native_journal_read_only")
		SVVAssistant.back_button.pressed.emit()
	_finish()

func _story_run() -> void:
	var resume := OS.get_cmdline_user_args().has("--party-bond-resume-qa")
	if not resume:
		Save.set_setting("privacy_seen", true)
		Save.set_setting("onboarded", true)
		Save.set_setting(Quest.LEGACY_FRIENDS, ["acolyte","archer"])
		Save.set_setting("svv_offline_party", ["acolyte","archer"])
		var state := _state()
		state["friends"]["acolyte"]["points"] = 40
		state["friends"]["archer"]["points"] = 40
		Save.set_setting(Quest.KEY,state)
		Save.flush()
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	if resume:
		if not _check(RunSave.resume(w),"w46_story_native_resume"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
	else:
		w.enter_town("mage")
		await _wait(0.5)
		w.menus.auto_pick = true
		w.coop_classes.assign(["acolyte","archer"])
		w.training = false
		w.festival_mode = false
		w.set_stage("prontera")
		w.start_run("mage")
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and str(rt.get("status")) == ("existing" if resume else "new"), "w46_story_native_runtime_resume" if resume else "w46_story_native_runtime_start"):
		_finish()
		return
	var story: CanvasLayer = rt.get("story_ui")
	if not _check(is_instance_valid(story),"w46_story_native_ui"):
		_finish()
		return
	w.autopilot = false
	var ally: Player
	for hero in w.heroes:
		if hero != w.player and str(hero.get_meta("svv_bot_class","")) == "acolyte":
			ally = hero
			break
	if not _check(is_instance_valid(ally),"w46_story_native_mira_identity"):
		_finish()
		return
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		w.player.global_position = ally.global_position
		for enemy in w.enemies:
			if is_instance_valid(enemy) and enemy.global_position.distance_to(w.player.global_position) <= 12.0:
				enemy.global_position += Vector3(35.0,0.0,0.0)
		await get_tree().process_frame
		if str(story.get("phase")) == "prompt":
			break
	if resume:
		_check(Story.status(_state(),"acolyte",true) == "completed" and Bonds.profile(_state(),"acolyte")["points"] == 50 and not story.call("_eligible_jobs").has("acolyte"), "w46_story_native_restart_no_replay")
		w.call("_end_run",true)
		await _wait(0.4)
		_check(Bonds.profile(_state(),"acolyte")["points"] == 57 and Bonds.profile(_state(),"archer")["points"] == 47, "w46_story_native_victory_separate")
		_finish()
		return
	if not _check(str(story.get("phase")) == "prompt" and str(story.get("selected_job")) == "acolyte" and not story.call("_eligible_jobs").has("archer"), "w46_story_native_correct_map_prompt"):
		_finish()
		return
	story.get("open_button").pressed.emit()
	_check(str(story.get("phase")) == "choice" and story.get("dialogue").text.contains("băng gạc"), "w46_story_native_real_dialogue")
	story.get("cancel_button").pressed.emit()
	_check(Bonds.profile(_state(),"acolyte")["points"] == 40, "w46_story_native_cancel_no_award")
	# Re-open via actual button after the prompt returns.
	deadline = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline and str(story.get("phase")) != "prompt":
		w.player.global_position = ally.global_position
		await get_tree().process_frame
	story.get("open_button").pressed.emit()
	story.get("choice_a").pressed.emit()
	_check(str(story.get("phase")) == "reply" and Bonds.profile(_state(),"acolyte")["points"] == 40, "w46_story_native_choice_before_award")
	story.get("finish_button").pressed.emit()
	_check(Bonds.profile(_state(),"acolyte")["points"] == 50 and Story.status(_state(),"acolyte",true) == "completed" and Bonds.profile(_state(),"archer")["points"] == 40, "w46_story_native_button_award")
	_check(RunSave.save(w),"w46_story_native_suspend")
	Save.flush()
	_finish()
