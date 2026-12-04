"""Run real Godot Controls and read-only journal rules in a small fixture."""
from pathlib import Path
import importlib.util
import json
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    spec = importlib.util.spec_from_file_location("cloud", ROOT / "tools/cloud-build-original.py")
    cloud = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cloud)
    cfg = json.loads((ROOT / "config/cloud-tools.json").read_text())
    work = ROOT / "work"
    work.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="wave45-journal-", dir=work) as temp:
        directory = Path(temp)
        archive = cloud.download(cfg["godot_linux"], directory / "godot.zip")
        cloud.extract_safe(archive, directory / "godot")
        godot = cloud.executable(directory / "godot", "godot")
        version = subprocess.check_output([str(godot), "--version"], text=True, timeout=30).strip()
        if not version.startswith(cfg["godot_version"] + "."):
            raise ValueError("Godot version changed")
        fixture = directory / "fixture"
        fixture.mkdir()
        (fixture / "project.godot").write_text(
            '[application]\nconfig/name="Wave45 journal fixture"\n[display]\nwindow/size/viewport_width=390\nwindow/size/viewport_height=700\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8")
        for name in ("friend_bonds", "friend_party_bonds", "friend_story4", "friend_story8", "friend_support6", "friend_encounter_catalog", "friend_mira_quest", "friend_journal", "friend_elowen_quest", "friend_encounter_scheduler", "friend_eira_quest", "friend_lumi_quest", "friend_nao_quest", "friend_nao_escort_tracker", "friend_alden_quest", "friend_alden_defense_tracker", "friend_mino_quest", "friend_quest_guard", "friend_riku_quest", "friend_cole_quest", "friend_cole_clock", "friend_haneul_quest", "friend_haneul_reaction", "friend_kira_quest", "friend_kira_intel_tracker"):
            shutil.copyfile(ROOT / "original-addons" / (name + ".gd"), fixture / (name + ".gd"))
        shutil.copyfile(ROOT / "review/friend-journal-fixture-qa.gd", fixture / "qa.gd")
        result = subprocess.run([str(godot), "--headless", "--path", str(fixture), "--script", "res://qa.gd"],
                                capture_output=True, text=True, timeout=75)
        print(result.stdout, end="")
        print(result.stderr, end="")
        complete = re.search(r"(?m)^W45_JOURNAL_QA COMPLETE checks=(\d+) errors=0$", result.stdout)
        checks = re.findall(r"(?m)^W45_JOURNAL_QA (PASS|FAIL) ", result.stdout)
        if result.returncode or "SCRIPT ERROR:" in result.stderr or not complete or int(complete.group(1)) != len(checks) or len(checks) < 24 or "FAIL" in checks:
            raise ValueError("Journal rules/control acceptance failed")
        report = {"scope": "isolated authored Godot controls and read-only journal model; no native modal playtest",
                  "engine": version, "checks": len(checks), "passed": True, "deployed": False}
        (work / "wave45-journal-qa.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(report))


if __name__ == "__main__":
    main()
