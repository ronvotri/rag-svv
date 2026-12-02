extends SceneTree
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Quest = preload("friend_mira_quest.gd")
const Journal = preload("friend_journal.gd")
const Hunt = preload("friend_elowen_quest.gd")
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
	_test_elowen()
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
