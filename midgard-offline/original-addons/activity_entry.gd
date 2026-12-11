extends RefCounted
## Local admission ledger. One host ticket per activity; no reward mutation.
const KEY := "svv_activity_entry_v1"
const EMP_DAILY_LIMIT := 3
const MAX_BRANCHES := 9999

static func today(unix_time: int = -1) -> int:
	# Vietnam time midnight, independent of OS timezone settings.
	var now: int = int(Time.get_unix_time_from_system()) if unix_time < 0 else unix_time
	return int((now + 7 * 3600) / 86400)

static func _whole(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= minimum and float(value) <= maximum

static func state(profile: Dictionary, day: int) -> Dictionary:
	if day < 0 or day > 0x7fffffff:
		return {}
	var settings: Variant = profile.get("settings")
	if not settings is Dictionary:
		return {}
	var raw: Variant = settings.get(KEY, {})
	if not raw is Dictionary:
		return {}
	if raw.is_empty():
		return {"day": day, "emp": 0, "branches": 0, "last_token": ""}
	if not _whole(raw.get("day"), 0, day) or not _whole(raw.get("emp"), 0, EMP_DAILY_LIMIT) or not _whole(raw.get("branches"), 0, MAX_BRANCHES) or not raw.get("last_token") is String:
		return {}
	var row: Dictionary = raw.duplicate(true)
	if int(row.day) < day:
		row.day = day
		row.emp = 0
	return row

static func remaining(profile: Dictionary, day: int) -> Dictionary:
	var row: Dictionary = state(profile, day)
	return {"emp": EMP_DAILY_LIMIT - int(row.emp), "branches": int(row.branches)} if not row.is_empty() else {"emp": 0, "branches": 0}

static func plan(profile: Dictionary, activity: String, token: String, day: int) -> Dictionary:
	var row: Dictionary = state(profile, day)
	if row.is_empty() or token.length() != 32 or not token.is_valid_hex_number() or token == str(row.last_token):
		return {}
	if activity == "festival":
		if int(row.emp) >= EMP_DAILY_LIMIT:
			return {}
		row.emp = int(row.emp) + 1
	elif activity == "world_boss":
		if int(row.branches) <= 0:
			return {}
		row.branches = int(row.branches) - 1
	else:
		return {}
	row.last_token = token
	var result: Dictionary = profile.duplicate(true)
	result.settings[KEY] = row
	return result

# The pickup adapter must call this only after one real native Bloody Branch
# collection. No periodic loot scan, boss-death proxy or arbitrary drop roll.
static func plan_pickup(profile: Dictionary, day: int, amount: Variant = 1) -> Dictionary:
	var row: Dictionary = state(profile, day)
	if row.is_empty() or int(row.branches) >= MAX_BRANCHES or not _whole(amount, 1, MAX_BRANCHES):
		return {}
	row.branches = mini(MAX_BRANCHES, int(row.branches) + int(amount))
	var result: Dictionary = profile.duplicate(true)
	result.settings[KEY] = row
	return result

static func commit(save: Node, activity: String, token: String, pickup: bool = false, pickup_amount: int = 1) -> bool:
	if not is_instance_valid(save) or save.get("_name") not in ["profile_offline", "profile_offline_test"]:
		return false
	var importer: Node = save.get_node_or_null("/root/SVVSaveManager")
	if is_instance_valid(importer) and importer.get("import_in_progress") == true:
		return false
	save.call("flush")
	if save.get("_dirty") == true or not save.get("data") is Dictionary:
		return false
	var previous: Dictionary = save.get("data").duplicate(true)
	var next: Dictionary = plan_pickup(previous, today(), pickup_amount) if pickup else plan(previous, activity, token, today())
	if next.is_empty():
		return false
	save.set("data", next)
	save.set("_dirty", true)
	save.call("flush")
	if save.get("_dirty") == true:
		save.set("data", previous)
		return false
	if save.has_signal("changed"):
		save.emit_signal("changed")
	return true
