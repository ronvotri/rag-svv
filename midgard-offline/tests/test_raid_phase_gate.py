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


    def test_stats_guard_is_scoped_and_idempotent(self):
        source = 'func add_stat(id: String, n: float = 1.0) -> void:\n\tdata.stats[id] = n\n\nfunc add_zeny(n: int) -> void:\n\tdata.zeny += n\n'
        changed = patch.transform_stats(source)
        self.assertIn(patch.STATS_GUARD, changed)
        self.assertIn('\tdata.stats[id] = n', changed)
        self.assertEqual(changed[changed.index('func add_zeny'):], source[source.index('func add_zeny'):])
        self.assertEqual(patch.transform_stats(changed), changed)
        with self.assertRaises(ValueError):
            patch.transform_stats(source.replace('-> void:', '-> int:', 1))
        with self.assertRaises(ValueError):
            patch.transform_stats(source + '\n# suppress_native_raid_stats\n')
