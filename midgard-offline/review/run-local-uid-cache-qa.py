#!/usr/bin/env python3
"""Measure native cached-map UID resolution in an isolated, private fixture.

Copies only one recovered map's textures/cache and the completed editor UID
cache. Alternating warm runs avoid attributing OS disk-cache warmup to the fix.
No source project, player profile, original resource bytes or public site change.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[1]


def imported_path(sidecar):
    text = sidecar.read_text(encoding="utf-8")
    found = re.search(r'(?m)^path="res://(\.godot/imported/[^"\r\n]+)"', text)
    if not found or ".." in Path(found[1]).parts:
        raise ValueError("Unexpected private import cache path")
    return found[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=lambda p: Path(p).resolve(), required=True)
    parser.add_argument("--project", type=lambda p: Path(p).resolve(), required=True)
    parser.add_argument("--map", default="prontera_xmas")
    args = parser.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,80}", args.map):
        raise ValueError("Invalid map basename")
    source = args.project
    cache = source / ".godot/uid_cache.bin"
    if not cache.is_file():
        raise ValueError("Complete the native editor import first")
    folder = ROOT / "work/wave43" / ("uid-cache-qa-" + uuid.uuid4().hex[:12])
    folder.mkdir(parents=True)
    map_rel = f"assets/ro/maps/{args.map}.glb"
    binary = (source / map_rel).read_bytes()
    if binary[:4] != b"glTF":
        raise ValueError("Expected the recovered binary GLTF map")
    length = struct.unpack_from("<I", binary, 12)[0]
    model = json.loads(binary[20:20 + length])
    for image in model["images"]:
        name = image.get("name", "")
        if not re.fullmatch(r"[A-Za-z0-9_.-]{1,160}", name):
            raise ValueError("Unexpected recovered texture basename")
        relative = f"assets/ro/maps/tex/{name}.png"
        native = imported_path(source / (relative + ".import"))
        for path in (relative, relative + ".import", native):
            target = folder / path
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source / path, target)
    native_scene = imported_path(source / (map_rel + ".import"))
    target = folder / native_scene
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source / native_scene, target)
    (folder / "project.godot").write_text('[application]\nconfig/name="SVV private UID cache QA"\n', encoding="utf-8")
    (folder / "probe.gd").write_text(
        'extends SceneTree\nfunc _initialize():\n\tvar start := Time.get_ticks_usec()\n'
        f'\tvar scene = load("res://{native_scene}")\n'
        '\tprint("UID_CACHE_QA ", JSON.stringify({"scene_ok": scene is PackedScene, "load_us": Time.get_ticks_usec() - start}))\n'
        '\tquit(0 if scene is PackedScene else 1)\n', encoding="utf-8")
    env = dict(os.environ)
    for variable in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        path = folder / variable.lower()
        path.mkdir()
        env[variable] = str(path)
    results = []
    # Warm both paths first; only the four alternating runs are comparisons.
    for case, include in (("warmup-without", False), ("warmup-with", True),
                          ("without-1", False), ("with-1", True),
                          ("without-2", False), ("with-2", True)):
        fixture_cache = folder / ".godot/uid_cache.bin"
        if include:
            shutil.copyfile(cache, fixture_cache)
        elif fixture_cache.exists():
            fixture_cache.unlink()  # Only this helper's disposable fixture file.
        log = folder / (case + ".log")
        with log.open("w", encoding="utf-8") as stream:
            process = subprocess.run([str(args.godot), "--headless", "--path", str(folder),
                                      "--script", "res://probe.gd"], env=env,
                                     stdout=stream, stderr=subprocess.STDOUT, timeout=60)
        text = log.read_text(encoding="utf-8", errors="replace")
        lines = [line.removeprefix("UID_CACHE_QA ") for line in text.splitlines() if line.startswith("UID_CACHE_QA ")]
        observed = json.loads(lines[-1]) if lines else {}
        results.append({"case": case, "with_cache": include, "exit": process.returncode,
                        "invalid_uid_warnings": text.count("invalid UID:"), "errors": text.count("ERROR:"), **observed})
    passed = all(row["exit"] == 0 and row.get("scene_ok") and row["errors"] == 0
                 and (row["invalid_uid_warnings"] == 0 if row["with_cache"] else row["invalid_uid_warnings"] > 0)
                 for row in results)
    report = {"passed": passed, "map": args.map, "textures": len(model["images"]),
              "uid_cache_sha256": hashlib.sha256(cache.read_bytes()).hexdigest(),
              "scope": "same-resource-path map fixture, headless; not full renderer/mobile performance", "cases": results}
    (folder / "report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps({"report": str(folder / "report.json"), **report}))
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
