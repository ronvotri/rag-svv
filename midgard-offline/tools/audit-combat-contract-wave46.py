"""Inspect only bounded combat API contract metadata from the pinned recovered PCK."""
from pathlib import Path
import hashlib
import importlib.util
import json
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# Only these combat-related scripts are inspected. Do not publish bodies,
# recovered files, assets, credentials or arbitrary literal values.
METHODS = {
    "scripts/core/main.gd": ("damage_enemy","damage_player","damage_hero","hurt_player","hurt_hero"),
    "scripts/core/player.gd": ("hurt","take_damage","damage","revive"),
    "scripts/core/enemy.gd": ("hurt","attack","_attack","take_damage"),
    "scripts/core/boss_brain.gd": (),
    "scripts/core/hero_input.gd": (),
    "scripts/autoload/save.gd": ("stage_unlocked","stage_cleared","clear_stage","record_clear"),
}
RELEVANT_NAME = re.compile(r"hurt|damage|attack|hit|dodge|evade|stun|slow|knock|reviv|target|debuff|status|guard|cast|push|move|velocity|stage.*(?:unlock|clear)|(?:unlock|clear).*stage",re.I)
HEADER = re.compile(r"(?m)^[ \t]*(?:static[ \t]+)?func[ \t]+([A-Za-z_]\w*)[ \t]*\(")
HP_DEBIT = re.compile(r"(?m)^[ \t]+(?:self\.)?hp\s*(?:-=|=\s*(?:maxf?\s*\([^,\n]+,\s*)?(?:self\.)?hp\s*-)")
HP_WRITE = re.compile(r"(?m)^[ \t]+(?:self\.)?hp\s*(?:[-+*/]?=)(?!=)")
HURT_CALL = re.compile(r"\b([A-Za-z_]\w*)\s*\.\s*(hurt|take_damage|damage|apply_damage|receive_damage|receive_hit|take_hit)\s*\(")

def method_blocks(source, api):
    # Godot recovery may output multiline/defaulted function declarations.
    # Scan balanced declarations rather than assuming a single line.
    masked = api._masked_gd_code(source)
    matches = list(HEADER.finditer(masked))
    for index, match in enumerate(matches):
        depth = 1
        stop = match.end()
        while stop < min(len(masked),match.end()+2400) and depth:
            ch = masked[stop]
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            stop += 1
        if depth:
            continue
        end = matches[index+1].start() if index+1<len(matches) else len(masked)
        colon = re.search(r"(?:\s*->\s*[\w.\[\], ]+)?[ \t]*:[ \t]*\n",masked[stop:min(end,stop+240)])
        if not colon:
            continue
        yield match.group(1), masked[stop+colon.end():end]

def call_contracts(body,params):
    result = []
    for call in list(HURT_CALL.finditer(body))[:20]:
        receiver, method = call.groups()
        start = call.end()
        current = start
        depth = 1
        pieces = []
        while current < min(len(body),start+2400) and depth:
            ch = body[current]
            if ch in "([{":
                depth += 1
            elif ch in ")]}":
                depth -= 1
            if (ch == "," and depth == 1) or depth == 0:
                pieces.append(body[start:current].strip())
                start = current+1
            current += 1
        if depth:
            continue
        result.append({"method":method,
                       "receiver_parameter_index":params.index(receiver) if receiver in params else -1,
                       "argument_count":len(pieces) if pieces!=[""] else 0,
                       "argument_parameter_indices":[params.index(p) if p in params else -1 for p in pieces],
                       "first_argument_shape":"identifier" if pieces and re.fullmatch(r"[A-Za-z_]\w*",pieces[0]) else "expression"})
    return result

def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-","_"), ROOT / "tools" / (name+".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

def inspect(source, wanted, api):
    blocks = dict(method_blocks(source,api))
    names = list(dict.fromkeys([*wanted, *(name for name,body in blocks.items()
             if RELEVANT_NAME.search(name) or HP_DEBIT.search(body) or HURT_CALL.search(body))]))[:80]
    signatures = api.api_signatures(source, tuple(names))
    result = {}
    for name, signature in signatures.items():
        body = blocks.get(name,"")
        params = [value.split(":")[0].strip() if not value.startswith("<") else ""
                  for value in signature["parameters"]]
        # Keep raw bodies out of artifacts; only report presence of an
        # allowlisted status key in recognized calls or comparisons.
        result[name] = {"signature":signature,
                        "body_header_matched":name in blocks,
                        "hp_debits":len(HP_DEBIT.findall(body)),
                        "hp_writes":len(HP_WRITE.findall(body)),
                        "combat_calls":call_contracts(body,params),
                        "parameter_player_checks":[i for i,p in enumerate(params) if p and re.search(r"\b"+re.escape(p)+r"\s+is\s+Player\b",body)],
                        "parameter_enemy_checks":[i for i,p in enumerate(params) if p and re.search(r"\b"+re.escape(p)+r"\s+is\s+Enemy\b",body)],
                        "control_calls":{label:len(re.findall(pattern,body)) for label,pattern in {
                            "status":r"\b(?:apply_status|add_status|set_status)\s*\(",
                            "knockback":r"\b(?:knockback|knock_back|apply_knockback)\s*\(",
                            "target":r"\b(?:set_target|change_target|retarget)\s*\(",
                            "velocity_write":r"\bvelocity\s*(?:=|\+=|-=)",
                        }.items()}}
    known_statuses = ("stun","slow","freeze","blind","silence","sleep","root","poison")
    result["_stage_progress_calls"] = {name: sorted(set(re.findall(r"\bSave\.([A-Za-z_]\w*)\s*\(", blocks.get(name,"")))) for name in ("is_stage_unlocked","_end_run","start_run") if name in blocks}
    result["_status_key_evidence"] = {
        key: {"literal_calls":len(re.findall(r'\b(?:apply_status|set_status)\s*\([^;\n]*?["\']' + key + r'["\']\s*,',source)),
              "kind_comparisons":len(re.findall(r'\bkind\s*(?:==|!=)\s*["\']' + key + r'["\']',source))}
        for key in known_statuses
    }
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
