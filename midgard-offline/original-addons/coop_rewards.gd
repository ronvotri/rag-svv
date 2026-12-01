extends RefCounted
## Authored local rewards. The caller must attest an actual native battle result;
## this is not a service endpoint, RPC handler or anti-cheat system.
const KEY := "svv_coop_rewards_v1"
const SCHEMA := 2
const DAY_SECONDS := 86400
const DAILY_PAID_RUNS := 5
const MAX_BALANCE := 2147483647
const EMP_POINTS_KEY := "svv_emp_points_v1"
# Only existing native material IDs. Exchange prices are provisional.
const EMP_SHOP := {
	"oridecon": {"cost": 20, "amount": 3, "name": "Oridecon"},
	"elunium": {"cost": 20, "amount": 3, "name": "Elunium"},
	"enriched_oridecon": {"cost": 60, "amount": 1, "name": "Enriched Oridecon"},
	"enriched_elunium": {"cost": 60, "amount": 1, "name": "Enriched Elunium"},
}
const BOSSES := ["baphomet", "osiris", "eddga", "mistress", "maya", "dark_lord"]
const ACTIVITIES := ["festival", "world_boss"]


static func utc_day(unix_time: int = -1) -> int:
	return int((int(Time.get_unix_time_from_system()) if unix_time < 0 else unix_time) / DAY_SECONDS)


static func day_for(activity: String, unix_time: int = -1) -> int:
	var now: int = int(Time.get_unix_time_from_system()) if unix_time < 0 else unix_time
	# Emp admission and rewards reset together at midnight Vietnam time.
	# The World Boss reward calendar remains UTC, as in existing releases.
	return int((now + (7 * 3600 if activity == "festival" else 0)) / DAY_SECONDS)


static func new_token(unix_time: int = -1, activity: String = "") -> String:
	return "%08x" % day_for(activity, unix_time) + Crypto.new().generate_random_bytes(12).hex_encode()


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


static func _valid_ledger(ledger: Dictionary, day: int, selected_activity: String = "") -> bool:
	if ledger.is_empty():
		return true
	# Native encrypted Save uses JSON: numeric schema values reload as float.
	# Array membership is type-strict in Godot, unlike numeric == comparison.
	if not _whole(ledger.get("schema"), 1, SCHEMA) or int(ledger.schema) not in [1, SCHEMA] or not _whole(ledger.get("latest_day"), 0, 0x7fffffff):
		return false
	var legacy: bool = int(ledger.schema) == 1
	var raw_latest: Variant = {"festival": int(ledger.latest_day), "world_boss": int(ledger.latest_day)} if legacy else ledger.get("latest_days", {})
	if not raw_latest is Dictionary:
		return false
	var latest: Dictionary = raw_latest
	if latest.size() != 2 or not ACTIVITIES.all(func(key): return _whole(latest.get(key), 0, 0x7fffffff)):
		return false
	if int(ledger.latest_day) != maxi(int(latest.festival), int(latest.world_boss)):
		return false
	if (int(ledger.latest_day) > day if selected_activity.is_empty() else int(latest.get(selected_activity, 0)) > day):
		return false
	if not ledger.get("days") is Dictionary or ledger.days.size() > (2 if legacy else 4):
		return false
	var seen: Dictionary = {}
	for date in ledger.days:
		if not date is String or not date.is_valid_int() or str(int(date)) != date or int(date) < 0:
			return false
		var bucket: Variant = ledger.days[date]
		if not bucket is Dictionary or bucket.size() > 2:
			return false
		for activity in bucket:
			var row: Variant = bucket[activity]
			if not ACTIVITIES.has(activity) or int(date) > int(latest.get(activity, -1)) or not row is Dictionary or not _whole(row.get("count"), 0, DAILY_PAID_RUNS):
				return false
			if not row.get("tokens") is Array or row.tokens.size() != int(row.count):
				return false
			for token in row.tokens:
				if not token is String or _token_day(token) != int(date) or seen.has(token):
					return false
				seen[token] = true
	return true


static func emp_points(profile: Dictionary) -> int:
	var settings: Variant = profile.get("settings")
	if not settings is Dictionary:
		return -1
	var points: Variant = settings.get(EMP_POINTS_KEY, 0)
	return int(points) if _whole(points) else -1


static func remaining_payouts(profile: Dictionary, activity: String, day: int) -> int:
	var settings: Variant = profile.get("settings")
	if not ACTIVITIES.has(activity) or not settings is Dictionary:
		return 0
	var ledger: Variant = settings.get(KEY, {})
	if not ledger is Dictionary or not _valid_ledger(ledger, day, activity):
		return 0
	if ledger.is_empty():
		return DAILY_PAID_RUNS
	var bucket: Dictionary = ledger.days.get(str(day), {})
	var row: Dictionary = bucket.get(activity, {})
	return maxi(0, DAILY_PAID_RUNS - int(row.get("count", 0)))


# The same battle token and boss always produce the same auto-open chest.
# Retrying a failed save or receiving a duplicate result cannot reroll it.
static func chest_tier(token: String, id: String) -> String:
	var roll: int = (token + ":" + id).sha256_text().substr(0, 8).hex_to_int() % 100
	return "mvp" if roll < 5 else ("refined" if roll < 30 else "ore")


static func reward_for(activity: String, first: bool, result: Dictionary, token: String) -> Dictionary:
	if not ACTIVITIES.has(activity) or not _valid_result(activity, result):
		return {}
	var kind: String = "first_daily" if first else "repeat"
	if activity == "festival":
		var checks: int = clampi(int(result.checks), 1, 10)
		var zeny: int = 9000 + 2000 * mini(checks, 6) if first else 500 * checks
		var ores: int = mini(checks, 6) if first else clampi(ceili(float(checks) / 3.0), 1, 3)
		return {"zeny": zeny, "materials": {"oridecon": ores, "elunium": ores}, "emp_points": 10 * checks, "kind": kind}
	var ores: int = 6 if first else 3
	var materials: Dictionary = {"oridecon": ores, "elunium": ores, "enriched_oridecon": 1, "enriched_elunium": 1}
	var chest: String = chest_tier(token, str(result.boss_id))
	if chest == "ore":
		materials.oridecon += 2
		materials.elunium += 2
	elif chest == "refined":
		materials.enriched_oridecon += 1
		materials.enriched_elunium += 1
	else:
		materials.enriched_oridecon += 2
		materials.enriched_elunium += 2
	return {"zeny": 30000 if first else 15000, "materials": materials, "kind": kind, "chest": chest}


# Pure exchange planning: no item is granted until points and native material
# balance are validated and the entire updated profile is flushed.
static func plan_exchange(profile: Dictionary, item: String) -> Dictionary:
	if not EMP_SHOP.has(item):
		return _reject("unknown_item")
	var points: int = emp_points(profile)
	var offer: Dictionary = EMP_SHOP[item]
	var materials: Variant = profile.get("materials", {})
	if points < int(offer.cost) or not materials is Dictionary:
		return _reject("insufficient_points")
	if not _whole(materials.get(item, 0)) or int(materials.get(item, 0)) > MAX_BALANCE - int(offer.amount):
		return _reject("material_limit")
	var updated: Dictionary = profile.duplicate(true)
	updated.settings[EMP_POINTS_KEY] = points - int(offer.cost)
	updated["materials"] = materials.duplicate(true)
	updated.materials[item] = int(materials.get(item, 0)) + int(offer.amount)
	return {"ok": true, "profile": updated, "item": item, "amount": int(offer.amount), "cost": int(offer.cost), "points": points - int(offer.cost)}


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
	if not raw is Dictionary or not _valid_ledger(raw, day, activity):
		return _reject("invalid_ledger_or_clock_back")
	var ledger: Dictionary = raw.duplicate(true) if not raw.is_empty() else {"schema": SCHEMA, "latest_day": day, "latest_days": {"festival": 0, "world_boss": 0}, "days": {}}
	if int(ledger.schema) == 1:
		# Do not erase or move legacy claims: a token's old UTC start day has
		# no hour with which to reconstruct its Vietnam date. Old pending
		# tokens may still settle once under their original date.
		ledger["latest_days"] = {"festival": int(ledger.latest_day), "world_boss": int(ledger.latest_day)}
		ledger.schema = SCHEMA
	for bucket in ledger.days.values():
		for row in bucket.values():
			if row.tokens.has(token):
				return _reject("already_settled")
	# Retain two dates PER activity. Emp can already be tomorrow while a
	# previous-UTC-day boss token is still valid. Pruning entire date buckets
	# here would remove the boss receipt and allow a duplicate payout.
	for date in ledger.days.keys():
		if int(date) < day - 1:
			ledger.days[date].erase(activity)
		if ledger.days[date].is_empty():
			ledger.days.erase(date)
	ledger.latest_days[activity] = day
	ledger.latest_day = maxi(int(ledger.latest_days.festival), int(ledger.latest_days.world_boss))
	var date: String = str(issued_day)
	var bucket: Dictionary = ledger.days.get(date, {})
	var row: Dictionary = bucket.get(activity, {"count": 0, "tokens": []})
	if int(row.count) >= DAILY_PAID_RUNS:
		return _reject("daily_cap")
	var reward: Dictionary = reward_for(activity, int(row.count) == 0, result, token)
	if reward.is_empty():
		return _reject("incomplete_native_result")
	var points: int = emp_points(profile)
	var points_earned: int = int(reward.get("emp_points", 0))
	if points < 0 or points > MAX_BALANCE - points_earned:
		return _reject("points_limit")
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
	if points_earned > 0:
		next_profile.settings[EMP_POINTS_KEY] = points + points_earned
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
	var transaction: Dictionary = plan(previous, activity, token, result, day_for(activity, unix_time))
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


# Native encrypted Save transaction, same protections as reward settlement.
static func exchange(save: Node, item: String) -> Dictionary:
	if not is_instance_valid(save) or save.get("_name") not in ["profile_offline", "profile_offline_test"]:
		return _reject("wrong_profile")
	var importer: Node = save.get_node_or_null("/root/SVVSaveManager")
	if is_instance_valid(importer) and importer.get("import_in_progress") == true:
		return _reject("import_in_progress")
	save.call("flush")
	if save.get("_dirty") == true or not save.get("data") is Dictionary:
		return _reject("save_not_ready")
	var previous: Dictionary = save.get("data").duplicate(true)
	var transaction: Dictionary = plan_exchange(previous, item)
	if not transaction.get("ok", false):
		return transaction
	save.set("data", transaction.profile)
	save.set("_dirty", true)
	save.call("flush")
	if save.get("_dirty") == true:
		save.set("data", previous)
		return _reject("save_failed")
	if save.has_signal("changed"):
		save.emit_signal("changed")
	transaction.erase("profile")
	return transaction
