"""Pin/chain safety tests for the direct-base publisher update candidate."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("upstream_candidate", ROOT / "tools/prepare-upstream-candidate.py")
candidate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(candidate)


class UpstreamCandidate(unittest.TestCase):
    def setUp(self):
        self.base = json.loads((ROOT / "review/upstream-0.2.11-pin.json").read_text(encoding="utf-8"))
        self.update = json.loads((ROOT / "review/upstream-0.2.13-update.json").read_text(encoding="utf-8"))

    def test_only_reviewed_direct_base_and_engine_are_accepted(self):
        candidate.validate_pin(self.base, self.update)
        for field, value in (("base_version", "0.2.0"), ("base_version", "0.2.13"),
                             ("godot_version", "4.8"), ("approved_for_build", True),
                             ("scope", "production"), ("sha256", "invented"), ("size", 0)):
            altered = {**self.update, field: value}
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                candidate.validate_pin(self.base, altered)

    def test_arbitrary_hosts_or_signed_endpoints_cannot_become_pins(self):
        for url in ("http://updates.midgardsurvivors.com/patches/patch_0.2.13.bin",
                    "https://other.example/patches/patch_0.2.13.bin",
                    "https://updates.midgardsurvivors.com/patches/patch_0.2.13.bin?token=secret",
                    "https://user@updates.midgardsurvivors.com/patches/patch_0.2.13.bin",
                    "https://updates.midgardsurvivors.com/patches/patch_0.2.12.bin"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                candidate.validate_pin(self.base, {**self.update, "url": url})

    def test_a_patched_or_modified_input_is_rejected_before_decoding(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "already-updated.pck"
            source.write_bytes(b"not-the-reviewed-direct-base")
            with patch.object(candidate, "updater") as decode:
                with self.assertRaisesRegex(ValueError, "reviewed full base"):
                    candidate.prepare_candidate(source, source, root, root / "output")
                decode.assert_not_called()

    def test_existing_output_is_never_overwritten_or_chained_twice(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "base.pck"
            source.write_bytes(b"fixture")
            recovered = root / "recovered"
            recovered.mkdir()
            out = root / "candidate"
            out.mkdir()
            existing = out / "MidgardSurvivors-0.2.13-candidate.pck"
            existing.write_bytes(b"prior-candidate")
            with patch.object(candidate, "validate_base"), patch.object(candidate, "updater") as decode:
                with self.assertRaisesRegex(ValueError, "twice"):
                    candidate.prepare_candidate(source, source, recovered, out)
                decode.assert_not_called()
                self.assertEqual(existing.read_bytes(), b"prior-candidate")

    def test_web_guard_preserves_native_loader_and_dynamic_null_fallback(self):
        original = ('extends RefCounted\nstatic var _why = ""\n'
                    'static func load_native() -> bool:\n\treturn load_optional_binary()\n'
                    'static func make(cls: String) -> Object:\n'
                    '\tif not load_native() or not ClassDB.class_exists(cls):\n'
                    '\t\treturn null\n\treturn ClassDB.instantiate(cls)\n')
        changed = candidate.web_fallback_source(original)
        self.assertEqual(changed.replace(candidate.WEB_FALLBACK, ''), original)
        self.assertEqual(candidate.web_fallback_source(changed), changed)
        self.assertIn('return load_optional_binary()', changed)
        for broken in (original.replace('return null', 'return ClassDB.instantiate(cls)'),
                       original.replace('make(cls: String)', 'make(cls: int)'),
                       original + original):
            with self.assertRaises(ValueError):
                candidate.web_fallback_source(broken)

    def test_optional_transports_do_not_connect_or_mutate_preferences(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            chat = root / "scripts/net/world_chat.gd"
            card = root / "scripts/core/build_card.gd"
            chat.parent.mkdir(parents=True)
            card.parent.mkdir(parents=True)
            chat.write_text('extends Node\nfunc _wanted() -> bool:\n\treturn in_town()\n'
                            'func _open() -> void:\n\tconnect_socket()\n'
                            'func _close() -> void:\n\tkeep_interface()\n', encoding='utf-8')
            card.write_text('extends RefCounted\nstatic func upload(host: Node, packed: String, done: Callable) -> void:\n'
                            '\tpost_payload(host, packed, done)\n'
                            'static func pack(value):\n\treturn encode_local(value)\n', encoding='utf-8')
            result = candidate.disable_optional_online(root)
            self.assertTrue(result['world_chat_transport_disabled'])
            self.assertTrue(result['build_share_upload_disabled'])
            self.assertFalse(result['player_preferences_changed'])
            self.assertNotIn('connect_socket', chat.read_text())
            self.assertIn('keep_interface()', chat.read_text())
            self.assertIn('done.call("")', card.read_text())
            self.assertNotIn('post_payload', card.read_text())
            self.assertIn('encode_local(value)', card.read_text())
            first = (chat.read_bytes(), card.read_bytes())
            candidate.disable_optional_online(root)
            self.assertEqual(first, (chat.read_bytes(), card.read_bytes()))

    def test_unknown_transport_api_rejects_before_any_file_is_changed(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            chat = root / 'scripts/net/world_chat.gd'
            card = root / 'scripts/core/build_card.gd'
            chat.parent.mkdir(parents=True)
            card.parent.mkdir(parents=True)
            chat.write_text('func _wanted() -> bool:\n\treturn true\nfunc _open() -> void:\n\tpass\n')
            card.write_text('static func upload(host: Node, secret: String):\n\tpass\n')
            original = chat.read_bytes()
            with self.assertRaises(ValueError):
                candidate.disable_optional_online(root)
            self.assertEqual(chat.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
