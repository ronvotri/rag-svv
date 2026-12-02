extends SceneTree
const Rules = preload("res://friend_bonds.gd")
const Catalog = preload("res://friend_encounter_catalog.gd")
const Quest = preload("res://friend_mira_quest.gd")
var failures := 0
var checks := 0

func _check(condition: bool, label: String) -> void:
	checks += 1
	print("FRIEND_BONDS_QA ", "PASS " if condition else "FAIL ", label)
	if not condition:
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# Fixture IDs intentionally not actual Ragnarok map IDs.
	var native := {"fixture_start": true, "fixture_forest": true, "fixture_raid": false}
	var assignments := {"acolyte": "fixture_start", "archer": "fixture_forest", "mage": "fixture_forest", "ninja": "fixture_forest", "gunslinger": "fixture_forest"}
	var state: Dictionary = Rules.migrate({}, ["swordsman", "unknown"])
	_check(Rules.MAX_HEARTS == 10 and Rules.MAX_POINTS == 100, "ten_hearts")
	_check(Rules.hearts(state, "swordsman") == 2 and Rules.profile(state, "swordsman").status == "friend", "legacy_friend_two_hearts")
	_check(Rules.profile(state, "unknown").is_empty(), "unknown_profile_rejected")
	_check(Rules.migrate({"version": 99}, []).is_empty(), "future_save_not_overwritten")
	_check(Rules.migrate(null, []).is_empty(), "invalid_save_not_overwritten")
	var original: Dictionary = state.duplicate(true)
	var copy: Dictionary = Rules.migrate(state, ["swordsman"])
	_check(state == original and copy == state, "migration_idempotent_read_only")
	_check(Rules.validate_bindings(assignments, native), "verified_stage_binding")
	_check(not Rules.validate_bindings({"acolyte": "missing"}, native), "unknown_map_rejected")
	_check(not Rules.validate_bindings({"acolyte": "fixture_raid"}, native), "non_adventure_map_rejected")
	var summary: Dictionary = Rules.map_summary(state, "fixture_forest", assignments)
	_check(summary.total == 4 and summary.unmet == 4 and summary.met == 0, "map_discovery_counts")
	_check(Rules.begin_run(state, 1, "fixture_raid", assignments, native, 0, 0, true).is_empty(), "raid_cannot_roll")
	_check(Rules.begin_run(state, 1, "fixture_start", assignments, native, 0, 0, false).is_empty(), "training_same_map_cannot_roll")
	_check(Rules.begin_run(state, 1, "fixture_start", assignments, native, 99, 0, true).job == "acolyte", "mira_first_guaranteed")
	_check(not Rules.complete_rescue(state, 1, "mage"), "wrong_npc_rescue_rejected")
	_check(not Rules.accept_quest(state, "acolyte"), "no_quest_before_meeting")
	_check(Rules.complete_rescue(state, 1, "acolyte") and Rules.hearts(state, "acolyte") == 1, "rescue_unlocks_meeting_one_heart")
	_check(not Rules.complete_rescue(state, 1, "acolyte"), "rescue_replay_rejected")
	_check(Rules.accept_quest(state, "acolyte"), "actual_quest_accept")
	_check(not Rules.complete_friend_quest(state, "acolyte", false), "objectives_required")
	_check(Rules.complete_friend_quest(state, "acolyte", true) and Rules.hearts(state, "acolyte") == 2, "quest_friend_two_hearts")
	_check(not Rules.complete_friend_quest(state, "acolyte", true), "no_duplicate_recruitment")
	_check(Rules.finish_run(state, 1, true), "finish_first")
	_check(not Rules.finish_run(state, 1, true), "finish_replay_rejected")
	_check(Rules.begin_run(state, 1, "fixture_start", assignments, native, 0, 0, true).is_empty(), "old_run_cannot_reroll")
	_check(Rules.begin_run(state, 2, "fixture_forest", assignments, native, 0, 0, true).job == "ninja", "ultra_rare_disjoint_band")
	# Serial, chosen event and counters survive a JSON round trip.
	var resumed: Dictionary = Rules.migrate(JSON.parse_string(JSON.stringify(state)), ["acolyte", "swordsman"])
	_check(Rules.begin_run(resumed, 2, "fixture_forest", assignments, native, 99, 9, true).job == "ninja", "resume_same_encounter")
	_check(Rules.begin_run(resumed, 3, "fixture_forest", assignments, native, 20, 0, true).is_empty(), "active_run_not_replaced")
	_check(Rules.finish_run(resumed, 2, true), "finish_resumed_run")
	_check(Rules.chance(resumed, "fixture_forest", "Ultra Rare") == 2 and Rules.chance(resumed, "fixture_forest", "Rare") == 9, "pity_per_rarity")
	_check(Rules.chance(resumed, "fixture_start", "Rare") == 8, "pity_per_map")
	_check(Rules.begin_run(resumed, 3, "fixture_forest", assignments, native, 99, 0, true).job == "", "empty_encounter_is_valid_roll")
	var before: Dictionary = resumed["misses"].duplicate(true)
	_check(Rules.finish_run(resumed, 3, false) and resumed["misses"] == before, "abandoned_run_no_pity")
	for serial in range(4, 120):
		Rules.begin_run(resumed, serial, "fixture_forest", assignments, native, 99, 0, true)
		Rules.finish_run(resumed, serial, true)
	_check(Rules.chance(resumed, "fixture_forest", "Normal") == 35 and Rules.chance(resumed, "fixture_forest", "Rare") == 25 and Rules.chance(resumed, "fixture_forest", "Ultra Rare") == 15, "bounded_pity")
	_check(Rules.begin_run(resumed, 120, "fixture_forest", assignments, native, 20, 0, true).job == "gunslinger", "rare_band")
	Rules.finish_run(resumed, 120, true)
	_check(Rules.award_story_bond(resumed, "acolyte", "verified_story_once", 80), "story_award")
	_check(Rules.hearts(resumed, "acolyte") == 10 and Rules.profile(resumed, "acolyte").relationship == "platonic", "ten_hearts_not_automatic_romance")
	_check(not Rules.award_story_bond(resumed, "acolyte", "verified_story_once", 80), "duplicate_story_reward_rejected")
	_check(not Rules.award_story_bond(resumed, "ninja", "not_recruited", 50), "unrecruited_cannot_get_story_award")
	_check(Rules.award_story_bond(resumed, "acolyte", "another_story", 1000) and Rules.hearts(resumed, "acolyte") == 10, "points_capped")
	_check(Rules.profile(resumed, "ninja").status == "unmet", "roll_does_not_equal_meeting")
	_check(Rules.map_summary(resumed, "fixture_start", assignments).friends == 1, "map_friend_count_updates")
	# Native source audit metadata is still a fixture here, not a real run.
	var native_catalog: Dictionary = {}
	for stage in Catalog.STAGE_DATA:
		native_catalog[stage] = {"map": Catalog.STAGE_DATA[stage].map}
	var mapped: Dictionary = Catalog.resolve(native_catalog)
	_check(mapped.size() == 11, "all_eleven_friends_have_audited_stage_keys")
	_check(mapped.get("archer") == "payon" and mapped.get("doram") == "payon", "payon_forest_two_friends")
	_check(mapped.get("acolyte") == "prontera" and mapped.get("novice") == "prontera", "starter_map_two_friends")
	var mapped_allowed: Dictionary = Catalog.allowed_stages(native_catalog)
	_check(Rules.validate_bindings(mapped, mapped_allowed), "source_bindings_validate")
	_check(Rules.map_summary(Rules.fresh(), "payon", mapped).unmet == 2, "payon_two_unmet")
	_check(Catalog.hint("archer").location == "Payon Forest" and not str(Catalog.hint("archer").rumor).is_empty(), "locked_npc_map_hint")
	_check(Catalog.hint("unrecognized").is_empty(), "unknown_npc_no_hint")
	var stale: Dictionary = native_catalog.duplicate(true)
	stale["payon"]["map"] = "wrong_map"
	_check(Catalog.resolve(stale).is_empty() and Catalog.allowed_stages(stale).is_empty(), "changed_native_map_binding_fails_closed")
	var missing: Dictionary = native_catalog.duplicate(true)
	missing.erase("niflheim")
	_check(Catalog.resolve(missing).is_empty(), "missing_native_map_fails_closed")
	_check(Rules.begin_run(Rules.fresh(), 1, "prontera", mapped, mapped_allowed, 0, 0, false).is_empty(), "real_stage_key_training_blocked")
	# Mira quest transactions use only synthetic fixtures here. Native pickup
	# and healing are tested separately in the recovered actual client.
	var p := {"settings": {"svv_offline_friends": ["archer"], "svv_offline_party": ["archer"], "other": 123}, "materials": {"elunium": 5}, "zeny": 300}
	var empty: Dictionary = Rules.migrate({}, ["archer"])
	var q: Dictionary = empty.duplicate(true)
	Rules.begin_run(q, 1, "prontera", mapped, mapped_allowed, 99, 0, true)
	_check(not Quest.start(q, 1), "quest_requires_rescue")
	Rules.complete_rescue(q, 1, "acolyte")
	Rules.accept_quest(q, "acolyte")
	_check(Quest.start(q, 1), "mira_supply_start")
	_check(not Quest.collect(q, 1, Quest.TOKENS[0]), "cannot_collect_without_kill")
	_check(not Quest.record_kill(q, 2, Quest.TOKENS[0]), "wrong_serial_rejected")
	var initial := Quest.plan(p, empty, q, false, 1)
	_check(initial.get("ok", false) and not p.settings.has(Quest.KEY), "checkpoint_plan_is_pure")
	if not initial.get("ok", false):
		print("FRIEND_BONDS_QA COMPLETE checks=", checks, " errors=", failures)
		quit(1)
		return
	p = initial.profile
	var old: Dictionary = q.duplicate(true)
	_check(not Quest.plan(p, old, old, true, 1).get("ok", false), "incomplete_delivery_rejected")
	_check(Quest.record_kill(q, 1, Quest.TOKENS[0]) and not Quest.record_kill(q, 1, Quest.TOKENS[0]), "kill_token_deduped")
	_check(Quest.collect(q, 1, Quest.TOKENS[0]) and not Quest.collect(q, 1, Quest.TOKENS[0]), "bag_token_deduped")
	var part := Quest.plan(p, old, q, false, 1)
	_check(part.get("ok", false), "partial_quest_checkpoint")
	p = part.profile
	_check(not Quest.plan(p, old, old, false, 1).get("ok", false), "stale_checkpoint_rejected")
	var loaded: Dictionary = Rules.migrate(JSON.parse_string(JSON.stringify(p.settings[Quest.KEY])), ["archer"])
	_check(Quest.kills(loaded) == 1 and Quest.bags(loaded) == 1, "partial_quest_json_roundtrip")
	old = q.duplicate(true)
	for token in Quest.TOKENS.slice(1):
		Quest.record_kill(q, 1, token)
		Quest.collect(q, 1, token)
	_check(Quest.ready(q, 1) and Rules.hearts(q, "acolyte") == 1, "three_bags_ready_not_recruited")
	var all_bags := Quest.plan(p, old, q, false, 1)
	_check(all_bags.get("ok", false), "all_bags_checkpoint")
	p = all_bags.profile
	var invalid: Dictionary = q.duplicate(true)
	invalid[Quest.QUEST]["collected"].append(Quest.TOKENS[0])
	_check(Quest.record(invalid).is_empty() and not Quest.plan(p, q, invalid, false, 1).get("ok", false), "malformed_duplicate_bag_rejected")
	var bypass: Dictionary = q.duplicate(true)
	Rules.complete_friend_quest(bypass, "acolyte", true)
	_check(not Quest.plan(p, q, bypass, false, 1).get("ok", false), "checkpoint_cannot_grant_friend")
	var recruit := Quest.plan(p, q, q, true, 1)
	_check(recruit.get("ok", false), "verified_delivery_transaction")
	if not recruit.get("ok", false):
		print("FRIEND_BONDS_QA COMPLETE checks=", checks, " errors=", failures)
		quit(1)
		return
	var recruited_state: Dictionary = recruit.state
	_check(Rules.hearts(recruited_state, "acolyte") == 2 and Quest.bags(recruited_state) == 0, "delivery_two_hearts_consumes_quest_items")
	_check(recruit.profile.settings.svv_offline_friends == ["archer", "acolyte"] and recruit.profile.settings.svv_offline_party == ["archer"], "append_friend_never_replace_party")
	_check(recruit.profile.settings.other == 123 and recruit.profile.materials == p.materials and recruit.profile.zeny == p.zeny, "unrelated_inventory_and_settings_preserved")
	_check(not Quest.plan(recruit.profile, recruited_state, recruited_state, true, 1).get("ok", false), "no_second_recruitment")
	print("FRIEND_BONDS_QA COMPLETE checks=", checks, " errors=", failures)
	quit(0 if failures == 0 else 1)
