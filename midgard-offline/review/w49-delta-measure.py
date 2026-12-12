"""Compare exact release-package chunk indexes; this is not a device transfer."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import delta_index

REPO = "ronvotri/rag-svv"
OLD = 243014
NEW = 243015
OLD_COMMIT = "3c74935dce7487de1edcbf483094996997856bfe"


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--folder", type=Path, required=True)
    cli.add_argument("--output", type=Path, required=True)
    args = cli.parse_args()
    row = json.loads(subprocess.check_output(
        ["gh", "api", f"repos/{REPO}/releases/tags/native-client-{OLD}"], text=True))
    if row["draft"] or not row["prerelease"] or row["target_commitish"] != OLD_COMMIT:
        raise ValueError("Unexpected baseline release")
    report = {"from_sequence": OLD, "to_sequence": NEW,
              "method": "verified release indexes and actual new package bytes",
              "physical_device_tested": False, "actual_range_transfer_tested": False,
              "platforms": {}}
    with tempfile.TemporaryDirectory() as directory:
        baseline = Path(directory)
        subprocess.run(["gh", "release", "download", f"native-client-{OLD}", "--repo", REPO,
                        "--dir", str(baseline), "--pattern", "delta-*.json"], check=True)
        for kind, package in (("windows", "windows-game.zip"), ("android", "VotriValley-Android.apk")):
            name = f"delta-{kind}.json"
            raw = (baseline / name).read_bytes()
            asset, = [a for a in row["assets"] if a["name"] == name]
            if len(raw) != asset["size"] or (asset.get("digest") and asset["digest"] !=
                    "sha256:" + hashlib.sha256(raw).hexdigest()):
                raise ValueError("Baseline index digest mismatch")
            old = json.loads(raw)
            new = json.loads((args.folder / name).read_text(encoding="ascii"))
            actual = delta_index.build(args.folder / package, kind, NEW)
            if old["sequence"] != OLD or old["platform"] != kind or new != actual:
                raise ValueError("Delta index does not match package")
            stats = delta_index.reuse(old, new)
            if stats["package_bytes"] != (args.folder / package).stat().st_size:
                raise ValueError("Package byte count mismatch")
            report["platforms"][kind] = stats
    args.output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("W49_DELTA_MEASURE", json.dumps(report), flush=True)


if __name__ == "__main__":
    main()
