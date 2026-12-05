import importlib.util
from pathlib import Path
import unittest

path=Path(__file__).resolve().parents[1]/"tools/enable-friend-playtest-wave46.py"
spec=importlib.util.spec_from_file_location("playtest",path)
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class PlaytestScopeTest(unittest.TestCase):
    def test_only_allowlisted_flags(self):
        source='if args.has("--friend-schedule-qa") and args.has("--nao-managed-fixture"):\n\tpass\n'
        out,n=mod.widen(source)
        self.assertEqual(n,1)
        self.assertIn(mod.SCOPE,out)
        self.assertIn('and args.has("--nao-managed-fixture")',out)

    def test_unrelated_offline_test_untouched(self):
        source='if args.has("--offline-test"):\n\tpass\nif args.has("--offline-test") and args.has("--friend-party-bonds-qa"):\n\tpass\n'
        out,n=mod.widen(source,authored=False)
        self.assertEqual(n,2)
        self.assertEqual(out.splitlines()[0],source.splitlines()[0])

    def test_fixture_flags_not_enabled(self):
        self.assertEqual(mod.widen('if args.has("--haneul-native-qa") and args.has("--haneul-direct-map-fixture"):\n\tpass\n')[1],0)
        self.assertIn('arg.contains("fixture") or arg.ends_with("-qa")',mod.GATE_SCRIPT)

    def test_release_gate_preserves_old_web_identity(self):
        self.assertEqual(mod.RELEASE_USER_DIR,"VotriValley/MidgardSVVMVPPreview")
        self.assertIn('application/config/svv_wave46_release',mod.RELEASE_GATE_SCRIPT)
        self.assertIn('OS.has_feature("svv_mvp_preview") and OS.has_feature("svv_wave46_release")',mod.RELEASE_GATE_SCRIPT)
        self.assertNotIn(mod.USER_DIR,mod.RELEASE_GATE_SCRIPT)
        self.assertIn('arg.contains("fixture") or arg.ends_with("-qa")',mod.RELEASE_GATE_SCRIPT)
        self.assertIn('args.has("--wave46-release-smoke") and OS.get_environment("SVV_W46_RELEASE_SMOKE") == "1"',mod.RELEASE_GATE_SCRIPT)

if __name__=="__main__":
    unittest.main()
