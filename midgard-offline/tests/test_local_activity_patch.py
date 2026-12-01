"""Protect scoped patching and respawn-credit guards across client rebuilds."""
from pathlib import Path
import importlib.util
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("activity_gameplay", ROOT / "tools/patch-local-activity-gameplay.py")
patch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(patch)


def fixture():
    # Authored minimal signatures/anchors, not a copy of the recovered client.
    return '''extends Node
func _build_ui() -> void:
\tcol.add_child(_sub)
func _refresh_ui() -> void:
\tpass
func _process(delta: float) -> void:
\tleft -= delta
\tif left <= 0.0:
\t\t_finish()
func _rise() -> void:
\tspawn_native_target()
func _broken() -> void:
\tchecks += 1
\tfor k in 6:
\t\tfx(k)
\t_rise()
func _celebrate() -> void:
\tfor k in 10:
\t\tfx(k)
func net_event(ev: Array) -> void:
\tmatch str(ev[0]):
\t\t"native":
\t\t\tpass
'''


class LocalActivityPatchTests(unittest.TestCase):
    def test_idempotent_complete_patch(self):
        changed = patch.festival(fixture())
        self.assertEqual(patch.festival(changed), changed)

    def test_native_timer_and_score_increment_remain(self):
        changed = patch.festival(fixture())
        self.assertIn('\tleft -= delta\n\tif left <= 0.0:\n\t\t_finish()', changed)
        self.assertEqual(changed.count('checks += 1'), 1)
        body = changed.split('func _broken()', 1)[1].split('func _celebrate', 1)[0]
        self.assertLess(body.index('svv_emp_rebirthing'), body.index('checks += 1'))
        self.assertIn('SVVCoopActivities.is_current("festival")', body)

    def test_partial_patch_rejected(self):
        changed = patch.festival(fixture()).replace('"svv_target":', '"missing":')
        with self.assertRaisesRegex(ValueError, "Partial native Emp"):
            patch.festival(changed)

    def test_upstream_anchor_drift_rejected(self):
        with self.assertRaisesRegex(ValueError, "anchor drift"):
            patch.festival(fixture().replace('for k in 6:', 'for k in 7:'))

    def test_other_methods_unchanged(self):
        source = fixture() + '\nfunc adventure_reward() -> void:\n\taward_native_items()\n'
        self.assertTrue(patch.festival(source).endswith('func adventure_reward() -> void:\n\taward_native_items()\n'))


if __name__ == "__main__":
    unittest.main()
