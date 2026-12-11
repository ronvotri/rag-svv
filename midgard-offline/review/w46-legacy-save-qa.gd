extends Node
## Synthetic encrypted profile/suspended run across old->W46 export projects.
## This scene is removed before export. Never uses a real player profile.
const LEGACY := "svv_offline_friends"
const ROSTER := "svv_offline_party"
const BONDS := "svv_friend_bonds_v1"
const JOBS := ["acolyte","swordsman","archer"]
const PATH := "user://svv_w46_legacy_qa.json"
var errors := 0

func check(ok: bool, label: String) -> bool:
	print("W46_LEGACY_SAVE_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1
	return ok

func finish() -> void:
	print("W46_LEGACY_SAVE_QA COMPLETE errors=",errors)
	get_tree().quit(0 if errors == 0 else 1)

func _ready() -> void:
	_run.call_deferred()

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,true,false,true).timeout

func same(a: Variant,b: Variant) -> bool:
	return JSON.parse_string(JSON.stringify(a)) == JSON.parse_string(JSON.stringify(b))

func stable() -> Dictionary:
	return {"zeny":Save.zeny(),"materials":Save.materials().duplicate(true),"legacy":Save.setting(LEGACY,[]),"party":Save.setting(ROSTER,[]),"sentinel":Save.setting("svv_w46_legacy_qa_sentinel",""),"builds":Save.tower_builds().duplicate(true)}

func native_world() -> World:
	var w: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(w)
	await wait(0.8)
	w.menus.auto_pick = true
	return w

func start(w: World) -> void:
	w.enter_town("mage")
	await wait(0.5)
	w.menus.auto_pick = true
	w.coop_classes.assign(JOBS)
	w.training = false
	w.festival_mode = false
	w.set_stage("prontera")
	w.start_run("mage")

func ready(w: World) -> bool:
	var until: int = Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<until:
		if w.running and is_instance_valid(w.player) and w.heroes.size()==4 and not get_tree().paused:
			return true
		await get_tree().process_frame
	return false

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(Save._name=="profile_offline_test" and args.has("--offline-test") and args.has("--wave46-release-smoke") and OS.get_environment("SVV_W46_RELEASE_SMOKE")=="1" and str(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))=="VotriValley/MidgardSVVMVPPreview","isolated_old_namespace"):
		finish()
		return
	if args.has("--seed-legacy"):
		if not check(not RunSave.exists() and Save.setting(BONDS,{}).is_empty() and not FileAccess.file_exists(PATH),"fresh_old_profile"):
			finish()
			return
		Save.set_setting("privacy_seen",true)
		Save.set_setting("onboarded",true)
		Save.set_setting(LEGACY,JOBS)
		Save.set_setting(ROSTER,JOBS)
		Save.set_setting("svv_w46_legacy_qa_sentinel","preserve-this-existing-field")
		Save.data["zeny"]=12345
		Save.materials()["oridecon"]=7
		Save._dirty=true
		Save.flush()
		var w := await native_world()
		await start(w)
		if not check(await ready(w),"old_native_party_ready"):
			finish()
			return
		w.autopilot=false
		if not check(RunSave.save(w),"old_native_run_saved"):
			finish()
			return
		# Capture the old game's real suspended run without calling
		# load_profile() on its live World. The next process must independently
		# reopen both files under the identical Web storage namespace.
		# Do not bypass a missing/invalid snapshot or a failed disk flush.
		var baseline: Dictionary=stable()
		Save.flush()
		var disk: Dictionary=RunSave.info()
		var roster: Variant=disk.get("offline_party",[])
		var actual_jobs: Array=[]
		if roster is Array:
			for row in roster:
				if row is Dictionary:
					actual_jobs.append(str(row.get("class","")))
		check(not Save._dirty,"old_profile_flush_clean")
		check(RunSave.exists() and not disk.is_empty(),"old_native_snapshot_readable")
		check(actual_jobs==JOBS,"old_snapshot_exact_party")
		check(not disk.has("svv_w45_schedule") and not disk.has("svv_w46_party_bond"),"old_snapshot_has_no_friend_extension")
		check(same(baseline,stable()),"old_profile_stable_after_flush")
		if errors != 0:
			print("W46_LEGACY_SAVE_QA DIAGNOSTIC ",JSON.stringify({"dirty":Save._dirty,"exists":RunSave.exists(),"snapshot_empty":disk.is_empty(),"roster_count":actual_jobs.size(),"roster_matches":actual_jobs==JOBS,"schedule_present":disk.has("svv_w45_schedule"),"bond_present":disk.has("svv_w46_party_bond")}))
			finish()
			return
		var f := FileAccess.open(PATH,FileAccess.WRITE)
		if f==null:
			finish()
			return
		f.store_string(JSON.stringify({"profile":baseline,"snapshot":disk}))
		f.close()
		print("W46_LEGACY_SAVE_QA SEED_PASS")
		finish()
		return
	var expected: Variant=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not check(expected is Dictionary and expected.has("profile") and expected.has("snapshot"),"seed_witness_exists"):
		finish()
		return
	if not check(same(stable(),expected.profile) and Save.setting(BONDS,{}).is_empty(),"legacy_profile_reloaded"):
		finish()
		return
	if not check(RunSave.exists() and same(RunSave.info(),expected.snapshot),"legacy_run_snapshot_reloaded"):
		finish()
		return
	var modern_upgrade := args.has("--wave49-legacy-upgrade")
	if not modern_upgrade:
		var gate: Script=load("res://addons/svv_offline/friend_playtest_scope.gd")
		if not check(gate!=null and gate.call("active")==true,"release_scope_active"):
			finish()
			return
	var old_bytes := FileAccess.get_file_as_bytes(RunSave.path()) if modern_upgrade else PackedByteArray()
	var w := await native_world()
	if not check(RunSave.resume(w),"legacy_native_resume"):
		finish()
		return
	w.menus.close()
	get_tree().paused=false
	w.autopilot=false
	if not check(await ready(w),"legacy_resume_party_ready"):
		finish()
		return
	if modern_upgrade:
		check(w.player.class_id == "mage" and w.heroes.map(func(hero): return str(hero.class_id)) == ["mage", "acolyte", "swordsman", "archer"], "modern_upgrade_restored_legacy_party")
		check(same(stable(), expected.profile), "modern_upgrade_profile_preserved")
		check(RunSave.save(w), "modern_upgrade_snapshot_saved")
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(old_bytes)
		var legacy_path := RunSave.path() + ".legacy-" + digest.finish().hex_encode()
		check(not old_bytes.is_empty() and FileAccess.get_file_as_bytes(legacy_path) == old_bytes, "plaintext_snapshot_archived_byte_for_byte")
		check(FileAccess.get_file_as_bytes(RunSave.path()).slice(0, 4) == PackedByteArray([71, 68, 69, 67]), "modern_snapshot_encrypted")
		finish()
		return
	await wait(0.5)
	var party: Node=w.get_node_or_null("SVVW46Party")
	var scheduler: Node=w.get_node_or_null("SVVW45Runtime")
	if not check(is_instance_valid(party) and party.get("status")=="skipped" and is_instance_valid(scheduler) and scheduler.get("status")=="skipped" and Save.setting(BONDS,{}).is_empty(),"legacy_resume_no_new_awards"):
		finish()
		return
	check(Save.setting(LEGACY,[])==JOBS and Save.setting(ROSTER,[])==JOBS,"legacy_friends_and_party_preserved")
	w.call("_end_run",false)
	await wait(0.5)
	w.enter_town("mage")
	await wait(0.5)
	w.menus.show_friends()
	await wait(0.3)
	SVVAssistant._select_friend("acolyte")
	await wait(0.2)
	# The actual journal format is "2/10 tim", not "2 tim". Verify
	# both the selected native UI row and its exact rendered progress.
	# The legacy relationship is a read-only migration at this point.
	var row: Dictionary=SVVAssistant._journal_selected()
	var bond: Dictionary=row.get("bond",{})
	var correct_model: bool=row.get("job","")=="acolyte" and row.get("recruited",false)==true and int(row.get("hearts",-1))==2 and int(bond.get("points",-1))==20 and row.get("action","")=="party" and row.get("action_label","")=="Rời tổ đội"
	var hearts: HBoxContainer = SVVAssistant.friend_heart_strip
	var correct_icons: bool = is_instance_valid(hearts) and hearts.is_visible_in_tree() and hearts.get_child_count() == 10
	if correct_icons:
		for index in range(10):
			var icon := hearts.get_child(index) as TextureRect
			correct_icons = correct_icons and is_instance_valid(icon) and icon.texture == SVVUIAccess.friend_heart_texture(index < 2)
	var detail: String = SVVAssistant.friend_details.get_parsed_text()
	var correct_display: bool = SVVAssistant.panel.visible and correct_icons and detail.contains("2/10 tim") and detail.contains("20/100 điểm tình bạn") and SVVAssistant.friend_action.text == "Rời tổ đội"
	check(correct_model,"legacy_journal_two_hearts_model")
	check(correct_model and correct_display,"legacy_journal_two_hearts")
	check(Save.setting(BONDS,{}).is_empty(),"legacy_journal_readonly_migration")
	if not correct_model or not correct_display:
		print("W46_LEGACY_SAVE_QA JOURNAL_DIAGNOSTIC ",JSON.stringify({"panel_visible":SVVAssistant.panel.visible,"selected_mira":row.get("job","")=="acolyte","recruited":row.get("recruited",false),"hearts":row.get("hearts",-1),"points":bond.get("points",-1),"correct_display":correct_display}))
	var before:=stable()
	w.menus.close()
	await start(w)
	if not check(await ready(w),"legacy_new_native_run_ready"):
		finish()
		return
	var until: int=Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<until:
		party=w.get_node_or_null("SVVW46Party")
		scheduler=w.get_node_or_null("SVVW45Runtime")
		if is_instance_valid(party) and party.get("status")=="new" and is_instance_valid(scheduler) and scheduler.get("status")=="new":
			break
		await get_tree().process_frame
	var data: Dictionary=Save.setting(BONDS,{})
	var rows: Dictionary=data.get("friends",{})
	var valid: bool=rows.size()>=3
	for job in JOBS:
		valid=valid and rows.get(job,{}).get("status")=="friend" and int(rows.get(job,{}).get("points",0))==20
	check(valid and is_instance_valid(party) and party.get("status")=="new" and is_instance_valid(scheduler) and scheduler.get("status")=="new","legacy_new_run_migrates")
	check(same(before,stable()),"legacy_unrelated_settings_preserved")
	Save.flush()
	Save.load_profile()
	check(same(data,Save.setting(BONDS,{})) and same(before,stable()),"legacy_migration_disk")
	finish()
