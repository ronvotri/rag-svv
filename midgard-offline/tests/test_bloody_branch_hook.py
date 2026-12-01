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


    def test_qa_drop_fixture_reuses_native_drop_not_credit(self):
        native = '''
func _drop_specials(e: Enemy) -> void:
	_drop_item(e.position, "branch", "bloody", "item_bloody_branch")
	_drop_item(e.position, "branch", "dead", "item_dead_branch")

func _drop_item(pos: Vector3, category: String, kind: String, icon: String) -> void:
	pass
'''
        helper = patch.qa_drop_fixture(native)
        self.assertIn('_drop_item(player.position, "branch", "bloody", "item_bloody_branch")', helper)
        self.assertIn('_drop_item(player.position, "branch", "dead", "item_dead_branch")', helper)
        for forbidden in ("use_branch(", "_collect(", "credit_bloody_branch_pickup(", "Entry.commit(", "Save.set_setting("):
            self.assertNotIn(forbidden, helper)
        for changed in (native.replace("pos: Vector3", "pos: Vector2"),
                        native.replace('"dead", "item_dead_branch"', 'kind, "item_dead_branch"'),
                        native.replace('"item_dead_branch"', '"unknown"')):
            with self.assertRaises(ValueError):
                patch.qa_drop_fixture(changed)

    def test_qa_drop_fixture_removed_before_web_export(self):
        builder = (ROOT / "review/build-local-mvp-web-preview.py").read_text(encoding="utf-8")
        self.assertIn("main_script.write_bytes(original_main)", builder)
        self.assertIn("QA native branch drop fixture survived cleanup", builder)
        self.assertLess(builder.index("main_script.write_bytes(original_main)"),
                        builder.index('print("LOCAL_MVP_WEB_STAGE export"'))
