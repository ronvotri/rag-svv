#!/usr/bin/env python3
"""Export a prepared private Godot project as a local Android debug test APK.

Requires an Android Offline preset and official Godot/JDK/Android SDK already
available locally. Recovered content is never copied into public source paths.
"""
from pathlib import Path
import argparse
import hashlib
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile
from android_update_identity import verify_save, verify_key, audit_apk


def replace_setting(text: str, key: str, value: str) -> str:
    line = key + ' = "' + value.replace('\\', '/').replace('"', '\\"') + '"'
    pattern = '^' + re.escape(key) + r'\s*=.*$'
    return re.sub(pattern, lambda _: line, text, flags=re.MULTILINE) if re.search(pattern, text, re.MULTILINE) else text + '\n' + line + '\n'


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', required=True, type=Path)
    parser.add_argument('--project', required=True, type=Path)
    parser.add_argument('--java-home', required=True, type=Path)
    parser.add_argument('--android-sdk', required=True, type=Path)
    parser.add_argument('--debug-keystore', required=True, type=Path)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--release', action='store_true', help='Release template, retaining the same APK signing identity')
    args = parser.parse_args()
    godot = args.godot.resolve(strict=True)
    project = args.project.resolve(strict=True)
    # Keep a caller's ASCII junction path on Windows. Some Android export
    # subprocesses cannot reopen the resolved Unicode toolchain path.
    java_home = args.java_home.absolute()
    sdk = args.android_sdk.absolute()
    if not java_home.is_dir() or not sdk.is_dir():
        parser.error('Java and Android SDK toolchain directories must exist')
    keystore = args.debug_keystore.resolve(strict=True)
    output = (args.output or project.parent / 'original-builds' / 'android' / 'MidgardSVVOffline-DEBUG-TEST.apk').resolve()
    if not (project / 'project.godot').is_file():
        parser.error('Prepared project.godot not found')
    presets = project / 'export_presets.cfg'
    original_presets = presets.read_text(encoding='utf-8')
    match = re.search(r'^\[preset\.(\d+)\]\s*\n(?:(?!\[preset\.).)*?name="Android Offline"', original_presets, re.MULTILINE | re.DOTALL)
    if not match:
        parser.error('Run create-original-android-preset.py first')
    index = match.group(1)
    section_start = original_presets.index('[preset.' + index + '.options]')
    section_end = original_presets.find('\n[preset.', section_start + 1)
    options_identity = original_presets[section_start:section_end if section_end >= 0 else len(original_presets)]
    save_source = project / 'scripts/autoload/save.gd'
    if save_source.is_file():
        verify_save(save_source.read_text(encoding='utf8'), (project / 'project.godot').read_text(encoding='utf8'), options_identity)
    elif project.name != 'android-export-smoke':
        raise ValueError('Android game save source missing; refusing an unverified save identity')
    verify_key(keystore)
    if save_source.is_file():
        spec = importlib.util.spec_from_file_location("startup", Path(__file__).with_name("install-start-background.py"))
        startup = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(startup)
        startup.install_native_splash(project)
    # Editor settings stay beside the downloaded editor, not in a global profile.
    (godot.parent / '_sc_').touch()
    settings_dir = godot.parent / 'editor_data'
    settings_dir.mkdir(exist_ok=True)
    settings = settings_dir / 'editor_settings-4.7.tres'
    editor_settings = settings.read_text(encoding='utf-8') if settings.exists() else '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
    editor_settings = replace_setting(editor_settings, 'export/android/java_sdk_path', str(java_home))
    editor_settings = replace_setting(editor_settings, 'export/android/android_sdk_path', str(sdk))
    settings.write_text(editor_settings, encoding='utf-8')
    output.parent.mkdir(parents=True, exist_ok=True)
    log = output.parent / 'android-export.log'
    executable = '.exe' if os.name == 'nt' else ''
    with tempfile.TemporaryDirectory(prefix='midgard-original-android-') as temporary:
        stage = Path(temporary)
        if stage.resolve().parent != Path(tempfile.gettempdir()).resolve() or not stage.name.startswith('midgard-original-android-'):
            raise SystemExit('Unexpected staging path; refusing temporary export')
        staged_key = stage / 'debug.keystore'
        shutil.copyfile(keystore, staged_key)
        section = '[preset.' + index + '.options]'
        start = original_presets.index(section) + len(section)
        end_match = re.search(r'\n\[preset\.', original_presets[start:])
        end = start + end_match.start() if end_match else len(original_presets)
        options = original_presets[start:end]
        options = replace_setting(options, 'keystore/debug', str(staged_key))
        if args.release:
            options = replace_setting(options, 'keystore/release', str(staged_key))
            options = replace_setting(options, 'keystore/release_user', 'androiddebugkey')
            options = replace_setting(options, 'keystore/release_password', 'android')
        working_presets = original_presets[:start] + options + original_presets[end:]
        staged_apk = stage / 'MidgardSVVOffline-DEBUG-TEST.apk'
        env = dict(os.environ, JAVA_HOME=str(java_home), ANDROID_HOME=str(sdk), ANDROID_SDK_ROOT=str(sdk),
                   GODOT_ANDROID_KEYSTORE_DEBUG_PATH=str(staged_key),
                   GODOT_ANDROID_KEYSTORE_DEBUG_USER='androiddebugkey',
                   GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD='android')
        if args.release:
            env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(staged_key),
                       GODOT_ANDROID_KEYSTORE_RELEASE_USER='androiddebugkey',
                       GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD='android')
        try:
            presets.write_text(working_presets, encoding='utf-8')
            with log.open('w', encoding='utf-8') as stream:
                result = subprocess.run([str(godot), '--headless', '--path', str(project), '--export-release' if args.release else '--export-debug', 'Android Offline', str(staged_apk)], stdout=stream, stderr=subprocess.STDOUT, env=env)
            if result.returncode or not staged_apk.exists():
                print(log.read_text(encoding='utf8', errors='replace')[-6000:], flush=True)
                raise SystemExit(f'Godot export failed ({result.returncode}); inspect {log}')
            if 'SCRIPT ERROR:' in log.read_text(encoding='utf8', errors='replace'):
                raise SystemExit('APK export contains script errors; refusing delivery')
            signer = sdk / 'build-tools' / '36.0.0' / 'lib' / 'apksigner.jar'
            subprocess.run([str(java_home / 'bin' / ('java' + executable)), '-jar', str(signer), 'verify', '--verbose', str(staged_apk)], check=True, env=env)
            analyzer = sdk / 'build-tools' / '36.0.0' / ('aapt2' + executable)
            badging = subprocess.check_output([str(analyzer), 'dump', 'badging', str(staged_apk)], env=env).decode('utf-8', errors='replace')
            (output.parent / 'android-manifest-check.txt').write_text(badging, encoding='utf-8')
            if "package: name='com.votrivalley.midgardsvvoffline'" not in badging:
                raise SystemExit('Unexpected Android application ID; refusing delivery')
            if "name='android.permission.INTERNET'" not in badging:
                raise SystemExit('Native Wi-Fi/updater permission missing; refusing delivery')
            if (project / 'addons/svv_offline/client_updates.gd').exists() and "name='android.permission.REQUEST_INSTALL_PACKAGES'" not in badging:
                raise SystemExit('User-confirmed Android update permission missing; refusing delivery')
            if args.release and 'application-debuggable' in badging:
                raise SystemExit('Release APK unexpectedly debuggable')
            tree = subprocess.check_output([str(analyzer), 'dump', 'xmltree', str(staged_apk), '--file', 'AndroidManifest.xml'], env=env).decode('utf8', errors='replace')
            if (project / 'addons/svv_offline/client_updates.gd').exists() and 'com.votrivalley.midgardsvvoffline.fileprovider' not in tree:
                raise SystemExit('APK update FileProvider authority missing')
            if args.release:
                identity = audit_apk(staged_apk, sdk, java_home)
                (output.parent / 'ANDROID_UPDATE_IDENTITY.json').write_text(__import__('json').dumps(identity, indent=2), encoding='utf8')
            shutil.copyfile(staged_apk, output)
        finally:
            presets.write_text(original_presets, encoding='utf-8')
    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    output.with_suffix('.apk.sha256').write_text(digest + '  ' + output.name + '\n', encoding='utf-8')
    # Preserve successful exports when redirected Windows stdout uses a legacy code page.
    sys.stdout.reconfigure(errors="backslashreplace")
    print(f'Original-based private Android test APK: {output}')
    print(f'SHA256: {digest}')
    print('APK signed with the retained identity; physical-device and save-upgrade acceptance remain required.')


if __name__ == '__main__':
    main()
