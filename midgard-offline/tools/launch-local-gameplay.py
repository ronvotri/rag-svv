#!/usr/bin/env python3
"""Run a retained native project with a fresh profile and local logs only."""
from pathlib import Path
import argparse
import json
import os
import shutil
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--import-only", action="store_true")
    parser.add_argument("--scene")
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--extra", nargs=argparse.REMAINDER, default=[])
    parser.add_argument("--template-build", action="store_true")
    parser.add_argument("--observe", action="store_true")
    parser.add_argument("--playtest", choices=("festival", "world_boss"))
    parser.add_argument("--boss", default="baphomet")
    parser.add_argument("--hero", default="swordsman")
    parser.add_argument("--idle", action="store_true")
    parser.add_argument("--timeout", type=int, default=0)
    args = parser.parse_args()
    project = args.project.resolve(strict=True)
    if not project.is_relative_to(ROOT / "work"):
        raise ValueError("Expected a private project under work/")
    if args.template_build:
        shutil.copyfile(ROOT / "review/quick-activity-template-build.gd", project / "svv_quick_template_build.gd")
        (project / "svv_quick_template_build.tscn").write_text(
            '[gd_scene load_steps=2 format=3]\n'
            '[ext_resource type="Script" path="res://svv_quick_template_build.gd" id="1"]\n'
            '[node name="TemplateBuild" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
        args.scene = "res://svv_quick_template_build.tscn"
        args.headless = True
        args.extra.append("--quick-template-build")
    if args.playtest:
        shutil.copyfile(ROOT / "review/local-activity-playtest.gd", project / "svv_local_playtest.gd")
        (project / "svv_local_playtest.tscn").write_text(
            '[gd_scene load_steps=2 format=3]\n'
            '[ext_resource type="Script" path="res://svv_local_playtest.gd" id="1"]\n'
            '[node name="LocalPlaytest" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
        args.scene = "res://svv_local_playtest.tscn"
        args.extra += ["--case=" + args.playtest, "--boss=" + args.boss, "--class=" + args.hero]
        if args.idle:
            args.extra.append("--idle")
    if args.observe:
        shutil.copyfile(ROOT / "review/gameplay-observer.gd", project / "svv_gameplay_observer.gd")
        config = project / "project.godot"
        text = config.read_text(encoding="utf-8")
        registration = 'SVVGameplayObserver="*res://svv_gameplay_observer.gd"'
        if registration not in text:
            config.write_text(text.replace("[autoload]", "[autoload]\n" + registration, 1), encoding="utf-8")
    session = ROOT / "work/wave43/sessions" / uuid.uuid4().hex[:12]
    session.mkdir(parents=True)
    env = dict(os.environ, SVV_WORLD_BOSS_QA_SANDBOX="1", PYTHONIOENCODING="utf-8")
    for variable in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        directory = session / variable.lower()
        directory.mkdir()
        env[variable] = str(directory)
    cmd = [str(args.godot.resolve()), "--path", str(project)]
    if args.headless:
        cmd.append("--headless")
    if args.import_only:
        cmd += ["--headless", "--editor", "--import", "--quit"]
    else:
        cmd += ["--resolution", "1280x900"]
        if args.scene:
            cmd.append(args.scene)
        cmd += ["--", "--offline-test", "--no-native", "--offline-native-destinations",
                "--offline-mvp-menu-preview", "--offline-mvp-wallet-preview"]
        cmd += args.extra
    env["SVV_PLAYTEST_OUTPUT"] = str(session)
    (session / "session.json").write_text(json.dumps({"project": str(project),
        "commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "isolated_profile": True, "import_only": args.import_only}, indent=2), encoding="utf-8")
    print("LOCAL_GAMEPLAY_SESSION " + str(session), flush=True)
    with (session / "runtime.log").open("w", encoding="utf-8") as log:
        result = subprocess.run(cmd, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=args.timeout or None)
    print("LOCAL_GAMEPLAY_EXIT", result.returncode, flush=True)
    return result.returncode


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main())
