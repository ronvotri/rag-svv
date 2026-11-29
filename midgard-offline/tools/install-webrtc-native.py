#!/usr/bin/env python3
"""Install a checksum-pinned official WebRTC extension into a private client.

Only the official addon directory is copied. Binaries remain in ignored work/
and are fetched by the build runner; no runtime download or room server exists.
Godot Web exports use the built-in implementation and skip this installer.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import subprocess
import tempfile
import urllib.error
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "config/webrtc-native.json"
DEFAULT_CACHE = ROOT / "work/wave35/webrtc-native.zip"
PREFIX = "addons/webrtc_native/"
MANIFEST = PREFIX + "webrtc_native.gdextension"
LICENSES = ("webrtc-native", "libdatachannel", "usrsctp", "libsrtp", "plog", "mbedtls", "libjuice")
PLATFORMS = ("native", "windows", "linux", "android", "web")


def load_pin() -> dict:
    pin = json.loads(CONFIG.read_text(encoding="utf-8"))
    if (not pin["url"].startswith("https://github.com/godotengine/webrtc-native/releases/download/")
            or len(pin["sha256"]) != 64 or int(pin["size"]) <= 0
            or pin["manifest"] != MANIFEST):
        raise ValueError("Invalid official WebRTC pin")
    return pin


def verify_archive(path: Path, pin: dict) -> None:
    if path.stat().st_size != int(pin["size"]):
        raise ValueError("WebRTC archive size differs from reviewed pin")
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    if digest != pin["sha256"]:
        raise ValueError("WebRTC archive checksum differs from reviewed pin")


def download_archive(cache: Path, pin: dict) -> None:
    cache.parent.mkdir(parents=True, exist_ok=True)
    handle, temporary = tempfile.mkstemp(prefix="webrtc-", suffix=".part", dir=cache.parent)
    os.close(handle)
    part = Path(temporary)
    try:
        try:
            request = urllib.request.Request(pin["url"], headers={"User-Agent": "rag-svv-build"})
            with urllib.request.urlopen(request, timeout=60) as response, part.open("wb") as output:
                count = 0
                while block := response.read(1024 * 1024):
                    count += len(block)
                    if count > int(pin["size"]):
                        raise ValueError("WebRTC download exceeds reviewed size")
                    output.write(block)
        except urllib.error.URLError:
            # Windows Python may lack the system issuer while Schannel has it.
            # curl verifies TLS too; never retry with --insecure or disabled CA.
            curl = shutil.which("curl.exe") or shutil.which("curl")
            if curl is None:
                raise
            subprocess.run([curl, "--fail", "--location", "--silent", "--show-error",
                            "--proto", "=https", "--proto-redir", "=https", "--tlsv1.2",
                            "--max-time", "180", "--max-filesize", str(pin["size"]),
                            "--output", str(part), pin["url"]],
                           check=True, timeout=190)
        verify_archive(part, pin)
        os.replace(part, cache)
    finally:
        part.unlink(missing_ok=True)


def validated_members(archive: zipfile.ZipFile) -> list[zipfile.ZipInfo]:
    entries = archive.infolist()
    if len(entries) > 128 or sum(entry.file_size for entry in entries) > 512 * 1024 * 1024:
        raise ValueError("Unexpected WebRTC archive bounds")
    seen: set[str] = set()
    files: list[zipfile.ZipInfo] = []
    for entry in entries:
        # ZipInfo.filename normalizes Windows backslashes. Inspect the raw
        # central-directory name too, so platform-dependent traversal cannot
        # become an apparently safe path before validation.
        name = entry.orig_filename
        path = PurePosixPath(name)
        mode = entry.external_attr >> 16
        if (name != entry.filename or "\\" in name or ":" in name or path.is_absolute() or ".." in path.parts
                or stat.S_ISLNK(mode) or entry.flag_bits & 1
                or entry.file_size > 64 * 1024 * 1024):
            raise ValueError("Unsafe WebRTC archive member")
        if name == "addons/" and entry.is_dir():
            continue
        if not name.startswith(PREFIX):
            raise ValueError("Unexpected file outside official WebRTC addon")
        normalized = name.rstrip("/").casefold()
        if normalized in seen:
            raise ValueError("Duplicate WebRTC archive destination")
        seen.add(normalized)
        if not entry.is_dir():
            files.append(entry)
    names = {entry.filename for entry in files}
    required = {MANIFEST} | {PREFIX + "LICENSE." + name for name in LICENSES}
    for platform, arch, suffix in (("windows", "x86_64", "dll"), ("linux", "x86_64", "so"),
                                    ("android", "arm64", "so"), ("android", "x86_64", "so")):
        for target in ("debug", "release"):
            required.add(PREFIX + f"lib/libwebrtc_native.{platform}.template_{target}.{arch}.{suffix}")
    if not required <= names:
        raise ValueError("Incomplete WebRTC extension or license notices")
    manifest = archive.read(MANIFEST).decode("utf-8")
    if ('entry_symbol = "webrtc_extension_init"' not in manifest
            or 'exclude_tags = ["web", "no-webrtc"]' not in manifest):
        raise ValueError("Unexpected official WebRTC manifest")
    return files


def extract_verified(archive_path: Path, project: Path, pin: dict) -> int:
    """Validate all destinations and conflicts before making any project writes."""
    verify_archive(archive_path, pin)
    project = project.resolve(strict=True)
    with zipfile.ZipFile(archive_path) as archive:
        files = validated_members(archive)
        payloads = []
        for entry in files:
            target = project.joinpath(*PurePosixPath(entry.filename).parts)
            if not target.resolve().is_relative_to(project):
                raise ValueError("WebRTC destination escapes project")
            # Reject even an in-project symlink; never replace an existing asset
            # or a custom WebRTC fork as a side effect of preparing this client.
            relative = target.relative_to(project)
            current = project
            for component in relative.parts:
                current = current / component
                if current.is_symlink():
                    raise ValueError("Symlink in WebRTC destination")
            data = archive.read(entry)
            if target.exists() and (not target.is_file() or target.read_bytes() != data):
                raise ValueError("Existing WebRTC addon differs; review before replacing")
            payloads.append((target, data))
        for target, data in payloads:
            if target.exists():
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(prefix="svv-webrtc-", dir=target.parent, delete=False) as stream:
                staged = Path(stream.name)
                stream.write(data)
            try:
                os.replace(staged, target)
            finally:
                staged.unlink(missing_ok=True)
    return len(files)


def install(project: Path, platform: str = "native", cache: Path | None = None,
            download: bool = True) -> dict:
    if platform not in PLATFORMS:
        raise ValueError("Unsupported WebRTC export platform")
    project = Path(project).resolve(strict=True)
    if not (project / "project.godot").is_file():
        raise ValueError("Expected a prepared Godot project")
    if platform == "web":
        return {"platform": platform, "installed": False, "implementation": "godot-browser-builtin"}
    pin = load_pin()
    cache = Path(cache) if cache is not None else DEFAULT_CACHE
    if cache.exists():
        # A corrupt cache fails closed, rather than silently fetching a new pin.
        verify_archive(cache, pin)
    elif download:
        download_archive(cache, pin)
    else:
        raise FileNotFoundError("Pinned WebRTC archive missing; allow build-time download")
    files = extract_verified(cache, project, pin)
    return {"platform": platform, "installed": True, "version": pin["version"],
            "sha256": pin["sha256"], "manifest": MANIFEST, "files": files,
            "android_architectures": pin["android_architectures"]}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    parser.add_argument("--platform", choices=PLATFORMS, default="native")
    parser.add_argument("--cache", type=Path, default=DEFAULT_CACHE)
    parser.add_argument("--no-download", action="store_true")
    args = parser.parse_args()
    print(json.dumps(install(args.project, args.platform, args.cache, not args.no_download)))


if __name__ == "__main__":
    main()
