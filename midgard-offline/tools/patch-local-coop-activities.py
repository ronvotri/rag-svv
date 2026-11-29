#!/usr/bin/env python3
"""Install narrow authored hooks for LAN activities in a disposable client.

The original combat engine remains private. No community boss/rank endpoints
are enabled. Fail closed if native function contracts drift.
"""
from __future__ import annotations

import argparse
from pathlib import Path
import re


def method(source: str, name: str) -> tuple[int, int]:
    found = list(re.finditer(r"(?m)^func " + re.escape(name) + r"\([^\n]*\)[^\n]*:\s*\n", source))
    if len(found) != 1:
        raise ValueError("Expected one native method: " + name)
    start = found[0].start()
    following = re.search(r"(?m)^(?:static )?func ", source[found[0].end():])
    end = found[0].end() + following.start() if following else len(source)
    return start, end


def edit(source: str, name: str, anchor: str, replacement: str) -> str:
    a, b = method(source, name)
    body = source[a:b]
    if body.count(anchor) != 1:
        raise ValueError("Native activity hook drift: " + name)
    return source[:a] + body.replace(anchor, replacement, 1) + source[b:]


def transform(relative: str, source: str) -> str:
    if "SVVCoopActivities" in source:
        if relative == "scripts/net/net_sync.gd" and source.count("SVVCoopActivities") == 4 and "SVVCoopActivities.finish_native_run(victory)" in source and "SVVCoopActivities.host_gone()" not in source:
            a, _ = method(source, "_on_server_gone")
            line_end = source.index("\n", a) + 1
            return source[:line_end] + '\tif SVVCoopActivities.host_gone():\n\t\treturn\n' + source[line_end:]
        if relative in ["scripts/net/net_sync.gd", "scripts/core/main.gd"] and source.count("SVVCoopActivities") == 3 and "SVVCoopActivities.finish_native_run" not in source:
            name = "_on_run_end" if relative == "scripts/net/net_sync.gd" else "_end_run"
            a, _ = method(source, name)
            line_end = source.index("\n", a) + 1
            upgraded = source[:line_end] + '\tif SVVCoopActivities.finish_native_run(victory):\n\t\treturn\n' + source[line_end:]
            return transform(relative, upgraded)
        expected = {"scripts/net/net_sync.gd": 5, "scripts/core/main.gd": 4,
                    "scripts/core/festival_run.gd": 2, "scripts/ui/menus.gd": 9, "scripts/core/mvp_raid.gd": 1}
        if relative == "scripts/core/mvp_raid.gd" and "SVVCoopActivities.boss_spawned(boss)" not in source:
            raise ValueError("Partial boss spawn hook")
        if source.count("SVVCoopActivities") == expected.get(relative, -1):
            return source
        raise ValueError("Partial co-op activity hooks: " + relative)
    if relative == "scripts/net/net_sync.gd":
        source = edit(source, "_start_info", "\treturn info", '\tvar svv_info: Dictionary = SVVCoopActivities.network_start_info()\n\tif not svv_info.is_empty():\n\t\tinfo["svv_activity"] = svv_info\n\treturn info')
        source = edit(source, "_start_maps", '\tif bool(info.get("festival", false)):', '\tvar svv_marker: Variant = info.get("svv_activity", {})\n\tif svv_marker is Dictionary and SVVCoopActivities.valid_marker(svv_marker) and str(svv_marker.get("kind", "")) == "world_boss":\n\t\treturn [str(GameData.STAGES[GameData.TRAINING_STAGE].map), str(GameData.RAIDS[str(svv_marker.boss)].arena)]\n\tif bool(info.get("festival", false)):')
        source = edit(source, "_on_tower_ask", '\t_tower_pick.clear()', '\tif SVVCoopActivities.reject_invitation():\n\t\tsend(1, "tower_pick", [-1, {}, {}])\n\t\treturn\n\t_tower_pick.clear()')
    elif relative == "scripts/core/main.gd":
        source = edit(source, "net_client_start", '\tvar climb: Dictionary = info.get("tower", {})', '\tvar svv_marker: Variant = info.get("svv_activity", {})\n\tvar svv_boss: bool = svv_marker is Dictionary and SVVCoopActivities.valid_marker(svv_marker) and str(svv_marker.get("kind", "")) == "world_boss"\n\tvar climb: Dictionary = info.get("tower", {})')
        source = edit(source, "net_client_start", '\tif festival_mode:', '\tif svv_boss:\n\t\tstage_id = GameData.TRAINING_STAGE\n\t\tstage = GameData.STAGES[stage_id]\n\t\t_load_map(str(stage.map))\n\telif festival_mode:')
        # There are two festival branches. Only the post-party mirror creation
        # must be skipped; preserve the preceding map-selection branch.
        source = edit(source, "net_client_start", '\telif festival_mode:\n\t\t_client_festival()', '\telif festival_mode and not svv_boss:\n\t\t_client_festival()')
        source = edit(source, "net_client_start", '\tsnap_camera()', '\tsnap_camera()\n\tSVVCoopActivities.client_started(info)')
        source = edit(source, "_kill", '\tif e.dead or e.has_meta("killed"):', '\tif SVVCoopActivities.intercept_kill(e):\n\t\treturn\n\tif e.dead or e.has_meta("killed"):')
    elif relative == "scripts/core/festival_run.gd":
        source = edit(source, "_rise", '\te.hp = e.max_hp', '\te.hp = e.max_hp\n\tSVVCoopActivities.scale_emperium(e)')
        source = edit(source, "_finish", '\t_send(["end", res])', '\tSVVCoopActivities.finish_festival(res)\n\t_send(["end", res])')
    elif relative == "scripts/core/mvp_raid.gd":
        source = edit(source, "_spawn_boss", '\tstate = "fight"', '\tSVVCoopActivities.boss_spawned(boss)\n\tstate = "fight"')
    elif relative == "scripts/ui/menus.gd":
        for name, code in (
            ("_festival_submit", '\tif SVVCoopActivities.is_current("festival") and world != null and world.net.mode != "":\n\t\tif is_instance_valid(place):\n\t\t\tplace.text = SVVCoopActivities.last_summary\n\t\treturn\n'),
            ("_festival_daily_row", '\tif SVVCoopActivities.is_current("festival"):\n\t\tcol.add_child(_fest_note("•", SVVCoopActivities.last_summary + " · Thưởng riêng, không dùng bảng hạng hoặc thưởng ngày của máy chủ gốc."))\n\t\treturn\n'),
            ("_festival_go", '\tif is_instance_valid(SVVCoopActivities):\n\t\tSVVCoopActivities.start_activity("festival", "baphomet", i)\n\t\treturn\n'),
            ("show_world_boss", '\tif is_instance_valid(SVVCoopActivities):\n\t\tSVVCoopActivities.open_boss_menu()\n\t\treturn\n'),
        ):
            a, _ = method(source, name)
            line_end = source.index("\n", a) + 1
            source = source[:line_end] + code + source[line_end:]
        a, b = method(source, "show_festival_result")
        result_body = source[a:b]
        anchor = "_svv_start_festival_offline(i)" if "_svv_start_festival_offline(i)" in result_body else "world.start_festival(i)"
        source = edit(source, "show_festival_result", anchor, "SVVCoopActivities.retry_festival(i)")
    else:
        raise ValueError("Unexpected script: " + relative)
    if relative in ["scripts/net/net_sync.gd", "scripts/core/main.gd"]:
        name = "_on_run_end" if relative == "scripts/net/net_sync.gd" else "_end_run"
        a, _ = method(source, name)
        line_end = source.index("\n", a) + 1
        source = source[:line_end] + '\tif SVVCoopActivities.finish_native_run(victory):\n\t\treturn\n' + source[line_end:]
    if relative == "scripts/net/net_sync.gd":
        a, _ = method(source, "_on_server_gone")
        line_end = source.index("\n", a) + 1
        source = source[:line_end] + '\tif SVVCoopActivities.host_gone():\n\t\treturn\n' + source[line_end:]
    return source


def apply(project: Path, include_menus: bool = True) -> dict:
    files = ["scripts/net/net_sync.gd", "scripts/core/main.gd", "scripts/core/festival_run.gd", "scripts/core/mvp_raid.gd", "scripts/ui/menus.gd"]
    if not include_menus:
        files.remove("scripts/ui/menus.gd")
    changed = {}
    for relative in files:
        path = project / relative
        changed[path] = transform(relative, path.read_text(encoding="utf-8"))
    # Validate every script before changing any of the project files.
    for path, source in changed.items():
        path.write_text(source, encoding="utf-8", newline="\n")
    return {"local_coop_activity_hooks": True, "official_world_boss_service": False, "runtime_verified": False}


def apply_menus(project: Path) -> None:
    """Reinstall menu-only hooks after the optional offline Festival transform.

    That transform replaces submit/daily bodies and intentionally removes the
    first pass of these two hooks. Other native hooks must not be applied twice.
    """
    path = project / "scripts/ui/menus.gd"
    source = path.read_text(encoding="utf-8")
    # The late Festival transform rewrites some of the methods but preserves
    # the boss and retry hooks. Strip this helper's own exact earlier hooks
    # before reinstalling the full reviewed set; never duplicate callbacks.
    for line in [
        # Earlier disposable prototypes installed only these two menu hooks.
        '\tif SVVCoopActivities.is_current("festival"):\n\t\tif is_instance_valid(place):\n\t\t\tplace.text = SVVCoopActivities.last_summary\n\t\treturn\n',
        '\tif SVVCoopActivities.is_current("festival"):\n\t\tcol.add_child(_fest_note("•", "Thưởng co-op riêng được ghi vào save từng người; không nhận thưởng ngày hoặc bảng hạng của máy chủ gốc."))\n\t\treturn\n',
        '\tif SVVCoopActivities.is_current("festival") and world != null and world.net.mode != "":\n\t\tif is_instance_valid(place):\n\t\t\tplace.text = SVVCoopActivities.last_summary\n\t\treturn\n',
        '\tif SVVCoopActivities.is_current("festival"):\n\t\tcol.add_child(_fest_note("•", SVVCoopActivities.last_summary + " · Thưởng riêng, không dùng bảng hạng hoặc thưởng ngày của máy chủ gốc."))\n\t\treturn\n',
        '\tif is_instance_valid(SVVCoopActivities):\n\t\tSVVCoopActivities.start_activity("festival", "baphomet", i)\n\t\treturn\n',
        '\tif is_instance_valid(SVVCoopActivities):\n\t\tSVVCoopActivities.open_boss_menu()\n\t\treturn\n',
    ]:
        source = source.replace(line, "")
    source = source.replace("SVVCoopActivities.retry_festival(i)", "world.start_festival(i)")
    path.write_text(transform("scripts/ui/menus.gd", source), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    print(apply(args.project))
