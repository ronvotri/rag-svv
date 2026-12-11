#!/usr/bin/env python3
"""Keep native Training/Festival gameplay while removing Festival service calls.

Applied only to a disposable prepared client. No saved build is invented,
consumed or modified; the native build picker and combat engine remain intact.
The reviewed signature/route checks fail closed on an incompatible upstream.
"""
from __future__ import annotations

import argparse
import importlib.util
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("offline_prepare", ROOT / "prepare-original-offline.py")
prepare = importlib.util.module_from_spec(spec)
spec.loader.exec_module(prepare)

METHODS = {
    "_festival_go": r"i\s*:\s*int",
    "_festival_records": r"fr\s*:\s*Dictionary",
    "_festival_submit": r"res\s*:\s*Dictionary\s*,\s*place\s*:\s*Label",
    "_festival_daily_row": r"col\s*:\s*Control\s*,\s*checks\s*:\s*int",
}

GO = '''if world == null or world.running or world.net.mode != "" or world.net.eos() != null or world.cloud._enabled():
	return
if RunSave.exists():
	show_npc_line("nearQ", "npc_teleporter", "Bạn còn một lượt đang lưu. Hãy tiếp tục hoặc kết thúc lượt đó trước khi vào Festival để giữ tiến trình.")
	return
var builds: Array = Save.tower_builds()
if i < 0 or i >= builds.size() or not builds[i] is Dictionary:
	return
if not GameData.CLASSES.has(str(builds[i].get("class", ""))):
	return
show_loading(func(): _svv_start_festival_offline(i), [str(GameData.FESTIVAL_STAGE.map)])'''

START_OFFLINE = '''if world == null or world.net.mode != "" or world.net.eos() != null or world.cloud._enabled() or RunSave.exists():
	return
var builds: Array = Save.tower_builds()
if i < 0 or i >= builds.size() or not builds[i] is Dictionary or not GameData.CLASSES.has(str(builds[i].get("class", ""))):
	return
# Preserve the selected roster: start_run creates native BotHero allies.
# Apply only a saved build of the ally's own class; never clone another class.
world.start_festival(i)
for ally in world.heroes:
	if not is_instance_valid(ally) or ally == world.player or not ally.input is HeroInput.BotHero:
		continue
	for saved in builds:
		if saved is Dictionary and str(saved.get("class", "")) == str(ally.class_id):
			world._festival_hero(ally, saved.duplicate(true))
			break'''

RECORDS = '''var body: VBoxContainer = fr.body
for child in body.get_children():
	child.queue_free()
if fr.get("sub") is Label:
	(fr.sub as Label).text = "Kỷ lục trên thiết bị"
if fr.get("note") is Label:
	(fr.note as Label).text = "Solo / tổ đội AI offline"
body.add_child(_fest_note("★", "Điểm từ trận Festival thật trên thiết bị này; không gửi lên bảng hạng online."))
var stored: Variant = Save.setting("svv_native_festival_records", {})
var records: Dictionary = stored if stored is Dictionary else {}
var keys: Array = records.keys()
keys.sort()
if keys.is_empty():
	body.add_child(_fest_note("•", "Chưa có kỷ lục. Chọn build đã lưu để vào đấu trường."))
for key in keys:
	if not records[key] is Dictionary:
		continue
	var row: Dictionary = records[key]
	var cid: String = str(row.get("class", key))
	if not GameData.CLASSES.has(cid):
		continue
	var damage: float = float(row.get("damage", 0.0))
	if not is_finite(damage) or damage < 0.0:
		continue
	var name: String = tr(str(GameData.CLASSES[cid].get("name", cid)))
	name += " · Tổ đội AI" if row.get("party", []) is Array and not row.get("party", []).is_empty() else " · Solo"
	body.add_child(_fest_note("•", "%s · %d Emperium · %s sát thương" % [name, int(row.get("checks", 0)), Leaderboard.big_text(damage)]))'''

SUBMIT = '''if world == null or world.net.mode != "" or world.net.eos() != null or world.cloud._enabled() or not world.festival_mode:
	return
var native: Node = world.get("festival")
if not is_instance_valid(native) or str(native.get("state")) != "done" or not native.has_method("score"):
	return
var hero: Player = world.player
if not is_instance_valid(hero) or world.heroes.is_empty() or world.heroes.size() > 4:
	return
var party: Array[String] = []
for ally in world.heroes:
	if ally == hero:
		continue
	if not is_instance_valid(ally) or not ally.input is HeroInput.BotHero:
		return
	party.append(str(ally.class_id))
party.sort()
var damage: float = float(native.call("score"))
var checks: int = int(native.get("checks"))
if not is_finite(damage) or damage < 0.0 or checks < 0:
	return
if not native.has_meta("svv_local_record_saved"):
	var stored: Variant = Save.setting("svv_native_festival_records", {})
	var records: Dictionary = stored.duplicate(true) if stored is Dictionary else {}
	var cid: String = str(hero.class_id)
	var key: String = cid if party.is_empty() else cid + "+ai:" + ",".join(party)
	var previous: Variant = records.get(key, {})
	var previous_damage: float = float(previous.get("damage", 0.0)) if previous is Dictionary else 0.0
	if not is_finite(previous_damage) or damage > previous_damage or not records.has(key):
		records[key] = {"damage": damage, "checks": checks, "class": cid, "party": party}
		Save.set_setting("svv_native_festival_records", records)
		Save.flush()
	native.set_meta("svv_local_record_saved", true)
if is_instance_valid(place):
	place.text = "Đã ghi kỷ lục trên thiết bị · Không gửi điểm hoặc nhận thưởng online"'''

DAILY = '''# Official daily rewards require a service; never grant them offline.
if checks > 0:
	col.add_child(_fest_note("•", "Festival offline: không nhận thưởng ngày hoặc thứ hạng online."))'''

TRAINING_GUARD = '''if world == null or world.net.mode != "" or world.net.eos() != null or world.cloud._enabled():
	return
if RunSave.exists():
	show_npc_line("nearQ", "npc_teleporter", "Bạn còn một lượt đang lưu. Hãy tiếp tục hoặc kết thúc lượt đó trước khi luyện tập để giữ tiến trình.")
	return
'''


def method_body(source: str, name: str) -> str:
    match = re.search(r"(?m)^func " + re.escape(name) + r"\([^\n]*\)[^\n]*:\s*\n", source)
    if match is None:
        raise ValueError("Native activity method missing: " + name)
    following = re.search(r"(?m)^(?:static )?func ", source[match.end():])
    end = match.end() + following.start() if following else len(source)
    return source[match.start():end]


def transform(source: str, nearq_source: str | None = None) -> str:
    if '"svv_native_festival_records"' in source:
        raise ValueError("Native activities already patched")
    for name, arguments in METHODS.items():
        pattern = r"(?m)^func " + name + r"\(\s*" + arguments + r"\s*\)\s*(?:->\s*void\s*)?:"
        if len(re.findall(pattern, source)) != 1:
            raise ValueError("Native activity signature changed: " + name)
    teleporter = method_body(source, "show_teleporter")
    if not all(token in teleporter for token in ("_start_training", "show_festival", "_teleport_card")):
        if ('NearqWindow.show(self, class_id)' not in teleporter or nearq_source is None
                or not all(token in nearq_source for token in (
                    'static func show(m, class_id: String)', 'm._start_training(class_id)',
                    'm.show_festival()', 'm.show_world_boss(class_id)', '_tile(m,'))):
            raise ValueError("Native destination routes changed")
    training = method_body(source, "_start_training")
    if not all(token in training for token in ("class_id", "start_run", "TRAINING_STAGE", "show_loading")):
        raise ValueError("Native training flow changed")
    festival = method_body(source, "show_festival")
    if not all(token in festival for token in ("tower_builds", "_festival_go", "_festival_records")):
        raise ValueError("Native Festival build picker changed")
    outcome = method_body(source, "show_festival_result")
    if outcome.count("world.start_festival(i)") != 1:
        raise ValueError("Native Festival retry route changed")
    result = source
    for name, body in (("_festival_go", GO), ("_festival_records", RECORDS),
                       ("_festival_submit", SUBMIT), ("_festival_daily_row", DAILY)):
        result = prepare.replace_function(result, name, body)
    # Preserve the actual result UI and its home/retry callbacks, routing only
    # the native retry through the same local party adapter as first entry.
    result = result.replace(outcome, outcome.replace("world.start_festival(i)", "_svv_start_festival_offline(i)"), 1)
    # The native start_run clears RunSave, even for a training session. Keep
    # its actual movement/dummies/build loading code, but never silently erase
    # a suspended adventure to enter an optional activity.
    header = re.search(r"(?m)^func _start_training\(\s*class_id\s*:\s*String\s*\)\s*(?:->\s*void\s*)?:[^\n]*\n", result)
    if header is None:
        raise ValueError("Native training entry signature changed")
    result = result[:header.end()] + ''.join('\t' + line + '\n' for line in TRAINING_GUARD.splitlines()) + result[header.end():]
    result += '\n\nfunc _svv_start_festival_offline(i: int) -> void:\n' + ''.join('\t' + line + '\n' for line in START_OFFLINE.splitlines())
    return result


def quick_activity_hooks(main: str, menus: str) -> tuple[str, str]:
    """Expose the ephemeral snapshot only to the native Festival lookup."""
    marker = "SVVCoopActivities.festival_builds()"
    entry = '\tif SVVCoopActivities.open_quick_emp():\n\t\treturn\n'
    native = method_body(main, "start_festival")
    if marker not in native:
        if native.count("Save.tower_builds()") < 1:
            raise ValueError("Native Festival build lookup changed")
        main = main.replace(native, native.replace("Save.tower_builds()", marker), 1)
    elif "Save.tower_builds()" in native:
        raise ValueError("Partial quick Festival build hook")
    body = method_body(menus, "show_festival")
    if entry not in body:
        head, remainder = body.split("\n", 1)
        menus = menus.replace(body, head + "\n" + entry + remainder, 1)
    result = method_body(menus, "show_festival_result")
    if "Save.tower_builds()" in result:
        menus = menus.replace(result, result.replace("Save.tower_builds()", marker), 1)
    return main, menus


def apply(project: Path) -> dict:
    path = Path(project) / "scripts/ui/menus.gd"
    original = path.read_text(encoding="utf-8")
    nearq = project / "scripts/ui/nearq_window.gd"
    changed = transform(original, nearq.read_text(encoding="utf-8") if nearq.is_file() else None)
    path.write_text(changed, encoding="utf-8", newline="\n")
    coop_spec = importlib.util.spec_from_file_location("svv_local_coop_activities", ROOT / "patch-local-coop-activities.py")
    coop_module = importlib.util.module_from_spec(coop_spec)
    coop_spec.loader.exec_module(coop_module)
    coop_module.apply_menus(Path(project))
    main_path = Path(project) / "scripts/core/main.gd"
    main, menus = quick_activity_hooks(main_path.read_text(encoding="utf-8"), path.read_text(encoding="utf-8"))
    if 'NearqWindow.show(self, class_id)' in menus:
        modern_spec = importlib.util.spec_from_file_location("svv_modern_nearq", ROOT / "patch-modern-nearq.py")
        modern = importlib.util.module_from_spec(modern_spec)
        modern_spec.loader.exec_module(modern)
        stamp_spec = importlib.util.spec_from_file_location("svv_native_destination_stamp", ROOT / "patch-native-destination-review.py")
        stamp = importlib.util.module_from_spec(stamp_spec)
        stamp_spec.loader.exec_module(stamp)
        main = stamp.inject_town_class(main)
        modern.apply(Path(project))
    main_path.write_text(main, encoding="utf-8", newline="\n")
    path.write_text(menus, encoding="utf-8", newline="\n")
    return {"native_training_preserved": True, "native_festival_build_picker_preserved": True,
            "festival_native_ai_party": True, "official_festival_submission": False,
            "runtime_verified": False}


def instrument_training_damage_review(source: str) -> str:
    """Observe a real hurt before native immortal dummies reset their HP.

    QA-only metadata, installed only in a disposable acceptance project.
    The native damage, HP assignment and reset behavior stay untouched.
    """
    anchor = '\thp -= amount\n'
    marker = 'svv_activity_hit_hp'
    if source.count(anchor) != 1 or marker in source:
        raise ValueError('Native hurt observer anchor changed or already instrumented')
    observation = ('\tif bool(get_meta("svv_activity_target", false)):\n'
                   '\t\tset_meta("svv_activity_hit_hp", hp)\n'
                   '\t\tset_meta("svv_activity_received_damage", float(get_meta("svv_activity_received_damage", 0.0)) + amount)\n')
    return source.replace(anchor, anchor + observation, 1)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    print(apply(args.project))
