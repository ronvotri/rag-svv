#!/usr/bin/env python3
"""Prepare a retained, private native gameplay project without export/deployment.

Uses the same authored transforms as the candidate builder. Never launches with
the player's profile; launch-local-gameplay.py creates isolated QA directories.
"""
from pathlib import Path
import argparse
import hashlib
import importlib.util
import json
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def load(name, folder="tools"):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), ROOT / folder / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def authored_hashes():
    return {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
            for folder in ("tools", "original-addons", "patches")
            for path in (ROOT / folder).rglob("*") if path.is_file() and "__pycache__" not in path.parts}


def seed_uid_cache(source, output, pck_digest):
    source = source.resolve(strict=True)
    provenance = json.loads((source / "svv-local-provenance.json").read_text(encoding="utf-8"))
    if provenance.get("source_pck_sha256") != pck_digest:
        raise ValueError("UID cache must come from the same pinned client")
    cache = source / ".godot/uid_cache.bin"
    if not cache.is_file() or cache.stat().st_size > 8 * 1024 * 1024:
        raise ValueError("Missing or oversized editor UID cache")
    # UID mapping may be reused only when native resource paths/import
    # identities match. Do not replace IDs or suppress loader warnings.
    for target in (output / "assets").rglob("*.import"):
        reference = source / target.relative_to(output)
        if not reference.is_file() or reference.read_bytes() != target.read_bytes():
            raise ValueError("Resource import identity differs: " + str(target.relative_to(output)))
    shutil.copyfile(cache, output / ".godot/uid_cache.bin")


def prepare(args):
    authored_before = authored_hashes()
    work = (ROOT / "work").resolve()
    output = args.output.resolve()
    if not output.is_relative_to(work) or output.exists():
        raise ValueError("Choose a NEW project directory under ignored work/")
    upstream = getattr(args, "publisher_version", "0.2.13")
    pin = (load("prepare-w49-publisher").PIN if upstream == "0.3.7.6" else
           json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text())["observed_merged_pck"])
    with args.pck.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    if digest != pin["sha256"] or args.pck.stat().st_size != pin["size"]:
        raise ValueError(f"Expected the exact pinned merged {upstream} PCK")
    version = subprocess.check_output([str(args.godot), "--version"], text=True).strip()
    if not version.startswith("4.7.2."):
        raise ValueError("Expected Godot 4.7.2")
    # GDRE's Windows console wrapper fails with stdout=PIPE. Its verified
    # local version is checked separately; recovery inherits the log handle.
    fonts_pin = json.loads((ROOT / "config/cloud-tools.json").read_text())["fonts"]
    for name, spec in fonts_pin.items():
        if hashlib.sha256((args.fonts / name).read_bytes()).hexdigest() != spec["sha256"]:
            raise ValueError("Font checksum mismatch: " + name)
    # Recovery is retained once, then reused locally. Existing reference files
    # are never patched. A fresh recovery records the PCK it came from.
    recovered = args.recovered.resolve()
    stamp = recovered / ".svv-recovery-sha256"
    if not recovered.exists():
        subprocess.run([str(args.gdre), "--headless", "--recover=" + str(args.pck),
                        "--output=" + str(recovered), "--exclude=res://eos/credentials.cfg"], check=True)
        stamp.write_text(digest)
    if not stamp.is_file() or stamp.read_text().strip() != digest:
        raise ValueError("Recovery provenance missing; use a new recovered directory")
    print("LOCAL_GAMEPLAY prepare", flush=True)
    prep = load("prepare-original-offline")
    prep.prepare(recovered, output)
    load("install-original-assistant").install(output)
    candidate = load("prepare-upstream-candidate")
    candidate.enforce_web_fallback(output)
    candidate.disable_optional_online(output)
    load("patch-offline-native-activities").apply(output)
    patcher = load("patch-native-destination-review")
    preview = load("build-local-mvp-web-preview", "review")
    addon = output / "addons/svv_offline"
    if upstream == "0.3.7.6":
        contract = patcher.verify_modern(output)
    else:
        preview.patch_file(output / "scripts/ui/menus.gd", patcher.inject)
        preview.patch_file(output / "scripts/core/main.gd", patcher.inject_town_class)
        contract = load("audit-native-destinations").inspect(recovered)["selected_native_menu"]
    if contract is None:
        raise ValueError("Native destination contract changed")
    (addon / "native_destination_review.json").write_text(json.dumps(contract), encoding="utf-8")
    load("install-start-background").install(output)
    cloud = load("cloud-build-original")
    cloud.seed_cache(recovered, output)
    load("localize_original").localize(output, ROOT / "patches/vi-ui.json",
        args.fonts / "NotoSans-Regular.ttf", args.fonts / "NotoSans-Bold.ttf")
    shutil.copyfile(args.fonts / "OFL.txt", output / "assets/ro/fonts/NotoSans-OFL.txt")
    preview.configure_preview(output, native_destinations=True)
    config = output / "project.godot"
    config.write_text(prep.set_setting(config.read_text(encoding="utf-8"), "application",
        "config/version", '"0.2.13-wave43-preview1"'), encoding="utf-8")
    if args.cache_project:
        seed_uid_cache(args.cache_project, output, digest)
    authored = authored_hashes()
    if authored != authored_before:
        raise ValueError("Authored source changed during preparation; retry to a new directory")
    (output / "svv-local-provenance.json").write_text(json.dumps({
        "source_pck_sha256": digest, "godot": version,
        "commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "authored_sha256": authored,
        "scope": "private native playtest; not a public release"}, indent=2))
    print("LOCAL_GAMEPLAY prepared " + str(output), flush=True)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("pck", "recovered", "output", "godot", "gdre", "fonts"):
        parser.add_argument("--" + name, type=lambda p: Path(p).resolve(), required=True)
    parser.add_argument("--cache-project", type=Path, help="Imported local project with identical native import identities")
    parser.add_argument("--publisher-version",choices=["0.2.13","0.3.7.6"],default="0.2.13")
    prepare(parser.parse_args())
