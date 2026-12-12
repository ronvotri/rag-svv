#!/usr/bin/env python3
"""Build two small packages, serve the new one with ranges, run the Godot check."""
from pathlib import Path
import argparse
import http.server
import importlib.util
import json
import random
import shutil
import subprocess
import tempfile
import threading
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def serve(folder):
    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            path = folder / self.path.lstrip("/")
            if not path.is_file():
                self.send_error(404)
                return
            data, status = path.read_bytes(), 200
            value = self.headers.get("Range")
            if value:
                first, last = map(int, value.removeprefix("bytes=").split("-"))
                data, status = data[first:last + 1], 206
            self.send_response(status)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, *args):
            pass

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot", type=Path, required=True)
    args = cli.parse_args()
    spec = importlib.util.spec_from_file_location("delta_index", ROOT / "tools/delta_index.py")
    delta = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(delta)
    with tempfile.TemporaryDirectory() as temp:
        work = Path(temp)
        pck = random.Random(1).randbytes(24 * 1024 * 1024)
        changed = pck[:9_000_000] + b"update" * 500 + pck[9_000_000:]
        for name, content in (("old", pck), ("new", changed)):
            with zipfile.ZipFile(work / (name + ".zip"), "w", zipfile.ZIP_STORED) as archive:
                archive.writestr("Game.exe", b"engine" * 1000)
                archive.writestr("Game.pck", content)
        for sequence, name in enumerate(("old", "new"), 1):
            index = delta.build(work / (name + ".zip"), "windows", sequence)
            (work / (name + "-index.json")).write_text(json.dumps(index))
        (work / "installed").mkdir()
        (work / "installed/Game.exe").write_bytes(b"engine" * 1000)
        (work / "installed/Game.pck").write_bytes(pck)
        project = work / "project"
        addon = project / "addons/svv_offline"
        addon.mkdir(parents=True)
        (project / "project.godot").write_text('config_version=5\n\n[application]\nconfig/name="delta-qa"\n')
        for name in ("client_updates", "client_update_manifest", "client_update_android", "client_update_delta"):
            shutil.copyfile(ROOT / "original-addons" / (name + ".gd"), addon / (name + ".gd"))
        shutil.copyfile(ROOT / "review/client-update-delta-qa.gd", project / "qa.gd")
        server = serve(work)
        try:
            result = subprocess.run([str(args.godot), "--headless", "--path", str(project), "--script", "res://qa.gd",
                "--", str(work), "http://127.0.0.1:%d/new.zip" % server.server_port],
                capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
        finally:
            server.shutdown()
    print(result.stdout + result.stderr)
    if result.returncode or "SCRIPT ERROR" in result.stdout + result.stderr or "DELTA_QA FAIL" in result.stdout:
        raise SystemExit("Delta update QA failed")


if __name__ == "__main__":
    main()
