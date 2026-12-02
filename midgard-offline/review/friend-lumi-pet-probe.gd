extends Node
## Isolated native direct-map contract probe, not the full Lumi quest.
const Pet = preload("res://addons/svv_offline/friend_lumi_pet_native.gd")
var errors := 0

func _ready() -> void:
	get_tree().create_timer(120.0, true, false, true).timeout.connect(_watchdog)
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
