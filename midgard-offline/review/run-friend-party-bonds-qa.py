"""Exercise only authored W46 Party bond rules using the pinned Godot engine."""
from pathlib import Path
import importlib.util
import json
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    spec = importlib.util.spec_from_file_location("cloud_build", ROOT / "tools/cloud-build-original.py")
    cloud = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cloud)
    cfg = json.loads((ROOT / "config/cloud-tools.json").read_text(encoding="utf-8"))
    work = ROOT / "work"
    work.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="wave46-party-rules-", dir=work) as temp:
        private = Path(temp)
        archive = cloud.download(cfg["godot_linux"], private / "godot.zip")
        cloud.extract_safe(archive, private / "godot")
        godot = cloud.executable(private / "godot", "godot")
        version = subprocess.check_output([str(godot), "--version"], text=True, timeout=30).strip()
        if not version.startswith(cfg["godot_version"] + "."):
            raise ValueError("Unexpected Godot version")
        fixture = private / "fixture"
        fixture.mkdir()
        (fixture / "project.godot").write_text('[application]\nconfig/name="Wave46 isolated Party rules"\n', encoding="utf-8")
        shutil.copyfile(ROOT / "original-addons/friend_bonds.gd", fixture / "friend_bonds.gd")
        shutil.copyfile(ROOT / "original-addons/friend_encounter_catalog.gd", fixture / "friend_encounter_catalog.gd")
        shutil.copyfile(ROOT / "original-addons/friend_mira_quest.gd", fixture / "friend_mira_quest.gd")
        shutil.copyfile(ROOT / "original-addons/friend_party_bonds.gd", fixture / "friend_party_bonds.gd")
        shutil.copyfile(ROOT / "original-addons/friend_story8.gd", fixture / "friend_story8.gd")
        shutil.copyfile(ROOT / "review/friend-party-bonds-qa.gd", fixture / "qa.gd")
        proc = subprocess.run([str(godot), "--headless", "--path", str(fixture),
                               "--script", "res://qa.gd"], capture_output=True, text=True, timeout=90)
        print(proc.stdout, end="")
        print(proc.stderr, end="")
        markers = re.findall(r"(?m)^PARTY_BONDS_QA (PASS|FAIL) ", proc.stdout)
        complete = re.search(r"(?m)^PARTY_BONDS_QA COMPLETE checks=(\d+) errors=0$", proc.stdout)
        if proc.returncode or not complete or int(complete.group(1)) != len(markers) or len(markers) < 30 or "FAIL" in markers or "SCRIPT ERROR:" in proc.stderr:
            raise SystemExit("Wave 46 isolated Party rules QA failed")
        report = {"scope": "isolated authored Godot rules fixture; not game runtime",
                  "engine": version, "checks": len(markers), "passed": True}
        (work / "wave46-party-bonds-qa.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(report))


if __name__ == "__main__":
    main()
