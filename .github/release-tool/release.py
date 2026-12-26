#!/usr/bin/env python3
"""One release tool for Ragnarok QVTD: plan, stage, publish, verify.

Lives under .github/ on purpose: editing it never triggers a game build or a
Web deploy. Game sources are read from a separate checkout (--source).
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import traceback
import urllib.request
import zipfile
from pathlib import Path

REPO = "ronvotri/rag-svv"
ROOT_URL = f"https://github.com/{REPO}/releases/"
for _stream in (sys.stdout, sys.stderr):
    _stream.reconfigure(encoding="utf-8")
FEED_TAG = "test-channel"
ENTRY = {"windows": "Game.exe", "android": "com.votrivalley.midgardsvvoffline"}
PACKAGE = {"windows": "windows-game.zip", "android": "VotriValley-Android.apk"}
FEEDS = ("updates-windows.json", "updates-android.json")
# Release asset file names are fixed: signed manifests and the delta updater
# point at them. Only the display label changes.
PUBLIC = {
    "VotriValley-PC.zip": "Ragnarok QVTD - PC Windows (tải tệp này)",
    "VotriValley-Android.apk": "Ragnarok QVTD - Android APK (tải tệp này)",
    "windows-game.zip": "zz dữ liệu cập nhật tự động PC - không cần tải",
    "updates-windows.json": "zz updater: manifest PC",
    "updates-android.json": "zz updater: manifest Android",
    "delta-windows.json": "zz updater: chỉ mục delta PC",
    "delta-android.json": "zz updater: chỉ mục delta Android",
    "SHA256SUMS.txt": "zz mã kiểm tra SHA-256",
}
PROOFS = ("NATIVE_BUILD.json", "WINDOWS_NATIVE_BUILD.json", "ANDROID_UPDATE_IDENTITY.json")
MODES = ("build-public", "build-only", "publish-draft")


def need(condition, message):
    if not condition:
        raise SystemExit("RELEASE_REFUSED: " + message)


def gh(*args, **kwargs):
    return subprocess.run(["gh", *map(str, args)], check=True, **kwargs)


def api(path, method="GET", data=None):
    args = ["api", "--method", method, f"repos/{REPO}/{path}"]
    if data is not None:
        args += ["--input", "-"]
    out = gh(*args, input=None if data is None else json.dumps(data),
             capture_output=True, text=True, encoding="utf-8").stdout
    return json.loads(out) if out.strip() else {}


def releases():
    raw = gh("api", "--paginate", "--slurp", f"repos/{REPO}/releases?per_page=100",
             capture_output=True, text=True, encoding="utf-8").stdout
    return [r for page in json.loads(raw) for r in page]


def by_tag(tag, rows=None):
    found = [r for r in (releases() if rows is None else rows) if r["tag_name"] == tag]
    need(len(found) <= 1, "nhiều release cùng tag " + tag)
    return found[0] if found else None


def sha(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def outputs(**values):
    target = os.environ.get("GITHUB_OUTPUT")
    for key, value in values.items():
        print(f"{key}={value}", flush=True)
        if target:
            with open(target, "a", encoding="utf-8") as stream:
                stream.write(f"{key}={value}\n")


def note(text):
    """Visible in the run page and readable through the public checks API."""
    print("::notice title=release::" + text.replace("%", "%25").replace("\n", "%0A"), flush=True)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as stream:
            stream.write(text + "\n\n")


def source_config(source):
    return json.loads((source / "midgard-offline/config/client-updates.json").read_text(encoding="utf-8"))


# ---------------------------------------------------------------- plan

def normalize(request):
    """Validate a release request. Pure, so it is unit-testable."""
    mode = request.get("mode", "build-public")
    channel = request.get("channel", "beta")
    source = str(request.get("source", ""))
    need(mode in MODES, "mode phải là " + " / ".join(MODES))
    need(channel in ("beta", "stable"), "channel phải là beta hoặc stable")
    need(re.fullmatch(r"[0-9a-f]{40}", source), "source phải là commit SHA đủ 40 ký tự")
    draft = int(request.get("draft_release_id") or 0)
    need(mode != "publish-draft" or draft > 0 or (draft == 0 and request.get("reuse_staging") is True), "publish-draft cần draft_release_id")
    web = request.get("web", True)
    web = web if isinstance(web, bool) else str(web).lower() == "true"
    return {"mode": mode, "channel": channel, "source": source, "draft": draft,
            "web": web, "approval": int(request.get("stable_approval") or 0)}


def check_channel(channel, approval, sequence):
    need(channel != "stable" or approval == sequence,
         f"stable cần chủ dự án phê duyệt đúng build: stable_approval={sequence}")


def plan(args):
    if os.environ.get("EVENT_NAME") == "workflow_dispatch":
        request = json.loads(os.environ["DISPATCH_INPUTS"])
    else:
        request = json.loads(Path(args.request).read_text(encoding="utf-8"))
    value = normalize(request)
    outputs(mode=value["mode"], channel=value["channel"], source=value["source"],
            keep_draft=str(request.get("keep_draft") is True).lower(),
            draft=value["draft"], web=str(value["web"]).lower(), approval=value["approval"])


def stage(args):
    """Check the version and create (or reuse) the private draft for this run."""
    config = source_config(args.source)
    sequence, version = config["sequence"], config["version"]
    check_channel(args.channel, args.approval, sequence)
    if args.mode == "publish-draft":
        if args.draft:
            row = api(f"releases/{args.draft}")
        else:
            row = by_tag(f"private-build-{sequence}-{args.sha[:12]}")
            need(row and row["draft"], "missing matching private build")
        need(row["draft"] and row["tag_name"] in {f"private-build-{sequence}-{args.sha[:12]}", f"private-build-{sequence}-{args.sha[:12]}-dry"}, "Wrong staging tag")
        need(row["target_commitish"] == args.sha, "draft không thuộc commit được yêu cầu")
        staging = row["id"]
    else:
        rows = releases()
        if args.mode == "build-public":
            need(by_tag(f"native-client-{sequence}", rows) is None,
                 f"build {sequence} đã tồn tại; tăng sequence trong client-updates.json")
        tag = f"private-build-{sequence}-{args.sha[:12]}" + ("-dry" if args.mode == "build-only" else "")
        row = by_tag(tag, rows)
        if row is None:
            row = api("releases", "POST", {
                "tag_name": tag, "target_commitish": args.sha, "draft": True, "prerelease": True,
                "make_latest": "false", "name": f"PRIVATE BUILD {sequence} - DO NOT PUBLISH",
                "body": "Staging draft for authenticated build transfer."})
        need(row["draft"] and row["target_commitish"] == args.sha, "draft tạm không khớp")
        staging = row["id"]
    outputs(sequence=sequence, version=version, publisher=version.split("-")[0], staging=staging)


# ---------------------------------------------------------------- draft transfer

def gh_upload(tag, *paths):
    # A just-created draft can be missing from the CLI's tag lookup for a moment.
    for attempt in range(5):
        try:
            return gh("release", "upload", tag, *paths, "--repo", REPO, "--clobber")
        except subprocess.CalledProcessError:
            if attempt == 4:
                raise
            time.sleep(5 * (attempt + 1))


def upload(args):
    row = api(f"releases/{args.release}")
    need(row["draft"], "chỉ upload vào draft tạm")
    for path in args.paths:
        path = path.resolve(strict=True)
        gh_upload(row["tag_name"], path)
        print("UPLOADED", path.name, sha(path), flush=True)


def fetch_asset(asset, path):
    with path.open("wb") as stream:
        gh("api", "-H", "Accept: application/octet-stream",
           f"repos/{REPO}/releases/assets/{asset['id']}", stdout=stream)
    need(path.stat().st_size == asset["size"], "tải thiếu: " + asset["name"])
    need(not asset.get("digest") or asset["digest"] == "sha256:" + sha(path), "sai SHA-256: " + asset["name"])


def assets(release_id):
    return {a["name"]: a for a in api(f"releases/{release_id}")["assets"]}


def fetch(args):
    have = assets(args.release)
    args.folder.mkdir(parents=True, exist_ok=True)
    for name in args.names:
        need(name in have, "draft thiếu " + name)
        fetch_asset(have[name], args.folder / name)


# ---------------------------------------------------------------- signature checks

def public_key(source):
    from cryptography.hazmat.primitives import serialization
    return serialization.load_pem_public_key(
        (source / "midgard-offline/config/client-update-public.pem").read_bytes())


def open_envelope(raw, key):
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.asymmetric import padding
    envelope = json.loads(raw)
    payload = base64.b64decode(envelope["payload"], validate=True)
    key.verify(base64.b64decode(envelope["signature"], validate=True), payload,
               padding.PKCS1v15(), hashes.SHA256())
    return json.loads(payload)


def anonymous(url, limit, ranged=False):
    headers = {"User-Agent": "Ragnarok-QVTD-release-QA", "Accept-Encoding": "identity",
               "Cache-Control": "no-cache"}
    if ranged:
        headers["Range"] = "bytes=0-1023"
    for attempt in range(8):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60) as res:
                return res.status, res.headers, res.read(limit)
        except OSError:
            if attempt == 7:
                raise
            time.sleep(min(2 ** attempt, 20))


def feed(source, where):
    """Signed payloads actually served: where is 'latest/download' or 'download/<tag>'."""
    key = public_key(source)
    result = {}
    for platform in ENTRY:
        _, _, raw = anonymous(f"{ROOT_URL}{where}/updates-{platform}.json", 65536)
        data = open_envelope(raw, key)
        need(data["app"] == "votri.rag-svv" and data["platform"] == platform
             and data["entry"] == ENTRY[platform], "feed sai định danh " + platform)
        result[platform] = data
    return result


def wait_feed(source, where, sequence):
    for _ in range(40):
        found = feed(source, where)
        if all(d["sequence"] == sequence for d in found.values()):
            return found
        time.sleep(6)
    need(False, f"feed {where} chưa phục vụ {sequence}: " + str({p: d['sequence'] for p, d in found.items()}))


# ---------------------------------------------------------------- publish

def release_body(sequence, version, channel, commit, extra):
    head = "Bản chính thức (stable)" if channel == "stable" else "Public Beta"
    how = ("Game đang cài sẽ tự báo bản mới." if channel == "stable" else
           "Trong game: Cập nhật → bật **Nhận bản beta (tự nguyện)** → Kiểm tra bản mới.")
    return (f"# Ragnarok: Quái Vật Trỗi Dậy (Ragnarok QVTD) - {head}\n\n"
            f"Phiên bản **{version} · Build {sequence}**.\n\n"
            "## Người chơi chỉ cần một tệp\n\n"
            f"- **PC Windows:** [VotriValley-PC.zip]({ROOT_URL}download/native-client-{sequence}/VotriValley-PC.zip)"
            " - giải nén hết rồi chạy VotriValley.exe.\n"
            f"- **Android:** [VotriValley-Android.apk]({ROOT_URL}download/native-client-{sequence}/VotriValley-Android.apk)"
            " - cài đè, không gỡ bản cũ. Nên sao lưu Save trước.\n\n"
            f"{how}\n\nCác tệp còn lại là dữ liệu kỹ thuật của trình cập nhật.\n\n"
            f"{extra}\n\n**Giới hạn:** kiểm thử chạy trên máy ảo CI. Chưa nghiệm thu trên điện thoại Android thật, "
            "chưa thử mở Save thật của người chơi, chưa thử Wi-Fi giữa hai thiết bị thật.\n\n"
            f"Source: {commit}\n")


def publish(args):
    source, commit = args.source, args.sha
    config = source_config(source)
    sequence, version = config["sequence"], config["version"]
    tag = f"native-client-{sequence}"
    channel = args.channel
    check_channel(channel, args.approval, sequence)
    row = api(f"releases/{args.release}")
    need(row["target_commitish"] == commit, "release không thuộc commit " + commit)
    others = by_tag(tag)
    need(others is None or others["id"] == row["id"], "tag đã thuộc release khác: " + tag)
    # Never move a feed backwards. A stable promotion may trail a newer beta.
    need(all(d["sequence"] <= sequence for d in feed(source, "latest/download").values()),
         f"stable đã mới hơn {sequence}")
    beta_ahead = any(d["sequence"] > sequence for d in feed(source, f"download/{FEED_TAG}").values())
    need(not beta_ahead or channel == "stable", f"beta đã mới hơn {sequence}")

    archive_tag = f"private-evidence-{sequence}-{commit[:12]}"
    archive = by_tag(archive_tag)
    have = {a["name"]: a for a in row["assets"]}
    kept = dict(have)
    if archive:
        for a in archive["assets"]:
            kept.setdefault(a["name"], a)
    required = set(PUBLIC) - {"SHA256SUMS.txt"}
    need(required <= set(have), "release thiếu: " + ", ".join(sorted(required - set(have))))
    need(all(n in kept for n in PROOFS), "thiếu báo cáo build native")

    with tempfile.TemporaryDirectory(prefix="qvtd-publish-") as temp:
        folder = Path(temp)
        for name in (*sorted(required), *PROOFS):
            fetch_asset(have.get(name) or kept[name], folder / name)
        # Signatures, sizes, hashes, package ids, certificate, save namespace.
        env = dict(os.environ)
        subprocess.run([sys.executable, str(source / "midgard-offline/tools/verify-native-release-package.py"),
                        "--folder", str(folder), "--commit", commit], check=True, env=env)
        for platform in ENTRY:
            index = json.loads((folder / f"delta-{platform}.json").read_text(encoding="utf-8"))
            need(index.get("sequence") == sequence and index.get("platform") == platform, "delta sai " + platform)

        public = {n for n in PUBLIC if n != "SHA256SUMS.txt"}
        sums = "".join(f"{sha(folder / n)}  {n}\n" for n in sorted(public)).encode("ascii")
        (folder / "public").mkdir()
        (folder / "public/SHA256SUMS.txt").write_bytes(sums)

        # Preview builds and QA evidence stay private, byte for byte.
        private = [a for n, a in have.items() if n not in PUBLIC]
        stale_sums = have.get("SHA256SUMS.txt", {}).get("digest") != "sha256:" + hashlib.sha256(sums).hexdigest()
        if private or stale_sums:
            if archive is None:
                archive = api("releases", "POST", {
                    "tag_name": archive_tag, "target_commitish": commit, "draft": True, "prerelease": True,
                    "make_latest": "false", "name": f"PRIVATE QA {sequence} - DO NOT PUBLISH",
                    "body": "Private preview and QA evidence."})
            need(archive["draft"], "kho bằng chứng phải là draft")
            saved = {a["name"] for a in archive["assets"]}
            # The original checksum list still covers private files: keep it too.
            for a in private + ([have["SHA256SUMS.txt"]] if stale_sums and "SHA256SUMS.txt" in have else []):
                if a["name"] not in saved:
                    path = folder / a["name"]
                    if not path.exists():
                        fetch_asset(a, path)
                    gh_upload(archive_tag, path)
                current = assets(archive["id"])
                saved_copy = current.get(a["name"], {})
                need((saved_copy.get("size"), saved_copy.get("digest")) == (a["size"], a.get("digest")),
                     "chưa lưu được " + a["name"])
                gh("api", "--method", "DELETE", f"repos/{REPO}/releases/assets/{a['id']}", "--silent")
        if stale_sums:
            gh_upload(row["tag_name"], folder / "public/SHA256SUMS.txt")

        have = assets(row["id"])
        need(set(have) == set(PUBLIC), "bộ tệp public không đúng: " + ", ".join(sorted(have)))
        for name, label in PUBLIC.items():
            api(f"releases/assets/{have[name]['id']}", "PATCH", {"label": label})

        notes = args.notes.read_text(encoding="utf-8") if args.notes and args.notes.is_file() else ""
        stable = channel == "stable"
        api(f"releases/{row['id']}", "PATCH", {
            "tag_name": tag, "target_commitish": commit, "draft": False, "prerelease": not stable,
            "make_latest": "true" if stable else "false",
            "name": f"Ragnarok QVTD {version} - {'Stable' if stable else 'Public Beta'} ({sequence})",
            "body": release_body(sequence, version, channel, commit, notes)})

        if by_tag(FEED_TAG) is None:
            gh("release", "create", FEED_TAG, "--repo", REPO, "--target", commit, "--prerelease",
               "--latest=false", "--title", "Kênh thử (không phải bản chính thức)",
               "--notes", "Feed cho người bật Nhận bản beta trong game.")
        if not beta_ahead:
            gh_upload(FEED_TAG, *[folder / n for n in FEEDS])
    note(f"Đã public {channel}: {ROOT_URL}tag/{tag}")


# ---------------------------------------------------------------- post-release verification

def verify_live(args):
    source = args.source
    config = source_config(source)
    sequence, version = config["sequence"], config["version"]
    base = f"{ROOT_URL}download/native-client-{sequence}/"
    if args.channel == "stable":
        beta = stable = wait_feed(source, "latest/download", sequence)
        need(all(d["sequence"] >= sequence for d in feed(source, f"download/{FEED_TAG}").values()),
             "kênh beta tụt sau stable")
    else:
        beta = wait_feed(source, f"download/{FEED_TAG}", sequence)
        stable = feed(source, "latest/download")
        need(all(d["sequence"] < sequence for d in stable.values()), "beta đã lọt sang stable")
    for platform, data in beta.items():
        need(data["url"] == base + PACKAGE[platform] and data["version"] == version, "manifest sai URL")
        status, headers, raw = anonymous(data["url"], 1024, ranged=True)
        need(status == 206 and headers.get("Content-Range", "").endswith("/" + str(data["size"]))
             and raw[:4] == b"PK\x03\x04", "gói cập nhật không tải được " + platform)
        _, _, index = anonymous(base + f"delta-{platform}.json", 2 * 1024 * 1024)
        need(json.loads(index)["sequence"] == sequence, "delta public sai")
    for name in ("VotriValley-PC.zip", "VotriValley-Android.apk"):
        status, _, raw = anonymous(base + name, 1024, ranged=True)
        need(status == 206 and raw[:4] == b"PK\x03\x04", "link người chơi hỏng: " + name)
    served = {p: d["sequence"] for p, d in stable.items()}
    note("\n".join([
        f"Ragnarok QVTD {version} (Build {sequence}) - đã kiểm tra bằng truy cập ẩn danh",
        f"Android: {base}VotriValley-Android.apk",
        f"PC: {base}VotriValley-PC.zip",
        f"Feed stable đang phục vụ: {served}; kênh công bố: {args.channel}"]))


def download_url(url, path, data):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Ragnarok-QVTD-release-QA"}),
                                timeout=600) as res, path.open("wb") as out:
        shutil.copyfileobj(res, out, 1024 * 1024)
    need(path.stat().st_size == data["size"] and sha(path) == data["sha256"], "gói tải về sai hash")


def upgrade_test(args):
    """Real signed launcher: install an older published build, then the new one."""
    source = args.source
    sequence = source_config(source)["sequence"]
    key = public_key(source)
    older = sorted((r for r in releases() if re.fullmatch(r"native-client-\d+", r["tag_name"])
                    and not r["draft"] and not r["prerelease"]
                    and int(r["tag_name"].rsplit("-", 1)[1]) < sequence),
                   key=lambda r: int(r["tag_name"].rsplit("-", 1)[1]))
    need(older, "không có bản stable cũ để thử nâng cấp")
    old_tag = older[-1]["tag_name"]
    with tempfile.TemporaryDirectory(prefix="qvtd-upgrade-") as temp:
        root = Path(temp)
        steps = []
        for label, where in (("old", f"download/{old_tag}"), ("new", None)):
            folder = root / label
            folder.mkdir()
            manifest = folder / "updates-windows.json"
            package = folder / "windows-game.zip"
            if label == "new" and args.new_dir:
                shutil.copy2(args.new_dir / manifest.name, manifest)
                shutil.copy2(args.new_dir / package.name, package)
            else:
                new_feed = "latest/download" if args.channel == "stable" else f"download/{FEED_TAG}"
                url = ROOT_URL + (where or new_feed) + "/updates-windows.json"
                _, _, raw = anonymous(url, 65536)
                manifest.write_bytes(raw)
                data = open_envelope(raw, key)
                download_url(data["url"], package, data)
            steps.append((open_envelope(manifest.read_bytes(), key)["sequence"], manifest, package))
        need(steps[1][0] == sequence, "feed chưa trỏ tới bản mới")
        installed = root / "install"
        installed.mkdir()
        if args.new_dir:
            with zipfile.ZipFile(args.new_dir / "VotriValley-PC.zip") as archive:
                launcher_bytes = archive.read("VotriValley.exe")
        else:
            # The launcher players already have: the one in the old public ZIP.
            old_zip = root / "old-pc.zip"
            urllib.request.urlretrieve(f"{ROOT_URL}download/{old_tag}/VotriValley-PC.zip", old_zip)
            with zipfile.ZipFile(old_zip) as archive:
                launcher_bytes = archive.read("VotriValley.exe")
        launcher = installed / "VotriValley.exe"
        launcher.write_bytes(launcher_bytes)
        profile = root / "disposable-user"
        profile.mkdir()
        canary = profile / "save-upgrade-canary.bin"
        canary.write_bytes(b"updater must never rewrite this")
        before = sha(canary)
        (installed / "svv-client.json").write_text(
            json.dumps({"app": "votri.rag-svv", "user_home": str(profile)}))
        for number, manifest, package in steps:
            for command in ("--validate", "--install"):
                subprocess.run([str(launcher), command, str(manifest), str(package)], check=True, timeout=600)
            pointer = json.loads((installed / "current.json").read_text())
            need(pointer["id"].startswith(f"{number}-") and sha(canary) == before, "nâng cấp thất bại")
        previous = json.loads((installed / "previous.json").read_text())
        need(previous["id"].startswith(f"{steps[0][0]}-"), "không giữ bản cũ để quay về")
    note(f"Nâng cấp Windows {steps[0][0]} -> {sequence} bằng launcher thật: PASS "
         "(cài đè, giữ bản cũ, không đụng thư mục người dùng)")


# ---------------------------------------------------------------- web

def web_fetch(args):
    """Get the exact Web package that passed QA; never rebuild it here."""
    config = source_config(args.source)
    archive_tag = f"private-evidence-{config['sequence']}-{args.sha[:12]}"
    found = None
    # The release list can lag for a moment after publish moved the package.
    for attempt in range(6):
        for row in (by_tag(archive_tag), api(f"releases/{args.release}")):
            for a in (row or {}).get("assets", []):
                if a["name"] in ("Web-preview.zip", "W49-Web-preview.zip"):
                    found = found or a
        if found:
            break
        time.sleep(10)
    need(found, "không có gói Web đã QA")
    args.output.mkdir(parents=True, exist_ok=False)
    package = args.output / found["name"]
    fetch_asset(found, package)
    with zipfile.ZipFile(package) as archive:
        need(archive.testzip() is None, "gói Web hỏng")
        for info in archive.infolist():
            name = info.filename
            if name != "manifest.json" and not name.startswith("public/"):
                continue
            need(".." not in Path(name).parts and not Path(name).is_absolute(), "đường dẫn lạ trong zip")
            archive.extract(info, args.output)
    package.unlink()
    manifest = json.loads((args.output / "manifest.json").read_text(encoding="utf-8"))
    need(manifest["version"] == args.sha, "gói Web thuộc commit khác")
    sys.path.insert(0, str(args.source / "midgard-offline/tools"))
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "pages", args.source / "midgard-offline/tools/prepare-original-web-deploy.py")
    pages = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(pages)
    pages.verify_public_manifest(args.output / "public", manifest)


def web_live(args):
    """Boot the public site in Chromium, then restart it with the network off."""
    import importlib.util
    from playwright.sync_api import sync_playwright
    spec = importlib.util.spec_from_file_location(
        "liveqa", args.source / "midgard-offline/review/run-live-web-qa.py")
    qa = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(qa)
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader"])
        context = browser.new_context(viewport={"width": 1280, "height": 720}, service_workers="allow")
        # A headless temporary profile gets less storage than the game needs
        # (about 1 GB). Give this test origin 2 GB, like the pre-deploy QA.
        anchor = context.new_page()
        session = context.new_cdp_session(anchor)
        default = session.send("Storage.getUsageAndQuota", {"origin": qa.ORIGIN})["quota"]
        session.send("Storage.overrideQuotaForOrigin", {"origin": qa.ORIGIN, "quotaSize": qa.CANDIDATE_QA_QUOTA})
        page = qa.browser_boot(context, "/", args.sha, {})
        qa.wait_offline_marker(page, args.sha, timeout=180)
        page.close()
        context.set_offline(True)
        qa.browser_boot(context, "/", args.sha, {}).close()
        context.close()
        browser.close()
    note(f"Web thật khởi động và mở lại khi ngắt mạng trên Chromium: PASS ({args.sha[:12]}; "
         f"hạn mức lưu trữ test 2 GB, mặc định của máy CI {default // 1048576} MB)")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    sub = cli.add_subparsers(dest="command", required=True)

    def command(name, function, *flags):
        p = sub.add_parser(name)
        p.set_defaults(function=function)
        for flag, options in flags:
            p.add_argument(flag, **options)
        return p

    source = ("--source", {"type": Path, "required": True})
    commit = ("--sha", {"required": True})
    release = ("--release", {"type": int, "required": True})
    channel = ("--channel", {"choices": ["beta", "stable"], "required": True})
    approval = ("--approval", {"type": int, "default": 0})
    command("plan", plan, ("--request", {"default": ".github/release-request.json"}))
    command("stage", stage, source, commit, channel, approval,
            ("--mode", {"choices": MODES, "required": True}), ("--draft", {"type": int, "default": 0}))
    command("upload", upload, release, ("paths", {"nargs": "+", "type": Path}))
    command("fetch", fetch, release, ("--folder", {"type": Path, "required": True}), ("names", {"nargs": "+"}))
    command("publish", publish, source, commit, release, channel, approval, ("--notes", {"type": Path}))
    command("verify-live", verify_live, source, channel)
    command("upgrade-test", upgrade_test, source, ("--new-dir", {"type": Path}),
            ("--channel", {"choices": ["beta", "stable"], "default": "beta"}))
    command("web-fetch", web_fetch, source, commit, release, ("--output", {"type": Path, "required": True}))
    command("web-live", web_live, source, commit)
    args = cli.parse_args()
    try:
        args.function(args)
    except BaseException as error:
        # Job logs need a login; annotations do not. Never include secrets here.
        where = traceback.extract_tb(error.__traceback__)[-1]
        text = f"{args.command}: {type(error).__name__}: {str(error)[:600]} (dòng {where.lineno})"
        print("::error title=release::" + text.replace("%", "%25").replace("\n", "%0A"), flush=True)
        raise


if __name__ == "__main__":
    main()
