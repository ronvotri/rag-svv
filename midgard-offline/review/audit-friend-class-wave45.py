"""Bounded source metadata audit; never export recovered game source/assets."""
from pathlib import Path
import importlib.util
import json
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REVIEW = Path(__file__).resolve().parent
TARGET_MAPS = ("prontera", "orc", "pyramid", "mjolnir", "turtle", "niflheim")
TARGET_JOBS = ("novice", "swordsman", "merchant", "thief", "gunslinger", "taekwon", "ninja")
KEY = re.compile(r'^\s*(?:"([A-Za-z0-9_-]+)"|([A-Za-z_]\w*))\s*[:=]')
DECLARATION = re.compile(r'(?m)^(?:const|(?:static )?var)\s+([A-Za-z_]\w*)\s*(?::[^=\n]*)?=\s*([{\[])')
METHOD = re.compile(r"(?m)^(?:static )?func\s+([A-Za-z_]\w*)\s*\(([^\n]*)\)[^\n]*:\s*$")
NOVICE = re.compile(r"\b(?:novice|novice_[mf]|super_novice|supernovice|beginner|trainee)\b", re.I)
REDACT = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')


def load(path):
    spec = importlib.util.spec_from_file_location(path.stem.replace("-", "_"), path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def tables(source, names):
    parser = load(REVIEW / "audit-friend-map-wave45.py")
    result = {}
    for match in DECLARATION.finditer(source):
        name, kind = match.groups()
        if name not in names or kind != "{":
            continue
        rows = {}
        for entry in parser.parts(source, match.start(2)):
            entry = re.sub(r"(?m)^\s*#[^\n]*\n", "", entry).strip()
            key = KEY.match(entry)
            if key:
                rows[key.group(1) or key.group(2)] = entry[key.end():].strip()
        result[name] = rows
    return result


def field(entry, name):
    match = re.search(r'(?:"' + re.escape(name) + r'"|\b' + re.escape(name) + r')\s*[:=]\s*("(?:\\.|[^"\\])*"|[A-Za-z0-9_.-]+)', entry)
    if not match:
        return None
    value = match.group(1)
    if value.startswith('"'):
        try:
            value = json.loads(value)
        except ValueError:
            return None
    return str(value)[:90]


def class_stage_metadata(source):
    data = tables(source, {"CLASSES", "STAGES", "MONSTERS", "MVP", "MVPS"})
    classes = data.get("CLASSES", {})
    monsters = data.get("MONSTERS", {})
    stages = data.get("STAGES", {})
    # Scan only the actual spawns container, not arbitrary nearby labels.
    parser = load(REVIEW / "audit-friend-map-wave45.py")
    result = {}
    for key in TARGET_MAPS:
        entry = stages.get(key, "")
        ids = []
        boss_ids = []
        for name in ("spawns", "boss", "bosses", "mvp", "mvps", "miniboss"):
            m = re.search(r'(?:"' + name + r'"|\b' + name + r')\s*[:=]\s*([\[{])', entry)
            values = []
            if m:
                values = re.findall(r'"([A-Za-z0-9_-]+)"', ",".join(parser.parts(entry, m.start(1))))
            else:
                v = field(entry, name)
                if v:
                    values = [v]
            for value in values:
                if value in monsters:
                    bucket = ids if name == "spawns" else boss_ids
                    if value not in bucket:
                        bucket.append(value)
        result[key] = {"map":field(entry, "map"), "unlock":field(entry, "unlock"),
                       "spawn_monsters":ids, "boss_candidates":boss_ids,
                       "monster_stats":{mid:{"hp":field(monsters[mid],"hp") or field(monsters[mid],"max_hp"),
                                             "dummy":field(monsters[mid],"dummy"),
                                             "boss":field(monsters[mid],"boss"),
                                             "mvp":field(monsters[mid],"mvp")}
                                        for mid in ids + boss_ids}}
    return {"class_keys":sorted(classes), "class_table_found":"CLASSES" in data,
            "remaining_jobs":{key:{"present":key in classes,
                                    "body":field(classes.get(key,""),"body"),
                                    "weapon":field(classes.get(key,""),"weapon"),
                                    "sprite":field(classes.get(key,""),"sprite")}
                              for key in TARGET_JOBS},
            "stages":result, "monster_table_found":"MONSTERS" in data,
            "stage_table_found":"STAGES" in data}


def method_shapes(source, allow):
    headers = list(METHOD.finditer(source))
    rows = []
    for i, header in enumerate(headers):
        name = header.group(1)
        end = headers[i+1].start() if i+1 < len(headers) else len(source)
        body = source[header.end():end]
        if name not in allow and not NOVICE.search(body):
            continue
        hits = []
        for n,line in enumerate(body.splitlines(),1):
            if NOVICE.search(line) or re.search(r'\b(?:CLASSES|class_id|_add_party_hero|setup|body|appearance|styled_character|BotHero|find_point_around|is_walkable)\b',line):
                # Only the literal IDs needed for novice classification are
                # retained. Other source strings are redacted.
                safe = REDACT.sub(lambda m:m.group(0) if NOVICE.fullmatch(m.group(0)[1:-1]) else '"<literal>"',line)
                hits.append({"line":n,"shape":safe.strip()[:180]})
        rows.append({"method":name,"parameters":re.findall(r"(?:^|,)\s*([A-Za-z_]\w*)\s*(?::\s*([A-Za-z_]\w*))?",header.group(2)),
                     "novice_reference":bool(NOVICE.search(body)),"shapes":hits[:14]})
    return rows[:24]


def main():
    cloud = load(ROOT / "tools/cloud-build-original.py")
    index = load(ROOT / "tools/inspect_pck.py")
    cfg = json.loads((ROOT / "config/cloud-tools.json").read_text())
    pck = ROOT / "work/pinned-input/source-0213.pck"
    pin = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"]
    if pck.stat().st_size != pin["size"] or cloud.digest(pck) != pin["sha256"]:
        raise ValueError("Pinned input mismatch")
    inventory = index.inspect(pck)
    if inventory["sha256"] != pin["sha256"]:
        raise ValueError("Inventory hash mismatch")
    paths = {str(e["path"]).removeprefix("res://") for e in inventory["entries"]}
    assets = sorted(p for p in paths if p.startswith("assets/ro/sprites/") and re.search(r"(?:novice|beginner)",Path(p).stem,re.I))
    scripts = [p for p in ("scripts/autoload/game_data.gdc", "scripts/core/player.gdc", "scripts/core/main.gdc", "scripts/autoload/ro_assets.gdc") if p in paths]
    scripts += sorted(p for p in paths if p.startswith("scripts/") and p.endswith(".gdc") and re.search(r"novice|hero_input", Path(p).stem,re.I) and p not in scripts)[:4]
    report = {"source_hash_matched":True,"scope":"bounded native class/spawn/Novice source metadata; no gameplay proof",
              "novice_asset_count":len(assets),"novice_assets":assets[:70],"scripts":[],"metadata":{}}
    with tempfile.TemporaryDirectory(prefix="wave45-class-",dir=ROOT / "work") as temp:
        work = Path(temp)
        archive = cloud.download(cfg["gdre_linux"], work / "gdre.zip")
        cloud.extract_safe(archive,work / "gdre")
        gdre = cloud.executable(work / "gdre","gdre")
        for i,resource in enumerate(scripts):
            directory = work / ("part-" + str(i))
            subprocess.run([str(gdre),"--headless","--recover="+str(pck),"--output="+str(directory),"--include=res://"+resource],
                           check=True,timeout=150,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            script = directory / Path(resource).with_suffix(".gd")
            if not script.is_file():
                report["scripts"].append({"path":resource,"status":"unavailable"})
                continue
            source = script.read_text(encoding="utf-8",errors="replace")
            if resource.endswith("/game_data.gdc"):
                report["metadata"] = class_stage_metadata(source)
            report["scripts"].append({"path":resource,"status":"inspected","methods":method_shapes(source,{"setup","_add_party_hero","styled_character","start_run","profile_of","get_class","class_data","_build_visual"})})
    path = ROOT / "work/wave45-class-audit.json"
    path.write_text(json.dumps(report,indent=2,ensure_ascii=False)+"\n")
    print("W45_CLASS_AUDIT "+json.dumps(report,ensure_ascii=False),flush=True)
    if not report["metadata"].get("class_table_found") or not report["metadata"].get("stage_table_found"):
        raise ValueError("Native table contract unresolved; do not infer class IDs")


if __name__ == "__main__":
    main()
