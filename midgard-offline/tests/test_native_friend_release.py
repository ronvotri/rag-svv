"""Native W46 storage and scope contracts; runtime QA happens during export."""
import importlib.util
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("native_w46",ROOT/"tools/enable-friend-native-release-wave46.py")
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class NativeFriendRelease(unittest.TestCase):
    def test_positive_negative_save_guard_only(self):
        for original in ('Save._name == "profile_offline_test"', 'save.get("_name") != "profile_offline_test"'):
            source='if '+original+':\n\tpass\n'
            result,count=mod.widen_profile(source,True)
            self.assertEqual(count,1)
            self.assertIn(original,result)
            self.assertIn('"profile_offline" and '+mod.SCOPE,result)
            self.assertEqual(mod.widen_profile(source,False),(source,0))
        scoped='if Save._name == "profile_offline_test" and '+mod.SCOPE+':\n\tpass\n'
        self.assertEqual(mod.widen_profile(scoped,False)[1],1)

    def test_platform_specific_preset(self):
        source='[preset.0]\n\nname="Web Offline"\ncustom_features="offline"\n[preset.0.options]\n\n[preset.1]\n\nname="Windows Offline"\ncustom_features="offline"\n[preset.1.options]\n\n[preset.2]\n\nname="Android Offline"\ncustom_features="offline,svv_native_release"\n[preset.2.options]\n'
        for platform,expected in [('windows','offline,svv_wave46_native_release'),('android','offline,svv_native_release,svv_wave46_native_release')]:
            result=mod.native_preset(source,platform)
            self.assertEqual(result.count(mod.FEATURE),1)
            self.assertIn('custom_features="'+expected+'"',result)
            self.assertTrue(result.startswith('[preset.0]\n\nname="Web Offline"\ncustom_features="offline"'))
        with self.assertRaises(ValueError):
            mod.native_preset(source,'missing')

    def test_native_gate_keeps_old_profile_and_excludes_fixture(self):
        self.assertIn('arg.contains("fixture") or arg.ends_with("-qa")',mod.GATE)
        self.assertIn('OS.has_feature("web"):\n\t\treturn false',mod.GATE)
        self.assertIn('OS.has_feature("windows"):\n\t\t\treturn args.has("--offline-test")',mod.GATE)
        self.assertIn('OS.has_feature("android"):\n\t\t\treturn not args.has("--offline-test")',mod.GATE)
        self.assertIn('OS.get_name() != "Linux" or not OS.has_feature("editor")',mod.GATE)
        self.assertIn(mod.NAMESPACE,mod.GATE)
        self.assertNotIn('MidgardSVVWave46Playtest',mod.GATE)

if __name__=="__main__":
    unittest.main()
