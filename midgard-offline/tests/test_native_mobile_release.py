"""Release mobile opt-in must not redirect existing saves or enable QA grants."""
from pathlib import Path
import importlib.util
import shutil
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class NativeMobileRelease(unittest.TestCase):
    def test_activity_opt_in_preserves_save_and_fixture_guard(self):
        spec = importlib.util.spec_from_file_location('mobile', ROOT / 'tools/configure-native-mobile.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        work = ROOT / 'work'
        work.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=work, prefix='mobile-release-test-') as folder:
            project = Path(folder)
            addon = project / 'addons/svv_offline'
            addon.mkdir(parents=True)
            scripts = project / 'scripts/autoload'
            scripts.mkdir(parents=True)
            before = b'_name = "profile_offline_test" if "--offline-test" in args else "profile_offline"\n'
            (scripts / 'save.gd').write_bytes(before)
            (project / 'project.godot').write_text('config_version=5\n[application]\n')
            # Use the actual authored guards, then apply the already-reviewed
            # preview expression as the native preparation pipeline does.
            for name in ('offline_events', 'offline_mvp_encounter', 'offline_mvp_credit_qa'):
                path = addon / (name + '.gd')
                text = (ROOT / 'original-addons' / path.name).read_text(encoding='utf8')
                text += '\n# ' + module.MOBILE + '\n'
                preview_spec = importlib.util.spec_from_file_location('preview', ROOT / 'review/build-local-mvp-web-preview.py')
                preview = importlib.util.module_from_spec(preview_spec)
                preview_spec.loader.exec_module(preview)
                text += '# ' + preview.PREVIEW + '\n'
                path.write_text(text, encoding='utf8')
            module.apply(project)
            self.assertEqual((scripts / 'save.gd').read_bytes(), before)
            text = (addon / 'offline_mvp_credit_qa.gd').read_text(encoding='utf8')
            self.assertIn('not OS.get_cmdline_user_args().has("--offline-qa")', text)
            self.assertIn('Save._name == "profile_offline" and ' + module.MOBILE, text)
            self.assertIn('config/svv_native_release=true', (project / 'project.godot').read_text().replace(' ', ''))


    def test_native_startup_fullscreen_config_and_scope(self):
        spec = importlib.util.spec_from_file_location("fullscreen", ROOT / "tools/configure-native-fullscreen.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        work = ROOT / "work"
        work.mkdir(exist_ok=True)
        for target in ("windows", "android"):
            with self.subTest(target=target), tempfile.TemporaryDirectory(dir=work, prefix="native-fullscreen-") as folder:
                project = Path(folder)
                (project / "addons/svv_offline").mkdir(parents=True)
                (project / "scripts/ui").mkdir(parents=True)
                (project / "scripts/autoload").mkdir(parents=True)
                save = project / "scripts/autoload/save.gd"
                save.write_text("# retained save selector\n", encoding="utf8")
                config = project / "project.godot"
                config.write_text('config_version=5\n[application]\nconfig/custom_user_dir_name="keep"\n[autoload]\nSave="*res://scripts/autoload/save.gd"\n[display]\nwindow/size/mode=0\nwindow/size/mode.windows=2\nwindow/size/viewport_width=1280\n', encoding="utf8")
                presets = project / "export_presets.cfg"
                presets.write_text("[preset.0.options]\n" + ("screen/immersive_mode=false\n" if target=="android" else ""), encoding="utf8")
                menus = project / "scripts/ui/menus.gd"
                menus.write_text("func _options_game(page: VBoxContainer) -> void:\n\tpass\n", encoding="utf8")
                proof = mod.apply(project,target)
                self.assertTrue(proof["native_fullscreen_startup"])
                self.assertEqual(proof["native_fullscreen_mode"],3)
                self.assertIn("window/size/mode=3",config.read_text(encoding="utf8"))
                self.assertIn("window/size/mode.windows=3",config.read_text(encoding="utf8"))
                self.assertIn("window/size/viewport_width=1280",config.read_text(encoding="utf8"))
                self.assertIn('config/custom_user_dir_name="keep"',config.read_text(encoding="utf8"))
                self.assertIn(mod.REGISTRATION,config.read_text(encoding="utf8"))
                self.assertIn(mod.HOOK,menus.read_text(encoding="utf8"))
                self.assertEqual(save.read_text(encoding="utf8"),"# retained save selector\n")
                if target=="android":
                    self.assertIn("screen/immersive_mode=true",presets.read_text(encoding="utf8"))
                before = [p.read_bytes() for p in (config,presets,menus,save)]
                mod.apply(project,target)
                self.assertEqual(before,[p.read_bytes() for p in (config,presets,menus,save)])
        self.assertIn('info.Arguments = "--fullscreen -- ',(ROOT / "client-updater/Launcher.cs").read_text(encoding="utf8"))
        with self.assertRaises(ValueError):
            mod.apply(work,"web")


if __name__ == '__main__':
    unittest.main()
