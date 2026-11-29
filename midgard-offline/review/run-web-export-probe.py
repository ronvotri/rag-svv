#!/usr/bin/env python3
"""Ephemeral Web export compatibility probe. No client distribution or deployment."""
from __future__ import annotations
import argparse
import importlib.util
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]

def load(path):
    spec = importlib.util.spec_from_file_location(path.stem.replace("-", "_"), path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

def runtime_fixture_result(output, returncode):
    summary = re.search(r'(?m)^Ran (\d+) tests? in ', output)
    count = int(summary.group(1)) if summary else 0
    return {'test_count': count, 'returncode': returncode,
            'passed': bool(returncode == 0 and count > 0 and
                           re.search(r'(?m)^OK\s*
    """Run skipped pre-provision Godot tests with the pinned engine, not player saves."""
    env = os.environ.copy()
    env["SVV_GODOT"] = str(Path(godot).resolve(strict=True))
    report["isolated_runtime_fixtures"] = {}
    for module in ("test_original_save_runtime.py", "test_offline_native_activities.py"):
        entry = {"scope": "authored isolated Godot fixtures", "passed": False}
        report["isolated_runtime_fixtures"][module] = entry
        result = subprocess.run(
            [sys.executable, "-m", "unittest", "discover", "-s", str(ROOT / "tests"),
             "-p", module, "-v"],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, encoding="utf-8", errors="replace", timeout=180)
        # Do not export raw fixture logs or save contents. An absent engine,
        # zero discovered tests, skipped test, or failed test must fail closed.
        entry.update(runtime_fixture_result(result.stdout, result.returncode))
        if not entry["passed"]:
            raise ValueError("Isolated Godot fixture QA failed: " + module)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--retain-pages", type=Path, help="Retain locally staged Pages files for explicitly authorized manual release; never uploads")
    parser.add_argument("--upstream-candidate", action="store_true", help="Build isolated 0.2.13 candidate from direct 0.2.11 plus one verified patch")
    args_cli = parser.parse_args()
    destination = args_cli.retain_pages.resolve() if args_cli.retain_pages is not None else None
    if destination is not None and (destination.exists() or ROOT / "work" not in destination.parents):
        parser.error("Retained Pages output must be new and inside midgard-offline/work")
    work = ROOT / "work"
    work.mkdir(exist_ok=True)
    report = {"scope": "ephemeral export compatibility only", "stage": "initial",
              "version": "0.2.11", "candidate_hash_matched": False,
              "export_passed": False, "browser_tested": False,
              "uploaded_client": False, "deployed": False}
    try:
        with tempfile.TemporaryDirectory(prefix="mvp-web-export-") as folder:
            private = Path(folder)
            pin = json.loads((ROOT / "review/upstream-0.2.11-pin.json").read_text(encoding="utf-8"))
            legacy = json.loads((ROOT / "config/official-client.json").read_text(encoding="utf-8"))
            config = json.loads((ROOT / "config/cloud-tools.json").read_text(encoding="utf-8"))
            preflight = load(ROOT / "tools/preflight-upstream-direct.py")
            candidate = preflight.candidate_config(legacy, pin, config["godot_version"])
            candidate_file = private / "candidate.json"
            candidate_file.write_text(json.dumps(candidate), encoding="utf-8")
            client = private / "MidgardSurvivors.pck"
            report["stage"] = "download_pinned_candidate"
            subprocess.run([sys.executable, str(ROOT / "tools/fetch-original-client.py"),
                            "--config", str(candidate_file), "--output", str(client)],
                           check=True, timeout=600)
            cloud = load(ROOT / "tools/cloud-build-original.py")
            if cloud.digest(client) != pin["pck_sha256"]:
                raise ValueError("Candidate checksum mismatch")
            report["candidate_hash_matched"] = True
            report["stage"] = "prepare_export_tools"
            exporter = load(ROOT / "review/build-local-mvp-web-preview.py")
            from argparse import Namespace
            args = Namespace(pck=client, output=private / "web", gdre=None, godot=None,
                             templates=None, fonts=None)
            exporter.provision_linux_tools(args)
            if args_cli.upstream_candidate:
                report["stage"] = "isolated_runtime_fixtures"
                require_runtime_fixtures(args.godot, report)
                report["stage"] = "prepare_upstream_candidate"
                base_recovered = private / "base-updater"
                subprocess.run([str(args.gdre), "--headless", "--recover=" + str(client),
                                "--output=" + str(base_recovered), "--include=res://scripts/autoload/updater.gdc"],
                               check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)
                client, metadata = load(ROOT / "tools/prepare-upstream-candidate.py").prepare_candidate(
                    args.godot, client, base_recovered, private / "publisher-candidate")
                report["upstream_candidate"] = metadata
                report["version"] = metadata["version"]
                args.pck = client
            report["stage"] = "build"
            # Keep recovered client and detailed logs inside the runner only.
            log_path = private / "build.log"
            command = [sys.executable, str(ROOT / "review/build-local-mvp-web-preview.py"),
                       "--pck", str(client), "--gdre", str(args.gdre),
                       "--godot", str(args.godot), "--templates", str(args.templates),
                       "--fonts", str(args.fonts), "--output", str(args.output),
                       "--authorized-local-client", "--town-visual-output", str(work / "friend-visual-review")]
            if args_cli.upstream_candidate:
                command.append("--upstream-candidate")
            with log_path.open("w", encoding="utf-8") as log:
                result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, timeout=2400)
            stages = []
            acceptance_markers = {"native_activity": [], "class_navigation": [], "controller_ui": []}
            error_count = 0
            with log_path.open(encoding="utf-8", errors="replace") as log:
                for line in log:
                    if line.strip() in ("LOCAL_MVP_WEB_STAGE recover", "LOCAL_MVP_WEB_STAGE prepare",
                                        "LOCAL_MVP_WEB_STAGE import", "LOCAL_MVP_WEB_STAGE export"):
                        stages.append(line.strip().split()[-1])
                    for key, prefix in (("native_activity", "NATIVE_ACTIVITY_GAMEPLAY_QA "),
                                        ("class_navigation", "CLASS_NAV_QA "),
                                        ("controller_ui", "CONTROLLER_UI_QA ")):
                        if line.startswith(prefix):
                            acceptance_markers[key].append(line.strip())
                    if "SCRIPT ERROR:" in line:
                        error_count += 1
            if args_cli.upstream_candidate:
                report["native_acceptance"] = {
                    key: {"passed": any(marker.endswith("COMPLETE errors=0") for marker in markers),
                          "marker_count": len(markers)}
                    for key, markers in acceptance_markers.items()
                }
                controller = acceptance_markers["controller_ui"]
                report["town_ui_acceptance_markers"] = [marker for marker in controller
                    if "town_" in marker or "friend_town_" in marker or "friend_sprites" in marker][:200]
            report["friend_visual_capture_completed"] = (work / "friend-visual-review/portrait-sprite-review.png").is_file() and (work / "friend-visual-review/prontera-npcs.png").is_file()
            visual_report = work / "friend-visual-review/friend-visual-report.json"
            if visual_report.is_file():
                report["friend_visual_review"] = json.loads(visual_report.read_text(encoding="utf-8"))
            report["build_stages"] = stages
            report["script_error_count"] = error_count
            report["build_returncode"] = result.returncode
            if result.returncode or error_count:
                private_log = log_path.read_text(encoding="utf-8", errors="replace")
                report["script_diagnostic_locations"] = preflight.diagnostic_locations(private_log)
                # Only fixed compiler categories and authored add-on paths.
                # Do not publish raw recovered script, arguments or error logs.
                diagnostics = []
                for match in re.finditer(
                    r"SCRIPT ERROR:\s*(Parse Error|Compile Error|Invalid call|Invalid assignment|Invalid access)[^\r\n]*[\r\n]+[^\r\n]*res://(addons/svv_offline/[A-Za-z0-9_./-]+\.gd):(\d+)",
                    private_log):
                    category, path, line = match.groups()
                    row = {"category": category, "path": path, "line": int(line)}
                    if ".." not in Path(path).parts and row not in diagnostics:
                        diagnostics.append(row)
                report["authored_script_diagnostics"] = diagnostics[:40]
            if result.returncode or error_count:
                raise ValueError("Web export failed")
            report["stage"] = "verify_export"
            files = {}
            for name in ("index.html", "index.js", "index.wasm", "index.pck"):
                path = args.output / name
                if not path.is_file() or path.stat().st_size == 0:
                    raise ValueError("Missing expected Web export file")
                files[name] = path.stat().st_size
            report["export_file_sizes"] = files
            # Exercise actual Cloudflare package locally (not a deployment).
            report["stage"] = "stage_pages"
            import shutil
            deploy = load(ROOT / "tools/prepare-original-web-deploy.py")
            version = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
            packaged = private / "pages"
            manifest = deploy.stage(args.output, packaged, version)
            public = packaged / "public"
            url = deploy.splash_url(deploy.startup_cover())
            game_html = (public / "game.html").read_text(encoding="utf-8")
            bootstrap_html = (public / "index.html").read_text(encoding="utf-8")
            tags = re.findall(r'<img\b[^>]*\bid\s*=\s*(["\'])status-splash\1[^>]*>', game_html, flags=re.I)
            if len(tags) != 1 or 'src="' + url + '"' not in game_html or 'src="' + url + '"' not in bootstrap_html:
                raise ValueError("Initial splash is not consistent across Pages entrypoints")
            if 'img.src="./ragnarok-loading.jpg"' in game_html:
                raise ValueError("Delayed splash swap survived")
            report["initial_splash_markup_verified"] = True
            report["pages_package_file_count"] = manifest["deployment_files"]
            report["pages_package_max_file_bytes"] = max(p.stat().st_size for p in public.rglob("*") if p.is_file())
            report["pages_package_split_assets"] = sorted(manifest["large_assets"])
            # Never remove a listed public file after generating its manifest.
            # The review marker now remains outside the public directory.
            deploy.verify_public_manifest(public, manifest)
            report["pages_manifest_verified"] = True
            report["pages_package_passed"] = True
            if destination is not None:
                # The manual workflow has an explicit rights confirmation;
                # this tool only retains local files. It never deploys.
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.move(str(packaged), str(destination))
                report["pages_retained_locally"] = True
            else:
                shutil.rmtree(packaged)
            report["export_passed"] = True
            report["stage"] = "complete"
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        report["error_type"] = type(error).__name__
    (work / "world-boss-web-export-probe.json").write_text(
        json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report))
    if not report["export_passed"]:
        raise SystemExit(1)

if __name__ == "__main__":
    main()
, output) and
                           not re.search(r'(?im)\bskipped\b', output))}


def require_runtime_fixtures(godot, report):
    """Run skipped pre-provision Godot tests with the pinned engine, not player saves."""
    env = os.environ.copy()
    env["SVV_GODOT"] = str(Path(godot).resolve(strict=True))
    report["isolated_runtime_fixtures"] = {}
    for module in ("test_original_save_runtime.py", "test_offline_native_activities.py"):
        entry = {"scope": "authored isolated Godot fixtures", "passed": False}
        report["isolated_runtime_fixtures"][module] = entry
        result = subprocess.run(
            [sys.executable, "-m", "unittest", "discover", "-s", str(ROOT / "tests"),
             "-p", module, "-v"],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, encoding="utf-8", errors="replace", timeout=180)
        # Do not export raw fixture logs or save contents. An absent engine,
        # zero discovered tests, skipped test, or failed test must fail closed.
        entry.update(runtime_fixture_result(result.stdout, result.returncode))
        if not entry["passed"]:
            raise ValueError("Isolated Godot fixture QA failed: " + module)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--retain-pages", type=Path, help="Retain locally staged Pages files for explicitly authorized manual release; never uploads")
    parser.add_argument("--upstream-candidate", action="store_true", help="Build isolated 0.2.13 candidate from direct 0.2.11 plus one verified patch")
    args_cli = parser.parse_args()
    destination = args_cli.retain_pages.resolve() if args_cli.retain_pages is not None else None
    if destination is not None and (destination.exists() or ROOT / "work" not in destination.parents):
        parser.error("Retained Pages output must be new and inside midgard-offline/work")
    work = ROOT / "work"
    work.mkdir(exist_ok=True)
    report = {"scope": "ephemeral export compatibility only", "stage": "initial",
              "version": "0.2.11", "candidate_hash_matched": False,
              "export_passed": False, "browser_tested": False,
              "uploaded_client": False, "deployed": False}
    try:
        with tempfile.TemporaryDirectory(prefix="mvp-web-export-") as folder:
            private = Path(folder)
            pin = json.loads((ROOT / "review/upstream-0.2.11-pin.json").read_text(encoding="utf-8"))
            legacy = json.loads((ROOT / "config/official-client.json").read_text(encoding="utf-8"))
            config = json.loads((ROOT / "config/cloud-tools.json").read_text(encoding="utf-8"))
            preflight = load(ROOT / "tools/preflight-upstream-direct.py")
            candidate = preflight.candidate_config(legacy, pin, config["godot_version"])
            candidate_file = private / "candidate.json"
            candidate_file.write_text(json.dumps(candidate), encoding="utf-8")
            client = private / "MidgardSurvivors.pck"
            report["stage"] = "download_pinned_candidate"
            subprocess.run([sys.executable, str(ROOT / "tools/fetch-original-client.py"),
                            "--config", str(candidate_file), "--output", str(client)],
                           check=True, timeout=600)
            cloud = load(ROOT / "tools/cloud-build-original.py")
            if cloud.digest(client) != pin["pck_sha256"]:
                raise ValueError("Candidate checksum mismatch")
            report["candidate_hash_matched"] = True
            report["stage"] = "prepare_export_tools"
            exporter = load(ROOT / "review/build-local-mvp-web-preview.py")
            from argparse import Namespace
            args = Namespace(pck=client, output=private / "web", gdre=None, godot=None,
                             templates=None, fonts=None)
            exporter.provision_linux_tools(args)
            if args_cli.upstream_candidate:
                report["stage"] = "isolated_runtime_fixtures"
                require_runtime_fixtures(args.godot, report)
                report["stage"] = "prepare_upstream_candidate"
                base_recovered = private / "base-updater"
                subprocess.run([str(args.gdre), "--headless", "--recover=" + str(client),
                                "--output=" + str(base_recovered), "--include=res://scripts/autoload/updater.gdc"],
                               check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)
                client, metadata = load(ROOT / "tools/prepare-upstream-candidate.py").prepare_candidate(
                    args.godot, client, base_recovered, private / "publisher-candidate")
                report["upstream_candidate"] = metadata
                report["version"] = metadata["version"]
                args.pck = client
            report["stage"] = "build"
            # Keep recovered client and detailed logs inside the runner only.
            log_path = private / "build.log"
            command = [sys.executable, str(ROOT / "review/build-local-mvp-web-preview.py"),
                       "--pck", str(client), "--gdre", str(args.gdre),
                       "--godot", str(args.godot), "--templates", str(args.templates),
                       "--fonts", str(args.fonts), "--output", str(args.output),
                       "--authorized-local-client", "--town-visual-output", str(work / "friend-visual-review")]
            if args_cli.upstream_candidate:
                command.append("--upstream-candidate")
            with log_path.open("w", encoding="utf-8") as log:
                result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, timeout=2400)
            stages = []
            acceptance_markers = {"native_activity": [], "class_navigation": [], "controller_ui": []}
            error_count = 0
            with log_path.open(encoding="utf-8", errors="replace") as log:
                for line in log:
                    if line.strip() in ("LOCAL_MVP_WEB_STAGE recover", "LOCAL_MVP_WEB_STAGE prepare",
                                        "LOCAL_MVP_WEB_STAGE import", "LOCAL_MVP_WEB_STAGE export"):
                        stages.append(line.strip().split()[-1])
                    for key, prefix in (("native_activity", "NATIVE_ACTIVITY_GAMEPLAY_QA "),
                                        ("class_navigation", "CLASS_NAV_QA "),
                                        ("controller_ui", "CONTROLLER_UI_QA ")):
                        if line.startswith(prefix):
                            acceptance_markers[key].append(line.strip())
                    if "SCRIPT ERROR:" in line:
                        error_count += 1
            if args_cli.upstream_candidate:
                report["native_acceptance"] = {
                    key: {"passed": any(marker.endswith("COMPLETE errors=0") for marker in markers),
                          "marker_count": len(markers)}
                    for key, markers in acceptance_markers.items()
                }
                controller = acceptance_markers["controller_ui"]
                report["town_ui_acceptance_markers"] = [marker for marker in controller
                    if "town_" in marker or "friend_town_" in marker or "friend_sprites" in marker][:200]
            report["friend_visual_capture_completed"] = (work / "friend-visual-review/portrait-sprite-review.png").is_file() and (work / "friend-visual-review/prontera-npcs.png").is_file()
            visual_report = work / "friend-visual-review/friend-visual-report.json"
            if visual_report.is_file():
                report["friend_visual_review"] = json.loads(visual_report.read_text(encoding="utf-8"))
            report["build_stages"] = stages
            report["script_error_count"] = error_count
            report["build_returncode"] = result.returncode
            if result.returncode or error_count:
                private_log = log_path.read_text(encoding="utf-8", errors="replace")
                report["script_diagnostic_locations"] = preflight.diagnostic_locations(private_log)
                # Only fixed compiler categories and authored add-on paths.
                # Do not publish raw recovered script, arguments or error logs.
                diagnostics = []
                for match in re.finditer(
                    r"SCRIPT ERROR:\s*(Parse Error|Compile Error|Invalid call|Invalid assignment|Invalid access)[^\r\n]*[\r\n]+[^\r\n]*res://(addons/svv_offline/[A-Za-z0-9_./-]+\.gd):(\d+)",
                    private_log):
                    category, path, line = match.groups()
                    row = {"category": category, "path": path, "line": int(line)}
                    if ".." not in Path(path).parts and row not in diagnostics:
                        diagnostics.append(row)
                report["authored_script_diagnostics"] = diagnostics[:40]
            if result.returncode or error_count:
                raise ValueError("Web export failed")
            report["stage"] = "verify_export"
            files = {}
            for name in ("index.html", "index.js", "index.wasm", "index.pck"):
                path = args.output / name
                if not path.is_file() or path.stat().st_size == 0:
                    raise ValueError("Missing expected Web export file")
                files[name] = path.stat().st_size
            report["export_file_sizes"] = files
            # Exercise actual Cloudflare package locally (not a deployment).
            report["stage"] = "stage_pages"
            import shutil
            deploy = load(ROOT / "tools/prepare-original-web-deploy.py")
            version = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
            packaged = private / "pages"
            manifest = deploy.stage(args.output, packaged, version)
            public = packaged / "public"
            url = deploy.splash_url(deploy.startup_cover())
            game_html = (public / "game.html").read_text(encoding="utf-8")
            bootstrap_html = (public / "index.html").read_text(encoding="utf-8")
            tags = re.findall(r'<img\b[^>]*\bid\s*=\s*(["\'])status-splash\1[^>]*>', game_html, flags=re.I)
            if len(tags) != 1 or 'src="' + url + '"' not in game_html or 'src="' + url + '"' not in bootstrap_html:
                raise ValueError("Initial splash is not consistent across Pages entrypoints")
            if 'img.src="./ragnarok-loading.jpg"' in game_html:
                raise ValueError("Delayed splash swap survived")
            report["initial_splash_markup_verified"] = True
            report["pages_package_file_count"] = manifest["deployment_files"]
            report["pages_package_max_file_bytes"] = max(p.stat().st_size for p in public.rglob("*") if p.is_file())
            report["pages_package_split_assets"] = sorted(manifest["large_assets"])
            # Never remove a listed public file after generating its manifest.
            # The review marker now remains outside the public directory.
            deploy.verify_public_manifest(public, manifest)
            report["pages_manifest_verified"] = True
            report["pages_package_passed"] = True
            if destination is not None:
                # The manual workflow has an explicit rights confirmation;
                # this tool only retains local files. It never deploys.
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.move(str(packaged), str(destination))
                report["pages_retained_locally"] = True
            else:
                shutil.rmtree(packaged)
            report["export_passed"] = True
            report["stage"] = "complete"
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        report["error_type"] = type(error).__name__
    (work / "world-boss-web-export-probe.json").write_text(
        json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report))
    if not report["export_passed"]:
        raise SystemExit(1)

if __name__ == "__main__":
    main()
