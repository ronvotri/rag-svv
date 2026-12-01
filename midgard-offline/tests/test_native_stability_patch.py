import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("native_stability_patch", ROOT / "tools/patch-native-stability.py")
patch = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(patch)


class NativeStabilityPatchTests(unittest.TestCase):
    def test_snapshot_guard_is_idempotent_and_preserves_existing_body(self):
        tail = '\tvar files := list_existing_snapshots()\n\treturn files\n\nconst SAVE_FORMAT = "unchanged"\n'
        original = patch.SNAPSHOT_ANCHOR + tail
        result = patch.snapshots(original)
        self.assertTrue(result.endswith(tail))
        self.assertEqual(patch.snapshots(result), result)

    def test_snapshot_signature_drift_rejected(self):
        with self.assertRaises(ValueError):
            patch.snapshots('func _snapshots() -> Array:\n\treturn []\n')

    def test_partial_snapshot_guard_rejected(self):
        with self.assertRaises(ValueError):
            patch.snapshots(patch.SNAPSHOT_ANCHOR + '\tpass\n' + patch.SNAPSHOT_GUARD)

    def test_timer_patch_does_not_change_other_code_or_timeout(self):
        result = patch.rail_timer('before\n' + patch.RAIL_TIMER + '\nafter')
        self.assertTrue(result.startswith('before\n'))
        self.assertTrue(result.endswith('\nafter'))
        self.assertIn('create_timer(3.0, true, false, true)', result)
        self.assertIn('weakref(b)', result)
        self.assertIn('weakref(lab)', result)
        self.assertEqual(patch.rail_timer(result), result)

    def test_native_timer_drift_rejected(self):
        with self.assertRaises(ValueError):
            patch.rail_timer(patch.RAIL_TIMER.replace('3.0, true', '4.0, true'))

    def test_duplicate_timer_rejected(self):
        with self.assertRaises(ValueError):
            patch.rail_timer(patch.RAIL_TIMER + patch.RAIL_TIMER)


if __name__ == '__main__':
    unittest.main()
