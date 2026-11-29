extends Node
## Cross-version native encrypted Save probe. The runner supplies a unique,
## isolated APPDATA/XDG root. Never run this scene on a player's profile.
var failures: Array[String] = []
var report: Dictionary = {"schema": 1, "checks": []}


func _ready() -> void:
	_run.call_deferred()


func _argument(name: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="):
			return arg.substr(name.length() + 1)
	return ""


func _check(ok: bool, label: String) -> void:
	print("SAVE_UPGRADE_QA ", "PASS " if ok else "FAIL ", label)
	report.checks.append({"label": label, "ok": ok})
	if not ok:
		failures.append(label)


func _write_json(path: String, value: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(value, "\t"))
	file.close()
	return true


func _snapshot() -> Dictionary:
	var values: Dictionary = {}
	for key in ["version", "zeny", "coins", "materials", "classes", "looks", "unlocked", "settings", "stats", "records", "storage", "pets", "pet", "cards", "card_slots", "upgrades", "rebirths", "pacts"]:
		values[key] = Save.data.get(key)
	return JSON.parse_string(JSON.stringify(values)) as Dictionary


func _finish() -> void:
	report["ok"] = failures.is_empty()
	report["failures"] = failures
	report["profile_name"] = Save._name
	report["profile_path"] = ProjectSettings.globalize_path(Save.PATH)
	report["namespace"] = ProjectSettings.get_setting("application/config/custom_user_dir_name", "")
	var saved: bool = _write_json(_argument("--save-upgrade-report"), report)
	print("SAVE_UPGRADE_QA COMPLETE errors=", failures.size(), " report=", saved)
	get_tree().quit(0 if failures.is_empty() and saved else 1)


func _run() -> void:
	var stage: String = _argument("--save-upgrade-stage")
	var sandbox: String = OS.get_environment("SVV_SAVE_UPGRADE_QA_ROOT").replace("\\", "/").trim_suffix("/")
	var user_dir: String = OS.get_user_data_dir().replace("\\", "/")
	var isolated: bool = sandbox.length() > 20 and user_dir.begins_with(sandbox + "/") and OS.get_cmdline_user_args().has("--offline-test")
	_check(isolated, "isolated_user_directory")
	_check(Save._name == "profile_offline_test" and Save.PATH == "user://profile_offline_test.json", "existing_test_profile_name_and_path")
	if not isolated or Save._name != "profile_offline_test":
		_finish()
		return
	report["stage"] = stage
	var expected_path: String = _argument("--save-upgrade-expected")
	if stage == "write":
		# Native first-run migration/settings may already flush a default file;
		# the runner proves no profile existed before launch in its fresh root.
		_check(Save.zeny() == 0 and Save.coins() == 0 and Save.setting("svv_save_upgrade_canary", "") == "", "fresh_default_profile_before_fixture")
		if Save.zeny() != 0 or Save.coins() != 0 or Save.setting("svv_save_upgrade_canary", "") != "":
			_finish()
			return
		# Legitimate native setters, with no reset_profile or raw data replacement.
		Save.add_zeny(2345678)
		Save.add_coins(321)
		Save.add_material("oridecon", 23)
		Save.add_material("elunium", 34)
		Save.add_material("enriched_oridecon", 2)
		Save.add_material("star_crumb", 7)
		Save.add_class_xp("swordsman", 20000)
		Save.add_class_xp("mage", 12345)
		var appearance: Dictionary = GameData.DEFAULT_LOOK.duplicate(true)
		appearance["name"] = "SVV Upgrade QA"
		appearance["gender"] = "f"
		appearance["hair"] = 3
		appearance["hair_color"] = 2
		Save.set_look("swordsman", appearance)
		var unlocked: String = ""
		for cid in GameData.CLASSES:
			if GameData.CLASSES[cid].has("unlock_cost") and not Save.class_unlocked(cid):
				if Save.unlock_class(cid):
					unlocked = str(cid)
					break
		_check(not unlocked.is_empty(), "native_paid_class_unlock_fixture")
		Save.add_kills(4321)
		Save.add_boss_kill()
		Save.record("swordsman", 624.0, true)
		Save.record("mage", 318.0, false)
		Save.set_setting("svv_offline_friends", ["archer", "acolyte", "mage"])
		Save.set_setting("svv_offline_party", ["acolyte", "archer"])
		Save.set_setting("svv_friend_quests", {"archer": {"started": true, "kills_at_start": 5, "runs_at_start": 0}, "acolyte": {"started": true, "kills_at_start": 100, "runs_at_start": 1}})
		Save.set_setting("music", 0.37)
		Save.set_setting("sfx", 0.61)
		Save.set_setting("svv_native_festival_records", {"swordsman+ai:acolyte,archer": {"damage": 123456.0, "checks": 8, "class": "swordsman", "party": ["acolyte", "archer"]}})
		Save.set_setting("svv_save_upgrade_canary", "0211-native-encrypted-fixture-v1")
		Save.flush()
		_check(not Save._dirty and FileAccess.file_exists(Save.PATH), "native_encrypted_flush_completed")
		var binary: PackedByteArray = FileAccess.get_file_as_bytes(Save.PATH)
		_check(binary.size() > 32 and binary.slice(0, 4).get_string_from_ascii() == "GDEC", "encrypted_profile_magic")
		var snapshot: Dictionary = _snapshot()
		_check(_write_json(expected_path, {"snapshot": snapshot, "unlocked_class": unlocked}), "fixture_expectation_written")
		var decoded: Dictionary = Save._read(Save.PATH)
		_check(decoded.get("settings", {}).get("svv_save_upgrade_canary") == "0211-native-encrypted-fixture-v1", "native_read_decrypts_written_profile")
		report["fixture"] = snapshot
	elif stage == "read":
		_check(FileAccess.file_exists(Save.PATH), "same_encrypted_profile_exists_before_0213_read")
		var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(expected_path))
		if not expected is Dictionary or not expected.get("snapshot") is Dictionary:
			_check(false, "read_expectation_available")
			_finish()
			return
		# Save._ready has loaded/decrypted the old profile before this deferred call.
		var current: Dictionary = _snapshot()
		for key in expected.snapshot:
			_check(current.get(key) == expected.snapshot[key], "retained_" + str(key))
		_check(Save.setting("svv_save_upgrade_canary", "") == "0211-native-encrypted-fixture-v1", "loaded_existing_profile_not_defaults")
		_check(Save.class_unlocked(str(expected.unlocked_class)), "native_unlock_lookup_retained")
		_check(Save.char_name("swordsman") == "SVV Upgrade QA", "native_character_name_lookup_retained")
		_check(Save.setting("svv_offline_party", []) == ["acolyte", "archer"] and Save.setting("svv_offline_friends", []) == ["archer", "acolyte", "mage"], "native_setting_party_and_friends_retained")
		Save.flush()
		_check(not Save._dirty, "0213_native_flush_completed")
		Save.load_profile()
		_check(_snapshot() == current, "0213_flush_then_reload_preserves_fixture")
		report["fixture"] = current
	else:
		_check(false, "known_stage")
	_finish()
