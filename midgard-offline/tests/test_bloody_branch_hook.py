import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("pickup", ROOT / "tools/patch-bloody-branch-pickup.py")
patch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(patch)

FIXTURE = '''func _drop_specials() -> void:
	_drop_item("bloody", "item_bloody_branch")

func use_branch(kind: String, by: Player = null) -> void:
	if kind == "bloody":
		spawn_enemy(BLOODY_BOSSES[0])

func _collect(p: Dictionary, h: Player) -> void:
	if p.kind == "branch":
		use_branch(str(p.value), h)
	pickups.erase(p)

func unrelated() -> void:
	pass
'''

class NativeBranchHook(unittest.TestCase):
    def test_only_pickup_call_replaced_and_native_summon_retained(self):
        changed, report = patch.transform(FIXTURE)
        self.assertEqual(report["pickup_parameter"], "p")
        self.assertEqual(report["hook_count"], 1)
        self.assertIn('_svv_collect_branch(p, str(p.value), h)', changed)
        self.assertIn('use_branch(kind, by)', changed)
        self.assertIn('pickups.erase(p)', changed)
        self.assertIn('credit_bloody_branch_pickup(self, pickup, kind, by)', changed)
        self.assertEqual(patch.transform(changed)[0], changed)

    def test_drift_rejected(self):
        for source in (FIXTURE.replace("p: Dictionary", "p: int"),
                       FIXTURE.replace("kind: String", "kind: int"),
                       FIXTURE.replace("item_bloody_branch", "unknown"),
                       FIXTURE.replace("spawn_enemy(", "other("),
                       FIXTURE + '\nfunc other():\n\tuse_branch("bloody")\n',
                       FIXTURE.replace("use_branch(str(p.value), h)", 'print("use_branch(")')):
            with self.assertRaises(ValueError):
                patch.transform(source)

    def test_native_material_preferred_and_install_is_idempotent(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            main = root / "scripts/core/main.gd"
            data = root / "scripts/autoload/game_data.gd"
            main.parent.mkdir(parents=True)
            data.parent.mkdir(parents=True)
            main.write_text(FIXTURE)
            data.write_text('const MATERIALS = {"bloody_branch": {}}\n')
            with self.assertRaises(ValueError):
                patch.apply(root)
            self.assertEqual(main.read_text(), FIXTURE)
            data.write_text('const MATERIALS = {"oridecon": {}}\n')
            patch.apply(root)
            first = main.read_text()
            patch.apply(root)
            self.assertEqual(main.read_text(), first)
