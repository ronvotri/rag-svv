extends Node
## Isolated native direct-map contract probe, not the full Lumi quest.
const Pet = preload("res://addons/svv_offline/friend_lumi_pet_native.gd")
const Rescue = preload("res://addons/svv_offline/friend_lumi_quest.gd")
const Lumi = preload("res://addons/svv_offline/friend_lumi_native.gd")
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

func _finish() -> void:
	print("W45_NATIVE_QA COMPLETE errors=", errors)
	get_tree().quit(0 if errors == 0 else 1)

func _watchdog() -> void:
	_check(false, "lumi_probe_watchdog")
	_finish()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _start(w: World) -> bool:
	w.menus.auto_pick = true
	w.coop_classes.clear()
	w.training = false
	w.festival_mode = false
	w.set_stage("payon")
	w.start_run("mage")
	var deadline: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline and (not w.running or not is_instance_valid(w.player) or w.map == null or get_tree().paused):
		await get_tree().process_frame
	w.autopilot = false
	return w.running and is_instance_valid(w.player) and w.map != null and str(w.stage_id) == "payon" and not get_tree().paused

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _check(Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--lumi-pet-native-qa"), "lumi_probe_isolated"):
		_finish()
		return
	if args.has("--lumi-quest-native-qa"):
		await _quest_run(args.has("--lumi-quest-resume-qa"))
		return
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.enter_town("mage")
	await _wait(0.5)
	if not _check(await _start(w), "lumi_pet_native_direct_map"):
		_finish()
		return
	_check(not Pet.eligible(w, 1) and Pet.evidence(w, 1).is_empty(), "lumi_native_no_pet_rejected")
	var fixture_id := ""
	for id in GameData.PETS:
		if GameData.MONSTERS.has(id) and RoAssets.has_sprite(str(id)):
			fixture_id = str(id)
			break
	if not _check(not fixture_id.is_empty(), "lumi_catalog_pet_sprite_candidate"):
		_finish()
		return
	w.enter_town("mage")
	await _wait(0.4)
	# Native API, only seeded QA ownership; not proof of natural taming.
	Save.add_pet(fixture_id)
	Save.set_active_pet(fixture_id)
	Save.set_pet_skin(fixture_id)
	Save.flush()
	if not _check(await _start(w) and Pet.eligible(w, 1) and Save.has_pet(fixture_id), "lumi_native_owned_equipped_visible_pet"):
		_finish()
		return
	var evidence := Pet.evidence(w, 1)
	_check(evidence.get("pet_id") == fixture_id and evidence.get("serial") == 1, "lumi_native_pet_evidence_bound_to_run")
	Save.set_active_pet("")
	_check(Pet.evidence(w, 1).is_empty(), "lumi_native_deselected_pet_rejected")
	Save.set_active_pet(fixture_id)
	Save.flush()
	var follower: RoVisual = w.pet
	follower.hide()
	_check(Pet.evidence(w, 1).is_empty(), "lumi_native_hidden_follower_rejected")
	follower.show()
	_check(Pet.eligible(w, 1), "lumi_native_visible_follower_restored")
	var look: Dictionary = Pet.look()
	var art: RoSprite = Pet.art()
	print("W45_NATIVE_QA LUMI_BODY ", JSON.stringify({"body":Pet.body_key(),"summoner_native":GameData.is_doram_body("summoner"),"summoner_f_present":RoAssets.has_sprite("summoner_f"),"doram_f_present":RoAssets.has_sprite("doram_f"),"head":look.get("head_key", ""), "composed":art != null}))
	if not _check(not look.is_empty() and art != null and str(look.get("head_key")) == "head_doram_f_1", "lumi_native_doram_specific_composition"):
		_finish()
		return
	var npc := RoVisual.new()
	w.run_root.add_child(npc)
	npc.setup(art, Color.WHITE, 40)
	npc.global_position = w.player.global_position + Vector3(2.0, 0.0, 0.0)
	SVVCompanionTown._set_idle(npc)
	_check(npc.sprite is Sprite3D and npc.sprite.texture != null, "lumi_native_doram_field_visual")
	var before: Array = w.coop_classes.duplicate()
	w.set_meta("svv_w45_guest_job", "doram")
	w._add_party_hero("doram", w.player.position)
	w.remove_meta("svv_w45_guest_job")
	if not _check(w.heroes.size() == 2 and w.coop_classes == before, "lumi_native_doram_guest_created"):
		_finish()
		return
	var guest: Player = w.heroes.back()
	_check(guest.class_id == "doram" and guest.input is HeroInput.BotHero and str(guest.appearance.get("gender")) == "f" and int(guest.appearance.get("hair", -1)) == int(look["hair"]), "lumi_native_doram_guest_look")
	_check(not Save.setting("svv_offline_friends", []).has("doram") and Save.has_pet(fixture_id) and Save.active_pet() == fixture_id, "lumi_native_probe_no_friend_or_pet_consumption")
	print("W45_NATIVE_QA LUMI_CONTRACT ", JSON.stringify({"pet_id":fixture_id,"head":look["head_key"],"stage":"payon","direct":true,"native_unlocked":w.is_stage_unlocked("payon")}))
	_finish()


func _quest_run(resume: bool) -> void:
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var state: Dictionary = Bonds.migrate(Save.setting(Quest.KEY, {}), Save.setting(Quest.LEGACY_FRIENDS, []))
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await _wait(0.8)
	w.menus.auto_pick = true
	var encounter = Lumi.new()
	add_child(encounter)
	var pet_id := ""
	if resume:
		if not _check(RunSave.exists() and Rescue.remaining_targets(state).size() == 2 and Rescue.remaining_herbs(state).size() == 1, "lumi_quest_partial_disk"):
			_finish()
			return
		var snapshot: Dictionary = RunSave.info()
		var block: Dictionary = snapshot.get(Rescue.SNAPSHOT_KEY, {})
		if not _check(Rescue.snapshot_matches(state, snapshot, "payon") and snapshot.get("offline_party", []).is_empty(), "lumi_quest_separate_guest_snapshot"):
			_finish()
			return
		if not _check(RunSave.resume(w), "lumi_quest_resume_native_run"):
			_finish()
			return
		w.menus.close()
		get_tree().paused = false
		w.autopilot = false
		pet_id = Save.active_pet()
		if not _check(Pet.eligible(w, 1), "lumi_quest_restored_real_pet"):
			_finish()
			return
		var wrong: Dictionary = snapshot.duplicate(true)
		wrong[Rescue.SNAPSHOT_KEY]["serial"] = 99
		_check(not encounter.restore_guest(w, wrong, true) and w.heroes.size() == 1, "lumi_quest_wrong_serial_rejected")
		if not _check(encounter.restore_guest(w, snapshot, true) and encounter.targets.size() == 2 and encounter.herbs.size() == 1 and is_instance_valid(encounter.injured), "lumi_quest_only_missing_objectives_restored"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		var saved: Dictionary = block["hero"]
		_check(w.heroes.size() == 2 and encounter.guest.input is HeroInput.BotHero and is_equal_approx(encounter.guest.hp, float(saved["offline_hp"])) and encounter.guest.level == int(saved.get("level", -1)), "lumi_quest_restored_guest_hp_level")
		_check(not encounter.restore_guest(w, snapshot, true) and w.heroes.size() == 2, "lumi_quest_guest_restore_replay_rejected")
	else:
		if not _check(not RunSave.exists() and state["active_run"].is_empty(), "lumi_quest_fresh_isolated_profile"):
			_finish()
			return
		w.enter_town("mage")
		await _wait(0.5)
		for id in GameData.PETS:
			if GameData.MONSTERS.has(id) and RoAssets.has_sprite(str(id)):
				pet_id = str(id)
				break
		if not _check(not pet_id.is_empty(), "lumi_quest_catalog_pet_fixture"):
			_finish()
			return
		Save.add_pet(pet_id)
		Save.set_active_pet(pet_id)
		Save.set_pet_skin(pet_id)
		Save.flush()
		if not _check(await _start(w) and Pet.eligible(w, 1), "lumi_quest_real_map_and_pet"):
			_finish()
			return
		if not _check(encounter.begin(w, 1, true), "lumi_quest_native_encounter"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1, "lumi_quest_distant_meet_rejected")
		w.player.global_position = encounter.point
		Save.set_active_pet("")
		encounter.interact()
		_check(encounter.phase == "waiting" and w.heroes.size() == 1, "lumi_quest_pet_required_to_meet")
		Save.set_active_pet(pet_id)
		Save.flush()
		encounter.interact()
		if not _check(encounter.phase == "rescue" and encounter.targets.size() == 1 and encounter.herbs.size() == 2 and is_instance_valid(encounter.injured) and w.heroes.size() == 2, "lumi_quest_real_guest_herbs_injured_creature"):
			print("W45_NATIVE_QA REASON ", encounter.reason)
			_finish()
			return
		_check(encounter.guest.class_id == "doram" and encounter.guest.input is HeroInput.BotHero and Bonds.hearts(encounter.state, "doram") == 1 and not Save.setting(Quest.LEGACY_FRIENDS, []).has("doram"), "lumi_quest_one_heart_native_guest")
		var token: String = str(encounter.herbs.keys()[0])
		_check(not encounter._collect_herb(token), "lumi_quest_distant_herb_rejected")
		var herb: Node3D = encounter.herbs[token]
		w.player.global_position = herb.global_position
		Save.set_active_pet("")
		_check(not encounter._collect_herb(token), "lumi_quest_missing_pet_blocks_pickup")
		Save.set_active_pet(pet_id)
		Save.flush()
		if not _check(encounter._collect_herb(token) and Rescue.remaining_herbs(encounter.state).size() == 1 and Rescue.remaining_targets(encounter.state).size() == 3, "lumi_quest_independent_native_pickup"):
			_finish()
			return
		_check(not encounter._collect_herb(token), "lumi_quest_herb_replay_rejected")
	w.autopilot = true
	Engine.time_scale = 2.0
	var deadline: int = Time.get_ticks_msec() + 100000
	while Time.get_ticks_msec() < deadline and encounter.phase == "rescue" and not encounter.targets.is_empty() and w.running and not w.player.downed:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	w.autopilot = false
	var left: int = 0 if resume else 2
	if not _check(encounter.phase == "rescue" and encounter.targets.is_empty() and Rescue.remaining_targets(encounter.state).size() == left and not encounter.uncredited_death, "lumi_quest_real_remaining_kills" if resume else "lumi_quest_real_first_kill"):
		print("W45_NATIVE_QA REASON ", encounter.reason)
		_finish()
		return
	if not resume:
		if _check(RunSave.save(w), "lumi_quest_native_suspend"):
			_check(Rescue.snapshot_matches(encounter.state, RunSave.info(), "payon") and not Save.setting(Quest.LEGACY_FRIENDS, []).has("doram"), "lumi_quest_saved_guest_not_friend")
		Save.flush()
		_finish()
		return
	w.player.global_position = encounter.injured.global_position
	_check(not Rescue.ready(encounter.state, 1, "payon", Pet.evidence(w, 1)), "lumi_quest_all_kills_missing_herb")
	var token: String = str(encounter.herbs.keys()[0])
	var herb: Node3D = encounter.herbs[token]
	w.player.global_position = herb.global_position
	if not _check(encounter._collect_herb(token) and Rescue.ready(encounter.state, 1, "payon", Pet.evidence(w, 1)), "lumi_quest_final_herb_ready"):
		_finish()
		return
	w.player.global_position = encounter.injured.global_position
	Save.set_active_pet("")
	encounter.interact()
	_check(encounter.phase == "rescue" and not Save.setting(Quest.LEGACY_FRIENDS, []).has("doram"), "lumi_quest_pet_required_at_rescue")
	Save.set_active_pet(pet_id)
	Save.flush()
	encounter.interact()
	_check(encounter.phase == "friend" and Save.setting(Quest.LEGACY_FRIENDS, []).has("doram") and Bonds.hearts(encounter.state, "doram") == 2 and Rescue.record(encounter.state).get("rescued") == true, "lumi_quest_real_rescue_recruits")
	_check(Save.has_pet(pet_id) and Save.active_pet() == pet_id and Pet.eligible(w, 1) and Save.setting("svv_offline_party", []).is_empty() and Rescue.record(encounter.state).get("herbs", []).is_empty(), "lumi_quest_pet_inventory_and_roster_preserved")
	Save.flush()
	_check(Rescue.record(Save.setting(Quest.KEY, {})).get("delivered") == true, "lumi_quest_completion_persistent")
	if _check(RunSave.save(w), "lumi_quest_completed_snapshot"):
		_check(Rescue.snapshot_matches(encounter.state, RunSave.info(), "payon"), "lumi_quest_completed_snapshot_valid")
	_finish()
