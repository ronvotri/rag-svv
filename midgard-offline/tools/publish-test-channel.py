#!/usr/bin/env python3
"""Publish the verified native release. Stable requires a separate exact sequence approval."""
from pathlib import Path
import json
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REPO = "ronvotri/rag-svv"
FEED_TAG = "test-channel"
# Everything a tester or the updater needs; private QA/preview files are removed.
PUBLIC = {"VotriValley-PC.zip", "VotriValley-Android.apk", "windows-game.zip", "updates-windows.json",
          "updates-android.json", "delta-windows.json", "delta-android.json", "SHA256SUMS.txt"}
FEEDS = ("updates-windows.json", "updates-android.json")


def gh(*args, **kwargs):
    return subprocess.run(["gh", *map(str, args)], check=True, **kwargs)


def releases():
    raw = gh("api", "--paginate", "--slurp", f"repos/{REPO}/releases?per_page=100",
             capture_output=True, text=True, encoding="utf-8").stdout
    return [row for page in json.loads(raw) for row in page]


def plan(rows, tag, sha):
    """Return the draft to open and the asset ids to delete first."""
    found = [r for r in rows if r["tag_name"] == tag]
    if len(found) != 1 or not found[0]["draft"] or found[0]["target_commitish"] != sha:
        raise ValueError("Expected exactly one verified draft for this commit")
    names = {a["name"] for a in found[0]["assets"]}
    if not PUBLIC <= names:
        raise ValueError("Verified draft is missing: " + ", ".join(sorted(PUBLIC - names)))
    return found[0], [a["id"] for a in found[0]["assets"] if a["name"] not in PUBLIC]


def main():
    sha = os.environ["GITHUB_SHA"]
    sequence = json.loads((ROOT / "config/client-updates.json").read_text())["sequence"]
    approved = json.loads((ROOT / "config/test-channel.json").read_text())["publish_sequence"]
    if sequence != approved:
        print("TEST_CHANNEL_SKIPPED sequence not approved for publishing", sequence)
        return
    stable = json.loads((ROOT / "config/test-channel.json").read_text()).get("stable_sequence") == sequence
    tag = f"native-client-{sequence}"
    row, extra = plan(releases(), tag, sha)
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)
        gh("release", "download", tag, "--repo", REPO, "--dir", folder,
           *[arg for name in FEEDS for arg in ("--pattern", name)])
        for asset in extra:
            gh("api", "--method", "DELETE", f"repos/{REPO}/releases/assets/{asset}", "--silent")
        body = json.dumps({"draft": False, "prerelease": True, "make_latest": "false",
                           "name": f"BẢN THỬ {sequence} - chưa phát hành chính thức",
                           "body": "Bản thử để nghiệm thu, chưa thử trên thiết bị thật. Sao lưu Save trước khi cài.\n\nSource: " + sha})
        if stable:
            body = json.dumps({"draft": False, "prerelease": False, "make_latest": "true",
                "name": f"Votri Valley 0.3.6.1 · {sequence} · PC và Android",
                "body": "HUD di động gọn hơn, thanh máu MVP và thời gian chiêu, Việt hóa Đền Aruna, tổ đội Wi-Fi bằng mã 6 số.\n\nWindows: mở VotriValley.exe. Android: xác nhận cài đè APK, giữ nguyên ứng dụng cũ. Nên sao lưu trước khi cập nhật. Chưa kiểm thử cài đè trên điện thoại thật.\n\nSource: " + sha})
        gh("api", "--method", "PATCH", f"repos/{REPO}/releases/{row['id']}", "--input", "-", "--silent",
           input=body, text=True, encoding="utf-8")
        if not any(r["tag_name"] == FEED_TAG for r in releases()):
            gh("release", "create", FEED_TAG, "--repo", REPO, "--target", sha, "--prerelease", "--latest=false",
               "--title", "Kênh thử (không phải bản chính thức)", "--notes", "Feed cho người bật Kênh thử trong game.")
        gh("release", "upload", FEED_TAG, *[folder / name for name in FEEDS], "--repo", REPO, "--clobber")
    print("TEST_CHANNEL_READY", tag)


if __name__ == "__main__":
    main()
