import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("raid_patch", ROOT / "tools/patch-raid-phases.py")
patch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(patch)


class RaidDamageGate(unittest.TestCase):
    def test_exact_anchor_idempotence(self):
        source = "func hurt(amount: float):\n\thp -= amount\n\treturn hp\n"
        changed = patch.transform(source)
        self.assertEqual(changed.count("hp -= amount"), 1)
        self.assertIn('has_meta("svv_raid_hp_floor")', changed)
        self.assertLess(changed.index("amount = minf"), changed.index("hp -= amount"))
        self.assertEqual(patch.transform(changed), changed)

    def test_fail_closed(self):
        for source in ("func hurt(amount):\n\thp -= amount * 2\n",
                       "\thp -= amount\n\thp -= amount\n",
                       '# svv_raid_hp_floor\n\thp -= amount\n'):
            with self.assertRaises(ValueError):
                patch.transform(source)
