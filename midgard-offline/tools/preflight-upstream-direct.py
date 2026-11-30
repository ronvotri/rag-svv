#!/usr/bin/env python3
"""Direct-base compatibility preflight only; never export or modify production pins."""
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
TOOLS = ROOT / "tools"

def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), TOOLS / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

def candidate_config(legacy, pin, engine):
    if pin["scope"] != "isolated preflight only" or pin["approved_for_build"] is not False:
        raise ValueError("Invalid review-only pin")
    if pin["godot_version"] != engine:
        raise ValueError("Candidate engine mismatch")
    return {**legacy, **{k: pin[k] for k in ("archive_size", "pck_size", "pck_crc32", "pck_sha256")},
            "project_base_version": pin["version"]}

def localization_review(project, old_entries):
    """Compare only the verified recovered catalog. No save, export or code dump."""
    localizer = load("localize_original")
    dictionary = ROOT / "patches/vi-ui.json"
    translations = localizer.load_translations(dictionary)
    protected = localizer.protected_names(project)
    new_entries = localizer.read_po(project / "locale/en.po")
    old = {row["id"]: row.get("en") or row["id"] for row in old_entries}
    new = {row["id"]: row.get("en") or row["id"] for row in new_entries}
    changed_ids = {key for key, text in new.items() if old.get(key) != text}
    missing = {key: text for key, text in new.items()
               if text not in protected and (text not in translations or translations[text] == text)}
    changed_missing = {key: missing[key] for key in changed_ids & missing.keys()}
    # Generate the real vi.po using the same localizer as the Web exporter.
    result = localizer.localize(project, dictionary)
    localized = {row["id"]: row.get("en") for row in localizer.read_po(project / "locale/vi.po")}
    observed = []
    for english in localizer.UPGRADE_UI_KEYS_0213:
        ids = [key for key, text in new.items() if text == english]
        expected = translations.get(english)
        observed.append({"english": english, "catalog_matches": len(ids),
                         "protected": english in protected,
                         "translated_catalog_entries": sum(localized.get(key) == expected for key in ids),
                         "supplemental_present": bool(expected and localized.get(english) == expected),
                         "source_verified": bool(ids and expected and english not in protected and
                                                  all(localized.get(key) == expected for key in ids))})
    batch_reports = {}
    for number in ("065", "066", "067", "068", "069", "070", "071", "072", "073"):
        batch_path = ROOT / ("patches/vi-ui-batch-" + number + ".json")
        batch = json.loads(batch_path.read_text(encoding="utf-8")) if batch_path.is_file() else {}
        batch_results = []
        for english, vietnamese in batch.items():
            ids = [key for key, text in new.items() if text == english]
            batch_results.append({"english": english, "catalog_matches": len(ids),
                                  "translated_catalog_entries": sum(localized.get(key) == vietnamese for key in ids),
                                  "source_verified": bool(ids and english not in protected and
                                                           all(localized.get(key) == vietnamese for key in ids))})
        batch_reports["batch_" + number + "_source_verified"] = bool(batch) and all(row["source_verified"] for row in batch_results)
        batch_reports["batch_" + number + "_results"] = batch_results
    # Bounded English review keys for the requested UI areas only, not a
    # full publisher catalog, recovered scripts, or user data.
    focus = re.compile(r"kafra|rune|root of life|250 per level|altair|reroll|star transfer|bonus map|map bonus|legendary|emperium|world boss|socket|rebel|star gladiator|professor|stalker|sniper", re.I)
    queue = sorted({text for text in changed_missing.values()
                    if focus.search(text) and 3 <= len(text) <= 320})
    prose_queue = sorted({text for text in changed_missing.values()
                          if 24 <= len(text) <= 450 and len(text.split()) >= 5 and not focus.search(text)},
                         key=lambda text: (not bool(re.search(r"upgrade|skill|damage|passive|map|option|set|chance|bonus|reward|festival|boss|cost", text, re.I)), text.lower()))
    short_count = sum(1 for text in changed_missing.values() if len(text.split()) < 5)
    # Short labels require human classification; never auto-translate names.
    short_ui_queue = sorted({text for text in changed_missing.values()
                            if len(text.split()) < 5 and re.search(
                                r"\b(skill|damage|bonus|option|reward|map|chance|level|attack|link|account|password|upgrade|help)\b",
                                text, re.I)})
    # Separate unresolved names and short labels for human review. Keep all
    # of them in missing counts until their actual context is verified.
    retained_candidate_names = ["Aruna","Soul of Basic Bunny Charm","Soul of Basic Leaf Talisman","Soul of Exquisite Yellow Foxtail Model","Soul of Magic Yellow Foxtail Staff"]
    neutral_stat_labels = ["HP +%d%%"]
    ambiguous_review_keys = []  # Both remaining phrases approved by the project owner.
    deferred_exact = retained_candidate_names + neutral_stat_labels + ambiguous_review_keys
    deferred_present = sorted(set(changed_missing.values()) & set(deferred_exact))
    short_other_queue = sorted({text for text in changed_missing.values()
                                if len(text.split()) < 5 and text not in short_ui_queue
                                and text not in deferred_exact})
    # Check the actual source IDs of only these unresolved terms; an ID or
    # catalogue order by itself is not proof of a name or gameplay context.
    deferred_source_review = [
        {"english": text, "source_ids": sorted(key for key, value in changed_missing.items()
                                               if value == text and len(key) <= 160)[:3],
         "matches": sum(value == text for value in changed_missing.values())}
        for text in deferred_present
    ]
    classified = set(queue) | set(prose_queue) | set(short_ui_queue) | set(short_other_queue) | set(deferred_present)
    other_queue = sorted(set(changed_missing.values()) - classified)
    # Partition the remaining new IDs for release review without counting
    # retained names as verified protected entries or as translated.
    release_review = {
        "name_like_ids": sum(text in retained_candidate_names for text in changed_missing.values()),
        "neutral_stat_ids": sum(text in neutral_stat_labels for text in changed_missing.values()),
        "ambiguous_ids": sum(text in ambiguous_review_keys for text in changed_missing.values()),
        "unclassified_ids": sum(text not in deferred_exact for text in changed_missing.values()),
        "retained_name_candidates": sorted(set(changed_missing.values()) & set(retained_candidate_names)),
        "neutral_stat_labels": sorted(set(changed_missing.values()) & set(neutral_stat_labels)),
        "ambiguous_keys": sorted(set(changed_missing.values()) & set(ambiguous_review_keys)),
        "complete_translation_claimed": False,
    }
    identity_count = sum(1 for text in missing.values() if translations.get(text) == text)

    return {"base_catalog_ids": len(old), "candidate_catalog_ids": len(new),
            "added_ids": len(new.keys() - old.keys()),
            "changed_existing_ids": len(changed_ids & old.keys()),
            "removed_ids": len(old.keys() - new.keys()),
            "new_or_changed_untranslated_ids": len(changed_missing),
            "all_nonprotected_untranslated_ids": len(missing),
            "protected_entries": result["protected_english_entries"],
            "localizer_report": result,
            "observed_upgrade_strings": observed,
            "observed_source_verified": all(row["source_verified"] for row in observed),
            **batch_reports,
            "remaining_new_short_entries": short_count,
            "next_prose_review_count": len(prose_queue),
            "next_prose_review_keys": [text for text in prose_queue if text not in deferred_exact][:48],
            "deferred_exact_review_keys": deferred_present,
            "deferred_source_review": deferred_source_review,
            "release_review": release_review,
            "next_other_short_review_count": len(short_other_queue),
            "next_other_short_review_keys": short_other_queue[:64],
            "other_new_review_count": len(other_queue),
            "other_new_review_keys": other_queue[:16],
            "next_short_ui_review_count": len(short_ui_queue),
            "next_short_ui_review_keys": short_ui_queue[:12],
            "explicit_identity_unprotected_ids": identity_count,
            "nonidentity_authored_ids": result["authored_vietnamese_entries"] - identity_count,
            "focused_new_missing_count": len(queue),
            "focused_new_missing_keys": queue[:24],
            "focused_queue_truncated": len(queue) > 24,
            "full_catalog_exported": False, "runtime_ui_tested": False}


def preflight(work, report, runtime=False, destinations_only=False, upstream_candidate=False, localization_only=False):
    cloud = load("cloud-build-original")
    pin = json.loads((ROOT / "review/upstream-0.2.11-pin.json").read_text(encoding="utf-8"))
    legacy = json.loads((ROOT / "config/official-client.json").read_text(encoding="utf-8"))
    config = json.loads((ROOT / "config/cloud-tools.json").read_text(encoding="utf-8"))
    review_config = candidate_config(legacy, pin, config["godot_version"])
    config_path = work / "candidate-fetch.json"
    config_path.write_text(json.dumps(review_config), encoding="utf-8")
    client = work / "MidgardSurvivors.pck"
    report["stage"] = "download_pinned_candidate"
    # Same strict existing fetcher; only the isolated config differs.
    cloud.run([sys.executable, TOOLS / "fetch-original-client.py", "--config", config_path, "--output", client])
    if cloud.digest(client) != pin["pck_sha256"]:
        raise ValueError("Candidate hash mismatch")
    report["candidate_hash_matched"] = True
    report["stage"] = "recover_direct_base"
    tool_zip = cloud.download(config["gdre_linux"], work / "gdre.zip")
    cloud.extract_safe(tool_zip, work / "gdre")
    gdre = cloud.executable(work / "gdre", "gdre")
    recovered = work / "recovered"
    # The new full client is recovered directly. No 0.2.7 patch is applied.
    subprocess.run([str(gdre), "--headless", "--recover=" + str(client),
                    "--output=" + str(recovered), "--exclude=res://eos/credentials.cfg"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=600)
    if not (recovered / "project.godot").is_file():
        raise ValueError("Recovered project missing")
    report["direct_recovery_passed"] = True
    old_entries = load("localize_original").read_po(recovered / "locale/en.po") if localization_only else []
    if upstream_candidate:
        report["stage"] = "prepare_pinned_0_2_13_candidate"
        godot_zip = cloud.download(config["godot_linux"], work / "godot.zip")
        cloud.extract_safe(godot_zip, work / "godot")
        godot = cloud.executable(work / "godot", "godot")
        candidate, metadata = load("prepare-upstream-candidate").prepare_candidate(
            godot, client, recovered, work / "publisher-candidate")
        report["upstream_candidate"] = metadata
        report["version"] = metadata["version"]
        recovered = work / "recovered-candidate"
        subprocess.run([str(gdre), "--headless", "--recover=" + str(candidate),
                        "--output=" + str(recovered), "--exclude=res://eos/credentials.cfg"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=600)
    if localization_only:
        if not upstream_candidate or report.get("version") != "0.2.13":
            raise ValueError("Localization review requires verified 0.2.13")
        report["stage"] = "localization_source_review"
        report["localization_0213"] = localization_review(recovered, old_entries)
        branch_audit = load("audit-native-branch-pickup")
        report["native_branch_pickup_audit"] = branch_audit.inspect(recovered)
        report["native_branch_pickup_route"] = branch_audit.pickup_route_contract(recovered)
        report["native_raid_phase_contract"] = branch_audit.raid_phase_contract(recovered)
        try:
            _changed, binding = load("patch-bloody-branch-pickup").inspect(recovered)
            report["native_branch_hook_review"] = {**binding, "source_bound": True, "runtime_verified": False}
        except ValueError as exc:
            report["native_branch_hook_review"] = {"source_bound": False, "runtime_verified": False, "reason": str(exc)}
        if (ROOT / "tools/patch-raid-phases.py").is_file():
            raid_patch = load("patch-raid-phases")
            _reviewed, stats_review = raid_patch.review_stats((recovered / "scripts/autoload/save.gd").read_text(encoding="utf-8"))
            report["native_raid_stats_review"] = stats_review
        report["native_rare_reward_audit"] = branch_audit.rare_reward_contract(recovered)
        # Exercise the authored admission and reward transactions without
        # needing to export a client or access a real player's profile.
        if (ROOT / "original-addons/activity_entry.gd").is_file():
            subprocess.run([sys.executable, str(TOOLS / "run-coop-rules-qa.py"),
                            "--godot", str(godot), "--work", str(work / "rule-fixtures")],
                           check=True, timeout=180)
            report["authored_activity_rule_fixtures_passed"] = True
        if not report["localization_0213"]["observed_source_verified"]:
            raise ValueError("Screenshot strings not all matched to the actual catalog")
        for number in ("065", "066", "067", "068", "069", "070", "071", "072", "073"):
            if (ROOT / ("patches/vi-ui-batch-" + number + ".json")).is_file() and not report["localization_0213"]["batch_" + number + "_source_verified"]:
                raise ValueError("Translation batch " + number + " did not match the recovered catalog")
        report["stage"] = "complete"
        return
    report["stage"] = "native_api_audit"
    audit = load("audit-world-boss-maps").inventory(recovered)
    report["native_world_boss_contract"] = audit["native_world_boss_contract"]
    report["native_world_boss_flow"] = audit["native_world_boss_flow"]
    # Discover native exit/return contracts for repeat hunts. Only method
    # signatures and allowlisted call cues leave the private recovery.
    inspector = load("audit-world-boss-maps")
    return_contract = {}
    for relative in ("scripts/core/main.gd", "scripts/ui/menus.gd"):
        path = recovered / relative
        if not path.is_file() or path.stat().st_size > inspector.MAX_FILE_SIZE:
            continue
        source = path.read_text(encoding="utf-8", errors="replace")
        names = tuple(sorted(set(name for name in inspector.FUNC.findall(inspector._masked_gd_code(source))
            if re.search(r"town|abandon|quit_run|end_run|finish_run|bank_run|return_to|exit_run|clear_battlefield", name, re.I))))[:80]
        return_contract[relative] = {
            "signatures": inspector.api_signatures(source, names),
            "flow": inspector.method_flow_hints(source, names),
        }
    report["native_return_contract"] = return_contract
    abandon = return_contract.get("scripts/core/main.gd", {}).get("signatures", {}).get("abandon_run", {})
    report["repeat_probe_exit_signature_compatible"] = abandon.get("required") == 0
    report["scene_candidate_count"] = audit["scene_candidate_count"]
    if destinations_only:
        report["native_destination_discovery"] = load("audit-native-destinations").inspect(recovered)
    report["stage"] = "offline_patch_preflight"
    prepared = work / "prepared"
    patches = load("prepare-original-offline").prepare(recovered, prepared)
    report["optional_online_blockers"] = load("prepare-upstream-candidate").disable_optional_online(prepared)
    if upstream_candidate:
        report["web_fallback"] = load("prepare-upstream-candidate").enforce_web_fallback(prepared)
    report["offline_patch_preflight_passed"] = True
    report["patched_module_count"] = len(patches["changes"])
    report["stage"] = "addon_install_preflight"
    load("install-original-assistant").install(prepared)
    report["addon_install_preflight_passed"] = True
    report["stage"] = "translation_source_review"
    localizer = load("localize_original")
    source = localizer.read_po(prepared / "locale/en.po")
    source_keys = {entry.get("en") or entry["id"] for entry in source}
    authored = set()
    for n in range(21, 62):
        authored.update(json.loads((ROOT / "patches" / f"vi-ui-batch-{n:03d}.json").read_text(encoding="utf-8")))
    missing = authored - source_keys
    legacy_retired = set(json.loads((ROOT / "config/retired-translation-keys.json").read_text(
        encoding="utf-8"))["retired_source_keys"])
    report["translation_review"] = {"recent_keys": len(authored),
                                    "matching_source_keys": len(authored & source_keys),
                                    "missing_source_keys_count": len(missing),
                                    "previously_retired_missing": len(missing & legacy_retired),
                                    "newly_missing_count": len(missing - legacy_retired),
                                    "previously_retired_now_present": len(legacy_retired & source_keys),
                                    "newly_missing_authored_keys": sorted(missing - legacy_retired),
                                    "new_retired_keys_approved": False}
    if destinations_only:
        contract = report["native_destination_discovery"].get("selected_native_menu")
        if contract is None:
            report["stage"] = "native_destination_contract_unresolved"
            raise ValueError("Exact class-aware native destination builder unresolved")
        addon = prepared / "addons/svv_offline"
        # Hook only the disposable test project, after the discovered
        # native menu contract was validated. Never patch the published Beta.
        patcher = load("patch-native-destination-review")
        menus = prepared / "scripts/ui/menus.gd"
        main = prepared / "scripts/core/main.gd"
        menus.write_text(patcher.inject(menus.read_text(encoding="utf-8")), encoding="utf-8")
        main.write_text(patcher.inject_town_class(main.read_text(encoding="utf-8")), encoding="utf-8")
        report["native_activity_patch"] = load("patch-offline-native-activities").apply(prepared)
        enemy_script = prepared / "scripts/core/enemy.gd"
        enemy_script.write_text(load("patch-offline-native-activities").instrument_training_damage_review(
            enemy_script.read_text(encoding="utf-8")), encoding="utf-8")
        observed_death = load("run-world-boss-map-qa").instrument_native_death(enemy_script.read_text(encoding="utf-8"))
        if observed_death is None:
            raise ValueError("Native MVP death observation contract changed")
        enemy_script.write_text(observed_death, encoding="utf-8")
        report["native_mvp_card_hook_installed"] = True
        report["native_town_class_hook_installed"] = True
        (addon / "native_destination_review.json").write_text(json.dumps(contract), encoding="utf-8")
        qa = addon / "qa"
        import shutil
        shutil.copyfile(ROOT / "review/native-destinations-qa.gd", qa / "native_destinations_qa.gd")
        shutil.copyfile(ROOT / "review/native-activity-gameplay-qa.gd", qa / "native_activity_gameplay_qa.gd")
        (qa / "native_activity_gameplay_qa.tscn").write_text(
            '[gd_scene load_steps=2 format=3]\n'
            '[ext_resource type="Script" path="res://addons/svv_offline/qa/native_activity_gameplay_qa.gd" id="1"]\n'
            '[node name="NativeActivityGameplayQA" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
        (qa / "native_destinations_qa.tscn").write_text(
            '[gd_scene load_steps=2 format=3]\n\n'
            '[ext_resource type="Script" path="res://addons/svv_offline/qa/native_destinations_qa.gd" id="1"]\n\n'
            '[node name="NativeDestinationQA" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
        shutil.copyfile(ROOT / "review/class-navigation-qa.gd", qa / "class_navigation_qa.gd")
        (qa / "class_navigation_qa.tscn").write_text(
            '[gd_scene load_steps=2 format=3]\n'
            '[ext_resource type="Script" path="res://addons/svv_offline/qa/class_navigation_qa.gd" id="1"]\n'
            '[node name="ClassNavigationQA" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
        runtime_preflight(work, report, cloud, config, recovered, prepared, destinations_only=True)
    elif runtime:
        runtime_preflight(work, report, cloud, config, recovered, prepared)
    report["stage"] = "complete"

EXPECTED_MVPS = ("baphomet", "osiris", "eddga", "mistress", "maya", "dark_lord")

def evaluate_boss_roster(result):
    """A successful subprocess alone is not a combat acceptance result."""
    expected = set(EXPECTED_MVPS)
    candidates = result.get("mvp_candidates", {})
    evidence = result.get("evidence", [])
    primary = {row.split(" ", 1)[1] for row in evidence
               if row.startswith("NATIVE_BOSS ")}
    rows = {}
    for name in EXPECTED_MVPS:
        if candidates.get(name) is not True:
            rows[name] = "unsupported_or_unreported"
            continue
        if primary == {name}:
            row = result
        else:
            row = result.get("additional_bosses", {}).get(name, {})
        rows[name] = ("combat_observed" if row.get("status") == "native_combat_observed"
                      and row.get("visual_change_verified") is True
                      and ("NATIVE_BOSS " + name) in row.get("evidence", [])
                      and "RESULT COMBAT_MECHANICS_VERIFIED errors=0" in row.get("evidence", [])
                      else "unverified")
    return {"expected": len(expected), "combat_passed": sum(v == "combat_observed" for v in rows.values()),
            "all_six_combat_observed": all(v == "combat_observed" for v in rows.values()),
            "by_boss": rows}

def self_test():
    def evidence(name):
        return ["NATIVE_BOSS " + name, "RESULT COMBAT_MECHANICS_VERIFIED errors=0"]
    def sample(name):
        return {"status": "native_combat_observed", "visual_change_verified": True,
                "evidence": evidence(name)}
    result = {**sample("baphomet"), "mvp_candidates": {n: True for n in EXPECTED_MVPS},
              "additional_bosses": {n: sample(n) for n in EXPECTED_MVPS[1:]}}
    assert evaluate_boss_roster(result)["all_six_combat_observed"]
    result["additional_bosses"]["maya"]["visual_change_verified"] = False
    assert evaluate_boss_roster(result)["combat_passed"] == 5
    result["additional_bosses"]["osiris"] = sample("eddga")
    assert evaluate_boss_roster(result)["combat_passed"] == 4
    assert not evaluate_boss_roster({})["all_six_combat_observed"]
    assert diagnostic_locations("res://scripts/core/main.gd:123\nres://scripts/../private.gd:1") == [{"path": "scripts/core/main.gd", "line": 123}]
    print("DIRECT_RUNTIME_ROSTER_SELFTEST PASS")

def diagnostic_locations(output):
    """Only sanitized script paths and line numbers, not original error text."""
    matches = re.findall(r"res://((?:scripts|addons/svv_offline)/[A-Za-z0-9_./-]+\.gd):(\d+)", output)
    return [{"path": path, "line": int(line)} for path, line in sorted(set(matches))[:50]
            if ".." not in Path(path).parts]

def runtime_preflight(work, report, cloud, config, recovered, prepared, destinations_only=False):
    """Run only test-profile smoke and map QA; never export a client."""
    report["stage"] = "runtime_prepare"
    godot_zip = cloud.download(config["godot_linux"], work / "godot.zip")
    cloud.extract_safe(godot_zip, work / "godot")
    godot = cloud.executable(work / "godot", "godot")
    (godot.parent / "_sc_").touch()
    fonts = work / "fonts"
    for name, spec in config["fonts"].items():
        cloud.download(spec, fonts / name)
    load("install-start-background").install(prepared)
    cloud.seed_cache(recovered, prepared)
    report["translation_runtime"] = load("localize_original").localize(
        prepared, ROOT / "patches/vi-ui.json", fonts / "NotoSans-Regular.ttf",
        fonts / "NotoSans-Bold.ttf")
    import shutil
    shutil.copyfile(fonts / "OFL.txt", prepared / "assets/ro/fonts/NotoSans-OFL.txt")
    profile = work / "runtime-test-profile"
    env = dict(os.environ)
    env["SVV_WORLD_BOSS_QA_SANDBOX"] = "1"
    for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"),
                             ("XDG_CACHE_HOME", "cache")):
        directory = profile / suffix
        directory.mkdir(parents=True, exist_ok=True)
        env[variable] = str(directory)
    def run_private(args, timeout):
        command = [str(a) for a in args]
        try:
            return subprocess.run(command, env=env, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                                  errors="replace", timeout=timeout)
        except subprocess.TimeoutExpired as error:
            output = error.stdout or ""
            if isinstance(output, bytes):
                output = output.decode("utf-8", errors="replace")
            return subprocess.CompletedProcess(command, 124, output + "\nSVV_QA_TIMEOUT\n")
    report["stage"] = "godot_import"
    imported = run_private([godot, "--headless", "--editor", "--path", prepared,
                            "--import", "--quit"], 600)
    report["import_returncode"] = imported.returncode
    report["import_script_error_count"] = imported.stdout.count("SCRIPT ERROR:")
    report["import_diagnostic_locations"] = diagnostic_locations(imported.stdout) if imported.returncode or report["import_script_error_count"] else []
    if imported.returncode or report["import_script_error_count"]:
        raise ValueError("Godot import failed")
    if destinations_only:
        report["stage"] = "native_destination_toolbar"
        probe = run_private([godot, "--headless", "--path", prepared,
                             "res://addons/svv_offline/qa/native_destinations_qa.tscn",
                             "--", "--offline-test", "--offline-native-destinations"], 90)
        report["native_destination_markers"] = [line for line in probe.stdout.splitlines()
                                                if line.startswith("NATIVE_DESTINATION_QA ")][:40]
        report["native_destination_script_errors"] = probe.stdout.count("SCRIPT ERROR:")
        report["native_destination_diagnostics"] = diagnostic_locations(probe.stdout)
        report["native_destination_toolbar_passed"] = (probe.returncode == 0 and
            not report["native_destination_script_errors"] and
            "NATIVE_DESTINATION_QA COMPLETE errors=0" in report["native_destination_markers"])
        if not report["native_destination_toolbar_passed"]:
            raise ValueError("Native destination toolbar not verified")
        report["native_destination_card_probes"] = {}
        for activity in ("training", "festival"):
            # Each card starts from a fresh isolated profile and Prontera.
            for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
                directory = work / ("destination-" + activity) / suffix
                directory.mkdir(parents=True, exist_ok=True)
                env[variable] = str(directory)
            card = run_private([godot, "--headless", "--path", prepared,
                                "res://addons/svv_offline/qa/native_destinations_qa.tscn",
                                "--", "--offline-test", "--offline-native-destinations",
                                "--destination-card=" + activity], 90)
            report["native_destination_card_probes"][activity] = {
                "returncode": card.returncode,
                "script_errors": card.stdout.count("SCRIPT ERROR:"),
                "diagnostics": diagnostic_locations(card.stdout),
                "markers": [line for line in card.stdout.splitlines() if line.startswith("NATIVE_DESTINATION_QA ")][:50],
            }
            if card.returncode or "SCRIPT ERROR:" in card.stdout or "NATIVE_DESTINATION_QA COMPLETE errors=0" not in card.stdout:
                raise ValueError("Native destination card failed: " + activity)
        for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
            directory = work / "activity-gameplay" / suffix
            directory.mkdir(parents=True, exist_ok=True)
            env[variable] = str(directory)
        report["stage"] = "native_activity_gameplay"
        gameplay = run_private([godot, "--headless", "--path", prepared,
            "res://addons/svv_offline/qa/native_activity_gameplay_qa.tscn", "--",
            "--offline-test", "--offline-native-destinations", "--native-activity-gameplay-qa", "--no-native"], 240)
        report["native_activity_gameplay"] = {
            "returncode": gameplay.returncode, "script_errors": gameplay.stdout.count("SCRIPT ERROR:"),
            "diagnostics": diagnostic_locations(gameplay.stdout),
            "markers": [line for line in gameplay.stdout.splitlines() if line.startswith("NATIVE_ACTIVITY_GAMEPLAY_QA ")][-100:],
            "passed": gameplay.returncode == 0 and "SCRIPT ERROR:" not in gameplay.stdout and "NATIVE_ACTIVITY_GAMEPLAY_QA COMPLETE errors=0" in gameplay.stdout,
        }
        if not report["native_activity_gameplay"]["passed"]:
            raise ValueError("Native activity combat/return/build acceptance failed")
        report["stage"] = "native_character_navigation"
        navigation = run_private([godot, "--headless", "--path", prepared,
            "res://addons/svv_offline/qa/class_navigation_qa.tscn", "--", "--offline-test",
            "--class-navigation-qa", "--offline-web-ui-review", "--no-native"], 90)
        report["native_character_navigation"] = {
            "returncode": navigation.returncode,
            "markers": [line for line in navigation.stdout.splitlines() if line.startswith("CLASS_NAV_QA ")],
            "passed": navigation.returncode == 0 and "SCRIPT ERROR:" not in navigation.stdout and "CLASS_NAV_QA COMPLETE errors=0" in navigation.stdout,
        }
        if not report["native_character_navigation"]["passed"]:
            raise ValueError("Native character navigation failed")
        if report.get("native_mvp_card_hook_installed"):
            report["stage"] = "native_mvp_shared_entry"
            for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
                directory = work / "destination-mvp" / suffix
                directory.mkdir(parents=True, exist_ok=True)
                env[variable] = str(directory)
            boss = run_private([godot, "--headless", "--path", prepared,
                "res://addons/svv_offline/qa/offline_mvp_menu_qa.tscn", "--",
                "--offline-test", "--offline-native-destinations", "--offline-mvp-menu-preview",
                "--offline-mvp-abandon-preview", "--no-native"], 180)
            markers = [line for line in boss.stdout.splitlines()
                       if line.startswith(("NATIVE_DESTINATION_QA ", "MVP_MENU_TEST ", "OFFLINE_MVP_MENU_QA SPAWN"))][-70:]
            report["native_mvp_card_probe"] = {
                "returncode": boss.returncode, "script_errors": boss.stdout.count("SCRIPT ERROR:"),
                "diagnostics": diagnostic_locations(boss.stdout), "markers": markers,
                "passed": boss.returncode == 0 and "SCRIPT ERROR:" not in boss.stdout and
                    all("MVP_MENU_TEST PASS " + marker in markers for marker in (
                        "original_hub_not_simulator", "native_world_boss_card_bound",
                        "native_card_opens_local_mvp_picker", "native_boss_spawned",
                        "human_plus_three_party", "native_combat_damage", "abandoned_hunt_returns_to_prontera",
                        "abandoned_hunt_grants_no_mvp_rewards")) and
                    "MVP_MENU_TEST COMPLETE errors=0" in markers,
            }
            if not report["native_mvp_card_probe"]["passed"]:
                raise ValueError("Native MVP shared-entry acceptance failed")
        return
    report["stage"] = "isolated_smoke"
    smoke = run_private([godot, "--headless", "--path", prepared, "--",
                         "--offline-test", "--offline-qa"], 180)
    report["smoke_returncode"] = smoke.returncode
    report["smoke_script_error_count"] = smoke.stdout.count("SCRIPT ERROR:")
    report["smoke_diagnostic_locations"] = diagnostic_locations(smoke.stdout) if smoke.returncode or report["smoke_script_error_count"] else []
    report["smoke_pass_count"] = smoke.stdout.count("OFFLINE_QA PASS ")
    report["smoke_completed"] = "OFFLINE_QA COMPLETE failures=0" in smoke.stdout
    if smoke.returncode or report["smoke_script_error_count"] or not report["smoke_completed"]:
        raise ValueError("Isolated smoke failed")
    report["runtime_smoke_passed"] = True
    wallet_checks = ("QA receipt credits wallet once", "QA wallet credit exact amount",
                     "QA wallet and receipt persist together", "QA reload reward replay blocked",
                     "QA cross MVP credit blocked")
    report["qa_fixture_wallet_credit_verified"] = all(
        "OFFLINE_QA PASS " + label in smoke.stdout for label in wallet_checks)
    if not report["qa_fixture_wallet_credit_verified"]:
        raise ValueError("QA wallet transaction fixture incomplete")
    # Execute independently: one failed gameplay probe must not suppress the other.
    # Fail the overall workflow at the end if either gate fails.
    try:
        menu_runtime_check(work, report, godot, prepared, env, run_private)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        report["menu_qa_passed"] = False
        report["menu_qa_error_type"] = type(error).__name__
    try:
        boss_runtime_check(work, report, godot, prepared, run_private)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        report["boss_qa_error_type"] = type(error).__name__
    report["stage"] = "runtime_acceptance"
    if not report.get("menu_qa_passed") or not report.get("menu_terminal_qa_passed") or not report.get("boss_roster_gate", {}).get("all_six_combat_observed"):
        raise ValueError("Independent runtime QA gate incomplete")
    # Preserve the release and reward gates; this is only QA.

def boss_runtime_check(work, report, godot, prepared, run_private):
    report["stage"] = "native_boss_runtime"
    # Do not reuse the menu profile for the runner itself.
    # The native runner additionally creates a fresh sandbox per MVP.
    boss = run_private([sys.executable, TOOLS / "run-world-boss-map-qa.py",
                        "--godot", godot, "--project", prepared, "--work", work], 1200)
    report["boss_runner_returncode"] = boss.returncode
    artifact = work / "artifacts/WORLD_BOSS_MAP_QA.json"
    if boss.returncode or not artifact.is_file():
        raise ValueError("Native boss report missing")
    result = json.loads(artifact.read_text(encoding="utf-8"))
    report["boss_runtime_summary"] = {
        key: result.get(key) for key in ("status", "damage_reconciliation",
            "native_death_verified", "local_rewards_verified", "local_victory_ledger_verified",
            "local_victory_observation", "terminal_observation",
            "mvp_candidates", "attribution_status")
    }
    report["boss_runtime_summary"]["additional_bosses"] = {
        name: {key: value.get(key) for key in ("status", "visual_change_verified",
               "returncode", "script_error_count", "diagnostic_locations",
               "combat_telemetry", "terminal_observation", "failure_markers")}
        for name, value in result.get("additional_bosses", {}).items()
    }
    report["boss_runtime_summary"]["primary_failure_markers"] = [
        line for line in result.get("evidence", [])
        if line.startswith(("FAIL ", "RESULT ", "BLOCKED", "DENIED", "SPAWN_DIAG "))][:20]
    report["boss_roster_gate"] = evaluate_boss_roster(result)
    if not report["boss_roster_gate"]["all_six_combat_observed"]:
        raise ValueError("Native boss roster incomplete")

def menu_runtime_check(work, report, godot, prepared, env, run_private):
    report["stage"] = "native_menu_runtime"
    # Separate from the smoke and boss QA profiles; no shared test saves.
    for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"),
                             ("XDG_CACHE_HOME", "cache")):
        directory = work / "menu-test-profile" / suffix
        directory.mkdir(parents=True, exist_ok=True)
        env[variable] = str(directory)
    # Observe native death only inside the disposable menu test process.
    # Restore original script bytes before any subsequent QA.
    death_file = prepared / "scripts/core/enemy.gd"
    death_original = death_file.read_bytes()
    instrument = load("run-world-boss-map-qa").instrument_native_death
    death_patched = instrument(death_original.decode("utf-8"))
    report["menu_death_hook_installed"] = death_patched is not None
    env["SVV_WORLD_BOSS_QA_SANDBOX"] = "1"
    terminal = None
    try:
        if death_patched is not None:
            death_file.write_text(death_patched, encoding="utf-8")
        menu = run_private([godot, "--headless", "--path", prepared,
                            "res://addons/svv_offline/qa/offline_mvp_menu_qa.tscn", "--",
                            "--offline-test", "--offline-mvp-menu-preview"], 180)
        if menu.returncode == 0 and death_patched is not None:
            for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"),
                                     ("XDG_CACHE_HOME", "cache")):
                directory = work / "menu-terminal-test-profile" / suffix
                directory.mkdir(parents=True, exist_ok=True)
                env[variable] = str(directory)
            command = [godot, "--headless", "--path", prepared,
                       "res://addons/svv_offline/qa/offline_mvp_menu_qa.tscn", "--",
                       "--offline-test", "--offline-mvp-menu-preview",
                       "--offline-mvp-menu-terminal", "--offline-mvp-wallet-preview"]
            if report.get("repeat_probe_exit_signature_compatible"):
                command.append("--offline-mvp-repeat-preview")
            terminal = run_private(command, 360)
    finally:
        death_file.write_bytes(death_original)
        env.pop("SVV_WORLD_BOSS_QA_SANDBOX", None)
    report["menu_qa_returncode"] = menu.returncode
    report["menu_qa_script_error_count"] = menu.stdout.count("SCRIPT ERROR:")
    report["menu_qa_diagnostics"] = diagnostic_locations(menu.stdout)
    report["menu_qa_markers"] = [line.strip() for line in menu.stdout.splitlines()
                                if line.startswith(("MVP_MENU_TEST ", "OFFLINE_MVP_MENU_QA ", "WORLD_BOSS_MAP_QA SPAWN_DIAG "))][:40]
    report["menu_qa_passed"] = (menu.returncode == 0 and not report["menu_qa_script_error_count"]
                               and "MVP_MENU_TEST COMPLETE errors=0" in report["menu_qa_markers"])
    report["menu_terminal_qa_passed"] = False
    report["menu_victory_ledger_verified"] = False
    report["menu_reward_receipt_verified"] = False
    report["native_reward_credit_verified"] = False
    report["menu_achievement_summary_verified"] = False
    report["menu_repeat_hunt_verified"] = False
    if terminal is not None:
        report["menu_terminal_returncode"] = terminal.returncode
        report["menu_terminal_script_error_count"] = terminal.stdout.count("SCRIPT ERROR:")
        report["menu_terminal_markers"] = [line.strip() for line in terminal.stdout.splitlines()
            if line.startswith(("MVP_MENU_TEST ", "OFFLINE_MVP_MENU_QA HUD_TERMINAL ", "OFFLINE_MVP_MENU_QA RETURN_PRONTERA "))][-90:]
        report["menu_terminal_qa_passed"] = (terminal.returncode == 0 and not report["menu_terminal_script_error_count"]
            and "MVP_MENU_TEST COMPLETE errors=0" in report["menu_terminal_markers"])
        report["menu_victory_ledger_verified"] = (report["menu_terminal_qa_passed"]
            and "MVP_MENU_TEST TERMINAL outcome=victory saved=true replay_blocked=true persisted=true" in report["menu_terminal_markers"])
        report["menu_reward_receipt_verified"] = (report["menu_victory_ledger_verified"]
            and "MVP_MENU_TEST PASS single_reward_receipt_persisted" in report["menu_terminal_markers"])
        report["native_reward_credit_verified"] = (report["menu_reward_receipt_verified"] and all(
            "MVP_MENU_TEST PASS " + label in report["menu_terminal_markers"] for label in (
                "menu_wallet_exact_credit", "menu_wallet_replay_blocked_and_persisted", "menu_wallet_reload_replay_blocked")))
        report["menu_achievement_summary_verified"] = (report["native_reward_credit_verified"] and
            "MVP_MENU_TEST PASS menu_achievement_summary_after_reload" in report["menu_terminal_markers"])
        report["menu_repeat_hunt_verified"] = (report["menu_achievement_summary_verified"] and all(
            "MVP_MENU_TEST PASS " + label in report["menu_terminal_markers"] for label in (
                "repeat_return_button_visible", "repeat_native_return_to_prontera", "repeat_first_victory_unchanged", "repeat_menu_reopens",
                "repeat_second_mvp_spawn", "repeat_new_session_and_party", "repeat_no_extra_victory_on_spawn", "repeat_second_mvp_combat")))
    # Do not equate smoke or native combat with full compatibility or release approval.

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "work/upstream-direct-preflight.json")
    parser.add_argument("--runtime", action="store_true", help="Run isolated Godot QA after source preflight")
    parser.add_argument("--destinations-only", action="store_true", help="Isolated native nearQ menu discovery and toolbar probe")
    parser.add_argument("--upstream-candidate", action="store_true", help="Apply the independently pinned 0.2.13 patch to direct 0.2.11 base only")
    parser.add_argument("--localization-only", action="store_true", help="Compare pinned 0.2.11 and 0.2.13 catalogs; no gameplay/export")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    if args.localization_only and (not args.upstream_candidate or args.runtime or args.destinations_only):
        parser.error("--localization-only requires --upstream-candidate and no runtime mode")
    report = {"version": "0.2.11", "stage": "initial", "candidate_hash_matched": False,
              "direct_recovery_passed": False, "offline_patch_preflight_passed": False,
              "addon_install_preflight_passed": False, "runtime_compatibility_verified": False,
              "approved_for_build": False, "old_patch_applied": False, "exported": False}
    root = ROOT / "work"
    root.mkdir(exist_ok=True)
    try:
        with tempfile.TemporaryDirectory(prefix="upstream-direct-", dir=root) as folder:
            preflight(Path(folder), report, runtime=args.runtime, destinations_only=args.destinations_only,
                      upstream_candidate=args.upstream_candidate, localization_only=args.localization_only)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        report["error_type"] = type(error).__name__
        # Fixed stages and types only; no recovered code/credentials or signed URLs.
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({k: v for k, v in report.items() if k not in ("native_world_boss_contract", "native_world_boss_flow")}))
    if report["stage"] != "complete":
        raise SystemExit(1)

if __name__ == "__main__":
    main()
