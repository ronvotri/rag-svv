extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var script: Script = load("res://addons/svv_offline/coop_activities.gd")
	if script == null:
		quit(1)
		return
	var good := {"kind": "world_boss", "token": "000000010123456789abcdef01234567", "boss": "baphomet", "humans": 2, "bots": 2}
	if not script.valid_marker(good):
		push_error("Co-op marker rejected a valid party")
		quit(1)
		return
	var invalid: Array[Dictionary] = []
	for change in [{"humans": null}, {"humans": NAN}, {"humans": INF}, {"humans": 2.5}, {"humans": "2"}, {"humans": 4, "bots": 1}, {"bots": -1}, {"kind": "official"}, {"boss": "unknown"}, {"token": "000000010123456789ABCDEF01234567"}, {"token": "-00000010123456789abcdef01234567"}, {"extra": true}]:
		var candidate: Dictionary = good.duplicate(true)
		candidate.merge(change, true)
		invalid.append(candidate)
	for candidate in invalid:
		if script.valid_marker(candidate):
			push_error("Co-op marker accepted malformed network data")
			quit(1)
			return
	print("COOP_ACTIVITY_MARKERS PASS valid_party_and_12_malformed_packets")
	var weak_bots: Array = [{"bot": false, "level": 80}, {"bot": false, "level": 80}, {"bot": true, "level": 1}, {"bot": true, "level": 1}]
	var full_party: Array = [{"bot": false, "level": 80}, {"bot": false, "level": 80}, {"bot": true, "level": 80}, {"bot": true, "level": 80}]
	var solo: Array = [{"bot": false, "level": 80}]
	var solo_weak: Array = [{"bot": false, "level": 80}, {"bot": true, "level": 1}, {"bot": true, "level": 1}, {"bot": true, "level": 1}]
	var malformed: Array = [{"bot": false, "level": 80}, {"bot": true, "level": NAN}]
	if not is_equal_approx(float(script.weighted_party_strength(weak_bots)), 2.5) \
		or not is_equal_approx(float(script.weighted_hp_factor(weak_bots)), 2.65) \
		or not is_equal_approx(float(script.weighted_hp_factor(full_party)), 4.3) \
		or not is_equal_approx(float(script.weighted_hp_factor(solo)), 1.0) \
		or not is_equal_approx(float(script.weighted_hp_factor(solo_weak)), 1.825) \
		or not is_equal_approx(float(script.weighted_hp_factor(malformed)), 2.1):
		push_error("Weighted party strength produced an incorrect HP multiplier")
		quit(1)
		return
	print("COOP_ACTIVITY_BALANCE PASS weighted_weak_equal_solo_and_invalid_levels")
	quit(0)
