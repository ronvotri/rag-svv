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
show_loading(func(): _svv_start_festival_solo(i), [str(GameData.FESTIVAL_STAGE.map)])'''

START_SOLO = '''if world == null or world.net.mode != "" or world.net.eos() != null or world.cloud._enabled() or RunSave.exists():
	return
var builds: Array = Save.tower_builds()
if i < 0 or i >= builds.size() or not builds[i] is Dictionary or not GameData.CLASSES.has(str(builds[i].get("class", ""))):
	return
# Initial selection and the original result screen's Again use this same
# adapter. The player's selected adventure roster survives the solo run.
var selected_roster: Array[String] = world.coop_classes.duplicate()
world.coop_classes.clear()
world.start_festival(i)
world.coop_classes.assign(selected_roster)'''

RECORDS = '''var body: VBoxContainer = fr.body
for child in body.get_children():
	child.queue_free()
if fr.get("sub") is Label:
	(fr.sub as Label).text = "Kỷ lục trên thiết bị"
if fr.get("note") is Label:
	(fr.note as Label).text = "Solo offline"
body.add_child(_fest_note("★", "Điểm từ trận Festival thật trên thiết bị này; không gửi lên bảng hạng online."))
var stored: Variant = Save.setting("svv_native_festival_records", {})
var records: Dictionary = stored if stored is Dictionary else {}
var keys: Array = records.keys()
keys.sort()
if keys.is_empty():
	body.add_child(_fest_note("•", "Chưa có kỷ lục. Chọn build đã lưu để vào đấu trường."))
for key in keys:
	if not GameData.CLASSES.has(str(key)) or not records[key] is Dictionary:
		continue
	var row: Dictionary = records[key]
	var damage: float = float(row.get("damage", 0.0))
	if not is_finite(damage) or damage < 0.0:
		continue
	var name: String = tr(str(GameData.CLASSES[str(key)].get("name", key)))
	body.add_child(_fest_note("•", "%s · %d Emperium · %s sát thương" % [name, int(row.get("checks", 0)), Leaderboard.big_text(damage)]))'''

SUBMIT = '''if world == null or world.net.mode != "" or world.net.eos() != null or world.cloud._enabled() or not world.festival_mode:
	return
var native: Node = world.get("festival")
if not is_instance_valid(native) or str(native.get("state")) != "done" or not native.has_method("score"):
	return
var hero: Player = world.player
if not is_instance_valid(hero) or world.heroes.size() != 1:
	return
var damage: float = float(native.call("score"))
var checks: int = int(native.get("checks"))
if not is_finite(damage) or damage < 0.0 or checks < 0:
	return
if not native.has_meta("svv_local_record_saved"):
	var stored: Variant = Save.setting("svv_native_festival_records", {})
	var records: Dictionary = stored.duplicate(true) if stored is Dictionary else {}
	var cid: String = str(hero.class_id)
	var previous: Variant = records.get(cid, {})
	var previous_damage: float = float(previous.get("damage", 0.0)) if previous is Dictionary else 0.0
	if not is_finite(previous_damage) or damage > previous_damage or not records.has(cid):
		records[cid] = {"damage": damage, "checks": checks, "class": cid}
		Save.set_setting("svv_native_festival_records", records)
		Save.flush()
	native.set_meta("svv_local_record_saved", true)
if is_instance_valid(place):
	place.text = "Đã ghi kỷ lục trên thiết bị · Không gửi điểm hoặc nhận thưởng online"'''

DAILY = '''# Official daily rewards require a service; never grant them offline.
if checks > 0:
	col.add_child(_fest_note("•", "Luyện solo offline: không nhận thưởng ngày hoặc thứ hạng online."))'''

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


def transform(source: str) -> str:
    if '"svv_native_festival_records"' in source:
        raise ValueError("Native activities already patched")
    for name, arguments in METHODS.items():
        pattern = r"(?m)^func " + name + r"\(\s*" + arguments + r"\s*\)\s*(?:->\s*void\s*)?:"
        if len(re.findall(pattern, source)) != 1:
            raise ValueError("Native activity signature changed: " + name)
    teleporter = method_body(source, "show_teleporter")
    if not all(token in teleporter for token in ("_start_training", "show_festival", "_teleport_card")):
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
    # the native retry through the same local solo adapter as first entry.
    result = result.replace(outcome, outcome.replace("world.start_festival(i)", "_svv_start_festival_solo(i)"), 1)
    # The native start_run clears RunSave, even for a training session. Keep
    # its actual movement/dummies/build loading code, but never silently erase
    # a suspended adventure to enter an optional activity.
    header = re.search(r"(?m)^func _start_training\(\s*class_id\s*:\s*String\s*\)\s*(?:->\s*void\s*)?:[^\n]*\n", result)
    if header is None:
        raise ValueError("Native training entry signature changed")
    result = result[:header.end()] + ''.join('\t' + line + '\n' for line in TRAINING_GUARD.splitlines()) + result[header.end():]
    result += '\n\nfunc _svv_start_festival_solo(i: int) -> void:\n' + ''.join('\t' + line + '\n' for line in START_SOLO.splitlines())
    return result


def apply(project: Path) -> dict:
    path = Path(project) / "scripts/ui/menus.gd"
    original = path.read_text(encoding="utf-8")
    changed = transform(original)
    path.write_text(changed, encoding="utf-8", newline="\n")
    return {"native_training_preserved": True, "native_festival_build_picker_preserved": True,
            "festival_solo_offline": True, "official_festival_submission": False,
            "runtime_verified": False}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    print(apply(args.project))
