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

# Outgoing attribution audit: only parameter indices, fixed categories and
# source method names. Never publish recovered argument expressions/defaults.
OUTGOING_CALL = re.compile(r"(?<![\w.])(?:(?P<receiver>[A-Za-z_]\w*)\s*\.\s*)?damage_enemy\s*\(")
TYPED = re.compile(r"^\s*([A-Za-z_]\w*)\s*(?::\s*([A-Za-z_]\w*)(?:\[[^\]]+\])?)?\s*(?::?\s*=\s*(.*))?\s*$", re.S)
KNOWN_TYPES = {"Player","Enemy","World","Variant","Node","Node3D","Object","String","StringName","float","int","bool","Vector2","Vector3","Array","Dictionary"}

def split_arguments(masked, start, limit=4000):
    """Balanced argument spans; return None for malformed/truncated calls."""
    stack = ["("]
    spans, begin = [], start
    pairs = {")":"(", "]":"[", "}":"{"}
    for index in range(start, min(len(masked), start+limit)):
        ch = masked[index]
        if ch in "([{":
            stack.append(ch)
        elif ch in ")]}":
            if not stack or stack[-1] != pairs[ch]:
                return None
            stack.pop()
            if not stack:
                if spans or masked[begin:index].strip() or index > begin:
                    spans.append((begin,index))
                return spans, index+1
        elif ch == "," and len(stack)==1:
            spans.append((begin,index))
            begin=index+1
    return None

def outgoing_methods(source, api):
    masked = api._masked_gd_code(source)
    # Named nested lambdas are not independent class methods.
    headers = list(re.finditer(r"(?m)^(?:static[ \t]+)?func[ \t]+([A-Za-z_]\w*)[ \t]*\(",masked))
    for i, header in enumerate(headers):
        parsed = split_arguments(masked, header.end())
        if parsed is None:
            continue
        spans, stop = parsed
        end = headers[i+1].start() if i+1<len(headers) else len(masked)
        colon = re.search(r"(?:\s*->\s*[\w.\[\], ]+)?[ \t]*:[ \t]*\n", masked[stop:min(stop+240,end)])
        if not colon:
            continue
        params = []
        for first,last in spans:
            raw = source[first:last].strip()
            if not raw:
                continue
            match = TYPED.fullmatch(raw)
            if not match:
                params.append(("", "unknown", "unknown"))
                continue
            name, declared, default = match.groups()
            # Inferred/defaulted declarations retain names internally only.
            kind = declared if declared in KNOWN_TYPES else ("other_type" if declared else "untyped")
            default_kind = ("required" if default is None else
                "null" if default.strip()=="null" else
                "boolean" if default.strip() in ("true","false") else
                "number" if re.fullmatch(r"-?\d+(?:\.\d+)?",default.strip()) else
                "string" if default.lstrip().startswith(("'",'"')) else
                "expression")
            params.append((name,kind,default_kind))
        start=stop+colon.end()
        # Exclude subsequent class-level declarations from this body.
        tail=re.search(r"(?m)^(?:@|(?:var|const|signal|class|enum|extends|class_name|static)\b)",masked[start:end])
        if tail:
            end=start+tail.start()
        yield header.group(1), params, start, end, masked

def classify_argument(raw, masked, params):
    raw, masked = raw.strip(), masked.strip()
    for i,(name,kind,_) in enumerate(params):
        if name and masked==name:
            return {"shape":"parameter","index":i,"type":kind}
    if masked=="self":
        return {"shape":"self"}
    if masked=="null":
        return {"shape":"null"}
    if masked in ("true","false"):
        return {"shape":"boolean"}
    if re.fullmatch(r"-?\d+(?:\.\d+)?",masked):
        return {"shape":"number"}
    if not masked and raw.startswith(("'",'"')):
        return {"shape":"string"}
    if re.fullmatch(r"[A-Za-z_]\w*",masked):
        return {"shape":"local_or_member"}
    for i,(name,kind,_) in enumerate(params):
        if name and re.match(r"^"+re.escape(name)+r"\s*\.",masked):
            return {"shape":"parameter_member","index":i,"type":kind}
    return {"shape":"expression"}

def outgoing_routes(source, api):
    calls, declaration = [], None
    for name,params,start,end,masked in outgoing_methods(source,api):
        if name=="damage_enemy":
            # Source argument identity must be confirmed in the actual native
            # call graph; a nullable parameter alone does not establish it.
            body = masked[start:end]
            declaration = [{"index":i,"type":kind,"default":default,
                "checked_player":bool(p and re.search(r"\b"+re.escape(p)+r"\s+is\s+Player\b",body)),
                "checked_enemy":bool(p and re.search(r"\b"+re.escape(p)+r"\s+is\s+Enemy\b",body)),
                "references":len(re.findall(r"\b"+re.escape(p)+r"\b",body)) if p else 0}
                for i,(p,kind,default) in enumerate(params)]
        for call in OUTGOING_CALL.finditer(masked,start,end):
            parsed=split_arguments(masked,call.end())
            if parsed is None:
                continue
            spans, stop = parsed
            if stop>end:
                continue
            arguments=[classify_argument(source[a:b],masked[a:b],params) for a,b in spans]
            row={"caller":name,
                 "receiver":"qualified" if call.group("receiver") else "direct",
                 "arguments":arguments,
                 "typed_player_parameters":[i for i,(_,kind,_) in enumerate(params) if kind=="Player"],
                 "typed_enemy_parameters":[i for i,(_,kind,_) in enumerate(params) if kind=="Enemy"],
                 "call_in_await_line":bool(re.search(r"\bawait\b",masked[max(start,masked.rfind("\n",start,call.start())+1):call.start()])),
                 "source_forwarded":any(arg.get("shape")=="parameter" and arg.get("type")=="Player" for arg in arguments)}
            if row not in calls:
                calls.append(row)
    return {"damage_enemy_parameters":declaration,
            "distinct_call_shapes":len(calls),
            "calls":calls[:80],
            "truncated":len(calls)>80}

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
        report["outgoing_routes"] = {}
        # Bounded audit of gameplay scripts only. Keep counts/signature
        # metadata for routes with real damage_enemy calls, no source bodies.
        for folder in ("scripts/core","scripts/skills"):
            directory=recovered/folder
            if not directory.is_dir():
                continue
            for path in sorted(directory.rglob("*.gd"))[:200]:
                if path.stat().st_size > 4*1024*1024:
                    continue
                source=path.read_text(encoding="utf-8",errors="replace")
                if "damage_enemy" not in source:
                    continue
                routes=outgoing_routes(source,api)
                if routes["distinct_call_shapes"] or routes["damage_enemy_parameters"] is not None:
                    report["outgoing_routes"][path.relative_to(recovered).as_posix()]=routes
        (ROOT/"work/wave46-combat-contract.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
        print("W46_COMBAT_CONTRACT "+json.dumps(report,ensure_ascii=True),flush=True)
if __name__ == "__main__":
    main()
