#!/usr/bin/env python3
"""Reproduce native timer/snapshot faults in small, isolated Godot fixtures.

Extracts the relevant original methods from an authorized private reference.
The disposable fixture source/logs stay under work/; no player save is read.
"""
from pathlib import Path
import argparse
import importlib.util
import json
import os
import re
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[1]


def load_patch():
    spec = importlib.util.spec_from_file_location("native_stability", ROOT / "tools/patch-native-stability.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def extract(source, name):
    head = re.search(r"(?m)^(?:static )?func " + re.escape(name) + r"\([^\n]*\)[^\n]*:\s*\n", source)
    if head is None:
        raise ValueError("Native method missing: " + name)
    lines = source[head.end():].splitlines(keepends=True)
    body = []
    for line in lines:
        if line.strip() and not line[0].isspace() and not line.startswith("#"):
            break
        body.append(line)
    return source[head.start():head.end()] + "".join(body)


def run(godot, folder, case, script):
    project = folder / case
    project.mkdir()
    (project / "project.godot").write_text('[application]\nconfig/name="SVV isolated stability fixture"\n', encoding="utf-8")
    (project / "probe.gd").write_text(script, encoding="utf-8")
    env = dict(os.environ)
    for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        path = project / key.lower()
        path.mkdir()
        env[key] = str(path)
    log = project / "runtime.log"
    with log.open("w", encoding="utf-8") as out:
        process = subprocess.run([str(godot), "--headless", "--path", str(project), "--script", "res://probe.gd"],
                                 env=env, stdout=out, stderr=subprocess.STDOUT, timeout=30)
    content = log.read_text(encoding="utf-8", errors="replace")
    return {"exit": process.returncode, "errors": content.count("ERROR:"),
            "freed_capture_errors": content.count("Lambda capture at index"),
            "missing_snapshot_errors": content.count('Couldn\'t open directory at path "user://save_snapshots"'),
            "completed": "STABILITY_FIXTURE_COMPLETE" in content, "log": str(log)}


def timer_script(block, free_nodes=True):
    # Accelerate only the disposable lifetime fixture's wall-clock wait.
    # The shipped patch retains the actual native three-second confirmation.
    body = "\n".join(line[4:] if line.startswith("\t\t\t\t") else line for line in block.splitlines())
    body = body.replace("get_tree().", "").replace("3.0, true, false, true", "0.03, true, false, true")
    return ('extends SceneTree\nfunc _initialize():\n\t_run.call_deferred()\n'
            'func _run():\n\tvar b := Button.new()\n\tvar lab := Label.new()\n'
            '\troot.add_child(b)\n\tb.add_child(lab)\n\tb.set_meta("sure", true)\n\tvar ink := Color.WHITE\n'
            + "\n".join("\t" + line for line in body.splitlines()) + '\n'
            + ('\tb.queue_free()\n' if free_nodes else '')
            + '\tawait create_timer(0.12).timeout\n'
            + ('' if free_nodes else '\tassert(not b.has_meta("sure"))\n\tassert(lab.text == "Prontera")\n')
            +
            '\tprint("STABILITY_FIXTURE_COMPLETE timer")\n\tquit()\n')


def snapshot_script(source):
    functions = "\n".join(extract(source, name) for name in ("_snapshots", "_snap_of", "_snap_time"))
    return ('extends SceneTree\nconst SNAP_DIR := "user://save_snapshots"\nvar _name := "profile_offline_test"\n'
            'func _initialize():\n\tvar absent := _snapshots(true)\n\tassert(absent.is_empty())\n'
            '\tDirAccess.make_dir_recursive_absolute(SNAP_DIR)\n'
            '\tfor name in ["profile_offline_test_100_1.json", "profile_offline_test_200_2.json", "profile_other_300_3.json"]:\n'
            '\t\tvar file := FileAccess.open(SNAP_DIR.path_join(name), FileAccess.WRITE)\n\t\tfile.store_string("fixture")\n\t\tfile.close()\n'
            '\tvar newest := _snapshots(true)\n\tvar oldest := _snapshots(false)\n'
            '\tassert(newest == ["profile_offline_test_200_2.json", "profile_offline_test_100_1.json"])\n'
            '\tassert(oldest == ["profile_offline_test_100_1.json", "profile_offline_test_200_2.json"])\n'
            '\tprint("STABILITY_FIXTURE_COMPLETE snapshots existing_directory_order_preserved")\n\tquit()\n' + functions)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=lambda p: Path(p).resolve(), required=True)
    parser.add_argument("--reference", type=lambda p: Path(p).resolve(), required=True)
    args = parser.parse_args()
    folder = ROOT / "work/wave43" / ("native-stability-" + uuid.uuid4().hex[:12])
    folder.mkdir(parents=True)
    patch = load_patch()
    menus = (args.reference / "scripts/ui/menus.gd").read_text(encoding="utf-8")
    save = (args.reference / "scripts/autoload/save.gd").read_text(encoding="utf-8")
    if patch.RAIL_TIMER not in menus:
        raise ValueError("Expected the unpatched native timer reference")
    results = {
        "timer_before": run(args.godot, folder, "timer-before", timer_script(patch.RAIL_TIMER)),
        "timer_after": run(args.godot, folder, "timer-after", timer_script(patch.WEAK_RAIL_TIMER)),
        "live_timer_before": run(args.godot, folder, "live-timer-before", timer_script(patch.RAIL_TIMER, False)),
        "live_timer_after": run(args.godot, folder, "live-timer-after", timer_script(patch.WEAK_RAIL_TIMER, False)),
        "snapshots_before": run(args.godot, folder, "snapshots-before", snapshot_script(save)),
        "snapshots_after": run(args.godot, folder, "snapshots-after", snapshot_script(patch.snapshots(save))),
    }
    passed = (all(row["exit"] == 0 and row["completed"] for row in results.values())
              and results["timer_before"]["freed_capture_errors"] == 2
              and results["snapshots_before"]["missing_snapshot_errors"] == 1
              and all(results[name]["errors"] == 0 for name in ("timer_after", "snapshots_after", "live_timer_before", "live_timer_after")))
    report = {"passed": passed, "scope": "isolated native methods, not full gameplay acceptance", "cases": results}
    (folder / "report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report))
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
