import hashlib
import importlib.util
import io
import random
import tempfile
import unittest
import zipfile
from pathlib import Path

spec = importlib.util.spec_from_file_location("delta_index", Path(__file__).parents[1] / "tools/delta_index.py")
delta = importlib.util.module_from_spec(spec)
spec.loader.exec_module(delta)


class DeltaIndexTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.old = random.Random(1).randbytes(6 * 1024 * 1024)
        # A small insertion in the middle shifts every later byte.
        self.new = self.old[:3_000_000] + b"changed" * 100 + self.old[3_000_000:]

    def tearDown(self):
        self.temp.cleanup()

    def package(self, name, pck, compression=zipfile.ZIP_STORED):
        path = self.root / name
        with zipfile.ZipFile(path, "w", compression) as archive:
            archive.writestr("Game.exe", b"engine" * 1000)
            archive.writestr("Game.pck", pck)
        return path

    def rebuild(self, old, new, installed, package):
        have, local = {}, 0
        for name, rows in old["installed"].items():
            offset = 0
            for sha, size in rows:
                have[sha] = installed[name][offset:offset + size]
                offset += size
        out, position = io.BytesIO(), 0
        blob = package.read_bytes()
        for sha, size in new["package"]:
            piece = have.get(sha)
            if piece is None:
                piece = blob[position:position + size]
            else:
                local += size
            self.assertEqual(hashlib.sha256(piece).hexdigest(), sha)
            out.write(piece)
            position += size
        self.assertEqual(out.getvalue(), blob)
        return local

    def test_windows_rebuild_from_installed_files(self):
        old = delta.build(self.package("old.zip", self.old), "windows", 1)
        package = self.package("new.zip", self.new)
        new = delta.build(package, "windows", 2)
        self.rebuild(old, new, {"Game.exe": b"engine" * 1000, "Game.pck": self.old}, package)
        self.assertGreater(delta.reuse(old, new)["saved_percent"], 60)

    def test_android_reuses_installed_apk(self):
        first, second = self.root / "a.apk", self.root / "b.apk"
        first.write_bytes(self.old)
        second.write_bytes(self.new)
        old = delta.build(first, "android", 1)
        new = delta.build(second, "android", 2)
        self.assertGreater(self.rebuild(old, new, {"base.apk": self.old}, second), len(self.new) // 2)

    def test_compressed_windows_package_is_refused(self):
        with self.assertRaises(ValueError):
            delta.build(self.package("c.zip", self.old, zipfile.ZIP_DEFLATED), "windows", 1)


if __name__ == "__main__":
    unittest.main()
