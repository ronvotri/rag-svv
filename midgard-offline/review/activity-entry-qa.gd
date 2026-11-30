extends SceneTree
const Entry = preload("res://addons/svv_offline/activity_entry.gd")
var errors := 0

class SaveDouble extends Node:
	signal changed
	var _name := "profile_offline_test"
	var _dirty := false
	var fail_flush := false
	var data: Dictionary = {"settings": {"music": 0.7}, "zeny": 123}
	func flush() -> void:
		if not fail_flush:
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
	save.fail_flush = true
	check(not Entry.commit(save, "world_boss", token(8)) and save.data == snapshot, "failed_flush_rolls_back_debit")
	save.fail_flush = false
	check(Entry.commit(save, "world_boss", token(8)), "debit_retry_after_save_recovery")
	check(not Entry.commit(save, "world_boss", token(8)), "duplicate_callback_rejected")
	print("ACTIVITY_ENTRY_QA COMPLETE errors=", errors)
	quit(0 if errors == 0 else 1)
