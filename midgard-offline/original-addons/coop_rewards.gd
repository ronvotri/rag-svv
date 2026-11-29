extends RefCounted
## Authored local rewards. The caller must attest an actual native battle result;
## this is not a service endpoint, RPC handler or anti-cheat system.
const KEY := "svv_coop_rewards_v1"
const SCHEMA := 1
const DAY_SECONDS := 86400
const DAILY_PAID_RUNS := 5
const MAX_BALANCE := 2147483647
const BOSSES := ["baphomet", "osiris", "eddga", "mistress", "maya", "dark_lord"]
const ACTIVITIES := ["festival", "world_boss"]


static func utc_day(unix_time: int = -1) -> int:
	return int((int(Time.get_unix_time_from_system()) if unix_time < 0 else unix_time) / DAY_SECONDS)


static func new_token(unix_time: int = -1) -> String:
	return "%08x" % utc_day(unix_time) + Crypto.new().generate_random_bytes(12).hex_encode()


static func _whole(value: Variant, low: int = 0, high: int = MAX_BALANCE) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high and float(value) == floorf(float(value))


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _token_day(token: String) -> int:
	if token.length() != 32 or token != token.to_lower() or not token.is_valid_hex_number():
		return -1
	return token.substr(0, 8).hex_to_int()


static func _reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _valid_result(activity: String, result: Dictionary) -> bool:
	if result.get("cancelled", false) != false:
		return false
	if not _whole(result.get("humans"), 1, 4) or not _whole(result.get("bots"), 0, 3):
		return false
	if int(result.humans) + int(result.bots) > 4:
		return false
	if activity == "festival":
		return result.get("completed") is bool and result.completed \
			and _number(result.get("seconds")) and float(result.seconds) >= 60.0 \
			and _whole(result.get("checks"), 1, 1000000) \
			and _number(result.get("damage")) and float(result.damage) > 0.0
	if activity == "world_boss":
		return result.get("victory") is bool and result.victory \
			and result.get("native_death") is bool and result.native_death \
			and BOSSES.has(result.get("boss_id")) \
			and _number(result.get("boss_hp")) and float(result.boss_hp) <= 0.0 \
			and result.get("player_alive") is bool and result.player_alive
	return false


static func _valid_ledger(ledger: Dictionary, day: int) -> bool:
	if ledger.is_empty():
		return true
	if ledger.get("schema") != SCHEMA or not _whole(ledger.get("latest_day"), 0, 0x7fffffff):
		return false
	if int(ledger.latest_day) > day or not ledger.get("days") is Dictionary or ledger.days.size() > 2:
		return false
	var seen: Dictionary = {}
	for date in ledger.days:
		if not date is String or not date.is_valid_int() or str(int(date)) != date:
			return false
		var bucket: Variant = ledger.days[date]
		if not bucket is Dictionary or bucket.size() > 2 or int(date) > int(ledger.latest_day):
			return false
		for activity in bucket:
			var row: Variant = bucket[activity]
			if not ACTIVITIES.has(activity) or not row is Dictionary or not _whole(row.get("count"), 0, DAILY_PAID_RUNS):
				return false
			if not row.get("tokens") is Array or row.tokens.size() != int(row.count):
				return false
			for token in row.tokens:
				if not token is String or _token_day(token) != int(date) or seen.has(token):
					return false
				seen[token] = true
	return true


static func reward_for(activity: String, first: bool) -> Dictionary:
	if not ACTIVITIES.has(activity):
		return {}
	var zeny: int = (15000 if activity == "festival" else 30000) if first else (1500 if activity == "festival" else 3000)
	var ores: int = (3 if activity == "festival" else 6) if first else 1
	var materials: Dictionary = {"oridecon": ores, "elunium": ores}
	if first and activity == "world_boss":
		materials["enriched_oridecon"] = 1
		materials["enriched_elunium"] = 1
	return {"zeny": zeny, "materials": materials, "kind": "first_daily" if first else "repeat"}


# Pure transaction planning. No profile or result dictionary supplied by the
# caller is mutated. The complete next profile includes its receipt atomically.
static func plan(profile: Dictionary, activity: String, token: String, result: Dictionary, day: int) -> Dictionary:
	if not ACTIVITIES.has(activity) or day < 0 or day > 0x7fffffff:
		return _reject("invalid_activity_or_day")
	var issued_day: int = _token_day(token)
	if issued_day < 0 or issued_day < day - 1 or issued_day > day:
		return _reject("expired_or_invalid_token")
	if not _valid_result(activity, result):
		return _reject("incomplete_native_result")
	if not profile.get("settings") is Dictionary or not _whole(profile.get("zeny")):
		return _reject("invalid_profile")
	var raw: Variant = profile.settings.get(KEY, {})
	if not raw is Dictionary or not _valid_ledger(raw, day):
		return _reject("invalid_ledger_or_clock_back")
	var ledger: Dictionary = raw.duplicate(true) if not raw.is_empty() else {"schema": SCHEMA, "latest_day": day, "days": {}}
	for bucket in ledger.days.values():
		for row in bucket.values():
			if row.tokens.has(token):
				return _reject("already_settled")
	# Keep at most current + previous UTC day. Older invitations cannot settle.
	for date in ledger.days.keys():
		if int(date) < day - 1:
			ledger.days.erase(date)
	ledger.latest_day = day
	var date: String = str(issued_day)
	var bucket: Dictionary = ledger.days.get(date, {})
	var row: Dictionary = bucket.get(activity, {"count": 0, "tokens": []})
	if int(row.count) >= DAILY_PAID_RUNS:
		return _reject("daily_cap")
	var reward: Dictionary = reward_for(activity, int(row.count) == 0)
	var materials: Variant = profile.get("materials", {})
	var stats: Variant = profile.get("stats", {})
	if not materials is Dictionary or not stats is Dictionary or not _whole(stats.get("zeny_earned", 0)):
		return _reject("invalid_inventory_or_stats")
	if int(profile.zeny) > MAX_BALANCE - int(reward.zeny) or int(stats.get("zeny_earned", 0)) > MAX_BALANCE - int(reward.zeny):
		return _reject("balance_limit")
	for material in reward.materials:
		if not _whole(materials.get(material, 0)) or int(materials.get(material, 0)) > MAX_BALANCE - int(reward.materials[material]):
			return _reject("material_limit")
	var next_profile: Dictionary = profile.duplicate(true)
	next_profile.zeny = int(profile.zeny) + int(reward.zeny)
	next_profile["materials"] = materials.duplicate(true)
	next_profile["stats"] = stats.duplicate(true)
	next_profile.stats["zeny_earned"] = int(stats.get("zeny_earned", 0)) + int(reward.zeny)
	for material in reward.materials:
		next_profile.materials[material] = int(materials.get(material, 0)) + int(reward.materials[material])
	row.count = int(row.count) + 1
	row.tokens.append(token)
	bucket[activity] = row
	ledger.days[date] = bucket
	next_profile.settings[KEY] = ledger
	return {"ok": true, "profile": next_profile, "reward": reward, "activity": activity, "token": token, "day": issued_day}


# Run only from the local native-result adapter (Host authority or a validated
# Host result for this player). Never expose this function directly as RPC.
# Save.flush already implements encrypted temp-file + backup + rename; include
# wallet, inventory, statistics and receipt in that single existing operation.
static func settle(save: Node, activity: String, token: String, result: Dictionary, unix_time: int = -1) -> Dictionary:
	if not is_instance_valid(save) or save.get("_name") not in ["profile_offline", "profile_offline_test"]:
		return _reject("wrong_profile")
	var importer: Node = save.get_node_or_null("/root/SVVSaveManager")
	if is_instance_valid(importer) and importer.get("import_in_progress") == true:
		return _reject("import_in_progress")
	save.call("flush")
	if save.get("_dirty") == true or not save.get("data") is Dictionary:
		return _reject("save_not_ready")
	var previous: Dictionary = save.get("data").duplicate(true)
	var transaction: Dictionary = plan(previous, activity, token, result, utc_day(unix_time))
	if not transaction.get("ok", false):
		return transaction
	save.set("data", transaction.profile)
	save.set("_dirty", true)
	save.call("flush")
	if save.get("_dirty") == true:
		# Retry may save the rolled-back profile, never only one half of a reward.
		save.set("data", previous)
		return _reject("save_failed")
	if save.has_signal("changed"):
		save.emit_signal("changed")
	transaction.erase("profile")
	return transaction
