#!/usr/bin/env python3
"""Describe a release package as content-defined chunks for delta downloads.

The client rebuilds the new package from chunks of the files it already has and
range-downloads only the rest. The rebuilt file must still match the signed
size/SHA-256, so this index is a download hint and carries no trust.
"""
from pathlib import Path
import argparse
import hashlib
import json
import mmap
import re
import struct
import zipfile

# Cut after a byte pattern (about 1 in 256 KiB of compressed data). Boundaries
# follow content, so an insertion only disturbs the chunks next to it.
ANCHOR = re.compile(rb"\x5a\xc3[\x00-\x3f]")
MIN_CHUNK = 64 * 1024
MAX_CHUNK = 1024 * 1024


def cut(data, start, end):
    """Yield [sha256, size] for data[start:end]."""
    while start < end:
        limit = min(start + MAX_CHUNK, end)
        match = ANCHOR.search(data, start + MIN_CHUNK, limit) if start + MIN_CHUNK < limit else None
        stop = match.end() if match else limit
        yield [hashlib.sha256(data[start:stop]).hexdigest(), stop - start]
        start = stop


def stored_spans(package):
    """Data ranges of STORED zip entries, so they chunk like the installed files."""
    spans = []
    with zipfile.ZipFile(package) as archive, package.open("rb") as stream:
        for entry in archive.infolist():
            if entry.compress_type != zipfile.ZIP_STORED or entry.is_dir() or not entry.file_size:
                continue
            stream.seek(entry.header_offset)
            header = stream.read(30)
            name_size, extra_size = struct.unpack("<HH", header[26:30])
            start = entry.header_offset + 30 + name_size + extra_size
            spans.append((entry.filename, start, start + entry.file_size))
    return sorted(spans, key=lambda span: span[1])


def build(package, platform, sequence):
    package = Path(package)
    if platform not in ("windows", "android") or sequence < 1:
        raise ValueError("Invalid platform/sequence")
    with package.open("rb") as stream, mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ) as data:
        chunks, installed, position = [], {}, 0
        if platform == "windows":
            for name, start, end in stored_spans(package):
                chunks.extend(cut(data, position, start))
                installed[name] = list(cut(data, start, end))
                chunks.extend(installed[name])
                position = end
            if not {"Game.exe", "Game.pck"} <= set(installed):
                raise ValueError("Windows delta needs a STORED package with Game.exe and Game.pck")
        chunks.extend(cut(data, position, len(data)))
        if platform == "android":
            installed["base.apk"] = chunks
    return {"schema": 1, "platform": platform, "sequence": sequence,
            "package": chunks, "installed": installed}


def reuse(old, new):
    """Bytes of the new package that the old installation already holds."""
    have = {sha for rows in old["installed"].values() for sha, _ in rows}
    total = sum(size for _, size in new["package"])
    fetch = sum(size for sha, size in new["package"] if sha not in have)
    return {"package_bytes": total, "download_bytes": fetch,
            "saved_percent": round(100 * (total - fetch) / total, 1) if total else 0.0}


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    sub = cli.add_subparsers(dest="command", required=True)
    make = sub.add_parser("build")
    make.add_argument("--package", type=Path, required=True)
    make.add_argument("--platform", choices=("windows", "android"), required=True)
    make.add_argument("--sequence", type=int, required=True)
    make.add_argument("--output", type=Path, required=True)
    compare = sub.add_parser("compare")
    compare.add_argument("old", type=Path)
    compare.add_argument("new", type=Path)
    args = cli.parse_args()
    if args.command == "build":
        index = build(args.package, args.platform, args.sequence)
        args.output.write_text(json.dumps(index, separators=(",", ":")), encoding="ascii")
        print("DELTA_INDEX", args.output.name, len(index["package"]), "chunks")
    else:
        print(json.dumps(reuse(json.loads(args.old.read_text()), json.loads(args.new.read_text()))))


if __name__ == "__main__":
    main()
