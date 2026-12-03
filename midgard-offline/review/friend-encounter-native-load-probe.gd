extends Node
## Independent loader: no World typing and no preloads. Explicitly detect
## an unloadable authored QA or native lifecycle resource before combat.
func _ready() -> void:
	_probe.call_deferred()

func _probe() -> void:
	print("W45_LOAD_PROBE BOOT")
	var errors := 0
	var paths: Array[String] = [
		"res://scripts/core/main.gd",
		"res://scripts/core/run_save.gd",
		"res://scripts/ui/world_select.gd",
		"res://addons/svv_offline/friend_encounter_scheduler.gd",
		"res://addons/svv_offline/friend_encounter_native.gd",
		"res://addons/svv_offline/friend_elowen_native.gd",
		"res://addons/svv_offline/friend_encounter_runtime.gd",
		"res://addons/svv_offline/friend_eira_quest.gd",
		"res://addons/svv_offline/friend_eira_native.gd",
		"res://addons/svv_offline/friend_lumi_quest.gd",
		"res://addons/svv_offline/friend_lumi_pet_native.gd",
		"res://addons/svv_offline/friend_lumi_native.gd",
		"res://addons/svv_offline/friend_nao_quest.gd",
		"res://addons/svv_offline/friend_nao_escort_tracker.gd",
		"res://addons/svv_offline/friend_nao_native.gd",
		"res://addons/svv_offline/friend_quest_guard.gd",
		"res://addons/svv_offline/friend_mino_quest.gd",
		"res://addons/svv_offline/friend_mino_native.gd",
		"res://addons/svv_offline/friend_riku_quest.gd",
		"res://addons/svv_offline/friend_riku_native.gd",
		"res://addons/svv_offline/friend_cole_quest.gd",
		"res://addons/svv_offline/friend_cole_clock.gd",
		"res://addons/svv_offline/friend_cole_native.gd",
		"res://addons/svv_offline/friend_haneul_quest.gd",
		"res://addons/svv_offline/friend_haneul_reaction.gd",
		"res://addons/svv_offline/friend_haneul_native.gd",
		"res://addons/svv_offline/friend_kira_quest.gd",
		"res://addons/svv_offline/friend_kira_intel_tracker.gd",
		"res://addons/svv_offline/friend_kira_native.gd",
		"res://addons/svv_offline/qa/friend_kira_native_probe.gd",
		"res://addons/svv_offline/qa/friend_haneul_native_probe.gd",
		"res://addons/svv_offline/qa/friend_cole_native_probe.gd",
		"res://addons/svv_offline/qa/friend_riku_native_probe.gd",
		"res://addons/svv_offline/qa/friend_mino_native_probe.gd",
		"res://addons/svv_offline/friend_alden_quest.gd",
		"res://addons/svv_offline/friend_alden_defense_tracker.gd",
		"res://addons/svv_offline/friend_alden_native.gd",
		"res://addons/svv_offline/qa/friend_alden_native_probe.gd",
		"res://addons/svv_offline/qa/friend_nao_native_probe.gd",
		"res://addons/svv_offline/qa/friend_lumi_pet_probe.gd",
		"res://addons/svv_offline/qa/friend_encounter_native_qa.gd",
	]
	for path in paths:
		print("W45_LOAD_PROBE CHECK ", path)
		var resource := load(path) as Script
		var ok: bool = resource != null and resource.can_instantiate()
		print("W45_LOAD_PROBE ", "PASS " if ok else "FAIL ", path)
		if not ok:
			errors += 1
	if errors == 0:
		_native_contract_report()
	print("W45_LOAD_PROBE COMPLETE errors=", errors)
	get_tree().quit(0 if errors == 0 else 1)


func _native_contract_report() -> void:
	var sn: Dictionary = GameData.CLASSES.get("super_novice", {})
	var body: String = str(sn.get("body", ""))
	var rows: Dictionary = {}
	for sid in ["prontera", "orc", "pyramid", "mjolnir", "turtle", "niflheim"]:
		var st: Dictionary = GameData.STAGES.get(sid, {})
		var raw: Variant = st.get("spawns", [])
		var serialized: String = JSON.stringify(raw)
		var found: Dictionary = {}
		for id in GameData.MONSTERS:
			if serialized.contains('"' + str(id) + '"'):
				var mob: Dictionary = GameData.MONSTERS[id]
				found[id] = {"hp":mob.get("hp", mob.get("max_hp",0)), "boss":mob.get("boss",""), "mvp":mob.get("mvp",false)}
		rows[sid] = {"map":st.get("map",""),"unlock":st.get("unlock",""),"spawn_type":typeof(raw),"spawn_monsters":found,"boss":st.get("boss","")}
	print("W45_LOAD_PROBE CLASS_CONTRACT ", JSON.stringify({"native_job":"super_novice","body":body,"body_sprite":not body.is_empty() and RoAssets.has_sprite(body),"female_sprite":not body.is_empty() and RoAssets.has_sprite(body+"_f"),"weapon":sn.get("weapon",""),"maps":rows}))
	var remaining: Dictionary = {}
	for job in ["gunslinger","taekwon","ninja"]:
		var def: Dictionary = GameData.CLASSES.get(job,{})
		var native_body: String = str(def.get("body",""))
		var weapon: String = str(def.get("weapon",""))
		var look: Dictionary = SVVCompanionTown._resolved_look(job)
		var sprite_id: String = SVVCompanionTown._first_original_sprite(job)
		remaining[job] = {"class_present":GameData.CLASSES.has(job),"body":native_body,"body_sprite":not native_body.is_empty() and RoAssets.has_sprite(native_body),"female_sprite":not native_body.is_empty() and RoAssets.has_sprite(native_body+"_f"),"weapon":weapon,"weapon_sprite":not weapon.is_empty() and RoAssets.has_sprite(weapon),"head":look.get("head_key",""),"selected_sprite":sprite_id}
	print("W45_LOAD_PROBE REMAINING_ART ",JSON.stringify(remaining))
