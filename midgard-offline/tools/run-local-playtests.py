#!/usr/bin/env python3
"""Sequential real-time native activity observations, never a deploy job."""
from pathlib import Path
import argparse
import json
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", required=True)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--heroes", default="swordsman,mage")
    parser.add_argument("--bosses", default="baphomet,osiris,eddga,mistress,maya,dark_lord")
    parser.add_argument("--emp", action="store_true")
    parser.add_argument("--idle", action="store_true")
    args = parser.parse_args()
    output = ROOT / "work/wave43/batches" / uuid.uuid4().hex[:12]
    output.mkdir(parents=True)
    rows = []
    print("LOCAL_PLAYTEST_BATCH " + str(output), flush=True)
    for hero in args.heroes.split(","):
        cases = ([("festival", "")] if args.emp else []) + [("world_boss", boss) for boss in args.bosses.split(",") if boss]
        for activity, boss in cases:
            cmd = [sys.executable, str(ROOT / "tools/launch-local-gameplay.py"),
                   "--project", args.project, "--godot", args.godot,
                   "--observe", "--playtest", activity, "--hero", hero, "--timeout", "360"]
            if boss:
                cmd += ["--boss", boss]
            if args.idle:
                cmd.append("--idle")
            run = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=390)
            prefix = "LOCAL_GAMEPLAY_SESSION "
            session_line = next((line[len(prefix):] for line in run.stdout.splitlines() if line.startswith(prefix)), "")
            session = Path(session_line) if session_line else None
            report = session / "combat.json" if session is not None else None
            row = {"activity": activity, "boss": boss, "hero": hero, "exit": run.returncode, "session": session_line}
            if report is not None and report.is_file():
                row["combat"] = json.loads(report.read_text(encoding="utf-8"))
            else:
                row["error"] = "missing_combat_report"
            if session is not None:
                logs = (session / "runtime.log").read_text(encoding="utf-8", errors="replace")
                row["script_errors"] = logs.count("SCRIPT ERROR:")
            rows.append(row)
            (output / "report.json").write_text(json.dumps(rows, indent=2), encoding="utf-8")
            result = row.get("combat", {})
            print("LOCAL_CASE " + json.dumps({"hero": hero, "boss": boss, "activity": activity,
                "seconds": result.get("elapsed_seconds"), "result": result.get("result"),
                "script_errors": row.get("script_errors"), "exit": run.returncode}), flush=True)
            if run.returncode or row.get("script_errors") or "error" in row:
                print("LOCAL_PLAYTEST_BATCH FAILED; inspect session before continuing", flush=True)
                return 1
    print("LOCAL_PLAYTEST_BATCH COMPLETE cases=" + str(len(rows)), flush=True)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main())
