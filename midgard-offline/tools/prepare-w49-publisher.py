"""Reconstruct the reviewed 0.3.6.1 PCK from official immutable inputs."""
import argparse
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
VERSION = "0.3.6.1"
SOURCE = "https://raw.githubusercontent.com/Gon-Analista/midgard-survivors-updates/main/"
PIN = {
    "size": 937061257,
    "sha256": "4739b72f66eb2e2cd995281711e8c9fa14759b7c8f0a61016c160e9de69a9870",
}
PATCHES = (
    ("0.3.1", 197161468, "3e019e24e0e6f36874873914621f07038b03675dbcd991a5a16ccfb7eecd844b",
     "88888b8fb515bd0557726645534957d607ea3d0a0a1f058796293c50b91f1105"),
    (VERSION, 22953580, "700a447f9ee97bbe764d649dab28bdba76e844256c9483b2f18de30f337694e1",
     "2600ca3fe56e69cc278c537f25e0d24b8cfc49cd4a575304ca687925cfad4066"),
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
                for number in range(3):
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


def reconstruct(godot, gdre, work, base=None, encrypted_dir=None):
    work = Path(work).resolve()
    work.mkdir(parents=True, exist_ok=True)
    pack = load("update-original-client")
    base_pin = json.loads((ROOT / "review/upstream-0.2.11-pin.json").read_text(encoding="utf-8"))
    if base is None:
        base = work / "base-0211.pck"
        legacy = json.loads((ROOT / "config/official-client.json").read_text(encoding="utf-8"))
        config = load("preflight-upstream-direct").candidate_config(legacy, base_pin, base_pin["godot_version"])
        config_path = work / "base-0211.json"
        config_path.write_text(json.dumps(config), encoding="utf-8")
        subprocess.run([sys.executable, str(ROOT / "tools/fetch-original-client.py"), "--config", str(config_path),
                        "--output", str(base)], check=True)
    base = Path(base).resolve(strict=True)
    load("prepare-upstream-candidate").validate_base(base, base_pin)
    recovery = work / "updater-source"
    subprocess.run([str(gdre), "--headless", "--recover=" + str(base), "--output=" + str(recovery),
                    "--include=res://scripts/autoload/updater.gdc"], check=True)
    inputs = [base]
    for version, size, digest, decoded_digest in PATCHES:
        name = f"patch_{version}.bin"
        spec = {"size": size, "sha256": digest, "url": SOURCE + "patches/" + name}
        if encrypted_dir:
            encrypted = Path(encrypted_dir) / name
        elif version == "0.3.1":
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
    output = pack.merge_packs(inputs, work / "MidgardSurvivors-0.3.6.1-candidate.pck")
    pack.verify_patch(output, PIN)
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", required=True, type=Path)
    parser.add_argument("--base", type=Path)
    parser.add_argument("--encrypted-dir", type=Path)
    parser.add_argument("--godot", type=Path)
    parser.add_argument("--gdre", type=Path)
    args = parser.parse_args()
    if args.godot is None and args.gdre is None:
        args.templates = args.fonts = None
        load("build-local-mvp-web-preview", "review").provision_linux_tools(args)
    elif args.godot is None or args.gdre is None:
        parser.error("Supply both local tools")
    print(reconstruct(args.godot, args.gdre, args.work, args.base, args.encrypted_dir))


if __name__ == "__main__":
    main()
