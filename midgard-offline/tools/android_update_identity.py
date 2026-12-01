"""Pinned Android update identity; never migrate or select a player's save here."""
from pathlib import Path
import hashlib
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
WEB_GATE = '(OS.has_feature("web") and OS.has_feature("svv_mvp_preview") and bool(ProjectSettings.get_setting("application/config/svv_local_mvp_preview", false)))'
SELECTOR = '_name = "profile_offline_test" if ("--offline-test" in OS.get_cmdline_user_args() or ' + WEB_GATE + ') else "profile_offline"'
SAVE_PATHS = ['PATH = "user://%s.json" % _name', 'TMP_PATH = "user://%s.tmp" % _name', 'BACKUP_PATH = "user://%s.bak.json" % _name']


def pin():
    return json.loads((ROOT / 'config/android-signing-public.json').read_text())


def verify_save(source, project_config, android_options):
    identity = pin()
    assignments = [line.strip() for line in source.splitlines() if re.match(r'^\s*_name\s*=', line)]
    if assignments != [SELECTOR] or not all(line in source for line in SAVE_PATHS):
        raise ValueError('Android save selector/path changed; refusing a separate or redirected save')
    for path in SAVE_PATHS:
        name = path.split(' = ', 1)[0]
        if [line.strip() for line in source.splitlines() if re.match(r'^\s*' + name + r'\s*=', line)] != [path]:
            raise ValueError('Android save path has an additional override')
    namespace = re.search(r'(?m)^config/custom_user_dir_name\s*=\s*"([^"]+)"', project_config)
    if namespace is None or namespace[1] != identity['save_namespace']:
        raise ValueError('Android save namespace changed')
    extra = re.search(r'(?m)^command_line/extra_args\s*=\s*"([^"]*)"', android_options)
    if extra and extra[1]:
        raise ValueError('Android release must not inject QA/profile command-line flags')
    package = re.search(r'(?m)^package/unique_name\s*=\s*"([^"]+)"', android_options)
    if package is None or package[1] != identity['package_id']:
        raise ValueError('Android package ID changed')


def verify_key(path):
    if hashlib.sha256(Path(path).read_bytes()).hexdigest() != pin()['keystore_sha256']:
        raise ValueError('Android signing identity changed; never generate a new key for an update')


def audit_apk(apk, sdk, java_home):
    identity = pin()
    suffix = '.exe' if (Path(java_home) / 'bin/java.exe').exists() else ''
    tools = Path(sdk) / 'build-tools/36.0.0'
    result = subprocess.check_output([str(Path(java_home) / ('bin/java' + suffix)), '-jar',
        str(tools / 'lib/apksigner.jar'), 'verify', '--verbose', '--print-certs', str(apk)], text=True, encoding='utf8')
    certificates = [value.lower() for value in re.findall(r'(?m)^Signer #\d+ certificate SHA-256 digest: ([a-fA-F0-9]+)', result)]
    if certificates != [identity['signer_certificate_sha256']]:
        raise ValueError('APK certificate differs from the installed-project signing identity')
    badging = subprocess.check_output([str(tools / ('aapt2' + suffix)), 'dump', 'badging', str(apk)], text=True, encoding='utf8')
    if "package: name='" + identity['package_id'] + "'" not in badging:
        raise ValueError('APK belongs to a different application')
    if 'application-debuggable' in badging:
        raise ValueError('Shareable update APK must use a release template')
    release = json.loads((ROOT / 'config/client-updates.json').read_text())
    if "versionCode='" + str(release['sequence']) + "'" not in badging:
        raise ValueError('APK versionCode differs from the signed update sequence')
    with Path(apk).open('rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    return {'package_id':identity['package_id'], 'signer_certificate_sha256':certificates[0],
        'save_profile':identity['save_profile'], 'save_namespace':identity['save_namespace'],
        'version_code':release['sequence'], 'apk_sha256':digest,
        'physical_upgrade_tested':False, 'save_routing_depends_on_ip':False}
