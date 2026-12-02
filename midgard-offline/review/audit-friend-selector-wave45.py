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
        rows = method_contract(menus.read_text(encoding="utf-8", errors="replace"))
        report = {"source_hash_matched": True, "scope": "bounded native menu method shapes, not UI runtime",
                  "methods": rows, "selector_hook_installed": False}
        (ROOT / "work/wave45-selector-audit.json").write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print("W45_SELECTOR_AUDIT " + json.dumps(report, ensure_ascii=False), flush=True)
        if not any(row["stage_references"] or row["set_stage_calls"] for row in rows):
            raise ValueError("Native stage selector requires further inspection")


if __name__ == "__main__":
    main()
