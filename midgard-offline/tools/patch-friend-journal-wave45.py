"""Patch the existing Friends modal in a disposable Wave 45 QA project.

The ordinary installer is untouched. Keep native portrait atlas, toolbar,
Back/Esc/controller modal route, old pending quests and recruited party.
"""
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]


def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError("Friend journal anchor drift: " + old[:100])
    return source.replace(old, new, 1)


def transform(source):
    if 'const Journal = preload(' in source:
        raise ValueError("Journal already installed")
    source = replace_once(source, "extends CanvasLayer\n",
                          'extends CanvasLayer\nconst Journal = preload("res://addons/svv_offline/friend_journal.gd")\n'
                          'const JournalBonds = preload("res://addons/svv_offline/friend_bonds.gd")\n'
                          'const JournalCatalog = preload("res://addons/svv_offline/friend_encounter_catalog.gd")\n'
                          'const JournalHunt = preload("res://addons/svv_offline/friend_elowen_quest.gd")\n'
                          'const JournalResearch = preload("res://addons/svv_offline/friend_eira_quest.gd")\n'
                          'const JournalRescue = preload("res://addons/svv_offline/friend_lumi_quest.gd")\n'
                          'const JournalDefense = preload("res://addons/svv_offline/friend_alden_quest.gd")\n'
                          'const JournalCargo = preload("res://addons/svv_offline/friend_mino_quest.gd")\n'
                          'const JournalRelic = preload("res://addons/svv_offline/friend_riku_quest.gd")\n'
                          'const JournalBounty = preload("res://addons/svv_offline/friend_cole_quest.gd")\n'
                          'const JournalIntel = preload("res://addons/svv_offline/friend_kira_quest.gd")\n'
                          'const JournalTrial = preload("res://addons/svv_offline/friend_haneul_quest.gd")\n')
    # Real texture strip in the original portrait/detail column.
    source = replace_once(source, '\thero_line.add_child(friend_details)\n',
                          '\tvar detail_column := VBoxContainer.new()\n'
                          '\tdetail_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL\n'
                          '\thero_line.add_child(detail_column)\n'
                          '\tfriend_heart_strip = SVVUIAccess.make_friend_heart_strip()\n'
                          '\tdetail_column.add_child(friend_heart_strip)\n'
                          '\tdetail_column.add_child(friend_details)\n')
    source = replace_once(source, 'title.text = "Bằng hữu Midgard"', 'title.text = "Sổ tay Bạn bè"')
    source = replace_once(source, 'roster_heading.text = "Cư dân Midgard · chọn NPC để xem nhiệm vụ"',
                          'roster_heading.text = "Cư dân Midgard · nơi gặp và tình bạn"')
    source = replace_once(source, 'status.text = "Làm nhiệm vụ để kết bạn rồi mời vào tổ đội (tối đa 3 đồng đội)."',
                          'status.text = "Gặp gỡ trên bản đồ, đồng hành và kết bạn."')
    source = replace_once(source, '\tvar width := minf(710, size.x - 24)',
                          '\tif is_instance_valid(friend_portrait):\n'
                          '\t\tfriend_portrait.visible = portrait_atlas != null\n'
                          '\tvar width := minf(710, size.x - 24)')
    source = replace_once(source, '\tif panel.visible:\n\t\treturn\n\twas_paused = get_tree().paused',
                          '\tif panel.visible:\n\t\treturn\n'
                          '\tif not _journal_enabled():\n\t\treturn\n\twas_paused = get_tree().paused')
    begin, end = "func _refresh_friends() -> void:\n", "\n\nfunc _select_friend(job: String) -> void:"
    if source.count(begin) != 1 or source.count(end) != 1:
        raise ValueError("Native friends UI refresh contract changed")
    start = source.index(begin)
    stop = source.index(end, start)
    if stop <= start:
        raise ValueError("Journal UI anchor order")
    source = source[:start] + JOURNAL_REFRESH + source[stop:]
    source = replace_once(source, 'func _friend_action_pressed() -> void:\n\tif not available_ids.has(selected_class):',
                          'func _friend_action_pressed() -> void:\n'
                          '\tif not _journal_enabled() or not available_ids.has(selected_class):\n\t\treturn\n'
                          '\tvar current: World = _world()\n'
                          '\tif current != null and current.running:\n\t\treturn\n'
                          '\tvar model: Dictionary = _journal_selected()\n'
                          '\tif str(model.get("action", "")) not in ["party", "legacy_claim"]:\n\t\treturn\n'
                          '\tif not available_ids.has(selected_class):')
    old = '''	elif selected_class == "acolyte" or unlocked.has("acolyte") or not available_ids.has("acolyte"):
		var quests: Dictionary = _friend_quests()
		var progress: Dictionary = _quest_progress(selected_class)
		if not bool(progress["started"]):
			quests[selected_class] = {
				"kills_at_start": int(Save.stat("kills")),
				"runs_at_start": int(Save.stat("runs")),
			}
			Save.set_setting("svv_friend_quests", quests)
			Save.flush()
		elif bool(progress["ready"]):
			unlocked.append(selected_class)
			quests.erase(selected_class)
			Save.set_setting("svv_offline_friends", unlocked)
			Save.set_setting("svv_friend_quests", quests)
			Save.flush()
'''
    new = '''	elif str(model.get("action", "")) == "legacy_claim":
		var quests: Dictionary = _friend_quests().duplicate(true)
		var progress: Dictionary = _quest_progress(selected_class)
		if Journal.legacy_pending(quests, selected_class) and bool(progress["started"]) and bool(progress["ready"]):
			var previous: Dictionary = Save.data.duplicate(true)
			# Preserve the existing encrypted save transaction and all other
			# fields; never open a new global-stat recruitment from this UI.
			Save.flush()
			if Save._dirty:
				return
			var next: Dictionary = Save.data.duplicate(true)
			var friends: Array = unlocked.duplicate(true)
			friends.append(selected_class)
			quests.erase(selected_class)
			next.settings["svv_offline_friends"] = friends
			next.settings["svv_friend_quests"] = quests
			Save.data = next
			Save._dirty = true
			Save.flush()
			if Save._dirty:
				Save.data = previous
				return
			Save.emit_signal("changed")
'''
    source = replace_once(source, old, new)
    source = patch_native_job_alias(source)
    source = replace_once(source,
        "Mở Bạn bè, nhận và hoàn thành nhiệm vụ NPC để kết bạn. Sau đó mời tối đa ba NPC vào tổ đội. Mira là Tu sĩ hỗ trợ hồi máu đầu tiên.",
        "Mở Sổ tay Bạn bè để đọc lời đồn và bản đồ gặp NPC. Hoàn thành câu chuyện riêng mới kết bạn; tối đa ba đồng đội. Nhiệm vụ cũ đã nhận vẫn được giữ.")
    return source


def patch_native_job_alias(source):
    """Keep Nao's portrait/profile key; only map native party calls.
    Existing unknown/legacy IDs are not rewritten by this mapping.
    """
    source = replace_once(source,
        'if friends.has(job) and GameData.CLASSES.has(job) and not result.has(job) and result.size() < 3:',
        'if friends.has(job) and GameData.CLASSES.has(JournalCatalog.native_job(job)) and not result.has(job) and result.size() < 3:')
    anchor = "world.coop_classes.assign(party)"
    if source.count(anchor) != 2:
        raise ValueError("Journal native party assignment anchor drift")
    source = source.replace(anchor, "world.coop_classes.assign(_journal_native_party(party))")
    anchor = "func _restore_party() -> void:"
    helper = '''func _journal_native_party(party: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for job in party:
		var native_id: String = JournalCatalog.native_job(job)
		if GameData.CLASSES.has(native_id) and not result.has(native_id):
			result.append(native_id)
	return result


'''
    return replace_once(source, anchor, helper + anchor)


JOURNAL_REFRESH = '''func _journal_enabled() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-journal-qa")


func _journal_rows() -> Array[Dictionary]:
	var unlocked: Array = _unlocked_friends()
	var party: Array[String] = _party_members()
	var quests: Dictionary = _friend_quests()
	var bonds: Dictionary = JournalBonds.migrate(Save.setting("svv_friend_bonds_v1", {}), unlocked)
	var assignments: Dictionary = JournalCatalog.resolve(GameData.STAGES)
	var enabled: Array = ["acolyte"]
	# Keep old standalone native fixtures unchanged. Only the managed
	# QA runtime advertises these extra available encounters.
	var args := OS.get_cmdline_user_args()
	if args.has("--friend-schedule-qa") and args.has("--friend-encounter-qa"):
		if JournalHunt.native_contract(GameData.STAGES, GameData.MONSTERS):
			enabled.append("archer")
		if JournalResearch.native_contract(GameData.STAGES, GameData.MONSTERS):
			enabled.append("mage")
		# The journal can check equipped ownership in town. The runtime
		# separately verifies that the real follower exists in the run.
		var selected_pet: String = Save.active_pet()
		if not selected_pet.is_empty() and Save.has_pet(selected_pet) and GameData.PETS.has(selected_pet) and JournalRescue.native_map_contract(GameData.STAGES, GameData.MONSTERS):
			enabled.append("doram")
		if GameData.CLASSES.has("super_novice") and not SVVCompanionTown._first_original_sprite("novice").is_empty():
			enabled.append("novice")
		if GameData.CLASSES.has("swordsman") and not JournalDefense.native_lineup(GameData.STAGES,GameData.MONSTERS).is_empty() and not SVVCompanionTown._first_original_sprite("swordsman").is_empty():
			enabled.append("swordsman")
		if JournalCargo.native_contract(GameData.STAGES,GameData.CLASSES) and not SVVCompanionTown._first_original_sprite("merchant").is_empty():
			enabled.append("merchant")
		if JournalRelic.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS) and not SVVCompanionTown._first_original_sprite("thief").is_empty():
			enabled.append("thief")
		if JournalBounty.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS) and not SVVCompanionTown._first_original_sprite("gunslinger").is_empty():
			enabled.append("gunslinger")
		if JournalIntel.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS) and not SVVCompanionTown._first_original_sprite("ninja").is_empty():
			enabled.append("ninja")
		if JournalTrial.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS) and not SVVCompanionTown._first_original_sprite("taekwon").is_empty():
			enabled.append("taekwon")
	var rows: Array[Dictionary] = []
	available_ids = Journal.roster_ids(GameData.CLASSES, FRIEND_PROFILES, unlocked, quests)
	for job in available_ids:
		var progress: Dictionary = _quest_progress(job) if Journal.legacy_pending(quests, job) else {}
		var native_available: bool = GameData.CLASSES.has(JournalCatalog.native_job(job))
		var label: String = Journal.fallback_job_label(job) if job == "novice" or not native_available else _job_name(job)
		rows.append(Journal.entry(job, _friend_profile(job), label, bonds,
			assignments, unlocked, party, quests, progress, enabled, native_available))
	return rows


func journal_stage_caption(stage: String) -> String:
	if not _journal_enabled():
		return ""
	return Journal.stage_caption(_journal_rows(), stage)


func journal_grid_caption(stage: String) -> String:
	if not _journal_enabled():
		return ""
	return Journal.grid_caption(_journal_rows(), stage)


func journal_controller_targets(native_targets: Array) -> Array[Control]:
	return Journal.controller_targets(panel, native_targets)


func _journal_selected() -> Dictionary:
	for row in _journal_rows():
		if row["job"] == selected_class:
			return row
	return {}


func _refresh_friends() -> void:
	if friend_list == null:
		return
	var rows: Array[Dictionary] = _journal_rows()
	var old_focus: Control = get_viewport().gui_get_focus_owner()
	var restore_row_focus: bool = is_instance_valid(old_focus) and friend_list.is_ancestor_of(old_focus)
	var party: Array[String] = _party_members()
	var recruited_count: int = 0
	for row in rows:
		if row["recruited"]:
			recruited_count += 1
	status.text = "Đã kết bạn %d/%d · Tổ đội %d/3 · Quan hệ 10 tim" % [recruited_count, rows.size(), party.size()]
	for child in friend_list.get_children():
		friend_list.remove_child(child)
		child.queue_free()
	if not available_ids.has(selected_class):
		selected_class = available_ids[0] if not available_ids.is_empty() else ""
	var selected: Dictionary = {}
	var focus_target: Button
	for row in rows:
		var job: String = str(row["job"])
		var card: PanelContainer = Journal.make_row(row, _portrait_texture(job), job == selected_class, _select_friend)
		friend_list.add_child(card)
		if job == selected_class:
			selected = row
			focus_target = card.get_meta("select_button") as Button
	if selected.is_empty():
		friend_details.text = "Chưa có hồ sơ nhân vật."
		friend_heart_strip.hide()
		friend_action.disabled = true
		return
	friend_portrait.texture = _portrait_texture(selected_class)
	friend_portrait.modulate = Color(0.23, 0.23, 0.23, 1.0) if selected["hidden"] else Color.WHITE
	friend_portrait.visible = portrait_atlas != null
	friend_heart_strip.show()
	SVVUIAccess.set_friend_hearts(friend_heart_strip,int(selected["hearts"]))
	friend_details.text = Journal.detail_text(selected, rows)
	friend_action.text = str(selected["action_label"])
	friend_action.disabled = str(selected["action"]) not in ["party", "legacy_claim"]
	if panel.visible and is_instance_valid(focus_target) and (restore_row_focus or (old_focus == friend_action and friend_action.disabled)):
		focus_target.grab_focus.call_deferred()
'''



def transform_accessibility(source):
    """Restrict only the disposable journal to its own focusable controls."""
    anchor = ('\tvar modal: Node = modal_root()\n'
              '\tif modal != null:\n'
              '\t\treturn pad.call("_buttons_in", modal)\n')
    replacement = ('\tvar modal: Node = modal_root()\n'
                   '\tif modal != null:\n'
                   '\t\tif modal == SVVAssistant.panel and SVVAssistant._journal_enabled():\n'
                   '\t\t\treturn SVVAssistant.journal_controller_targets(pad.call("_buttons_in", modal))\n'
                   '\t\treturn pad.call("_buttons_in", modal)\n')
    return replace_once(source, anchor, replacement)


def transform_preparation(source):
    """Only the audited ordinary adventure preparation function, not Training."""
    import re
    matches = list(re.finditer(r"(?m)^func show_prep\(stage_id\s*:\s*String\)[^\n]*:\s*\n", source))
    if len(matches) != 1 or 'svv_w45_stage_friend_caption' in source:
        raise ValueError("Native adventure preparation contract changed or already patched")
    start = matches[0].end()
    end = re.search(r"(?m)^(?:static )?func ", source[start:])
    stop = start + end.start() if end else len(source)
    body = source[start:stop]
    anchor = "\thcol.add_child(lv)\n"
    if body.count(anchor) != 1 or "GameData.STAGES[stage_id]" not in body or "world.set_stage(" not in body:
        raise ValueError("Audited show_prep layout/route anchor changed")
    addition = (
        '\tvar svv_w45_caption: String = SVVAssistant.journal_stage_caption(stage_id)\n'
        '\tif not svv_w45_caption.is_empty():\n'
        '\t\tvar svv_w45_stage_friend_caption := Label.new()\n'
        '\t\tsvv_w45_stage_friend_caption.name = "SVVFriendStageCaption"\n'
        '\t\tsvv_w45_stage_friend_caption.text = svv_w45_caption\n'
        '\t\tsvv_w45_stage_friend_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART\n'
        '\t\tsvv_w45_stage_friend_caption.add_theme_font_size_override("font_size", 12)\n'
        '\t\tsvv_w45_stage_friend_caption.add_theme_color_override("font_color", UiKit.MUTED)\n'
        '\t\tsvv_w45_stage_friend_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE\n'
        '\t\tsvv_w45_stage_friend_caption.set_meta("svv_friend_stage", stage_id)\n'
        '\t\thcol.add_child(svv_w45_stage_friend_caption)\n'
    )
    body = body.replace(anchor, anchor + addition, 1)
    return source[:start] + body + source[stop:]


def transform_selector(source):
    """Use the audited native custom-drawn stage rows, preserving route and lock logic."""
    import re
    header = re.search(r"(?m)^func _draw\([^\n]*\)[^\n]*:\s*\n", source)
    if not header or "svv_friend_grid_counters" in source:
        raise ValueError("Native selector draw contract changed")
    end = re.search(r"(?m)^(?:static )?func ", source[header.end():])
    stop = header.end() + end.start() if end else len(source)
    body = source[header.end():stop]
    title = "\t\tdraw_string(_font_bold, Vector2(10, y + 10), stage_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)\n"
    info = "\t\tdraw_string(_font, Vector2(10, y + 10), info, HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 20, 9, color)\n"
    ink = "color"
    if title.replace(", color)", ", DarkUi.ink(color))") in body:
        ink = "DarkUi.ink(color)"
        title = title.replace(", color)", ", " + ink + ")")
        info = info.replace(", color)", ", " + ink + ")")
    loop = "\tfor i in _ids.size():\n"
    if any(body.count(anchor) != 1 for anchor in (title, info, loop)) or "GameData.STAGES[id]" not in body:
        raise ValueError("Audited selector row anchors changed")
    body = body.replace(loop, "\tvar svv_friend_grid_counters: Dictionary = {}\n" + loop, 1)
    body = body.replace(title, "", 1)
    addition = '''		var svv_counter: String = SVVAssistant.journal_grid_caption(id)
		var svv_info_width: float = _font.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		var svv_left: float = maxf(0.0, SIZE.x - 24.0 - svv_info_width)
		var svv_count_width: float = _font.get_string_size(svv_counter, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		if not svv_counter.is_empty() and svv_left > svv_count_width + 34.0:
			var svv_title_width: float = minf(_font_bold.get_string_size(stage_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, svv_left - svv_count_width - 6.0)
			draw_string(_font_bold, Vector2(10, y + 10), stage_name, HORIZONTAL_ALIGNMENT_LEFT, svv_title_width, 10, color)
			draw_string(_font, Vector2(16.0 + svv_title_width, y + 10), svv_counter, HORIZONTAL_ALIGNMENT_LEFT, svv_count_width + 1.0, 9, color)
			svv_friend_grid_counters[id] = svv_counter
		else:
			draw_string(_font_bold, Vector2(10, y + 10), stage_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)
'''
    body = body.replace(info, addition.replace(", color)", ", " + ink + ")") + info, 1)
    anchor = "\tvar sel: Dictionary = GameData.STAGES[_ids[selected]]\n"
    body = replace_once(body, anchor, '\tset_meta("svv_friend_grid_counters", svv_friend_grid_counters)\n' + anchor)
    return source[:header.end()] + body + source[stop:]


def transform_preview(source):
    """Full counter on the actual stage preview, independent of narrow rows."""
    import re
    header = re.search(r"(?m)^func show_stage\(id\s*:\s*String[^\n]*\)[^\n]*:\s*\n", source)
    if not header or "SVVFriendPreviewCaption" in source:
        raise ValueError("Stage preview contract changed")
    end = re.search(r"(?m)^(?:static )?func ", source[header.end():])
    stop = header.end() + end.start() if end else len(source)
    body = source[header.end():stop]
    anchor = "\t_content.add_child(head)\n"
    if "GameData.STAGES[id]" not in body:
        raise ValueError("Stage preview uses different data")
    addition = '''	var svv_preview_caption: String = SVVAssistant.journal_stage_caption(id)
	if not svv_preview_caption.is_empty():
		var svv_preview := Label.new()
		svv_preview.name = "SVVFriendPreviewCaption"
		svv_preview.text = svv_preview_caption
		svv_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		svv_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		svv_preview.add_theme_font_size_override("font_size", 12)
		svv_preview.add_theme_color_override("font_color", UiKit.MUTED)
		svv_preview.set_meta("svv_friend_stage", id)
		_content.add_child(svv_preview)
'''
    body = replace_once(body, anchor, anchor + addition)
    return source[:header.end()] + body + source[stop:]


def transform_world_selector(source):
    """Actual native world_select map card. Reuse its existing map-code line."""
    import re
    header = re.search(r"(?m)^func _map_card\(sid\s*:\s*String\)[^\n]*:\s*\n", source)
    if not header or "SVVFriendMapCounter" in source:
        raise ValueError("Actual native map card contract changed")
    end = re.search(r"(?m)^(?:static )?func ", source[header.end():])
    stop = header.end() + end.start() if end else len(source)
    body = source[header.end():stop]
    title = "\tcol.add_child(UiKit.label(tr(str(st.name)), 15, UiKit.TEXT, true))\n"
    lines = list(re.finditer(r"(?m)^\tcol\.add_child\(UiKit\.label\([^\n]*str\(st\.get\([^\n]*, 11, Color\(0\.45, 0\.35, 0\.7\)\)\)[ \t]*$", body))
    if body.count(title) != 1 or len(lines) != 1 or "GameData.STAGES[sid]" not in body or "b.pressed.connect" not in body:
        raise ValueError("Audited map card label/selection anchors changed")
    line = lines[0]
    addition = '''
	var svv_counter: String = SVVAssistant.journal_grid_caption(sid)
	if not svv_counter.is_empty():
		var svv_map_code := col.get_child(col.get_child_count() - 1) as Label
		if is_instance_valid(svv_map_code):
			svv_map_code.name = "SVVFriendMapCounter"
			svv_map_code.text = svv_counter + " · " + svv_map_code.text
			svv_map_code.tooltip_text = SVVAssistant.journal_stage_caption(sid)
			svv_map_code.mouse_filter = Control.MOUSE_FILTER_IGNORE
			svv_map_code.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			svv_map_code.set_meta("svv_friend_stage", sid)
			svv_map_code.set_meta("svv_friend_count", svv_counter)
'''
    body = body[:line.end()] + addition + body[line.end():]
    return source[:header.end()] + body + source[stop:]


def install(project):
    project = Path(project).resolve()
    if "work" not in project.parts or not (project / "project.godot").is_file():
        raise ValueError("Requires disposable QA project under work/")
    addon = project / "addons/svv_offline"
    assistant = addon / "offline_assistant.gd"
    changed = transform(assistant.read_text(encoding="utf-8"))
    menus = project / "scripts/ui/menus.gd"
    prepared = transform_preparation(menus.read_text(encoding="utf-8"))
    access = addon / "ui_accessibility.gd"
    accessible = transform_accessibility(access.read_text(encoding="utf-8"))
    selector = project / "scripts/ui/ro_server_select.gd"
    selected = transform_selector(selector.read_text(encoding="utf-8"))
    preview = project / "scripts/ui/stage_preview.gd"
    previewed = transform_preview(preview.read_text(encoding="utf-8"))
    world_selector = project / "scripts/ui/world_select.gd"
    world_selected = transform_world_selector(world_selector.read_text(encoding="utf-8"))
    for name in ("friend_bonds", "friend_party_bonds", "friend_story4", "friend_story8", "friend_support6", "friend_encounter_catalog", "friend_mira_quest", "friend_journal", "friend_elowen_quest", "friend_eira_quest", "friend_lumi_quest", "friend_nao_quest", "friend_alden_quest", "friend_mino_quest", "friend_riku_quest", "friend_cole_quest", "friend_haneul_quest", "friend_kira_quest"):
        shutil.copyfile(ROOT / "original-addons" / (name + ".gd"), addon / (name + ".gd"))
    for name in ("friend_heart_filled.svg", "friend_heart_empty.svg"):
        shutil.copyfile(ROOT / "original-addons" / name, addon / name)
    assistant.write_text(changed, encoding="utf-8", newline="\n")
    menus.write_text(prepared, encoding="utf-8", newline="\n")
    access.write_text(accessible, encoding="utf-8", newline="\n")
    selector.write_text(selected, encoding="utf-8", newline="\n")
    preview.write_text(previewed, encoding="utf-8", newline="\n")
    world_selector.write_text(world_selected, encoding="utf-8", newline="\n")
