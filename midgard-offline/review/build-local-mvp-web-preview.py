#!/usr/bin/env python3
"""Local-only Web MVP preview from an authorized, user-supplied 0.2.11 PCK.

No client network fetch, CI upload, deployment or production pin changes.
Accepts local tools or --auto-tools on Linux (hash-checked official tools/fonts).
The result is experimental: actual browser and repeat-hunt QA still required.
"""
from __future__ import annotations
import argparse
import importlib.util
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "tools"
PREVIEW = '(OS.has_feature("web") and OS.has_feature("svv_mvp_preview") and bool(ProjectSettings.get_setting("application/config/svv_local_mvp_preview", false)))'


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), TOOLS / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def replace_exact(source, old, new, count=1):
    if source.count(old) != count:
        raise ValueError("Preview patch anchor mismatch: " + old[:80])
    return source.replace(old, new)


def patch_file(path, transform):
    old = path.read_text(encoding="utf-8")
    path.write_text(transform(old), encoding="utf-8", newline="\n")


def configure_preview(project, native_destinations=False):
    # Only the disposable project is changed. The normal branch and build
    # configuration retain their existing CLI/environment guards.
    preparer = load("prepare-original-offline")
    config = project / "project.godot"
    settings = config.read_text(encoding="utf-8")
    settings = preparer.set_setting(settings, "application", "config/svv_local_mvp_preview", "true")
    settings = preparer.set_setting(settings, "application", "config/custom_user_dir_name", '"VotriValley/MidgardSVVMVPPreview"')
    settings = preparer.set_setting(settings, "application", "config/name", '"Ragnarok: MVP Preview"')
    config.write_text(settings, encoding="utf-8", newline="\n")
    patch_file(project / "scripts/autoload/save.gd", lambda s: replace_exact(
        s, '"profile_offline_test" if "--offline-test" in OS.get_cmdline_user_args() else "profile_offline"',
        '"profile_offline_test" if ("--offline-test" in OS.get_cmdline_user_args() or ' + PREVIEW + ') else "profile_offline"'))
    addon = project / "addons/svv_offline"
    patch_file(addon / "offline_mvp_encounter.gd", lambda s: replace_exact(
        s, 'not OS.get_cmdline_user_args().has("--offline-test")',
        '(not OS.get_cmdline_user_args().has("--offline-test") and not ' + PREVIEW + ')'))

    def event_gate(s):
        cli = 'OS.get_cmdline_user_args().has("--offline-test") and OS.get_cmdline_user_args().has("--offline-mvp-menu-preview")'
        s = replace_exact(s, cli, '((' + cli + ') or ' + PREVIEW + ')')
        s = replace_exact(s, 'OS.get_environment("SVV_WORLD_BOSS_QA_SANDBOX") != "1"',
                          '(OS.get_environment("SVV_WORLD_BOSS_QA_SANDBOX") != "1" and not ' + PREVIEW + ')', 2)
        s = replace_exact(s, 'OS.get_cmdline_user_args().has("--offline-mvp-wallet-preview")',
                          '(OS.get_cmdline_user_args().has("--offline-mvp-wallet-preview") or ' + PREVIEW + ')')
        if native_destinations:
            original = 'Save._name == "profile_offline_test" and "--offline-test" in OS.get_cmdline_user_args() and "--offline-native-destinations" in OS.get_cmdline_user_args()'
            s = replace_exact(s, original, '((' + original + ') or ' + PREVIEW + ')')
        return s
    patch_file(addon / "offline_events.gd", event_gate)

    def credit_gate(s):
        cli = 'not args.has("--offline-test") or not args.has("--offline-mvp-menu-preview") or not args.has("--offline-mvp-wallet-preview") or OS.get_environment("SVV_WORLD_BOSS_QA_SANDBOX") != "1"'
        return replace_exact(s, cli, '((' + cli + ') and not ' + PREVIEW + ')', 2)
    patch_file(addon / "offline_mvp_credit_qa.gd", credit_gate)
    # The actual native death observer is required; disappearing nodes alone
    # never count as a kill. This patch stays in the local preview copy.
    enemy = project / "scripts/core/enemy.gd"
    hooked = load("run-world-boss-map-qa").instrument_native_death(enemy.read_text(encoding="utf-8"))
    if hooked is None:
        raise ValueError("Native death observer anchor changed")
    enemy.write_text(hooked, encoding="utf-8", newline="\n")


def run(args, timeout=900):
    subprocess.run([str(x) for x in args], check=True, timeout=timeout)


def candidate_pin(version):
    reviewed = (load("prepare-w49-publisher").PIN if version == "0.3.6.1" else
                json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text(encoding="utf-8"))["observed_merged_pck"])
    return {"pck_size": reviewed["size"], "pck_sha256": reviewed["sha256"]}


def build(args):
    cloud = load("cloud-build-original")
    pin = json.loads((ROOT / "review/upstream-0.2.11-pin.json").read_text(encoding="utf-8"))
    candidate = bool(getattr(args, "upstream_candidate", False))
    publisher_version = getattr(args, "publisher_version", "0.2.13")
    friend_release = bool(getattr(args, "wave46_release", False))
    isolated_playtest = bool(getattr(args, "wave46_playtest", False))
    if friend_release and isolated_playtest:
        raise ValueError("Select exactly one W46 export scope")
    friend_playtest = friend_release or isolated_playtest
    if friend_playtest and not candidate:
        raise ValueError("Wave46 requires a reviewed publisher candidate")
    if candidate:
        pin = candidate_pin(publisher_version)
    config = json.loads((ROOT / "config/cloud-tools.json").read_text(encoding="utf-8"))
    if args.pck.stat().st_size != pin["pck_size"] or cloud.digest(args.pck) != pin["pck_sha256"]:
        raise ValueError("Local PCK differs from the explicitly selected reviewed bytes")
    for name, spec in config["fonts"].items():
        if cloud.digest(args.fonts / name) != spec["sha256"]:
            raise ValueError("Font checksum mismatch: " + name)
    if args.output.exists() or args.output == ROOT.parent or ROOT.parent in args.output.parents:
        raise ValueError("Choose a new output directory outside the repository")
    version = subprocess.check_output([str(args.godot), "--version"], text=True, timeout=30).strip()
    if not version.startswith(config["godot_version"] + "."):
        raise ValueError("Godot version mismatch")
    # The installer intentionally requires work/ for private preparation.
    work_root = ROOT / "work"
    work_root.mkdir(exist_ok=True)
    print("LOCAL_MVP_WEB_STAGE recover", flush=True)
    with tempfile.TemporaryDirectory(prefix="local-mvp-web-", dir=work_root) as folder:
        work = Path(folder)
        recovered, project = work / "recovered", work / "prepared"
        run([args.gdre, "--headless", "--recover=" + str(args.pck),
             "--output=" + str(recovered), "--exclude=res://eos/credentials.cfg"])
        print("LOCAL_MVP_WEB_STAGE prepare", flush=True)
        print("LOCAL_MVP_PREPARE_STEP offline_prepare", flush=True)
        load("prepare-original-offline").prepare(recovered, project)
        print("LOCAL_MVP_PREPARE_STEP addon_install", flush=True)
        load("install-original-assistant").install(project)
        if candidate:
            load("prepare-upstream-candidate").enforce_web_fallback(project)
            load("prepare-upstream-candidate").disable_optional_online(project)
            print("LOCAL_MVP_PREPARE_STEP native_activities", flush=True)
            load("patch-offline-native-activities").apply(project)
            patcher = load("patch-native-destination-review")
            if publisher_version == "0.3.6.1":
                contract = patcher.verify_modern(project)
            else:
                patch_file(project / "scripts/ui/menus.gd", patcher.inject)
                patch_file(project / "scripts/core/main.gd", patcher.inject_town_class)
                contract = load("audit-native-destinations").inspect(recovered)["selected_native_menu"]
            if contract is None:
                raise ValueError("Candidate destination contract changed")
            (project / "addons/svv_offline/native_destination_review.json").write_text(json.dumps(contract), encoding="utf-8")
            config_path = project / "project.godot"
            config_path.write_text(load("prepare-original-offline").set_setting(
                config_path.read_text(encoding="utf-8"), "application", "config/version",
                json.dumps(publisher_version + "-offline-beta")), encoding="utf-8")
        print("LOCAL_MVP_PREPARE_STEP assets", flush=True)
        load("install-start-background").install(project)
        cloud.configure_android_texture_import(project)
        cloud.seed_cache(recovered, project)
        print("LOCAL_MVP_PREPARE_STEP localization", flush=True)
        load("localize_original").localize(project, ROOT / "patches/vi-ui.json",
                                           args.fonts / "NotoSans-Regular.ttf", args.fonts / "NotoSans-Bold.ttf")
        shutil.copyfile(args.fonts / "OFL.txt", project / "assets/ro/fonts/NotoSans-OFL.txt")
        print("LOCAL_MVP_PREPARE_STEP preview_config", flush=True)
        configure_preview(project, native_destinations=candidate)
        if candidate:
            qa_folder = project / "addons/svv_offline/qa"
            enemy_script = project / "scripts/core/enemy.gd"
            enemy_script.write_text(load("patch-offline-native-activities").instrument_training_damage_review(
                enemy_script.read_text(encoding="utf-8")), encoding="utf-8")
            review_names = ("native-destinations-qa", "native-activity-gameplay-qa", "class-navigation-qa", "controller-ui-qa")
            if publisher_version == "0.3.6.1":
                review_names += ("w49-mobile-layout-qa",)
            for name in review_names:
                scene_name = name.replace("-", "_")
                shutil.copyfile(ROOT / "review" / (name + ".gd"), qa_folder / (scene_name + ".gd"))
                (qa_folder / (scene_name + ".tscn")).write_text(
                    '[gd_scene load_steps=2 format=3]\n'
                    '[ext_resource type="Script" path="res://addons/svv_offline/qa/' + scene_name + '.gd" id="1"]\n'
                    '[node name="NativeQA" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
        # Use a portable copy so the user's normal Godot editor is untouched.
        godot = work / args.godot.name
        shutil.copy2(args.godot, godot)
        (work / "_sc_").touch()
        print("LOCAL_MVP_PREPARE_STEP export_presets", flush=True)
        cloud.install_web_templates(godot, args.templates, config["godot_version"])
        (project / "export_presets.cfg").unlink(missing_ok=True)
        run([sys.executable, TOOLS / "create-original-presets.py", project, args.templates])
        preset = project / "export_presets.cfg"
        text = preset.read_text(encoding="utf-8")
        # Restrict the feature to Web preset 0, not the Windows preset.
        old = 'custom_features="offline"'
        if text.count(old) != 2:
            raise ValueError("Export preset layout changed")
        preset.write_text(text.replace(old, 'custom_features="offline,svv_mvp_preview"', 1), encoding="utf-8")
        visual_output = getattr(args, "town_visual_output", None)
        review_script = project / "svv_friend_visual_review.gd"
        review_scene = project / "svv_friend_visual_review.tscn"
        if visual_output is not None:
            visual_output.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / "review/friend-town-visual-review.gd", review_script)
            review_scene.write_text(
                '[gd_scene load_steps=2 format=3]\n\n'
                '[ext_resource type="Script" path="res://svv_friend_visual_review.gd" id="1"]\n\n'
                '[node name="FriendVisualReview" type="Node"]\nscript = ExtResource("1")\n',
                encoding="utf-8")
        print("LOCAL_MVP_WEB_STAGE import", flush=True)
        run([godot, "--headless", "--editor", "--path", project, "--import", "--quit"])
        if candidate:
            # Precompute native entry templates on a fresh runner profile.
            # Only the snapshots, not a test profile/scene, enter the Web export.
            template_script = project / "svv_quick_template_build.gd"
            template_scene = project / "svv_quick_template_build.tscn"
            template_file = project / "addons/svv_offline/quick_activity_builds.json"
            shutil.copyfile(ROOT / "review/quick-activity-template-build.gd", template_script)
            template_scene.write_text(
                '[gd_scene load_steps=2 format=3]\n'
                '[ext_resource type="Script" path="res://svv_quick_template_build.gd" id="1"]\n'
                '[node name="QuickTemplateBuild" type="Node"]\nscript = ExtResource("1")\n',
                encoding="utf-8")
            template_env = dict(os.environ)
            for variable in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                directory = work / "quick-template-profile" / variable.lower()
                directory.mkdir(parents=True, exist_ok=True)
                template_env[variable] = str(directory)
            try:
                template_result = subprocess.run([str(godot), "--headless", "--path", str(project),
                    "res://svv_quick_template_build.tscn", "--", "--offline-test", "--no-native",
                    "--quick-template-build"], env=template_env, capture_output=True,
                    text=True, encoding="utf-8", errors="replace", timeout=480)
                for line in template_result.stdout.splitlines():
                    if line.startswith("QUICK_TEMPLATE_QA "):
                        print(line, flush=True)
                if (template_result.returncode or "SCRIPT ERROR:" in template_result.stdout + template_result.stderr
                    or "QUICK_TEMPLATE_QA COMPLETE errors=0" not in template_result.stdout or not template_file.is_file()):
                    raise ValueError("Native quick-entry template generation failed; refusing export")
                catalog = json.loads(template_file.read_text(encoding="utf-8"))
                if catalog.get("schema") != 1 or not isinstance(catalog.get("builds"), dict) or not catalog["builds"]:
                    raise ValueError("Invalid native entry template catalog")
            finally:
                template_script.unlink(missing_ok=True)
                template_scene.unlink(missing_ok=True)
            run([sys.executable, ROOT / "tools/run-coop-rules-qa.py", "--godot", godot])
            for activity in ("adventure", "festival", "world_boss"):
                run([sys.executable, ROOT / "tools/run-local-coop-qa.py", "--godot", godot,
                     "--project", project, "--activity", activity], timeout=900)
            run([sys.executable, ROOT / "tools/run-local-coop-qa.py", "--godot", godot,
                 "--project", project, "--activity", "festival", "--disconnect"])
            if friend_playtest:
                run([sys.executable, ROOT / "tools/run-local-coop-qa.py", "--godot", godot,
                     "--project", project, "--activity", "world_boss", "--result-reorder-test"], timeout=900)
        if candidate:
            profile = work / "acceptance-profile"
            env = dict(os.environ, SVV_WORLD_BOSS_QA_SANDBOX="1")
            for variable in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                directory = profile / variable.lower()
                directory.mkdir(parents=True, exist_ok=True)
                env[variable] = str(directory)
            # A controlled native drop is not a granted ticket. Inject only
            # the exact existing drop call in a disposable test project, run
            # native pickup/ledger acceptance, then restore identical bytes.
            pickup_patch = load("patch-bloody-branch-pickup")
            main_script = project / "scripts/core/main.gd"
            original_main = main_script.read_bytes()
            qa_drop = pickup_patch.qa_drop_fixture(original_main.decode("utf-8"))
            try:
                main_script.write_bytes(original_main + b"\n" + qa_drop.encode("utf-8"))
                result = subprocess.run([str(godot), "--headless", "--path", str(project),
                    "res://addons/svv_offline/qa/native_activity_gameplay_qa.tscn", "--", "--offline-test",
                    "--offline-native-destinations", "--native-activity-gameplay-qa", "--no-native"],
                    env=env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
            finally:
                main_script.write_bytes(original_main)
            if main_script.read_bytes() != original_main or pickup_patch.QA_DROP_NAME.encode("utf-8") in main_script.read_bytes():
                raise ValueError("QA native branch drop fixture survived cleanup")
            print("SVV_NATIVE_BRANCH_FIXTURE_REMOVED", flush=True)
            for line in result.stdout.splitlines():
                if line.startswith("NATIVE_ACTIVITY_GAMEPLAY_QA "):
                    print(line, flush=True)
            if result.returncode or "SCRIPT ERROR:" in result.stdout + result.stderr or "NATIVE_ACTIVITY_GAMEPLAY_QA COMPLETE errors=0" not in result.stdout or "NATIVE_ACTIVITY_GAMEPLAY_QA PASS branch_native_pickup_survives_reload" not in result.stdout or "NATIVE_ACTIVITY_GAMEPLAY_QA PASS raid_required_surviving_victory" not in result.stdout:
                raise ValueError("Candidate native gameplay/save acceptance failed; refusing export")
        if candidate:
            result = subprocess.run([str(godot), "--headless", "--path", str(project),
                "res://addons/svv_offline/qa/class_navigation_qa.tscn", "--", "--offline-test",
                "--class-navigation-qa", "--offline-web-ui-review", "--no-native"], env=env, capture_output=True,
                text=True, encoding="utf-8", errors="replace", timeout=90)
            for line in result.stdout.splitlines():
                if line.startswith("CLASS_NAV_QA "):
                    print(line, flush=True)
            if result.returncode or "SCRIPT ERROR:" in result.stdout + result.stderr or "CLASS_NAV_QA COMPLETE errors=0" not in result.stdout:
                raise ValueError("Candidate character navigation acceptance failed; refusing export")
        if candidate:
            xvfb = shutil.which("xvfb-run")
            if not xvfb:
                raise ValueError("Xvfb is required for controller/viewport acceptance")
            env = dict(os.environ, SVV_WORLD_BOSS_QA_SANDBOX="1")
            for variable in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                directory = work / "controller-profile" / variable.lower()
                directory.mkdir(parents=True, exist_ok=True)
                env[variable] = str(directory)
            result = subprocess.run([xvfb, "--auto-servernum", "--server-args=-screen 0 1600x1000x24",
                str(godot), "--path", str(project), "--resolution", "1280x900",
                "res://addons/svv_offline/qa/controller_ui_qa.tscn", "--", "--offline-test",
                "--controller-ui-qa", "--offline-native-destinations", "--offline-mvp-menu-preview", "--no-native"],
                env=env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=180)
            markers = [line for line in result.stdout.splitlines() if line.startswith("CONTROLLER_UI_QA ")]
            for line in markers:
                print(line, flush=True)
            passed = result.returncode == 0 and "SCRIPT ERROR:" not in result.stdout + result.stderr and "CONTROLLER_UI_QA COMPLETE errors=0" in markers
            (ROOT / "work/controller-ui-report.json").write_text(json.dumps({"passed": passed, "returncode": result.returncode, "markers": markers}, indent=2), encoding="utf-8")
            if not passed:
                raise ValueError("Candidate controller/modal/toolbar acceptance failed; refusing export")
            if publisher_version == "0.3.6.1":
                mobile_env = dict(os.environ)
                for variable in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                    directory = work / "w49-mobile-profile" / variable.lower()
                    directory.mkdir(parents=True, exist_ok=True)
                    mobile_env[variable] = str(directory)
                # Explicit touch-mode simulation on the disposable recovered
                # project. Restore byte-identical source before any export.
                touch_script = project / "scripts/core/mouse_walk.gd"
                original_touch = touch_script.read_bytes()
                source = original_touch.decode("utf-8")
                pattern = r"(?m)^static func touch\(\)\s*(?:->\s*bool)?\s*:\s*\n"
                matches = list(re.finditer(pattern, source))
                if len(matches) != 1:
                    raise ValueError("Native touch predicate contract changed")
                at = matches[0].end()
                mobile_env["SVV_W49_TOUCH_QA"] = "1"
                try:
                    touch_script.write_text(source[:at] + '\tif OS.get_environment("SVV_W49_TOUCH_QA") == "1":\n\t\treturn true\n' + source[at:], encoding="utf-8")
                    mobile = subprocess.run([xvfb, "--auto-servernum", "--server-args=-screen 0 1600x1000x24",
                        str(godot), "--path", str(project), "--resolution", "844x390",
                        "res://addons/svv_offline/qa/w49_mobile_layout_qa.tscn", "--", "--offline-test",
                        "--w49-mobile-layout-qa", "--offline-native-destinations", "--no-native"],
                        env=mobile_env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
                finally:
                    touch_script.write_bytes(original_touch)
                if touch_script.read_bytes() != original_touch or b"SVV_W49_TOUCH_QA" in touch_script.read_bytes():
                    raise ValueError("Touch QA fixture was not removed")
                mobile_markers = [line for line in mobile.stdout.splitlines() if line.startswith("W49_MOBILE_LAYOUT ")]
                for line in mobile_markers:
                    print(line, flush=True)
                mobile_passed = mobile.returncode == 0 and "SCRIPT ERROR:" not in mobile.stdout + mobile.stderr and "W49_MOBILE_LAYOUT COMPLETE errors=0" in mobile_markers
                (ROOT / "work/w49-mobile-ui-report.json").write_text(json.dumps({"passed": mobile_passed, "returncode": mobile.returncode, "markers": mobile_markers, "physical_device_tested": False}, indent=2), encoding="utf-8")
                if not mobile_passed:
                    print(mobile.stderr[-4000:], flush=True)
                    raise ValueError("W49 mobile wardrobe, progression and combat HUD QA failed; refusing export")
                for name in ("w49_mobile_layout_qa.gd", "w49_mobile_layout_qa.gd.uid", "w49_mobile_layout_qa.tscn"):
                    (project / "addons/svv_offline/qa" / name).unlink(missing_ok=True)
        if visual_output is not None:
            try:
                xvfb = shutil.which("xvfb-run")
                if not xvfb:
                    raise ValueError("Xvfb unavailable")
                env = dict(os.environ)
                for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
                    directory = work / "friend-visual-profile" / suffix
                    directory.mkdir(parents=True, exist_ok=True)
                    env[variable] = str(directory)
                subprocess.run([xvfb, "--auto-servernum", "--server-args=-screen 0 1280x960x24",
                                str(godot), "--path", str(project), "--resolution", "1280x900",
                                "res://svv_friend_visual_review.tscn", "--", "--offline-test",
                                "--friend-visual-output=" + str(visual_output)], env=env, check=True, timeout=180)
                print("LOCAL_MVP_FRIEND_VISUAL completed", flush=True)
            except (OSError, ValueError, subprocess.SubprocessError):
                print("LOCAL_MVP_FRIEND_VISUAL failed", flush=True)
            finally:
                review_script.unlink(missing_ok=True)
                review_scene.unlink(missing_ok=True)
                review_script.with_suffix(".gd.uid").unlink(missing_ok=True)
        if friend_playtest:
            # Only after all existing base gameplay and controller gates.
            # The native friend smoke runs against this exact export project.
            # Ordinary export and all production commands remain untouched.
            print("W46_WEB_PLAYTEST_PREPARE", flush=True)
            friendship = load("enable-friend-playtest-wave46")
            migration_script = project / "svv_w46_legacy_save_qa.gd"
            migration_scene = project / "svv_w46_legacy_save_qa.tscn"
            migration_env = dict(os.environ,SVV_W46_RELEASE_SMOKE="1")
            migration_args = ["--offline-test","--no-native","--wave46-release-smoke","--wave46-playtest"]
            if friend_release:
                # Seed a synthetic OLD native profile before installing W46.
                # Both processes have the same existing Web namespace, but
                # a disposable data root that never touches a player profile.
                for variable in ("APPDATA","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME"):
                    directory=work/"friend-release-migration-profile"/variable.lower()
                    directory.mkdir(parents=True,exist_ok=True)
                    migration_env[variable]=str(directory)
                shutil.copyfile(ROOT/"review/w46-legacy-save-qa.gd",migration_script)
                migration_scene.write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://svv_w46_legacy_save_qa.gd" id="1"]\n[node name="LegacySaveQA" type="Node"]\nscript = ExtResource("1")\n',encoding="utf-8")
                imported_legacy=subprocess.run([str(godot),"--headless","--editor","--path",str(project),"--import","--quit"],env=migration_env,capture_output=True,text=True,encoding="utf-8",errors="replace",timeout=600)
                if imported_legacy.returncode or "SCRIPT ERROR:" in imported_legacy.stdout+imported_legacy.stderr:
                    raise ValueError("W46 legacy save probe import failed")
                result=subprocess.run([str(godot),"--headless","--path",str(project),"res://svv_w46_legacy_save_qa.tscn","--",*migration_args,"--seed-legacy"],env=migration_env,capture_output=True,text=True,encoding="utf-8",errors="replace",timeout=90)
                for line in result.stdout.splitlines():
                    if line.startswith("W46_LEGACY_SAVE_QA "):
                        print(line,flush=True)
                if result.returncode or "SCRIPT ERROR:" in result.stdout+result.stderr or "W46_LEGACY_SAVE_QA SEED_PASS" not in result.stdout:
                    raise ValueError("W46 legacy encrypted save seed failed")
            friendship.install(project, reuse_death_observer=True, release=friend_release)
            env = dict(os.environ)
            if friend_release:
                env["SVV_W46_RELEASE_SMOKE"]="1"
            for variable in ("APPDATA","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME"):
                directory = work / "friend-export-profile" / variable.lower()
                directory.mkdir(parents=True, exist_ok=True)
                env[variable] = str(directory)
            imported = subprocess.run([str(godot),"--headless","--editor","--path",str(project),"--import","--quit"],
                                      env=env,capture_output=True,text=True,encoding="utf-8",errors="replace",timeout=600)
            if imported.returncode or "SCRIPT ERROR:" in imported.stdout+imported.stderr:
                print(imported.stdout+imported.stderr,flush=True)
                raise ValueError("Wave46 export-project import failed")
            result = subprocess.run([str(godot),"--headless","--path",str(project),
                "res://addons/svv_offline/qa/friend_party_native_probe.tscn","--",
                "--offline-test","--no-native","--wave46-playtest",*(["--wave46-release-smoke"] if friend_release else [])],env=env,
                capture_output=True,text=True,encoding="utf-8",errors="replace",timeout=180)
            markers = [line for line in result.stdout.splitlines() if line.startswith("W45_NATIVE_QA ")]
            for line in markers:
                print(line,flush=True)
            required = ("party_started","scheduler_started","both_perks","heal_and_save","scheduler_preserved","both_snapshots","both_closed","journal")
            w47_required = ("w47_recruited_identity_acolyte","w47_recruited_identity_swordsman","w47_recruited_identity_archer","w47_recruited_party_identity","w47_square_portrait_1280","w47_readable_back_1280","w47_square_portrait_844","w47_readable_back_844","w47_square_portrait_390","w47_readable_back_390","w47_web_heart_icons","w47_no_donation_in_town","w48_giftcode_native_menu","w48_giftcode_reward_persisted","w48_giftcode_duplicate_rejected","w48_giftcode_bad_code_rejected","w48_giftcode_keypad","w48_giftcode_dialog_open","w48_giftcode_class_visible","w48_giftcode_class_open","w48_cloud_heading_removed","w48_spanish_ui_copy","w48_artist_button_hidden","w48_native_town_shop_hidden","w48_native_town_shop_stays_hidden")
            if result.returncode or "SCRIPT ERROR:" in result.stdout+result.stderr or "W45_NATIVE_QA COMPLETE errors=0" not in markers or any("W45_NATIVE_QA PASS w46_candidate_"+key not in markers for key in required) or any("W45_NATIVE_QA PASS "+key not in markers for key in w47_required):
                print(result.stdout+result.stderr,flush=True)
                raise ValueError("Wave46 export-project integration smoke failed")
            if friend_release or isolated_playtest:
                guest_env = env.copy()
                for variable in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                    directory = work / "friend-guest-profile" / variable.lower()
                    directory.mkdir(parents=True, exist_ok=True)
                    guest_env[variable] = str(directory)
                guest = subprocess.run([str(godot), "--headless", "--path", str(project),
                    "res://addons/svv_offline/qa/friend_party_native_probe.tscn", "--",
                    "--offline-test", "--no-native", "--wave46-playtest", "--wave46-guest-smoke",
                    *(["--wave46-release-smoke"] if friend_release else [])], env=guest_env,
                    capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=180)
                required_guest = load("enable-friend-native-release-wave46").W49_GUEST_QA
                lines = guest.stdout.splitlines()
                if (guest.returncode or "SCRIPT ERROR:" in guest.stdout + guest.stderr
                        or "W45_NATIVE_QA COMPLETE errors=0" not in lines
                        or any("W45_NATIVE_QA PASS " + key not in lines for key in required_guest)):
                    print(guest.stdout + guest.stderr, flush=True)
                    raise ValueError("W49 NPC guest recovery and marker acceptance failed")
                print("W49_WEB_GUEST_QA validated against disposable profile", flush=True)
            if friend_release:
                result=subprocess.run([str(godot),"--headless","--path",str(project),"res://svv_w46_legacy_save_qa.tscn","--",*migration_args],env=migration_env,capture_output=True,text=True,encoding="utf-8",errors="replace",timeout=120)
                for line in result.stdout.splitlines():
                    if line.startswith("W46_LEGACY_SAVE_QA "):
                        print(line,flush=True)
                required_migration=("legacy_profile_reloaded","legacy_run_snapshot_reloaded","legacy_native_resume","legacy_resume_no_new_awards","legacy_friends_and_party_preserved","legacy_journal_two_hearts","legacy_new_run_migrates","legacy_unrelated_settings_preserved","legacy_migration_disk")
                if result.returncode or "SCRIPT ERROR:" in result.stdout+result.stderr or "W46_LEGACY_SAVE_QA COMPLETE errors=0" not in result.stdout or any("W46_LEGACY_SAVE_QA PASS "+key not in result.stdout for key in required_migration):
                    raise ValueError("W46 existing Web save migration acceptance failed")
                for path in (migration_script,migration_scene,migration_script.with_suffix(".gd.uid")):
                    path.unlink(missing_ok=True)
                print("W46_WEB_RELEASE_MIGRATION_ACCEPTED existing_namespace=true native_encrypted_save=true legacy_run_resume=true",flush=True)
            friendship.strip_friend_probes(project)
            qa = project / "addons/svv_offline/qa"
            if any(qa.glob("friend_*")) or any(qa.glob("wave45_load_probe.*")):
                raise ValueError("Wave46 friend QA scenes survived cleanup")
            preset_text = preset.read_text(encoding="utf-8")
            feature="svv_wave46_release" if friend_release else "svv_wave46_playtest"
            preset.write_text(replace_exact(preset_text,'custom_features="offline,svv_mvp_preview"','custom_features="offline,svv_mvp_preview,'+feature+'"'),encoding="utf-8")
            print("W46_WEB_PLAYTEST_ACCEPTED isolated_save=true friend_probes_removed=true",flush=True)
        args.output.mkdir(parents=True, exist_ok=False)
        print("LOCAL_MVP_WEB_STAGE export", flush=True)
        run([godot, "--headless", "--path", project, "--export-release", "Web Offline", args.output / "index.html"])
        entry = args.output / "index.html"
        if not entry.is_file():
            raise ValueError("Web entry file missing")
        # Apply to raw local export as well as the later Pages wrapper.
        deploy = load("prepare-original-web-deploy")
        cover = deploy.startup_cover()
        url = deploy.splash_url(cover)
        entry.write_text(deploy.replace_startup_splash(entry.read_text(encoding="utf-8"), url, require_image=True), encoding="utf-8")
        shutil.copyfile(cover, args.output / "ragnarok-loading.jpg")
        (args.output / "PREVIEW-NOT-RELEASED.txt").write_text(
            "Experimental local MVP preview. Browser QA and native return/repeat validation pending.\n"
            "Use a distinct localhost origin, not the existing public site. Do not redistribute.\n"
            "Zeny amount and MVP achievement marks are provisional QA rewards.\n", encoding="utf-8")
    print("Local preview exported; not browser-tested or approved for distribution.")
    print("Serve only locally: python -m http.server 8765 --bind 127.0.0.1 --directory", args.output)


def provision_linux_tools(args):
    if not sys.platform.startswith("linux"):
        raise ValueError("--auto-tools requires Linux (including WSL)")
    cloud = load("cloud-build-original")
    config = json.loads((ROOT / "config/cloud-tools.json").read_text(encoding="utf-8"))
    cache = ROOT / "work" / "local-mvp-tool-cache"
    archives = cache / "archives"
    for name in ("godot_linux", "gdre_linux"):
        archive = cloud.download(config[name], archives / (name + ".zip"))
        cloud.extract_safe(archive, cache / name)
    args.godot = cloud.executable(cache / "godot_linux", "godot")
    args.gdre = cloud.executable(cache / "gdre_linux", "gdre")
    args.templates = cache / "templates"
    archive = cloud.download(config["templates"], archives / "templates.tpz")
    cloud.extract_safe(archive, args.templates, {"web_nothreads_debug.zip", "web_nothreads_release.zip", "windows_debug_x86_64.exe"})
    args.fonts = cache / "fonts"
    for name, spec in config["fonts"].items():
        cloud.download(spec, args.fonts / name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("pck", "output"):
        parser.add_argument("--" + name, type=lambda p: Path(p).expanduser().resolve(), required=True)
    for name in ("gdre", "godot", "templates", "fonts"):
        parser.add_argument("--" + name, type=lambda p: Path(p).expanduser().resolve())
    parser.add_argument("--town-visual-output", type=lambda p: Path(p).expanduser().resolve(), help="Optional isolated renderer screenshot review (Linux/Xvfb)")
    parser.add_argument("--auto-tools", action="store_true", help="Download verified build tools/fonts only on Linux/WSL")
    parser.add_argument("--upstream-candidate", action="store_true", help="Use the independently verified merged 0.2.13 PCK and native destinations; never apply a second patch")
    parser.add_argument("--publisher-version", choices=["0.2.13", "0.3.6.1"], default="0.2.13")
    scope=parser.add_mutually_exclusive_group()
    scope.add_argument("--wave46-playtest", action="store_true", help="Isolated friendship candidate")
    scope.add_argument("--wave46-release", action="store_true", help="Same-namespace Web release; requires real legacy save acceptance")
    parser.add_argument("--authorized-local-client", action="store_true",
                        help="Confirm permission to prepare and run the supplied client locally")
    args = parser.parse_args()
    if not args.authorized_local_client:
        parser.error("An authorized local client is required")
    if not args.pck.is_file():
        parser.error("Provide your authorized local 0.2.11 PCK")
    if args.auto_tools:
        if any(getattr(args, name) is not None for name in ("gdre", "godot", "templates", "fonts")):
            parser.error("Use --auto-tools or explicit local tool paths, not both")
        pin = json.loads((ROOT / "review/upstream-0.2.11-pin.json").read_text(encoding="utf-8"))
        if args.upstream_candidate:
            pin = candidate_pin(args.publisher_version)
        if args.pck.stat().st_size != pin["pck_size"] or load("cloud-build-original").digest(args.pck) != pin["pck_sha256"]:
            parser.error("Local PCK differs from reviewed 0.2.11 bytes")
        provision_linux_tools(args)
    elif any(getattr(args, name) is None for name in ("gdre", "godot", "templates", "fonts")):
        parser.error("Provide local tools/fonts or use --auto-tools")
    build(args)


if __name__ == "__main__":
    main()
