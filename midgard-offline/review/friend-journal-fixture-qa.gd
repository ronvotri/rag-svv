extends SceneTree
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Quest = preload("friend_mira_quest.gd")
const Journal = preload("friend_journal.gd")
const PartyBonds = preload("friend_party_bonds.gd")
const Story4 = preload("friend_story4.gd")
const Story8 = preload("friend_story8.gd")
const Support6 = preload("friend_support6.gd")
const Hunt = preload("friend_elowen_quest.gd")
const Scheduler = preload("friend_encounter_scheduler.gd")
const Research = preload("friend_eira_quest.gd")
const Rescue = preload("friend_lumi_quest.gd")
const Escort = preload("friend_nao_quest.gd")
const EscortTracker = preload("friend_nao_escort_tracker.gd")
const Defense = preload("friend_alden_quest.gd")
const DefenseTracker = preload("friend_alden_defense_tracker.gd")
const Cargo = preload("friend_mino_quest.gd")
const Guard = preload("friend_quest_guard.gd")
const Relic = preload("friend_riku_quest.gd")
const Bounty = preload("friend_cole_quest.gd")
const BountyClock = preload("friend_cole_clock.gd")
const Trial = preload("friend_haneul_quest.gd")
const Reaction = preload("friend_haneul_reaction.gd")
const Intel = preload("friend_kira_quest.gd")
const IntelTracker = preload("friend_kira_intel_tracker.gd")
var errors := 0
var checks := 0
var selected := ""

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> bool:
	checks += 1
	print("W45_JOURNAL_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1
	return ok

func _selected(job: String) -> void:
	selected = job

func _run() -> void:
	var native: Dictionary = {}
	var classes: Dictionary = {}
	var profiles: Dictionary = {}
	for stage in Catalog.STAGE_DATA:
		native[stage] = {"map": Catalog.STAGE_DATA[stage].map}
	for job in Bonds.JOB_RARITY:
		classes[job] = {"name": job}
		profiles[job] = {"name": job.capitalize(), "rarity": Bonds.JOB_RARITY[job], "kills": 8, "runs": 1, "quest": "Nhiệm vụ cũ"}
	profiles["acolyte"]["name"] = "Mira"
	profiles["archer"]["name"] = "Elowen"
	profiles["doram"]["name"] = "Lumi"
	classes["old_job"] = {}
	classes["extra_job"] = {}
	var assignments: Dictionary = Catalog.resolve(native)
	var legacy := ["swordsman", "old_job"]
	var old_quests := {"mage": {"kills_at_start": 3, "runs_at_start": 1}, "novice": {"kills_at_start": -1}}
	var party := ["swordsman"]
	var state := Bonds.migrate({}, legacy)
	var initial: Dictionary = state.duplicate(true)
	var ids := Journal.roster_ids(classes, profiles, legacy, old_quests)
	_check(ids.size() == 12 and ids.has("old_job") and not ids.has("extra_job"), "eleven_profiles_plus_legacy_friend")
	var incomplete_classes: Dictionary = classes.duplicate(true)
	incomplete_classes.erase("novice")
	incomplete_classes.erase("ninja")
	incomplete_classes.erase("doram")
	_check(Journal.roster_ids(incomplete_classes, profiles, legacy, old_quests) == ids, "all_canonical_portraits_even_if_classes_missing")
	var unavailable := Journal.entry("doram", profiles.doram, Journal.fallback_job_label("doram"), state,
		assignments, legacy, party, {}, {}, ["doram"], false)
	_check(unavailable.hidden and unavailable.location == "Payon Forest" and unavailable.action == "wait" and not unavailable.active, "missing_native_class_never_encounterable")
	var saved_unavailable := Journal.entry("doram", profiles.doram, Journal.fallback_job_label("doram"), state,
		assignments, ["doram"], party, {}, {}, ["doram"], false)
	_check(saved_unavailable.recruited and saved_unavailable.hearts == 2 and saved_unavailable.action == "wait", "missing_native_class_saved_friend_preserved_not_invitable")
	var pending_unavailable := Journal.entry("mage", profiles.mage, "Pháp Sư", state,
		assignments, legacy, party, old_quests, {"started": true, "ready": true}, ["mage"], false)
	_check(pending_unavailable.legacy_pending and pending_unavailable.action == "wait", "missing_native_class_pending_quest_preserved")
	var rows: Array = []
	for job in ids:
		rows.append(Journal.entry(job, profiles.get(job, {"name": "Lữ khách cũ"}), job,
			state, assignments, legacy, party, old_quests, {"started": true, "ready": true}, ["acolyte"]))
	var by_job: Dictionary = {}
	for row in rows:
		by_job[row.job] = row
	var mira: Dictionary = by_job.acolyte
	var elowen: Dictionary = by_job.archer
	var lumi: Dictionary = by_job.doram
	_check(mira.hidden and mira.name == "???" and mira.hearts == 0 and mira.location == "Prontera Field", "unmet_mira_hidden_map_visible")
	_check(elowen.hidden and elowen.location == "Payon Forest" and lumi.location == elowen.location and lumi.rarity == "Ultra Rare", "payon_two_profiles")
	_check(Journal.map_counts(rows, "payon") == {"total": 2, "met": 0, "friends": 0, "unmet": 2, "available_unmet": 0}, "planned_map_counts_not_playable")
	_check(Journal.map_counts(rows, "prontera").available_unmet == 1, "only_mira_available_in_qa")
	_check(Journal.stage_caption(rows, "payon").contains("Bạn bè: 0/2") and Journal.stage_caption(rows, "payon").contains("2 nhân vật chưa mở sự kiện") and not Journal.stage_caption(rows, "payon").contains("cuộc gặp thử nghiệm"), "map_picker_caption_no_fake_availability")
	_check(Journal.stage_caption(rows, "prontera").contains("Có 1 cuộc gặp thử nghiệm") and Journal.stage_caption(rows, "unknown_stage").is_empty(), "map_picker_caption_verified_stage_only")
	_check(Journal.detail_text(elowen, rows).contains("Sự kiện đang phát triển") and not Journal.detail_text(elowen, rows).contains("Nhiệm vụ cũ"), "unimplemented_event_honest_no_spoiler")
	_check(Journal.detail_text(mira, rows).contains("bản QA") and Journal.detail_text(mira, rows).contains("0/10 tim"), "mira_qa_only_ten_hearts")
	_check(by_job.swordsman.hearts == 2 and by_job.swordsman.action == "party" and by_job.swordsman.action_label == "Rời tổ đội", "existing_friend_preserved")
	_check(by_job.old_job.hearts == 2 and by_job.old_job.action == "party", "unknown_legacy_friend_still_invitable")
	_check(by_job.mage.action == "legacy_claim" and by_job.novice.action == "wait", "only_valid_old_pending_claim")
	_check(state == initial and legacy == ["swordsman", "old_job"] and party == ["swordsman"], "render_does_not_mutate_save")
	_check(Journal.hearts_text(0).length() == 10 and Journal.hearts_text(2).count("♥") == 2 and Journal.hearts_text(100).count("♥") == 10, "exact_ten_heart_slots")
	for value in range(-1, 12):
		var icons := Journal.heart_icon_markup(value)
		var filled := clampi(value, 0, Bonds.MAX_HEARTS)
		_check(icons.count("[img=12x12]") == 10 and icons.count(Journal.HEART_ICON_FILLED) == filled and icons.count(Journal.HEART_ICON_EMPTY) == 10 - filled and not icons.contains("♥") and not icons.contains("♡"), "web_heart_icon_slots_" + str(value))
	var conflict := Journal.entry("acolyte", profiles.acolyte, "Tu Sĩ", {}, assignments, [], [], {}, {}, ["acolyte"])
	_check(conflict.conflict and conflict.action == "wait", "invalid_save_no_new_action")
	var full := Journal.entry("swordsman", profiles.swordsman, "Kiếm Sĩ", state, assignments, legacy, ["mage", "archer", "thief"], {}, {}, ["acolyte"])
	_check(full.action == "wait" and full.action_label == "Tổ đội đã đầy", "full_party_not_replaced")
	var pending := Journal.entry("mage", profiles.mage, "Thuật Sĩ", state, assignments, legacy, party, old_quests, {"started": true, "ready": false}, ["acolyte"])
	_check(pending.legacy_pending and pending.action == "wait", "incomplete_legacy_quest_preserved")
	Bonds.begin_run(state, 1, "prontera", assignments, Catalog.allowed_stages(native), 99, 0, true)
	Bonds.complete_rescue(state, 1, "acolyte")
	Bonds.accept_quest(state, "acolyte")
	Quest.start(state, 1)
	Quest.record_kill(state, 1, Quest.TOKENS[0])
	Quest.collect(state, 1, Quest.TOKENS[0])
	var met := Journal.entry("acolyte", profiles.acolyte, "Tu Sĩ", state, assignments, legacy, party, {}, {}, ["acolyte"])
	_check(not met.hidden and met.name == "Mira" and met.hearts == 1 and met.status == "quest", "met_mira_one_heart")
	_check(met.detail.contains("Hạ quái: 1/3") and met.detail.contains("Túi tiếp tế: 1/3") and met.action == "wait", "actual_quest_progress_no_menu_unlock")
	var fake := state.duplicate(true)
	Bonds.complete_friend_quest(fake, "acolyte", true)
	var inconsistent := Journal.entry("acolyte", profiles.acolyte, "Tu Sĩ", fake, assignments, legacy, party, {}, {}, ["acolyte"])
	_check(inconsistent.conflict and inconsistent.action == "wait", "bond_status_alone_cannot_invite")
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var portrait := ImageTexture.create_from_image(image)
	var panel := PanelContainer.new()
	panel.size = Vector2(350, 600)
	root.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var locked_card := Journal.make_row(elowen, portrait, true, _selected)
	var met_card := Journal.make_row(met, portrait, false, _selected)
	column.add_child(locked_card)
	column.add_child(met_card)
	await process_frame
	await process_frame
	var locked_face: TextureRect = locked_card.find_child("Portrait", true, false) as TextureRect
	var met_face: TextureRect = met_card.find_child("Portrait", true, false) as TextureRect
	_check(locked_face.texture == portrait and locked_face.modulate.r < 0.3 and met_face.modulate == Color.WHITE, "actual_portrait_lock_tint")
	var button: Button = locked_card.get_meta("select_button") as Button
	button.grab_focus()
	await process_frame
	_check(root.gui_get_focus_owner() == button, "focusable_friend_row")
	button.pressed.emit()
	_check(selected == "archer", "actual_row_select_signal")
	_check(locked_card.find_child("MapHint", true, false).text.contains("Payon Forest"), "actual_row_contains_map")
	_check(met_card.find_child("Progress", true, false).text.contains("1/10"), "actual_row_contains_heart_count")
	_check(locked_card.size.x <= panel.size.x + 1.0 and met_card.size.x <= panel.size.x + 1.0, "narrow_row_width")
	var outside := Button.new()
	root.add_child(outside)
	var disabled := Button.new()
	disabled.disabled = true
	column.add_child(disabled)
	var hidden := Button.new()
	column.add_child(hidden)
	hidden.hide()
	var no_focus := Button.new()
	no_focus.focus_mode = Control.FOCUS_NONE
	column.add_child(no_focus)
	await process_frame
	var met_button: Button = met_card.get_meta("select_button") as Button
	var targets: Array[Control] = Journal.controller_targets(panel, [outside, panel, disabled, hidden, no_focus, button, button])
	_check(targets.has(button) and targets.has(met_button) and targets.size() == 2, "controller_targets_include_both_scroll_rows_once")
	_check(not targets.has(outside) and not targets.has(panel) and not targets.has(disabled) and not targets.has(hidden) and not targets.has(no_focus), "controller_targets_exclude_background_disabled_hidden")
	_check(Journal.controller_targets(panel, []).size() == 2, "controller_targets_fallback_to_real_buttons")
	panel.hide()
	_check(Journal.controller_targets(panel, [button]).is_empty(), "controller_targets_hidden_modal_empty")
	_check(Journal.grid_caption(rows, "payon") == "Bạn 0/2" and Journal.grid_caption(rows, "unknown").is_empty(), "compact_map_counter")
	await _test_bond_display(assignments, profiles)
	_test_story4(native, assignments, profiles)
	_test_support6(native, assignments, profiles)
	_test_defense6(native, assignments, profiles)
	_test_recovery6(native, assignments, profiles)
	_test_control6(native, assignments, profiles)
	_test_story8(native, assignments, profiles)
	_test_guard8(native, assignments, profiles)
	_test_ultimate10(native, assignments, profiles)
	_test_guest_party_rebase(native,classes)
	_test_elowen()
	_test_scheduler(native, classes)
	_test_retry(native, classes)
	_eira_rules(native, classes)
	_lumi_rules(native, classes)
	_eira_schedule_rules(native, classes)
	_lumi_schedule_rules(native, classes)
	_nao_rules(native, classes)
	_alden_rules(native, classes)
	_mino_rules(native, classes)
	_nao_schedule_rules(native, classes)
	_guard_rules()
	_orc_schedule_rules(native,classes)
	_riku_rules(native,classes)
	_riku_schedule_rules(native,classes)
	_cole_rules(native,classes)
	_haneul_rules(native,classes)
	_kira_rules(native,classes)
	print("W45_JOURNAL_QA COMPLETE checks=", checks, " errors=", errors)
	quit(0 if errors == 0 else 1)


func _test_elowen() -> void:
	var state := Bonds.migrate({}, ["acolyte"])
	var initial := state.duplicate(true)
	_check(not Hunt.begin(state, 1, "pay_cave", true) and not Hunt.begin(state, 1, "payon", false) and state == initial, "elowen_wrong_or_locked_map_rejected")
	_check(Hunt.begin(state, 1, "payon", true) and Bonds.hearts(state, Hunt.JOB) == 0, "elowen_begin_not_meeting")
	_check(not Hunt.kill(state, 1, "payon", "forest_wolf_1", "wolf") and not Hunt.turn_in(state, 1, "payon"), "elowen_no_kill_before_meeting")
	_check(Hunt.meet(state, 1, "payon") and Bonds.hearts(state, Hunt.JOB) == 1, "elowen_meet_one_heart")
	_check(not Hunt.kill(state, 1, "payon", "forest_wolf_1", "spore") and not Hunt.kill(state, 2, "payon", "forest_wolf_1", "wolf"), "elowen_wrong_monster_or_serial")
	_check(Hunt.kill(state, 1, "payon", "forest_wolf_1", "wolf") and not Hunt.kill(state, 1, "payon", "forest_wolf_1", "wolf"), "elowen_unique_kill")
	var snapshot := {Hunt.SNAPSHOT_KEY:{"schema":1,"serial":1,"stage":"payon","phase":"hunt","hero":{"class":"archer","offline_hp":40,"offline_downed":false,"offline_revive_t":0}}}
	_check(Hunt.snapshot_matches(state, snapshot, "payon"), "elowen_active_snapshot_matches")
	_check(Hunt.snapshot_matches(JSON.parse_string(JSON.stringify(state)), JSON.parse_string(JSON.stringify(snapshot)), "payon"), "elowen_snapshot_json_numeric_roundtrip")
	var wrong_snapshot := snapshot.duplicate(true)
	wrong_snapshot[Hunt.SNAPSHOT_KEY]["serial"] = 2
	_check(not Hunt.snapshot_matches(state, wrong_snapshot, "payon") and not Hunt.snapshot_matches(state, snapshot, "pay_cave"), "elowen_snapshot_wrong_serial_or_stage")
	wrong_snapshot = snapshot.duplicate(true)
	wrong_snapshot[Hunt.SNAPSHOT_KEY]["hero"]["class"] = "acolyte"
	_check(not Hunt.snapshot_matches(state, wrong_snapshot, "payon"), "elowen_snapshot_wrong_identity")
	wrong_snapshot = snapshot.duplicate(true)
	wrong_snapshot[Hunt.SNAPSHOT_KEY]["hero"]["offline_hp"] = 0
	_check(not Hunt.snapshot_matches(state, wrong_snapshot, "payon"), "elowen_snapshot_invalid_alive_hp")
	_check(Hunt.remaining(state).size() == 2 and not Hunt.remaining(state).has("forest_wolf_1"), "elowen_saved_kills_authoritative")
	_check(Hunt.abandon(state, 1, "payon") and Hunt.remaining(state).size() == 2 and not Hunt.begin(state, 1, "payon", true), "elowen_abandon_keeps_kills_blocks_replay")
	_check(Hunt.begin(state, 2, "payon", true) and Hunt.meet(state, 2, "payon"), "elowen_resume_next_forest_run")
	for token in Hunt.remaining(state):
		_check(Hunt.kill(state, 2, "payon", token, Hunt.TARGETS[0][token]), "elowen_forest_" + str(token))
	_check(Hunt.turn_in(state, 2, "payon") and Hunt.stage_for(state) == "pay_cave" and Bonds.hearts(state, Hunt.JOB) == 1 and Bonds.profile(state, Hunt.JOB).status == "quest", "elowen_forest_not_recruited")
	_check(not Hunt.begin(state, 3, "payon", true) and not Hunt.begin(state, 2, "pay_cave", true), "elowen_second_leg_requires_new_correct_run")
	var completed_snapshot := snapshot.duplicate(true)
	completed_snapshot[Hunt.SNAPSHOT_KEY]["serial"] = 2
	completed_snapshot[Hunt.SNAPSHOT_KEY]["phase"] = "chapter_done"
	_check(Hunt.snapshot_matches(state, completed_snapshot, "payon") and not Hunt.snapshot_matches(state, snapshot, "payon"), "elowen_completed_snapshot_no_old_hunt_replay")
	var save := {"settings":{Quest.KEY:state, Quest.LEGACY_FRIENDS:["acolyte"], "svv_offline_party":["acolyte"], "other":42}, "other_root":true}
	var old := state.duplicate(true)
	var receipt := Hunt.plan(save, state, "begin", 3, "pay_cave", true)
	_check(receipt.get("ok", false) and save.settings[Quest.KEY] == old and receipt.profile.settings.svv_offline_party == ["acolyte"], "elowen_plan_read_only")
	if not receipt.get("ok", false):
		return
	save = receipt.profile
	state = receipt.state
	_check(not Hunt.plan(save, old, "meet", 3, "pay_cave", true).get("ok", false), "elowen_stale_checkpoint_rejected")
	receipt = Hunt.plan(save, state, "meet", 3, "pay_cave", true)
	if not _check(receipt.get("ok", false), "elowen_second_meeting"):
		return
	save = receipt.profile
	state = receipt.state
	_check(not Hunt.plan(save, state, "turn_in", 3, "pay_cave", true).get("ok", false), "elowen_no_early_recruit")
	for token in Hunt.remaining(state):
		receipt = Hunt.plan(save, state, "kill", 3, "pay_cave", true, token, Hunt.TARGETS[1][token])
		if not _check(receipt.get("ok", false), "elowen_cave_" + str(token)):
			return
		save = receipt.profile
		state = receipt.state
	receipt = Hunt.plan(save, state, "turn_in", 3, "pay_cave", true)
	if not _check(receipt.get("ok", false), "elowen_second_turn_in"):
		return
	_check(receipt.profile.settings[Quest.LEGACY_FRIENDS] == ["acolyte", "archer"] and receipt.profile.settings.svv_offline_party == ["acolyte"] and receipt.profile.settings.other == 42 and receipt.profile.other_root and Bonds.hearts(receipt.state, Hunt.JOB) == 2, "elowen_atomic_recruit_preserves_mira_party")
	_check(not Hunt.plan(receipt.profile, receipt.state, "turn_in", 3, "pay_cave", true).get("ok", false), "elowen_no_duplicate_recruit")
	var corrupt: Dictionary = receipt.state.duplicate(true)
	corrupt[Hunt.KEY]["chapter"] = 1.5
	_check(Hunt.record(corrupt).is_empty(), "elowen_corrupt_record_rejected")


func _schedule_context(native: Dictionary, classes: Dictionary, stage: String) -> Dictionary:
	return {"stage":stage, "ordinary":true, "online":false, "unlocked":true, "exported":true,
		"hero_count":1, "companion_jobs":[], "stages":native, "classes":classes, "enabled_jobs":["acolyte", "archer"]}

func _schedule_profile(state: Dictionary, legacy: Array = [], old: Dictionary = {}) -> Dictionary:
	return {"settings":{Quest.KEY:state, Quest.LEGACY_FRIENDS:legacy, "svv_offline_party":[], "svv_friend_quests":old, "untouched":42}, "other_root":true}

func _test_retry(native: Dictionary, classes: Dictionary) -> void:
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	var ctx := _schedule_context(native,classes,"prontera")
	var first := Scheduler.plan_start(profile,state,1,ctx,99,0)
	if not _check(first.get("ok",false) and first.decision.job == "acolyte","retry_mira_first"):
		return
	state = first.state
	Bonds.complete_rescue(state,1,"acolyte")
	Bonds.accept_quest(state,"acolyte")
	Quest.start(state,1)
	Quest.record_kill(state,1,Quest.TOKENS[0])
	Quest.collect(state,1,Quest.TOKENS[0])
	profile = _schedule_profile(state)
	var ended := Scheduler.plan_finish(profile,state,1,"prontera",false)
	if not _check(ended.get("ok",false),"retry_mira_failed_finish"):
		return
	var saved: Dictionary = ended.state
	var all_hits := true
	for roll in range(100):
		var again := Scheduler.plan_start(ended.profile,saved,2,ctx,roll,0)
		all_hits = all_hits and again.get("ok",false) and again.get("decision",{}).get("job") == "acolyte" and Quest.bags(again.state) == 1 and Bonds.hearts(again.state,"acolyte") == 1
	_check(all_hits,"retry_mira_all_rolls_old_save_preserves_bag")
	var full := ctx.duplicate(true)
	full["hero_count"] = 4
	full["companion_jobs"] = ["mage","thief","merchant"]
	var blocked := Scheduler.plan_start(ended.profile,saved,2,full,99,0)
	_check(blocked.get("ok",false) and blocked.decision.job == "","retry_full_party_still_blocked")
	var other := Bonds.fresh()
	other["friends"]["swordsman"] = {"status":"quest","points":10}
	other["friends"]["merchant"] = {"status":"met","points":10}
	var bindings := {"swordsman":"orc","merchant":"orc","ninja":"orc"}
	var valid := {"orc":true}
	var draw := Bonds.begin_run(other,1,"orc",bindings,valid,99,0,true)
	var first_job: String = draw.get("job","")
	Bonds.finish_run(other,1,false)
	draw = Bonds.begin_run(other,2,"orc",bindings,valid,99,0,true)
	_check(first_job in ["swordsman","merchant"] and draw.get("job","") in ["swordsman","merchant"] and draw.get("job") != first_job,"retry_known_npcs_rotate")
	_check(Bonds.hearts(other,"ninja") == 0,"retry_unknown_npc_no_free_hearts")

func _test_scheduler(native: Dictionary, classes: Dictionary) -> void:
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	var ctx := _schedule_context(native, classes, "prontera")
	var initial: Dictionary = profile.duplicate(true)
	var receipt := Scheduler.plan_start(profile, state, 1, ctx, 99, 0)
	if not _check(receipt.get("ok", false) and receipt.get("decision", {}).get("job") == "acolyte" and receipt.get("status") == "new", "schedule_first_mira_guaranteed"):
		return
	_check(profile == initial and Bonds.hearts(receipt.state, "acolyte") == 0, "schedule_start_does_not_meet_or_mutate_input")
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_start(profile, state, 1, ctx, 0, 999)
	_check(receipt.get("status") == "existing" and not receipt.get("changed", true) and receipt.get("decision", {}).get("job") == "acolyte" and receipt.profile == profile, "schedule_resume_never_rerolls")
	_check(not Scheduler.plan_start(profile, state, 2, ctx, 0, 0).get("ok", false), "schedule_previous_active_blocks_new_serial")
	_check(not Scheduler.plan_finish(profile, state, 1, "payon", true).get("ok", false), "schedule_wrong_map_finish")
	receipt = Scheduler.plan_finish(profile, state, 1, "prontera", false)
	if not _check(receipt.get("ok", false) and receipt.state.misses.is_empty(), "schedule_abandon_no_pity"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Scheduler.plan_start(profile, state, 1, ctx, 0, 0).get("status") == "closed", "schedule_closed_run_no_respawn")
	_check(not Scheduler.plan_start(profile, Bonds.fresh(), 2, ctx, 0, 0).get("ok", false), "schedule_stale_profile_rejected")
	var legacy := ["acolyte"]
	state = Bonds.migrate({}, legacy)
	profile = _schedule_profile(state, legacy)
	ctx = _schedule_context(native, classes, "payon")
	ctx["enabled_jobs"].append("doram")
	_check(Scheduler.assignments(state, profile, ctx) == {"archer":"payon"}, "schedule_petless_doram_and_recruited_excluded")
	var rejected := ctx.duplicate(true)
	rejected["online"] = true
	_check(not Scheduler.plan_start(profile, state, 1, rejected, 0, 0).get("ok", false), "schedule_online_rejected")
	rejected = ctx.duplicate(true)
	rejected["ordinary"] = false
	_check(not Scheduler.plan_start(profile, state, 1, rejected, 0, 0).get("ok", false), "schedule_training_special_modes_rejected")
	rejected = ctx.duplicate(true)
	rejected["unlocked"] = false
	_check(not Scheduler.plan_start(profile, state, 1, rejected, 0, 0).get("ok", false), "schedule_locked_map_rejected")
	rejected = ctx.duplicate(true)
	rejected["exported"] = false
	_check(not Scheduler.plan_start(profile, state, 1, rejected, 0, 0).get("ok", false), "schedule_unexported_map_rejected")
	rejected = ctx.duplicate(true)
	rejected["stages"]["payon"]["map"] = "wrong_map"
	_check(not Scheduler.plan_start(profile, state, 1, rejected, 0, 0).get("ok", false), "schedule_native_map_drift_rejected")
	rejected = ctx.duplicate(true)
	rejected["classes"].erase("archer")
	_check(Scheduler.assignments(state, profile, rejected).is_empty(), "schedule_missing_native_class_excluded")
	rejected = ctx.duplicate(true)
	rejected["hero_count"] = 4
	rejected["companion_jobs"] = ["mage", "thief", "merchant"]
	receipt = Scheduler.plan_start(profile, state, 1, rejected, 0, 0)
	_check(receipt.get("ok", false) and receipt.get("decision", {}).get("job") == "" and receipt.state.active_run.eligible_rarities.is_empty(), "schedule_full_roster_no_encounter_or_pity")
	rejected = ctx.duplicate(true)
	rejected["hero_count"] = 2
	rejected["companion_jobs"] = ["archer"]
	_check(Scheduler.assignments(state, profile, rejected).is_empty(), "schedule_duplicate_guest_excluded")
	_check(Scheduler.assignments(state, _schedule_profile(state, legacy, {"archer":{"kills_at_start":0}}), ctx).is_empty(), "schedule_legacy_quest_preserved")
	# Test every possible roll, not just a lucky fixture. Unimplemented Doram
	# must not steal probability from Elowen; exactly 20 of 100 base rolls hit.
	var hits := 0
	for roll in range(100):
		var draw := Scheduler.plan_start(profile, state, 1, ctx, roll, 0)
		if draw.get("decision", {}).get("job") == "archer":
			hits += 1
	_check(hits == 20, "schedule_exact_base_normal_probability")
	receipt = Scheduler.plan_start(profile, state, 1, ctx, 99, 0)
	if not _check(receipt.get("ok", false) and receipt.get("decision", {}).get("job") == "", "schedule_no_encounter_valid_result"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_start(profile, state, 1, ctx, 0, 0)
	_check(receipt.get("decision", {}).get("job") == "" and receipt.get("status") == "existing", "schedule_miss_cannot_reload_for_hit")
	receipt = Scheduler.plan_finish(profile, state, 1, "payon", true)
	if not _check(receipt.get("ok", false) and receipt.state.misses.get("payon", {}).get("Normal") == 1 and not receipt.state.misses.has("prontera"), "schedule_qualified_miss_map_local_pity"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_finish(profile, state, 1, "payon", true)
	_check(receipt.get("ok", false) and not receipt.get("changed", true) and receipt.state.misses.payon.Normal == 1, "schedule_finish_replay_no_double_pity")
	receipt = Scheduler.plan_start(profile, state, 2, ctx, 20, 0)
	if not _check(receipt.get("ok", false) and receipt.get("decision", {}).get("job") == "archer" and Hunt.active(receipt.state, 2, "payon", false), "schedule_pity_expands_eligible_band"):
		return
	profile = receipt.profile
	state = receipt.state
	# Existing quest rules can adopt the preselected active run.
	_check(Hunt.meet(state, 2, "payon") and Hunt.record(state).get("chapter") == 0 and Bonds.hearts(state, "archer") == 1, "schedule_selected_elowen_adopts_existing_run")
	for token in Hunt.remaining(state):
		Hunt.kill(state, 2, "payon", token, Hunt.TARGETS[0][token])
	if not _check(Hunt.turn_in(state, 2, "payon") and Hunt.stage_for(state) == "pay_cave", "schedule_elowen_first_chapter_closes"):
		return
	profile = _schedule_profile(state, legacy)
	_check(Scheduler.plan_finish(profile, state, 2, "payon", true).get("status") == "closed" and state.misses.payon.Normal == 0, "schedule_quest_turn_in_no_second_pity_update")
	_check(Scheduler.plan_start(profile, state, 2, ctx, 0, 0).get("status") == "closed", "schedule_quest_turn_in_no_second_spawn")
	receipt = Scheduler.plan_start(profile, state, 3, ctx, 0, 0)
	_check(receipt.get("decision", {}).get("job") == "", "schedule_elowen_no_return_to_forest_after_chapter")
	ctx = _schedule_context(native, classes, "pay_cave")
	receipt = Scheduler.plan_start(profile, state, 3, ctx, 0, 0)
	_check(receipt.get("ok", false) and receipt.get("decision", {}).get("job") == "archer" and Hunt.active(receipt.state, 3, "pay_cave", false), "schedule_elowen_second_chapter_new_map")
	_check(receipt.profile.settings.untouched == 42 and receipt.profile.other_root and receipt.profile.settings.svv_offline_party.is_empty() and receipt.profile.settings[Quest.LEGACY_FRIENDS] == legacy, "schedule_preserves_other_profile_and_party")


func _eira_rules(native: Dictionary, classes: Dictionary) -> void:
	# Pure isolated fixture. No NPC, native inventory or gameplay mutation.
	var stages: Dictionary = native.duplicate(true)
	stages["pay_cave"]["unlock"] = "payon"
	stages["pay_cave"]["spawns"] = ["horong", "skeleton"]
	var monsters := {"horong":{"hp":100}, "skeleton":{"hp":100}}
	_check(Research.native_contract(stages, monsters), "eira_native_contract_fixture")
	var wrong: Dictionary = stages.duplicate(true)
	wrong["pay_cave"]["spawns"] = ["skeleton"]
	_check(not Research.native_contract(wrong, monsters), "eira_missing_native_target_rejected")
	wrong = stages.duplicate(true)
	wrong["pay_cave"]["unlock"] = "prontera"
	_check(not Research.native_contract(wrong, monsters), "eira_unlock_contract_drift")
	var state := Bonds.migrate({}, ["swordsman"])
	var ctx := _schedule_context(native, classes, "pay_cave")
	ctx["enabled_jobs"] = ["mage"]
	var profile := _schedule_profile(state, ["swordsman"])
	_check(Scheduler.assignments(state, profile, ctx) == {"mage":"pay_cave"}, "eira_enabled_only_in_scoped_scheduler")
	# Simulate a future preselected eligible run for rule tests only.
	var roll := Bonds.begin_run(state, 1, "pay_cave", {"mage":"pay_cave"}, {"pay_cave":true}, 0, 0, true)
	if not _check(roll.get("job") == "mage", "eira_fixture_selected"):
		return
	profile = _schedule_profile(state, ["swordsman"])
	profile["settings"]["svv_offline_party"] = ["swordsman"]
	profile["materials"] = {"fixture_item":7}
	var initial := profile.duplicate(true)
	_check(not Research.plan(profile, state, "kill", 1, "pay_cave", true, "eira_horong_1", "horong").get("ok", false), "eira_no_kill_before_meeting")
	_check(not Research.plan(profile, state, "collect", 1, "pay_cave", true, "eira_crystal_1").get("ok", false), "eira_no_item_before_meeting")
	_check(not Research.plan(profile, state, "meet", 1, "payon", true).get("ok", false), "eira_wrong_map_rejected")
	_check(not Research.plan(profile, state, "meet", 1, "pay_cave", false).get("ok", false), "eira_ineligible_encounter_rejected")
	var receipt := Research.plan(profile, state, "meet", 1, "pay_cave", true)
	if not _check(receipt.get("ok", false) and Bonds.hearts(receipt.state, "mage") == 1 and not receipt.profile.settings[Quest.LEGACY_FRIENDS].has("mage"), "eira_meet_one_heart_not_friend"):
		return
	_check(Quest.same(profile, initial), "eira_plans_do_not_mutate_input")
	profile = receipt.profile
	state = receipt.state
	_check(not Research.plan(profile, state, "meet", 1, "pay_cave", true).get("ok", false), "eira_meeting_replay_rejected")
	_check(not Research.plan(profile, state, "collect", 1, "pay_cave", true, "eira_horong_1").get("ok", false), "eira_kill_token_not_item")
	_check(not Research.plan(profile, state, "collect", 1, "pay_cave", true, "eira_crystal_1", "horong").get("ok", false), "eira_drop_not_crystal_interaction")
	_check(not Research.plan(profile, state, "kill", 1, "pay_cave", true, "eira_horong_1", "skeleton").get("ok", false), "eira_wrong_species_rejected")
	receipt = Research.plan(profile, state, "collect", 1, "pay_cave", true, "eira_crystal_1")
	if not _check(receipt.get("ok", false) and Research.remaining_reagents(receipt.state).size() == 1 and Research.remaining_targets(receipt.state).size() == 3, "eira_item_before_kills_valid"):
		return
	var stale := state.duplicate(true)
	profile = receipt.profile
	state = receipt.state
	_check(not Research.plan(profile, stale, "kill", 1, "pay_cave", true, "eira_horong_1", "horong").get("ok", false), "eira_stale_checkpoint_rejected")
	_check(not Research.plan(profile, state, "collect", 1, "pay_cave", true, "eira_crystal_1").get("ok", false), "eira_crystal_replay_rejected")
	receipt = Research.plan(profile, state, "kill", 1, "pay_cave", true, "eira_horong_1", "horong")
	if not _check(receipt.get("ok", false) and Research.remaining_targets(receipt.state).size() == 2 and Research.remaining_reagents(receipt.state).size() == 1, "eira_kill_and_items_independent"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Research.plan(profile, state, "kill", 1, "pay_cave", true, "eira_horong_1", "horong").get("ok", false), "eira_kill_replay_rejected")
	receipt = Research.plan(profile, state, "abandon", 1, "pay_cave", false)
	if not _check(receipt.get("ok", false) and receipt.state.active_run.is_empty() and receipt.state.misses.is_empty(), "eira_abandon_no_pity"):
		return
	profile = JSON.parse_string(JSON.stringify(receipt.profile))
	state = Bonds.migrate(profile.settings[Quest.KEY], profile.settings[Quest.LEGACY_FRIENDS])
	_check(Research.remaining_targets(state).size() == 2 and Research.remaining_reagents(state).size() == 1, "eira_partial_progress_survives_reload")
	_check(not Research.plan(profile, state, "collect", 1, "pay_cave", true, "eira_crystal_2").get("ok", false), "eira_closed_serial_cannot_collect")
	roll = Bonds.begin_run(state, 2, "pay_cave", {"mage":"pay_cave"}, {"pay_cave":true}, 0, 0, true)
	if not _check(roll.get("job") == "mage", "eira_new_adventure_fixture"):
		return
	profile.settings[Quest.KEY] = state.duplicate(true)
	receipt = Research.plan(profile, state, "meet", 2, "pay_cave", true)
	if not _check(receipt.get("ok", false) and Bonds.hearts(receipt.state, "mage") == 1 and Research.remaining_targets(receipt.state).size() == 2, "eira_reencounter_preserves_progress"):
		return
	profile = receipt.profile
	state = receipt.state
	for token in Research.remaining_targets(state):
		receipt = Research.plan(profile, state, "kill", 2, "pay_cave", true, token, Research.TARGETS[token])
		if not _check(receipt.get("ok", false), "eira_remaining_native_target_" + str(token)):
			return
		profile = receipt.profile
		state = receipt.state
	_check(not Research.ready(state, 2, "pay_cave") and not Research.plan(profile, state, "turn_in", 2, "pay_cave", true).get("ok", false), "eira_all_kills_missing_item_cannot_recruit")
	receipt = Research.plan(profile, state, "collect", 2, "pay_cave", true, "eira_crystal_2")
	if not _check(receipt.get("ok", false) and Research.ready(receipt.state, 2, "pay_cave"), "eira_all_objectives_ready"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Research.plan(profile, state, "turn_in", 2, "pay_cave", true)
	if not _check(receipt.get("ok", false) and receipt.profile.settings[Quest.LEGACY_FRIENDS].has("mage") and Bonds.hearts(receipt.state, "mage") == 2 and Research.record(receipt.state).get("delivered") == true and Research.record(receipt.state).get("collected", []).is_empty(), "eira_atomic_recruit_consumes_quest_crystals"):
		return
	_check(receipt.profile.settings.svv_offline_party == ["swordsman"] and Quest.same(receipt.profile.materials, initial.materials), "eira_preserves_saved_party_and_native_inventory")
	_check(not Research.plan(receipt.profile, receipt.state, "turn_in", 2, "pay_cave", true).get("ok", false), "eira_turn_in_no_duplicate_friend")
	_check(Research.detail(receipt.state).contains("Đã hoàn thành"), "eira_completed_journal_text")
	var broken: Dictionary = state.duplicate(true)
	broken[Research.KEY]["collected"] = ["eira_crystal_1", "eira_crystal_1"]
	_check(Research.record(broken).is_empty(), "eira_malformed_duplicate_record_rejected")


func _lumi_rules(native: Dictionary, classes: Dictionary) -> void:
	var stages: Dictionary = native.duplicate(true)
	stages["payon"]["unlock"] = "prontera"
	stages["payon"]["spawns"] = ["wolf", "spore"]
	var monsters := {"wolf":{"hp":100}, "spore":{"hp":80}}
	_check(Rescue.native_map_contract(stages, monsters), "lumi_native_map_contract_fixture")
	var wrong: Dictionary = stages.duplicate(true)
	wrong["payon"]["spawns"] = ["wolf"]
	_check(not Rescue.native_map_contract(wrong, monsters), "lumi_wrong_target_contract_rejected")
	var state := Bonds.migrate({}, ["swordsman"])
	var profile := _schedule_profile(state, ["swordsman"])
	var ctx := _schedule_context(native, classes, "payon")
	ctx["enabled_jobs"] = ["doram"]
	_check(Scheduler.assignments(state, profile, ctx).is_empty(), "lumi_scheduler_missing_pet_excluded")
	var hits := 0
	for roll in range(100):
		var copy: Dictionary = state.duplicate(true)
		var choice := Bonds.begin_run(copy, 1, "payon", {"doram":"payon"}, {"payon":true}, roll, 0, true)
		if choice.get("job") == "doram":
			hits += 1
	_check(hits == 2, "lumi_ultra_rare_base_two_percent")
	var roll := Bonds.begin_run(state, 1, "payon", {"doram":"payon"}, {"payon":true}, 0, 0, true)
	if not _check(roll.get("job") == "doram", "lumi_fixture_selected"):
		return
	profile = _schedule_profile(state, ["swordsman"])
	profile["settings"]["svv_offline_party"] = ["swordsman"]
	# Explicit synthetic fixture, not an assertion about the native pet schema.
	profile["fixture_pets"] = {"sample_owned_pet":{"owned":true,"level":3}}
	profile["materials"] = {"sample_native_material":4}
	var original := profile.duplicate(true)
	var pet := {"verified_native":true,"pet_id":"sample_owned_pet","owned":true,"active":true,"alive":true,"serial":1,"stage":"payon"}
	for key in ["verified_native", "owned", "active", "alive"]:
		var missing: Dictionary = pet.duplicate(true)
		missing[key] = false
		_check(not Rescue.pet_ready(missing, 1, "payon") and not Rescue.plan(profile, state, "meet", 1, "payon", true, missing).get("ok", false), "lumi_pet_gate_" + key)
	var stale_pet: Dictionary = pet.duplicate(true)
	stale_pet["serial"] = 99
	_check(not Rescue.pet_ready(stale_pet, 1, "payon"), "lumi_pet_other_serial_rejected")
	stale_pet = pet.duplicate(true)
	stale_pet["stage"] = "pay_cave"
	_check(not Rescue.pet_ready(stale_pet, 1, "payon"), "lumi_pet_other_map_rejected")
	stale_pet = pet.duplicate(true)
	stale_pet["pet_id"] = ""
	_check(not Rescue.pet_ready(stale_pet, 1, "payon"), "lumi_pet_empty_id_rejected")
	_check(not Rescue.plan(profile, state, "meet", 1, "payon", true, {}).get("ok", false), "lumi_no_pet_no_meeting")
	_check(not Rescue.plan(profile, state, "meet", 1, "payon", false, pet).get("ok", false), "lumi_ineligible_map")
	_check(not Rescue.plan(profile, state, "kill", 1, "payon", true, pet, "lumi_wolf_1", "wolf").get("ok", false), "lumi_no_objective_before_meeting")
	var receipt := Rescue.plan(profile, state, "meet", 1, "payon", true, pet)
	if not _check(receipt.get("ok", false) and Bonds.hearts(receipt.state, "doram") == 1 and not receipt.profile.settings[Quest.LEGACY_FRIENDS].has("doram"), "lumi_pet_meeting_one_heart"):
		return
	_check(Quest.same(profile, original), "lumi_plan_input_immutable")
	profile = receipt.profile
	state = receipt.state
	_check(not Rescue.plan(profile, state, "collect", 1, "payon", true, {}, "lumi_herb_1").get("ok", false), "lumi_pet_missing_pauses_pickup")
	_check(not Rescue.plan(profile, state, "kill", 1, "payon", true, {}, "lumi_wolf_1", "wolf").get("ok", false), "lumi_pet_missing_pauses_kill_credit")
	_check(not Rescue.plan(profile, state, "kill", 1, "payon", true, pet, "lumi_wolf_1", "spore").get("ok", false), "lumi_wrong_species_no_credit")
	receipt = Rescue.plan(profile, state, "collect", 1, "payon", true, pet, "lumi_herb_1")
	if not _check(receipt.get("ok", false) and Rescue.remaining_herbs(receipt.state).size() == 1 and Rescue.remaining_targets(receipt.state).size() == 3, "lumi_independent_herb_credit"):
		return
	var stale := state.duplicate(true)
	profile = receipt.profile
	state = receipt.state
	_check(not Rescue.plan(profile, stale, "kill", 1, "payon", true, pet, "lumi_wolf_1", "wolf").get("ok", false), "lumi_stale_transaction_rejected")
	_check(not Rescue.plan(profile, state, "collect", 1, "payon", true, pet, "lumi_herb_1").get("ok", false), "lumi_duplicate_herb_rejected")
	receipt = Rescue.plan(profile, state, "kill", 1, "payon", true, pet, "lumi_wolf_1", "wolf")
	if not _check(receipt.get("ok", false) and Rescue.remaining_targets(receipt.state).size() == 2, "lumi_valid_kill"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Rescue.plan(profile, state, "kill", 1, "payon", true, pet, "lumi_wolf_1", "wolf").get("ok", false), "lumi_duplicate_kill_rejected")
	receipt = Rescue.plan(profile, state, "abandon", 1, "payon", false, {})
	if not _check(receipt.get("ok", false) and receipt.state.active_run.is_empty() and receipt.state.misses.is_empty(), "lumi_abandon_without_pet_no_pity"):
		return
	profile = JSON.parse_string(JSON.stringify(receipt.profile))
	state = Bonds.migrate(profile.settings[Quest.KEY], profile.settings[Quest.LEGACY_FRIENDS])
	_check(Rescue.remaining_herbs(state).size() == 1 and Rescue.remaining_targets(state).size() == 2, "lumi_partial_progress_survives_json_reload")
	_check(not Rescue.plan(profile, state, "collect", 1, "payon", true, pet, "lumi_herb_2").get("ok", false), "lumi_closed_serial_rejected")
	roll = Bonds.begin_run(state, 2, "payon", {"doram":"payon"}, {"payon":true}, 0, 0, true)
	if not _check(roll.get("job") == "doram", "lumi_new_run_fixture_selected"):
		return
	profile.settings[Quest.KEY] = state.duplicate(true)
	_check(not Rescue.plan(profile, state, "meet", 2, "payon", true, pet).get("ok", false), "lumi_old_pet_evidence_no_new_meeting")
	pet["serial"] = 2
	receipt = Rescue.plan(profile, state, "meet", 2, "payon", true, pet)
	if not _check(receipt.get("ok", false) and Bonds.hearts(receipt.state, "doram") == 1 and Rescue.remaining_targets(receipt.state).size() == 2, "lumi_reencounter_preserves_partial_progress"):
		return
	profile = receipt.profile
	state = receipt.state
	for token in Rescue.remaining_targets(state):
		receipt = Rescue.plan(profile, state, "kill", 2, "payon", true, pet, token, Rescue.TARGETS[token])
		if not _check(receipt.get("ok", false), "lumi_remaining_target_" + str(token)):
			return
		profile = receipt.profile
		state = receipt.state
	_check(not Rescue.ready(state, 2, "payon", pet), "lumi_all_kills_missing_herb")
	receipt = Rescue.plan(profile, state, "collect", 2, "payon", true, pet, "lumi_herb_2")
	if not _check(receipt.get("ok", false) and Rescue.ready(receipt.state, 2, "payon", pet), "lumi_all_objectives_with_pet_ready"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Rescue.plan(profile, state, "turn_in", 2, "payon", true, {}).get("ok", false), "lumi_complete_items_kills_still_needs_pet")
	receipt = Rescue.plan(profile, state, "turn_in", 2, "payon", true, pet)
	if not _check(receipt.get("ok", false) and Bonds.hearts(receipt.state, "doram") == 2 and receipt.profile.settings[Quest.LEGACY_FRIENDS].has("doram") and Rescue.record(receipt.state).get("rescued") == true and Rescue.record(receipt.state).get("herbs", []).is_empty(), "lumi_rescue_turn_in_two_hearts"):
		return
	_check(Quest.same(receipt.profile.fixture_pets, original.fixture_pets) and Quest.same(receipt.profile.materials, original.materials) and receipt.profile.settings.svv_offline_party == ["swordsman"], "lumi_never_consumes_pet_inventory_or_roster")
	_check(not Rescue.plan(receipt.profile, receipt.state, "turn_in", 2, "payon", true, pet).get("ok", false), "lumi_turn_in_replay_rejected")
	_check(Rescue.detail(receipt.state).contains("Đã hoàn thành"), "lumi_completion_journal_text")
	var broken: Dictionary = receipt.state.duplicate(true)
	broken[Rescue.KEY]["rescued"] = false
	_check(Rescue.record(broken).is_empty(), "lumi_corrupt_rescue_record_rejected")


func _eira_schedule_rules(native: Dictionary, classes: Dictionary) -> void:
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	var ctx := _schedule_context(native, classes, "pay_cave")
	ctx["enabled_jobs"] = ["acolyte", "archer", "mage"]
	var locked := ctx.duplicate(true)
	locked["unlocked"] = false
	_check(not Scheduler.plan_start(profile, state, 1, locked, 0, 0).get("ok", false), "eira_schedule_native_locked_map_rejected")
	var disabled := ctx.duplicate(true)
	disabled["enabled_jobs"] = ["acolyte", "archer"]
	_check(not Scheduler.assignments(state, profile, disabled).has("mage"), "eira_schedule_unavailable_contract_excluded")
	var old := _schedule_profile(state, [], {"mage":{"kills_at_start":0,"runs_at_start":0}})
	_check(not Scheduler.assignments(state, old, ctx).has("mage"), "eira_schedule_preserves_legacy_pending")
	var duplicate := ctx.duplicate(true)
	duplicate["hero_count"] = 2
	duplicate["companion_jobs"] = ["mage"]
	_check(not Scheduler.assignments(state, profile, duplicate).has("mage"), "eira_schedule_no_duplicate_companion")
	var hits := 0
	for roll in range(100):
		var draw := Scheduler.plan_start(profile, state, 1, ctx, roll, 0)
		if draw.get("decision", {}).get("job") == "mage":
			hits += 1
	_check(hits == 20, "eira_schedule_exact_normal_probability")
	var receipt := Scheduler.plan_start(profile, state, 1, ctx, 0, 0)
	if not _check(receipt.get("ok", false) and receipt.decision.job == "mage" and receipt.state.has(Research.KEY) and receipt.state.active_run.scheduler_version == 1, "eira_schedule_preselect_and_initialize"):
		return
	profile = receipt.profile
	state = receipt.state
	var durable: Dictionary = receipt.decision.duplicate(true)
	receipt = Scheduler.plan_start(profile, state, 1, ctx, 99, 999)
	_check(receipt.get("status") == "existing" and Quest.same(receipt.decision, durable), "eira_schedule_resume_never_rerolls")
	receipt = Research.plan(profile, state, "meet", 1, "pay_cave", true)
	if not _check(receipt.get("ok", false) and Bonds.hearts(receipt.state, "mage") == 1, "eira_schedule_meet_existing_decision"):
		return
	profile = receipt.profile
	state = receipt.state
	var info := {"name":"Eira","rarity":"Normal","role":"Pháp Sư"}
	var row := Journal.entry("mage", info, "Pháp Sư", state, Catalog.resolve(native), [], [], {}, {}, ctx.enabled_jobs)
	_check(row.detail.contains("Tinh thể ma lực: 0/2") and row.detail.contains("Quái nhiệm vụ: 0/3") and row.hearts == 1, "eira_schedule_journal_objective_detail")
	receipt = Research.plan(profile, state, "collect", 1, "pay_cave", true, "eira_crystal_1")
	if not _check(receipt.get("ok", false), "eira_schedule_real_rule_pickup"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_finish(profile, state, 1, "pay_cave", false)
	if not _check(receipt.get("ok", false) and receipt.state.misses.is_empty() and Research.remaining_reagents(receipt.state).size() == 1, "eira_schedule_abandon_preserves_progress"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_start(profile, state, 2, ctx, 0, 0)
	if not _check(receipt.get("ok", false) and receipt.decision.job == "mage" and Research.remaining_reagents(receipt.state).size() == 1, "eira_schedule_new_run_keeps_crystal"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Research.plan(profile, state, "meet", 2, "pay_cave", true)
	if not _check(receipt.get("ok", false), "eira_schedule_reencounter"):
		return
	profile = receipt.profile
	state = receipt.state
	for token in Research.remaining_targets(state):
		receipt = Research.plan(profile, state, "kill", 2, "pay_cave", true, token, Research.TARGETS[token])
		if not _check(receipt.get("ok", false), "eira_schedule_target_" + str(token)):
			return
		profile = receipt.profile
		state = receipt.state
	receipt = Research.plan(profile, state, "collect", 2, "pay_cave", true, "eira_crystal_2")
	if not _check(receipt.get("ok", false), "eira_schedule_final_crystal"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Research.plan(profile, state, "turn_in", 2, "pay_cave", true)
	if not _check(receipt.get("ok", false) and receipt.profile.settings[Quest.LEGACY_FRIENDS].has("mage"), "eira_schedule_recruitment"):
		return
	profile = receipt.profile
	state = receipt.state
	var closed := Scheduler.plan_finish(profile, state, 2, "pay_cave", true)
	_check(closed.get("status") == "closed" and not closed.get("changed", true), "eira_schedule_no_double_finish")
	_check(not Scheduler.assignments(state, profile, ctx).has("mage"), "eira_schedule_recruited_excluded")
	row = Journal.entry("mage", info, "Pháp Sư", state, Catalog.resolve(native), ["mage"], [], {}, {}, ctx.enabled_jobs)
	_check(row.detail.contains("Đã hoàn thành Thí nghiệm dang dở.") and row.action == "party", "eira_completed_journal_invitable")
	# A second-chapter Elowen is counted at her current destination once.
	var hunt_state := Bonds.fresh()
	if not _check(Hunt.begin(hunt_state, 1, "payon", true) and Hunt.meet(hunt_state, 1, "payon"), "journal_elowen_map_change_fixture"):
		return
	for token in Hunt.remaining(hunt_state):
		Hunt.kill(hunt_state, 1, "payon", token, Hunt.TARGETS[0][token])
	if not _check(Hunt.turn_in(hunt_state, 1, "payon"), "journal_elowen_chapter_one_complete"):
		return
	var moved := Journal.entry("archer", {"name":"Elowen"}, "Cung Thủ", hunt_state, Catalog.resolve(native), [], [], {}, {}, ["archer"])
	_check(moved.stage == "pay_cave" and moved.location == "Payon Cave" and Journal.map_counts([moved], "payon").total == 0 and Journal.map_counts([moved], "pay_cave").total == 1, "journal_elowen_destination_moves_without_duplicate")


func _lumi_schedule_rules(native: Dictionary, classes: Dictionary) -> void:
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	var ctx := _schedule_context(native, classes, "payon")
	ctx["enabled_jobs"] = ["archer", "doram"]
	ctx["run_serial"] = 1
	var pet := {"verified_native":true,"pet_id":"fixture_pet","owned":true,"active":true,"alive":true,"serial":1,"stage":"payon"}
	_check(Scheduler.assignments(state, profile, ctx) == {"archer":"payon"}, "lumi_scheduler_without_pet_preserves_archer")
	var no_pet := Scheduler.plan_start(profile, state, 1, ctx, 99, 0)
	_check(no_pet.get("ok", false) and no_pet.state.active_run.eligible_rarities == ["Normal"], "lumi_scheduler_no_pet_no_ultra_pity_eligibility")
	var miss := Scheduler.plan_finish(no_pet.profile, no_pet.state, 1, "payon", true)
	_check(miss.get("ok", false) and not miss.state.misses.payon.has("Ultra Rare"), "lumi_scheduler_no_pet_no_ultra_pity")
	ctx["pet_evidence"] = pet
	_check(Scheduler.assignments(state, profile, ctx).get("doram") == "payon", "lumi_scheduler_verified_pet_eligible")
	var hits := {"doram":0,"archer":0,"":0}
	for roll in range(100):
		var draw := Scheduler.plan_start(profile, state, 1, ctx, roll, 0)
		var job: String = str(draw.get("decision", {}).get("job", "invalid"))
		if hits.has(job):
			hits[job] += 1
	_check(hits == {"doram":2,"archer":20,"":78}, "lumi_scheduler_disjoint_two_percent_preserves_archer")
	var stale := ctx.duplicate(true)
	stale["pet_evidence"]["serial"] = 99
	_check(Scheduler.plan_start(profile, state, 1, stale, 0, 0).decision.job == "archer", "lumi_scheduler_stale_pet_serial_rejected")
	var other_map := ctx.duplicate(true)
	other_map["stage"] = "pay_cave"
	_check(not Scheduler.assignments(state, profile, other_map).has("doram"), "lumi_scheduler_pet_wrong_map_rejected")
	var duplicate := ctx.duplicate(true)
	duplicate["hero_count"] = 2
	duplicate["companion_jobs"] = ["doram"]
	_check(not Scheduler.assignments(state, profile, duplicate).has("doram"), "lumi_scheduler_duplicate_guest_excluded")
	_check(not Scheduler.assignments(state, _schedule_profile(state, [], {"doram":{"kills_at_start":0,"runs_at_start":0}}), ctx).has("doram"), "lumi_scheduler_legacy_pending_preserved")
	var receipt := Scheduler.plan_start(profile, state, 1, ctx, 0, 0)
	if not _check(receipt.get("ok", false) and receipt.decision.job == "doram" and receipt.state.has(Rescue.KEY) and receipt.state.active_run.scheduler_version == 1, "lumi_scheduler_selects_durable_quest"):
		return
	profile = receipt.profile
	state = receipt.state
	var durable: Dictionary = receipt.decision.duplicate(true)
	var missing := ctx.duplicate(true)
	missing.erase("pet_evidence")
	receipt = Scheduler.plan_start(profile, state, 1, missing, 99, 100)
	_check(receipt.get("status") == "existing" and Quest.same(receipt.decision, durable), "lumi_scheduler_resume_never_rerolls_without_pet")
	_check(not Rescue.plan(profile, state, "meet", 1, "payon", true, {}).get("ok", false), "lumi_scheduler_meet_still_requires_pet")
	receipt = Rescue.plan(profile, state, "meet", 1, "payon", true, pet)
	if not _check(receipt.get("ok", false) and Bonds.hearts(receipt.state, "doram") == 1, "lumi_scheduler_meet_adopts_run"):
		return
	profile = receipt.profile
	state = receipt.state
	var info := {"name":"Lumi","rarity":"Ultra Rare","role":"Doram"}
	var row := Journal.entry("doram", info, "Doram", state, Catalog.resolve(native), [], [], {}, {}, ctx.enabled_jobs)
	_check(row.detail.contains("Thảo dược: 0/2") and row.detail.contains("Thú cưng cần đang đồng hành") and row.hearts == 1, "lumi_scheduler_journal_actual_progress")
	receipt = Rescue.plan(profile, state, "collect", 1, "payon", true, pet, "lumi_herb_1")
	if not _check(receipt.get("ok", false), "lumi_scheduler_collect"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_finish(profile, state, 1, "payon", false)
	if not _check(receipt.get("ok", false) and receipt.state.misses.is_empty() and Rescue.remaining_herbs(receipt.state).size() == 1, "lumi_scheduler_abandon_keeps_progress_without_pity"):
		return
	profile = receipt.profile
	state = receipt.state
	pet["serial"] = 2
	ctx["pet_evidence"] = pet
	ctx["run_serial"] = 2
	receipt = Scheduler.plan_start(profile, state, 2, ctx, 0, 0)
	if not _check(receipt.get("ok", false) and receipt.decision.job == "doram" and Rescue.remaining_herbs(receipt.state).size() == 1, "lumi_scheduler_new_run_keeps_herb"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Rescue.plan(profile, state, "meet", 2, "payon", true, pet)
	if not _check(receipt.get("ok", false), "lumi_scheduler_reencounter"):
		return
	profile = receipt.profile
	state = receipt.state
	for token in Rescue.remaining_targets(state):
		receipt = Rescue.plan(profile, state, "kill", 2, "payon", true, pet, token, Rescue.TARGETS[token])
		if not _check(receipt.get("ok", false), "lumi_scheduler_target_" + str(token)):
			return
		profile = receipt.profile
		state = receipt.state
	receipt = Rescue.plan(profile, state, "collect", 2, "payon", true, pet, "lumi_herb_2")
	if not _check(receipt.get("ok", false), "lumi_scheduler_final_herb"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Rescue.plan(profile, state, "turn_in", 2, "payon", true, pet)
	if not _check(receipt.get("ok", false) and receipt.profile.settings[Quest.LEGACY_FRIENDS].has("doram"), "lumi_scheduler_real_rule_recruitment"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Scheduler.plan_finish(profile, state, 2, "payon", true).get("status") == "closed", "lumi_scheduler_no_double_finish")
	_check(not Scheduler.assignments(state, profile, ctx).has("doram"), "lumi_scheduler_recruited_excluded")
	row = Journal.entry("doram", info, "Doram", state, Catalog.resolve(native), ["doram"], [], {}, {}, ctx.enabled_jobs)
	_check(row.detail.contains("Đã hoàn thành Cứu lấy Cục Bông.") and row.action == "party", "lumi_scheduler_journal_recruited_invitable")


func _nao_sample(tracker, serial: int, guest_id: int, player_at: Vector3, guest_at: Vector3, alive: bool = true, ordinary: bool = true, delta: float = 0.25) -> Dictionary:
	var evidence: Dictionary = {}
	for i in 8:
		evidence = tracker.sample(serial, guest_id, "prontera", player_at, guest_at, true, alive, ordinary, delta)
	return evidence

func _nao_rules(native: Dictionary, classes: Dictionary) -> void:
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	profile["materials"] = {"fixture_material":7}
	profile["settings"]["svv_offline_party"] = ["mage"]
	var original: Dictionary = profile.duplicate(true)
	var origin := Vector3.ZERO
	var p1 := Vector3(8, 0, 0)
	var p2 := Vector3(16, 0, 0)
	var p3 := Vector3(24, 0, 0)
	var actual_classes: Dictionary = classes.duplicate(true)
	actual_classes.erase("novice")
	actual_classes[Escort.NATIVE_JOB] = {"name":"Super Novice"}
	_check(Escort.native_contract(native, actual_classes), "nao_map_class_contract")
	_check(not Escort.native_contract(native, classes), "nao_placeholder_not_native_class")
	_check(Catalog.native_job("novice") == Escort.NATIVE_JOB and Catalog.native_job("mage") == "mage", "nao_stable_profile_native_mapping")
	var missing := actual_classes.duplicate(true)
	missing.erase(Escort.NATIVE_JOB)
	_check(not Escort.native_contract(native, missing), "nao_missing_class_rejected")
	_check(EscortTracker.route_valid(origin, [p1, p2, p3]), "nao_sequential_route_valid")
	_check(not EscortTracker.route_valid(origin, [p1, p1, p3]), "nao_duplicate_route_points_rejected")
	_check(not EscortTracker.route_valid(origin, [p1, origin]), "nao_route_cannot_double_back_to_origin")
	_check(not EscortTracker.route_valid(origin, [Vector3(1,0,0)]), "nao_route_too_close_rejected")
	_check(not EscortTracker.route_valid(origin, [Vector3(100,0,0)]), "nao_route_unreachable_spacing_rejected")
	_check(not EscortTracker.route_valid(origin, [Vector3(INF,0,0)]), "nao_nonfinite_route_rejected")
	var ctx := _schedule_context(native, classes, "prontera")
	ctx["enabled_jobs"] = ["novice"]
	_check(not Scheduler.assignments(state, profile, ctx).has("novice"), "nao_placeholder_class_not_scheduled")
	var tracker = EscortTracker.new()
	_check(not tracker.bind(1, 11, Escort.WAYPOINTS[0], p1, false), "nao_unverified_walkability_rejected")
	_check(tracker.bind(1, 11, Escort.WAYPOINTS[0], p1, true), "nao_bind_live_guest_and_point")
	_check(_nao_sample(tracker, 1, 11, p1, origin).is_empty(), "nao_player_arrival_alone_no_credit")
	_check(_nao_sample(tracker, 1, 11, origin, p1).is_empty(), "nao_guest_arrival_alone_no_credit")
	_check(_nao_sample(tracker, 1, 12, p1, p1).is_empty(), "nao_wrong_guest_instance_rejected")
	_check(_nao_sample(tracker, 2, 11, p1, p1).is_empty(), "nao_wrong_run_sample_rejected")
	_check(_nao_sample(tracker, 1, 11, p1, p1, false).is_empty(), "nao_downed_guest_no_credit")
	_check(_nao_sample(tracker, 1, 11, p1, p1, true, false).is_empty(), "nao_paused_or_special_mode_no_credit")
	_check(tracker.sample(1,11,"payon",p1,p1,true,true,true,0.25).is_empty(), "nao_wrong_map_sample")
	_check(tracker.sample(1,11,"prontera",p1,p1,false,true,true,0.25).is_empty(), "nao_downed_player_no_credit")
	_check(tracker.sample(1,11,"prontera",p1,p1,true,true,true,2.0).is_empty(), "nao_single_large_delta_no_credit")
	_check(tracker.sample(1,11,"prontera",Vector3(NAN,0,0),p1,true,true,true,0.25).is_empty(), "nao_invalid_position_no_credit")
	for i in 7:
		tracker.sample(1,11,"prontera",p1,p1,true,true,true,0.25)
	_check(is_equal_approx(tracker.hold, 1.75), "nao_continuous_hold_just_under_threshold")
	tracker.sample(1,11,"prontera",p1,origin,true,true,true,0.25)
	_check(tracker.hold == 0.0, "nao_leaving_resets_hold")
	var evidence := _nao_sample(tracker, 1, 11, p1, p1)
	_check(Escort.arrival_ready(evidence, 1, "prontera", Escort.WAYPOINTS[0]), "nao_both_alive_two_seconds_credit")
	var formation: Dictionary = evidence.duplicate(true)
	formation["guest_distance"] = 5.5
	_check(Escort.arrival_ready(formation,1,"prontera",Escort.WAYPOINTS[0]), "nao_native_formation_distance_allowed")
	formation["guest_distance"] = 7.01
	_check(not Escort.arrival_ready(formation,1,"prontera",Escort.WAYPOINTS[0]), "nao_guest_beyond_leash_rejected")
	formation["guest_distance"] = 5.5
	formation["player_distance"] = 3.01
	_check(not Escort.arrival_ready(formation,1,"prontera",Escort.WAYPOINTS[0]), "nao_player_ring_not_relaxed")
	var bad := evidence.duplicate(true)
	bad["guest_distance"] = -1.0
	_check(not Escort.arrival_ready(bad, 1, "prontera", Escort.WAYPOINTS[0]), "nao_negative_distance_rejected")
	bad = evidence.duplicate(true)
	bad["hold_seconds"] = INF
	_check(not Escort.arrival_ready(bad, 1, "prontera", Escort.WAYPOINTS[0]), "nao_nonfinite_hold_rejected")
	var receipt := Escort.plan(profile, state, "begin_fixture", 1, "prontera", true)
	if not _check(receipt.get("ok",false) and receipt.state.active_run.job == "novice", "nao_direct_fixture_selection"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Escort.plan(profile,state,"arrive",1,"prontera",true,Escort.WAYPOINTS[0],evidence).get("ok",false), "nao_no_credit_before_meet")
	_check(not Escort.plan(profile,state,"meet",1,"payon",true).get("ok",false), "nao_wrong_map_meet")
	receipt = Escort.plan(profile,state,"meet",1,"prontera",true)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,"novice") == 1 and not receipt.profile.settings[Quest.LEGACY_FRIENDS].has("novice"), "nao_meeting_one_heart_not_friend"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Escort.plan(profile,state,"meet",1,"prontera",true).get("ok",false), "nao_repeated_meeting_rejected")
	bad = evidence.duplicate(true)
	bad["token"] = Escort.WAYPOINTS[2]
	_check(not Escort.plan(profile,state,"arrive",1,"prontera",true,Escort.WAYPOINTS[2],bad).get("ok",false), "nao_no_skipping_to_final_point")
	_check(not Escort.plan(profile,state,"arrive",1,"prontera",false,Escort.WAYPOINTS[0],evidence).get("ok",false), "nao_ineligible_run_cannot_arrive")
	var before: Dictionary = profile.duplicate(true)
	receipt = Escort.plan(profile,state,"arrive",1,"prontera",true,Escort.WAYPOINTS[0],evidence)
	if not _check(receipt.get("ok",false) and Escort.remaining(receipt.state).size() == 2 and not receipt.profile.settings[Quest.LEGACY_FRIENDS].has("novice"), "nao_first_point_atomic_progress"):
		return
	_check(Quest.same(profile,before), "nao_planner_does_not_mutate_input")
	profile = receipt.profile
	state = receipt.state
	_check(not Escort.plan(profile,state,"arrive",1,"prontera",true,Escort.WAYPOINTS[0],evidence).get("ok",false), "nao_replayed_waypoint_no_credit")
	var info := {"name":"Nao","rarity":"Normal","role":"Tân Binh"}
	var row := Journal.entry("novice",info,"Tân Binh",state,Catalog.resolve(native),[],[],{},{},[])
	_check(row.detail.contains("Điểm tập kết: 1/3") and row.hearts == 1 and row.action == "wait", "nao_journal_real_progress")
	receipt = Escort.plan(profile,state,"abandon",1,"prontera",false)
	if not _check(receipt.get("ok",false) and receipt.state.misses.is_empty() and Escort.remaining(receipt.state).size() == 2, "nao_abandon_keeps_waypoint_no_pity"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Escort.plan(profile,state,"begin_fixture",2,"prontera",true)
	if not _check(receipt.get("ok",false), "nao_next_run_begin"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Escort.plan(profile,state,"meet",2,"prontera",true)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,"novice") == 1 and Escort.next_waypoint(receipt.state) == Escort.WAYPOINTS[1], "nao_reencounter_preserves_first_point"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Escort.plan(profile,state,"arrive",2,"prontera",true,Escort.WAYPOINTS[1],evidence).get("ok",false), "nao_old_run_evidence_rejected")
	_check(tracker.bind(2,22,Escort.WAYPOINTS[1],p2,true) and tracker.hold == 0.0, "nao_resume_or_rebind_no_saved_hold")
	evidence = _nao_sample(tracker,2,22,p2,p2)
	receipt = Escort.plan(profile,state,"arrive",2,"prontera",true,Escort.WAYPOINTS[1],evidence)
	if not _check(receipt.get("ok",false) and Escort.remaining(receipt.state).size() == 1, "nao_second_safe_point"):
		return
	profile = receipt.profile
	state = receipt.state
	tracker.bind(2,22,Escort.WAYPOINTS[2],p3,true)
	evidence = _nao_sample(tracker,2,22,p3,p3)
	receipt = Escort.plan(profile,state,"arrive",2,"prontera",true,Escort.WAYPOINTS[2],evidence)
	if not _check(receipt.get("ok",false) and receipt.profile.settings[Quest.LEGACY_FRIENDS].has("novice") and Bonds.hearts(receipt.state,"novice") == 2 and Escort.record(receipt.state).delivered and receipt.state.active_run.is_empty(), "nao_final_arrival_atomically_recruits"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Escort.plan(profile,state,"arrive",2,"prontera",true,Escort.WAYPOINTS[2],evidence).get("ok",false), "nao_final_replay_rejected")
	_check(Quest.same(profile.materials,original.materials) and profile.settings.svv_offline_party == original.settings.svv_offline_party, "nao_preserves_items_and_roster")
	var roundtrip: Variant = JSON.parse_string(JSON.stringify(state))
	_check(roundtrip is Dictionary and Escort.record(roundtrip).delivered, "nao_completion_json_roundtrip")
	row = Journal.entry("novice",info,"Tân Binh",state,Catalog.resolve(native),["novice"],[],{},{},[])
	_check(row.action == "party" and row.detail.contains("Đã hoàn thành Tân binh lạc đường.") and row.hearts == 2, "nao_completed_journal_invitable")
	var malformed: Dictionary = state.duplicate(true)
	malformed[Escort.KEY]["reached"] = [Escort.WAYPOINTS[1]]
	_check(Escort.record(malformed).is_empty(), "nao_corrupt_nonprefix_record_rejected")
	malformed = state.duplicate(true)
	malformed[Escort.KEY]["delivered"] = false
	_check(Escort.record(malformed).is_empty(), "nao_corrupt_completion_flag_rejected")
	_check(not Escort.plan(_schedule_profile(Bonds.fresh(),[],{"novice":{"kills_at_start":0}}),Bonds.fresh(),"begin_fixture",1,"prontera",true).get("ok",false), "nao_old_quest_preserved")
	_check(not Escort.plan(_schedule_profile(Bonds.fresh(),[Escort.NATIVE_JOB]),Bonds.fresh(),"begin_fixture",1,"prontera",true).get("ok",false), "nao_legacy_native_alias_friend_no_duplicate")
	_check(not Escort.plan(_schedule_profile(Bonds.fresh(),[],{Escort.NATIVE_JOB:{"kills_at_start":0}}),Bonds.fresh(),"begin_fixture",1,"prontera",true).get("ok",false), "nao_legacy_native_alias_quest_preserved")
	var snapshot := {Escort.SNAPSHOT_KEY:{"schema":1,"serial":2,"stage":"prontera","phase":"friend","hero":{"class":Escort.NATIVE_JOB,"offline_hp":100.0,"offline_downed":false,"offline_revive_t":0.0}}}
	_check(Escort.snapshot_matches(state,snapshot,"prontera"), "nao_snapshot_native_class")
	snapshot[Escort.SNAPSHOT_KEY]["hero"]["class"] = "novice"
	_check(not Escort.snapshot_matches(state,snapshot,"prontera"), "nao_snapshot_reject_placeholder_class")


func _alden_zone(serial: int, wave: int) -> Dictionary:
	return {"verified_native":true,"ordinary":true,"zone_valid":true,"serial":serial,"stage":"orc","wave":wave,"guest_job":"swordsman","guest_instance":21,"player_alive":true,"guest_alive":true,"player_distance":2.0,"guest_distance":3.0,"hold_seconds":2.0}

func _alden_death(serial: int, wave: int, token: String, monster: String, instance: int = 31) -> Dictionary:
	var result := _alden_zone(serial,wave)
	result.merge({"combat_death":true,"quest_spawn":true,"token":token,"monster":monster,"enemy_instance":instance},true)
	return result

func _alden_rules(native: Dictionary, classes: Dictionary) -> void:
	# Synthetic IDs deliberately separate from publisher source. Real
	# contract will be checked against actual GameData in native QA.
	var stages: Dictionary = native.duplicate(true)
	stages["orc"]["unlock"] = "pay_cave"
	stages["orc"]["boss"] = "fixture_mvp"
	stages["orc"]["spawns"] = [{"id":"fixture_strong"},{"id":"fixture_weak"},{"id":"fixture_mid"},{"id":"fixture_mvp"},{"id":"fixture_dummy"},{"id":"fixture_mini"},{"id":"fixture_invalid"}]
	var monsters := {
		"fixture_weak":{"hp":100.0},
		"fixture_mid":{"hp":200.0},
		"fixture_strong":{"hp":400.0},
		"fixture_mvp":{"hp":19000.0,"mvp":true,"boss":"mvp"},
		"fixture_dummy":{"hp":99999.0,"dummy":true},
		"fixture_mini":{"hp":999.0,"boss":"mini"},
		"fixture_invalid":{"hp":0.0},
		"fixture_outside":{"hp":9000.0}
	}
	var lineup := Defense.native_lineup(stages,monsters)
	_check(lineup == {"scout":"fixture_weak","raider":"fixture_mid","commander":"fixture_strong"}, "alden_selects_three_ordinary_native_spawn_roles")
	var invalid := stages.duplicate(true)
	invalid["orc"]["unlock"] = "prontera"
	_check(Defense.native_lineup(invalid,monsters).is_empty(), "alden_wrong_unlock_contract_rejected")
	invalid = stages.duplicate(true)
	invalid["orc"]["spawns"] = ["fixture_weak","fixture_mvp"]
	_check(Defense.native_lineup(invalid,monsters).is_empty(), "alden_missing_ordinary_species_no_fallback")
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	profile["materials"] = {"fixture_material":7}
	profile["settings"]["svv_offline_party"] = ["mage"]
	var original: Dictionary = profile.duplicate(true)
	var ctx := _schedule_context(native,classes,"orc")
	ctx["enabled_jobs"] = ["swordsman"]
	_check(not Scheduler.assignments(state,profile,ctx).has("swordsman"), "alden_missing_monster_contract_not_scheduled")
	var tracker = DefenseTracker.new()
	var center := Vector3.ZERO
	_check(not tracker.bind(1,21,1,center,false), "alden_invalid_map_zone_rejected")
	_check(tracker.bind(1,21,1,center,true), "alden_zone_binds_live_guest")
	_check(tracker.sample(1,21,"orc",center,Vector3(13,0,0),true,true,true,0.25).is_empty(), "alden_guest_outside_resets_hold")
	_check(tracker.sample(1,21,"orc",center,center,true,false,true,0.25).is_empty(), "alden_downed_guest_resets_hold")
	_check(tracker.sample(1,21,"orc",center,center,true,true,false,0.25).is_empty(), "alden_paused_game_no_hold")
	_check(tracker.sample(1,22,"orc",center,center,true,true,true,0.25).is_empty(), "alden_wrong_live_guest_rejected")
	_check(tracker.sample(2,21,"orc",center,center,true,true,true,0.25).is_empty(), "alden_old_run_rejected")
	_check(tracker.sample(1,21,"orc",center,center,true,true,true,2.0).is_empty(), "alden_oversized_frame_rejected")
	var ready: Dictionary = {}
	for i in 7:
		ready = tracker.sample(1,21,"orc",center,center,true,true,true,0.25)
	_check(is_equal_approx(tracker.hold,1.75), "alden_ready_hold_not_yet_complete")
	var receipt := Defense.plan(profile,state,"begin_fixture",1,"orc",true,stages,monsters)
	if not _check(receipt.get("ok",false), "alden_isolated_encounter_selected"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Defense.plan(profile,state,"open_wave",1,"orc",true,stages,monsters,"","",_alden_zone(1,1)).get("ok",false), "alden_wave_cannot_start_before_meeting")
	receipt = Defense.plan(profile,state,"meet",1,"orc",true,stages,monsters)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,"swordsman") == 1 and not receipt.profile.settings[Quest.LEGACY_FRIENDS].has("swordsman"), "alden_meet_one_heart_not_recruited"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Defense.record(state).lineup == lineup and Defense.remaining_targets(state).is_empty(), "alden_lineup_durable_no_targets_before_wave")
	_check(not Defense.plan(profile,state,"open_wave",1,"orc",true,stages,monsters,"","",ready).get("ok",false), "alden_hold_short_rejected")
	ready = tracker.sample(1,21,"orc",center,center,true,true,true,0.25)
	receipt = Defense.plan(profile,state,"open_wave",1,"orc",true,stages,monsters,"","",ready)
	if not _check(receipt.get("ok",false) and Defense.remaining_targets(receipt.state).size() == 2, "alden_first_wave_two_scouts"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Defense.plan(profile,state,"open_wave",1,"orc",true,stages,monsters,"","",ready).get("ok",false), "alden_duplicate_wave_start_rejected")
	var token := "alden_scout_1"
	var mob := "fixture_weak"
	var evidence := _alden_death(1,1,token,mob)
	var wrong := evidence.duplicate(true)
	wrong["quest_spawn"] = false
	_check(not Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,wrong).get("ok",false), "alden_ordinary_world_kill_no_credit")
	wrong = evidence.duplicate(true)
	wrong["combat_death"] = false
	_check(not Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,wrong).get("ok",false), "alden_despawn_no_credit")
	wrong = evidence.duplicate(true)
	wrong["guest_alive"] = false
	_check(not Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,wrong).get("ok",false), "alden_death_when_guest_downed_no_credit")
	wrong = evidence.duplicate(true)
	wrong["player_distance"] = 13.0
	_check(not Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,wrong).get("ok",false), "alden_outside_defense_no_credit")
	wrong = evidence.duplicate(true)
	wrong["enemy_instance"] = 0
	_check(not Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,wrong).get("ok",false), "alden_missing_enemy_instance_no_credit")
	_check(not Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,"alden_commander","fixture_strong",_alden_death(1,3,"alden_commander","fixture_strong")).get("ok",false), "alden_cannot_skip_to_commander")
	_check(not Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,"fixture_mid",_alden_death(1,1,token,"fixture_mid")).get("ok",false), "alden_wrong_species_rejected")
	receipt = Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,evidence)
	if not _check(receipt.get("ok",false) and Defense.remaining_targets(receipt.state).size() == 1, "alden_confirmed_native_token_progress"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,evidence).get("ok",false), "alden_duplicate_token_rejected")
	var roundtrip: Variant = JSON.parse_string(JSON.stringify(state))
	_check(roundtrip is Dictionary and Defense.record(roundtrip).wave_open and Defense.remaining_targets(roundtrip).size() == 1, "alden_partial_wave_save_roundtrip")
	token = "alden_scout_2"
	receipt = Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,_alden_death(1,1,token,mob,32))
	if not _check(receipt.get("ok",false) and Defense.record(receipt.state).cleared == 1 and not Defense.record(receipt.state).wave_open, "alden_first_wave_clears_atomically"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Defense.remaining_targets(state).is_empty(), "alden_no_next_wave_spawn_before_ready")
	_check(not Defense.plan(profile,state,"open_wave",1,"orc",true,stages,monsters,"","",_alden_zone(1,3)).get("ok",false), "alden_wrong_wave_readiness_rejected")
	receipt = Defense.plan(profile,state,"open_wave",1,"orc",true,stages,monsters,"","",_alden_zone(1,2))
	if not _check(receipt.get("ok",false) and Defense.remaining_targets(receipt.state).size() == 3, "alden_second_wave_three_enemies"):
		return
	profile = receipt.profile
	state = receipt.state
	token = "alden_raider_1"
	mob = "fixture_mid"
	receipt = Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,_alden_death(1,2,token,mob))
	if not _check(receipt.get("ok",false), "alden_second_wave_partial"):
		return
	profile = receipt.profile
	state = receipt.state
	var info := {"name":"Alden","rarity":"Normal","role":"Kiếm Sĩ"}
	var row := Journal.entry("swordsman",info,"Kiếm Sĩ",state,Catalog.resolve(stages),[],[],{},{},[])
	_check(row.detail.contains("Đợt đã giữ: 1/3") and row.detail.contains("1/3 mục tiêu") and row.action == "wait", "alden_journal_actual_wave_progress")
	receipt = Defense.plan(profile,state,"abandon",1,"orc",false,{},{})
	if not _check(receipt.get("ok",false) and receipt.state.misses.is_empty() and Defense.record(receipt.state).cleared == 1 and Defense.record(receipt.state).killed.is_empty(), "alden_abandon_keeps_only_cleared_waves"):
		return
	profile = receipt.profile
	state = receipt.state
	var changed := monsters.duplicate(true)
	changed["fixture_weak"]["hp"] = 800.0
	_check(not Defense.plan(profile,state,"begin_fixture",2,"orc",true,stages,changed).get("ok",false), "alden_changed_native_lineup_fails_closed")
	receipt = Defense.plan(profile,state,"begin_fixture",2,"orc",true,stages,monsters)
	if not _check(receipt.get("ok",false), "alden_reencounter_after_abandon"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Defense.plan(profile,state,"meet",2,"orc",true,stages,monsters)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,"swordsman") == 1 and Defense.record(receipt.state).cleared == 1, "alden_reencounter_retains_cleared_prefix"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Defense.plan(profile,state,"open_wave",2,"orc",true,stages,monsters,"","",_alden_zone(1,2)).get("ok",false), "alden_stale_run_readiness_rejected")
	for wave in [2,3]:
		receipt = Defense.plan(profile,state,"open_wave",2,"orc",true,stages,monsters,"","",_alden_zone(2,wave))
		if not _check(receipt.get("ok",false) and Defense.remaining_targets(receipt.state).size() == 3, "alden_open_retried_wave_" + str(wave)):
			return
		profile = receipt.profile
		state = receipt.state
		var targets: Dictionary = Defense.remaining_targets(state)
		if wave == 3:
			_check(targets.get("alden_commander") == lineup.commander and not targets.values().has("fixture_mvp"), "alden_final_commander_not_mvp")
		var instance := 40
		for key in targets:
			instance += 1
			receipt = Defense.plan(profile,state,"kill",2,"orc",true,stages,monsters,key,targets[key],_alden_death(2,wave,key,targets[key],instance))
			if not _check(receipt.get("ok",false), "alden_defeat_" + str(key)):
				return
			profile = receipt.profile
			state = receipt.state
		if wave == 2:
			_check(not profile.settings[Quest.LEGACY_FRIENDS].has("swordsman") and Bonds.hearts(state,"swordsman") == 1, "alden_two_waves_not_recruited")
	_check(Defense.record(state).delivered and Defense.record(state).cleared == 3 and Bonds.hearts(state,"swordsman") == 2 and profile.settings[Quest.LEGACY_FRIENDS].count("swordsman") == 1 and state.active_run.is_empty(), "alden_final_wave_atomically_recruits")
	_check(Quest.same(profile.materials,original.materials) and profile.settings.svv_offline_party == original.settings.svv_offline_party, "alden_inventory_and_roster_unchanged")
	_check(not Defense.plan(profile,state,"kill",2,"orc",true,stages,monsters,"alden_commander",lineup.commander,_alden_death(2,3,"alden_commander",lineup.commander)).get("ok",false), "alden_final_wave_replay_rejected")
	row = Journal.entry("swordsman",info,"Kiếm Sĩ",state,Catalog.resolve(stages),["swordsman"],[],{},{},[])
	_check(row.action == "party" and row.hearts == 2 and row.detail.contains("Đã hoàn thành Phòng tuyến cuối cùng."), "alden_completed_journal_invitable")
	var malformed := state.duplicate(true)
	malformed[Defense.KEY]["cleared"] = 2
	_check(Defense.record(malformed).is_empty(), "alden_inconsistent_completion_rejected")
	_check(not Defense.plan(_schedule_profile(Bonds.fresh(),[],{"swordsman":{"kills_at_start":0}}),Bonds.fresh(),"begin_fixture",1,"orc",true,stages,monsters).get("ok",false), "alden_legacy_pending_preserved")


func _mino_evidence(serial: int, token: String, site_kind: String) -> Dictionary:
	return {"verified_native":true,"ordinary":true,"serial":serial,"stage":"orc","token":token,"guest_job":"merchant","guest_instance":21,"player_alive":true,"guest_alive":true,"site_valid":true,"site_instance":31,"site_kind":site_kind,"player_distance":1.0,"guest_distance":5.0}

func _mino_rules(native: Dictionary, classes: Dictionary) -> void:
	var stages: Dictionary = native.duplicate(true)
	stages["orc"]["unlock"] = "pay_cave"
	_check(Cargo.native_contract(stages,classes), "mino_orc_merchant_contract")
	var missing := classes.duplicate(true)
	missing.erase("merchant")
	_check(not Cargo.native_contract(stages,missing), "mino_missing_native_class_rejected")
	_check(not Cargo.native_contract(native,classes), "mino_wrong_unlock_rejected")
	var camp := Vector3.ZERO
	var sites := {Cargo.CRATES[0]:Vector3(10,0,0),Cargo.CRATES[1]:Vector3(-10,0,0),Cargo.CRATES[2]:Vector3(0,0,12)}
	_check(Cargo.layout_valid(camp,sites,Cargo.CRATES), "mino_three_separate_cargo_sites")
	var bad_sites := sites.duplicate()
	bad_sites[Cargo.CRATES[1]] = bad_sites[Cargo.CRATES[0]]
	_check(not Cargo.layout_valid(camp,bad_sites,Cargo.CRATES), "mino_overlapping_crates_rejected")
	bad_sites = sites.duplicate()
	bad_sites[Cargo.CRATES[0]] = Vector3(2,0,0)
	_check(not Cargo.layout_valid(camp,bad_sites,Cargo.CRATES), "mino_no_crate_on_wagon")
	bad_sites[Cargo.CRATES[0]] = Vector3(100,0,0)
	_check(not Cargo.layout_valid(camp,bad_sites,Cargo.CRATES), "mino_out_of_range_site_rejected")
	bad_sites[Cargo.CRATES[0]] = Vector3(INF,0,0)
	_check(not Cargo.layout_valid(camp,bad_sites,Cargo.CRATES), "mino_nonfinite_site_rejected")
	bad_sites = sites.duplicate()
	bad_sites.erase(Cargo.CRATES[0])
	_check(not Cargo.layout_valid(camp,bad_sites,Cargo.CRATES) and Cargo.layout_valid(camp,bad_sites,Cargo.CRATES.slice(1)), "mino_restore_only_missing_ground_sites")
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	profile["materials"] = {"fixture_crate":7}
	profile["settings"]["svv_offline_party"] = ["mage"]
	var original: Dictionary = profile.duplicate(true)
	var ctx := _schedule_context(stages,classes,"orc")
	ctx["enabled_jobs"] = []
	_check(not Scheduler.assignments(state,profile,ctx).has("merchant"), "mino_disabled_adapter_not_scheduled")
	var token: String = Cargo.CRATES[1]
	var pickup := _mino_evidence(1,token,"crate")
	var deposit := _mino_evidence(1,token,"wagon")
	var receipt := Cargo.plan(profile,state,"begin_fixture",1,"orc",true)
	if not _check(receipt.get("ok",false), "mino_fixture_encounter_selected"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,pickup).get("ok",false), "mino_no_pickup_before_meeting")
	_check(not Cargo.plan(profile,state,"meet",1,"payon",true).get("ok",false), "mino_wrong_map_rejected")
	receipt = Cargo.plan(profile,state,"meet",1,"orc",true)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Cargo.JOB) == 1 and not receipt.profile.settings[Quest.LEGACY_FRIENDS].has(Cargo.JOB), "mino_meet_one_heart_not_friend"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Cargo.remaining(state).size() == 3 and Cargo.ground_tokens(state).size() == 3 and Cargo.carrying_token(state).is_empty(), "mino_initial_three_ground_crates")
	_check(not Cargo.plan(profile,state,"return",1,"orc",true,token,deposit).get("ok",false), "mino_cannot_return_without_carrying")
	var bad := pickup.duplicate(true)
	bad["player_distance"] = 2.51
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,bad).get("ok",false), "mino_distant_pickup_rejected")
	bad = pickup.duplicate(true)
	bad["guest_distance"] = 7.01
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,bad).get("ok",false), "mino_cannot_leave_merchant_behind")
	bad = pickup.duplicate(true)
	bad["guest_alive"] = false
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,bad).get("ok",false), "mino_downed_guest_blocks_pickup")
	bad = pickup.duplicate(true)
	bad["site_instance"] = 0
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,bad).get("ok",false), "mino_no_physical_crate_no_pickup")
	bad = pickup.duplicate(true)
	bad["ordinary"] = false
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,bad).get("ok",false), "mino_special_mode_no_pickup")
	bad = pickup.duplicate(true)
	bad["token"] = Cargo.CRATES[0]
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,bad).get("ok",false), "mino_wrong_crate_evidence_rejected")
	bad = pickup.duplicate(true)
	bad["guest_job"] = "mage"
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,bad).get("ok",false), "mino_wrong_guest_job_rejected")
	bad = pickup.duplicate(true)
	bad["player_distance"] = NAN
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,bad).get("ok",false), "mino_nonfinite_distance_rejected")
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,deposit).get("ok",false), "mino_wagon_is_not_crate")
	var before := profile.duplicate(true)
	var stale := state.duplicate(true)
	receipt = Cargo.plan(profile,state,"pickup",1,"orc",true,token,pickup)
	if not _check(receipt.get("ok",false) and Cargo.carrying_token(receipt.state) == token and Cargo.remaining(receipt.state).size() == 3 and Cargo.ground_tokens(receipt.state).size() == 2, "mino_pickup_not_delivery"):
		return
	_check(Quest.same(profile,before), "mino_planner_does_not_mutate_input")
	profile = receipt.profile
	state = receipt.state
	_check(not Cargo.plan(profile,stale,"return",1,"orc",true,token,deposit).get("ok",false), "mino_stale_checkpoint_rejected")
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,Cargo.CRATES[0],_mino_evidence(1,Cargo.CRATES[0],"crate")).get("ok",false), "mino_single_carry_capacity")
	_check(not Cargo.plan(profile,state,"return",1,"orc",true,token,pickup).get("ok",false), "mino_must_return_to_wagon")
	_check(not Cargo.plan(profile,state,"return",1,"orc",true,Cargo.CRATES[2],_mino_evidence(1,Cargo.CRATES[2],"wagon")).get("ok",false), "mino_cannot_return_other_crate")
	var roundtrip: Variant = JSON.parse_string(JSON.stringify(state))
	_check(roundtrip is Dictionary and Cargo.carrying_token(roundtrip) == token and Cargo.ground_tokens(roundtrip).size() == 2, "mino_same_run_carry_json_roundtrip")
	var cargo_snapshot := {Cargo.SNAPSHOT_KEY:{"schema":1,"serial":1,"stage":"orc","phase":"cargo","cargo":Cargo.record(state),"hero":{"class":"merchant","offline_hp":100.0,"offline_downed":false,"offline_revive_t":0.0}}}
	_check(Cargo.snapshot_matches(state,cargo_snapshot,"orc"),"mino_snapshot_cargo_matches")
	var altered := cargo_snapshot.duplicate(true)
	altered[Cargo.SNAPSHOT_KEY]["cargo"]["carrying"] = ""
	_check(not Cargo.snapshot_matches(state,altered,"orc"),"mino_stale_carry_snapshot_rejected")
	altered = cargo_snapshot.duplicate(true)
	altered[Cargo.SNAPSHOT_KEY]["hero"]["class"] = "swordsman"
	_check(not Cargo.snapshot_matches(state,altered,"orc"),"mino_wrong_hero_snapshot_rejected")
	_check(Cargo.detail(state).contains("Đang mang một kiện hàng") and Cargo.detail(state).contains("Đã giao: 0/3"), "mino_carry_detail")
	_check(not Cargo.plan(profile,state,"drop",1,"orc",true,token,pickup).get("ok",false), "mino_drop_requires_downed_evidence")
	bad = deposit.duplicate(true)
	bad["player_alive"] = false
	_check(not Cargo.plan(profile,state,"return",1,"orc",true,token,bad).get("ok",false), "mino_downed_player_cannot_return")
	receipt = Cargo.plan(profile,state,"drop",1,"orc",true,token,bad)
	if not _check(receipt.get("ok",false) and Cargo.carrying_token(receipt.state).is_empty() and Cargo.ground_tokens(receipt.state).size() == 3, "mino_downed_drops_crate_without_credit"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Cargo.plan(profile,state,"drop",1,"orc",true,token,bad).get("ok",false), "mino_drop_replay_rejected")
	receipt = Cargo.plan(profile,state,"pickup",1,"orc",true,token,pickup)
	if not _check(receipt.get("ok",false), "mino_recover_dropped_crate"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Cargo.plan(profile,state,"return",1,"orc",true,token,deposit)
	if not _check(receipt.get("ok",false) and Cargo.record(receipt.state).returned == [token] and Cargo.carrying_token(receipt.state).is_empty(), "mino_first_return_atomic"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Cargo.plan(profile,state,"pickup",1,"orc",true,token,pickup).get("ok",false) and not Cargo.plan(profile,state,"return",1,"orc",true,token,deposit).get("ok",false), "mino_delivered_crate_cannot_replay")
	_check(Bonds.hearts(state,Cargo.JOB) == 1 and not profile.settings[Quest.LEGACY_FRIENDS].has(Cargo.JOB) and Cargo.detail(state).contains("Đã giao: 1/3"), "mino_partial_delivery_not_friend")
	token = Cargo.CRATES[0]
	receipt = Cargo.plan(profile,state,"pickup",1,"orc",true,token,_mino_evidence(1,token,"crate"))
	if not _check(receipt.get("ok",false), "mino_carry_second_before_abandon"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Cargo.plan(profile,state,"abandon",1,"orc",false)
	if not _check(receipt.get("ok",false) and Cargo.record(receipt.state).returned == [Cargo.CRATES[1]] and Cargo.carrying_token(receipt.state).is_empty() and receipt.state.misses.is_empty(), "mino_abandon_keeps_returned_drops_carry_no_pity"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Cargo.plan(profile,state,"begin_fixture",2,"orc",true)
	if not _check(receipt.get("ok",false), "mino_reencounter_selected"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Cargo.plan(profile,state,"meet",2,"orc",true)
	if not _check(receipt.get("ok",false) and Cargo.ground_tokens(receipt.state).size() == 2 and Bonds.hearts(receipt.state,Cargo.JOB) == 1, "mino_resume_next_run_remaining_two"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Cargo.plan(profile,state,"pickup",2,"orc",true,token,_mino_evidence(1,token,"crate")).get("ok",false), "mino_old_run_pickup_rejected")
	for key in Cargo.ground_tokens(state):
		receipt = Cargo.plan(profile,state,"pickup",2,"orc",true,key,_mino_evidence(2,key,"crate"))
		if not _check(receipt.get("ok",false), "mino_recover_" + str(key)):
			return
		profile = receipt.profile
		state = receipt.state
		receipt = Cargo.plan(profile,state,"return",2,"orc",true,key,_mino_evidence(2,key,"wagon"))
		if not _check(receipt.get("ok",false), "mino_deliver_" + str(key)):
			return
		profile = receipt.profile
		state = receipt.state
	_check(Cargo.record(state).delivered and Cargo.remaining(state).is_empty() and Cargo.ground_tokens(state).is_empty() and Bonds.hearts(state,Cargo.JOB) == 2 and profile.settings[Quest.LEGACY_FRIENDS].count(Cargo.JOB) == 1 and state.active_run.is_empty(), "mino_final_delivery_atomically_recruits")
	_check(Quest.same(profile.materials,original.materials) and profile.settings.svv_offline_party == original.settings.svv_offline_party, "mino_preserves_inventory_and_party")
	_check(Cargo.detail(state).contains("Đã hoàn thành Chuyến hàng thất lạc."), "mino_completion_detail")
	_check(not Cargo.plan(profile,state,"return",2,"orc",true,Cargo.CRATES[2],_mino_evidence(2,Cargo.CRATES[2],"wagon")).get("ok",false), "mino_final_replay_rejected")
	var malformed := state.duplicate(true)
	malformed[Cargo.KEY]["returned"] = [Cargo.CRATES[0],Cargo.CRATES[0]]
	_check(Cargo.record(malformed).is_empty(), "mino_duplicate_cargo_record_rejected")
	malformed = state.duplicate(true)
	malformed[Cargo.KEY]["carrying"] = Cargo.CRATES[1]
	_check(Cargo.record(malformed).is_empty(), "mino_completed_record_cannot_carry")
	_check(not Cargo.plan(_schedule_profile(Bonds.fresh(),[],{"merchant":{"kills_at_start":0}}),Bonds.fresh(),"begin_fixture",1,"orc",true).get("ok",false), "mino_old_pending_preserved")


func _nao_schedule_rules(native: Dictionary, classes: Dictionary) -> void:
	var actual: Dictionary = classes.duplicate(true)
	actual.erase("novice")
	actual[Escort.NATIVE_JOB] = {"name":"Super Novice"}
	var ctx := _schedule_context(native,actual,"prontera")
	ctx["enabled_jobs"] = ["acolyte","novice"]
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	var first := Scheduler.plan_start(profile,state,1,ctx,99,0)
	_check(first.get("ok",false) and first.decision.job == "acolyte", "nao_schedule_first_mira_still_guaranteed")
	state = Bonds.migrate({},["acolyte"])
	profile = _schedule_profile(state,["acolyte"])
	_check(Scheduler.assignments(state,profile,ctx) == {"novice":"prontera"}, "nao_schedule_verified_native_alias_eligible")
	var both := 0
	for roll in range(100):
		var draw := Scheduler.plan_start(profile,state,1,ctx,roll,0)
		if draw.get("ok",false) and draw.decision.job == "novice":
			both += 1
	_check(both == 20, "nao_schedule_normal_twenty_percent")
	var roster_ctx := ctx.duplicate(true)
	roster_ctx["hero_count"] = 2
	roster_ctx["companion_jobs"] = [Escort.NATIVE_JOB]
	_check(Scheduler.assignments(state,profile,roster_ctx).is_empty(), "nao_schedule_existing_super_novice_blocks_duplicate")
	_check(Scheduler.assignments(state,_schedule_profile(state,["acolyte",Escort.NATIVE_JOB]),ctx).is_empty(), "nao_schedule_native_legacy_friend_preserved")
	_check(Scheduler.assignments(state,_schedule_profile(state,["acolyte"],{Escort.NATIVE_JOB:{"kills_at_start":0,"runs_at_start":0}}),ctx).is_empty(), "nao_schedule_native_legacy_pending_preserved")
	var disabled := ctx.duplicate(true)
	disabled["enabled_jobs"] = ["acolyte"]
	_check(Scheduler.assignments(state,profile,disabled).is_empty(), "nao_schedule_disabled_adapter_not_selected")
	var locked := ctx.duplicate(true)
	locked["unlocked"] = false
	_check(not Scheduler.plan_start(profile,state,1,locked,0,0).get("ok",false), "nao_schedule_locked_map_rejected")
	var receipt := Scheduler.plan_start(profile,state,1,ctx,0,0)
	if not _check(receipt.get("ok",false) and receipt.decision.job == "novice" and receipt.state.active_run.scheduler_version == 1 and receipt.state.has(Escort.KEY), "nao_schedule_durable_choice"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Bonds.hearts(state,Escort.JOB) == 0 and Escort.remaining(state).size() == 3, "nao_schedule_not_met_on_roll")
	var resumed := Scheduler.plan_start(profile,state,1,ctx,99,5)
	_check(resumed.get("status") == "existing" and resumed.decision == receipt.decision and resumed.profile == profile, "nao_schedule_resume_no_reroll")
	receipt = Escort.plan(profile,state,"meet",1,"prontera",true)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Escort.JOB) == 1, "nao_schedule_adapter_adopts_choice"):
		return
	profile = receipt.profile
	state = receipt.state
	var tracker := EscortTracker.new()
	var point := Vector3(10,0,0)
	tracker.bind(1,11,Escort.WAYPOINTS[0],point,true)
	var evidence := _nao_sample(tracker,1,11,point,point)
	receipt = Escort.plan(profile,state,"arrive",1,"prontera",true,Escort.WAYPOINTS[0],evidence)
	if not _check(receipt.get("ok",false) and Escort.remaining(receipt.state).size() == 2, "nao_schedule_first_rally"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_finish(profile,state,1,"prontera",false)
	_check(receipt.get("ok",false) and Escort.remaining(receipt.state).size() == 2 and receipt.state.misses.is_empty(), "nao_schedule_abandon_preserves_progress_no_pity")


func _guard_rules() -> void:
	# Pure metadata intent fixture, not a native movement simulation.
	var hero := Node3D.new()
	root.add_child(hero)
	var at := Vector3(12,0,12)
	hero.global_position = at + Vector3(4,0,0)
	_check(not Guard.guide(hero,1,"prontera",at,3.5,1.8) and Guard.goal_for(hero,1,"prontera") == Vector3.INF, "guard_ordinary_party_unchanged")
	hero.set_meta("svv_w45_guest_job","novice")
	var before := hero.global_position
	_check(Guard.guide(hero,1,"prontera",at,3.5,1.8) and Guard.goal_for(hero,1,"prontera") == at and hero.global_position == before,"guard_nao_requests_goal_without_teleport")
	_check(Guard.goal_for(hero,2,"prontera") == Vector3.INF and Guard.goal_for(hero,1,"orc") == Vector3.INF,"guard_wrong_run_map_rejected")
	hero.global_position = at + Vector3(2.5,0,0)
	_check(Guard.guide(hero,1,"prontera",at,3.5,1.8),"guard_hysteresis_retains_return")
	hero.global_position = at + Vector3(1,0,0)
	_check(not Guard.guide(hero,1,"prontera",at,3.5,1.8) and Guard.goal_for(hero,1,"prontera") == Vector3.INF,"guard_release_restores_combat")
	hero.global_position = at + Vector3(2.5,0,0)
	_check(not Guard.guide(hero,1,"prontera",at,3.5,1.8),"guard_no_return_inside_trigger")
	hero.set_meta("svv_w45_guest_job","swordsman")
	hero.global_position = at + Vector3(6.5,0,0)
	_check(Guard.guide(hero,3,"orc",at,6.0,3.0) and Guard.goal_for(hero,3,"orc") == at,"guard_alden_returns_inside_failure_boundary")
	var other := Node3D.new()
	root.add_child(other)
	other.set_meta("svv_w45_guest_job","swordsman")
	other.set_meta(Guard.META,hero.get_meta(Guard.META))
	_check(Guard.goal_for(other,3,"orc") == Vector3.INF,"guard_copied_other_guest_intent_rejected")
	_check(not Guard.guide(hero,3,"orc",Vector3.INF,6.0,3.0) and Guard.goal_for(hero,3,"orc") == Vector3.INF,"guard_invalid_point_clears")
	_check(not Guard.guide(hero,3,"orc",at,3.0,6.0),"guard_invalid_hysteresis_rejected")
	Guard.guide(hero,3,"orc",at,6.0,3.0)
	Guard.clear(hero)
	_check(not hero.has_meta(Guard.META) and Guard.goal_for(hero,3,"orc") == Vector3.INF,"guard_retirement_removes_intent")
	other.queue_free()
	# Deliberately retain a Variant pointing at a freed Node3D. The
	# previous typed guard signature raised before its validity check.
	var dead: Variant = hero
	hero.free()
	_check(not is_instance_valid(dead),"guard_freed_reference_fixture")
	Guard.clear(dead)
	_check(Guard.goal_for(dead,3,"orc") == Vector3.INF,"guard_freed_goal_safe")
	_check(not Guard.guide(dead,3,"orc",at,6.0,3.0),"guard_freed_guide_safe")
	Guard.clear(null)
	_check(Guard.goal_for(null,3,"orc") == Vector3.INF,"guard_null_safe")
	var non_spatial := Node.new()
	root.add_child(non_spatial)
	non_spatial.set_meta(Guard.META,{"sentinel":true})
	Guard.clear(non_spatial)
	_check(non_spatial.has_meta(Guard.META) and Guard.goal_for(non_spatial,3,"orc") == Vector3.INF and not Guard.guide(non_spatial,3,"orc",at,6.0,3.0),"guard_non_spatial_node_untouched")
	non_spatial.queue_free()


func _orc_schedule_rules(native: Dictionary, classes: Dictionary) -> void:
	# Synthetic spawn metadata exercises the shared transaction rules.
	# Actual Orc species and death callbacks are independently native-tested.
	var stages := native.duplicate(true)
	stages["orc"]["unlock"] = "pay_cave"
	stages["orc"]["boss"] = "fixture_mvp"
	stages["orc"]["spawns"] = ["fixture_scout","fixture_raider","fixture_commander","fixture_mvp"]
	var monsters := {"fixture_scout":{"hp":18},"fixture_raider":{"hp":42},"fixture_commander":{"hp":60},"fixture_mvp":{"hp":19000,"mvp":true}}
	var ctx := _schedule_context(stages,classes,"orc")
	ctx["enabled_jobs"] = [Defense.JOB,Cargo.JOB]
	ctx["monsters"] = monsters
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	_check(Scheduler.assignments(state,profile,ctx) == {"swordsman":"orc","merchant":"orc"},"orc_schedule_two_verified_candidates")
	var locked := ctx.duplicate(true)
	locked["unlocked"] = false
	_check(Scheduler.assignments(state,profile,locked).is_empty() and not Scheduler.plan_start(profile,state,1,locked,0,0).get("ok",false),"orc_schedule_locked_map_no_roll")
	var special := ctx.duplicate(true)
	special["ordinary"] = false
	_check(Scheduler.assignments(state,profile,special).is_empty(),"orc_schedule_special_mode_blocked")
	var count := {Defense.JOB:0,Cargo.JOB:0,"":0}
	# Enumerate both choices at each rarity roll: 10% / 10% / 80%.
	for roll in range(100):
		for pick in [0,1]:
			var result := Scheduler.plan_start(profile,state,1,ctx,roll,pick)
			if result.get("ok",false):
				count[result.decision.job] += 1
	_check(count == {Defense.JOB:20,Cargo.JOB:20,"":160},"orc_schedule_shared_twenty_percent_not_double")
	var no_alden := _schedule_profile(Bonds.migrate({},[Defense.JOB]),[Defense.JOB])
	_check(Scheduler.assignments(Scheduler._state(no_alden),no_alden,ctx) == {Cargo.JOB:"orc"},"orc_schedule_recruited_alden_excluded")
	var old := _schedule_profile(state,[],{Cargo.JOB:{"kills_at_start":0,"runs_at_start":0}})
	_check(Scheduler.assignments(state,old,ctx) == {Defense.JOB:"orc"},"orc_schedule_old_merchant_quest_preserved")
	var party_ctx := ctx.duplicate(true)
	party_ctx["hero_count"] = 2
	party_ctx["companion_jobs"] = [Defense.JOB]
	_check(Scheduler.assignments(state,profile,party_ctx) == {Cargo.JOB:"orc"},"orc_schedule_no_duplicate_guest")
	var missing := ctx.duplicate(true)
	missing["monsters"] = {}
	_check(Scheduler.assignments(state,profile,missing) == {Cargo.JOB:"orc"},"orc_schedule_missing_spawn_only_blocks_alden")
	var receipt := Scheduler.plan_start(profile,state,1,ctx,0,0)
	if not _check(receipt.get("ok",false) and receipt.decision.job == Defense.JOB and receipt.state.active_run.scheduler_version == 1 and Defense.record(receipt.state).lineup == Defense.native_lineup(stages,monsters),"orc_schedule_durable_alden_lineup"):
		return
	profile = receipt.profile
	state = receipt.state
	var resumed := Scheduler.plan_start(profile,state,1,ctx,99,1)
	_check(resumed.get("status") == "existing" and resumed.decision == receipt.decision and resumed.profile == profile,"orc_schedule_no_reroll_on_resume")
	receipt = Defense.plan(profile,state,"meet",1,"orc",true,stages,monsters)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Defense.JOB) == 1,"orc_schedule_alden_adopts_choice"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Defense.plan(profile,state,"open_wave",1,"orc",true,stages,monsters,"","",_alden_zone(1,1))
	if not _check(receipt.get("ok",false),"orc_schedule_alden_wave_one_opens"):
		return
	profile = receipt.profile
	state = receipt.state
	var instance := 60
	for token in Defense.remaining_targets(state):
		instance += 1
		var mob: String = Defense.remaining_targets(state)[token]
		receipt = Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,_alden_death(1,1,token,mob,instance))
		if not _check(receipt.get("ok",false),"orc_schedule_alden_first_" + str(token)):
			return
		profile = receipt.profile
		state = receipt.state
	receipt = Defense.plan(profile,state,"open_wave",1,"orc",true,stages,monsters,"","",_alden_zone(1,2))
	if not _check(receipt.get("ok",false),"orc_schedule_alden_wave_two_opens"):
		return
	profile = receipt.profile
	state = receipt.state
	var token := "alden_raider_1"
	var mob := "fixture_raider"
	receipt = Defense.plan(profile,state,"kill",1,"orc",true,stages,monsters,token,mob,_alden_death(1,2,token,mob))
	if not _check(receipt.get("ok",false),"orc_schedule_alden_partial_second"):
		return
	profile = receipt.profile
	state = receipt.state
	var before := profile.duplicate(true)
	receipt = Scheduler.plan_finish(profile,state,1,"orc",false)
	if not _check(receipt.get("ok",false) and receipt.state.active_run.is_empty() and Defense.record(receipt.state).cleared == 1 and not Defense.record(receipt.state).wave_open and Defense.record(receipt.state).killed.is_empty() and receipt.state.misses.is_empty(),"orc_schedule_abandon_alden_keeps_only_finished_wave"):
		return
	_check(Quest.same(profile,before),"orc_schedule_finish_is_transactional")
	profile = receipt.profile
	state = receipt.state
	_check(Scheduler.plan_finish(profile,state,1,"orc",false).get("status") == "closed","orc_schedule_alden_finish_idempotent")
	# W49 retry priority supersedes a fresh NPC lottery while Alden is eligible.
	var retry_alden := Scheduler.plan_start(profile,state,2,ctx,99,1)
	_check(retry_alden.get("ok",false) and retry_alden.decision.job == Defense.JOB and Defense.record(retry_alden.state).cleared == 1,"orc_schedule_known_alden_priority_preserves_wave")
	# Independently exercise Mino on a map context where Alden is unavailable.
	# A preview plan does not commit retry_alden or mutate the actual profile.
	var mino_only := ctx.duplicate(true)
	mino_only["enabled_jobs"] = [Cargo.JOB]
	receipt = Scheduler.plan_start(profile,state,2,mino_only,0,1)
	if not _check(receipt.get("ok",false) and receipt.decision.job == Cargo.JOB and Cargo.record(receipt.state).returned.is_empty(),"orc_schedule_mino_selected_next_run"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Cargo.plan(profile,state,"meet",2,"orc",true)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Cargo.JOB) == 1,"orc_schedule_mino_adopts_choice"):
		return
	profile = receipt.profile
	state = receipt.state
	token = Cargo.CRATES[0]
	receipt = Cargo.plan(profile,state,"pickup",2,"orc",true,token,_mino_evidence(2,token,"crate"))
	if not _check(receipt.get("ok",false),"orc_schedule_mino_first_carry"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Cargo.plan(profile,state,"return",2,"orc",true,token,_mino_evidence(2,token,"wagon"))
	if not _check(receipt.get("ok",false),"orc_schedule_mino_first_delivery"):
		return
	profile = receipt.profile
	state = receipt.state
	token = Cargo.CRATES[1]
	receipt = Cargo.plan(profile,state,"pickup",2,"orc",true,token,_mino_evidence(2,token,"crate"))
	if not _check(receipt.get("ok",false),"orc_schedule_mino_second_carry"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_finish(profile,state,2,"orc",false)
	if not _check(receipt.get("ok",false) and receipt.state.active_run.is_empty() and Cargo.record(receipt.state).returned == [Cargo.CRATES[0]] and Cargo.carrying_token(receipt.state).is_empty() and receipt.state.misses.is_empty(),"orc_schedule_abandon_mino_drops_only_unreturned_carry"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Defense.record(state).cleared == 1 and Bonds.hearts(state,Defense.JOB) == 1 and Bonds.hearts(state,Cargo.JOB) == 1 and profile.settings[Quest.LEGACY_FRIENDS].is_empty(),"orc_schedule_two_quest_records_independent")
	# Both NPCs are now known and incomplete: oldest offer first, then Mino.
	receipt = Scheduler.plan_start(profile,state,3,ctx,99,1)
	if not _check(receipt.get("ok",false) and receipt.decision.job == Defense.JOB and Defense.record(receipt.state).cleared == 1,"orc_schedule_retry_rotation_alden"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_finish(profile,state,3,"orc",false)
	if not _check(receipt.get("ok",false),"orc_schedule_retry_rotation_close"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_start(profile,state,4,ctx,99,0)
	_check(receipt.get("ok",false) and receipt.decision.job == Cargo.JOB and Cargo.ground_tokens(receipt.state).size() == 2,"orc_schedule_return_for_remaining_cargo")


func _riku_site(serial: int, token: String, kind: String) -> Dictionary:
	return {"verified_native":true,"ordinary":true,"serial":serial,"stage":"pyramid","token":token,"guest_job":"thief","guest_instance":45,"player_alive":true,"guest_alive":true,"site_valid":true,"site_instance":46,"site_kind":kind,"player_distance":1.0,"guest_distance":4.0}

func _riku_guardian(serial: int) -> Dictionary:
	var evidence := _riku_site(serial,Relic.GUARDIAN_TOKEN,"guardian")
	evidence.merge({"combat_death":true,"quest_spawn":true,"monster":Relic.GUARDIAN,"enemy_instance":51,"chamber_valid":true,"player_distance":8.0,"guest_distance":6.0},true)
	return evidence

func _riku_rules(native: Dictionary, classes: Dictionary) -> void:
	# Map/monster data shaped like the observed native table, but
	# objective evidence here is synthetic, not a native battle.
	var stages := native.duplicate(true)
	stages["pyramid"]["spawns"] = ["mummy","minorous","isis"]
	stages["pyramid"]["boss"] = "osiris"
	var monsters := {"minorous":{"hp":46,"mvp":false,"boss":""},"osiris":{"hp":19000,"mvp":true}}
	_check(Relic.native_contract(stages,classes,monsters),"riku_verified_ordinary_guardian_contract")
	var invalid := stages.duplicate(true)
	invalid["pyramid"]["spawns"] = ["minorous_fake","osiris"]
	_check(not Relic.native_contract(invalid,classes,monsters),"riku_no_partial_monster_id_match")
	invalid = stages.duplicate(true)
	invalid["pyramid"]["boss"] = "minorous"
	_check(not Relic.native_contract(invalid,classes,monsters),"riku_stage_boss_not_quest_guardian")
	var bad_mobs := monsters.duplicate(true)
	bad_mobs["minorous"]["mvp"] = true
	_check(not Relic.native_contract(stages,classes,bad_mobs),"riku_mvp_rejected")
	bad_mobs = monsters.duplicate(true)
	bad_mobs["minorous"]["hp"] = 0
	_check(not Relic.native_contract(stages,classes,bad_mobs),"riku_invalid_guardian_hp_rejected")
	var no_class := classes.duplicate(true)
	no_class.erase(Relic.JOB)
	_check(not Relic.native_contract(stages,no_class,monsters),"riku_missing_thief_class_rejected")
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	profile["materials"] = {"ordinary_relic":4}
	profile["settings"]["svv_offline_party"] = ["mage"]
	var original: Dictionary = profile.duplicate(true)
	var ctx := _schedule_context(stages,classes,Relic.STAGE)
	ctx["enabled_jobs"] = [Relic.JOB]
	ctx["monsters"] = monsters
	_check(Scheduler.assignments(state,profile,ctx) == {Relic.JOB:Relic.STAGE},"riku_scheduler_verified_native_contract")
	var ctx_missing := ctx.duplicate(true)
	ctx_missing["monsters"] = {}
	_check(not Scheduler.assignments(state,profile,ctx_missing).has(Relic.JOB),"riku_scheduler_missing_guardian_rejected")
	var chance := 0
	for roll in range(100):
		var draw := Scheduler.plan_start(profile,state,1,ctx,roll,0)
		if draw.get("ok",false) and draw.decision.job == Relic.JOB:
			chance += 1
	_check(chance == 20,"riku_scheduler_normal_twenty_percent")
	var locked := ctx.duplicate(true)
	locked["unlocked"] = false
	_check(not Scheduler.plan_start(profile,state,1,locked,0,0).get("ok",false),"riku_scheduler_locked_map_rejected")
	var receipt := Relic.plan(profile,state,"begin_fixture",1,Relic.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"riku_isolated_encounter"):
		return
	profile = receipt.profile
	state = receipt.state
	var moon := "riku_tablet_moon"
	var sun := "riku_tablet_sun"
	var star := "riku_tablet_star"
	_check(not Relic.plan(profile,state,"clue",1,Relic.STAGE,true,stages,classes,monsters,moon,_riku_site(1,moon,"tablet")).get("ok",false),"riku_no_clue_before_meet")
	receipt = Relic.plan(profile,state,"meet",1,Relic.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Relic.JOB) == 1 and not receipt.profile.settings[Quest.LEGACY_FRIENDS].has(Relic.JOB),"riku_meet_one_heart_no_recruit"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Relic.objective(state) == "clue" and Relic.missing_clues(state).size() == 3 and Relic.known_clues(state).is_empty(),"riku_initial_clues_hidden")
	_check(not Relic.plan(profile,state,"seal",1,Relic.STAGE,true,stages,classes,monsters,Relic.ORDER[0],_riku_site(1,Relic.ORDER[0],"seal")).get("ok",false),"riku_cannot_bruteforce_before_clues")
	_check(not Relic.plan(profile,state,"guardian",1,Relic.STAGE,true,stages,classes,monsters,Relic.GUARDIAN_TOKEN,_riku_guardian(1)).get("ok",false),"riku_guardian_before_puzzle_no_credit")
	_check(not Relic.plan(profile,state,"chest",1,Relic.STAGE,true,stages,classes,monsters,Relic.CHEST,_riku_site(1,Relic.CHEST,"chest")).get("ok",false),"riku_chest_locked_at_start")
	var evidence := _riku_site(1,star,"tablet")
	var bad := evidence.duplicate(true)
	bad["site_instance"] = 0
	_check(not Relic.interaction_ready(bad,"clue",1,Relic.STAGE,star),"riku_missing_physical_tablet")
	bad = evidence.duplicate(true)
	bad["player_distance"] = 3.01
	_check(not Relic.interaction_ready(bad,"clue",1,Relic.STAGE,star),"riku_distant_player_rejected")
	bad = evidence.duplicate(true)
	bad["guest_distance"] = 7.01
	_check(not Relic.interaction_ready(bad,"clue",1,Relic.STAGE,star),"riku_distant_guest_rejected")
	bad = evidence.duplicate(true)
	bad["guest_alive"] = false
	_check(not Relic.interaction_ready(bad,"clue",1,Relic.STAGE,star),"riku_downed_guest_rejected")
	bad = evidence.duplicate(true)
	bad["player_distance"] = INF
	_check(not Relic.interaction_ready(bad,"clue",1,Relic.STAGE,star),"riku_nonfinite_distance_rejected")
	bad = evidence.duplicate(true)
	bad["ordinary"] = false
	_check(not Relic.interaction_ready(bad,"clue",1,Relic.STAGE,star),"riku_special_mode_rejected")
	_check(not Relic.interaction_ready(evidence,"clue",2,Relic.STAGE,star) and not Relic.interaction_ready(evidence,"clue",1,"orc",star),"riku_old_run_and_wrong_map_rejected")
	_check(not Relic.interaction_ready(evidence,"clue",1,Relic.STAGE,sun),"riku_wrong_tablet_token_rejected")
	var before := profile.duplicate(true)
	receipt = Relic.plan(profile,state,"clue",1,Relic.STAGE,true,stages,classes,monsters,star,evidence)
	if not _check(receipt.get("ok",false) and Relic.known_clues(receipt.state) == [Relic.CLUES[star]],"riku_discover_star_first"):
		return
	_check(Quest.same(before,profile),"riku_pure_transaction_no_input_mutation")
	profile = receipt.profile
	state = receipt.state
	_check(not Relic.plan(profile,state,"clue",1,Relic.STAGE,true,stages,classes,monsters,star,evidence).get("ok",false),"riku_repeat_tablet_no_credit")
	for token in [moon,sun]:
		receipt = Relic.plan(profile,state,"clue",1,Relic.STAGE,true,stages,classes,monsters,token,_riku_site(1,token,"tablet"))
		if not _check(receipt.get("ok",false),"riku_read_" + token):
			return
		profile = receipt.profile
		state = receipt.state
	_check(Relic.objective(state) == "seal" and Relic.missing_clues(state).is_empty(),"riku_all_clues_unlock_seals")
	var journal := Journal.entry(Relic.JOB,{"name":"Riku","rarity":"Normal","role":"Đạo Tặc"},"Đạo Tặc",state,Catalog.resolve(stages),[],[],{},{},[])
	_check(journal.detail.contains("Bia đá đã đọc: 3/3") and journal.detail.contains(Relic.CLUES[moon]) and journal.action == "wait","riku_journal_known_clues_only")
	var token: String = Relic.ORDER[0]
	receipt = Relic.plan(profile,state,"seal",1,Relic.STAGE,true,stages,classes,monsters,token,_riku_site(1,token,"seal"))
	if not _check(receipt.get("ok",false) and Relic.record(receipt.state).prefix == [token],"riku_first_correct_seal"):
		return
	profile = receipt.profile
	state = receipt.state
	var wrong: String = Relic.ORDER[2]
	receipt = Relic.plan(profile,state,"seal",1,Relic.STAGE,true,stages,classes,monsters,wrong,_riku_site(1,wrong,"seal"))
	if not _check(receipt.get("ok",false) and receipt.feedback == "seal_reset" and Relic.record(receipt.state).prefix.is_empty() and Relic.known_clues(receipt.state).size() == 3,"riku_wrong_order_resets_input_preserves_clues"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Relic.plan(profile,state,"seal",1,Relic.STAGE,true,stages,classes,monsters,token,_riku_site(1,token,"seal"))
	if not _check(receipt.get("ok",false),"riku_retry_correct_first"):
		return
	profile = receipt.profile
	state = receipt.state
	var serialized: Variant = JSON.parse_string(JSON.stringify(state))
	_check(serialized is Dictionary and Relic.record(serialized).prefix == [token],"riku_same_run_partial_seal_roundtrip")
	var snapshot := {Relic.SNAPSHOT_KEY:{"schema":1,"serial":1,"stage":Relic.STAGE,"phase":"relic","relic":Relic.record(state),"hero":{"class":Relic.JOB,"offline_hp":100.0,"offline_downed":false,"offline_revive_t":0.0}}}
	_check(Relic.snapshot_matches(state,snapshot,Relic.STAGE),"riku_partial_puzzle_snapshot_exact")
	var changed := snapshot.duplicate(true)
	changed[Relic.SNAPSHOT_KEY]["relic"]["prefix"] = []
	_check(not Relic.snapshot_matches(state,changed,Relic.STAGE),"riku_stale_puzzle_snapshot_rejected")
	changed = snapshot.duplicate(true)
	changed[Relic.SNAPSHOT_KEY]["hero"]["class"] = "merchant"
	_check(not Relic.snapshot_matches(state,changed,Relic.STAGE),"riku_wrong_guest_snapshot_rejected")
	receipt = Relic.plan(profile,state,"abandon",1,Relic.STAGE,false,{},{},{})
	if not _check(receipt.get("ok",false) and Relic.record(receipt.state).prefix.is_empty() and Relic.known_clues(receipt.state).size() == 3 and receipt.state.misses.is_empty(),"riku_abandon_retains_clues_not_partial_order"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Relic.plan(profile,state,"begin_fixture",2,Relic.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"riku_next_encounter"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Relic.plan(profile,state,"meet",2,Relic.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Relic.JOB) == 1 and Relic.objective(receipt.state) == "seal","riku_next_run_remembers_all_clues"):
		return
	profile = receipt.profile
	state = receipt.state
	for seal in Relic.ORDER:
		receipt = Relic.plan(profile,state,"seal",2,Relic.STAGE,true,stages,classes,monsters,seal,_riku_site(2,seal,"seal"))
		if not _check(receipt.get("ok",false),"riku_activate_" + seal):
			return
		profile = receipt.profile
		state = receipt.state
	_check(receipt.feedback == "seal_open" and Relic.objective(state) == "guardian" and not Relic.record(state).guardian_defeated,"riku_solved_puzzle_not_guardian_credit")
	_check(not Relic.plan(profile,state,"chest",2,Relic.STAGE,true,stages,classes,monsters,Relic.CHEST,_riku_site(2,Relic.CHEST,"chest")).get("ok",false),"riku_chest_locked_until_guardian")
	evidence = _riku_guardian(2)
	bad = evidence.duplicate(true)
	bad["quest_spawn"] = false
	_check(not Relic.plan(profile,state,"guardian",2,Relic.STAGE,true,stages,classes,monsters,Relic.GUARDIAN_TOKEN,bad).get("ok",false),"riku_ordinary_minorous_death_no_credit")
	bad = evidence.duplicate(true)
	bad["combat_death"] = false
	_check(not Relic.interaction_ready(bad,"guardian",2,Relic.STAGE,Relic.GUARDIAN_TOKEN),"riku_guardian_despawn_no_credit")
	bad = evidence.duplicate(true)
	bad["monster"] = "osiris"
	_check(not Relic.interaction_ready(bad,"guardian",2,Relic.STAGE,Relic.GUARDIAN_TOKEN),"riku_mvp_death_no_credit")
	bad = evidence.duplicate(true)
	bad["guest_distance"] = 12.01
	_check(not Relic.interaction_ready(bad,"guardian",2,Relic.STAGE,Relic.GUARDIAN_TOKEN),"riku_guardian_outside_chamber_no_credit")
	receipt = Relic.plan(profile,state,"guardian",2,Relic.STAGE,true,stages,classes,monsters,Relic.GUARDIAN_TOKEN,evidence)
	if not _check(receipt.get("ok",false) and Relic.objective(receipt.state) == "chest" and Bonds.hearts(receipt.state,Relic.JOB) == 1,"riku_guardian_unlocks_chest_not_friend"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Relic.plan(profile,state,"guardian",2,Relic.STAGE,true,stages,classes,monsters,Relic.GUARDIAN_TOKEN,evidence).get("ok",false),"riku_guardian_replay_rejected")
	receipt = Relic.plan(profile,state,"abandon",2,Relic.STAGE,false,{},{},{})
	if not _check(receipt.get("ok",false) and Relic.objective(receipt.state) == "chest" and Relic.record(receipt.state).opened,"riku_preserve_solved_and_guardian_milestones"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Relic.plan(profile,state,"begin_fixture",3,Relic.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"riku_final_reencounter"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Relic.plan(profile,state,"meet",3,Relic.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Relic.objective(receipt.state) == "chest","riku_no_repeated_guardian_farming"):
		return
	profile = receipt.profile
	state = receipt.state
	var stale := state.duplicate(true)
	stale["last_run_serial"] = 0
	_check(not Relic.plan(profile,stale,"chest",3,Relic.STAGE,true,stages,classes,monsters,Relic.CHEST,_riku_site(3,Relic.CHEST,"chest")).get("ok",false),"riku_stale_expected_checkpoint_rejected")
	receipt = Relic.plan(profile,state,"chest",3,Relic.STAGE,true,stages,classes,monsters,Relic.CHEST,_riku_site(3,Relic.CHEST,"chest"))
	if not _check(receipt.get("ok",false) and Relic.objective(receipt.state) == "friend" and Bonds.hearts(receipt.state,Relic.JOB) == 2 and receipt.profile.settings[Quest.LEGACY_FRIENDS].count(Relic.JOB) == 1 and receipt.state.active_run.is_empty(),"riku_relic_recruits_atomically"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Quest.same(profile.materials,original.materials) and profile.settings.svv_offline_party == original.settings.svv_offline_party,"riku_no_inventory_or_roster_mutation")
	journal = Journal.entry(Relic.JOB,{"name":"Riku","role":"Đạo Tặc"},"Đạo Tặc",state,Catalog.resolve(stages),[Relic.JOB],[],{},{},[])
	_check(journal.action == "party" and journal.hearts == 2 and journal.detail.contains("Đã hoàn thành Bí mật kho báu Pyramid."),"riku_completed_journal_invitable")
	_check(not Relic.plan(profile,state,"chest",3,Relic.STAGE,true,stages,classes,monsters,Relic.CHEST,_riku_site(3,Relic.CHEST,"chest")).get("ok",false),"riku_final_chest_no_replay")
	var broken := state.duplicate(true)
	broken[Relic.KEY]["prefix"] = [Relic.ORDER[2]]
	_check(Relic.record(broken).is_empty(),"riku_malformed_seal_prefix_rejected")
	broken = state.duplicate(true)
	broken[Relic.KEY]["guardian_defeated"] = false
	_check(Relic.record(broken).is_empty(),"riku_delivery_without_guardian_invalid")
	_check(not Relic.plan(_schedule_profile(Bonds.fresh(),[],{Relic.JOB:{"kills_at_start":0}}),Bonds.fresh(),"begin_fixture",1,Relic.STAGE,true,stages,classes,monsters).get("ok",false),"riku_old_pending_quest_preserved")


func _riku_schedule_rules(native: Dictionary, classes: Dictionary) -> void:
	var stages := native.duplicate(true)
	stages["pyramid"]["spawns"] = ["minorous"]
	var monsters := {"minorous":{"hp":46,"mvp":false,"boss":""}}
	var ctx := _schedule_context(stages,classes,Relic.STAGE)
	ctx["enabled_jobs"] = [Relic.JOB]
	ctx["monsters"] = monsters
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	var receipt := Scheduler.plan_start(profile,state,1,ctx,0,0)
	if not _check(receipt.get("ok",false) and receipt.decision.job == Relic.JOB and receipt.state.active_run.scheduler_version == 1 and receipt.state.has(Relic.KEY),"riku_scheduler_durable_choice"):
		return
	profile = receipt.profile
	state = receipt.state
	var resumed := Scheduler.plan_start(profile,state,1,ctx,99,9)
	_check(resumed.get("status") == "existing" and resumed.decision == receipt.decision,"riku_scheduler_no_reroll")
	receipt = Relic.plan(profile,state,"meet",1,Relic.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"riku_scheduler_adopt_choice"):
		return
	profile = receipt.profile
	state = receipt.state
	for token in Relic.CLUES:
		receipt = Relic.plan(profile,state,"clue",1,Relic.STAGE,true,stages,classes,monsters,token,_riku_site(1,token,"tablet"))
		if not _check(receipt.get("ok",false),"riku_scheduler_read_" + token):
			return
		profile = receipt.profile
		state = receipt.state
	var seal: String = Relic.ORDER[0]
	receipt = Relic.plan(profile,state,"seal",1,Relic.STAGE,true,stages,classes,monsters,seal,_riku_site(1,seal,"seal"))
	if not _check(receipt.get("ok",false),"riku_scheduler_partial_seal"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Scheduler.plan_finish(profile,state,1,Relic.STAGE,false)
	_check(receipt.get("ok",false) and Relic.record(receipt.state).prefix.is_empty() and Relic.known_clues(receipt.state).size() == 3 and receipt.state.active_run.is_empty() and receipt.state.misses.is_empty(),"riku_scheduler_abandon_preserves_only_milestones")


func _cole_evidence(serial: int, token: String, attempt: int, enemy: int = 81) -> Dictionary:
	return {"verified_native":true,"ordinary":true,"serial":serial,"stage":Bounty.STAGE,"token":token,"attempt":attempt,
		"guest_job":Bounty.JOB,"guest_instance":80,"site_kind":"cole","site_valid":true,"site_instance":80,
		"player_alive":true,"guest_alive":true,"player_distance":1.0,"guest_distance":1.0,
		"quest_spawn":true,"monster":Bounty.CONTRACTS[token],"enemy_instance":enemy,"enemy_alive":true,
		"clock_verified":true,"elapsed":0.0,"combat_death":false}

func _cole_rules(native: Dictionary, classes: Dictionary) -> void:
	var stages := native.duplicate(true)
	stages["mjolnir"]["spawns"] = ["argos","iron_fist","skel_worker","hornet","steel_chocho"]
	var monsters := {"argos":{"hp":44},"iron_fist":{"hp":40},"skel_worker":{"hp":36},"hornet":{"hp":22}}
	_check(Bounty.native_contract(stages,classes,monsters),"cole_three_ordinary_native_species")
	var bad := stages.duplicate(true)
	bad["mjolnir"]["spawns"] = ["argos_fake","iron_fist","skel_worker"]
	_check(not Bounty.native_contract(bad,classes,monsters),"cole_exact_spawn_ids")
	bad = monsters.duplicate(true)
	bad["argos"]["mvp"] = true
	_check(not Bounty.native_contract(stages,classes,bad),"cole_mvp_not_valid_quarry")
	bad = classes.duplicate(true)
	bad.erase(Bounty.JOB)
	_check(not Bounty.native_contract(stages,bad,monsters),"cole_missing_class_rejected")
	_check(Bonds.JOB_RARITY[Bounty.JOB] == "Rare" and Bonds.BASE_CHANCE["Rare"] == 8,"cole_rare_eight_percent_design")
	var clock := BountyClock.new()
	_check(not clock.bind(1,1,"bad",80,81),"cole_clock_invalid_contract")
	_check(clock.bind(1,1,"cole_argos",80,81),"cole_clock_bind_identity")
	for i in range(20):
		clock.sample(1,1,"cole_argos",Bounty.STAGE,80,81,true,false,0.25)
	_check(is_equal_approx(clock.elapsed,5.0),"cole_clock_active_simulation")
	var paused := clock.sample(1,1,"cole_argos",Bounty.STAGE,80,81,true,true,120.0)
	_check(paused.get("clock_verified",false) and is_equal_approx(float(paused.get("elapsed",-1)),5.0),"cole_clock_pause_no_progress")
	_check(clock.sample(1,1,"cole_argos",Bounty.STAGE,80,82,true,false,0.1).is_empty() and not clock.valid,"cole_clock_wrong_enemy_invalidates")
	_check(clock.sample(1,1,"cole_argos",Bounty.STAGE,80,81,true,false,0.1).is_empty(),"cole_clock_invalid_cannot_resume")
	clock.bind(1,1,"cole_argos",80,81)
	_check(clock.sample(1,1,"cole_argos",Bounty.STAGE,80,81,true,false,1.0).is_empty(),"cole_clock_discontinuous_delta_rejected")
	clock.bind(1,1,"cole_argos",80,81)
	_check(clock.sample(1,1,"cole_argos","orc",80,81,true,false,0.1).is_empty(),"cole_clock_wrong_map")
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	profile["materials"] = {"ordinary_proof":5}
	profile["settings"]["svv_offline_party"] = ["mage"]
	var original := profile.duplicate(true)
	var ctx := _schedule_context(stages,classes,Bounty.STAGE)
	ctx["enabled_jobs"] = [Bounty.JOB]
	ctx["monsters"] = monsters
	_check(Scheduler.assignments(state, profile, ctx) == {Bounty.JOB:Bounty.STAGE}, "cole_scheduler_eligible")
	var scheduled := Scheduler.plan_start(profile, state, 1, ctx, 7, 0)
	_check(scheduled.get("ok", false) and scheduled.decision.job == Bounty.JOB, "cole_scheduler_eighth_roll_hits")
	var missed := Scheduler.plan_start(profile, state, 1, ctx, 8, 0)
	_check(missed.get("ok", false) and missed.decision.job == "", "cole_scheduler_ninth_roll_misses")
	var token := "cole_argos"
	var receipt := Bounty.plan(profile,state,"begin_fixture",1,Bounty.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"cole_encounter_selected"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Bounty.plan(profile,state,"select",1,Bounty.STAGE,true,stages,classes,monsters,token,_cole_evidence(1,token,1)).get("ok",false),"cole_no_contract_before_meet")
	receipt = Bounty.plan(profile,state,"meet",1,Bounty.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Bounty.JOB) == 1 and Bounty.available(receipt.state).size() == 3,"cole_meet_three_choices"):
		return
	profile = receipt.profile
	state = receipt.state
	var evidence := _cole_evidence(1,token,1)
	bad = evidence.duplicate(true)
	bad["site_instance"] = 82
	_check(not Bounty.plan(profile,state,"select",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_no_remote_board_grant")
	bad = evidence.duplicate(true)
	bad["player_distance"] = 3.01
	_check(not Bounty.plan(profile,state,"select",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_distant_selection")
	var before := profile.duplicate(true)
	receipt = Bounty.plan(profile,state,"select",1,Bounty.STAGE,true,stages,classes,monsters,token,evidence)
	if not _check(receipt.get("ok",false) and Bounty.record(receipt.state).phase == "tracking" and Bounty.available(receipt.state).is_empty(),"cole_choose_one_contract"):
		return
	_check(Quest.same(before,profile),"cole_transaction_no_mutation")
	profile = receipt.profile
	state = receipt.state
	_check(not Bounty.plan(profile,state,"select",1,Bounty.STAGE,true,stages,classes,monsters,"cole_iron_fist",_cole_evidence(1,"cole_iron_fist",2)).get("ok",false),"cole_cannot_stack_contracts")
	bad = evidence.duplicate(true)
	bad["combat_death"] = true
	_check(not Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_no_kill_before_contact")
	bad = evidence.duplicate(true)
	bad["player_distance"] = 8.01
	_check(not Bounty.plan(profile,state,"contact",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_distant_contact_rejected")
	bad = evidence.duplicate(true)
	bad["quest_spawn"] = false
	_check(not Bounty.plan(profile,state,"contact",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_ordinary_monster_not_quarry")
	receipt = Bounty.plan(profile,state,"contact",1,Bounty.STAGE,true,stages,classes,monsters,token,evidence)
	if not _check(receipt.get("ok",false) and Bounty.record(receipt.state).phase == "hunt" and Bounty.record(receipt.state).enemy_id == "81","cole_contact_binds_exact_quarry"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Bounty.plan(profile,state,"contact",1,Bounty.STAGE,true,stages,classes,monsters,token,evidence).get("ok",false),"cole_contact_cannot_reset_timer")
	evidence["combat_death"] = true
	evidence["enemy_alive"] = false
	evidence["elapsed"] = 42.0
	bad = evidence.duplicate(true)
	bad["enemy_instance"] = 82
	_check(not Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_same_species_other_instance_no_credit")
	bad = evidence.duplicate(true)
	bad["attempt"] = 2
	_check(not Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_stale_attempt_no_credit")
	bad = evidence.duplicate(true)
	bad["clock_verified"] = false
	_check(not Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_unverified_clock_no_credit")
	bad = evidence.duplicate(true)
	bad["elapsed"] = 45.01
	_check(not Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_late_kill_no_credit")
	bad = evidence.duplicate(true)
	bad["guest_alive"] = false
	_check(not Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_downed_guest_no_credit")
	bad = evidence.duplicate(true)
	bad["guest_distance"] = 12.01
	_check(not Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_distant_guest_no_credit")
	_check(not Bounty.plan(profile,state,"expire",1,Bounty.STAGE,true,stages,classes,monsters,token,evidence).get("ok",false),"cole_no_early_expiration")
	receipt = Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,evidence)
	if not _check(receipt.get("ok",false) and Bounty.record(receipt.state).phase == "proof" and Bounty.record(receipt.state).claimed.is_empty(),"cole_death_earns_unclaimed_proof"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Bounty.plan(profile,state,"kill",1,Bounty.STAGE,true,stages,classes,monsters,token,evidence).get("ok",false),"cole_death_replay_rejected")
	bad = _cole_evidence(1,token,1)
	bad["player_distance"] = 4.0
	_check(not Bounty.plan(profile,state,"claim",1,Bounty.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"cole_must_return_to_guest")
	receipt = Bounty.plan(profile,state,"claim",1,Bounty.STAGE,true,stages,classes,monsters,token,_cole_evidence(1,token,1))
	if not _check(receipt.get("ok",false) and Bounty.record(receipt.state).claimed == [token] and Bonds.hearts(receipt.state,Bounty.JOB) == 1 and Bounty.available(receipt.state).size() == 2,"cole_first_contract_confirmed_not_friend"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Bounty.plan(profile,state,"select",1,Bounty.STAGE,true,stages,classes,monsters,token,_cole_evidence(1,token,2)).get("ok",false),"cole_no_repeat_completed_contract")
	token = "cole_iron_fist"
	receipt = Bounty.plan(profile,state,"select",1,Bounty.STAGE,true,stages,classes,monsters,token,_cole_evidence(1,token,2,82))
	if not _check(receipt.get("ok",false),"cole_select_second"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Bounty.plan(profile,state,"contact",1,Bounty.STAGE,true,stages,classes,monsters,token,_cole_evidence(1,token,2,82))
	if not _check(receipt.get("ok",false),"cole_second_contact"):
		return
	profile = receipt.profile
	state = receipt.state
	var saved := {Bounty.SNAPSHOT_KEY:{"schema":1,"serial":1,"stage":Bounty.STAGE,"phase":"bounty","bounty":Bounty.record(state),"hero":{"class":Bounty.JOB,"offline_hp":100.0,"offline_downed":false,"offline_revive_t":0.0}}}
	_check(Bounty.snapshot_matches(state,saved,Bounty.STAGE),"cole_exact_running_hunt_snapshot")
	var tampered := saved.duplicate(true)
	tampered[Bounty.SNAPSHOT_KEY]["bounty"]["enemy_id"] = "999"
	_check(not Bounty.snapshot_matches(state,tampered,Bounty.STAGE),"cole_wrong_quarry_snapshot_rejected")
	_check(not Bounty.plan(profile,state,"resume_cancel",1,Bounty.STAGE,true,stages,classes,monsters,"",{"snapshot":tampered}).get("ok",false),"cole_wrong_snapshot_cannot_cancel")
	var cancel := Bounty.plan(profile,state,"resume_cancel",1,Bounty.STAGE,true,stages,classes,monsters,"",{"snapshot":saved})
	_check(cancel.get("ok",false) and Bounty.record(cancel.state).phase == "idle" and Bounty.record(cancel.state).enemy_id.is_empty() and Bounty.record(cancel.state).attempt == 2 and Bounty.record(cancel.state).claimed == ["cole_argos"] and Bounty.active(cancel.state,1,Bounty.STAGE),"cole_resume_cancels_only_unconfirmed_attempt")
	_check(not Bounty.plan(cancel.profile,cancel.state,"resume_cancel",1,Bounty.STAGE,true,stages,classes,monsters,"",{"snapshot":saved}).get("ok",false),"cole_old_hunt_snapshot_cannot_replay")

	evidence = _cole_evidence(1,token,2,82)
	evidence["elapsed"] = 45.25
	receipt = Bounty.plan(profile,state,"expire",1,Bounty.STAGE,true,stages,classes,monsters,token,evidence)
	if not _check(receipt.get("ok",false) and Bounty.record(receipt.state).claimed == ["cole_argos"] and Bounty.record(receipt.state).phase == "idle" and receipt.state.active_run.is_empty() and receipt.state.misses.is_empty(),"cole_expiry_retires_unfinished_only"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Bounty.plan(profile,state,"begin_fixture",2,Bounty.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"cole_reencounter"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Bounty.plan(profile,state,"meet",2,Bounty.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Bounty.available(receipt.state).size() == 2,"cole_can_choose_alternative"):
		return
	profile = receipt.profile
	state = receipt.state
	token = "cole_skel_worker"
	evidence = _cole_evidence(2,token,3,83)
	for event in ["select","contact","kill"]:
		if event == "kill":
			evidence["combat_death"] = true
			evidence["enemy_alive"] = false
			evidence["elapsed"] = 45.0
		receipt = Bounty.plan(profile,state,event,2,Bounty.STAGE,true,stages,classes,monsters,token,evidence)
		if not _check(receipt.get("ok",false),"cole_alternative_" + event):
			return
		profile = receipt.profile
		state = receipt.state
	var serialized: Variant = JSON.parse_string(JSON.stringify(state))
	_check(serialized is Dictionary and Bounty.record(serialized).phase == "proof","cole_record_roundtrip")
	var stale := state.duplicate(true)
	stale["last_run_serial"] = 0
	_check(not Bounty.plan(profile,stale,"claim",2,Bounty.STAGE,true,stages,classes,monsters,token,_cole_evidence(2,token,3)).get("ok",false),"cole_stale_expected_rejected")
	receipt = Bounty.plan(profile,state,"claim",2,Bounty.STAGE,true,stages,classes,monsters,token,_cole_evidence(2,token,3))
	if not _check(receipt.get("ok",false) and Bounty.record(receipt.state).delivered and Bonds.hearts(receipt.state,Bounty.JOB) == 2 and receipt.profile.settings[Quest.LEGACY_FRIENDS].count(Bounty.JOB) == 1,"cole_two_distinct_claims_recruit"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Quest.same(profile.materials,original.materials) and profile.settings.svv_offline_party == original.settings.svv_offline_party,"cole_inventory_roster_unchanged")
	_check(not Bounty.plan(profile,state,"claim",2,Bounty.STAGE,true,stages,classes,monsters,token,_cole_evidence(2,token,3)).get("ok",false),"cole_final_claim_no_replay")
	var row := Journal.entry(Bounty.JOB,{"name":"Cole","rarity":"Rare","role":"Xạ thủ"},"Xạ thủ",state,Catalog.resolve(stages),[Bounty.JOB],[],{},{},[])
	_check(row.action == "party" and row.hearts == 2 and row.detail.contains("Đã hoàn thành Hợp đồng săn thưởng"),"cole_completed_journal")
	var malformed := state.duplicate(true)
	malformed[Bounty.KEY]["claimed"] = ["cole_argos","cole_argos"]
	_check(Bounty.record(malformed).is_empty(),"cole_duplicate_claim_invalid")
	_check(not Bounty.plan(_schedule_profile(Bonds.fresh(),[],{Bounty.JOB:{"kills_at_start":0}}),Bonds.fresh(),"begin_fixture",1,Bounty.STAGE,true,stages,classes,monsters).get("ok",false),"cole_legacy_pending_preserved")


func _haneul_evidence(serial: int, token: String, attempt: int) -> Dictionary:
	return {"verified_native":true,"ordinary":true,"serial":serial,"stage":Trial.STAGE,"token":token,"attempt":attempt,
		"guest_job":Trial.JOB,"guest_instance":91,"player_instance":90,"ring_instance":92,"ring_valid":true,
		"player_alive":true,"guest_alive":true,"player_distance":0.5,"guest_distance":2.0}

func _haneul_pulse(tracker, serial: int, attempt: int, safe: bool) -> Dictionary:
	var receipt: Dictionary = {}
	var player_at := Vector3(6.0 if safe else 3.0,0,0)
	for tick in range(10):
		receipt = tracker.sample(serial,attempt,Trial.STAGE,92,90,91,true,false,true,true,0.25,player_at,Vector3(2,0,0))
	var e := _haneul_evidence(serial,Trial.DRILL_TOKEN,attempt)
	e.merge(receipt,true)
	return e

func _haneul_rules(native: Dictionary, classes: Dictionary) -> void:
	var stages := native.duplicate(true)
	stages[Trial.STAGE]["spawns"] = ["freezer","heater","permeter","solider"]
	var monsters := {"heater":{"hp":36,"mvp":false,"boss":""}}
	_check(Trial.native_contract(stages,classes,monsters),"haneul_native_ordinary_heater_contract")
	var bad := stages.duplicate(true)
	bad[Trial.STAGE]["spawns"] = ["heater_fake"]
	_check(not Trial.native_contract(bad,classes,monsters),"haneul_no_partial_spawn_id")
	bad = monsters.duplicate(true)
	bad["heater"]["mvp"] = true
	_check(not Trial.native_contract(stages,classes,bad),"haneul_mvp_rejected")
	bad = classes.duplicate(true)
	bad.erase(Trial.JOB)
	_check(not Trial.native_contract(stages,bad,monsters),"haneul_class_required")
	_check(Bonds.JOB_RARITY[Trial.JOB] == "Rare","haneul_rare")
	var tracker := Reaction.new()
	var center := Vector3.ZERO
	_check(not tracker.bind(1,1,92,90,91,center,Vector3(2,0,0),center),"haneul_start_inside_required")
	_check(not tracker.bind(1,1,92,90,90,center,center,center),"haneul_distinct_hero_instances")
	_check(tracker.bind(1,1,92,90,91,center,center,Vector3(2,0,0)),"haneul_tracker_binds_ring_heroes")
	_check(tracker.sample(1,1,Trial.STAGE,92,90,91,true,true,true,true,60.0,center,center).is_empty() and tracker.elapsed == 0.0,"haneul_paused_clock_frozen")
	_check(tracker.sample(1,1,Trial.STAGE,92,90,91,true,false,true,true,0.25,Vector3(6,0,0),center).is_empty(),"haneul_early_exit_not_yet_credit")
	_check(tracker.sample(1,1,Trial.STAGE,93,90,91,true,false,true,true,0.25,center,center).is_empty() and not tracker.valid,"haneul_wrong_ring_invalidates")
	tracker.bind(1,1,92,90,91,center,center,center)
	_check(tracker.sample(1,1,Trial.STAGE,92,90,91,true,false,true,true,0.5,center,center).is_empty() and not tracker.valid,"haneul_discontinuous_clock_rejected")
	tracker.bind(1,1,92,90,91,center,center,center)
	_check(tracker.sample(1,1,Trial.STAGE,92,90,91,true,false,true,false,0.25,center,center).is_empty() and not tracker.valid,"haneul_downed_mentor_invalidates")
	tracker.bind(1,1,92,90,91,center,center,center)
	_check(tracker.sample(1,1,Trial.STAGE,92,90,91,true,false,true,true,0.25,center,Vector3(11,0,0)).is_empty() and not tracker.valid,"haneul_mentor_leash_required")
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	profile["materials"] = {"ordinary":6}
	profile["settings"]["svv_offline_party"] = ["mage"]
	var original := profile.duplicate(true)
	var ctx := _schedule_context(stages,classes,Trial.STAGE)
	ctx["enabled_jobs"] = [Trial.JOB]
	ctx["monsters"] = monsters
	_check(Scheduler.assignments(state,profile,ctx).get(Trial.JOB) == Trial.STAGE,"haneul_scheduler_eligible")
	var selected := Scheduler.plan_start(profile,state,1,ctx,7,0)
	_check(selected.get("ok",false) and selected.get("decision",{}).get("job") == Trial.JOB and selected["state"].has(Trial.KEY),"haneul_scheduler_eighth_roll_hits")
	var missed := Scheduler.plan_start(profile,state,1,ctx,8,0)
	_check(missed.get("ok",false) and missed.get("decision",{}).get("job") == "","haneul_scheduler_ninth_roll_misses")
	var locked := ctx.duplicate(true)
	locked["unlocked"] = false
	_check(Scheduler.assignments(state,profile,locked).is_empty(),"haneul_scheduler_map_locked")
	if selected.get("ok",false):
		var resumed := Scheduler.plan_start(selected["profile"],selected["state"],1,ctx,99,0)
		_check(resumed.get("status") == "existing" and Quest.same(resumed["decision"],selected["decision"]),"haneul_scheduler_resume_stable")
		var finished := Scheduler.plan_finish(selected["profile"],selected["state"],1,Trial.STAGE,false)
		_check(finished.get("ok",false) and finished["state"]["active_run"].is_empty(),"haneul_scheduler_abandon_closes")
	_check(Quest.same(profile,original),"haneul_scheduler_read_only_input")
	var token: String = Trial.DRILL_TOKEN
	var receipt := Trial.plan(profile,state,"begin_fixture",1,Trial.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"haneul_isolated_encounter"):
		return
	profile = receipt.profile
	state = receipt.state
	var e := _haneul_evidence(1,token,1)
	_check(not Trial.plan(profile,state,"arm",1,Trial.STAGE,true,stages,classes,monsters,token,e).get("ok",false),"haneul_no_drill_before_meet")
	receipt = Trial.plan(profile,state,"meet",1,Trial.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Trial.JOB) == 1,"haneul_meet_not_recruit"):
		return
	profile = receipt.profile
	state = receipt.state
	bad = e.duplicate(true)
	bad["player_distance"] = 1.51
	_check(not Trial.plan(profile,state,"arm",1,Trial.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"haneul_arm_from_outside_rejected")
	bad = e.duplicate(true)
	bad["ring_instance"] = 0
	_check(not Trial.plan(profile,state,"arm",1,Trial.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"haneul_no_physical_ring_no_arm")
	bad = e.duplicate(true)
	bad["guest_alive"] = false
	_check(not Trial.plan(profile,state,"arm",1,Trial.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"haneul_downed_mentor_no_arm")
	var before := profile.duplicate(true)
	receipt = Trial.plan(profile,state,"arm",1,Trial.STAGE,true,stages,classes,monsters,token,e)
	if not _check(receipt.get("ok",false) and Trial.record(receipt.state).pulse_id == "92" and Trial.record(receipt.state).dodges == 0,"haneul_arm_not_dodge_credit"):
		return
	_check(Quest.same(profile,before),"haneul_pure_transaction")
	profile = receipt.profile
	state = receipt.state
	_check(not Trial.plan(profile,state,"arm",1,Trial.STAGE,true,stages,classes,monsters,token,_haneul_evidence(1,token,2)).get("ok",false),"haneul_cannot_rearm_active_pulse")
	e.merge({"clock_verified":true,"started_inside":true,"elapsed":2.49,"player_distance":6.0},true)
	_check(not Trial.plan(profile,state,"pulse",1,Trial.STAGE,true,stages,classes,monsters,token,e).get("ok",false),"haneul_no_early_result")
	tracker.bind(1,1,92,90,91,center,center,Vector3(2,0,0))
	e = _haneul_pulse(tracker,1,1,false)
	receipt = Trial.plan(profile,state,"pulse",1,Trial.STAGE,true,stages,classes,monsters,token,e)
	if not _check(receipt.get("ok",false) and receipt.feedback == "dodge_retry" and Trial.record(receipt.state).dodges == 0 and Trial.record(receipt.state).pulse_id.is_empty(),"haneul_failed_dodge_retry"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Trial.plan(profile,state,"pulse",1,Trial.STAGE,true,stages,classes,monsters,token,e).get("ok",false),"haneul_pulse_replay_rejected")
	receipt = Trial.plan(profile,state,"arm",1,Trial.STAGE,true,stages,classes,monsters,token,_haneul_evidence(1,token,2))
	if not _check(receipt.get("ok",false),"haneul_retry_new_attempt"):
		return
	profile = receipt.profile
	state = receipt.state
	tracker.bind(1,2,92,90,91,center,center,Vector3(2,0,0))
	e = _haneul_pulse(tracker,1,2,true)
	bad = e.duplicate(true)
	bad["ring_instance"] = 93
	_check(not Trial.plan(profile,state,"pulse",1,Trial.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"haneul_wrong_ring_result_rejected")
	bad = e.duplicate(true)
	bad["attempt"] = 1
	_check(not Trial.plan(profile,state,"pulse",1,Trial.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"haneul_stale_attempt_rejected")
	bad = e.duplicate(true)
	bad["clock_verified"] = false
	_check(not Trial.plan(profile,state,"pulse",1,Trial.STAGE,true,stages,classes,monsters,token,bad).get("ok",false),"haneul_unverified_clock_rejected")
	receipt = Trial.plan(profile,state,"pulse",1,Trial.STAGE,true,stages,classes,monsters,token,e)
	if not _check(receipt.get("ok",false) and receipt.feedback == "dodge_pass" and Trial.record(receipt.state).dodges == 1,"haneul_first_dodge"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Trial.plan(profile,state,"arm",1,Trial.STAGE,true,stages,classes,monsters,token,_haneul_evidence(1,token,3))
	if not _check(receipt.get("ok",false),"haneul_arm_before_abandon"):
		return
	profile = receipt.profile
	state = receipt.state
	# Interruption is retryable only for a verified active ring and
	# non-credit clock/leash cause. No grant or loss of completed drills.
	var interrupted := _haneul_evidence(1,token,3)
	interrupted.merge({"interrupted":true,"cause":"clock_discontinuity"},true)
	var retry := Trial.plan(profile,state,"cancel_pulse",1,Trial.STAGE,true,stages,classes,monsters,token,interrupted)
	_check(retry.get("ok",false) and retry.feedback == "pulse_retry" and Trial.record(retry.state).dodges == 1 and Trial.record(retry.state).pulse_id.is_empty() and Trial.active(retry.state,1,Trial.STAGE),"haneul_interruption_retry_keeps_run_and_drill")
	_check(not Trial.plan(retry.profile,retry.state,"cancel_pulse",1,Trial.STAGE,true,stages,classes,monsters,token,interrupted).get("ok",false),"haneul_interrupted_pulse_no_replay")
	var wrong_interrupt := interrupted.duplicate(true)
	wrong_interrupt["ring_instance"] = 999
	_check(not Trial.plan(profile,state,"cancel_pulse",1,Trial.STAGE,true,stages,classes,monsters,token,wrong_interrupt).get("ok",false),"haneul_wrong_ring_cannot_cancel")
	wrong_interrupt = interrupted.duplicate(true)
	wrong_interrupt["cause"] = "identity_or_scope"
	_check(not Trial.plan(profile,state,"cancel_pulse",1,Trial.STAGE,true,stages,classes,monsters,token,wrong_interrupt).get("ok",false),"haneul_bad_identity_not_retryable")
	var saved := {Trial.SNAPSHOT_KEY:{"schema":1,"serial":1,"stage":Trial.STAGE,"phase":"martial","martial":Trial.record(state),"hero":{"class":Trial.JOB,"offline_hp":100.0,"offline_downed":false,"offline_revive_t":0.0}}}
	_check(Trial.snapshot_matches(state,saved,Trial.STAGE),"haneul_exact_active_pulse_snapshot")
	var bad_snapshot := saved.duplicate(true)
	bad_snapshot[Trial.SNAPSHOT_KEY]["martial"]["pulse_id"] = "999"
	_check(not Trial.snapshot_matches(state,bad_snapshot,Trial.STAGE),"haneul_wrong_pulse_snapshot_rejected")
	_check(not Trial.plan(profile,state,"resume_cancel",1,Trial.STAGE,true,stages,classes,monsters,"",{"snapshot":bad_snapshot}).get("ok",false),"haneul_wrong_snapshot_cannot_cancel")
	var cancel := Trial.plan(profile,state,"resume_cancel",1,Trial.STAGE,true,stages,classes,monsters,"",{"snapshot":saved})
	_check(cancel.get("ok",false) and Trial.record(cancel.state).dodges == 1 and Trial.record(cancel.state).pulse_id.is_empty() and Trial.record(cancel.state).attempt == 3 and Trial.active(cancel.state,1,Trial.STAGE),"haneul_restart_keeps_finished_drills_only")
	_check(not Trial.plan(cancel.profile,cancel.state,"resume_cancel",1,Trial.STAGE,true,stages,classes,monsters,"",{"snapshot":saved}).get("ok",false),"haneul_stale_live_pulse_cannot_replay")

	receipt = Trial.plan(profile,state,"abandon",1,Trial.STAGE,false,{},{},{})
	if not _check(receipt.get("ok",false) and Trial.record(receipt.state).dodges == 1 and Trial.record(receipt.state).pulse_id.is_empty() and receipt.state.active_run.is_empty() and receipt.state.misses.is_empty(),"haneul_abandon_keeps_completed_drills_only"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Trial.plan(profile,state,"begin_fixture",2,Trial.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"haneul_reencounter"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Trial.plan(profile,state,"meet",2,Trial.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Trial.record(receipt.state).dodges == 1,"haneul_remembers_training"):
		return
	profile = receipt.profile
	state = receipt.state
	for attempt in [4,5]:
		receipt = Trial.plan(profile,state,"arm",2,Trial.STAGE,true,stages,classes,monsters,token,_haneul_evidence(2,token,attempt))
		if not _check(receipt.get("ok",false),"haneul_arm_%d" % attempt):
			return
		profile = receipt.profile
		state = receipt.state
		tracker.bind(2,attempt,92,90,91,center,center,Vector3(2,0,0))
		receipt = Trial.plan(profile,state,"pulse",2,Trial.STAGE,true,stages,classes,monsters,token,_haneul_pulse(tracker,2,attempt,true))
		if not _check(receipt.get("ok",false),"haneul_dodge_%d" % attempt):
			return
		profile = receipt.profile
		state = receipt.state
	_check(Trial.objective(state) == "spar" and Trial.record(state).dodges == 3 and Bonds.hearts(state,Trial.JOB) == 1,"haneul_three_drills_unlock_spar")
	e = _haneul_evidence(2,"haneul_report",5)
	e.merge({"site_kind":"mentor","site_valid":true,"site_instance":91},true)
	_check(not Trial.plan(profile,state,"report",2,Trial.STAGE,true,stages,classes,monsters,"haneul_report",e).get("ok",false),"haneul_no_recruit_before_spar")
	var death := _haneul_evidence(2,Trial.FOE_TOKEN,5)
	death.merge({"quest_spawn":true,"combat_death":true,"monster":Trial.FOE,"enemy_instance":93,"arena_valid":true},true)
	bad = death.duplicate(true)
	bad["quest_spawn"] = false
	_check(not Trial.plan(profile,state,"spar",2,Trial.STAGE,true,stages,classes,monsters,Trial.FOE_TOKEN,bad).get("ok",false),"haneul_regular_heater_not_spar")
	bad = death.duplicate(true)
	bad["combat_death"] = false
	_check(not Trial.plan(profile,state,"spar",2,Trial.STAGE,true,stages,classes,monsters,Trial.FOE_TOKEN,bad).get("ok",false),"haneul_despawn_no_credit")
	bad = death.duplicate(true)
	bad["guest_distance"] = 12.01
	_check(not Trial.plan(profile,state,"spar",2,Trial.STAGE,true,stages,classes,monsters,Trial.FOE_TOKEN,bad).get("ok",false),"haneul_spar_outside_arena_rejected")
	receipt = Trial.plan(profile,state,"spar",2,Trial.STAGE,true,stages,classes,monsters,Trial.FOE_TOKEN,death)
	if not _check(receipt.get("ok",false) and Trial.objective(receipt.state) == "report" and Bonds.hearts(receipt.state,Trial.JOB) == 1,"haneul_spar_then_report"):
		return
	profile = receipt.profile
	state = receipt.state
	var serialized: Variant = JSON.parse_string(JSON.stringify(state))
	_check(serialized is Dictionary and Trial.record(serialized).sparred,"haneul_completed_spar_roundtrip")
	_check(not Trial.plan(profile,state,"spar",2,Trial.STAGE,true,stages,classes,monsters,Trial.FOE_TOKEN,death).get("ok",false),"haneul_spar_replay_rejected")
	bad = e.duplicate(true)
	bad["player_distance"] = 3.01
	_check(not Trial.plan(profile,state,"report",2,Trial.STAGE,true,stages,classes,monsters,"haneul_report",bad).get("ok",false),"haneul_report_requires_mentor_proximity")
	var stale := state.duplicate(true)
	stale["last_run_serial"] = 0
	_check(not Trial.plan(profile,stale,"report",2,Trial.STAGE,true,stages,classes,monsters,"haneul_report",e).get("ok",false),"haneul_stale_state_rejected")
	receipt = Trial.plan(profile,state,"report",2,Trial.STAGE,true,stages,classes,monsters,"haneul_report",e)
	if not _check(receipt.get("ok",false) and Trial.objective(receipt.state) == "friend" and Bonds.hearts(receipt.state,Trial.JOB) == 2 and receipt.profile.settings[Quest.LEGACY_FRIENDS].count(Trial.JOB) == 1,"haneul_report_recruits_atomically"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Quest.same(profile.materials,original.materials) and profile.settings.svv_offline_party == original.settings.svv_offline_party,"haneul_inventory_party_unchanged")
	var row := Journal.entry(Trial.JOB,{"name":"Haneul","rarity":"Rare","role":"Võ sư"},"Võ sư",state,Catalog.resolve(stages),[Trial.JOB],[],{},{},[])
	_check(row.action == "party" and row.hearts == 2 and row.detail.contains("Đã hoàn thành Thử thách võ đạo"),"haneul_completed_journal")
	_check(not Trial.plan(profile,state,"report",2,Trial.STAGE,true,stages,classes,monsters,"haneul_report",e).get("ok",false),"haneul_final_report_no_replay")
	bad = state.duplicate(true)
	bad[Trial.KEY]["dodges"] = 2
	_check(Trial.record(bad).is_empty(),"haneul_malformed_spar_record_rejected")
	_check(not Trial.plan(_schedule_profile(Bonds.fresh(),[],{Trial.JOB:{"kills_at_start":0}}),Bonds.fresh(),"begin_fixture",1,Trial.STAGE,true,stages,classes,monsters).get("ok",false),"haneul_legacy_pending_preserved")


func _kira_site(serial: int, token: String, kind: String = "cache") -> Dictionary:
	return {"serial":serial,"stage":Intel.STAGE,"token":token,"verified_native":true,"ordinary":true,
		"guest_job":Intel.JOB,"guest_instance":101,"player_instance":100,"player_alive":true,"guest_alive":true,
		"player_distance":1.0,"guest_distance":2.0,"site_valid":true,"site_instance":102,"site_kind":kind,
		"scan_verified":true,"threat_count":0,"threat_radius":5.0,"hold":3.0}

func _kira_death(serial: int, token: String, instance: int) -> Dictionary:
	var e := _kira_site(serial,token,"ambush")
	e.merge({"quest_spawn":true,"combat_death":true,"monster":Intel.TARGETS[token],"enemy_instance":instance,"zone_valid":true},true)
	return e

func _kira_rules(native: Dictionary, classes: Dictionary) -> void:
	var stages := native.duplicate(true)
	stages[Intel.STAGE]["spawns"] = ["gibbet","hylozoist","loli_ruri","quve"]
	var monsters := {"gibbet":{"hp":62},"hylozoist":{"hp":46},"loli_ruri":{"hp":52},"quve":{"hp":40}}
	_check(Intel.native_contract(stages,classes,monsters),"kira_two_native_ordinary_species")
	var bad := stages.duplicate(true)
	bad[Intel.STAGE]["spawns"] = ["gibbet_fake","hylozoist"]
	_check(not Intel.native_contract(bad,classes,monsters),"kira_exact_spawn_ids")
	bad = monsters.duplicate(true)
	bad["gibbet"]["mvp"] = true
	_check(not Intel.native_contract(stages,classes,bad),"kira_mvp_rejected")
	bad = classes.duplicate(true)
	bad.erase(Intel.JOB)
	_check(not Intel.native_contract(stages,bad,monsters),"kira_missing_class_rejected")
	_check(Bonds.JOB_RARITY[Intel.JOB] == "Ultra Rare" and Bonds.BASE_CHANCE["Ultra Rare"] == 2,"kira_ultra_rare_two_percent")
	var tracker := IntelTracker.new()
	var token: String = Intel.CACHES[0]
	var at := Vector3.ZERO
	_check(not tracker.bind(1,token,102,100,100,at),"kira_distinct_hero_instances")
	_check(tracker.bind(1,token,102,100,101,at),"kira_tracker_native_identity")
	for tick in range(6):
		tracker.sample(1,token,Intel.STAGE,102,100,101,true,false,true,true,0.25,at,at,true,0)
	_check(is_equal_approx(tracker.hold,1.5),"kira_continuous_hold")
	_check(tracker.sample(1,token,Intel.STAGE,102,100,101,true,false,true,true,0.25,at,at,true,1).is_empty() and tracker.hold == 0.0,"kira_hostile_interrupt_resets_hold")
	tracker.sample(1,token,Intel.STAGE,102,100,101,true,false,true,true,0.25,at,at,true,0)
	_check(tracker.sample(1,token,Intel.STAGE,102,100,101,true,true,true,true,0.25,at,at,true,0).is_empty() and tracker.hold == 0.0,"kira_pause_resets_hold")
	_check(tracker.sample(1,token,Intel.STAGE,102,100,101,true,false,true,true,0.25,at,at,false,0).is_empty(),"kira_scan_must_be_verified")
	_check(tracker.sample(1,token,Intel.STAGE,102,100,101,true,false,true,true,0.25,Vector3(3,0,0),at,true,0).is_empty(),"kira_distant_player_resets")
	_check(tracker.sample(1,token,Intel.STAGE,102,100,101,true,false,true,true,0.25,at,Vector3(8,0,0),true,0).is_empty(),"kira_distant_guest_resets")
	_check(tracker.sample(1,token,Intel.STAGE,103,100,101,true,false,true,true,0.25,at,at,true,0).is_empty() and not tracker.valid,"kira_wrong_marker_invalidates")
	tracker.bind(1,token,102,100,101,at)
	var witness: Dictionary = {}
	for tick in range(12):
		witness = tracker.sample(1,token,Intel.STAGE,102,100,101,true,false,true,true,0.25,at,at,true,0)
	_check(witness.get("hold",0) == 3.0 and not tracker.valid,"kira_one_shot_three_second_witness")
	_check(tracker.sample(1,token,Intel.STAGE,102,100,101,true,false,true,true,0.25,at,at,true,0).is_empty(),"kira_no_repeated_tracker_credit")
	var state := Bonds.fresh()
	var profile := _schedule_profile(state)
	profile["materials"] = {"ordinary_intelligence":3}
	profile["settings"]["svv_offline_party"] = ["mage"]
	var original := profile.duplicate(true)
	var ctx := _schedule_context(stages,classes,Intel.STAGE)
	ctx["enabled_jobs"] = [Intel.JOB]
	ctx["monsters"] = monsters
	_check(Scheduler.assignments(state, profile, ctx).get(Intel.JOB) == Intel.STAGE, "kira_scheduler_eligible")
	var eligible := Scheduler.plan_start(profile, state, 1, ctx, 1, 0)
	_check(eligible.get("ok", false) and eligible.decision.job == Intel.JOB and eligible.state.has(Intel.KEY), "kira_scheduler_second_roll_hits")
	var missed := Scheduler.plan_start(profile, state, 1, ctx, 2, 0)
	_check(missed.get("ok", false) and missed.decision.job == "", "kira_scheduler_third_roll_misses")
	var conflicted := _schedule_profile(state, [], {Intel.JOB:{"kills_at_start":0}})
	_check(not Scheduler.assignments(state, conflicted, ctx).has(Intel.JOB), "kira_scheduler_preserves_legacy_quest")
	var wiped := ctx.duplicate(true)
	wiped.monsters.erase("gibbet")
	_check(not Scheduler.assignments(state, profile, wiped).has(Intel.JOB), "kira_scheduler_requires_native_ambush")
	var receipt := Intel.plan(profile,state,"begin_fixture",1,Intel.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"kira_isolated_encounter"):
		return
	profile = receipt.profile
	state = receipt.state
	var e := _kira_site(1,token)
	_check(not Intel.plan(profile,state,"decode",1,Intel.STAGE,true,stages,classes,monsters,token,e).get("ok",false),"kira_no_decode_before_meet")
	receipt = Intel.plan(profile,state,"meet",1,Intel.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Bonds.hearts(receipt.state,Intel.JOB) == 1 and Intel.next_cache(receipt.state) == token,"kira_meet_not_recruit"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Intel.plan(profile,state,"decode",1,Intel.STAGE,true,stages,classes,monsters,Intel.CACHES[1],_kira_site(1,Intel.CACHES[1])).get("ok",false),"kira_sequential_caches_required")
	bad = e.duplicate(true)
	bad["hold"] = 2.99
	_check(not Intel.interaction_ready(bad,"decode",1,Intel.STAGE,token),"kira_incomplete_hold_rejected")
	bad = e.duplicate(true)
	bad["threat_count"] = 1
	_check(not Intel.interaction_ready(bad,"decode",1,Intel.STAGE,token),"kira_nearby_enemy_rejects_decode")
	bad = e.duplicate(true)
	bad["scan_verified"] = false
	_check(not Intel.interaction_ready(bad,"decode",1,Intel.STAGE,token),"kira_no_fake_safe_scan")
	bad = e.duplicate(true)
	bad["threat_radius"] = 1.0
	_check(not Intel.interaction_ready(bad,"decode",1,Intel.STAGE,token),"kira_exact_threat_radius")
	bad = e.duplicate(true)
	bad["player_instance"] = 101
	_check(not Intel.interaction_ready(bad,"decode",1,Intel.STAGE,token),"kira_no_shared_hero_identity")
	e.merge(witness,true)
	var before := profile.duplicate(true)
	receipt = Intel.plan(profile,state,"decode",1,Intel.STAGE,true,stages,classes,monsters,token,e)
	if not _check(receipt.get("ok",false) and Intel.record(receipt.state).decoded == [token],"kira_first_real_witness"):
		return
	_check(Quest.same(before,profile),"kira_pure_transaction")
	profile = receipt.profile
	state = receipt.state
	_check(not Intel.plan(profile,state,"decode",1,Intel.STAGE,true,stages,classes,monsters,token,e).get("ok",false),"kira_cache_no_replay")
	_check(not Intel.plan(profile,state,"ambush_start",1,Intel.STAGE,true,stages,classes,monsters,"kira_ambush_site",_kira_site(1,"kira_ambush_site","ambush")).get("ok",false),"kira_no_ambush_before_three_messages")
	for key in Intel.CACHES.slice(1):
		receipt = Intel.plan(profile,state,"decode",1,Intel.STAGE,true,stages,classes,monsters,key,_kira_site(1,key))
		if not _check(receipt.get("ok",false),"kira_decode_" + key):
			return
		profile = receipt.profile
		state = receipt.state
	_check(Intel.objective(state) == "ambush_start" and Intel.remaining_targets(state).is_empty(),"kira_messages_do_not_spawn_credit")
	receipt = Intel.plan(profile,state,"ambush_start",1,Intel.STAGE,true,stages,classes,monsters,"kira_ambush_site",_kira_site(1,"kira_ambush_site","ambush"))
	if not _check(receipt.get("ok",false) and Intel.remaining_targets(receipt.state).size() == 2,"kira_ambush_open"):
		return
	profile = receipt.profile
	state = receipt.state
	token = "kira_ambush_gibbet"
	e = _kira_death(1,token,103)
	bad = e.duplicate(true)
	bad["quest_spawn"] = false
	_check(not Intel.interaction_ready(bad,"ambush",1,Intel.STAGE,token),"kira_ordinary_gibbet_no_credit")
	bad = e.duplicate(true)
	bad["combat_death"] = false
	_check(not Intel.interaction_ready(bad,"ambush",1,Intel.STAGE,token),"kira_despawn_no_credit")
	bad = e.duplicate(true)
	bad["guest_distance"] = 12.01
	_check(not Intel.interaction_ready(bad,"ambush",1,Intel.STAGE,token),"kira_ambush_guest_outside")
	receipt = Intel.plan(profile,state,"ambush",1,Intel.STAGE,true,stages,classes,monsters,token,e)
	if not _check(receipt.get("ok",false) and Intel.remaining_targets(receipt.state).size() == 1,"kira_first_ambush_target"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(not Intel.plan(profile,state,"ambush",1,Intel.STAGE,true,stages,classes,monsters,token,e).get("ok",false),"kira_ambush_death_no_replay")
	var serialized: Variant = JSON.parse_string(JSON.stringify(state))
	_check(serialized is Dictionary and Intel.remaining_targets(serialized).size() == 1,"kira_same_run_partial_ambush_roundtrip")
	receipt = Intel.plan(profile,state,"abandon",1,Intel.STAGE,false,{},{},{})
	if not _check(receipt.get("ok",false) and Intel.record(receipt.state).decoded.size() == 3 and Intel.record(receipt.state).defeated.is_empty() and Intel.objective(receipt.state) == "ambush_start" and receipt.state.misses.is_empty(),"kira_abandon_keeps_intel_resets_partial_ambush"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Intel.plan(profile,state,"begin_fixture",2,Intel.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false),"kira_reencounter"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Intel.plan(profile,state,"meet",2,Intel.STAGE,true,stages,classes,monsters)
	if not _check(receipt.get("ok",false) and Intel.objective(receipt.state) == "ambush_start" and Bonds.hearts(receipt.state,Intel.JOB) == 1,"kira_remembers_messages"):
		return
	profile = receipt.profile
	state = receipt.state
	receipt = Intel.plan(profile,state,"ambush_start",2,Intel.STAGE,true,stages,classes,monsters,"kira_ambush_site",_kira_site(2,"kira_ambush_site","ambush"))
	if not _check(receipt.get("ok",false),"kira_reopen_ambush"):
		return
	profile = receipt.profile
	state = receipt.state
	var instance := 110
	for key in Intel.TARGETS:
		instance += 1
		receipt = Intel.plan(profile,state,"ambush",2,Intel.STAGE,true,stages,classes,monsters,key,_kira_death(2,key,instance))
		if not _check(receipt.get("ok",false),"kira_ambush_" + key):
			return
		profile = receipt.profile
		state = receipt.state
	_check(Intel.objective(state) == "report" and Bonds.hearts(state,Intel.JOB) == 1,"kira_ambush_not_recruit")
	e = _kira_site(2,"kira_report","guest")
	e["site_instance"] = 101
	bad = e.duplicate(true)
	bad["site_instance"] = 102
	_check(not Intel.interaction_ready(bad,"report",2,Intel.STAGE,"kira_report"),"kira_report_to_exact_guest")
	var stale := state.duplicate(true)
	stale["last_run_serial"] = 0
	_check(not Intel.plan(profile,stale,"report",2,Intel.STAGE,true,stages,classes,monsters,"kira_report",e).get("ok",false),"kira_stale_checkpoint_rejected")
	receipt = Intel.plan(profile,state,"report",2,Intel.STAGE,true,stages,classes,monsters,"kira_report",e)
	if not _check(receipt.get("ok",false) and Intel.objective(receipt.state) == "friend" and Bonds.hearts(receipt.state,Intel.JOB) == 2 and receipt.profile.settings[Quest.LEGACY_FRIENDS].count(Intel.JOB) == 1,"kira_report_recruits_once"):
		return
	profile = receipt.profile
	state = receipt.state
	_check(Quest.same(profile.materials,original.materials) and profile.settings.svv_offline_party == original.settings.svv_offline_party,"kira_no_inventory_or_roster_mutation")
	var journal := Journal.entry(Intel.JOB,{"name":"Kira","rarity":"Ultra Rare","role":"Ninja"},"Ninja",state,Catalog.resolve(stages),[Intel.JOB],[],{},{},[])
	_check(journal.action == "party" and journal.hearts == 2 and journal.detail.contains("Đã hoàn thành Bí mật trong màn sương"),"kira_completed_journal")
	_check(not Intel.plan(profile,state,"report",2,Intel.STAGE,true,stages,classes,monsters,"kira_report",e).get("ok",false),"kira_final_report_no_replay")
	bad = state.duplicate(true)
	bad[Intel.KEY]["decoded"] = [Intel.CACHES[1]]
	_check(Intel.record(bad).is_empty(),"kira_invalid_cache_prefix")
	_check(not Intel.plan(_schedule_profile(Bonds.fresh(),[],{Intel.JOB:{"kills_at_start":0}}),Bonds.fresh(),"begin_fixture",1,Intel.STAGE,true,stages,classes,monsters).get("ok",false),"kira_legacy_pending_preserved")

func _test_bond_display(assignments: Dictionary, profiles: Dictionary) -> void:
	var state := Bonds.migrate({}, ["acolyte"])
	state["friends"]["acolyte"]["points"] = 27
	var original := state.duplicate(true)
	var row := Journal.entry("acolyte", profiles.acolyte, "Tu Sĩ", state, assignments, ["acolyte"], ["acolyte"], {}, {}, [])
	var detail := Journal.detail_text(row, [row])
	_check(row.bond.points == 27 and row.bond.current == 2 and row.bond.next == 4, "w46_journal_bond_27")
	_check(row.bond.to_next_heart == 3 and row.bond.to_next_milestone == 13, "w46_journal_next_heart_and_milestone")
	_check(detail.contains("27/100 điểm tình bạn") and detail.contains("Tim kế: còn 3 điểm") and detail.contains("Mốc 4 tim: còn 13 điểm"), "w46_journal_actual_progress_text")
	_check(detail.contains("Quyền lợi dự kiến (chưa mở)") and detail.contains("10 tim: Phối hợp đặc trưng"), "w46_journal_perks_not_claimed")
	_check(state == original and row.action_label == "Rời tổ đội", "w46_journal_read_only_party")
	var panel := PanelContainer.new()
	panel.size = Vector2(320, 250)
	root.add_child(panel)
	var card := Journal.make_row(row, null, false, _selected)
	panel.add_child(card)
	await process_frame
	await process_frame
	_check(card.find_child("Progress",true,false).text.contains("27/100 điểm") and card.size.x <= panel.size.x + 1.0, "w46_journal_narrow_actual_row")
	panel.queue_free()
	for points in [20,30,40,60,80,99,100]:
		state["friends"]["acolyte"]["points"] = points
		var model := Journal.friendship_progress(state, "acolyte", true)
		var tier := mini(10, floori(float(points) / 20.0) * 2)
		_check(model.current == tier and model.points == points, "w46_journal_tier_" + str(points))
	var maxed := Journal.friendship_progress(state, "acolyte", true)
	_check(maxed.next == 0 and maxed.to_next_heart == 0 and maxed.to_next_milestone == 0 and Journal.friendship_text(maxed).contains("Đã đạt tối đa 10 tim") and not Journal.friendship_text(maxed).contains("Mốc 0 tim"), "w46_journal_max_no_next")
	_check(Journal.friendship_progress(state, "acolyte", false).is_empty() and Journal.friendship_progress(state, "old_job", true).is_empty(), "w46_journal_no_false_recruit_or_legacy_points")
	state["party_bond_run_v1"] = {"version":99}
	_check(Journal.friendship_progress(state, "acolyte", true).is_empty(), "w46_journal_bad_save_no_progress")

func _test_story4(native: Dictionary, assignments: Dictionary, profiles: Dictionary) -> void:
	_check(Story4.DATA.size() == Bonds.JOB_RARITY.size(), "w46_story_all_eleven")
	var ids: Array = []
	for job in Story4.DATA:
		var content := Story4.scene(job)
		var stage: String = content["stage"]
		var id := Story4.event_id(job)
		_check(not ids.has(id) and Catalog.STAGE_DATA.has(stage) and Catalog.FRIEND_DATA[job]["stage"] == stage and content["choices"].size() == 2 and not str(content["line"]).is_empty(), "w46_story_content_" + job)
		ids.append(id)
		var p := {"settings":{"svv_offline_friends":[job],"svv_offline_party":[job],"other":77},"zeny":99}
		var state := Bonds.migrate({}, [job])
		state["friends"][job]["points"] = 39
		p["settings"][Quest.KEY] = state
		_check(Story4.status(state,job,true) == "locked" and Story4.journal_hint(state,job,true).is_empty(), "w46_story_locked_" + job)
		state["friends"][job]["points"] = 40
		var start := PartyBonds.plan_start(p,state,1,stage,[job],native,true)
		if not _check(start.get("ok",false),"w46_story_run_" + job):
			continue
		p = start["profile"]
		state = start["state"]
		var before := p.duplicate(true)
		var other_stage := "payon" if stage != "payon" else "prontera"
		_check(Story4.eligible(state,1,stage,job,[job],true) and not Story4.eligible(state,1,stage,job,[],true) and not Story4.eligible(state,2,stage,job,[job],true) and not Story4.eligible(state,1,other_stage,job,[job],true), "w46_story_actual_run_gate_" + job)
		_check(not Story4.plan_complete(p,state,1,stage,job,[job],"bad").get("ok",false), "w46_story_invalid_choice_" + job)
		var chosen := "a" if ids.size() % 2 == 0 else "b"
		var done := Story4.plan_complete(p,state,1,stage,job,[job],chosen)
		if not _check(done.get("ok",false),"w46_story_complete_" + job):
			continue
		var saved: Dictionary = done["state"]
		_check(p == before and Bonds.profile(saved,job)["points"] == 50 and Bonds.profile(saved,job)["story4_choice"] == chosen and Bonds.profile(saved,job)["relationship"] == "platonic", "w46_story_award_once_" + job)
		_check(done["profile"]["settings"]["svv_offline_party"] == [job] and done["profile"]["settings"]["other"] == 77 and done["profile"]["zeny"] == 99 and saved[PartyBonds.KEY] == state[PartyBonds.KEY], "w46_story_preserves_party_" + job)
		var reloaded: Dictionary = JSON.parse_string(JSON.stringify(done["profile"]))
		var loaded := Bonds.migrate(reloaded["settings"][Quest.KEY],[job])
		_check(Story4.status(loaded,job,true) == "completed" and not Story4.plan_complete(reloaded,loaded,1,stage,job,[job],chosen).get("ok",false), "w46_story_reload_replay_" + job)
		var row := Journal.entry(job,profiles[job],job,loaded,assignments,[job],[job],{},{},[])
		_check(row["story4"]["status"] == "completed" and Journal.detail_text(row,[row]).contains("Đã hoàn thành."), "w46_story_journal_" + job)
		var finish := PartyBonds.plan_finish(reloaded,loaded,1,stage,[job],true)
		_check(finish.get("ok",false) and Bonds.profile(finish.get("state",{}),job).get("points") == 57, "w46_story_and_adventure_independent_" + job)
	var cap := Bonds.migrate({},["acolyte"])
	cap["friends"]["acolyte"]["points"] = 98
	var p := {"settings":{"svv_offline_friends":["acolyte"],Quest.KEY:cap}}
	var start := PartyBonds.plan_start(p,cap,1,"prontera",["acolyte"],native,true)
	if _check(start.get("ok",false),"w46_story_cap_start"):
		var done := Story4.plan_complete(start["profile"],start["state"],1,"prontera","acolyte",["acolyte"],"a")
		_check(done.get("ok",false) and done.get("awards",{}).get("acolyte",{}).get("points") == 2, "w46_story_cap_actual_delta")
	_check(Story4.status(cap,"acolyte",false) == "unavailable" and Story4.scene("unknown").is_empty(), "w46_story_no_unrecruited")

func _test_support6(native: Dictionary, assignments: Dictionary, profiles: Dictionary) -> void:
	var p := {"settings":{"svv_offline_friends":["acolyte","archer"],"svv_offline_party":["acolyte","archer"]},"zeny":55}
	var s := Bonds.migrate({},["acolyte","archer"])
	s["friends"]["acolyte"]["points"] = 59
	s["friends"]["archer"]["points"] = 60
	p["settings"][Quest.KEY] = s
	var start := PartyBonds.plan_start(p,s,1,"prontera",["acolyte","archer"],native,true)
	if not _check(start.get("ok",false),"w46_support_start"):
		return
	p = start["profile"]
	s = start["state"]
	_check(not Support6.available(s,1,"acolyte",["acolyte","archer"],true) and Support6.available(s,1,"archer",["acolyte","archer"],true),"w46_support_threshold")
	_check(not Support6.available(s,1,"archer",["acolyte"],true) and not Support6.available(s,1,"archer",["archer"],false) and not Support6.available(s,2,"archer",["archer"],true),"w46_support_roster_and_serial")
	s["friends"]["acolyte"]["points"] = 60
	p["settings"][Quest.KEY] = s
	var before := p.duplicate(true)
	var one := Support6.plan_spend(p,s,1,"acolyte",["acolyte","archer"])
	if not _check(one.get("ok",false),"w46_support_first_spend"):
		return
	_check(p == before and Support6.spent(one["state"],1,"acolyte") == 1 and Support6.spent(one["state"],1,"archer") == 0,"w46_support_independent_read_only")
	var two := Support6.plan_spend(one["profile"],one["state"],1,"acolyte",["acolyte","archer"])
	if not _check(two.get("ok",false),"w46_support_second_spend"):
		return
	var disk: Dictionary = JSON.parse_string(JSON.stringify(two["profile"]))
	var loaded := Bonds.migrate(disk["settings"][Quest.KEY],["acolyte","archer"])
	_check(Support6.spent(loaded,1,"acolyte") == 2 and not Support6.plan_spend(disk,loaded,1,"acolyte",["acolyte","archer"]).get("ok",false),"w46_support_reload_cap")
	_check(Bonds.profile(loaded,"acolyte")["points"] == 60 and disk["zeny"] == 55,"w46_support_preserves_points")
	var done := PartyBonds.plan_finish(disk,loaded,1,"prontera",["acolyte","archer"],true)
	if not _check(done.get("ok",false),"w46_support_close"):
		return
	start = PartyBonds.plan_start(done["profile"],done["state"],2,"prontera",["acolyte","archer"],native,true)
	_check(start.get("ok",false) and Support6.spent(start.get("state",{}),2,"acolyte") == 0,"w46_support_new_run_resets_charges")
	_check(is_equal_approx(Support6.mira_heal(35,100,17,8),30) and is_equal_approx(Support6.mira_heal(36,100,17,8),17) and is_equal_approx(Support6.mira_heal(20,100,17,8.1),17) and is_equal_approx(Support6.mira_heal(0,100,17,3),17),"w46_support_mira_bounds")
	_check(Support6.marked_damage(100) == 120 and Support6.marked_damage(100.0) == 120.0 and Support6.marked_damage(0) == 0,"w46_support_mark_damage_math")
	var row := Journal.entry("acolyte",profiles.acolyte,"Tu Sĩ",loaded,assignments,["acolyte","archer"],["acolyte"],{},{},[])
	_check(row["support6"]["ready"] and Journal.detail_text(row,[row]).contains("Hồi phục khẩn cấp"),"w46_support_journal")
	var malformed := loaded.duplicate(true)
	malformed[Support6.KEY]["counts"]["acolyte"] = 3
	_check(not Support6.available(malformed,1,"archer",["archer"],true),"w46_support_malformed_ledger")

func _test_defense6(native: Dictionary, assignments: Dictionary, profiles: Dictionary) -> void:
	_check(Support6.defensive_choice(30,100,35,["thief","swordsman","mage"],true) == "thief","w46_defense_critical_priority")
	_check(Support6.defensive_choice(100,100,20,["thief","swordsman","mage"],true) == "swordsman","w46_defense_heavy_priority")
	_check(Support6.defensive_choice(90,100,10,["thief","swordsman","mage"],true) == "mage","w46_defense_marked_weak_hit")
	_check(Support6.defensive_choice(90,100,10,["mage"],false).is_empty() and Support6.defensive_choice(90,100,20,[],true).is_empty(),"w46_defense_unmarked_or_absent")
	_check(Support6.defensive_choice(0,100,100,["thief"],true).is_empty() and Support6.defensive_choice(100,100,-1,["swordsman"],true).is_empty(),"w46_defense_invalid_damage")
	_check(Support6.reduced_damage(100,"swordsman") == 65 and Support6.reduced_damage(100,"mage") == 75 and Support6.reduced_damage(100,"thief") == 30 and Support6.reduced_damage(1,"thief") == 1,"w46_defense_integer_math")
	_check(is_equal_approx(Support6.reduced_damage(10.0,"swordsman"),6.5) and is_equal_approx(Support6.reduced_damage(10.0,"thief"),3.0),"w46_defense_float_math")
	var jobs := ["swordsman","mage","thief"]
	var s := Bonds.migrate({},jobs)
	for job in jobs:
		s["friends"][job]["points"] = 60
	var p := {"settings":{"svv_offline_friends":jobs,Quest.KEY:s}}
	var start := PartyBonds.plan_start(p,s,1,"prontera",jobs,native,true)
	if not _check(start.get("ok",false),"w46_defense_start"):
		return
	for job in jobs:
		_check(Support6.available(start["state"],1,job,jobs,true),"w46_defense_eligible_" + job)
		var row := Journal.entry(job,profiles[job],job,start["state"],assignments,jobs,jobs,{},{},[])
		_check(row["support6"]["ready"] and Journal.detail_text(row,[row]).contains(Support6.DATA[job]["title"]),"w46_defense_journal_" + job)
		var done := Support6.plan_spend(start["profile"],start["state"],1,job,jobs)
		if not _check(done.get("ok",false),"w46_defense_spend_" + job):
			return
		start = done
	var disk: Dictionary = JSON.parse_string(JSON.stringify(start["profile"]))
	var loaded := Bonds.migrate(disk["settings"][Quest.KEY],jobs)
	for job in jobs:
		_check(Support6.spent(loaded,1,job) == 1 and Bonds.hearts(loaded,job) == 6,"w46_defense_persist_" + job)

func _test_recovery6(native: Dictionary, assignments: Dictionary, profiles: Dictionary) -> void:
	_check(Support6.supply_ready(60,100,5,5) and not Support6.supply_ready(61,100,5,5) and not Support6.supply_ready(60,100,4.99,5) and not Support6.supply_ready(60,100,5,5.01),"w46_recovery_supply_bounds")
	_check(Support6.recovery_amount(30,100,0.15) == 15 and Support6.recovery_amount(98,100,0.15) == 2 and Support6.recovery_amount(0,100,0.15) == 0,"w46_recovery_capped_no_revive")
	_check(Support6.recovery_ready(true,false,20,100,6) and not Support6.recovery_ready(false,false,20,100,6) and not Support6.recovery_ready(true,true,20,100,6) and not Support6.recovery_ready(true,false,20,100,6.01),"w46_recovery_actual_transition")
	_check(Support6.defensive_choice(50,100,10,["doram"],false,true) == "doram" and Support6.defensive_choice(51,100,10,["doram"],false,true).is_empty() and Support6.defensive_choice(50,100,10,["doram"],false,false).is_empty(),"w46_petguard_threshold_and_pet")
	_check(Support6.defensive_choice(30,100,20,["swordsman","mage","doram"],true,true) == "swordsman" and Support6.reduced_damage(100,"doram") == 75,"w46_petguard_no_stack")
	var jobs := ["merchant","novice","doram"]
	var s := Bonds.migrate({},jobs)
	for job in jobs:
		s["friends"][job]["points"] = 60
	var p := {"settings":{"svv_offline_friends":jobs,"svv_offline_party":jobs,Quest.KEY:s},"zeny":45,"fixture_pet_inventory":{"example":true}}
	var receipt := PartyBonds.plan_start(p,s,1,"prontera",jobs,native,true)
	if not _check(receipt.get("ok",false),"w46_recovery_run"):
		return
	for job in jobs:
		_check(Support6.available(receipt["state"],1,job,jobs,true),"w46_recovery_eligible_" + job)
		var row := Journal.entry(job,profiles[job],job,receipt["state"],assignments,jobs,jobs,{},{},[])
		_check(row["support6"]["ready"] and Journal.detail_text(row,[row]).contains(Support6.DATA[job]["title"]),"w46_recovery_journal_" + job)
		receipt = Support6.plan_spend(receipt["profile"],receipt["state"],1,job,jobs)
		if not _check(receipt.get("ok",false),"w46_recovery_spend_" + job):
			return
	var disk: Dictionary = JSON.parse_string(JSON.stringify(receipt["profile"]))
	var loaded := Bonds.migrate(disk["settings"][Quest.KEY],jobs)
	for job in jobs:
		_check(Support6.spent(loaded,1,job) == 1 and Bonds.hearts(loaded,job) == 6,"w46_recovery_persist_" + job)
	_check(disk["zeny"] == 45 and disk["fixture_pet_inventory"] == {"example":true} and disk["settings"]["svv_offline_party"] == jobs,"w46_recovery_no_inventory_mutation")

func _test_control6(native: Dictionary, assignments: Dictionary, profiles: Dictionary) -> void:
	_check(Support6.control_ready("gunslinger",true,0.50,3,5,1) and not Support6.control_ready("gunslinger",true,0.51,3,5,1) and not Support6.control_ready("gunslinger",true,0.50,2.99,5,1),"w46_control_cole_ranged_rescue")
	_check(Support6.control_ready("taekwon",true,1.0,3,4,2) and not Support6.control_ready("taekwon",true,1.0,3,4,1) and not Support6.control_ready("taekwon",true,1.0,3.01,4,2),"w46_control_haneul_crowd")
	_check(Support6.control_ready("ninja",true,0.40,5,4,3) and not Support6.control_ready("ninja",true,0.41,5,4,3) and not Support6.control_ready("ninja",true,0.40,5,4,2),"w46_control_kira_low_hp_crowd")
	for job in Support6.CONTROL:
		_check(not Support6.control_ready(job,false,0.20,4,3,3) and not Support6.control_ready(job,true,0.0,4,3,3),"w46_control_no_boss_or_downed_" + job)
	var jobs := ["gunslinger","taekwon","ninja"]
	var s := Bonds.migrate({},jobs)
	for job in jobs:
		s["friends"][job]["points"] = 60
	var p := {"settings":{"svv_offline_friends":jobs,Quest.KEY:s}}
	var receipt := PartyBonds.plan_start(p,s,1,"prontera",jobs,native,true)
	if not _check(receipt.get("ok",false),"w46_control_run"):
		return
	for job in jobs:
		_check(Support6.available(receipt["state"],1,job,jobs,true),"w46_control_available_" + job)
		var row := Journal.entry(job,profiles[job],job,receipt["state"],assignments,jobs,jobs,{},{},[])
		_check(row["support6"]["ready"] and row["support6"]["control_candidate"] and Journal.detail_text(row,[row]).contains("chỉ mở sau khi kiểm chứng"),"w46_control_honest_journal_" + job)
		receipt = Support6.plan_spend(receipt["profile"],receipt["state"],1,job,jobs)
		if not _check(receipt.get("ok",false),"w46_control_spend_" + job):
			return
	var disk: Dictionary = JSON.parse_string(JSON.stringify(receipt["profile"]))
	var loaded := Bonds.migrate(disk["settings"][Quest.KEY],jobs)
	for job in jobs:
		_check(Support6.spent(loaded,1,job) == 1 and Bonds.hearts(loaded,job) == 6,"w46_control_saved_" + job)
	_check(Support6.DATA.size() == 11 and Support6.CONTROL.size() == 3,"w46_control_all_eleven_authored")

func _test_story8(native: Dictionary, assignments: Dictionary, profiles: Dictionary) -> void:
	_check(Story8.DATA.size() == 11,"w46_story8_all_eleven")
	for job in Story8.DATA:
		var data: Dictionary = Story8.DATA[job]
		var jobs := [job]
		var state := Bonds.migrate({},jobs)
		state["friends"][job]["points"] = 79
		_check(Story8.progress(state,job,true)["status"] == "locked","w46_story8_threshold_" + job)
		state["friends"][job]["points"] = 80
		_check(Story8.progress(state,job,true)["status"] == "need_story4","w46_story8_requires_story4_" + job)
		state["friends"][job]["story_awards"] = {Story4.event_id(job):true}
		var p := {"settings":{"svv_offline_friends":jobs,"svv_offline_party":jobs,Quest.KEY:state},"zeny":17}
		var maps: Array = data["maps"]
		_check(maps.size() == 2 and maps[0] != maps[1] and native.has(maps[0]) and native.has(maps[1]),"w46_story8_route_" + job)
		var start := PartyBonds.plan_start(p,state,1,maps[1],jobs,native,true,true)
		if not _check(start.get("ok",false),"w46_story8_wrong_start_" + job):
			continue
		var wrong := PartyBonds.plan_finish(start["profile"],start["state"],1,maps[1],jobs,true)
		if not _check(wrong.get("ok",false) and Story8.progress(wrong["state"],job,true)["step"] == 0,"w46_story8_order_" + job):
			continue
		start = PartyBonds.plan_start(wrong["profile"],wrong["state"],2,maps[0],jobs,native,true,true)
		if not _check(start.get("ok",false),"w46_story8_start_" + job):
			continue
		var abandoned := PartyBonds.plan_finish(start["profile"],start["state"],2,maps[0],jobs,false)
		if not _check(abandoned.get("ok",false) and Story8.progress(abandoned["state"],job,true)["step"] == 0,"w46_story8_abort_" + job):
			continue
		start = PartyBonds.plan_start(abandoned["profile"],abandoned["state"],3,maps[0],jobs,native,true,true)
		if not _check(start.get("ok",false),"w46_story8_restart_" + job):
			continue
		var clear := PartyBonds.plan_finish(start["profile"],start["state"],3,maps[0],jobs,true)
		if not _check(clear.get("ok",false) and Story8.progress(clear["state"],job,true)["step"] == 1,"w46_story8_first_" + job):
			continue
		var disk: Dictionary = JSON.parse_string(JSON.stringify(clear["profile"]))
		var saved := Bonds.migrate(disk["settings"][Quest.KEY],jobs)
		_check(Story8.progress(saved,job,true)["stage"] == maps[1],"w46_story8_reload_" + job)
		start = PartyBonds.plan_start(disk,saved,4,maps[1],jobs,native,true,true)
		if not _check(start.get("ok",false),"w46_story8_second_start_" + job):
			continue
		var absent := PartyBonds.plan_finish(start["profile"],start["state"],4,maps[1],[],true)
		if not _check(absent.get("ok",false) and Story8.progress(absent["state"],job,true)["step"] == 1,"w46_story8_absent_" + job):
			continue
		start = PartyBonds.plan_start(absent["profile"],absent["state"],5,maps[1],jobs,native,true,true)
		if not _check(start.get("ok",false),"w46_story8_second_restart_" + job):
			continue
		var done := PartyBonds.plan_finish(start["profile"],start["state"],5,maps[1],jobs,true)
		if not _check(done.get("ok",false),"w46_story8_complete_" + job):
			continue
		var model := Story8.progress(done["state"],job,true)
		_check(model["status"] == "completed" and model["keepsake"] == data["keepsake"] and Bonds.hearts(done["state"],job) == 10,"w46_story8_keepsake_" + job)
		_check(not PartyBonds.plan_finish(done["profile"],done["state"],5,maps[1],jobs,true).get("ok",false),"w46_story8_replay_" + job)
		var row := Journal.entry(job,profiles[job],job,done["state"],assignments,jobs,jobs,{},{},[])
		_check(Journal.detail_text(row,[row]).contains(data["keepsake"]) and done["profile"]["zeny"] == 17 and Bonds.profile(done["state"],job)["relationship"] == "platonic","w46_story8_journal_immutable_" + job)

func _test_guard8(native: Dictionary, assignments: Dictionary, profiles: Dictionary) -> void:
	var jobs := ["acolyte","archer","swordsman"]
	var state := Bonds.migrate({},jobs)
	state["friends"]["acolyte"]["points"] = 80
	state["friends"]["archer"]["points"] = 100
	state["friends"]["swordsman"]["points"] = 79
	var p := {"settings":{"svv_offline_friends":jobs,Quest.KEY:state}}
	var start := PartyBonds.plan_start(p,state,1,"prontera",jobs,native,true)
	if not _check(start.get("ok",false),"w46_guard8_run"):
		return
	state = start["state"]
	var copy := state.duplicate(true)
	_check(PartyBonds.guard8_count(state,1,jobs) == 2,"w46_guard8_threshold")
	_check(PartyBonds.guard8_count(state,1,["acolyte"]) == 1 and PartyBonds.guard8_count(state,1,[]) == 0,"w46_guard8_live_party")
	_check(PartyBonds.guard8_count(state,2,jobs) == 0 and PartyBonds.guard8_count(state,1,["acolyte","acolyte"]) == 0,"w46_guard8_stale_duplicate")
	_check(PartyBonds.guard8_damage(100.0,1) == 95.0 and PartyBonds.guard8_damage(100.0,2) == 90.0 and PartyBonds.guard8_damage(100.0,3) == 85.0,"w46_guard8_math")
	_check(PartyBonds.guard8_damage(1,3) == 1 and PartyBonds.guard8_damage(0.0,3) == 0.0 and PartyBonds.guard8_damage(100.0,4) == 100.0,"w46_guard8_limits")
	_check(Quest.same(copy,state),"w46_guard8_read_only")
	var row := Journal.entry("acolyte",profiles["acolyte"],"acolyte",state,assignments,jobs,jobs,{},{},[])
	_check(row["bond"]["guard8_ready"] and Journal.detail_text(row,[row]).contains("Bảo hộ Tri kỷ (QA)"),"w46_guard8_journal")
	state["friends"]["swordsman"]["points"] = 80
	_check(PartyBonds.guard8_count(state,1,jobs) == 3,"w46_guard8_three")

func _test_ultimate10(native: Dictionary, assignments: Dictionary, profiles: Dictionary) -> void:
	_check(PartyBonds.ULT10_DATA.size() == 11,"w46_ultimate_all_eleven")
	for job in PartyBonds.ULT10_DATA:
		var jobs := [job]
		var state := Bonds.migrate({},jobs)
		state["friends"][job]["points"] = 99
		var p := {"settings":{"svv_offline_friends":jobs,Quest.KEY:state},"zeny":17}
		var start := PartyBonds.plan_start(p,state,1,"prontera",jobs,native,true)
		if not _check(start.get("ok",false),"w46_ultimate_start_" + job):
			continue
		_check(not PartyBonds.ultimate10_ready(start["state"],1,job,jobs),"w46_ultimate_threshold_" + job)
		state = start["state"]
		state["friends"][job]["points"] = 100
		start["profile"]["settings"][Quest.KEY] = state
		_check(PartyBonds.ultimate10_ready(state,1,job,jobs) and not PartyBonds.ultimate10_ready(state,1,job,[]),"w46_ultimate_presence_" + job)
		var receipt := PartyBonds.plan_ultimate10(start["profile"],state,1,job,jobs)
		if not _check(receipt.get("ok",false),"w46_ultimate_spent_" + job):
			continue
		_check(not PartyBonds.plan_ultimate10(receipt["profile"],receipt["state"],1,job,jobs).get("ok",false),"w46_ultimate_replay_" + job)
		var disk: Dictionary = JSON.parse_string(JSON.stringify(receipt["profile"]))
		var saved := Bonds.migrate(disk["settings"][Quest.KEY],jobs)
		_check(PartyBonds.ultimate10_record(saved,1)["job"] == job and not PartyBonds.ultimate10_ready(saved,1,job,jobs),"w46_ultimate_disk_" + job)
		var row := Journal.entry(job,profiles[job],job,saved,assignments,jobs,jobs,{},{},[])
		_check(Journal.detail_text(row,[row]).contains(PartyBonds.ULT10_DATA[job]["title"]) and disk["zeny"] == 17,"w46_ultimate_journal_" + job)
		var finish := PartyBonds.plan_finish(disk,saved,1,"prontera",jobs,false)
		var next := PartyBonds.plan_start(finish["profile"],finish["state"],2,"prontera",jobs,native,true)
		_check(next.get("ok",false) and PartyBonds.ultimate10_ready(next["state"],2,job,jobs),"w46_ultimate_new_run_" + job)
	var jobs := ["acolyte","swordsman"]
	var s := Bonds.migrate({},jobs)
	for job in jobs:
		s["friends"][job]["points"] = 100
	var p := {"settings":{"svv_offline_friends":jobs,Quest.KEY:s}}
	var start := PartyBonds.plan_start(p,s,1,"prontera",jobs,native,true)
	var spent := PartyBonds.plan_ultimate10(start["profile"],start["state"],1,"acolyte",jobs)
	_check(spent.get("ok",false) and not PartyBonds.ultimate10_ready(spent["state"],1,"swordsman",jobs),"w46_ultimate_shared_charge")
	_check(is_equal_approx(float(PartyBonds.ward10_damage(100.0,0.60)),40.0) and PartyBonds.ward10_damage(100,0.80) == 20 and PartyBonds.ward10_damage(1,0.80) == 1,"w46_ultimate_ward_math")

func _test_guest_party_rebase(native: Dictionary, classes: Dictionary) -> void:
	var jobs := ["swordsman","novice"]
	var state := Bonds.migrate({},jobs)
	state["friends"]["swordsman"]["points"] = 100
	state["friends"]["novice"]["points"] = 40
	var profile := _schedule_profile(state,jobs)
	var ctx := _schedule_context(native,classes,"prontera")
	var guest := Scheduler.plan_start(profile,state,1,ctx,99,0)
	if not _check(guest.get("ok",false) and guest["decision"]["job"] == "acolyte","w46_rebase_guest_start"):
		return
	var expected: Dictionary = guest["state"].duplicate(true)
	var party := PartyBonds.plan_start(guest["profile"],expected,1,"prontera",jobs,native,true)
	if not _check(party.get("ok",false),"w46_rebase_party_start"):
		return
	var spent := PartyBonds.plan_ultimate10(party["profile"],party["state"],1,"swordsman",jobs)
	if not _check(spent.get("ok",false),"w46_rebase_ultimate_spent"):
		return
	var support := Support6.plan_spend(spent["profile"],spent["state"],1,"swordsman",jobs)
	if not _check(support.get("ok",false),"w46_rebase_support_spent"):
		return
	var story := Story4.plan_complete(support["profile"],support["state"],1,"prontera","novice",jobs,"a")
	if not _check(story.get("ok",false),"w46_rebase_story_award"):
		return
	var proposed := expected.duplicate(true)
	_check(Bonds.complete_rescue(proposed,1,"acolyte"),"w46_rebase_mira_rescue")
	var latest: Dictionary = story["state"]
	var checkpoint := Quest.persisted_guest_checkpoint(story["profile"],expected,proposed,"acolyte")
	if not _check(not checkpoint.is_empty() and Quest.same(checkpoint["expected"],latest),"w46_rebase_disjoint_success"):
		return
	var applied := Quest.plan(story["profile"],checkpoint["expected"],checkpoint["proposed"],false,1)
	_check(applied.get("ok",false) and Bonds.hearts(applied["state"],"acolyte") == 1 and Bonds.hearts(applied["state"],"novice") == 5 and PartyBonds.ultimate10_record(applied["state"],1).get("job") == "swordsman" and Support6.spent(applied["state"],1,"swordsman") == 1,"w46_rebase_preserve_all_receipts")
	var bad := latest.duplicate(true)
	bad["active_run"]["rescued"] = true
	_check(Quest.rebase_guest_checkpoint(expected,proposed,bad,"acolyte").is_empty(),"w46_rebase_conflicting_encounter")
	bad = latest.duplicate(true)
	bad["friends"]["swordsman"]["relationship"] = "romance"
	_check(Quest.rebase_guest_checkpoint(expected,proposed,bad,"acolyte").is_empty(),"w46_rebase_unknown_friend_change")
	bad = latest.duplicate(true)
	bad["friends"]["swordsman"]["points"] = 20
	_check(Quest.rebase_guest_checkpoint(expected,proposed,bad,"acolyte").is_empty(),"w46_rebase_no_point_rollback")
	bad = latest.duplicate(true)
	bad["unexpected_quest"] = {"anything":true}
	_check(Quest.rebase_guest_checkpoint(expected,proposed,bad,"acolyte").is_empty(),"w46_rebase_unrelated_quest_change")
	bad = proposed.duplicate(true)
	bad["ultimate10_v1"] = {}
	_check(Quest.rebase_guest_checkpoint(expected,bad,latest,"acolyte").is_empty(),"w46_rebase_guest_cannot_write_party_ledger")
	_check(Quest.same(expected,guest["state"]) and Quest.same(latest,story["state"]),"w46_rebase_inputs_unchanged")
