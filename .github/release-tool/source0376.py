from pathlib import Path
import os, subprocess, hashlib, json

repo = "repos/ronvotri/rag-svv/releases/"
row = json.loads(subprocess.check_output(["gh", "api", repo + "497953770"]))
if not row["draft"] or row["tag_name"] != "private-source-0376-52c296ee":
    raise SystemExit("Expected private W50 build input")
asset, = [x for x in row["assets"] if x["name"] == "source-0376.pck"]
sha = "52c296ee10b2861f0ef92f060b048926d8c5d3a93df03e52fe97c34780e829db"
if asset["size"] != 1053320505 or asset["state"] != "uploaded":
    raise SystemExit("Source size/state mismatch")
target = Path(os.environ["RUNNER_TEMP"]) / "source-0376.pck"
with target.open("xb") as stream:
    subprocess.run(["gh", "api", "-H", "Accept: application/octet-stream",
                    repo + "assets/" + str(asset["id"])], stdout=stream, check=True)
with target.open("rb") as stream:
    if hashlib.file_digest(stream, "sha256").hexdigest() != sha:
        raise SystemExit("Source SHA mismatch")
with open(os.environ["GITHUB_ENV"], "a") as env:
    print(f"SVV_PINNED_PCK={target}", file=env)
print("Verified private 0.3.7.6 input", sha)
