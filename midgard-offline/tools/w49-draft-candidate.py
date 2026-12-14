"""Keep W49 game binaries in authenticated GitHub drafts, never public artifacts.

The staging draft is source-commit scoped. The final tag is assigned only
after package verification. This tool cannot publish or enable stable.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import zipfile

ROOT = Path(__file__).resolve().parents[1]
REPO = "ronvotri/rag-svv"
BRANCH = "candidate/w49-243018-updater-ui"
FINAL_ASSETS = (
    "VotriValley-PC.zip", "windows-game.zip", "updates-windows.json", "WINDOWS_NATIVE_BUILD.json",
    "VotriValley-Android.apk", "updates-android.json", "ANDROID_UPDATE_IDENTITY.json", "NATIVE_BUILD.json",
    "W49-Web-preview.zip", "W49_BROWSER_QA.json", "W49_CONTROLLER_QA.json", "W49_MOBILE_QA.json",
    "W49_WINDOWS_INSTALL_QA.json", "delta-windows.json", "delta-android.json",
)
TEMP_ASSET = "windows-game-export.zip"


def call(*args, **kwargs):
    return subprocess.run(["gh", *map(str, args)], check=True, **kwargs)


def api(path):
    return json.loads(call("api", path, capture_output=True, text=True, encoding="utf-8").stdout)


def context():
    sha = os.environ.get("GITHUB_SHA", "")
    if os.environ.get("GITHUB_REPOSITORY") != REPO or os.environ.get("GITHUB_REF_NAME") != BRANCH or not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise ValueError("W49 candidate must run on the explicit private candidate branch")
    cfg = json.loads((ROOT / "config/client-updates.json").read_text())
    if cfg["sequence"] != 243018 or cfg["version"] != "0.3.6.1-vv49.8":
        raise ValueError("Recheck W49 candidate version before using this draft workflow")
    return sha, "w49-private-243018-" + sha[:12], "native-client-243018"


def releases():
    raw = call("api", "--paginate", "--slurp", f"repos/{REPO}/releases?per_page=100", capture_output=True, text=True, encoding="utf-8").stdout
    return [r for page in json.loads(raw) for r in page]


def find(tag, rows=None):
    found = [r for r in (releases() if rows is None else rows) if r["tag_name"] == tag]
    if len(found) > 1:
        raise ValueError("Ambiguous draft tag")
    return found[0] if found else None


def assert_draft(row, sha):
    if not row or row.get("draft") is not True or row.get("prerelease") is not True or row["target_commitish"] != sha:
        raise ValueError("Refuse to touch a published release or another source commit")
    return row


def verify_no_final_tag(tag):
    response = call_or_missing(f"repos/{REPO}/git/ref/tags/{tag}")
    if response is not None:
        raise ValueError("Final release tag already exists; never replace a released sequence")


def call_or_missing(path):
    proc = subprocess.run(["gh", "api", path], capture_output=True, text=True, encoding="utf-8")
    if proc.returncode == 0:
        return json.loads(proc.stdout)
    if "(HTTP 404)" in proc.stderr:
        return None
    raise ValueError("GitHub request failed; no release mutation")


def ensure():
    sha, stage, final = context()
    rows = releases()
    if find(final, rows):
        raise ValueError("Final draft or release already exists; owner must review it")
    verify_no_final_tag(final)
    row = find(stage, rows)
    if row is None:
        # The CLI's immediate release-list lookup can be briefly stale after
        # creation. Use the authoritative create response and exact release ID.
        payload = {"tag_name":stage,"target_commitish":sha,"draft":True,"prerelease":True,
                   "make_latest":"false","name":"PRIVATE QA - W49 243018 - DO NOT PUBLISH "+sha[:12],
                   "body":"Unverified staging draft for authenticated build transfer. Do not publish. No stable feed or public Web deployment."}
        created = subprocess.run(["gh","api","--method","POST",f"repos/{REPO}/releases","--input","-"],
            input=json.dumps(payload),text=True, encoding="utf-8",capture_output=True,check=True)
        row = json.loads(created.stdout)
        if row["tag_name"] != stage:
            raise ValueError("Created draft tag differs")
        assert_draft(row,sha)
        # Read by numeric ID, not a public tag lookup which omits drafts.
        row = api(f"repos/{REPO}/releases/{row['id']}")
    row = assert_draft(row, sha)
    print("W49_PRIVATE_DRAFT", row["id"], stage, flush=True)


def get_stage():
    sha, stage, final = context()
    for attempt in range(6):
        rows = releases()
        if find(final, rows):
            raise ValueError("Final candidate already exists; do not overwrite")
        row = find(stage, rows)
        if row:
            return assert_draft(api(f"repos/{REPO}/releases/{row['id']}"),sha)
        if attempt != 5:
            time.sleep(2)
    raise ValueError("Authenticated staging draft unavailable")


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def upload(paths):
    row = get_stage()
    for path in paths:
        path = path.resolve(strict=True)
        if path.name not in (*FINAL_ASSETS, TEMP_ASSET, "SHA256SUMS.txt", "W49_CLOUD_QA.json", "W49_FEED_QA.json"):
            raise ValueError("Asset is not in the W49 allowlist: " + path.name)
        if not path.is_file() or not 0 < path.stat().st_size < 2 * 1024**3:
            raise ValueError("Asset size outside release limits")
        old = [x for x in row["assets"] if x["name"] == path.name]
        if old:
            if len(old) != 1 or old[0].get("digest") != "sha256:" + digest(path) or old[0]["size"] != path.stat().st_size:
                raise ValueError("Existing candidate asset differs; never clobber")
            continue
        call("release", "upload", row["tag_name"], path, "--repo", REPO)
        row = get_stage()
        hit = [x for x in row["assets"] if x["name"] == path.name]
        if len(hit) != 1 or hit[0]["size"] != path.stat().st_size:
            raise ValueError("Draft asset upload missing")
        if hit[0].get("digest") and hit[0]["digest"] != "sha256:" + digest(path):
            raise ValueError("Uploaded asset hash differs")
        print("W49_DRAFT_ASSET", path.name, path.stat().st_size, digest(path), flush=True)


def download(names, folder):
    row = get_stage()
    folder.mkdir(parents=True, exist_ok=True)
    for name in names:
        hits = [x for x in row["assets"] if x["name"] == name]
        if len(hits) != 1:
            raise ValueError("Expected one authenticated draft asset: " + name)
        asset = hits[0]
        path = folder / name
        if path.exists():
            raise ValueError("Refuse to overwrite downloaded package")
        part = path.with_suffix(path.suffix + ".part")
        try:
            with part.open("wb") as stream:
                call("api", "-H", "Accept: application/octet-stream",
                     f"repos/{REPO}/releases/assets/{asset['id']}", stdout=stream)
            if part.stat().st_size != asset["size"] or (asset.get("digest") and asset["digest"] != "sha256:" + digest(part)):
                raise ValueError("Authenticated download differs from draft asset")
            part.replace(path)
        finally:
            part.unlink(missing_ok=True)
        print("W49_DRAFT_DOWNLOAD", name, digest(path), flush=True)


def pack_web(pages, output):
    manifest = json.loads((pages / "manifest.json").read_text())
    sha, _, _ = context()
    if manifest["version"] != sha:
        raise ValueError("Wrong Web candidate")
    public = pages / "public"
    with zipfile.ZipFile(output, "x", zipfile.ZIP_STORED) as archive:
        for file in sorted(public.rglob("*")):
            if file.is_file():
                if file.is_symlink():
                    raise ValueError("Unexpected Web symlink")
                archive.write(file, "public/" + file.relative_to(public).as_posix())
        archive.write(pages / "manifest.json", "manifest.json")
        archive.write(ROOT / "review/serve-w49-preview.py", "serve-preview.py")
        archive.writestr("READ_ME.txt", "Private W49 candidate; do not redistribute. Extract all files, run python serve-preview.py, open http://127.0.0.1:8765. Keep this local origin and port across test upgrades. This is not the public site or its save data. Do not clear site storage. Stop the server with Ctrl+C.\n")


def finalize(folder):
    sha, stage, final = context()
    row = get_stage()
    verify_no_final_tag(final)
    expected = set(FINAL_ASSETS) | {"SHA256SUMS.txt","W49_CLOUD_QA.json","W49_FEED_QA.json"}
    if any(not (folder / name).is_file() for name in expected):
        raise ValueError("Final candidate package set incomplete")
    for name in expected:
        assets = [a for a in row["assets"] if a["name"] == name]
        if len(assets) != 1 or assets[0]["size"] != (folder/name).stat().st_size or (assets[0].get("digest") and assets[0]["digest"] != "sha256:" + digest(folder/name)):
            raise ValueError("Final verified draft asset mismatch: " + name)
    # Only remove the disposable intermediate export after both wrapped
    # and updater ZIPs have been independently checked and uploaded.
    for asset in row["assets"]:
        if asset["name"] == TEMP_ASSET:
            call("api", "--method", "DELETE", f"repos/{REPO}/releases/assets/{asset['id']}", "--silent")
    row = get_stage()
    if {a["name"] for a in row["assets"]} != expected:
        raise ValueError("Unexpected final draft assets")
    body = (ROOT / "docs/W49_DRAFT_RELEASE_NOTES.md").read_text(encoding="utf-8")
    body += "\n\nExact source: " + sha + "\nActions run: " + os.environ.get("GITHUB_RUN_ID","") + "\nDo not publish until owner acceptance. Existing stable feed remains unchanged."
    data = json.dumps({"tag_name":final,"target_commitish":sha,"name":"Ragnarok QVTD 0.3.6.1-vv49.8 - PRIVATE REVIEW","body":body,"draft":True,"prerelease":True,"make_latest":"false"})
    result = subprocess.run(["gh","api","--method","PATCH",f"repos/{REPO}/releases/{row['id']}","--input","-"],input=data,text=True, encoding="utf-8",capture_output=True,check=True)
    updated = json.loads(result.stdout)
    assert_draft(updated,sha)
    if updated["tag_name"] != final:
        raise ValueError("Final draft tag mismatch")
    print("W49_DRAFT_READY",updated["html_url"],updated["id"],sha,flush=True)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary,"a",encoding="utf-8") as stream:
            stream.write("\n## Private W49 candidate\n\n" + updated["html_url"] + "\n\nDraft only; signed PC/APK and local Web preview. No stable feed, no production deployment. Device and owner acceptance remain required.\n")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    sub = cli.add_subparsers(dest="command",required=True)
    sub.add_parser("ensure")
    u = sub.add_parser("upload")
    u.add_argument("paths",nargs="+",type=Path)
    g = sub.add_parser("download")
    g.add_argument("--folder",required=True,type=Path)
    g.add_argument("names",nargs="+")
    w = sub.add_parser("pack-web")
    w.add_argument("--pages",required=True,type=Path)
    w.add_argument("--output",required=True,type=Path)
    z = sub.add_parser("finalize")
    z.add_argument("--folder",required=True,type=Path)
    args=cli.parse_args()
    if args.command=="ensure": ensure()
    elif args.command=="upload": upload(args.paths)
    elif args.command=="download": download(args.names,args.folder)
    elif args.command=="pack-web": pack_web(args.pages,args.output)
    else: finalize(args.folder)


if __name__=="__main__":
    main()
