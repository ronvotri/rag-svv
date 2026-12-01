"""Reject accidental APK identity/profile changes before exporting an update."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('android_identity', ROOT / 'tools/android_update_identity.py')
IDENTITY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(IDENTITY)


class AndroidUpdateIdentity(unittest.TestCase):
    def test_existing_save_route_allowed_and_new_routes_blocked(self):
        source = '\n'.join([IDENTITY.SELECTOR, *IDENTITY.SAVE_PATHS])
        config = 'config/custom_user_dir_name="VotriValley/MidgardSVVMVPPreview"\n'
        options = 'package/unique_name="com.votrivalley.midgardsvvoffline"\n'
        IDENTITY.verify_save(source, config, options)
        cases = [
            (source.replace('else "profile_offline"', 'else "profile_beta"'), config, options),
            (source + '\nPATH = "user://" + ip + ".json"', config, options),
            (source, config.replace('MidgardSVVMVPPreview', 'NewGameTitle'), options),
            (source, config, options.replace('midgardsvvoffline', 'midgardsvvoffline.beta')),
            (source, config, options + 'command_line/extra_args="-- --offline-test"\n'),
        ]
        for case in cases:
            with self.subTest(case=case), self.assertRaises(ValueError):
                IDENTITY.verify_save(*case)

    def test_wrong_signing_key_rejected_without_sdk(self):
        with tempfile.TemporaryDirectory() as folder:
            key = Path(folder) / 'new.keystore'
            key.write_bytes(b'a different signing identity')
            with self.assertRaises(ValueError):
                IDENTITY.verify_key(key)
