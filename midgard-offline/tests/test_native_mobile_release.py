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


if __name__ == '__main__':
    unittest.main()
