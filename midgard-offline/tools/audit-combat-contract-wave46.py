"""Inspect only bounded combat API contract metadata from the pinned recovered PCK."""
from pathlib import Path
import hashlib
import importlib.util
import json
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
METHODS = {
    "scripts/core/main.gd": ("damage_enemy","damage_player","damage_hero","hurt_player","hurt_hero"),
    "scripts/core/player.gd": ("hurt","take_damage","damage","revive"),
    "scripts/core/enemy.gd": ("hurt","attack","_attack","take_damage"),
}

def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-","_"), ROOT / "tools" / (name+".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

def inspect(source, wanted, api):
    result = {}
    signatures = api.api_signatures(source, wanted)
    for name, signature in signatures.items():
        match = re.search(r"(?ms)^func " + re.escape(name) + r"\([^\n]*\)(?:\s*->\s*[\w.]+)?[ \t]*:\s*\n(.*?)(?=^func |^static func |\Z)",source)
        body = match.group(1) if match else ""
        params = [value.split(":")[0].strip() for value in signature["parameters"] if not value.startswith("<")]
        calls = re.findall(r"\.hurt\(\s*([A-Za-z_]\w*)(?=\s*[,)\n])",body)
        result[name] = {"signature":signature,
                        "body_header_matched":bool(match),
                        "hurt_calls":len(re.findall(r"\.hurt\s*\(",body)),
                        "bare_first_hurt_arguments":len(calls),
                        "hurt_argument_parameter_indices":[params.index(arg) if arg in params else -1 for arg in calls],
                        "hp_debits":len(re.findall(r"(?m)^[ \t]+(?:self\.)?hp\s*(?:-=|=\s*(?:maxf?\s*\([^,\n]+,\s*)?(?:self\.)?hp\s*-)",body)),
                        "parameter_player_checks":[i for i,p in enumerate(params) if re.search(r"\b"+re.escape(p)+r"\s+is\s+Player\b",body)],
                        "parameter_enemy_checks":[i for i,p in enumerate(params) if re.search(r"\b"+re.escape(p)+r"\s+is\s+Enemy\b",body)]}
    return result

def main():
    cloud = load("cloud-build-original")
    api = load("audit-world-boss-maps")
    pck = ROOT / "work/pinned-input/source-0213.pck"
    pin = json.loads((ROOT/"review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"]
    if pck.stat().st_size != pin["size"] or cloud.digest(pck) != pin["sha256"]:
        raise ValueError("Combat audit input mismatch")
    cfg = json.loads((ROOT/"config/cloud-tools.json").read_text())
    with tempfile.TemporaryDirectory(prefix="wave46-combat-audit-",dir=ROOT/"work") as temp:
        work = Path(temp)
        archive = cloud.download(cfg["gdre_linux"],work/"gdre.zip")
        cloud.extract_safe(archive,work/"gdre")
        gdre = cloud.executable(work/"gdre","gdre")
        recovered = work/"recovered"
        subprocess.run([str(gdre),"--headless","--recover="+str(pck),"--output="+str(recovered),"--exclude=res://eos/credentials.cfg"],check=True,timeout=600,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        report = {"source_hash_matched":True,"scope":"allowlisted method signatures and aggregate counts only","files":{}}
        for path,wanted in METHODS.items():
            file = recovered/path
            report["files"][path] = inspect(file.read_text(encoding="utf-8"),wanted,api) if file.is_file() else {"missing":True}
        (ROOT/"work/wave46-combat-contract.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
        print("W46_COMBAT_CONTRACT "+json.dumps(report,ensure_ascii=True),flush=True)
if __name__ == "__main__":
    main()
