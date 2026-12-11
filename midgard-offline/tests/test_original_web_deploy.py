"""Regression tests for Cloudflare Pages Free split Godot export."""
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

module_file = Path(__file__).resolve().parents[1] / "tools/prepare-original-web-deploy.py"
spec = importlib.util.spec_from_file_location("original_web_deploy", module_file)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


def original_fixture(root):
    source = root / "export"
    source.mkdir()
    (source / "index.html").write_text("<html><head></head><body></body></html>", encoding="utf-8")
    (source / "index.js").write_text("console.log('godot');", encoding="utf-8")
    (source / "index.pck").write_bytes(bytes(range(100)))
    (source / "index.wasm").write_bytes(bytes(range(100))[::-1])
    return source


class CloudflarePagesOnlyTests(unittest.TestCase):
    def test_files_split_without_r2_and_reassemble_byte_for_byte(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = original_fixture(root)
            # 64-byte artificial ceiling exceeds the minimal HTML fixture
            # (~40 bytes), yet still forces the 100-byte PCK/WASM to split.
            # A 32-byte ceiling wrongly rejects this valid fixture HTML.
            self.assertLess((source / "index.html").stat().st_size, 64)
            (source / "index.pck12345.tmp").write_bytes(b"unfinished" * 16)
            result = mod.stage(source, root / "deploy", "abcdef0123456",
                               limit=64, part_bytes=16)
            public = root / "deploy/public"
            self.assertTrue((public / "index.html").is_file())
            self.assertTrue((public / "game.html").is_file())
            self.assertIn("fullscreen-toggle.js", (public / "game.html").read_text(encoding="utf-8"))
            self.assertIn("game-entry-guard.js", (public / "game.html").read_text(encoding="utf-8"))
            self.assertLess(
                (public / "game.html").read_text(encoding="utf-8").index("game-entry-guard.js"),
                (public / "game.html").read_text(encoding="utf-8").index("</head>")
            )
            self.assertTrue((public / "ragnarok-loading.jpg").is_file())
            self.assertGreater((public / "ragnarok-loading.jpg").stat().st_size, 250_000)
            self.assertFalse((public / "ragnarok-loading.avif").exists())
            self.assertIn("ragnarok-loading.jpg", (public / "game.html").read_text(encoding="utf-8"))
            self.assertIn("ragnarok-loading.jpg", (public / "index.html").read_text(encoding="utf-8"))
            self.assertEqual((public / "ragnarok-loading.jpg").read_bytes()[:3], b"\xff\xd8\xff")
            self.assertTrue((public / "fullscreen-toggle.js").is_file())
            self.assertTrue((public / "game-entry-guard.js").is_file())
            self.assertIn("Cache-Control: no-cache", (public / "_headers").read_text(encoding="utf-8"))
            self.assertTrue((public / "godot-split-sw.js").is_file())
            self.assertFalse((public / "index.pck").exists())
            self.assertFalse((public / "index.wasm").exists())
            self.assertFalse((root / "deploy/r2").exists())
            self.assertFalse((root / "deploy/wrangler.toml").exists())
            self.assertFalse((public / "_routes.json").exists())
            self.assertEqual(set(result["large_assets"]), {"index.pck", "index.wasm"})
            self.assertEqual(result["deployment_files"], sum(1 for p in public.rglob("*") if p.is_file()))

            for name, meta in result["large_assets"].items():
                self.assertTrue(all(part["size"] <= 16 for part in meta["parts"]))
                parts = [public / entry["path"] for entry in meta["parts"]]
                assembled = b"".join(p.read_bytes() for p in parts)
                self.assertEqual(assembled, (source / name).read_bytes())
                self.assertEqual(hashlib.sha256(assembled).hexdigest(), meta["sha256"])
                self.assertTrue(all(
                    hashlib.sha256(p.read_bytes()).hexdigest() == info["sha256"]
                    for p, info in zip(parts, meta["parts"])
                ))
            self.assertTrue(all(p.stat().st_size <= 25 for p in public.rglob("*") if p.is_file()
                                and p.name not in ("index.html", "game.html", "godot-split-sw.js",
                                                   "asset-map.json", "_headers", "fullscreen-toggle.js", "game-entry-guard.js",
                                                   "ragnarok-loading.jpg")))
            asset_map = json.loads((public / "asset-map.json").read_text(encoding="utf-8"))
            self.assertEqual(asset_map["version"], "abcdef0123456")
            self.assertEqual(asset_map["large_assets"], result["large_assets"])

    def test_splash_is_correct_in_initial_html_not_delayed_javascript(self):
        cover_url = mod.splash_url(mod.startup_cover())
        original = ('<html><head></head><body><div id="status">'
                    '<img src="index.png" srcset="old.png 2x" id="status-splash" alt="Loading">'
                    '<progress id="status-progress"></progress></div></body></html>')
        html = mod.replace_startup_splash(original, cover_url, require_image=True)
        self.assertIn('src="' + cover_url + '"', html)
        self.assertIn('href="' + cover_url + '"', html)
        self.assertIn('id="status-progress"', html)
        self.assertNotIn("index.png", html)
        self.assertNotIn("old.png", html)
        self.assertNotIn("DOMContentLoaded", html)
        again = mod.replace_startup_splash(html, cover_url, require_image=True)
        self.assertEqual(again.count('id="status-splash"'), 1)
        self.assertEqual(again.count('rel="preload"'), 1)
        with self.assertRaises(ValueError):
            mod.replace_startup_splash("<html><head></head></html>", cover_url, require_image=True)

    def test_raw_export_with_cover_stages_without_duplicate_and_uses_same_url(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = original_fixture(root)
            cover = mod.startup_cover()
            (source / "ragnarok-loading.jpg").write_bytes(cover.read_bytes())
            url = mod.splash_url(cover)
            raw = '<html><head></head><body><img id="status-splash" src="index.png"></body></html>'
            (source / "index.html").write_text(mod.replace_startup_splash(raw, url, require_image=True), encoding="utf-8")
            result = mod.stage(source, root / "deploy", "abcdef0123456")
            public = root / "deploy/public"
            self.assertEqual(sum(x["name"] == "ragnarok-loading.jpg" for x in result["static_assets"]), 1)
            for entry in ("index.html", "game.html"):
                page = (public / entry).read_text(encoding="utf-8")
                self.assertIn('src="' + url + '"', page)
                self.assertIn('href="' + url + '"', page)
                self.assertNotIn('img.src="./ragnarok-loading.jpg"', page)
            self.assertNotIn('src="index.png"', (public / "game.html").read_text(encoding="utf-8"))

    def test_preview_marker_is_retained_privately_and_never_listed_as_public(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = original_fixture(root)
            marker = source / mod.PREVIEW_MARKER
            marker.write_text("Private review; not release approval.", encoding="utf-8")
            result = mod.stage(source, root / "deploy", "abcdef0123456",
                               limit=64, part_bytes=16)
            public = root / "deploy/public"
            self.assertEqual((root / "deploy" / mod.PREVIEW_MARKER).read_bytes(),
                             marker.read_bytes())
            self.assertFalse((public / mod.PREVIEW_MARKER).exists())
            self.assertNotIn(mod.PREVIEW_MARKER, {row["name"] for row in result["static_assets"]})
            self.assertNotIn(mod.PREVIEW_MARKER, (public / "asset-map.json").read_text("utf-8"))
            mod.verify_public_manifest(public, result)
            # Removing or modifying a public file after staging must fail QA.
            game = public / "game.html"
            original = game.read_bytes()
            game.unlink()
            with self.assertRaisesRegex(ValueError, "static asset differs"):
                mod.verify_public_manifest(public, result)
            game.write_bytes(bytes([original[0] ^ 1]) + original[1:])
            with self.assertRaisesRegex(ValueError, "static asset differs"):
                mod.verify_public_manifest(public, result)
            game.write_bytes(original)
            (public / mod.PREVIEW_MARKER).write_bytes(marker.read_bytes())
            with self.assertRaisesRegex(ValueError, "inventory differs"):
                mod.verify_public_manifest(public, result)

    def test_unchanged_chunks_keep_urls_across_commits(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = original_fixture(root)
            first = mod.stage(source, root / "one", "abcdef0123456", limit=64, part_bytes=16)
            second = mod.stage(source, root / "two", "abcdef0123457", limit=64, part_bytes=16)
            pck_first = first["large_assets"]["index.pck"]["parts"]
            pck_second = second["large_assets"]["index.pck"]["parts"]
            self.assertEqual([p["path"] for p in pck_first],
                             [p["path"] for p in pck_second])
            self.assertTrue(all(part["sha256"] in part["path"] for part in pck_first))

            changed = bytearray((source / "index.pck").read_bytes())
            changed[0] ^= 0xFF
            (source / "index.pck").write_bytes(changed)
            third = mod.stage(source, root / "three", "abcdef0123458", limit=64, part_bytes=16)
            pck_third = third["large_assets"]["index.pck"]["parts"]
            self.assertNotEqual(pck_first[0]["path"], pck_third[0]["path"])
            self.assertEqual([p["path"] for p in pck_first[1:]],
                             [p["path"] for p in pck_third[1:]])

    def test_pck_insertion_keeps_downstream_chunks_and_exact_bytes(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            pck = base / "index.pck"
            unit = mod.PCK_MIN_PART
            # Anchors represent stable positions within compressed assets.
            blocks = [bytes([i]) * (unit + 97) + b"\x53\x96\xad" for i in range(1, 6)]
            original = b"".join(blocks)
            pck.write_bytes(original)
            first = mod._split(pck, base / "first", "abcdef0", 3 * unit)
            updated = b"new header" + blocks[0] + blocks[1] + blocks[1] + b"".join(blocks[2:])
            pck.write_bytes(updated)
            second = mod._split(pck, base / "second", "abcdef1", 3 * unit)
            self.assertEqual(first["parts"][1:], second["parts"][2:])
            self.assertEqual(second["parts"][1], second["parts"][2])
            self.assertEqual(b"".join((base / "second" / item["path"]).read_bytes()
                                      for item in second["parts"]), updated)

    def test_live_web_manifest_accepts_both_chunk_address_formats(self):
        from copy import deepcopy
        qa_file = Path(__file__).resolve().parents[1] / "review/run-live-web-qa.py"
        qa_spec = importlib.util.spec_from_file_location("live_web_qa", qa_file)
        qa = importlib.util.module_from_spec(qa_spec)
        qa_spec.loader.exec_module(qa)
        version = "a" * 40
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            pck = root / "index.pck"
            wasm = root / "index.wasm"
            unit = mod.PCK_MIN_PART
            block = b"x" * (unit + 97) + b"\x53\x96\xad"
            pck.write_bytes(block * 2 + b"tail")
            wasm.write_bytes(b"123456")
            modern = mod._split(pck, root / "modern", version, 3 * unit)
            legacy = mod._split(pck, root / "legacy", version, unit)
            fixed = mod._split(wasm, root / "wasm", version, 3)
            self.assertEqual(len(modern["parts"]), 3)
            self.assertEqual(modern["parts"][0], modern["parts"][1])
            manifest = {
                "schema": 1, "version": version,
                "static_assets": [{"name": name, "size": 1, "sha256": "b" * 64}
                                  for name in sorted(qa.REQUIRED)],
                "large_assets": {"index.pck": modern, "index.wasm": fixed},
            }
            qa.validate_map(manifest, version)
            older = deepcopy(manifest)
            older["large_assets"]["index.pck"] = legacy
            qa.validate_map(older, version)
            # Mixed ordinals, malformed paths, wrong digest and wrong asset
            # names must still fail; fixed-size WASM keeps positional ordinals.
            mutations = [
                ("index.pck", 2, modern["parts"][2]["path"].replace("0000.bin", "0002.bin")),
                ("index.wasm", 1, fixed["parts"][1]["path"].replace("0001.bin", "0000.bin")),
                ("index.pck", 0, "../bad"),
                ("index.pck", 0, f"parts/{'c' * 64}/index.pck/0000.bin"),
                ("index.pck", 0, modern["parts"][0]["path"].replace("/index.pck/", "/index.wasm/")),
            ]
            for name, index, path in mutations:
                with self.subTest(name=name, index=index, path=path):
                    invalid = deepcopy(manifest)
                    invalid["large_assets"][name]["parts"][index]["path"] = path
                    with self.assertRaisesRegex(ValueError, "invalid content-addressed chunk path"):
                        qa.validate_map(invalid, version)

    def test_invalid_version_no_export_or_reusing_output_fails_closed(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = original_fixture(root)
            with self.assertRaises(ValueError):
                mod.stage(source, root / "out", "../bad", limit=25, part_bytes=16)
            with self.assertRaises(ValueError):
                mod.stage(source, root / "out", "abcdef0123456", limit=25, part_bytes=25)
            (source / "index.wasm").unlink()
            with self.assertRaises(ValueError):
                mod.stage(source, root / "out", "abcdef0123456", limit=25, part_bytes=16)

    def test_reject_subdirectories_and_symlinks(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = original_fixture(root)
            (source / "other").mkdir()
            with self.assertRaises(ValueError):
                mod.stage(source, root / "out", "abcdef0123456", limit=25, part_bytes=16)

    def test_reject_asset_count_over_free_plan(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = original_fixture(root)
            old = mod.MAX_FREE_FILES
            try:
                mod.MAX_FREE_FILES = 2
                with self.assertRaises(ValueError):
                    mod.stage(source, root / "out", "abcdef0123456", limit=64, part_bytes=16)
            finally:
                mod.MAX_FREE_FILES = old


if __name__ == "__main__":
    unittest.main()
