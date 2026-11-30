import importlib.util
from pathlib import Path
import unittest
import tempfile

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
        self.assertIn('has_meta("svv_raid_guard")', changed)
        self.assertIn('svv_full_damage + (amount - svv_full_damage)', changed)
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


    def test_unannotated_value_return_untouched(self):
        source = 'func add_stat(id: String):\n\treturn 4\n'
        changed, review = patch.review_stats(source)
        self.assertEqual(changed, source)
        self.assertFalse(review["guard_installed"])
        self.assertEqual(review["reason"], "incompatible_return_contract")
        self.assertEqual(review["return_type"], "unannotated")
        with self.assertRaises(ValueError):
            patch.transform_stats(source)

    def test_nonvoid_native_setter_stays_unchanged_but_damage_gate_installs(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            save = root / "scripts/autoload/save.gd"
            enemy = root / "scripts/core/enemy.gd"
            save.parent.mkdir(parents=True)
            enemy.parent.mkdir(parents=True)
            original = 'func add_stat(id: String) -> int:\n\treturn 2\n'
            save.write_text(original, encoding="utf-8")
            enemy.write_text("func hurt(amount: float):\n\thp -= amount\n", encoding="utf-8")
            patch.apply(root)
            self.assertEqual(save.read_text(encoding="utf-8"), original)
            self.assertIn(patch.GATE, enemy.read_text(encoding="utf-8"))
            _, review = patch.review_stats(original)
            self.assertEqual(review["return_type"], "int")
            self.assertFalse(review["guard_installed"])

    def test_compatible_void_guard_and_partial_guard_failure(self):
        source = 'func add_stat(id: String) -> void:\n\tpass\n'
        changed, review = patch.review_stats(source)
        self.assertTrue(review["guard_installed"])
        self.assertIn(patch.STATS_GUARD, changed)
        self.assertEqual(patch.review_stats(changed)[0], changed)
        with self.assertRaises(ValueError):
            patch.review_stats(source + '# suppress_native_raid_stats\n')
