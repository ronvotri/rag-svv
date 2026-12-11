extends Node
## Controlled native lifecycle test; victory is injected through the original
## end-run method, not represented as a naturally won combat session.
const Party = preload("res://addons/svv_offline/friend_party_bonds.gd")
const Story = preload("res://addons/svv_offline/friend_story4.gd")
const Story8 = preload("res://addons/svv_offline/friend_story8.gd")
const Support6 = preload("res://addons/svv_offline/friend_support6.gd")
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
const Quest = preload("res://addons/svv_offline/friend_mira_quest.gd")
const Journal = preload("res://addons/svv_offline/friend_journal.gd")
const Scheduler = preload("res://addons/svv_offline/friend_encounter_scheduler.gd")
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
	if OS.get_cmdline_user_args().has("--wave46-playtest") and OS.get_cmdline_user_args().has("--wave46-guest-smoke"):
		await _candidate_guest_run()
		return
	if OS.get_cmdline_user_args().has("--wave46-playtest"):
		await _candidate_run()
		return
	if OS.get_cmdline_user_args().has("--friend-ultimate10-qa"):
		await _ultimate10_run()
		return
	if OS.get_cmdline_user_args().has("--friend-story8-qa"):
		await _story8_run()
		return
	if OS.get_cmdline_user_args().has("--friend-bond8-qa"):
		await _guard8_run()
		return
	if OS.get_cmdline_user_args().has("--friend-control6-qa"):
		await _control_run()
		return
	if OS.get_cmdline_user_args().has("--friend-petguard6-qa"):
		await _petguard_run()
		return
	if OS.get_cmdline_user_args().has("--friend-recovery6-qa"):
		await _recovery_run()
		return
	if OS.get_cmdline_user_args().has("--friend-defense6-qa"):
		await _defense_run()
		return
	if OS.get_cmdline_user_args().has("--friend-support6-qa"):
		await _support_run()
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

func _support_run() -> void:
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	Save.set_setting(Quest.LEGACY_FRIENDS,["acolyte","archer"])
	Save.set_setting("svv_offline_party",["acolyte","archer"])
	var s := _state()
	for job in ["acolyte","archer"]:
		s["friends"][job]["points"] = 60
	Save.set_setting(Quest.KEY,s)
	Save.flush()
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.enter_town("mage")
	await _wait(0.5)
	w.menus.auto_pick = true
	w.coop_classes.assign(["acolyte","archer"])
	w.training = false
	w.festival_mode = false
	w.set_stage("prontera")
	w.start_run("mage")
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new" and is_instance_valid(rt.get("support6")), "w46_support_native_runtime"):
		_finish()
		return
	var support: Node = rt.get("support6")
	w.autopilot = false
	var archer: Player
	var mira: Player
	for hero in w.heroes:
		if hero == w.player:
			continue
		if str(hero.get_meta("svv_bot_class","")) == "acolyte":
			mira = hero
		elif str(hero.get_meta("svv_bot_class","")) == "archer":
			archer = hero
	if not _check(is_instance_valid(mira) and is_instance_valid(archer),"w46_support_native_identity"):
		_finish()
		return
	# Controlled HP and proximity; invoke the actual existing assistant heal path.
	SVVAssistant.support_cooldown_seconds = 999.0
	for hero in w.heroes:
		hero.hp = hero.max_hp
	mira.global_position = w.player.global_position
	w.player.hp = w.player.max_hp * 0.30
	var before: float = w.player.hp
	var healed: bool = SVVAssistant._try_support_heal(w)
	_check(healed and is_equal_approx(w.player.hp-before,ceilf(w.player.max_hp*0.30)) and Support6.spent(_state(),1,"acolyte") == 1,"w46_support_native_mira")
	w.player.hp = w.player.max_hp * 0.30
	before = w.player.hp
	healed = SVVAssistant._try_support_heal(w)
	_check(healed and is_equal_approx(w.player.hp-before,ceilf(w.player.max_hp*0.17)) and Support6.spent(_state(),1,"acolyte") == 1,"w46_support_native_cooldown")
	# Actual native damage entry with explicit actor, against a durable
	# ordinary fixture enemy. No synthetic before-HP mark witness.
	var existing: Array = w.enemies.duplicate()
	w.spawn_enemy("poring",w.player.global_position+Vector3(3,0,0),false)
	var target: Enemy
	for enemy in w.enemies:
		if is_instance_valid(enemy) and not existing.has(enemy):
			target = enemy
			break
	if not _check(is_instance_valid(target) and target.hp > 0,"w46_support_native_target"):
		_finish()
		return
	target.hp = 100000.0
	var native_before: float = target.hp
	w.call("damage_enemy",target,2.0)
	_check(target.hp < native_before and support.get("mark") == null,"w46_support_native_unattributed_hit")
	native_before = target.hp
	w.call("svv_w46_damage_from",archer,target,2.0)
	_check(target.hp < native_before and support.get("mark") != null and is_instance_valid(support.get("label")),"w46_support_native_mark")
	# The real hurt call must consume the mark exactly once. The model
	# tests separately verify the exact +20% arithmetic.
	native_before = target.hp
	w.call("svv_w46_damage_from",w.player,target,2.0)
	_check(target.hp < native_before and Support6.spent(_state(),1,"archer") == 1,"w46_support_native_next_hit")
	native_before = target.hp
	w.call("svv_w46_damage_from",w.player,target,2.0)
	_check(target.hp < native_before and Support6.spent(_state(),1,"archer") == 1,"w46_support_native_no_repeat")
	Save.flush()
	Save.load_profile()
	_check(Support6.spent(_state(),1,"acolyte") == 1 and Support6.spent(_state(),1,"archer") == 1,"w46_support_native_disk")
	_finish()

func _defense_run() -> void:
	var jobs := ["swordsman","mage","thief"]
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	Save.set_setting(Quest.LEGACY_FRIENDS,jobs)
	Save.set_setting("svv_offline_party",jobs)
	var s := _state()
	for job in jobs:
		s["friends"][job]["points"] = 60
	Save.set_setting(Quest.KEY,s)
	Save.flush()
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.enter_town("archer")
	await _wait(0.5)
	w.menus.auto_pick = true
	w.coop_classes.assign(jobs)
	w.training = false
	w.festival_mode = false
	w.set_stage("prontera")
	w.start_run("archer")
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new" and is_instance_valid(rt.get("support6")), "w46_defense_native_runtime"):
		_finish()
		return
	var support: Node = rt.get("support6")
	var mage: Player
	for hero in w.heroes:
		hero.hp = hero.max_hp
		if hero != w.player:
			hero.global_position = w.player.global_position
			if str(hero.get_meta("svv_bot_class","")) == "mage":
				mage = hero
	if not _check(is_instance_valid(mage),"w46_defense_native_identity"):
		_finish()
		return
	var existing: Array = w.enemies.duplicate()
	w.spawn_enemy("poring",w.player.global_position+Vector3(3,0,0),false)
	var target: Enemy
	for enemy in w.enemies:
		if is_instance_valid(enemy) and not existing.has(enemy):
			target = enemy
			break
	if not _check(is_instance_valid(target) and target.hp > 0,"w46_defense_native_enemy"):
		_finish()
		return
	# Controlled hit evidence on a native enemy. Isolate the incoming
	# Player adapter from the still-unverified outgoing attribution hook.
	support.call("mark_after_hit",target,mage,target.hp+1.0)
	w.player.hp = w.player.max_hp * 0.30
	var amount: float = w.player.max_hp * 0.35
	var result: Variant = w.player.call("svv_w46_defend",target,amount)
	_check(is_equal_approx(float(result),amount*0.30) and support.get("last_defense") == "thief","w46_defense_native_riku")
	_check(Support6.spent(_state(),1,"thief") == 1 and Support6.spent(_state(),1,"swordsman") == 0 and Support6.spent(_state(),1,"mage") == 0,"w46_defense_native_no_stack")
	w.player.hp = w.player.max_hp
	amount = w.player.max_hp * 0.20
	result = w.player.call("svv_w46_defend",target,amount)
	_check(is_equal_approx(float(result),amount*0.65) and support.get("last_defense") == "swordsman","w46_defense_native_alden")
	amount = w.player.max_hp * 0.10
	result = w.player.call("svv_w46_defend",target,amount)
	_check(is_equal_approx(float(result),amount*0.75) and support.get("last_defense") == "mage" and support.get("weak_mark") == null,"w46_defense_native_eira")
	_check(w.player.call("svv_w46_defend",target,amount) == amount,"w46_defense_native_no_repeat")
	Save.flush()
	Save.load_profile()
	_check(Support6.spent(_state(),1,"thief") == 1 and Support6.spent(_state(),1,"swordsman") == 1 and Support6.spent(_state(),1,"mage") == 1,"w46_defense_native_disk")
	_finish()

func _recovery_world(jobs: Array, points: int = 60) -> World:
	Save.set_setting("privacy_seen",true)
	Save.set_setting("onboarded",true)
	Save.set_setting(Quest.LEGACY_FRIENDS,jobs)
	Save.set_setting("svv_offline_party",jobs)
	var s := _state()
	for job in jobs:
		s["friends"][job]["points"] = points
	Save.set_setting(Quest.KEY,s)
	Save.flush()
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.enter_town("mage")
	await _wait(0.5)
	w.menus.auto_pick = true
	var native_jobs: Array[String] = []
	for job in jobs:
		native_jobs.append("super_novice" if job == "novice" else job)
	w.coop_classes.assign(native_jobs)
	w.training = false
	w.festival_mode = false
	w.set_stage("prontera")
	w.start_run("mage")
	return w

func _recovery_run() -> void:
	var w := await _recovery_world(["acolyte","merchant","novice"])
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new" and is_instance_valid(rt.get("support6")),"w46_recovery_native_runtime"):
		_finish()
		return
	var support: Node = rt.get("support6")
	# Deterministic controlled conditions on real native heroes. No natural
	# revival or five-second live combat claimed by this fixture.
	support.set_process(false)
	SVVAssistant.support_cooldown_seconds = 999.0
	w.autopilot = false
	for hero in w.heroes:
		hero.hp = hero.max_hp
		hero.global_position = w.player.global_position
	var max_hp: float = w.player.max_hp
	w.player.hp = max_hp*0.30
	var before: float = w.player.hp
	_check(SVVAssistant._try_support_heal(w) and is_equal_approx(w.player.hp-before,ceilf(max_hp*0.30)),"w46_recovery_native_mira")
	for enemy in w.enemies:
		if is_instance_valid(enemy) and enemy.global_position.distance_to(w.player.global_position) <= 12.0:
			enemy.global_position += Vector3(35,0,0)
	w.player.hp = max_hp*0.50
	before = w.player.hp
	for i in range(19):
		support.call("_sample_recovery",0.25)
	_check(w.player.hp == before and Support6.spent(_state(),1,"merchant") == 0,"w46_recovery_native_supply_wait")
	support.call("_sample_recovery",0.25)
	_check(is_equal_approx(w.player.hp-before,ceilf(max_hp*0.15)) and Support6.spent(_state(),1,"merchant") == 1,"w46_recovery_native_supply_heal")
	var recipient: Player
	for hero in w.heroes:
		if hero != w.player and str(hero.get_meta("svv_bot_class","")) == "merchant":
			recipient = hero
			break
	if not _check(is_instance_valid(recipient),"w46_recovery_native_recipient"):
		_finish()
		return
	recipient.downed = true
	recipient.hp = 0
	support.call("_sample_recovery",0.25)
	_check(recipient.downed and recipient.hp == 0 and Support6.spent(_state(),1,"novice") == 0,"w46_recovery_native_no_direct_revive")
	# Controlled native downed->living state transition for the observer.
	recipient.downed = false
	recipient.hp = recipient.max_hp*0.20
	before = recipient.hp
	support.call("_sample_recovery",0.25)
	_check(is_equal_approx(recipient.hp-before,ceilf(recipient.max_hp*0.15)) and Support6.spent(_state(),1,"novice") == 1,"w46_recovery_native_nao")
	before = recipient.hp
	support.call("_sample_recovery",0.25)
	_check(recipient.hp == before and Support6.spent(_state(),1,"novice") == 1,"w46_recovery_native_no_repeat")
	Save.flush()
	Save.load_profile()
	_check(Support6.spent(_state(),1,"acolyte") == 1 and Support6.spent(_state(),1,"merchant") == 1 and Support6.spent(_state(),1,"novice") == 1,"w46_recovery_native_disk")
	_finish()

func _petguard_run() -> void:
	var id := ""
	for candidate in GameData.PETS:
		if GameData.MONSTERS.has(candidate) and RoAssets.has_sprite(str(candidate)):
			id = str(candidate)
			break
	if not _check(not id.is_empty(),"w46_petguard_native_catalog"):
		_finish()
		return
	Save.add_pet(id)
	Save.set_active_pet(id)
	Save.set_pet_skin(id)
	Save.flush()
	var w := await _recovery_world(["doram"])
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new" and is_instance_valid(rt.get("support6")),"w46_petguard_native_runtime"):
		_finish()
		return
	var support: Node = rt.get("support6")
	var deadline := Time.get_ticks_msec()+10000
	while Time.get_ticks_msec()<deadline and not bool(support.call("_pet_near")):
		await get_tree().process_frame
	_check(bool(support.call("_pet_near")),"w46_petguard_native_follower")
	Save.set_active_pet("")
	_check(not bool(support.call("_pet_near")),"w46_petguard_native_deselect")
	Save.set_active_pet(id)
	Save.flush()
	_check(Save.has_pet(id) and Save.active_pet() == id and Support6.spent(_state(),1,"doram") == 0,"w46_petguard_native_inventory")
	_finish()

func _control_run() -> void:
	var jobs := ["gunslinger","taekwon","ninja"]
	var w := await _recovery_world(jobs)
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new" and is_instance_valid(rt.get("support6")),"w46_control_native_runtime"):
		_finish()
		return
	var support: Node = rt.get("support6")
	support.set_process(false)
	w.autopilot = false
	for hero in w.heroes:
		hero.hp = hero.max_hp
		if hero != w.player:
			hero.global_position = w.player.global_position + Vector3(15,0,0)
	w.player.hp = w.player.max_hp*0.30
	var targets: Array[Enemy] = []
	for i in range(3):
		var existing: Array = w.enemies.duplicate()
		w.spawn_enemy("poring",w.player.global_position+Vector3(1.0,0,float(i)*0.5),false)
		for enemy in w.enemies:
			if is_instance_valid(enemy) and not existing.has(enemy):
				targets.append(enemy)
				break
	if not _check(targets.size() == 3,"w46_control_native_targets"):
		_finish()
		return
	var contract: Dictionary = support.get("control_contract")
	print("W46_CONTROL_NATIVE_GATE ", JSON.stringify(contract))
	for i in range(jobs.size()):
		var job: String = jobs[i]
		var actor: Player
		for hero in w.heroes:
			if hero != w.player and str(hero.get_meta("svv_bot_class","")) == job:
				actor = hero
				break
		if not _check(is_instance_valid(actor),"w46_control_identity_" + job):
			continue
		var target: Enemy = targets[i]
		actor.global_position = target.global_position + Vector3(4.0 if job == "gunslinger" else 1.0,0,0)
		# Controlled post-hit evidence only. Native apply_status is real;
		# natural attack attribution and effect semantics are separate gates.
		var old: Dictionary = support.call("_control_snapshot",target)
		var ok: bool = support.call("_control_after_hit",target,actor,target.hp+1.0)
		_check(ok and not old.is_empty() and old != support.call("_control_snapshot",target) and Support6.spent(_state(),1,job) == 1,"w46_control_native_" + job)
		_check(not bool(support.call("_control_after_hit",target,actor,target.hp+1.0)),"w46_control_native_no_repeat_" + job)
		actor.global_position = w.player.global_position+Vector3(15,0,0)
	Save.flush()
	Save.load_profile()
	_check(Support6.spent(_state(),1,"gunslinger") == 1 and Support6.spent(_state(),1,"taekwon") == 1 and Support6.spent(_state(),1,"ninja") == 1,"w46_control_native_disk")
	_finish()

func _story8_run() -> void:
	var jobs := ["acolyte"]
	var resume := OS.get_cmdline_user_args().has("--party-bond-resume-qa")
	if not resume:
		Save.set_setting("privacy_seen",true)
		Save.set_setting("onboarded",true)
		Save.set_setting(Quest.LEGACY_FRIENDS,jobs)
		Save.set_setting("svv_offline_party",jobs)
		var seeded := _state()
		seeded["friends"]["acolyte"]["points"] = 80
		seeded["friends"]["acolyte"]["story_awards"] = {Story.event_id("acolyte"):true}
		Save.set_setting(Quest.KEY,seeded)
		Save.flush()
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	if resume:
		if not _check(RunSave.resume(w),"w46_story8_native_resume"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
	else:
		w.enter_town("mage")
		await _wait(0.5)
		w.menus.auto_pick = true
		w.coop_classes.assign(jobs)
		w.training = false
		w.festival_mode = false
		w.set_stage("prontera")
		w.start_run("mage")
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == ("existing" if resume else "new"),"w46_story8_native_restored" if resume else "w46_story8_native_start"):
		_finish()
		return
	var decision: Dictionary = rt.get("decision")
	_check(Quest.same(decision.get("story8",{}),{"acolyte":0}) and Quest.same(rt.call("snapshot_decision"),decision),"w46_story8_native_snapshot")
	_check(Story8.progress(_state(),"acolyte",true).get("step") == 0,"w46_story8_native_no_early")
	if not resume:
		_check(RunSave.save(w) and Quest.same(RunSave.info().get("svv_w46_party_bond",{}),decision),"w46_story8_native_suspend")
		Save.flush()
		_finish()
		return
	w.call("_end_run",true)
	await _wait(0.4)
	var model := Story8.progress(_state(),"acolyte",true)
	_check(model.get("step") == 1 and model.get("stage") == "pay_cave" and int(Bonds.profile(_state(),"acolyte")["points"]) == 87,"w46_story8_native_first_clear")
	w.enter_town("mage")
	await _wait(0.5)
	w.menus.auto_pick = true
	w.coop_classes.assign(jobs)
	w.training = false
	w.festival_mode = false
	if not w.is_stage_unlocked("pay_cave"):
		Save.flush()
		Save.load_profile()
		_check(Story8.progress(_state(),"acolyte",true).get("step") == 1,"w46_story8_native_locked_progress_saved")
		w.menus.show_friends()
		await _wait(0.3)
		SVVAssistant._select_friend("acolyte")
		await _wait(0.2)
		_check(SVVAssistant.friend_details.text.contains("1/2 chặng"),"w46_story8_native_locked_journal")
		SVVAssistant.back_button.pressed.emit()
		# Isolated test precondition, not a game unlock shortcut. The pinned
		# audit confirmed Save.clear_stage(id:String) and is_stage_cleared.
		var prerequisite: Variant = GameData.STAGES["pay_cave"].get("unlock","")
		if not _check(Save._name == "profile_offline_test" and OS.get_cmdline_user_args().has("--offline-test") and OS.get_cmdline_user_args().has("--friend-story8-qa") and prerequisite is String and GameData.STAGES.has(prerequisite) and prerequisite != "pay_cave" and Save.has_method("clear_stage"),"w46_story8_native_prerequisite_contract"):
			_finish()
			return
		var before := _state().duplicate(true)
		Save.call("clear_stage",str(prerequisite))
		Save.flush()
		if not _check(bool(Save.call("is_stage_cleared",str(prerequisite))) and Quest.same(before,_state()),"w46_story8_native_prerequisite_seed"):
			_finish()
			return
	if not _check(w.is_stage_unlocked("pay_cave"),"w46_story8_native_second_map_unlocked"):
		_finish()
		return
	w.set_stage("pay_cave")
	w.start_run("mage")
	rt = await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new" and int(rt.get("decision").get("serial",0)) == 2 and Quest.same(rt.get("decision").get("story8",{}),{"acolyte":1}),"w46_story8_native_second_start"):
		_finish()
		return
	w.call("_end_run",true)
	await _wait(0.4)
	model = Story8.progress(_state(),"acolyte",true)
	_check(model.get("status") == "completed" and model.get("keepsake") == Story8.DATA["acolyte"]["keepsake"] and Bonds.hearts(_state(),"acolyte") == 10,"w46_story8_native_keepsake")
	rt.call("finish",true,false)
	Save.flush()
	Save.load_profile()
	model = Story8.progress(_state(),"acolyte",true)
	_check(model.get("step") == 2 and model.get("keepsake") == Story8.DATA["acolyte"]["keepsake"] and Party._record(_state())["active"].is_empty(),"w46_story8_native_replay")
	w.enter_town("mage")
	await _wait(0.5)
	w.menus.show_friends()
	await _wait(0.3)
	SVVAssistant._select_friend("acolyte")
	await _wait(0.2)
	_check(SVVAssistant.friend_details.text.contains("2/2 chặng") and SVVAssistant.friend_details.text.contains(Story8.DATA["acolyte"]["keepsake"]),"w46_story8_native_journal")
	_finish()

func _guard8_run() -> void:
	var jobs := ["acolyte","archer","swordsman"]
	var w := await _recovery_world(jobs,80)
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new" and is_instance_valid(rt.get("support6")),"w46_guard8_native_runtime"):
		_finish()
		return
	var support: Node = rt.get("support6")
	support.set_process(false)
	w.autopilot = false
	var knight: Player
	for hero in w.heroes:
		hero.hp = hero.max_hp
		if hero != w.player:
			hero.global_position = w.player.global_position
			if str(hero.get_meta("svv_bot_class","")) == "swordsman":
				knight = hero
	var existing: Array = w.enemies.duplicate()
	w.spawn_enemy("poring",w.player.global_position+Vector3(3,0,0),false)
	var enemy: Enemy
	for candidate in w.enemies:
		if is_instance_valid(candidate) and not existing.has(candidate):
			enemy = candidate
			break
	if not _check(is_instance_valid(enemy) and is_instance_valid(knight),"w46_guard8_native_identity"):
		_finish()
		return
	var before_state := _state().duplicate(true)
	# Keep below Alden's active 15%-max-HP threshold for pure passive checks.
	var base: float = w.player.max_hp*0.10
	var result: Variant = w.player.call("svv_w46_defend",enemy,base)
	_check(is_equal_approx(float(result),base*0.85) and int(support.get("last_guard8")) == 3,"w46_guard8_native_three")
	knight.downed = true
	knight.hp = 0.0
	result = w.player.call("svv_w46_defend",enemy,base)
	_check(is_equal_approx(float(result),base*0.90) and int(support.get("last_guard8")) == 2,"w46_guard8_native_downed")
	_check(Quest.same(before_state,_state()),"w46_guard8_native_read_only")
	knight.downed = false
	knight.hp = knight.max_hp
	w.player.hp = w.player.max_hp
	base = w.player.max_hp*0.20
	result = w.player.call("svv_w46_defend",enemy,base)
	_check(is_equal_approx(float(result),base*0.65) and support.get("last_defense") == "swordsman" and Support6.spent(_state(),1,"swordsman") == 1,"w46_guard8_native_active_no_stack")
	# Call the observed native HP debit path, not just the helper. Actual
	# armor/dodge/etc remain native. A verified debit must equal the result
	# returned by our hook; no PASS if the native method never reaches it.
	var matched := false
	for i in range(4):
		w.player.hp = w.player.max_hp
		var hp: float = w.player.hp
		support.set("last_debit_base",0.0)
		w.player.call("_take_damage",w.player.max_hp*0.10,w,enemy)
		var raw: float = float(support.get("last_debit_base"))
		var reduced: float = float(support.get("last_debit_result"))
		if raw > 0.0 and reduced < raw and is_equal_approx(reduced,raw*0.85) and is_equal_approx(hp-w.player.hp,reduced):
			matched = true
			break
	_check(matched,"w46_guard8_native_hp_debit")
	_finish()

func _ultimate10_run() -> void:
	var args := OS.get_cmdline_user_args()
	var job := "acolyte" if args.has("--ultimate-heal-qa") else ("swordsman" if args.has("--ultimate-ward-qa") else "mage")
	for arg in args:
		if arg.begins_with("--ultimate-job="):
			job = arg.trim_prefix("--ultimate-job=")
	if not _check(Party.ULT10_DATA.has(job),"w46_ultimate_native_known_job"):
		_finish()
		return
	var jobs := [job,"thief"] if job != "thief" else [job,"acolyte"]
	var cfg: Dictionary = Party.ULT10_DATA[job]
	var resume := args.has("--party-bond-resume-qa")
	if resume:
		var resumed_world: World = load("res://scenes/main.tscn").instantiate() as World
		get_tree().root.add_child(resumed_world)
		await _wait(0.8)
		resumed_world.menus.auto_pick = true
		if not _check(RunSave.resume(resumed_world),"w46_ultimate_resume_native"):
			_finish()
			return
		resumed_world.menus.close()
		get_tree().paused = false
		var restored := await _runtime(resumed_world)
		if not _check(is_instance_valid(restored) and restored.get("status") == "existing" and is_instance_valid(restored.get("support6")),"w46_ultimate_resume_runtime"):
			_finish()
			return
		var adapter: Node = restored.get("support6")
		_check(Party.ultimate10_record(_state(),1).get("job") == job and not adapter.get("ultimate_panel").visible,"w46_ultimate_resume_spent")
		_check(not bool(adapter.call("_activate_ultimate10",job)) and not bool(adapter.call("_activate_ultimate10",jobs[1])),"w46_ultimate_resume_no_repeat")
		_finish()
		return
	if job == "doram":
		var id := ""
		for candidate in GameData.PETS:
			if GameData.MONSTERS.has(candidate) and RoAssets.has_sprite(str(candidate)):
				id = str(candidate)
				break
		if not _check(not id.is_empty(),"w46_ultimate_native_pet_catalog"):
			_finish()
			return
		Save.add_pet(id)
		Save.set_active_pet(id)
		Save.set_pet_skin(id)
		Save.flush()
	var w := await _recovery_world(jobs,100)
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new" and is_instance_valid(rt.get("support6")),"w46_ultimate_native_runtime"):
		_finish()
		return
	var support: Node = rt.get("support6")
	support.set_process(false)
	w.autopilot = false
	if job == "doram":
		var deadline := Time.get_ticks_msec()+10000
		while Time.get_ticks_msec()<deadline and not bool(support.call("_pet_near")):
			await get_tree().process_frame
		if not _check(bool(support.call("_pet_near")),"w46_ultimate_native_pet_owned"):
			_finish()
			return
	var actor: Player
	var other: Player
	for hero in w.heroes:
		hero.hp = hero.max_hp*0.50
		if hero != w.player:
			hero.global_position = w.player.global_position
			var native_job: String = str(hero.get_meta("svv_bot_class",""))
			if (native_job == job or (job == "novice" and native_job == "super_novice")):
				actor = hero
			else:
				other = hero
	if not _check(is_instance_valid(actor) and is_instance_valid(other),"w46_ultimate_native_actor"):
		_finish()
		return
	# Keep lowest-ratio target deterministic for Nao. Downed actors do not
	# participate in heals or preflight.
	if job == "novice":
		w.player.hp = w.player.max_hp*0.20
	actor.hp = actor.max_hp*0.60
	other.hp = other.max_hp*0.70
	var existing: Array = w.enemies.duplicate()
	w.spawn_enemy("poring",w.player.global_position+Vector3(2,0,0),false)
	var target: Enemy
	for enemy in w.enemies:
		if is_instance_valid(enemy) and not existing.has(enemy):
			target = enemy
			break
	if not _check(is_instance_valid(target),"w46_ultimate_native_target"):
		_finish()
		return
	var buttons: Dictionary = support.get("ultimate_buttons")
	if not _check(buttons.has(job) and is_instance_valid(buttons[job]),"w46_ultimate_native_button"):
		_finish()
		return
	support.call("_refresh_ultimate_ui")
	var button: Button = buttons[job]
	_check(not button.visible and support.get("ultimate_toggle").visible,"w46_ultimate_native_collapsed")
	support.get("ultimate_toggle").pressed.emit()
	if not _check(button.visible and not button.disabled,"w46_ultimate_native_preflight"):
		_finish()
		return
	# Move the selected actor away, ensure the visible button cannot spend.
	var near := actor.global_position
	actor.global_position = w.player.global_position+Vector3(20,0,0)
	button.pressed.emit()
	_check(Party.ultimate10_record(_state(),1).get("job") == "","w46_ultimate_native_distance_gate")
	actor.global_position = near
	var before_hp: float = w.player.hp
	var actor_hp: float = actor.hp
	var other_hp: float = other.hp
	button.pressed.emit()
	var effect := false
	match str(cfg["kind"]):
		"heal":
			effect = is_equal_approx(w.player.hp-before_hp,minf(w.player.max_hp-before_hp,ceilf(w.player.max_hp*float(cfg["fraction"]))))
			if job == "merchant" or job == "novice":
				effect = effect and is_equal_approx(actor.hp,actor_hp) and is_equal_approx(other.hp,other_hp)
			else:
				effect = effect and is_equal_approx(actor.hp-actor_hp,minf(actor.max_hp-actor_hp,ceilf(actor.max_hp*float(cfg["fraction"]))))
			_check(effect,"w46_ultimate_native_heal")
		"ward":
			var base: float = w.player.max_hp*0.10
			effect = is_equal_approx(float(support.get("ward10_seconds")),float(cfg["seconds"])) and is_equal_approx(float(w.player.call("svv_w46_defend",target,base)),base*(1.0-float(cfg["fraction"])))
			_check(effect,"w46_ultimate_native_ward")
		"control":
			var status: Dictionary = support.call("_control_snapshot",target)
			effect = status.get("status") == cfg["status"] and float(status.get("status_time",0.0)) > 0.0
			_check(effect,"w46_ultimate_native_control")
	_check(effect,"w46_ultimate_job_"+job)
	_check(support.get("ultimate10_last") == job and not bool(support.call("_activate_ultimate10",jobs[1])) and not support.get("ultimate_panel").visible,"w46_ultimate_native_shared")
	Save.flush()
	Save.load_profile()
	_check(Party.ultimate10_record(_state(),1).get("job") == job and not Party.ultimate10_ready(_state(),1,jobs[1],jobs),"w46_ultimate_native_disk")
	if job == "acolyte" and args.has("--ultimate-job=acolyte"):
		_check(RunSave.save(w),"w46_ultimate_native_suspend")
		Save.flush()
	_finish()

func _candidate_run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if not _check(not arg.ends_with("-qa") and not arg.contains("fixture"),"w46_candidate_no_fixture_flags"):
			_finish()
			return
	var jobs := ["acolyte","swordsman","archer"]
	var w := await _recovery_world(jobs,100)
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new","w46_candidate_party_started"):
		_finish()
		return
	# Real Player/BotHero objects, not portrait-only data. The selected
	# recruited party must retain its class IDs and canonical appearance.
	var named_count := 0
	for hero in w.heroes:
		if hero == w.player or not is_instance_valid(hero):
			continue
		var friend_job: String = str(hero.class_id)
		var expected_name: String = str(SVVAssistant._friend_profile(friend_job).get("name",""))
		var expected_look: Dictionary = SVVCompanionTown._resolved_look(friend_job)
		var exact: bool = hero.input is HeroInput.BotHero and hero.get_meta("svv_w47_friend_job","")==friend_job and not expected_look.is_empty()
		for key in ["gender","hair","hair_color","cloth"]:
			exact = exact and hero.appearance.get(key)==expected_look.get(key)
		var native_def: Variant=hero.get("def")
		var name_key: String=str(hero.get_meta("svv_w47_name_key",""))
		exact=exact and not expected_name.is_empty() and not name_key.is_empty() and hero.appearance.get(name_key,"")==expected_name and native_def is Dictionary and native_def.get("name","")==expected_name and GameData.CLASSES[friend_job].get("name","")!=expected_name
		if _check(exact,"w47_recruited_identity_"+friend_job):
			named_count+=1
	_check(named_count==3 and not w.player.has_meta("svv_w47_friend_job"),"w47_recruited_party_identity")
	# Full real party prevents a random guest from changing this isolated
	# integration fixture. This does not claim recruitment acceptance.
	var scheduler: Node = w.get_node_or_null("SVVW45Runtime")
	if scheduler == null:
		for child in w.get_children():
			if child.has_method("snapshot_decision") and child != rt and child.has_method("_start_decision"):
				scheduler = child
				break
	if not _check(is_instance_valid(scheduler),"w46_candidate_scheduler_present"):
		_finish()
		return
	var deadline := Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<deadline and str(scheduler.get("status")) == "armed":
		await get_tree().process_frame
	if not _check(str(scheduler.get("status")) == "new" and scheduler.get("decision").get("job") == "","w46_candidate_scheduler_started"):
		_finish()
		return
	var support: Node = rt.get("support6")
	var story: CanvasLayer = rt.get("story_ui")
	if not _check(is_instance_valid(support) and is_instance_valid(story) and is_instance_valid(support.get("ultimate_toggle")),"w46_candidate_both_perks"):
		_finish()
		return
	support.set_process(false)
	story.set_process(false)
	w.autopilot = false
	for hero in w.heroes:
		hero.hp = hero.max_hp*0.40
		if hero != w.player:
			hero.global_position = w.player.global_position
	var prior := _state().duplicate(true)
	var before: float = w.player.hp
	support.call("_refresh_ultimate_ui")
	support.get("ultimate_toggle").pressed.emit()
	var buttons: Dictionary = support.get("ultimate_buttons")
	if not _check(buttons.has("acolyte") and not buttons["acolyte"].disabled,"w46_candidate_button_ready"):
		_finish()
		return
	buttons["acolyte"].pressed.emit()
	_check(w.player.hp > before and Party.ultimate10_record(_state(),1).get("job") == "acolyte","w46_candidate_heal_and_save")
	_check(Quest.same(prior["active_run"],_state()["active_run"]),"w46_candidate_scheduler_preserved")
	_check(RunSave.save(w),"w46_candidate_suspend")
	var disk: Dictionary = RunSave.info()
	_check(Quest.same(disk.get("svv_w45_schedule",{}),scheduler.call("snapshot_decision")) and Quest.same(disk.get("svv_w46_party_bond",{}),rt.call("snapshot_decision")),"w46_candidate_both_snapshots")
	w.call("_end_run",true)
	await _wait(0.4)
	_check(_state()["active_run"].is_empty() and Party._record(_state())["active"].is_empty(),"w46_candidate_both_closed")
	w.enter_town("mage")
	await _wait(0.8)
	var retired_shops: Array[BaseButton] = []
	for node in get_tree().root.find_children("*","BaseButton",true,false):
		if node.has_meta("svv_online_shop_retired"):
			retired_shops.append(node as BaseButton)
	_check(not retired_shops.is_empty() and retired_shops.all(func(b): return not b.is_visible_in_tree() and b.disabled and b.focus_mode == Control.FOCUS_NONE and b.pressed.get_connections().is_empty()),"w48_native_town_shop_hidden")
	# Simulate a native HUD rebuild trying to show the retired control again.
	for shop in retired_shops:
		shop.show()
	await _wait(0.2)
	_check(not retired_shops.is_empty() and retired_shops.all(func(b): return not b.visible and b.pressed.get_connections().is_empty()),"w48_native_town_shop_stays_hidden")
	w.menus.show_town_menu()
	await _wait(0.3)
	var menu_copy := ""
	for node in w.menus.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button):
			menu_copy += tr(str(node.text)) + "\n"
	_check(menu_copy.contains("Discord") and not SVVSocialCleanup.is_donation_text(menu_copy), "w47_no_donation_in_town")
	var gifts := get_node_or_null("/root/SVVGiftcode")
	if not _check(menu_copy.contains("Giftcode") and is_instance_valid(gifts), "w48_giftcode_native_menu"):
		_finish()
		return
	gifts.open_menu()
	await _wait(0.2)
	if not _check(is_instance_valid(gifts.dialog) and gifts.dialog.visible, "w48_giftcode_dialog_open"):
		_finish()
		return
	gifts.keypad_toggle.pressed.emit()
	gifts.keypad.get_child(0).pressed.emit()
	_check(gifts.keypad.visible and gifts.code_field.text == "A", "w48_giftcode_keypad")
	gifts.code_field.clear()
	var gift_zeny := int(Save.data.zeny)
	var gift_ore := int(Save.data.get("materials",{}).get("oridecon",0))
	var gift_elu := int(Save.data.get("materials",{}).get("elunium",0))
	gifts.code_field.text = "  rag-prontera-mlvkenty  "
	gifts.redeem_button.pressed.emit()
	Save.flush()
	Save.load_profile()
	var gift_receipt: Dictionary = Save.setting("svv_giftcode_claims_v1",{})
	_check(gifts.status.text.begins_with("Đã nhận:") and int(Save.data.zeny) == gift_zeny + 5000 and int(Save.data.materials.get("oridecon",0)) == gift_ore + 2 and int(Save.data.materials.get("elunium",0)) == gift_elu + 2 and gift_receipt.get("claims",{}).has("community-2026-01"), "w48_giftcode_reward_persisted")
	gifts.code_field.text = "RAG-PRONTERA-MLVKENTY"
	gifts.redeem_button.pressed.emit()
	_check(gifts.status.text.contains("đã nhận mã") and int(Save.data.zeny) == gift_zeny + 5000, "w48_giftcode_duplicate_rejected")
	gifts.code_field.text = "BAD-CODE"
	gifts.redeem_button.pressed.emit()
	_check(gifts.status.text == "Mã không hợp lệ." and int(Save.data.zeny) == gift_zeny + 5000, "w48_giftcode_bad_code_rejected")
	gifts.dialog.hide()
	w.menus.show_friends()
	await _wait(0.3)
	SVVAssistant._select_friend("acolyte")
	await _wait(0.2)
	_check(SVVAssistant.panel.visible and SVVAssistant.friend_details.text.contains("10 tim"),"w46_candidate_journal")
	# Real journal controls use the same textures as the in-run HUD.
	var heart_row: Dictionary = SVVAssistant._journal_selected().duplicate(true)
	var strip: HBoxContainer = SVVAssistant.friend_heart_strip
	var icons_ok: bool = is_instance_valid(strip) and strip.is_visible_in_tree() and strip.get_child_count() == 10
	if icons_ok:
		for value in [0,1,2,5,10]:
			SVVUIAccess.set_friend_hearts(strip,value)
			await _wait(0.05)
			for index in range(10):
				var slot := strip.get_child(index) as TextureRect
				icons_ok = icons_ok and is_instance_valid(slot.texture) and slot.texture == SVVUIAccess.friend_heart_texture(index < value) and slot.texture.get_size() == Vector2(24,24) and slot.is_visible_in_tree()
			icons_ok = icons_ok and strip.get_meta("svv_heart_count",-1) == value
	SVVUIAccess.set_friend_hearts(strip,int(heart_row["hearts"]))
	_check(icons_ok and not SVVAssistant.friend_details.text.contains("♥") and not SVVAssistant.friend_details.text.contains("♡"),"w47_web_heart_icons")
	var root_window: Window = get_tree().root
	for resolution in [Vector2i(1280,720),Vector2i(844,390),Vector2i(390,844)]:
		root_window.size = resolution
		await _wait(0.3)
		var portrait_rect: Rect2=SVVAssistant.friend_portrait.get_global_rect()
		_check(SVVAssistant.friend_portrait.visible and is_equal_approx(portrait_rect.size.x,portrait_rect.size.y) and SVVAssistant.friend_portrait.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_CENTERED,"w47_square_portrait_"+str(resolution.x))
		var back: Button=SVVAssistant.back_button
		back.grab_focus()
		var focus_style: StyleBox=back.get_theme_stylebox("focus")
		_check(back.get_theme_color("font_focus_color")==Color("253d74") and focus_style is StyleBoxFlat and not focus_style.draw_center and SVVAssistant.panel.get_global_rect().encloses(back.get_global_rect()),"w47_readable_back_"+str(resolution.x))
	SVVAssistant._close()
	root_window.size = Vector2i(1280,720)
	w.menus.show_class_select("mage")
	await _wait(0.6)
	var class_gift: Button = SVVUIAccess.gift_button
	if _check(is_instance_valid(class_gift) and class_gift.is_visible_in_tree() and not class_gift.disabled,"w48_giftcode_class_visible"):
		class_gift.pressed.emit()
		await _wait(0.2)
		_check(gifts.dialog.visible and not gifts.redeem_button.disabled,"w48_giftcode_class_open")
		gifts.dialog.hide()
	w.menus.show_options("game")
	await _wait(0.6)
	var options: Variant = w.menus.get("_options")
	var online_rows := 0
	if is_instance_valid(options):
		for node in options.find_children("*","Control",true,false):
			if node.is_visible_in_tree() and SVVUIAccess._exact_ui(SVVUIAccess._reported_text(node),SVVUIAccess.CLOUD_HEADINGS):
				online_rows += 1
	_check(is_instance_valid(options) and options.is_visible_in_tree() and online_rows == 0,"w48_cloud_heading_removed")
	w.menus.close_options()
	_check(SVVUIAccess._reported_ui_copy("Se busca",false) == "Đang tuyển" and SVVUIAccess._reported_ui_copy("Guía, personaje, amigos, opciones y salir",false) == "Hướng dẫn, nhân vật, bạn bè, tùy chọn và thoát","w48_spanish_ui_copy")
	var artist := Button.new()
	artist.text = "Artist Skins"
	artist.pressed.connect(func(): pass)
	add_child(artist)
	SVVUIAccess._retire_artist_button(artist)
	_check(not artist.visible and artist.disabled and artist.focus_mode == Control.FOCUS_NONE and artist.pressed.get_connections().is_empty(),"w48_artist_button_hidden")
	artist.queue_free()
	_finish()

func _candidate_guest_run() -> void:
	var jobs := ["swordsman","novice"]
	var w := await _recovery_world(jobs,100)
	var rt := await _runtime(w)
	if not _check(is_instance_valid(rt) and rt.get("status") == "new","w46_guest_party_started"):
		_finish()
		return
	var scheduler: Node = w.get_node_or_null("SVVW45Runtime")
	var deadline := Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline and (not is_instance_valid(scheduler) or str(scheduler.get("status")) == "armed"):
		await get_tree().process_frame
		scheduler = w.get_node_or_null("SVVW45Runtime")
	if not _check(is_instance_valid(scheduler) and scheduler.get("decision").get("job") == "acolyte" and is_instance_valid(scheduler.get("adapter")),"w46_guest_mira_selected"):
		_finish()
		return
	var encounter: CanvasLayer = scheduler.get("adapter")
	var retry_context: Dictionary = scheduler.call("_context",1)
	var support: Node = rt.get("support6")
	var story: CanvasLayer = rt.get("story_ui")
	story.set_process(false)
	story.call("_cancel")
	support.set_process(false)
	w.autopilot = false
	await _w47_press_interaction(true)
	_check(encounter.get("phase") == "waiting", "w47_interaction_distant_pad_rejected")
	w.player.global_position = encounter.get("encounter_pos")
	await _wait(0.15)
	var button: Button = encounter.get("action")
	var panel: PanelContainer = encounter.get("panel")
	var view := panel.get_viewport_rect()
	print("W47_INTERACTION_LAYOUT ", JSON.stringify({"viewport":str(view), "panel":str(panel.get_global_rect()), "button":str(button.get_global_rect())}))
	_check(button.is_visible_in_tree() and button.get_global_rect().get_center().y > view.size.y * 0.5 and view.encloses(button.get_global_rect()), "w47_interaction_lower_visible")
	await _w47_press_interaction(true)
	_check(encounter.get("phase") == "defend", "w47_interaction_pad_rescue")
	if not _check(encounter.get("phase") == "defend","w46_guest_real_rescue_wave"):
		_finish()
		return
	for hero in w.heroes:
		if hero != w.player:
			hero.global_position = w.player.global_position
	var cached: Dictionary = encounter.get("saved_state")
	_check(Party.ultimate10_record(cached,1).get("job","") == "","w46_guest_cached_before_ultimate")
	support.call("_refresh_ultimate_ui")
	support.get("ultimate_toggle").pressed.emit()
	var buttons: Dictionary = support.get("ultimate_buttons")
	if not _check(buttons.has("swordsman") and not buttons["swordsman"].disabled,"w46_guest_ward_available"):
		_finish()
		return
	buttons["swordsman"].pressed.emit()
	if not _check(Party.ultimate10_record(_state(),1).get("job") == "swordsman","w46_guest_ward_durable"):
		_finish()
		return
	# Real native combat/death callbacks, never fabricate rescue evidence.
	w.autopilot = true
	Engine.time_scale = 2.0
	deadline = Time.get_ticks_msec()+45000
	while Time.get_ticks_msec()<deadline and encounter.get("phase") == "defend" and w.running and not w.player.downed:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	if not _check(encounter.get("phase") == "rescued" and Bonds.hearts(_state(),"acolyte") == 1,"w46_guest_rescue_after_party_write"):
		_finish()
		return
	w.player.global_position = encounter.get("encounter_pos")
	await _wait(0.15)
	await _w47_press_interaction(false)
	_check(encounter.get("phase") == "guest", "w47_interaction_keyboard_join")
	_check(encounter.get("phase") == "guest" and w.heroes.size() == 4 and not Save.setting(Quest.LEGACY_FRIENDS,[]).has("acolyte"),"w46_guest_not_permanent_party")
	_check(Party.ultimate10_record(_state(),1).get("job") == "swordsman" and Party._record(_state())["active"]["jobs"] == jobs,"w46_guest_preserve_party_ledger")
	_check(RunSave.save(w),"w46_guest_snapshot_saved")
	var disk := RunSave.info()
	_check(disk.has("svv_w45_guest") and disk.get("offline_party",[]).size() == 2 and disk.has("svv_w46_party_bond"),"w46_guest_separate_snapshot")
	Save.flush()
	Save.load_profile()
	_check(Bonds.hearts(_state(),"acolyte") == 1 and Party.ultimate10_record(_state(),1).get("job") == "swordsman","w46_guest_disk")
	await _wait(0.25)
	var live_strip: HBoxContainer = panel.find_child("FriendHeartStrip",true,false) as HBoxContainer
	var live_ok: bool = is_instance_valid(live_strip) and live_strip.is_visible_in_tree() and live_strip.get_child_count() == 10 and live_strip.get_meta("svv_heart_count",-1) == 1
	if live_ok:
		for index in range(10):
			var slot := live_strip.get_child(index) as TextureRect
			live_ok = live_ok and slot.texture == SVVUIAccess.friend_heart_texture(index == 0)
	_check(live_ok and not str(encounter.get("prompt").text).contains("♥"),"w49_live_heart_icons")
	# A disposable physical objective fixture tests the shared visual path.
	# Real dropped Mira bags are independently checked in the mira group.
	var objective := Node3D.new()
	w.run_root.add_child(objective)
	objective.global_position = w.player.global_position + Vector3(8,0,0)
	var beacon: Node3D = SVVUIAccess.mark_friend_objective(encounter,objective,"Túi tiếp tế",1.5)
	var plain := Node3D.new()
	w.run_root.add_child(plain)
	await _wait(0.35)
	var sign: Label3D = beacon.get_node_or_null("QuestSign") as Label3D
	var hint: Label = panel.find_child("FriendObjectiveHint",true,false) as Label
	_check(is_instance_valid(sign) and sign.font_size >= 44 and sign.outline_size >= 10 and sign.no_depth_test and beacon.has_node("QuestHalo") and beacon.visible and not plain.is_in_group(SVVUIAccess.FRIEND_OBJECTIVE_GROUP),"w49_objective_beacon_visible")
	_check(is_instance_valid(hint) and hint.is_visible_in_tree() and hint.text.contains("Túi tiếp tế") and hint.text.contains(" m"),"w49_objective_distance_hint")
	objective.queue_free()
	plain.queue_free()
	await _wait(0.35)
	_check(not is_instance_valid(beacon) and not hint.visible,"w49_objective_removed_no_stale_hint")
	var failed_object := Node3D.new()
	w.run_root.add_child(failed_object)
	failed_object.global_position = w.player.global_position + Vector3(8,0,0)
	var failed_beacon: Node3D = SVVUIAccess.mark_friend_objective(encounter,failed_object,"Túi tiếp tế")
	# Controlled failure through the real adapter, not natural combat defeat.
	get_tree().paused = true
	var persisted := _state()
	encounter.call("_fail","qa_controlled_failure")
	_check(panel.visible and not button.visible and encounter.get("phase") == "failed","w49_failure_notice_visible")
	await _wait(0.4)
	_check(not failed_beacon.visible and not hint.visible,"w49_objective_hidden_on_failure")
	failed_object.queue_free()
	await _wait(9.0)
	_check(panel.visible,"w49_failure_notice_before_10s")
	await _wait(1.0)
	_check(not panel.visible and encounter.get("phase") == "failed" and Quest.same(persisted,_state()),"w49_failure_notice_hidden_no_save_change")
	get_tree().paused = false
	var closed := Scheduler.plan_finish(Save.data,persisted,1,"prontera",false)
	if _check(closed.get("ok",false),"w49_mira_failed_run_closed"):
		var next := Scheduler.plan_start(closed.profile,closed.state,2,retry_context,99,0)
		_check(next.get("ok",false) and next.get("decision",{}).get("job") == "acolyte" and Quest.same(Quest.record(persisted),Quest.record(next.state)) and Bonds.hearts(next.state,"acolyte") == 1,"w49_mira_retry_worst_roll_preserves_progress")
	# Use the normal end-run hook and actual new map lifecycle.
	var old_adapter_id: int = encounter.get_instance_id()
	w.call("_end_run",false)
	await _wait(0.5)
	w.enter_town("mage")
	await _wait(0.5)
	w.menus.auto_pick = true
	w.coop_classes.assign(["swordsman","super_novice"])
	w.training = false
	w.festival_mode = false
	w.set_stage("prontera")
	get_tree().paused = false
	w.start_run("mage")
	var retry_deadline := Time.get_ticks_msec()+20000
	var retry_scheduler: Node
	while Time.get_ticks_msec()<retry_deadline:
		retry_scheduler = w.get_node_or_null("SVVW45Runtime")
		if is_instance_valid(retry_scheduler) and retry_scheduler.get("status") == "new":
			break
		await get_tree().process_frame
	var retry_adapter: Variant = retry_scheduler.get("adapter") if is_instance_valid(retry_scheduler) else null
	_check(is_instance_valid(retry_adapter) and retry_adapter.get_instance_id() != old_adapter_id and retry_scheduler.get("decision").get("job") == "acolyte" and retry_adapter.get("phase") == "waiting" and Bonds.hearts(_state(),"acolyte") == 1,"w49_mira_retry_real_map")
	_finish()

func _w47_press_interaction(pad: bool) -> void:
	for down in [true, false]:
		if pad:
			var event := InputEventJoypadButton.new()
			event.device = 0
			event.button_index = JOY_BUTTON_A
			event.pressed = down
			Input.parse_input_event(event)
		else:
			var event := InputEventKey.new()
			event.keycode = KEY_E
			event.physical_keycode = KEY_E
			event.pressed = down
			Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
