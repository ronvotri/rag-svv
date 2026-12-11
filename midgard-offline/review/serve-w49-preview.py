"""Serve a private W49 Pages candidate on a stable loopback-only origin."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


class PagesHandler(SimpleHTTPRequestHandler):
    def do_GET(self):
        route=urlsplit(self.path).path
        if route in ("/game.html","/index.html"):
            self.send_response(308)
            self.send_header("Location","/game" if route=="/game.html" else "/")
            self.send_header("Content-Length","0")
            self.end_headers()
            return
        if route=="/game":
            self.path="/game.html"
        super().do_GET()

    def end_headers(self):
        if self.path in ("/","/game.html","/asset-map.json","/godot-split-sw.js","/index.html"):
            self.send_header("Cache-Control","no-cache")
        super().end_headers()


if __name__=="__main__":
    root=Path(__file__).resolve().parent/"public"
    if not (root/"asset-map.json").is_file():
        raise SystemExit("Extract the entire private Web preview ZIP first.")
    with ThreadingHTTPServer(("127.0.0.1",8765),partial(PagesHandler,directory=str(root))) as server:
        print("Private preview: http://127.0.0.1:8765",flush=True)
        server.serve_forever()
