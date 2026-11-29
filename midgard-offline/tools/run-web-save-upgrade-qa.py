#!/usr/bin/env python3
"""Real native encrypted Save .11 -> .13 probe in a new isolated user directory.

This does not emulate browser IndexedDB, Cloudflare origin or service workers.
No recovered source or private encryption key is copied into the QA report.
"""
from __future__ import annotations

import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[1]
REPOSITORY = ROOT.parent


def git_text(revision: str, path: str) -> str:
    return subprocess.check_output(["git", "show", f"{revision}:{path}"], cwd=REPOSITORY, encoding="utf-8")


def namespace_contract(revision: str) -> dict:
    source = git_text(revision, "midgard-offline/review/build-local-mvp-web-preview.py")
    module = ast.parse(source)
    preview = next(ast.literal_eval(n.value) for n in module.body if isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "PREVIEW" for t in n.targets))

    def evaluate(node):
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            return node.value
        if isinstance(node, ast.Name) and node.id == "PREVIEW":
            return preview
        if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
            return evaluate(node.left) + evaluate(node.right)
        raise ValueError("Unexpected expression in save profile guard")

    function = next(n for n in module.body if isinstance(n, ast.FunctionDef) and n.name == "configure_preview")
    result = {"web_preview_feature_guard": preview}
    for node in ast.walk(function):
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) and node.func.attr == "set_setting" and len(node.args) == 4:
            key = ast.literal_eval(node.args[2])
            if key in ("config/custom_user_dir_name", "config/name"):
                result[key] = evaluate(node.args[3])
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id == "replace_exact" and len(node.args) >= 3:
            try:
                old, new = evaluate(node.args[1]), evaluate(node.args[2])
            except ValueError:
                continue
            if old.startswith('"profile_offline_test" if '):
                result["old_profile_guard"] = old
                result["web_profile_guard"] = new
    prepare = git_text(revision, "midgard-offline/tools/prepare-original-offline.py")
    result["offline_profile_paths"] = [line.strip().rstrip(",") for line in prepare.splitlines() if re.search(r"^\s*'[A-Z_]*PATH = \"user://%s\.", line)]
    if not all(key in result for key in ("config/custom_user_dir_name", "config/name", "old_profile_guard", "web_profile_guard")) or len(result["offline_profile_paths"]) != 3:
        raise ValueError("Missing namespace/profile identity contract")
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--old-project", type=Path, default=ROOT / "work/wave35/prepared-0211")
    parser.add_argument("--new-project", type=Path, default=ROOT / "work/wave35/prepared-0213")
    parser.add_argument("--godot", type=Path, default=ROOT / "work/wave35/isolated-godot-0213/Godot_v4.7.2-stable_win64.exe")
    parser.add_argument("--old-revision", default="653d950")
    parser.add_argument("--new-revision", default="2878e65676bc408b6826c62f9ae66607c86e749b")
    args = parser.parse_args()
    # Normal mkdir creates accessible workspace ACLs; do not use mkdtemp here.
    sandbox = ROOT / "work" / ("save-upgrade-0211-0213-" + uuid.uuid4().hex)
    sandbox.mkdir(parents=True, exist_ok=False)
    appdata = sandbox / "appdata"
    appdata.mkdir()
    report = {"schema": 1, "sandbox": str(sandbox), "old_revision": args.old_revision, "new_revision": args.new_revision, "browser_indexeddb_tested": False, "production_profile_touched": False}
    report_path = sandbox / "report.json"
    try:
        projects = [args.old_project.resolve(strict=True), args.new_project.resolve(strict=True)]
        for project in projects:
            if "work" not in project.parts or not (project / "project.godot").is_file():
                raise ValueError("Expected a prepared private project under work/")
        # Compare the private string in memory only. Never serialize the value or
        # a digest which could assist guessing a low-entropy original key.
        keys = []
        for project in projects:
            private_source = (project / "scripts/autoload/save.gd").read_text(encoding="utf-8")
            match = re.search(r'^const SAVE_KEY\s*:\s*=\s*("[^"\n]*")', private_source, re.MULTILINE)
            if match is None:
                raise ValueError("Native encrypted Save key declaration missing")
            keys.append(json.loads(match.group(1)))
        report["native_encryption_key_equal"] = keys[0] == keys[1]
        del keys
        if not report["native_encryption_key_equal"]:
            raise ValueError("Cross-version native Save encryption identity changed")
        old_contract, new_contract = namespace_contract(args.old_revision), namespace_contract(args.new_revision)
        report["web_namespace_identity_equal"] = old_contract == new_contract
        report["web_namespace_contract"] = new_contract
        if not report["web_namespace_identity_equal"]:
            raise ValueError("Web namespace or profile identity changed")
        prepared_namespaces = []
        for project in projects:
            setting = re.search(r'^config/custom_user_dir_name="([^"\n]+)"', (project / "project.godot").read_text(encoding="utf-8"), re.MULTILINE)
            if setting is None or Path(setting.group(1)).is_absolute() or ".." in Path(setting.group(1)).parts:
                raise ValueError("Unsafe or absent prepared namespace")
            prepared_namespaces.append(setting.group(1))
        if prepared_namespaces[0] != prepared_namespaces[1]:
            raise ValueError("Prepared project Save namespace differs")
        report["profile_existed_before_launch"] = (appdata / prepared_namespaces[0] / "profile_offline_test.json").exists()
        (appdata / prepared_namespaces[0] / "save_snapshots").mkdir(parents=True)
        env = os.environ.copy()
        env.update({"APPDATA": str(appdata), "XDG_DATA_HOME": str(appdata), "SVV_SAVE_UPGRADE_QA_ROOT": str(sandbox)})
        stages = []
        scene_name = "svv_save_upgrade_qa_" + uuid.uuid4().hex + ".gd"
        probe = ROOT / "review/web-save-upgrade-0211-0213-qa.gd"
        expected = sandbox / "expected.json"
        for stage, project in zip(("write", "read"), projects):
            installed = project / scene_name
            scene = installed.with_suffix(".tscn")
            if installed.exists() or scene.exists():
                raise ValueError("Refusing to overwrite a QA script")
            shutil.copyfile(probe, installed)
            scene.write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://' + scene_name + '" id="1"]\n[node name="SaveUpgradeQA" type="Node"]\nscript=ExtResource("1")\n', encoding="utf-8")
            stage_report = sandbox / (stage + ".json")
            try:
                run = subprocess.run([str(args.godot.resolve(strict=True)), "--headless", "--path", str(project), "res://" + scene.name, "--", "--offline-test", "--no-native", "--save-upgrade-stage=" + stage, "--save-upgrade-expected=" + str(expected), "--save-upgrade-report=" + str(stage_report)], env=env, capture_output=True, encoding="utf-8", errors="replace", timeout=90)
            finally:
                # Delete only the exact authored script created by this runner.
                installed.unlink(missing_ok=True)
                scene.unlink(missing_ok=True)
            log = run.stdout + run.stderr
            (sandbox / (stage + ".log")).write_text(log, encoding="utf-8")
            if run.returncode != 0 or re.search(r"SCRIPT ERROR|Parse Error|Failed to load script", log) or not stage_report.is_file():
                raise RuntimeError(f"Native Save {stage} stage failed; see {sandbox / (stage + '.log')}")
            details = json.loads(stage_report.read_text(encoding="utf-8"))
            if not details.get("ok"):
                raise RuntimeError(f"Native Save {stage} acceptance failed")
            stages.append(details)
        report["stages"] = stages
        report["same_profile_path"] = stages[0]["profile_path"] == stages[1]["profile_path"]
        report["same_actual_namespace"] = stages[0]["namespace"] == stages[1]["namespace"]
        report["retained_fixture_equal"] = stages[0]["fixture"] == stages[1]["fixture"]
        fixture_bytes = json.dumps(stages[0]["fixture"], sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
        report["fixture_sha256"] = hashlib.sha256(fixture_bytes).hexdigest()
        report["ok"] = all(report[key] for key in ("same_profile_path", "same_actual_namespace", "retained_fixture_equal"))
    except (ValueError, RuntimeError, OSError, subprocess.SubprocessError, StopIteration) as error:
        report["ok"] = False
        report["error"] = str(error)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({"ok": report.get("ok", False), "report": str(report_path), "error": report.get("error")}))
    return 0 if report.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main())
