"""Read bounded pet/Doram API contracts from the existing pinned client.
No pet asset extraction, raw source upload, or game/save modification.
"""
from pathlib import Path
import importlib.util
import json
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
HEADER = re.compile(r"(?m)^(?:static )?func\s+([A-Za-z_]\w*)\s*\(([^\n]*)\)[^\n]*:\s*$")
STRING = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')
PET = re.compile(r"(?:pet|doram|summon|companion|taming|tame|hatch|egg)", re.I)
CORE = ("scripts/autoload/game_data.gdc", "scripts/autoload/save.gdc",
        "scripts/core/main.gdc", "scripts/core/player.gdc",
        "scripts/core/run_save.gdc", "scripts/ui/menus.gdc")


def load(name):
    path = ROOT / "tools" / (name + ".py")
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def candidates(entries):
    indexed = {str(row.get("path", "")).removeprefix("res://") for row in entries}
    direct = sorted(path for path in indexed if path.startswith("scripts/") and path.endswith(".gdc")
                    and PET.search(Path(path).stem))
    core = [path for path in CORE if path in indexed and path not in direct]
    return (direct + core)[:16]


def audit_script(source):
    """Only API identifiers, argument types, redacted bounded call shapes."""
    headers = list(HEADER.finditer(source))
    methods = []
    for index, header in enumerate(headers):
        name = header.group(1)
        end = headers[index + 1].start() if index + 1 < len(headers) else len(source)
        body = STRING.sub('"<literal>"', source[header.end():end])
        hits = []
        for offset, line in enumerate(body.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            if PET.search(line):
                hits.append({"offset":offset, "shape":line.strip()[:180]})
        if not PET.search(name) and not hits:
            continue
        args = re.findall(r"(?:^|,)\s*([A-Za-z_]\w*)\s*(?::\s*([A-Za-z_]\w*))?", header.group(2))
        methods.append({"method":name, "parameters":[{"name":n,"type":t} for n,t in args], "hits":hits[:15]})
    declarations = []
    for line in source.splitlines():
        m = re.match(r"^(?:const|(?:static )?var|signal)\s+([A-Za-z_]\w*)", line)
        if m and PET.search(m.group(1)):
            declarations.append(m.group(1))
    return {"declarations":declarations[:60], "methods":methods[:35]}


def main():
    cloud = load("cloud-build-original")
    index = load("inspect_pck")
    cfg = json.loads((ROOT / "config/cloud-tools.json").read_text())
    pck = ROOT / "work/pinned-input/source-0213.pck"
    pin = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"]
    if pck.stat().st_size != pin["size"] or cloud.digest(pck) != pin["sha256"]:
        raise ValueError("Pinned input mismatch")
    inventory = index.inspect(pck)
    if inventory["sha256"] != pin["sha256"]:
        raise ValueError("Inventory hash mismatch")
    paths = candidates(inventory["entries"])
    assets = sorted({str(row["path"]).removeprefix("res://") for row in inventory["entries"]
                     if str(row["path"]).removeprefix("res://").startswith("assets/")
                     and re.search(r"(?:doram|summoner)", Path(row["path"]).stem, re.I)})
    report = {"scope":"static pet/Doram method and asset-name inventory; no runtime proof",
              "source_hash_matched":True,"scripts":[], "doram_asset_candidates":assets[:80],
              "doram_asset_count":len(assets),"native_pet_adapter_enabled":False}
    with tempfile.TemporaryDirectory(prefix="wave45-pet-audit-", dir=ROOT / "work") as temp:
        work = Path(temp)
        archive = cloud.download(cfg["gdre_linux"], work / "gdre.zip")
        cloud.extract_safe(archive, work / "gdre")
        gdre = cloud.executable(work / "gdre", "gdre")
        for number, resource in enumerate(paths):
            directory = work / ("part-" + str(number))
            try:
                subprocess.run([str(gdre), "--headless", "--recover=" + str(pck),
                                "--output=" + str(directory), "--include=res://" + resource],
                               check=True, timeout=100, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                script = directory / Path(resource).with_suffix(".gd")
                if not script.is_file():
                    report["scripts"].append({"path":resource,"status":"unavailable"})
                    continue
                result = audit_script(script.read_text(encoding="utf-8", errors="replace"))
                report["scripts"].append({"path":resource, "status":"inspected", **result})
            except (subprocess.SubprocessError, OSError):
                report["scripts"].append({"path":resource,"status":"bounded_recovery_failed"})
    (ROOT / "work/wave45-pet-audit.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    # Print safe API evidence for follow-up without exposing original source.
    print("W45_PET_AUDIT " + json.dumps(report, ensure_ascii=False), flush=True)
    if not any(row.get("methods") or row.get("declarations") for row in report["scripts"]):
        raise ValueError("Native pet contract not located; do not guess pet API")


if __name__ == "__main__":
    main()
