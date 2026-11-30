extends SceneTree
const Pickup = preload("res://addons/svv_offline/branch_pickup_rules.gd")
var errors := 0

func _initialize() -> void:
	var guard = Pickup.new()
	check(Pickup.eligible("bloody", true, false, false, false, true, false), "host_adventure_bloody")
	check(not Pickup.eligible("dead", true, false, false, false, true, false), "dead_branch_no_credit")
	check(not Pickup.eligible("bloody", false, false, false, false, true, false), "town_no_credit")
	check(not Pickup.eligible("bloody", true, true, false, false, true, false), "training_no_credit")
	check(not Pickup.eligible("bloody", true, false, true, false, true, false), "emp_no_credit")
	check(not Pickup.eligible("bloody", true, false, false, true, true, false), "guest_no_credit")
	check(not Pickup.eligible("bloody", true, false, false, false, false, false), "remote_collector_no_credit")
	check(not Pickup.eligible("bloody", true, false, false, false, true, true), "raid_no_credit")
	var first := {"kind": "bloody"}
	var second := {"kind": "bloody"}
	check(guard.remember(first), "first_pickup")
	check(not guard.available(first) and not guard.remember(first), "same_dictionary_not_credited_twice")
	check(guard.remember(second), "different_pickup_same_content")
	check(not guard.remember("bloody"), "no_credit_from_string")
	var item := Node.new()
	root.add_child(item)
	check(guard.remember(item) and not guard.remember(item), "object_identity_dedup")
	guard.clear()
	check(guard.available(first) and guard.available(item), "new_run_clears_ephemeral_guard")
	print("BRANCH_PICKUP_RULES_QA COMPLETE errors=", errors)
	quit(0 if errors == 0 else 1)

func check(ok: bool, label: String) -> void:
	print("BRANCH_PICKUP_RULES_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1
