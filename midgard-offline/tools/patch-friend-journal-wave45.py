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
                          'const JournalCatalog = preload("res://addons/svv_offline/friend_encounter_catalog.gd")\n')
    source = replace_once(source, 'title.text = "Bằng hữu Midgard"', 'title.text = "Sổ tay Bạn bè"')
    source = replace_once(source, 'roster_heading.text = "Cư dân Midgard · chọn NPC để xem nhiệm vụ"',
                          'roster_heading.text = "Cư dân Midgard · nơi gặp và tình bạn"')
    source = replace_once(source, 'status.text = "Làm nhiệm vụ để kết bạn rồi mời vào tổ đội (tối đa 3 đồng đội)."',
                          'status.text = "Gặp gỡ trên bản đồ, đồng hành và kết bạn."')
    source = replace_once(source, '\tvar width := minf(710, size.x - 24)',
                          '\tif is_instance_valid(friend_portrait):\n'
                          '\t\tfriend_portrait.visible = portrait_atlas != null and size.x > 470.0\n'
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
    source = replace_once(source,
        "Mở Bạn bè, nhận và hoàn thành nhiệm vụ NPC để kết bạn. Sau đó mời tối đa ba NPC vào tổ đội. Mira là Tu sĩ hỗ trợ hồi máu đầu tiên.",
        "Mở Sổ tay Bạn bè để đọc lời đồn và bản đồ gặp NPC. Hoàn thành câu chuyện riêng mới kết bạn; tối đa ba đồng đội. Nhiệm vụ cũ đã nhận vẫn được giữ.")
    return source


JOURNAL_REFRESH = '''func _journal_enabled() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-journal-qa")


func _journal_rows() -> Array[Dictionary]:
	var unlocked: Array = _unlocked_friends()
	var party: Array[String] = _party_members()
	var quests: Dictionary = _friend_quests()
	var bonds: Dictionary = JournalBonds.migrate(Save.setting("svv_friend_bonds_v1", {}), unlocked)
	var assignments: Dictionary = JournalCatalog.resolve(GameData.STAGES)
	var rows: Array[Dictionary] = []
	available_ids = Journal.roster_ids(GameData.CLASSES, FRIEND_PROFILES, unlocked, quests)
	for job in available_ids:
		var progress: Dictionary = _quest_progress(job) if Journal.legacy_pending(quests, job) else {}
		rows.append(Journal.entry(job, _friend_profile(job), _job_name(job), bonds,
			assignments, unlocked, party, quests, progress, ["acolyte"]))
	return rows


func journal_stage_caption(stage: String) -> String:
	if not _journal_enabled():
		return ""
	return Journal.stage_caption(_journal_rows(), stage)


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
	status.text = "Đã kết bạn %d/%d · Tổ đội %d/3 · Quan hệ 10 tim" % [_unlocked_friends().size(), rows.size(), party.size()]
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
		friend_action.disabled = true
		return
	friend_portrait.texture = _portrait_texture(selected_class)
	friend_portrait.modulate = Color(0.23, 0.23, 0.23, 1.0) if selected["hidden"] else Color.WHITE
	friend_portrait.visible = portrait_atlas != null and get_viewport().get_visible_rect().size.x > 470.0
	friend_details.text = Journal.detail_text(selected, rows)
	friend_action.text = str(selected["action_label"])
	friend_action.disabled = str(selected["action"]) not in ["party", "legacy_claim"]
	if panel.visible and is_instance_valid(focus_target) and (restore_row_focus or (old_focus == friend_action and friend_action.disabled)):
		focus_target.grab_focus.call_deferred()
'''


def install(project):
    project = Path(project).resolve()
    if "work" not in project.parts or not (project / "project.godot").is_file():
        raise ValueError("Requires disposable QA project under work/")
    addon = project / "addons/svv_offline"
    assistant = addon / "offline_assistant.gd"
    changed = transform(assistant.read_text(encoding="utf-8"))
    for name in ("friend_bonds", "friend_encounter_catalog", "friend_mira_quest", "friend_journal"):
        shutil.copyfile(ROOT / "original-addons" / (name + ".gd"), addon / (name + ".gd"))
    assistant.write_text(changed, encoding="utf-8", newline="\n")
