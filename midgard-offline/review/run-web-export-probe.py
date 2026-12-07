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
                           re.search(r'(?m)^OK\s*$', output) and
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
    scope=parser.add_mutually_exclusive_group()
    scope.add_argument("--wave46-playtest", action="store_true", help="Isolated 0.2.13 friendship candidate, no deployment")
    scope.add_argument("--wave46-release", action="store_true", help="Same-namespace Web release package, native migration gate, no deployment")
    args_cli = parser.parse_args()
    if (args_cli.wave46_playtest or args_cli.wave46_release) and not args_cli.upstream_candidate:
        parser.error("Wave46 requires --upstream-candidate")
    destination = args_cli.retain_pages.resolve() if args_cli.retain_pages is not None else None
    if destination is not None and (destination.exists() or ROOT / "work" not in destination.parents):
        parser.error("Retained Pages output must be new and inside midgard-offline/work")
    work = ROOT / "work"
    work.mkdir(exist_ok=True)
    report = {"scope": "ephemeral export compatibility only", "stage": "initial",
              "version": "0.2.11", "candidate_hash_matched": False,
              "export_passed": False, "browser_tested": False,
              "uploaded_client": False, "deployed": False, "wave46_playtest": args_cli.wave46_playtest, "wave46_release":args_cli.wave46_release, "wave46_export_project_passed": False, "wave46_release_migration_passed":False}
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
            cloud = load(ROOT / "tools/cloud-build-original.py")
            cached = os.environ.get("SVV_PINNED_PCK") if args_cli.upstream_candidate else None
            if cached:
                client = Path(cached).resolve(strict=True)
                merged_pin = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"]
                if client.stat().st_size != merged_pin["size"] or cloud.digest(client) != merged_pin["sha256"]:
                    raise ValueError("Private draft input checksum mismatch")
            else:
                subprocess.run([sys.executable, str(ROOT / "tools/fetch-original-client.py"),
                                "--config", str(candidate_file), "--output", str(client)],
                               check=True, timeout=600)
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
                if cached:
                    metadata = {"version":"0.2.13", "source":"authenticated hash-pinned draft input", "merged_pck_sha256":merged_pin["sha256"]}
                else:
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
            if args_cli.wave46_playtest:
                command.append("--wave46-playtest")
            if args_cli.wave46_release:
                command.append("--wave46-release")
            with log_path.open("w", encoding="utf-8") as log:
                result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, timeout=3300 if (args_cli.wave46_playtest or args_cli.wave46_release) else 2400)
            stages = []
            acceptance_markers = {"native_activity": [], "class_navigation": [], "controller_ui": []}
            coop_markers = []
            error_count = 0
            prepare_steps = []
            branch_fixture_removed = False
            with log_path.open(encoding="utf-8", errors="replace") as log:
                for line in log:
                    if line.startswith('COOP_RUNTIME_QA ') and not line.startswith(('COOP_RUNTIME_QA STATUS ', 'COOP_RUNTIME_QA STATE ')):
                        coop_markers.append(line.strip()[:240])
                    if line.strip() in ("LOCAL_MVP_WEB_STAGE recover", "LOCAL_MVP_WEB_STAGE prepare",
                                        "LOCAL_MVP_WEB_STAGE import", "LOCAL_MVP_WEB_STAGE export"):
                        stages.append(line.strip().split()[-1])
                    if line.strip() in ("LOCAL_MVP_PREPARE_STEP offline_prepare", "LOCAL_MVP_PREPARE_STEP addon_install",
                                        "LOCAL_MVP_PREPARE_STEP native_activities", "LOCAL_MVP_PREPARE_STEP assets",
                                        "LOCAL_MVP_PREPARE_STEP localization", "LOCAL_MVP_PREPARE_STEP preview_config",
                                        "LOCAL_MVP_PREPARE_STEP export_presets"):
                        prepare_steps.append(line.strip().split()[-1])
                    if line.strip() == "W46_WEB_PLAYTEST_ACCEPTED isolated_save=true friend_probes_removed=true":
                        report["wave46_export_project_passed"] = True
                    if line.strip() == "W46_WEB_RELEASE_MIGRATION_ACCEPTED existing_namespace=true native_encrypted_save=true legacy_run_resume=true":
                        report["wave46_release_migration_passed"] = True
                    if line.startswith(("W45_NATIVE_QA PASS w47_", "W45_NATIVE_QA FAIL w47_")) and len(line)<240:
                        report.setdefault("wave47_identity_ui_markers",[]).append(line.strip())
                    if line.startswith("W46_LEGACY_SAVE_QA ") and len(line)<240:
                        report.setdefault("wave46_legacy_save_markers",[]).append(line.strip())
                    if line.strip() == "SVV_NATIVE_BRANCH_FIXTURE_REMOVED":
                        branch_fixture_removed = True
                    if line.startswith("SVV_RAID_STATS_CONTRACT "):
                        try:
                            contract = json.loads(line.split(" ", 1)[1])
                            if isinstance(contract, dict):
                                report["raid_stats_contract"] = {
                                    "method_count": contract.get("method_count"),
                                    "return_type": contract.get("return_type"),
                                    "static": contract.get("static"),
                                    "guard_installed": contract.get("guard_installed"),
                                    "reason": contract.get("reason"),
                                    "runtime_verified": False,
                                }
                        except (ValueError, TypeError):
                            report["raid_stats_contract"] = {"report_invalid": True}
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
                report["quick_party_acceptance_markers"] = [marker for marker in acceptance_markers["native_activity"]
                    if marker.startswith(("NATIVE_ACTIVITY_GAMEPLAY_QA PASS quick_", "NATIVE_ACTIVITY_GAMEPLAY_QA FAIL quick_"))][:40]
                report["raid_phase_acceptance_markers"] = [marker for marker in acceptance_markers["native_activity"]
                    if marker.startswith(("NATIVE_ACTIVITY_GAMEPLAY_QA PASS raid_", "NATIVE_ACTIVITY_GAMEPLAY_QA FAIL raid_", "NATIVE_ACTIVITY_GAMEPLAY_QA RAID_ROSTER ", "NATIVE_ACTIVITY_GAMEPLAY_QA RAID_BALANCE ", "NATIVE_ACTIVITY_GAMEPLAY_QA RAID_OPENING ", "NATIVE_ACTIVITY_GAMEPLAY_QA RAID_PROGRESS ", "NATIVE_ACTIVITY_GAMEPLAY_QA RAID_TERMINAL "))][:40]
                report["native_branch_pickup_acceptance"] = {
                    "markers": [marker for marker in acceptance_markers["native_activity"]
                                if marker.startswith(("NATIVE_ACTIVITY_GAMEPLAY_QA PASS branch_native_", "NATIVE_ACTIVITY_GAMEPLAY_QA FAIL branch_native_", "NATIVE_ACTIVITY_GAMEPLAY_QA BRANCH_NATIVE_RESULT "))][:30],
                    "fixture_removed": branch_fixture_removed,
                    "passed": branch_fixture_removed and
                    "NATIVE_ACTIVITY_GAMEPLAY_QA PASS branch_native_pickup_survives_reload" in acceptance_markers["native_activity"] and
                    not any(marker.startswith("NATIVE_ACTIVITY_GAMEPLAY_QA FAIL branch_native_") for marker in acceptance_markers["native_activity"])}
                controller = acceptance_markers["controller_ui"]
                report["wave40_ui_acceptance_markers"] = [marker for marker in controller
                    if any(key in marker for key in ("boss_cards_", "controller_opens_six_boss_cards", "controller_selects_osiris_card", "offline_boss_confirm_", "coop_offline_activity_choices_", "reported_copy_", "discord_high_contrast_surface"))][:60]
                report["town_ui_acceptance_markers"] = [marker for marker in controller
                    if "town_" in marker or "friend_town_" in marker or "friend_sprites" in marker][:200]
            report["friend_visual_capture_completed"] = (work / "friend-visual-review/portrait-sprite-review.png").is_file() and (work / "friend-visual-review/prontera-npcs.png").is_file()
            report['coop_acceptance_markers'] = coop_markers[-140:]
            visual_report = work / "friend-visual-review/friend-visual-report.json"
            if visual_report.is_file():
                report["friend_visual_review"] = json.loads(visual_report.read_text(encoding="utf-8"))
            report["build_stages"] = stages
            report["prepare_steps"] = prepare_steps
            report["script_error_count"] = error_count
            report["build_returncode"] = result.returncode
            if result.returncode or error_count:
                private_log = log_path.read_text(encoding="utf-8", errors="replace")
                report["script_diagnostic_locations"] = preflight.diagnostic_locations(private_log)
                # Preserve authored Python traceback locations, not private
                # native code, raw exception text, local paths or credentials.
                frames = []
                for match in re.finditer(r'File "[^"\r\n]*[/\\]midgard-offline[/\\]((?:tools|review)[/\\][A-Za-z0-9_.-]+\.py)", line (\d+), in ([A-Za-z_][A-Za-z_0-9]*|<module>)', private_log):
                    path, number, method = match.groups()
                    row = {"path": path.replace("\\", "/"), "line": int(number), "method": method}
                    if row not in frames:
                        frames.append(row)
                report["authored_python_failure_frames"] = frames[-12:]
                allowed_reasons = (
                    "Native Save.add_stat void contract drift",
                    "Native Save.add_stat returns a value",
                    "Partial raid stats guard",
                    "Native Enemy.hurt HP subtraction drift",
                    "Partial local raid phase damage gate",
                    "Candidate native gameplay/save acceptance failed; refusing export",
                    "Candidate controller/modal/toolbar acceptance failed; refusing export",
                    "Native quick-entry template generation failed; refusing export",
                    "Wave46 export-project import failed",
                    "Wave46 export-project integration smoke failed",
                    "Shared native death observer differs",
                    "Wave46 friend QA scenes survived cleanup",
                )
                report["known_failure_reasons"] = [reason for reason in allowed_reasons
                                                   if "ValueError: " + reason in private_log]
                # Only fixed compiler categories and authored add-on paths.
                # Do not publish raw recovered script, arguments or error logs.
                diagnostics = []
                # Godot can print "at: GDScript::reload" or "at: function"
                # on a separate line, and sometimes omits the res:// prefix.
                # Retain only allowlisted categories, authored paths and line
                # numbers. Never expose the diagnostic's original message.
                for match in re.finditer(
                    r"SCRIPT ERROR:\s*(Parse Error|Compile Error|Invalid call|Invalid assignment|Invalid access|Invalid type|Trying to assign|Cannot assign|Cannot convert|Type mismatch|Assertion failed)[^\r\n]*(?:\r?\n[^\r\n]*){0,2}?\r?\n[^\r\n]*(?:res://)?(addons/svv_offline/[A-Za-z0-9_./-]+\.gd):(\d+)",
                    private_log):
                    category, path, line = match.groups()
                    row = {"category": category, "path": path, "line": int(line)}
                    if ".." not in Path(path).parts and row not in diagnostics:
                        diagnostics.append(row)
                report["authored_script_diagnostics"] = diagnostics[:40]
            if result.returncode or error_count:
                raise ValueError("Web export failed")
            if args_cli.upstream_candidate and not report["native_branch_pickup_acceptance"]["passed"]:
                raise ValueError("Native branch pickup/reload acceptance missing")
            if (args_cli.wave46_playtest or args_cli.wave46_release) and not report["wave46_export_project_passed"]:
                raise ValueError("Wave46 export-project acceptance missing")
            if (args_cli.wave46_playtest or args_cli.wave46_release):
                expected_w47 = {"W45_NATIVE_QA PASS "+key for key in ("w47_recruited_identity_acolyte","w47_recruited_identity_swordsman","w47_recruited_identity_archer","w47_recruited_party_identity","w47_square_portrait_1280","w47_readable_back_1280","w47_square_portrait_844","w47_readable_back_844","w47_square_portrait_390","w47_readable_back_390","w47_web_heart_icons","w47_no_donation_in_town")}
                observed_w47 = set(report.get("wave47_identity_ui_markers",[]))
                report["wave47_identity_ui_passed"] = expected_w47.issubset(observed_w47) and not any(" FAIL " in row for row in observed_w47)
                if not report["wave47_identity_ui_passed"]:
                    raise ValueError("Wave47 native identity and responsive journal acceptance missing")
            if args_cli.wave46_release and not report["wave46_release_migration_passed"]:
                raise ValueError("Wave46 same-namespace migration acceptance missing")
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
