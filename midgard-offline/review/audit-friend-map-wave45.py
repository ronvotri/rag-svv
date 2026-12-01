"""Inspect only hash-pinned native stage metadata, not assets or raw source."""
from pathlib import Path
import ast
import importlib.util
import json
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
STRING = re.compile(r'"(?:\\.|[^"\\])*"')


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), ROOT / "tools" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def parts(source, start):
    """Split one GDScript literal container at top-level comma boundaries."""
    pairs = {"{": "}", "[": "]", "(": ")"}
    stack = [pairs[source[start]]]
    cursor = start + 1
    last = cursor
    rows = []
    while cursor < len(source):
        c = source[cursor]
        if c in ('"', "'"):
            quote = c
            cursor += 1
            while cursor < len(source):
                if source[cursor] == "\\":
                    cursor += 2
                    continue
                if source[cursor] == quote:
                    break
                cursor += 1
        elif c == "#":
            newline = source.find("\n", cursor)
            cursor = len(source) if newline < 0 else newline
            continue
        elif c in pairs:
            stack.append(pairs[c])
        elif c in pairs.values():
            if not stack or c != stack[-1]:
                raise ValueError("Unexpected stage literal delimiter")
            stack.pop()
            if not stack:
                rows.append(source[last:cursor].strip())
                return [row for row in rows if row]
        elif c == "," and len(stack) == 1:
            rows.append(source[last:cursor].strip())
            last = cursor + 1
        cursor += 1
    raise ValueError("Unterminated stage literal")


def metadata(source):
    pattern = re.compile(r"(?m)^(?:const|(?:static )?var)\s+STAGES\s*(?::[^=\n]*)?=\s*([\[{])")
    match = pattern.search(source)
    if not match:
        return {"status": "literal_stage_table_not_found", "rows": []}
    rows = []
    unknown = 0
    table = match.group(1)
    for index, entry in enumerate(parts(source, match.start(1))):
        entry = re.sub(r"(?m)^\s*#[^\n]*\n", "", entry).strip()
        if not entry:
            continue
        key = str(index)
        if table == "{":
            m = re.match(r'(?:"([A-Za-z0-9_-]+)"|([A-Za-z0-9_-]+))\s*[:=]', entry)
            if not m:
                unknown += 1
                continue
            key = m.group(1) or m.group(2)
        native_map = re.search(r'(?:"map"|\bmap)\s*[:=]\s*"([A-Za-z0-9_./-]+)"', entry)
        if not native_map:
            unknown += 1
            continue
        label = re.search(r'(?:"(?:name|title)"|\b(?:name|title))\s*[:=]\s*("(?:\\.|[^"\\])*")', entry)
        title = ""
        if label:
            try:
                title = str(ast.literal_eval(label.group(1)))[:100]
            except (ValueError, SyntaxError):
                pass
        rows.append({"stage_key": key, "map": native_map.group(1), "label": title})
    training = re.search(r'(?m)^const\s+TRAINING_STAGE\s*(?::[^=\n]*)?=\s*(?:"([A-Za-z0-9_-]+)"|([A-Za-z0-9_-]+))', source)
    return {"status": "static_stage_candidates" if rows else "stage_literals_unresolved",
            "container": table, "rows": rows[:80], "unresolved_rows": unknown,
            "training_stage_hint": (training.group(1) or training.group(2)) if training else None,
            "playable_maps_verified": False}


def main():
    cloud = load("cloud-build-original")
    cfg = json.loads((ROOT / "config/cloud-tools.json").read_text(encoding="utf-8"))
    pck = ROOT / "work/pinned-input/source-0213.pck"
    pin = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text(encoding="utf-8"))["observed_merged_pck"]
    if pck.stat().st_size != pin["size"] or cloud.digest(pck) != pin["sha256"]:
        raise ValueError("Private input checksum mismatch")
    with tempfile.TemporaryDirectory(prefix="wave45-stage-audit-", dir=ROOT / "work") as temp:
        work = Path(temp)
        archive = cloud.download(cfg["gdre_linux"], work / "gdre.zip")
        cloud.extract_safe(archive, work / "gdre")
        gdre = cloud.executable(work / "gdre", "gdre")
        recovered = work / "recovered"
        subprocess.run([str(gdre), "--headless", "--recover=" + str(pck), "--output=" + str(recovered),
                        "--include=res://scripts/autoload/game_data.gdc"], check=True,
                       timeout=180, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        script = recovered / "scripts/autoload/game_data.gd"
        if not script.is_file():
            raise ValueError("Selected native GameData script unavailable")
        report = {"scope": "static stage metadata, not map gameplay acceptance",
                  "source_hash_matched": True, "stages": metadata(script.read_text(encoding="utf-8", errors="replace"))}
        (ROOT / "work/wave45-map-audit.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print("WAVE45_MAP_AUDIT " + json.dumps(report, ensure_ascii=False), flush=True)
        if not report["stages"]["rows"]:
            raise ValueError("Stage bindings require further source review; no guessed map IDs")


if __name__ == "__main__":
    main()
