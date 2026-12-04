extends SceneTree
const Rules = preload("res://addons/svv_offline/raid_phase_rules.gd")
var errors := 0

func _initialize() -> void:
	var rules = Rules.new()
	check(rules.phase == 1 and is_equal_approx(rules.floor_ratio(), 0.70), "opening_floor")
	rules.observe_hp(0.71)
	check(rules.phase == 1, "no_early_phase")
	rules.observe_hp(0.70)
	check(rules.phase == 2 and rules.state == "warning" and is_equal_approx(rules.floor_ratio(), 0.70), "first_threshold_shield")
	rules.observe_hp(0.01)
	check(rules.phase == 2 and not rules.can_finish(), "burst_cannot_skip_phase")
	check(rules.tick(2.0) == 0 and rules.tick(0.5) == 3, "first_warning_three_adds")
	check(not rules.reinforcement_deferred(0) and not rules.reinforcement_deferred(1), "mandatory_wave_cannot_defer")
	check(not rules.wave_started(2) and rules.wave_started(3), "partial_spawn_rejected")
	check(rules.tick(60.0) == 0 and rules.state == "shield", "shield_not_timer_only")
	check(rules.add_defeated() and rules.add_defeated() and rules.remaining == 1, "two_kills_not_enough")
	check(rules.add_defeated() and rules.state == "fight" and is_equal_approx(rules.floor_ratio(), 0.35), "all_three_unlock_damage")
	check(not rules.add_defeated(), "duplicate_kill_rejected")
	rules.observe_hp(0.35)
	check(rules.phase == 3 and rules.tick(2.5) == 4 and rules.wave_started(4), "last_phase_four_adds")
	check(not rules.can_finish() and is_equal_approx(rules.floor_ratio(), 0.35), "final_shield")
	for i in range(4):
		check(rules.add_defeated(), "final_add_%d" % i)
	check(rules.can_finish() and rules.floor_ratio() == 0.0, "final_damage_unlocked")
	check(rules.tick(14.0) == 0 and rules.tick(1.0) == 2, "final_reinforcement_due")
	check(rules.reinforcement_deferred(0) and rules.remaining == 0 and rules.can_finish() and not rules.add_defeated(), "optional_zero_spawn_does_not_credit_kill")
	check(rules.tick(1.0) == 0 and rules.tick(1.0) == 2, "optional_retry_after_two_seconds")
	check(rules.reinforcement_deferred(1) and rules.remaining == 1 and not rules.reinforcement_deferred(0), "optional_partial_tracks_actual_enemy")
	check(rules.tick(2.0) == 0 and rules.add_defeated() and rules.tick(0.1) == 2 and rules.wave_started(2), "final_reinforcement")
	check(rules.tick(30.0) == 0, "bounded_no_stack")
	rules.add_defeated()
	rules.add_defeated()
	check(rules.tick(0.1) == 2, "next_wave_after_clear")
	print("RAID_PHASE_RULES_QA COMPLETE errors=", errors)
	quit(0 if errors == 0 else 1)

func check(ok: bool, label: String) -> void:
	print("RAID_PHASE_RULES_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1
