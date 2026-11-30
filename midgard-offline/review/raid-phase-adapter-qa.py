#!/usr/bin/env python3
"""Execute the authored raid adapter and exact damage patch against an isolated
Godot fixture. No upstream client, player save, service or native combat claim.
"""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("raid_gate", ROOT / "tools/patch-raid-phases.py")
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)

ENEMY = '''extends Node3D
class_name Enemy
var hp := 1000.0
var max_hp := 1000.0
var dead := false
func hurt(amount: float) -> void:
	hp -= amount
'''

WORLD = '''extends Node
class_name World
class FixtureMap extends RefCounted:
	func height_at(_point: Vector3) -> float:
		return 0.0
var map := FixtureMap.new()
var enemies: Array[Enemy] = []
func spawn_enemy(_id: String, point: Vector3, _boss: bool) -> void:
	var enemy := Enemy.new()
	add_child(enemy)
	enemy.position = point
	enemies.append(enemy)
'''

GAME_DATA = '''extends RefCounted
const MONSTERS = {
	"baphomet": {"hp": 1000}, "osiris": {"hp": 1000},
	"eddga": {"hp": 1000}, "mistress": {"hp": 1000},
	"maya": {"hp": 1000}, "dark_lord": {"hp": 1000},
	"baphomet_jr": {"hp": 100}, "wraith": {"hp": 100},
	"mummy": {"hp": 100}, "isis": {"hp": 100}, "matyr": {"hp": 100}, "minorous": {"hp": 100},
	"bigfoot": {"hp": 100}, "smokie": {"hp": 100}, "wolf": {"hp": 100},
	"hornet": {"hp": 100}, "argiope": {"hp": 100},
	"andre": {"hp": 100}, "deniro": {"hp": 100}, "piere": {"hp": 100}, "vitata": {"hp": 100},
	"evil_druid": {"hp": 100}, "ghoul": {"hp": 100}, "khalitzburg": {"hp": 100}
}
'''

QA = '''extends SceneTree
const Phase = preload("res://addons/svv_offline/raid_phase_encounter.gd")
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("RAID_ADAPTER_FIXTURE ", "PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1

func defeat(w: World, encounter, enemy: Enemy) -> void:
	# This helper belongs ONLY to the isolated authored fixture.
	for hit in range(1000):
		if enemy.hp <= 0.0:
			break
		enemy.hurt(10000.0)
	encounter.killed(enemy)
	w.enemies.erase(enemy)
	enemy.queue_free()

func run() -> void:
	for id in Phase.CANDIDATES:
		var roster: Dictionary = Phase.resolve(id)
		check(not roster.is_empty() and roster.get("name") == "MONSTERS", "fixture_roster_" + id)
	check(Phase.resolve("unknown").is_empty(), "invalid_boss_rejected")
	for id in Phase.CANDIDATES:
		var distinct := {}
		for index in range(4):
			var offset: Vector3 = Phase.formation_offset(id, index, 4)
			distinct[offset] = true
			check(offset.is_finite() and offset.length() >= 1.0 and offset.length() <= 6.0, "bounded_formation_%s_%d" % [id, index])
		check(distinct.size() == 4, "formation_positions_distinct_" + id)
	var w := World.new()
	root.add_child(w)
	w.spawn_enemy("baphomet", Vector3.ZERO, true)
	var boss: Enemy = w.enemies[0]
	var encounter = Phase.new()
	check(encounter.begin(boss, "fixture-token", Phase.resolve("baphomet")), "controller_attaches")
	check(boss.has_meta(Phase.GUARD_META), "guard_installed_on_real_fixture_enemy")
	boss.hurt(10.0)
	check(is_equal_approx(boss.hp, 990.0), "guard_preserves_ordinary_damage")
	boss.hurt(1000.0)
	var after_burst: float = boss.hp
	check(after_burst < 990.0 and after_burst > 700.0, "guard_mitigates_burst_without_invulnerability")
	var guard: Dictionary = boss.get_meta(Phase.GUARD_META)
	check(is_zero_approx(float(guard.remaining)), "guard_consumes_burst_allowance")
	encounter.step(w, 1.0)
	check(is_equal_approx(float(guard.remaining), 12.0), "guard_refill_uses_game_delta")
	for hit in range(100):
		if boss.hp <= 700.0:
			break
		boss.hurt(10000.0)
	check(is_equal_approx(boss.hp, 700.0), "burst_stops_at_first_threshold")
	encounter.step(w, 2.5)
	check(encounter.rules.phase == 2 and encounter.summons.size() == 3 and w.enemies.size() == 4, "first_wave_uses_world_spawn")
	if encounter.summons.size() != 3:
		quit(1)
		return
	var adds: Array = encounter.summons.values()
	check(adds[0].has_meta(Phase.GUARD_META), "escort_has_own_guard")
	var escort_hp: float = adds[0].hp
	adds[0].hurt(escort_hp)
	check(adds[0].hp > 0.0 and adds[0].hp < escort_hp, "escort_is_not_one_equal_hp_hit")
	encounter.killed(adds[0])
	check(encounter.rules.remaining == 3, "living_add_is_not_defeated")
	boss.hurt(10000.0)
	check(is_equal_approx(boss.hp, 700.0), "shield_blocks_damage")
	for hit in range(1000):
		if adds[0].hp <= 0.0:
			break
		adds[0].hurt(10000.0)
	adds[0].set_meta(Phase.ADD_META, "wrong-token")
	encounter.killed(adds[0])
	check(encounter.rules.remaining == 3, "foreign_token_cannot_unlock")
	adds[0].set_meta(Phase.ADD_META, "fixture-token")
	defeat(w, encounter, adds[0])
	encounter.killed(adds[0])
	check(encounter.rules.remaining == 2, "duplicate_kill_ignored")
	defeat(w, encounter, adds[1])
	boss.hurt(10000.0)
	check(is_equal_approx(boss.hp, 700.0), "two_kills_do_not_remove_shield")
	defeat(w, encounter, adds[2])
	for hit in range(100):
		if boss.hp <= 350.0:
			break
		boss.hurt(10000.0)
	check(is_equal_approx(boss.hp, 350.0), "first_wave_unlocks_second_threshold")
	encounter.step(w, 2.5)
	check(encounter.rules.phase == 3 and encounter.summons.size() == 4, "second_wave_uses_world_spawn")
	if encounter.summons.size() != 4:
		quit(1)
		return
	for add in encounter.summons.values():
		defeat(w, encounter, add)
	check(encounter.rules.can_finish() and encounter.total_defeated == 7 and not boss.has_meta(Phase.FLOOR_META), "seven_native_fixture_deaths_unlock_final")
	encounter.step(w, 15.0)
	check(encounter.summons.size() == 2, "final_reinforcements")
	encounter.step(w, 30.0)
	check(encounter.summons.size() == 2 and encounter.total_spawned == 9, "reinforcements_bounded")
	var vanished: Enemy = encounter.summons.values()[0]
	w.enemies.erase(vanished)
	encounter.step(w, 0.1)
	check(encounter.failed, "unconfirmed_despawn_fails_closed")
	encounter.clear()
	check(encounter.summons.is_empty() and not boss.has_meta(Phase.FLOOR_META) and not boss.has_meta(Phase.GUARD_META) and not vanished.has_meta(Phase.GUARD_META), "cleanup_removes_gate")
	boss.hurt(1000.0)
	check(boss.hp <= 0.0, "no_residual_damage_gate")
	var ordinary := Enemy.new()
	w.add_child(ordinary)
	ordinary.hurt(400.0)
	check(is_equal_approx(ordinary.hp, 600.0), "ordinary_damage_unmodified")
	print("RAID_ADAPTER_FIXTURE COMPLETE errors=", errors)
	quit(0 if errors == 0 else 1)
'''

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True, type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="svv-raid-adapter-") as folder:
        project = Path(folder)
        addons = project / "addons/svv_offline"
        addons.mkdir(parents=True)
        (project / "scripts/autoload").mkdir(parents=True)
        (project / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="Isolated raid adapter fixture"\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8")
        (project / "enemy.gd").write_text(gate.transform(ENEMY), encoding="utf-8")
        (project / "world.gd").write_text(WORLD, encoding="utf-8")
        (project / "scripts/autoload/game_data.gd").write_text(GAME_DATA, encoding="utf-8")
        (project / "qa.gd").write_text(QA, encoding="utf-8")
        for name in ("raid_phase_rules", "raid_phase_encounter"):
            shutil.copyfile(ROOT / "original-addons" / (name + ".gd"), addons / (name + ".gd"))
        env = dict(os.environ)
        for name in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
            directory = project / "profile" / name.lower()
            directory.mkdir(parents=True)
            env[name] = str(directory)
        for command in (["--editor", "--import", "--quit"], ["--script", "res://qa.gd"]):
            result = subprocess.run([str(args.godot.resolve()), "--headless", "--path", str(project), *command],
                                    env=env, text=True, encoding="utf-8", errors="replace",
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
            print(result.stdout)
            if result.returncode or "SCRIPT ERROR" in result.stdout or "Parse Error" in result.stdout:
                raise SystemExit(1)
        if "RAID_ADAPTER_FIXTURE COMPLETE errors=0" not in result.stdout:
            raise SystemExit(1)

if __name__ == "__main__":
    main()
