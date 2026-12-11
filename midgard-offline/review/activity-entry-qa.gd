extends SceneTree
const Entry = preload("res://addons/svv_offline/activity_entry.gd")
var errors := 0

class SaveDouble extends Node:
	signal changed
	var _name := "profile_offline_test"
	var _dirty := false
	var fail_flush := false
	var data: Dictionary = {"settings": {"music": 0.7}, "zeny": 123}
	var stored: Dictionary = {}
	func flush() -> void:
		if _dirty and not fail_flush:
			stored = data.duplicate(true)
			_dirty = false

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("ACTIVITY_ENTRY_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1

func token(index: int) -> String:
	return "%032x" % index

func _run() -> void:
	const DAY := 20000
	var p: Dictionary = {"settings": {"music": 0.7}, "zeny": 123}
	check(Entry.remaining(p, DAY) == {"emp": 3, "branches": 0}, "fresh_profile")
	check(Entry.today(DAY * 86400 + 17 * 3600 - 1) == DAY and Entry.today(DAY * 86400 + 17 * 3600) == DAY + 1, "entry_resets_at_vietnam_midnight")
	check(Entry.plan(p, "festival", token(1), -1).is_empty() and Entry.plan_pickup(p, -1).is_empty(), "negative_day_cannot_create_ledger")
	check(Entry.plan(p, "world_boss", token(1), DAY).is_empty(), "no_branch_no_boss")
	var current: Dictionary = p
	for index in range(1, 4):
		current = Entry.plan(current, "festival", token(index), DAY)
		check(not current.is_empty() and Entry.remaining(current, DAY).emp == 3 - index, "emp_debit_" + str(index))
	check(Entry.plan(current, "festival", token(4), DAY).is_empty(), "fourth_emp_rejected")
	check(Entry.remaining(current, DAY + 1).emp == 3, "next_day_reset")
	check(Entry.remaining(current, DAY - 1).emp == 0, "clock_rollback_no_free_attempt")
	check(Entry.remaining(p, DAY).emp == 3 and p.zeny == 123, "pure_input_preserved")
	current = Entry.plan_pickup(current, DAY)
	check(Entry.remaining(current, DAY).branches == 1, "one_pickup_one_branch")
	check(Entry.remaining(current, DAY + 1).branches == 1, "branches_survive_day_reset")
	var stacked: Dictionary = Entry.plan_pickup(p, DAY, 3)
	check(Entry.remaining(stacked, DAY).branches == 3 and p.settings == {"music": 0.7}, "merged_native_pickup_credits_stack_without_mutating_input")
	for bad_amount in [0, -1, 0.5, NAN, "3", true, Entry.MAX_BRANCHES + 1]:
		check(Entry.plan_pickup(p, DAY, bad_amount).is_empty(), "invalid_pickup_count_rejected_" + str(bad_amount))
	current = Entry.plan(current, "world_boss", token(5), DAY)
	check(Entry.remaining(current, DAY).branches == 0, "boss_spends_one_branch")
	check(Entry.plan(current, "world_boss", token(6), DAY).is_empty(), "second_boss_requires_another_branch")
	current = Entry.plan_pickup(current, DAY)
	check(Entry.plan(current, "world_boss", token(5), DAY).is_empty(), "same_token_not_charged_twice")
	check(current.settings.music == 0.7 and current.zeny == 123, "unrelated_save_preserved")
	var save := SaveDouble.new()
	root.add_child(save)
	check(Entry.commit(save, "", "", true), "pickup_transaction")
	var snapshot: Dictionary = save.data.duplicate(true)
	check(save.stored == snapshot and Entry.remaining(save.stored, Entry.today()).branches == 1, "branch_and_receipt_persist_together")
	check(Entry.commit(save, "", "", true, 3) and Entry.remaining(save.stored, Entry.today()).branches == 4, "stack_is_one_atomic_saved_transaction")
	snapshot = save.data.duplicate(true)
	save.fail_flush = true
	check(not Entry.commit(save, "world_boss", token(8)) and save.data == snapshot and save.stored == snapshot, "failed_flush_rolls_back_debit")
	save.fail_flush = false
	check(Entry.commit(save, "world_boss", token(8)), "debit_retry_after_save_recovery")
	check(not Entry.commit(save, "world_boss", token(8)), "duplicate_callback_rejected")
	var invalid: Dictionary = p.duplicate(true)
	invalid.settings[Entry.KEY] = {"day": DAY, "emp": 0, "branches": Entry.MAX_BRANCHES, "last_token": ""}
	check(Entry.plan_pickup(invalid, DAY).is_empty(), "branch_capacity_no_overflow")
	invalid.settings[Entry.KEY].branches = Entry.MAX_BRANCHES - 1
	check(Entry.remaining(Entry.plan_pickup(invalid, DAY, 3), DAY).branches == Entry.MAX_BRANCHES, "stack_saturates_at_existing_capacity")
	for bad in [-1, 0.5, NAN, "1", true]:
		invalid.settings[Entry.KEY].branches = bad
		check(Entry.plan(invalid, "world_boss", token(9), DAY).is_empty(), "invalid_branch_balance_fails_closed_" + str(typeof(bad)))
	invalid.settings[Entry.KEY].branches = 1
	invalid.settings[Entry.KEY].emp = -1
	check(Entry.plan(invalid, "festival", token(9), DAY).is_empty(), "negative_emp_usage_rejected")
	save.free()
	print("ACTIVITY_ENTRY_QA COMPLETE errors=", errors)
	quit(0 if errors == 0 else 1)
