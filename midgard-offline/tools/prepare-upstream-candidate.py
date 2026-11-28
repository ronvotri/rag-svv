#!/usr/bin/env python3
"""Prepare a reviewed publisher update from its exact direct base, once.

No original assets, decoded updater constants, signed download URLs or credentials
are written to Git. This helper never changes a production pin or deploys a game.
The 0.2.11 full client is kept as the immutable rollback input.
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import urllib.parse
import zlib

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_UPDATE = ROOT / "review/upstream-0.2.13-update.json"
BASE_PIN = ROOT / "review/upstream-0.2.11-pin.json"


def updater():
    spec = importlib.util.spec_from_file_location("candidate_pack_update", ROOT / "tools/update-original-client.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def sha256(path):
    with Path(path).open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def crc32(path):
    checksum = 0
    with Path(path).open("rb") as source:
        while chunk := source.read(1024 * 1024):
            checksum = zlib.crc32(chunk, checksum)
    return "%08x" % checksum


def validate_pin(base_pin, update):
    """Fail closed on version/engine/endpoint drift rather than guessing a chain."""
    if (base_pin.get("schema_version") != 1 or update.get("schema_version") != 1
            or base_pin.get("version") != update.get("base_version")
            or update.get("version") == update.get("base_version")
            or base_pin.get("godot_version") != update.get("godot_version")):
        raise ValueError("Candidate base/version/engine pin mismatch")
    if update.get("scope") != "isolated preflight only" or update.get("approved_for_build") is not False:
        raise ValueError("Candidate must retain its independent review gate")
    for signature in (base_pin.get("pck_sha256", ""), update.get("sha256", "")):
        if not re.fullmatch(r"[0-9a-f]{64}", signature):
            raise ValueError("Missing or invalid SHA-256 pin")
    if not isinstance(update.get("size"), int) or not 0 < update["size"] <= 256 * 1024 * 1024:
        raise ValueError("Publisher update exceeds the bounded input size")
    address = urllib.parse.urlsplit(update.get("url", ""))
    expected = "/patches/patch_%s.bin" % update["version"]
    if (address.scheme != "https" or address.hostname != "updates.midgardsurvivors.com"
            or address.username or address.password or address.port or address.query or address.fragment
            or address.path != expected):
        raise ValueError("Unreviewed publisher patch endpoint")


def validate_base(base, base_pin):
    base = Path(base)
    if not base.is_file() or base.stat().st_size != base_pin["pck_size"] or sha256(base) != base_pin["pck_sha256"]:
        raise ValueError("Input is not the reviewed full base PCK; refusing a double patch")


WEB_FALLBACK = ('\tif OS.has_feature("web"):\n'
                '\t\t_why = "web GDScript fallback"\n'
                '\t\treturn false\n')


def web_fallback_source(source):
    """Disable only the optional native loader on Web; preserve every fallback.

    Do not delete scripts or force C++ binaries into Wasm. The publisher's
    dynamic make() must already return null when loading is unavailable.
    """
    if WEB_FALLBACK in source:
        return source
    headers = list(re.finditer(r'(?m)^static func load_native\(\)\s*->\s*bool\s*:\s*\n', source))
    guarded_make = re.search(r'(?m)^static func make\(cls: String\)\s*->\s*Object\s*:\s*\n'
                             r'\tif not load_native\(\) or not ClassDB\.class_exists\(cls\):\s*\n'
                             r'\t\treturn null\s*\n\treturn ClassDB\.instantiate\(cls\)', source)
    if len(headers) != 1 or not guarded_make or 'static var _why' not in source:
        raise ValueError("Publisher optional-native fallback contract changed")
    at = headers[0].end()
    if not source[at:].startswith('\t'):
        raise ValueError("Unexpected native loader indentation")
    return source[:at] + WEB_FALLBACK + source[at:]


def enforce_web_fallback(project):
    """Apply to the isolated prepared candidate; never to the base recovery."""
    path = Path(project) / "scripts/core/native.gd"
    if not path.is_file():
        raise ValueError("Candidate optional-native loader is missing")
    before = path.read_text(encoding="utf-8")
    after = web_fallback_source(before)
    if after != before:
        path.write_text(after, encoding="utf-8", newline="\n")
    libraries = sorted(item.name for item in (Path(project) / "native").glob("*.bin"))
    return {"web_native_loading_disabled": True, "native_libraries_retained": libraries,
            "fallback_contract": "dynamic make returns null when unavailable",
            "web_runtime_verified": False}


def disable_optional_online(project):
    """Block optional publisher chat/share transports without changing preferences.

    These 0.2.11+ paths bypass EOS and Leaderboard: entering Prontera otherwise
    opens world chat even when all multiplayer sessions are disabled. Retain
    their object interfaces and signal/callback lifecycle for the native UI.
    """
    spec = importlib.util.spec_from_file_location("candidate_offline_preparer", ROOT / "tools/prepare-original-offline.py")
    preparer = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(preparer)
    contracts = (
        ("scripts/net/world_chat.gd", "_wanted", r"func _wanted\(\)\s*->\s*bool", "return false"),
        ("scripts/net/world_chat.gd", "_open", r"func _open\(\)\s*->\s*void", "pass"),
        ("scripts/core/build_card.gd", "upload", r"static func upload\(host: Node, packed: String, done: Callable\)\s*->\s*void", 'done.call("")'),
    )
    edits = {}
    for relative, method, signature, body in contracts:
        path = Path(project) / relative
        if not path.is_file():
            continue
        source = edits.get(path, path.read_text(encoding="utf-8"))
        if len(re.findall(r"(?m)^" + signature + r"[ \t]*:[ \t]*$", source)) != 1:
            raise ValueError("Optional online transport signature changed: " + relative + "::" + method)
        edits[path] = preparer.replace_function(source, method, body)
    # Validate every API first, then write, so an unknown new publisher
    # interface cannot leave only half the transports patched.
    for path, source in edits.items():
        path.write_text(source, encoding="utf-8", newline="\n")
    return {"world_chat_transport_disabled": (Path(project) / "scripts/net/world_chat.gd") in edits,
            "build_share_upload_disabled": (Path(project) / "scripts/core/build_card.gd") in edits,
            "player_preferences_changed": False}


def prepare_candidate(godot, base, base_recovered, work, update_pin=None, encrypted_patch=None):
    """Return (updated_path, metadata) without editing the base or recovered source.

    Caller recovers the returned PCK and then applies authored offline patches.
    A preexisting merged output is refused even if its name appears plausible.
    """
    update_path = Path(update_pin) if update_pin is not None else DEFAULT_UPDATE
    base_pin = json.loads(BASE_PIN.read_text(encoding="utf-8"))
    update = json.loads(update_path.read_text(encoding="utf-8"))
    validate_pin(base_pin, update)
    base = Path(base).resolve(strict=True)
    validate_base(base, base_pin)
    recovered = Path(base_recovered).resolve(strict=True)
    work = Path(work).resolve()
    if work == base.parent or work == recovered or recovered in work.parents:
        raise ValueError("Use a separate candidate output directory")
    output = work / ("MidgardSurvivors-%s-candidate.pck" % update["version"])
    decoded = work / "publisher-candidate-update.pck"
    if output.exists() or decoded.exists():
        raise ValueError("Candidate output exists; refusing to apply the update twice")
    work.mkdir(parents=True, exist_ok=True)
    pack = updater()
    if encrypted_patch is None:
        encrypted = pack.download_patch(update, work / "publisher-candidate-update.bin")
    else:
        encrypted = Path(encrypted_patch).resolve(strict=True)
        pack.verify_patch(encrypted, update)
    pack.decrypt_patch(Path(godot).resolve(strict=True), recovered, encrypted, decoded, work)
    info = pack.inventory(decoded)
    if info["godot_version"] != update["godot_version"]:
        raise ValueError("Publisher patch engine changed")
    pack.merge_packs([base, decoded], output)
    merged = pack.inventory(output)
    merged_crc = crc32(output)
    observed = update.get("observed_merged_pck")
    if observed is not None and (merged["size"] != observed.get("size")
            or merged["sha256"] != observed.get("sha256") or merged_crc != observed.get("crc32")):
        raise ValueError("Derived candidate differs from the reviewed deterministic merge")
    # Verify again after merging, so the report cannot label a modified base
    # as immutable while another process was writing to it.
    validate_base(base, base_pin)
    report = {
        "schema": 1, "base_version": base_pin["version"], "version": update["version"],
        "base_pck_sha256": base_pin["pck_sha256"], "publisher_patch_sha256": update["sha256"],
        "publisher_patch_size": update["size"], "decoded_patch_sha256": info["sha256"],
        "decoded_patch_file_count": info["file_count"], "candidate_pck_size": merged["size"],
        "candidate_pck_sha256": merged["sha256"], "candidate_resource_count": merged["file_count"],
        "candidate_pck_crc32": merged_crc,
        "godot_version": merged["godot_version"], "patch_applications": 1,
        "production_pin_changed": False, "runtime_verified": False, "release_approved": False,
    }
    return output, report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--base", type=Path, required=True)
    parser.add_argument("--base-recovered", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--update-pin", type=Path, default=DEFAULT_UPDATE)
    parser.add_argument("--patch", type=Path, help="Previously downloaded publisher bytes; SHA/size still checked")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    result, report = prepare_candidate(args.godot, args.base, args.base_recovered, args.work, args.update_pin, args.patch)
    if args.report is not None:
        destination = args.report.resolve()
        if destination in [args.base.resolve(), args.patch.resolve() if args.patch else None]:
            raise ValueError("Report must not overwrite a publisher input")
        destination.parent.mkdir(parents=True, exist_ok=True)
        with destination.open("x", encoding="utf-8") as output:
            output.write(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
