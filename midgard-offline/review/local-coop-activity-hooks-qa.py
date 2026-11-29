#!/usr/bin/env python3
"""Review co-op hooks against a private recovered/prepared native project.

No assets or recovered source are emitted. This checks patch contracts, not
real networking, combat victory or mixed-device balance.
"""
import argparse
import importlib.util
from pathlib import Path
import tempfile

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("local_activity_patch", ROOT / "tools/patch-local-coop-activities.py")
patch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(patch)


def check(project: Path) -> None:
    allowed = {
        "scripts/net/net_sync.gd": ["_start_info", "_start_maps", "_on_tower_ask", "_on_run_end", "_on_server_gone"],
        "scripts/core/main.gd": ["net_client_start", "_kill", "_end_run"],
        "scripts/core/festival_run.gd": ["_rise", "_finish"],
        "scripts/core/mvp_raid.gd": ["_spawn_boss"],
        "scripts/ui/menus.gd": ["_festival_submit", "_festival_daily_row", "_festival_go", "show_world_boss", "show_festival_result"],
    }
    for relative, functions in allowed.items():
        source = (project / relative).read_text(encoding="utf-8")
        changed = patch.transform(relative, source)
        assert changed != source, relative + " requires an unpatched input"
        assert patch.transform(relative, changed) == changed, relative + " is not idempotent"
        # Removing just the explicitly reviewed functions must yield identical
        # remaining source. This catches accidental edits to native protocols.
        original_rest = source
        changed_rest = changed
        for name in functions:
            a, b = patch.method(original_rest, name)
            original_rest = original_rest[:a] + original_rest[b:]
            a, b = patch.method(changed_rest, name)
            changed_rest = changed_rest[:a] + changed_rest[b:]
        assert original_rest == changed_rest, relative + " changed an unreviewed function"
        # A partially applied hook set is never silently treated as complete.
        damaged = source + "\n# SVVCoopActivities partial interrupted patch\n"
        try:
            patch.transform(relative, damaged)
        except ValueError:
            pass
        else:
            raise AssertionError(relative + " accepted a partial hook set")
        print("COOP_ACTIVITY_HOOKS PASS", relative)
    spec = importlib.util.spec_from_file_location("native_activity_patch", ROOT / "tools/patch-offline-native-activities.py")
    native_patch = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(native_patch)
    menus = (project / "scripts/ui/menus.gd").read_text(encoding="utf-8")
    with tempfile.TemporaryDirectory(prefix="svv-coop-hooks-", dir=ROOT / "work") as directory:
        disposable = Path(directory).resolve()
        assert disposable.is_relative_to((ROOT / "work").resolve())
        path = disposable / "scripts/ui/menus.gd"
        path.parent.mkdir(parents=True)
        path.write_text(native_patch.transform(menus), encoding="utf-8")
        patch.apply_menus(disposable)
        first = path.read_text(encoding="utf-8")
        assert first.count("SVVCoopActivities") == 9
        patch.apply_menus(disposable)
        assert path.read_text(encoding="utf-8") == first
        print("COOP_ACTIVITY_HOOKS PASS offline_then_coop_menus_idempotent")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("project", type=Path)
    check(parser.parse_args().project)
