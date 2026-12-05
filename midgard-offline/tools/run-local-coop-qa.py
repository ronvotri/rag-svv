#!/usr/bin/env python3
"""Actual isolated Godot host/guest. Never use a player's existing user folder."""
import argparse
from pathlib import Path
import os
import shutil
import subprocess
import time
import sys
import uuid

ROOT = Path(__file__).resolve().parents[1]


def main():
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    parser = argparse.ArgumentParser()
    parser.add_argument('--project', required=True, type=Path)
    parser.add_argument('--godot', required=True, type=Path)
    parser.add_argument('--activity', choices=['adventure', 'festival', 'world_boss'], default='adventure')
    parser.add_argument('--disconnect', action='store_true', help='Verify host loss during an Emp/boss activity')
    parser.add_argument('--result-reorder-test', action='store_true', help='Isolated actual boss win: deliver personal result after native end')
    parser.add_argument('--six-digits', action='store_true', help='Native LAN discovery and automatic signaling; share only six digits')
    parser.add_argument('--loopback-discovery', action='store_true', help='Explicit same-PC socket fixture; does not prove Wi-Fi broadcast across devices')
    parser.add_argument('--work', type=Path, default=ROOT / 'work/wave35')
    args = parser.parse_args()
    if args.result_reorder_test and (args.activity!='world_boss' or args.disconnect):
        parser.error('Result reorder is a World Boss victory fixture only')
    # At most one additional actual raid. A clean, verified downed result
    # is the only outcome that can request it. All other failures stop.
    first = run_attempt(args, 0)
    if first == "downed" and args.activity == "world_boss" and not args.disconnect:
        print("COOP_RUNTIME_QA VERIFIED_DOWNED_REQUIRES_SECOND_REAL_RAID",flush=True)
        second = run_attempt(args, 1)
        if second != "paid":
            raise SystemExit("Co-op acceptance requires a raid with both players alive and paid")
    elif first not in ("paid","complete"):
        raise SystemExit(1)
    if args.activity == "world_boss" and not args.disconnect:
        print("COOP_RUNTIME_QA PASS both_players_surviving_paid_victory",flush=True)

def classify_raid(outcomes, clean):
    if not clean or set(outcomes) != {"host","guest"}:
        return "failed"
    if all(value == "paid" for value in outcomes.values()):
        return "paid"
    if all(value in ("paid","downed") for value in outcomes.values()) and "downed" in outcomes.values():
        return "downed"
    return "failed"

def run_attempt(args, attempt):
    project = args.project.resolve(strict=True)
    if 'work' not in project.parts or not (project / 'project.godot').is_file():
        raise ValueError('Co-op runtime QA requires a disposable prepared project under work/')
    args.work.mkdir(parents=True, exist_ok=True)
    work = args.work / ('coop-' + args.activity + '-' + uuid.uuid4().hex[:10])
    work.mkdir()
    scene = 'svv_local_coop_runtime_qa'
    shutil.copyfile(ROOT / 'review/local-coop-runtime-qa.gd', project / (scene + '.gd'))
    (project / (scene + '.tscn')).write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://' + scene + '.gd" id="1"]\n[node name="CoopRuntimeQA" type="Node"]\nscript = ExtResource("1")\n', encoding='utf-8')
    processes = []
    logs = []
    result_adapter = project / "addons/svv_offline/coop_activities.gd"
    original_adapter = None
    try:
        if args.result_reorder_test:
            original_adapter = result_adapter.read_text(encoding="utf-8")
            anchor = '\t\t\t_receive_result.rpc_id(int(id), token, kind, personal)\n'
            if original_adapter.count(anchor)!=1:
                raise ValueError("Native co-op result reorder fixture anchor drift")
            # Test-only delivery scheduling, never a fabricated result.
            # Genuine host death/alive evidence is captured and forwarded.
            delayed = '''\t\t\tvar qa_peer := int(id)
\t\t\tvar qa_token := token
\t\t\tvar qa_kind := kind
\t\t\tvar qa_result := personal.duplicate(true)
\t\t\tget_tree().create_timer(0.75,true,false,true).timeout.connect(func(): _receive_result.rpc_id(qa_peer,qa_token,qa_kind,qa_result))
'''
            result_adapter.write_text(original_adapter.replace(anchor,delayed,1),encoding="utf-8")
            print("COOP_RUNTIME_QA REORDER_FIXTURE_INSTALLED",flush=True)
        for side in ['host', 'guest']:
            user = work / side
            (user / 'VotriValley/MidgardSVVOffline/save_snapshots').mkdir(parents=True)
            (user / 'VotriValley/MidgardSVVMVPPreview/save_snapshots').mkdir(parents=True)
            log = (work / (side + '.log')).open('w', encoding='utf-8')
            logs.append(log)
            env = dict(os.environ, APPDATA=str(user), XDG_DATA_HOME=str(user))
            command = [str(args.godot.resolve()), '--headless', '--path', str(project),
                'res://' + scene + '.tscn', '--', '--offline-test', '--no-native', '--coop-side=' + side,
                '--coop-files=' + str(work), '--coop-activity=' + args.activity,
                '--coop-attempt=' + str(attempt)]
            if args.disconnect:
                command.append('--coop-disconnect-test')
            if args.result_reorder_test:
                command.append('--coop-result-reorder-test')
            if args.six_digits:
                command.append('--six-digit-pairing')
                if args.loopback_discovery:
                    command.append('--lan-six-qa')
            processes.append(subprocess.Popen(command, env=env, stdout=log, stderr=subprocess.STDOUT))
        deadline = time.monotonic() + 360
        while time.monotonic() < deadline and any(p.poll() is None for p in processes):
            time.sleep(0.25)
        for p in processes:
            if p.poll() is None:
                p.terminate()
                p.wait(timeout=10)
        for log in logs:
            log.close()
        for suffix in ['.gd', '.tscn']:
            (project / (scene + suffix)).unlink(missing_ok=True)
        failed = False
        outcomes = {}
        for side, p in zip(['host', 'guest'], processes):
            lines = (work / (side + '.log')).read_text(encoding='utf-8', errors='replace').splitlines()
            for i, line in enumerate(lines):
                if 'COOP_RUNTIME_QA' in line or 'SCRIPT ERROR' in line:
                    print(line.encode('ascii', errors='backslashreplace').decode())
                    if 'SCRIPT ERROR' in line:
                        print('\n'.join(lines[i + 1:i + 4]))
            if p.returncode != 0 or lines.count("COOP_RUNTIME_QA COMPLETE "+side+" errors=0") != 1 or any('SCRIPT ERROR' in line or ' FAIL ' in line for line in lines):
                failed = True
            if args.activity == "world_boss" and not args.disconnect:
                prefix = "COOP_RUNTIME_QA "+side+" RAID_OUTCOME "
                found = [line[len(prefix):] for line in lines if line.startswith(prefix)]
                if len(found) == 1:
                    outcomes[side] = found[0]
                else:
                    failed = True
        print('COOP_QA_LOGS', work)
        if args.activity == "world_boss" and not args.disconnect:
            return classify_raid(outcomes, not failed)
        return "failed" if failed else "complete"
    finally:
        for p in processes:
            if p.poll() is None:
                p.terminate()
                p.wait(timeout=10)
        for log in logs:
            log.close()
        if original_adapter is not None:
            result_adapter.write_text(original_adapter,encoding='utf-8')
            print('COOP_RUNTIME_QA REORDER_FIXTURE_REMOVED',flush=True)


if __name__ == '__main__':
    main()
