#!/usr/bin/env python3
"""Run pure LAN-code/reward rules in Godot without any original game assets."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--godot', required=True, type=Path)
    parser.add_argument('--work', type=Path, default=ROOT / 'work')
    args = parser.parse_args()
    args.work.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='coop-rules-', dir=args.work) as folder:
        project = Path(folder)
        (project / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="SVV isolated co-op rules QA"\n', encoding='utf-8')
        addons = project / 'addons/svv_offline'
        addons.mkdir(parents=True)
        for name in ['coop_rewards', 'local_coop_code', 'activity_entry', 'raid_phase_rules', 'branch_pickup_rules', 'giftcode_rules']:
            shutil.copyfile(ROOT / 'original-addons' / (name + '.gd'), addons / (name + '.gd'))
        env = dict(os.environ, APPDATA=str(project / 'user'), XDG_DATA_HOME=str(project / 'user'))
        for script in ['coop-rewards-qa', 'local-coop-code-qa', 'activity-entry-qa', 'raid-phase-rules-qa', 'branch-pickup-rules-qa', 'giftcode-rules-qa']:
            shutil.copyfile(ROOT / 'review' / (script + '.gd'), project / (script + '.gd'))
            result = subprocess.run([str(args.godot.resolve()), '--headless', '--path', str(project),
                '-s', 'res://' + script + '.gd'], env=env, text=True, encoding='utf-8', errors='replace',
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
            print(result.stdout.encode('ascii', errors='backslashreplace').decode())
            if result.returncode != 0 or 'SCRIPT ERROR' in result.stdout or 'errors=0' not in result.stdout:
                raise SystemExit(1)


if __name__ == '__main__':
    main()
