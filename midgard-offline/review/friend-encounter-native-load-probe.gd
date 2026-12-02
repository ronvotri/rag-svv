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
	print("W45_LOAD_PROBE COMPLETE errors=", errors)
	get_tree().quit(0 if errors == 0 else 1)
