extends SceneTree
## Standalone real-Godot rules + transaction contract probe. Uses a Save double,
## not an actual player profile; native encrypted Save persistence is separate QA.
const Rules = preload("res://addons/svv_offline/coop_rewards.gd")
var failures: Array[String] = []

class SaveDouble extends Node:
	signal changed
	var _name := "profile_offline_test"
	var _dirty := false
	var fail_flush := false
	var data: Dictionary = {"zeny": 0, "settings": {}, "stats": {"zeny_earned": 0}, "materials": {}}
	var stored: Dictionary = {}
	var flushes := 0
	func flush() -> void:
		flushes += 1
		if _dirty and not fail_flush:
			stored = data.duplicate(true)
			_dirty = false

class ImportDouble extends Node:
	var import_in_progress := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("COOP_REWARDS_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures.append(label)


func _token(day: int, nonce: int) -> String:
	return "%08x%024x" % [day, nonce]


func _profile() -> Dictionary:
	return {"zeny": 1234, "settings": {"music": 0.7}, "stats": {"zeny_earned": 50, "kills": 8}, "materials": {"other": 99}, "classes": {"mage": {"level": 19}}}


func _festival() -> Dictionary:
	return {"completed": true, "seconds": 60.0, "checks": 3, "damage": 9123.0, "humans": 1, "bots": 3}


func _boss() -> Dictionary:
	return {"victory": true, "native_death": true, "boss_id": "baphomet", "boss_hp": 0.0, "player_alive": true, "humans": 2, "bots": 2}


func _run() -> void:
	const DAY := 20000
	var profile: Dictionary = _profile()
	var before: Dictionary = profile.duplicate(true)
	var first: Dictionary = Rules.plan(profile, "festival", _token(DAY, 1), _festival(), DAY)
	_check(first.get("ok", false) and first.reward.zeny == 15000 and first.profile.materials.oridecon == 3 and Rules.emp_points(first.profile) == 30, "festival_first_payout")
	_check(profile == before, "pure_plan_preserves_input")
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(first.profile))
	_check(typeof(reloaded.settings[Rules.KEY].schema) == TYPE_FLOAT, "native_json_reloads_schema_as_float")
	_check(Rules.plan(reloaded, "festival", _token(DAY, 1), _festival(), DAY).get("reason") == "already_settled", "json_reload_preserves_duplicate_guard")
	_check(Rules.plan(reloaded, "festival", _token(DAY, 2), _festival(), DAY).get("ok", false), "json_reload_allows_next_earned_reward")
	for bad_schema in [1.5, 3, "2", true]:
		var corrupted: Dictionary = reloaded.duplicate(true)
		corrupted.settings[Rules.KEY].schema = bad_schema
		_check(not Rules.plan(corrupted, "festival", _token(DAY, 2), _festival(), DAY).get("ok", false), "invalid_json_schema_rejected_" + str(typeof(bad_schema)))
	var low: Dictionary = _festival()
	low.checks = 1
	var high: Dictionary = _festival()
	high.checks = 10
	var low_reward: Dictionary = Rules.plan(profile, "festival", _token(DAY, 100), low, DAY)
	var high_reward: Dictionary = Rules.plan(profile, "festival", _token(DAY, 101), high, DAY)
	_check(low_reward.reward.zeny == 11000 and low_reward.reward.emp_points == 10, "emp_one_objective_reward")
	_check(high_reward.reward.zeny == 21000 and high_reward.reward.emp_points == 100, "emp_high_score_reward")
	high.checks = 1000000
	_check(Rules.plan(profile, "festival", _token(DAY, 102), high, DAY).reward == high_reward.reward, "emp_score_bonus_bounded")
	_check(Rules.plan_exchange(profile, "oridecon").get("reason", "") == "insufficient_points", "shop_needs_earned_points")
	var bought: Dictionary = Rules.plan_exchange(first.profile, "oridecon")
	_check(bought.get("ok", false) and Rules.emp_points(bought.profile) == 10 and bought.profile.materials.oridecon == 6 and Rules.emp_points(first.profile) == 30, "shop_atomic_exchange_plan")
	_check(not Rules.plan_exchange(bought.profile, "oridecon").ok and not Rules.plan_exchange(first.profile, "fake_card").ok, "shop_no_overspend_or_invented_item")
	_check(Rules.remaining_payouts(first.profile, "festival", DAY) == 4, "remaining_payout_count")
	_check(first.profile.classes == before.classes and first.profile.settings.music == before.settings.music and first.profile.materials.other == 99 and first.profile.stats.kills == 8, "preserve_unrelated_progress")
	_check(first.profile.stats.zeny_earned == 15050, "native_earned_stat")
	_check(not Rules.plan(first.profile, "festival", _token(DAY, 1), _festival(), DAY).ok, "same_result_no_double_pay")
	_check(not Rules.plan(first.profile, "world_boss", _token(DAY, 1), _boss(), DAY).ok, "cross_activity_token_replay_rejected")
	var current: Dictionary = first.profile
	for i in range(2, 6):
		var repeat_result: Dictionary = Rules.plan(current, "festival", _token(DAY, i), _festival(), DAY)
		_check(repeat_result.get("ok", false) and repeat_result.reward.zeny == 1500, "festival_repeat_" + str(i))
		current = repeat_result.profile
	_check(current.zeny == 1234 + 21000 and current.materials.oridecon == 7 and Rules.emp_points(current) == 150, "festival_daily_bound")
	_check(Rules.plan(current, "festival", _token(DAY, 6), _festival(), DAY).reason == "daily_cap", "sixth_run_no_payout")
	var wb: Dictionary = Rules.plan(current, "world_boss", _token(DAY, 7), _boss(), DAY)
	_check(wb.get("ok", false) and wb.reward.zeny == 30000 and int(wb.reward.materials.enriched_oridecon) >= 1 and wb.reward.has("chest"), "boss_first_independent_daily_cap")
	var boss_alt: Dictionary = _boss()
	boss_alt.boss_id = "osiris"
	var alt: Dictionary = Rules.plan(wb.profile, "world_boss", _token(DAY, 8), boss_alt, DAY)
	_check(alt.get("ok", false) and alt.reward.zeny == 15000 and int(alt.reward.materials.enriched_oridecon) >= 1, "repeat_boss_has_guaranteed_refined_material")
	var tiers: Dictionary = {}
	for i in range(1000):
		var id: String = _token(DAY, i + 1000)
		var quote: Dictionary = Rules.reward_for("world_boss", false, _boss(), id)
		tiers[quote.chest] = true
		if i < 3:
			_check(Rules.reward_for("world_boss", false, _boss(), id) == quote, "stable_chest_" + str(i))
	_check(tiers.size() == 3, "all_three_chest_tiers_reachable")
	_check(Rules.remaining_payouts(current, "festival", DAY) == 0, "admission_block_when_payout_cap_reached")
	var team: Dictionary = _festival()
	team.humans = 4
	team.bots = 0
	_check(Rules.plan(profile, "festival", _token(DAY, 9), team, DAY).reward == first.reward, "humans_or_bots_do_not_multiply_wallet")
	for bad in ["cancelled", "seconds", "checks", "damage", "humans", "bots", "completed"]:
		var invalid: Dictionary = _festival()
		match bad:
			"cancelled": invalid.cancelled = true
			"seconds": invalid.seconds = 59.9
			"checks": invalid.checks = 0
			"damage": invalid.damage = NAN
			"humans": invalid.humans = "1"
			"bots": invalid.bots = 4
			"completed": invalid.completed = "true"
		_check(not Rules.plan(profile, "festival", _token(DAY, 10), invalid, DAY).ok, "invalid_festival_" + bad)
	for bad in ["cancelled", "native_death", "boss_id", "boss_hp", "player_alive", "victory"]:
		var invalid: Dictionary = _boss()
		match bad:
			"cancelled": invalid.cancelled = true
			"native_death": invalid.native_death = false
			"boss_id": invalid.boss_id = "poring"
			"boss_hp": invalid.boss_hp = 1.0
			"player_alive": invalid.player_alive = false
			"victory": invalid.victory = false
		_check(not Rules.plan(profile, "world_boss", _token(DAY, 11), invalid, DAY).ok, "invalid_boss_" + bad)
	for token in ["", "x".repeat(32), _token(DAY - 2, 1), _token(DAY + 1, 1)]:
		_check(not Rules.plan(profile, "festival", token, _festival(), DAY).ok, "invalid_or_expired_token_" + str(token.length()))
	_check(not Rules.plan(profile, "festival", "", _festival(), 0).ok, "invalid_token_at_epoch")
	var midnight: Dictionary = Rules.plan(profile, "festival", _token(DAY - 1, 12), _festival(), DAY)
	_check(midnight.get("ok", false) and midnight.day == DAY - 1, "midnight_run_uses_start_day")
	_check(not Rules.plan(midnight.profile, "festival", _token(DAY - 1, 13), _festival(), DAY - 1).ok, "clock_back_rejected")
	var next_day: Dictionary = Rules.plan(current, "festival", _token(DAY + 1, 1), _festival(), DAY + 1)
	_check(next_day.get("ok", false) and next_day.reward.zeny == 15000, "next_day_first_reward")
	var third_day: Dictionary = Rules.plan(next_day.profile, "festival", _token(DAY + 2, 1), _festival(), DAY + 2)
	_check(third_day.get("ok", false) and third_day.profile.settings[Rules.KEY].days.size() <= 2 and not third_day.profile.settings[Rules.KEY].days.has(str(DAY)), "ledger_bounded_to_two_days")
	var overflow: Dictionary = profile.duplicate(true)
	overflow.zeny = Rules.MAX_BALANCE
	_check(not Rules.plan(overflow, "festival", _token(DAY, 14), _festival(), DAY).ok, "wallet_overflow_rejected")
	overflow = profile.duplicate(true)
	overflow.materials.oridecon = Rules.MAX_BALANCE
	_check(not Rules.plan(overflow, "festival", _token(DAY, 14), _festival(), DAY).ok, "material_overflow_rejected")
	var corrupt: Dictionary = first.profile.duplicate(true)
	corrupt.settings[Rules.KEY].days[str(DAY)].festival.count = 5
	_check(not Rules.plan(corrupt, "festival", _token(DAY, 14), _festival(), DAY).ok, "corrupt_ledger_rejected")
	var generated: String = Rules.new_token(DAY * 86400)
	_check(generated.length() == 32 and Rules.plan(profile, "festival", generated, _festival(), DAY).ok, "generated_token_accepted")
	# Vietnam midnight is 17:00 UTC. The six host Emp entries either side
	# must not share one reward bucket, while Boss remains on the UTC day.
	var before_vn_midnight: int = DAY * 86400 + 17 * 3600 - 1
	var after_vn_midnight: int = before_vn_midnight + 1
	_check(Rules.day_for("festival", before_vn_midnight) == DAY and Rules.day_for("festival", after_vn_midnight) == DAY + 1, "emp_reward_calendar_vietnam_midnight")
	_check(Rules.day_for("world_boss", before_vn_midnight) == DAY and Rules.day_for("world_boss", after_vn_midnight) == DAY, "boss_reward_calendar_stays_utc")
	var calendar_profile: Dictionary = _profile()
	for i in range(3):
		var run_before: Dictionary = Rules.plan(calendar_profile, "festival", _token(DAY, 200 + i), _festival(), DAY)
		_check(run_before.get("ok", false), "three_emp_before_vn_midnight_" + str(i))
		calendar_profile = run_before.profile
	for i in range(3):
		var run_after: Dictionary = Rules.plan(calendar_profile, "festival", _token(DAY + 1, 210 + i), _festival(), DAY + 1)
		_check(run_after.get("ok", false) and run_after.reward.kind == ("first_daily" if i == 0 else "repeat"), "three_emp_after_vn_midnight_" + str(i))
		calendar_profile = run_after.profile
	_check(Rules.remaining_payouts(calendar_profile, "world_boss", DAY) == 5, "emp_new_day_does_not_look_like_boss_clock_rollback")
	_check(not Rules.plan(calendar_profile, "festival", _token(DAY, 220), _festival(), DAY).ok, "emp_clock_rollback_still_rejected")
	var vn_token: String = Rules.new_token(after_vn_midnight, "festival")
	var utc_token: String = Rules.new_token(after_vn_midnight, "world_boss")
	_check(vn_token.substr(0, 8).hex_to_int() == DAY + 1 and utc_token.substr(0, 8).hex_to_int() == DAY, "new_token_uses_activity_calendar")
	# Schema 1 used UTC for both activities. Preserve all claims verbatim;
	# never delete a still-valid yesterday-UTC boss receipt during Emp rollover.
	var legacy: Dictionary = _profile()
	var legacy_boss_token: String = _token(DAY - 1, 300)
	var legacy_emp_token: String = _token(DAY, 301)
	legacy.settings[Rules.KEY] = {"schema": 1, "latest_day": DAY, "days": {
		str(DAY - 1): {"world_boss": {"count": 1, "tokens": [legacy_boss_token]}},
		str(DAY): {"festival": {"count": 1, "tokens": [legacy_emp_token]}}}}
	var migrated: Dictionary = Rules.plan(legacy, "festival", _token(DAY + 1, 302), _festival(), DAY + 1)
	_check(migrated.get("ok", false) and migrated.profile.settings[Rules.KEY].schema == Rules.SCHEMA, "legacy_ledger_upgraded_on_successful_transaction")
	_check(legacy.settings[Rules.KEY].schema == 1 and not legacy.settings[Rules.KEY].has("latest_days"), "legacy_input_unchanged")
	_check(migrated.profile.settings[Rules.KEY].days[str(DAY - 1)].world_boss.tokens.has(legacy_boss_token), "emp_prune_keeps_previous_utc_boss_receipt")
	_check(Rules.plan(migrated.profile, "world_boss", legacy_boss_token, _boss(), DAY).reason == "already_settled", "legacy_boss_replay_rejected_after_emp_rollover")
	_check(Rules.plan(migrated.profile, "festival", legacy_emp_token, _festival(), DAY + 1).reason == "already_settled", "legacy_emp_replay_rejected_after_migration")
	var mixed_boss: Dictionary = Rules.plan(migrated.profile, "world_boss", _token(DAY, 303), _boss(), DAY)
	_check(mixed_boss.get("ok", false) and mixed_boss.profile.settings[Rules.KEY].latest_days.festival == DAY + 1 and mixed_boss.profile.settings[Rules.KEY].latest_days.world_boss == DAY, "independent_calendar_high_water_marks")
	var pending_legacy: Dictionary = Rules.plan(migrated.profile, "festival", _token(DAY, 304), _festival(), DAY + 1)
	_check(pending_legacy.get("ok", false) and pending_legacy.day == DAY, "pending_legacy_token_preserves_start_date_once")
	_check(Rules.plan(pending_legacy.profile, "festival", _token(DAY, 304), _festival(), DAY + 1).reason == "already_settled", "pending_legacy_token_not_paid_twice")
	for malformed_latest in ["future", 5, {"festival": "1", "world_boss": DAY}, {"festival": -1, "world_boss": DAY}]:
		var invalid_ledger: Dictionary = migrated.profile.duplicate(true)
		invalid_ledger.settings[Rules.KEY].latest_days = malformed_latest
		_check(not Rules.plan(invalid_ledger, "festival", _token(DAY + 1, 305), _festival(), DAY + 1).ok, "malformed_calendar_ledger_fails_closed_" + str(typeof(malformed_latest)))
	var save := SaveDouble.new()
	root.add_child(save)
	save.data = legacy.duplicate(true)
	save.stored = save.data.duplicate(true)
	save.fail_flush = true
	var failed_migration: Dictionary = Rules.settle(save, "festival", _token(DAY + 1, 306), _festival(), after_vn_midnight)
	_check(not failed_migration.ok and failed_migration.reason == "save_failed" and save.data == legacy and save.stored == legacy, "failed_calendar_migration_keeps_legacy_wallet_and_receipts")
	save.fail_flush = false
	var migrated_settlement: Dictionary = Rules.settle(save, "festival", _token(DAY + 1, 306), _festival(), after_vn_midnight)
	_check(migrated_settlement.get("ok", false) and save.stored.settings[Rules.KEY].schema == Rules.SCHEMA and save.stored.settings[Rules.KEY].days[str(DAY - 1)].world_boss.tokens.has(legacy_boss_token), "calendar_migration_and_new_reward_flush_together")
	save.data = profile.duplicate(true)
	var settled: Dictionary = Rules.settle(save, "festival", _token(DAY, 15), _festival(), DAY * 86400)
	_check(settled.get("ok", false) and save.stored.zeny == 16234 and save.stored.settings[Rules.KEY].days[str(DAY)].festival.tokens.has(_token(DAY, 15)), "transaction_wallet_and_receipt_same_flush")
	_check(not settled.has("profile") and not Rules.settle(save, "festival", _token(DAY, 15), _festival(), DAY * 86400).ok, "settle_replay_no_profile_leak")
	var before_shop: Dictionary = save.stored.duplicate(true)
	save.fail_flush = true
	_check(not Rules.exchange(save, "oridecon").ok and save.data == before_shop and save.stored == before_shop, "shop_failed_flush_rolls_back_points_and_materials")
	save.fail_flush = false
	var exchange: Dictionary = Rules.exchange(save, "oridecon")
	_check(exchange.get("ok", false) and not exchange.has("profile") and Rules.emp_points(save.stored) == 10 and save.stored.materials.oridecon == 6, "shop_exchange_persists_once")
	var stored_before: Dictionary = save.stored.duplicate(true)
	save.fail_flush = true
	var failed: Dictionary = Rules.settle(save, "world_boss", _token(DAY, 16), _boss(), DAY * 86400)
	_check(not failed.ok and failed.reason == "save_failed" and save.data == stored_before and save.stored == stored_before, "failed_flush_rolls_back_all_fields")
	save.fail_flush = false
	var retried: Dictionary = Rules.settle(save, "world_boss", _token(DAY, 16), _boss(), DAY * 86400)
	_check(retried.get("ok", false) and save.stored.zeny == 46234, "failed_transaction_same_token_retry")
	var importer := ImportDouble.new()
	importer.name = "SVVSaveManager"
	root.add_child(importer)
	_check(Rules.settle(save, "world_boss", _token(DAY, 17), _boss(), DAY * 86400).reason == "import_in_progress", "import_guard")
	root.remove_child(importer)
	importer.free()
	save._name = "profile"
	_check(Rules.settle(save, "world_boss", _token(DAY, 17), _boss(), DAY * 86400).reason == "wrong_profile", "original_profile_blocked")
	save.free()
	print("COOP_REWARDS_QA COMPLETE errors=", failures.size())
	quit(0 if failures.is_empty() else 1)
