"""Rebuild the pinned native release with W46 and existing update/save identity."""
from pathlib import Path
from argparse import Namespace
import argparse
import importlib.util
import json
import os
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def load(name, folder='tools'):
    spec = importlib.util.spec_from_file_location(name.replace('-', '_'), ROOT / folder / (name + '.py'))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run(*args, **kwargs):
    subprocess.run([str(a) for a in args], check=True, **kwargs)


def engine(executable, project, log, *args):
    with log.open('w', encoding='utf8') as stream:
        result = subprocess.run([str(executable), '--headless', '--path', str(project), *map(str, args)],
            stdout=stream, stderr=subprocess.STDOUT)
    text = log.read_text(encoding='utf8', errors='replace')
    if result.returncode or 'SCRIPT ERROR:' in text:
        print('\n'.join(line for line in text.splitlines() if 'ERROR:' in line)[:3000])
        raise ValueError('Native Godot compilation/export failed: ' + log.name)
    print('Native Godot stage completed:', log.name, flush=True)


def build(target, publisher_version):
    if not sys.platform.startswith('linux'):
        raise ValueError('Native reconstruction uses the Linux Actions runner')
    cloud = load('cloud-build-original')
    exporter = load('build-local-mvp-web-preview', 'review')
    args = Namespace(godot=None, gdre=None, templates=None, fonts=None)
    exporter.provision_linux_tools(args)
    work = ROOT / 'work/native-cloud' / target
    work.mkdir(parents=True, exist_ok=False)
    tools = json.loads((ROOT / 'config/cloud-tools.json').read_text())
    cached = os.environ.get('SVV_PINNED_PCK')
    if publisher_version == '0.3.6.1':
        publisher = load('prepare-w49-publisher')
        pck = Path(cached).resolve(strict=True) if cached else publisher.reconstruct(args.godot, args.gdre, work / 'publisher')
        metadata = {'version':publisher.VERSION, 'source':'official hash-pinned W49 input'}
    elif cached:
        pck = Path(cached).resolve(strict=True)
        metadata = {'version':'0.2.13', 'source':'authenticated hash-pinned draft input'}
        # prepare-local-gameplay independently checks both size and SHA-256.
    else:
        legacy = json.loads((ROOT / 'config/official-client.json').read_text())
        pin = json.loads((ROOT / 'review/upstream-0.2.11-pin.json').read_text())
        cfg = load('preflight-upstream-direct').candidate_config(legacy, pin, tools['godot_version'])
        config = work / 'base.json'
        config.write_text(json.dumps(cfg))
        base = work / 'base.pck'
        run(sys.executable, ROOT / 'tools/fetch-original-client.py', '--config', config, '--output', base)
        if cloud.digest(base) != pin['pck_sha256']:
            raise ValueError('Direct base checksum mismatch')
        recovered = work / 'base-updater'
        run(args.gdre, '--headless', '--recover=' + str(base), '--output=' + str(recovered),
            '--include=res://scripts/autoload/updater.gdc')
        pck, metadata = load('prepare-upstream-candidate').prepare_candidate(args.godot, base, recovered, work / 'merged')
    project = work / 'prepared'
    load('prepare-local-gameplay').prepare(Namespace(pck=pck, recovered=work / 'recovered',
        output=project, godot=args.godot, gdre=args.gdre, fonts=args.fonts, cache_project=None, publisher_version=publisher_version))
    release = json.loads((ROOT / 'config/client-updates.json').read_text())
    if release['version'].split('-', 1)[0] != metadata['version']:
        raise ValueError('Release version does not match the pinned native input')
    preparer = load('prepare-original-offline')
    config = project / 'project.godot'
    config.write_text(preparer.set_setting(config.read_text(encoding='utf8'), 'application',
        'config/version', json.dumps(release['version'])), encoding='utf8')
    output = work / 'artifacts'
    output.mkdir()
    run(sys.executable, ROOT / 'tools/create-original-presets.py', project, args.templates)
    if target == 'android':
        load('configure-native-mobile').apply(project)
        cloud.configure_android_texture_import(project)
        archive = cloud.download(tools['templates'], ROOT / 'work/local-mvp-tool-cache/archives/templates.tpz')
        cloud.extract_safe(archive, args.templates, {'android_debug.apk', 'android_release.apk'})
        key = Path(os.environ['SVV_ANDROID_KEYSTORE_PATH']).resolve(strict=True)
        run(sys.executable, ROOT / 'tools/create-original-android-preset.py', project,
            '--templates', args.templates, '--debug-keystore', key)
        preset = project / 'export_presets.cfg'
        text = preset.read_text(encoding='utf8').replace('custom_features="offline"', 'custom_features="offline,svv_native_release"')
        text = text.replace('custom_template/release=""', 'custom_template/release=' + json.dumps(str(args.templates / 'android_release.apk')))
        preset.write_text(text, encoding='utf8')
    splash = load('install-start-background').install_native_splash(project)
    fullscreen = load('configure-native-fullscreen').apply(project, target)
    # Test the actual export project's native friendship scope before export.
    # Preserve existing Windows launcher and Android identity.
    w46 = load('enable-friend-native-release-wave46').prepare(args.godot, project, work, target)
    engine(args.godot, project, work / 'import.log', '--editor', '--import', '--quit')
    if target == 'windows':
        game = work / 'game'
        game.mkdir()
        engine(args.godot, project, work / 'export.log', '--export-debug', 'Windows Offline', game / 'Game.exe')
        with zipfile.ZipFile(output / 'windows-game-export.zip', 'w', zipfile.ZIP_DEFLATED) as out:
            for file in sorted(game.rglob('*')):
                if file.is_file(): out.write(file, file.relative_to(game).as_posix())
    else:
        run(sys.executable, ROOT / 'tools/export-original-android.py', '--godot', args.godot,
            '--project', project, '--java-home', os.environ['JAVA_HOME'], '--android-sdk', os.environ['ANDROID_SDK_ROOT'],
            '--debug-keystore', key, '--release', '--output', output / 'VotriValley-Android.apk')
    (output / 'NATIVE_BUILD.json').write_text(json.dumps({'commit':os.environ.get('GITHUB_SHA'),
        'target':target, 'version':release['version'], 'sequence':release['sequence'],
        'upstream':metadata['version'], 'physical_device_tested':False,
        'save_namespace':'VotriValley/MidgardSVVMVPPreview', 'public_deploy':False, **w46, **fullscreen, **splash}, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--target', choices=['windows', 'android'], required=True)
    parser.add_argument("--publisher-version", choices=["0.2.13", "0.3.6.1"], default="0.2.13")
    args = parser.parse_args()
    build(args.target, args.publisher_version)
