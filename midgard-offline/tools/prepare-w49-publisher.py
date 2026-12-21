"""Reconstruct the reviewed 0.3.7.6 PCK from pinned publisher inputs."""
import argparse
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
VERSION = "0.3.7.6"
# The publisher removes superseded patches from main.
SOURCE = "https://raw.githubusercontent.com/Gon-Analista/midgard-survivors-updates/b845ff3674c4eac522311648ac54be375d18d124/"
PUBLIC_BASE = {
    "project_base_version": "0.3.2",
    "archive_size": 805123954,
    "pck_size": 936025248,
    "pck_crc32": "76dfd83f",
    "pck_sha256": "25dc2642014385eb06d114097b6a2af74a9bd7d73e976de5572cd07c9b05fa8c",
}
PIN = {
    "size": 1053320505,
    "sha256": "52c296ee10b2861f0ef92f060b048926d8c5d3a93df03e52fe97c34780e829db",
}
PATCHES = (
    ("0.3.1", 197161468, "3e019e24e0e6f36874873914621f07038b03675dbcd991a5a16ccfb7eecd844b",
     "88888b8fb515bd0557726645534957d607ea3d0a0a1f058796293c50b91f1105"),
    (VERSION, 148894716, "78ea96cacb9bbc265ba9dc6981c4805dd7f4bada8fe83760884f424c241197fa",
     "2e67d709f8a40bd46a9c57321a53ecaf43f06af608e8166a561e598b5c15e1cd"),
)


def load(name, folder="tools"):
    spec = importlib.util.spec_from_file_location(name, ROOT / folder / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def download_bridge(spec, output, pack):
    if not output.exists():
        partial = output.with_suffix(".part")
        try:
            total = 0
            with partial.open("wb") as dest:
                for number in range(spec["parts"]):
                    request = urllib.request.Request(f"{spec['url']}.{number:03d}", headers={"User-Agent": "MidgardSVV-build"})
                    with urllib.request.urlopen(request, timeout=120) as source:
                        while data := source.read(1024 * 1024):
                            total += len(data)
                            if total > spec["size"]:
                                raise ValueError("Publisher bridge exceeds pinned size")
                            dest.write(data)
            pack.verify_patch(partial, spec)
            partial.replace(output)
        finally:
            partial.unlink(missing_ok=True)
    pack.verify_patch(output, spec)
    return output


def normalized_project_settings(base, pack):
    entry = next((e for e in pack.inventory(base)["entries"] if e["path"] == "project.binary"), None)
    if entry is None or entry["size"] != 10578:
        raise ValueError("The pinned publisher base has an unexpected project.binary")
    with base.open("rb") as source:
        source.seek(entry["offset"])
        settings = source.read(entry["size"])
    # Godot's length-prefixed, four-byte-aligned string. Both padded forms
    # occupy the same space. These are the only changed configuration bytes.
    current = b"\x05\0\0\0" b"0.3.1\0\0\0"
    reviewed = b"\x06\0\0\0" b"0.2.11\0\0"
    if settings.count(current) != 1:
        raise ValueError("The pinned publisher project version field changed")
    return settings.replace(current, reviewed, 1)


def reconstruct(godot, gdre, work, base=None, encrypted_dir=None, *, public_base=None):
    work = Path(work).resolve()
    work.mkdir(parents=True, exist_ok=True)
    pack = load("update-original-client")
    base_pin = json.loads((ROOT / "review/upstream-0.2.11-pin.json").read_text(encoding="utf-8"))
    use_public = base is None
    if use_public:
        base = public_base or work / "base-032.pck"
    if use_public and public_base is None:
        legacy = json.loads((ROOT / "config/official-client.json").read_text(encoding="utf-8"))
        config_path = work / "base-032.json"
        config_path.write_text(json.dumps({**legacy, **PUBLIC_BASE}), encoding="utf-8")
        subprocess.run([sys.executable, str(ROOT / "tools/fetch-original-client.py"), "--config", str(config_path),
                        "--output", str(base)], check=True)
    base = Path(base).resolve(strict=True)
    load("prepare-upstream-candidate").validate_base(base, PUBLIC_BASE if use_public else base_pin)
    project_settings = normalized_project_settings(base, pack) if use_public else None
    recovery = work / "updater-source"
    subprocess.run([str(gdre), "--headless", "--recover=" + str(base), "--output=" + str(recovery),
                    "--include=res://scripts/autoload/updater.gdc"], check=True)
    inputs = [base]
    for version, size, digest, decoded_digest in PATCHES:
        name = f"patch_{version}.bin"
        spec = {"parts": 3 if version == "0.3.1" else 2, "size": size, "sha256": digest, "url": SOURCE + "patches/" + name}
        if encrypted_dir:
            encrypted = Path(encrypted_dir) / name
        elif spec["parts"] > 1:
            encrypted = download_bridge(spec, work / name, pack)
        else:
            encrypted = pack.download_patch(spec, work / name)
        pack.verify_patch(encrypted, spec)
        decoded = work / f"patch-{version}.pck"
        pack.decrypt_patch(godot, recovery, encrypted.resolve(), decoded, work)
        info = pack.inventory(decoded)
        if info["sha256"] != decoded_digest or info["godot_version"] != base_pin["godot_version"]:
            raise ValueError(f"Decoded publisher patch {version} differs from reviewed bytes")
        inputs.append(decoded)
    output = pack.merge_packs(inputs, work / "MidgardSurvivors-0.3.7.6-candidate.pck",
                              project_settings=project_settings)
    pack.verify_patch(output, PIN)
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", required=True, type=Path)
    bases = parser.add_mutually_exclusive_group()
    bases.add_argument("--base", type=Path, help="Verified local publisher 0.2.11 PCK")
    bases.add_argument("--public-base", type=Path, help="Verified local copy of the current publisher 0.3.2 PCK")
    parser.add_argument("--encrypted-dir", type=Path)
    parser.add_argument("--godot", type=Path)
    parser.add_argument("--gdre", type=Path)
    args = parser.parse_args()
    if args.godot is None and args.gdre is None:
        args.templates = args.fonts = None
        load("build-local-mvp-web-preview", "review").provision_linux_tools(args)
    elif args.godot is None or args.gdre is None:
        parser.error("Supply both local tools")
    print(reconstruct(args.godot, args.gdre, args.work, args.base, args.encrypted_dir,
                      public_base=args.public_base))


if __name__ == "__main__":
    main()
