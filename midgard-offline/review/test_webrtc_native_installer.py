"""Safety and reproducibility checks; synthetic payloads never execute native code."""
import hashlib
import importlib.util
from pathlib import Path
import stat
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("webrtc_install", ROOT / "tools/install-webrtc-native.py")
installer = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(installer)


def fixture() -> dict[str, bytes]:
    prefix = installer.PREFIX
    members = {installer.MANIFEST: (b'[configuration]\nentry_symbol = "webrtc_extension_init"\n'
                                    b'exclude_tags = ["web", "no-webrtc"]\n')}
    for license_name in installer.LICENSES:
        members[prefix + "LICENSE." + license_name] = b"test notice"
    for platform, arch, suffix in (("windows", "x86_64", "dll"), ("linux", "x86_64", "so"),
                                   ("android", "arm64", "so"), ("android", "x86_64", "so")):
        for target in ("debug", "release"):
            members[prefix + f"lib/libwebrtc_native.{platform}.template_{target}.{arch}.{suffix}"] = b"test only"
    return members


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="svv-webrtc-test-")
        self.root = Path(self.temporary.name)
        self.project = self.root / "project"
        self.project.mkdir()
        (self.project / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        self.archive = self.root / "extension.zip"

    def tearDown(self):
        self.temporary.cleanup()

    def pack(self, members=None):
        with zipfile.ZipFile(self.archive, "w") as archive:
            for name, data in (fixture() if members is None else members).items():
                info = zipfile.ZipInfo(name)
                # Windows ZipInfo normalizes separators at construction; keep
                # hostile raw input to exercise archives produced elsewhere.
                info.filename = name
                archive.writestr(info, data)
        content = self.archive.read_bytes()
        return {"size": len(content), "sha256": hashlib.sha256(content).hexdigest()}

    def test_native_extract_is_idempotent_and_keeps_notices(self):
        pin = self.pack()
        expected = len(fixture())
        self.assertEqual(installer.extract_verified(self.archive, self.project, pin), expected)
        self.assertEqual(installer.extract_verified(self.archive, self.project, pin), expected)
        for name, data in fixture().items():
            self.assertEqual((self.project / name).read_bytes(), data)

    def test_existing_custom_addon_is_not_overwritten(self):
        pin = self.pack()
        target = self.project / installer.MANIFEST
        target.parent.mkdir(parents=True)
        target.write_bytes(b"custom addon")
        with self.assertRaisesRegex(ValueError, "differs"):
            installer.extract_verified(self.archive, self.project, pin)
        self.assertEqual(target.read_bytes(), b"custom addon")
        self.assertFalse((target.parent / "LICENSE.webrtc-native").exists())

    def test_size_and_hash_mismatch_write_nothing(self):
        pin = self.pack()
        for bad in ({**pin, "size": pin["size"] + 1}, {**pin, "sha256": "0" * 64}):
            with self.subTest(pin=bad):
                with self.assertRaises(ValueError):
                    installer.extract_verified(self.archive, self.project, bad)
                self.assertFalse((self.project / "addons").exists())

    def test_traversal_absolute_and_windows_paths_are_rejected(self):
        for name in ("../escape.dll", "/escape.dll", "addons/webrtc_native/../../escape.dll",
                     "C:/escape.dll", "addons\\webrtc_native\\escape.dll", "other/file.dll"):
            with self.subTest(name=name):
                pin = self.pack({**fixture(), name: b"bad"})
                with self.assertRaises(ValueError):
                    installer.extract_verified(self.archive, self.project, pin)
                self.assertFalse((self.project / "addons").exists())

    def test_missing_license_fails_closed(self):
        members = fixture()
        del members[installer.PREFIX + "LICENSE.libdatachannel"]
        pin = self.pack(members)
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            installer.extract_verified(self.archive, self.project, pin)

    def test_case_collisions_are_rejected_on_all_hosts(self):
        pin = self.pack({**fixture(), installer.MANIFEST.upper(): b"collision"})
        with self.assertRaises(ValueError):
            installer.extract_verified(self.archive, self.project, pin)

    def test_zip_symlinks_are_rejected(self):
        self.pack()
        with zipfile.ZipFile(self.archive, "a") as archive:
            info = zipfile.ZipInfo(installer.PREFIX + "link")
            info.create_system = 3
            info.external_attr = (stat.S_IFLNK | 0o777) << 16
            archive.writestr(info, "../../escape")
        content = self.archive.read_bytes()
        pin = {"size": len(content), "sha256": hashlib.sha256(content).hexdigest()}
        with self.assertRaisesRegex(ValueError, "Unsafe"):
            installer.extract_verified(self.archive, self.project, pin)

    def test_web_does_not_download_or_install_native_binary(self):
        with patch.object(installer, "download_archive", side_effect=AssertionError("network")):
            result = installer.install(self.project, "web", self.root / "missing.zip")
        self.assertFalse(result["installed"])
        self.assertFalse((self.project / "addons").exists())

    def test_native_missing_cache_no_download_is_explicit_failure(self):
        with self.assertRaises(FileNotFoundError):
            installer.install(self.project, cache=self.root / "missing.zip", download=False)


if __name__ == "__main__":
    unittest.main()
