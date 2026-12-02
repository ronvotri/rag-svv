"""Bounded source contract audit for the ordinary adventure stage picker.
Only identifiers, call/loop shapes and counts leave the disposable source.
Never assume the native teleporter hub is the adventure map picker.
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
IDENT = r"[A-Za-z_]\w*"


def method_contract(source):
    headers = list(HEADER.finditer(source))
    rows = []
    for index, header in enumerate(headers):
        end = headers[index + 1].start() if index + 1 < len(headers) else len(source)
        body = source[header.end():end]
        name = header.group(1)
        if not re.search(r"GameData\.STAGES|\bset_stage\s*\(|\b(?:show|open|select)_\w*(?:stage|map|adventure)\w*\s*\(", body) \
                and not re.search(r"(?:stage|map|adventure|teleporter)", name, re.I):
            continue
        safe = STRING.sub('"<literal>"', body)
        lines = []
        for offset, line in enumerate(safe.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            if re.search(r"GameData\.STAGES|\bset_stage\s*\(|\bfor\s+\w+\s+in\s+\w*(?:stage|map)\w*|\.pressed\.connect\s*\(|\.add_child\s*\(|\.set_meta\s*\(", line):
                # Keep bounded syntax and variable identifiers but no literals.
                lines.append({"line_offset": offset, "indent_tabs": len(line) - len(line.lstrip("\t")),
                              "shape": line.strip()[:220]})
        # Argument names and explicit simple types only, not default strings.
        args = re.findall(r"(?:^|,)\s*(" + IDENT + r")\s*(?::\s*(" + IDENT + r"))?", header.group(2))
        rows.append({"method": name, "parameters": [{"name": n, "type": t} for n, t in args],
                     "stage_references": len(re.findall(r"GameData\.STAGES", safe)),
                     "set_stage_calls": len(re.findall(r"\bset_stage\s*\(", safe)),
                     "shapes": lines[:35]})
    return rows[:25]


def draw_contract(source):
    """Capture only bounded geometry/call shapes of the real custom picker."""
    headers = list(HEADER.finditer(source))
    result = []
    for index, header in enumerate(headers):
        if header.group(1) != "_draw":
            continue
        end = headers[index + 1].start() if index + 1 < len(headers) else len(source)
        safe = STRING.sub('"<literal>"', source[header.end():end])
        for offset, line in enumerate(safe.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            if re.search(r"\b(?:draw_\w+|Rect2|Vector2|GameData\.STAGES|_ids|selected|font|cell|row|col|size|rect)\b", line):
                result.append({"line_offset": offset, "indent_tabs": len(line)-len(line.lstrip("\t")), "shape": line.strip()[:220]})
    return result[:80]


def control_contract(source):
    """Inspect the real world_select control constructors and geometry."""
    headers = list(HEADER.finditer(source))
    rows = []
    for index, header in enumerate(headers):
        stop = headers[index + 1].start() if index + 1 < len(headers) else len(source)
        body = STRING.sub('"<literal>"', source[header.end():stop])
        lines = []
        for offset, line in enumerate(body.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            if re.search(r"GameData\.(?:STAGES|REGIONS)|stage_id|is_stage_(?:unlocked|exported|cleared)|\b(?:GridContainer|VBoxContainer|HBoxContainer|Control|Button|Label|Rect2|Vector2)\b|\.add_child\(|\.pressed\.connect\(|\.text\s*=|\.size_flags|\.custom_minimum_size|draw_\w+|\.set_meta\(", line):
                lines.append({"line_offset": offset, "indent_tabs": len(line)-len(line.lstrip("\t")), "shape": line.strip()[:220]})
        if lines:
            args = re.findall(r"(?:^|,)\s*(" + IDENT + r")\s*(?::\s*(" + IDENT + r"))?", header.group(2))
            rows.append({"method":header.group(1), "parameters":[{"name":n,"type":t} for n,t in args], "shapes":lines[:50]})
    return rows[:30]


def lifecycle_contract(source):
    """Bounded signatures and lifecycle anchors, no raw publisher source."""
    headers = list(HEADER.finditer(source))
    result = []
    for index, header in enumerate(headers):
        name = header.group(1)
        if not re.search(r"(?:start|begin|finish|end|leave|resume|clear|abort|suspend|reset|enter).*?(?:run|town|stage|battle)|(?:save|resume)$|^_process$", name, re.I):
            continue
        stop = headers[index + 1].start() if index + 1 < len(headers) else len(source)
        safe = STRING.sub('"<literal>"', source[header.end():stop])
        lines = []
        for offset, line in enumerate(safe.splitlines(), 1):
            if line.lstrip().startswith("#"):
                continue
            if re.search(r"\brunning\s*=|\bstage_id\b|\brun_root\b|\btraining\b|\bfestival_mode\b|\bRunSave\.|\bSave\.|\bvictory\b|\bshow_end\(|\b(?:start_run|enter_town|set_stage)\(|\b(?:signal|emit_signal)\b|\b(?:player|heroes)\s*=|\b(?:net|cloud)\.", line):
                lines.append({"line_offset":offset,"indent_tabs":len(line)-len(line.lstrip("\t")),"shape":line.strip()[:220]})
        args = re.findall(r"(?:^|,)\s*(" + IDENT + r")\s*(?::\s*(" + IDENT + r"))?", header.group(2))
        result.append({"method":name,"parameters":[{"name":n,"type":t} for n,t in args],"shapes":lines[:45]})
    return result[:30]


def selector_paths(entries):
    paths = []
    for entry in entries:
        path = str(entry.get("path", "")).removeprefix("res://")
        if not path.startswith("scripts/ui/") or not path.endswith(".gdc"):
            continue
        name = Path(path).stem
        if re.search(r"server|stage|map_select|world_select|region|adventure|select_window", name, re.I):
            paths.append(path)
    return sorted(set(paths), key=lambda p: (0 if Path(p).stem == "world_select" else 1 if re.search(r"server|stage.*select|map_select", Path(p).stem, re.I) else 2, p))


def main():
    spec = importlib.util.spec_from_file_location("cloud", ROOT / "tools/cloud-build-original.py")
    cloud = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cloud)
    cfg = json.loads((ROOT / "config/cloud-tools.json").read_text())
    pin = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"]
    pck = ROOT / "work/pinned-input/source-0213.pck"
    if pck.stat().st_size != pin["size"] or cloud.digest(pck) != pin["sha256"]:
        raise ValueError("Pinned input mismatch")
    with tempfile.TemporaryDirectory(prefix="wave45-selector-", dir=ROOT / "work") as temp:
        work = Path(temp)
        archive = cloud.download(cfg["gdre_linux"], work / "gdre.zip")
        cloud.extract_safe(archive, work / "gdre")
        gdre = cloud.executable(work / "gdre", "gdre")
        recovered = work / "source"
        subprocess.run([str(gdre), "--headless", "--recover=" + str(pck), "--output=" + str(recovered),
                        "--include=res://scripts/ui/menus.gdc"], check=True, timeout=180,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        menus = recovered / "scripts/ui/menus.gd"
        if not menus.is_file():
            raise ValueError("Native menu recovery missing")
        menu_text = menus.read_text(encoding="utf-8", errors="replace")
        rows = method_contract(menu_text)
        # Locate candidate files in the authenticated PCK directory, not
        # guessed paths. Scan at most eight UI selector-related scripts.
        index_spec = importlib.util.spec_from_file_location("index", ROOT / "tools/inspect_pck.py")
        index_module = importlib.util.module_from_spec(index_spec)
        index_spec.loader.exec_module(index_module)
        inventory = index_module.inspect(pck)
        if inventory["sha256"] != pin["sha256"]:
            raise ValueError("PCK inventory hash mismatch")
        candidates = selector_paths(inventory["entries"])
        extra = []
        for resource in candidates[:8]:
            # A separate narrow recover call per known resource; no assets
            # or publisher source are attached to the public QA report.
            directory = work / ("candidate-" + str(len(extra)))
            try:
                subprocess.run([str(gdre), "--headless", "--recover=" + str(pck), "--output=" + str(directory),
                                "--include=res://" + resource], check=True, timeout=90,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                script = directory / Path(resource).with_suffix(".gd")
                if script.is_file():
                    source = script.read_text(encoding="utf-8", errors="replace")
                    row = {"script": resource, "methods": method_contract(source)}
                    if Path(resource).stem in ("ro_server_select", "world_select"):
                        row["draw_geometry"] = draw_contract(source)
                    if Path(resource).stem == "world_select":
                        row["controls"] = control_contract(source)
                    extra.append(row)
                else:
                    extra.append({"script": resource, "status": "script_unavailable"})
            except (subprocess.SubprocessError, OSError):
                extra.append({"script": resource, "status": "bounded_recovery_failed"})
        indexed = {str(item.get("path", "")).removeprefix("res://") for item in inventory["entries"]}
        lifecycle = []
        for resource in ("scripts/core/main.gdc", "scripts/core/run_save.gdc"):
            if resource not in indexed:
                raise ValueError("Observed lifecycle script missing from pinned inventory")
            directory = work / Path(resource).stem
            subprocess.run([str(gdre), "--headless", "--recover=" + str(pck), "--output=" + str(directory),
                            "--include=res://" + resource], check=True, timeout=120,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            recovered_script = directory / Path(resource).with_suffix(".gd")
            if not recovered_script.is_file():
                raise ValueError("Native lifecycle recovery missing")
            lifecycle.append({"script":resource, "methods":lifecycle_contract(recovered_script.read_text(encoding="utf-8", errors="replace"))})
        report = {"source_hash_matched": True, "scope": "bounded native menu and lifecycle method shapes, not UI runtime",
                  "lifecycle":lifecycle,
                  "methods": rows, "candidate_count": len(candidates),
                  "candidate_scripts": extra, "selector_hook_installed": False}
        (ROOT / "work/wave45-selector-audit.json").write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print("W45_SELECTOR_AUDIT " + json.dumps(report, ensure_ascii=False), flush=True)
        if not any(row["stage_references"] or row["set_stage_calls"] for row in rows):
            raise ValueError("Native stage selector requires further inspection")
        if not any(row["script"] == "scripts/ui/world_select.gdc" and row.get("controls") for row in extra):
            raise ValueError("Actual runtime world_select contract missing")
        if not all(row["methods"] for row in lifecycle):
            raise ValueError("Native lifecycle contract missing")


if __name__ == "__main__":
    main()
