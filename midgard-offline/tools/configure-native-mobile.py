"""Enable authored offline activities on Android without changing its save profile."""
from pathlib import Path
import importlib.util

ROOT = Path(__file__).resolve().parents[1]
MOBILE = '(OS.has_feature("android") and OS.has_feature("svv_native_release") and bool(ProjectSettings.get_setting("application/config/svv_native_release", false)))'


def apply(project):
    project = project.resolve(strict=True)
    if not project.is_relative_to(ROOT / 'work'):
        raise ValueError('Expected a private prepared project')
    spec = importlib.util.spec_from_file_location('preview_config', ROOT / 'review/build-local-mvp-web-preview.py')
    preview = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(preview)
    save = project / 'scripts/autoload/save.gd'
    before = save.read_bytes()
    # Only activity gates gain the mobile release opt-in. Save._name selection
    # stays exactly as installed; fixture entry still requires --offline-qa.
    for name in ('offline_events', 'offline_mvp_encounter', 'offline_mvp_credit_qa'):
        path = project / 'addons/svv_offline' / (name + '.gd')
        text = path.read_text(encoding='utf8')
        if preview.PREVIEW not in text:
            raise ValueError('Expected reviewed preview gate: ' + name)
        text = text.replace(preview.PREVIEW, '(' + preview.PREVIEW + ' or ' + MOBILE + ')')
        text = text.replace('Save._name != "profile_offline_test"',
            '(Save._name != "profile_offline_test" and not (Save._name == "profile_offline" and ' + MOBILE + '))')
        text = text.replace('Save._name == "profile_offline_test"',
            '(Save._name == "profile_offline_test" or (Save._name == "profile_offline" and ' + MOBILE + '))')
        path.write_text(text, encoding='utf8', newline='\n')
    preparer = preview.load('prepare-original-offline')
    config = project / 'project.godot'
    config.write_text(preparer.set_setting(config.read_text(encoding='utf8'), 'application',
        'config/svv_native_release', 'true'), encoding='utf8')
    if save.read_bytes() != before:
        raise ValueError('Android save selector changed')
