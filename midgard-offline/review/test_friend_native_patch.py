"""Source-anchor regression for disposable Wave 45 native slice."""
import importlib.util
from pathlib import Path
import unittest

PATH = Path(__file__).resolve().parents[1] / "tools/patch-friend-encounter-wave45.py"
SPEC = importlib.util.spec_from_file_location("wave45_patch", PATH)
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)


class NativeSlicePatch(unittest.TestCase):
    def test_party_marker_only_before_native_setup(self):
        source = ("func _add_party_hero(class_id: String, at: Vector3, profile: = {}) -> void :\n"
                  "\tvar h := Player.new()\n\th.setup(class_id, profile)\n\theroes.append(h)\n"
                  "func unrelated():\n\tother.setup()\n")
        changed = MOD.patch_party(source)
        self.assertIn('h.set_meta("svv_w45_guest_job", class_id)', changed)
        self.assertIn('elif str(get_meta("svv_w45_guest_job", "")) == "novice" and class_id == "super_novice":', changed)
        self.assertIn('h.set_meta("svv_w45_guest_job", "novice")\n\th.setup', changed)
        self.assertTrue(changed.endswith("func unrelated():\n\tother.setup()\n"))
        with self.assertRaises(ValueError):
            MOD.patch_party(changed)

    def test_quest_steering_preserves_native_goal_chain(self):
        source = ('class BotHero extends RefCounted:\n'
                  '\tfunc move(world, hero):\n'
                  '\t\tif false:\n\t\t\tpass\n'
                  '\t\telif raid_goal != Vector3.INF:\n\t\t\tgoal = raid_goal\n'
                  '\t\telse:\n\t\t\tgoal = original_goal\n'
                  '\t\treturn original_steer(goal)\n')
        changed = MOD.patch_quest_steering(source)
        self.assertIn('elif hero.has_meta("svv_w45_guard_goal")', changed)
        self.assertIn('Save._name == "profile_offline_test"', changed)
        self.assertIn('hero != world.player', changed)
        self.assertIn('world.get_meta("svv_w45_run_serial", 0)', changed)
        self.assertIn('goal = preload("res://addons/svv_offline/friend_quest_guard.gd").goal_for', changed)
        self.assertTrue(changed.endswith('\t\telse:\n\t\t\tgoal = original_goal\n\t\treturn original_steer(goal)\n'))
        self.assertNotIn("global_position =", changed)
        with self.assertRaises(ValueError):
            MOD.patch_quest_steering(changed)
        with self.assertRaises(ValueError):
            MOD.patch_quest_steering(source.replace("class BotHero", "class Other"))
        with self.assertRaises(ValueError):
            MOD.patch_quest_steering(source.replace("goal = raid_goal", "goal = changed_goal"))

    def test_appearance_is_scoped_and_copied(self):
        changed = MOD.patch_appearance("func setup():\n\tappearance = profile.look\n\t_build_visual()\n")
        self.assertIn('if svv_w45_guest in ["acolyte", "archer", "mage", "novice", "swordsman", "merchant", "thief", "gunslinger", "taekwon", "ninja"]:', changed)
        self.assertIn('SVVCompanionTown._resolved_look(svv_w45_guest)', changed)
        self.assertIn("appearance = appearance.duplicate(true)", changed)
        self.assertTrue(changed.endswith("\t_build_visual()\n"))
        with self.assertRaises(ValueError):
            MOD.patch_appearance("func setup():\n\tpass\n")

    def test_lifecycle_only_actual_native_start_finish_town(self):
        source = '''func start_run(class_id: String):
	running = true
func _end_run(victory: bool):
	running = false
func enter_town(class_id: String):
	running = false
func unrelated():
	running = true
'''
        changed = MOD.patch_lifecycle(source)
        self.assertIn("running = true\n\t_svv_w45_runtime_start()", changed)
        self.assertIn("_svv_w45_runtime_finish(victory, false)\n\trunning = false", changed)
        self.assertIn("_svv_w45_runtime_finish(false, true)\n\trunning = false", changed)
        self.assertIn('args.has("--friend-schedule-qa")', changed)
        self.assertIn("func unrelated():\n\trunning = true", changed)
        with self.assertRaises(ValueError):
            MOD.patch_lifecycle(changed)
        with self.assertRaises(ValueError):
            MOD.patch_lifecycle(source.replace("func _end_run", "func unrelated_end"))

    def test_schedule_snapshot_only_save_and_resume(self):
        source = '''static func save(w: World):
	d["offline_party"] = offline_party
static func resume(w: World):
	w.start_run(str(d["class"]))
static func other():
	pass
'''
        changed = MOD.patch_schedule_snapshot(source)
        self.assertIn('d["svv_w45_schedule"] = svv_decision', changed)
        self.assertIn('w.set_meta("svv_w45_resume_pending", d.duplicate(true))', changed)
        self.assertTrue(changed.endswith("static func other():\n\tpass\n"))
        with self.assertRaises(ValueError):
            MOD.patch_schedule_snapshot(changed)

    def test_bounded_process_preserves_timeout_evidence(self):
        import sys
        runner_path = PATH.parents[1] / "review/run-friend-encounter-native-qa.py"
        spec = importlib.util.spec_from_file_location("wave45_runner", runner_path)
        runner = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(runner)
        from unittest.mock import patch
        import subprocess
        error = subprocess.TimeoutExpired(["godot"], 5, output=b"W45_NATIVE_QA BOOT\n",
                                          stderr=b"SCRIPT ERROR: Parse Error: test\n")
        with patch.object(runner.subprocess, "run", side_effect=error):
            result = runner.run_bounded(["godot"], {}, 5)
        self.assertEqual(result.returncode, 124)
        self.assertIn("W45_NATIVE_QA BOOT", result.stdout)
        self.assertIn("SCRIPT ERROR", result.stderr)
        self.assertIn("W45_QA_TIMEOUT", result.stderr)

    def test_native_groups_keep_dependent_resume_and_independent_failures(self):
        runner_path = PATH.parents[1] / "review/run-friend-encounter-native-qa.py"
        spec = importlib.util.spec_from_file_location("wave45_runner", runner_path)
        runner = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(runner)
        self.assertEqual(runner.phase_group("nao_suspend"), runner.phase_group("nao_resume"))
        self.assertEqual(runner.phase_group("native_suspend"), runner.phase_group("native_recruited_journal"))
        self.assertNotEqual(runner.phase_group("nao_resume"), runner.phase_group("native_suspend"))
        self.assertNotEqual(runner.phase_group("lumi_pet"), runner.phase_group("lumiquest_suspend"))
        source = runner_path.read_text(encoding="utf-8")
        self.assertIn('if group in failed_groups:', source)
        self.assertIn('failed_groups.add(group)', source)
        self.assertIn('if report["failed_phases"]:', source)

        self.assertEqual(runner.phases_for(tuple(runner.QA_GROUPS)), list(runner.PHASES))
        self.assertEqual(set(runner.QA_GROUPS), set(runner.REQUIRED_MARKERS))
        self.assertTrue(all(runner.REQUIRED_MARKERS.values()))
        self.assertEqual([phase for phase, _ in runner.phases_for(("kira",))],
                         ["kira_suspend", "kira_resume", "kiramanaged_suspend", "kiramanaged_resume"])
        self.assertEqual([phase for phase, _ in runner.phases_for(("cole", "kira"))],
                         ["cole_suspend", "cole_resume", "colemanaged_suspend", "colemanaged_resume",
                          "kira_suspend", "kira_resume", "kiramanaged_suspend", "kiramanaged_resume"])
        markers = ["W45_NATIVE_QA PASS " + key for key in runner.REQUIRED_MARKERS["kira"]]
        self.assertEqual(runner.missing_markers(("kira",), markers), [])
        self.assertEqual(runner.missing_markers(("kira",), markers[:-1]),
                         ["kira_managed_completed_snapshot"])
        self.assertIn("haneul_native_final_report", runner.missing_markers(("kira", "haneul"), markers))

    def test_native_harness_object_get_is_not_dictionary_get(self):
        import re
        source = (PATH.parents[1] / "review/friend-encounter-native-qa.gd").read_text(encoding="utf-8")
        # These are typed Godot Object/Node references. Unlike Dictionary.get,
        # Object.get has exactly one argument, even when returning a Dictionary.
        self.assertIsNone(re.search(r'\b(?:runtime|adapter|real_world_selector)\.get\(\s*"[^"]+"\s*,', source))
        self.assertIn('var value: Variant = runtime.get("decision")', source)
        self.assertIn('func _runtime_decision(runtime: Node) -> Dictionary:', source)
        self.assertIn('value if value is Dictionary else {}', source)
        self.assertIn('Quest.same(_runtime_decision(runtime), old)', source)

    def test_missing_party_anchor_rejected(self):
        with self.assertRaises(ValueError):
            MOD.patch_party("func _add_party_hero():\n\tpass\n")


    def test_native_guest_snapshot_is_separate_and_normal_append_survives(self):
        source = ('static func save(w: World) -> bool:\n'
                  '\tfor offline_hero in w.heroes:\n'
                  '\t\tvar offline_record = hero_snapshot(w, offline_hero)\n'
                  '\t\toffline_party.append(offline_record)\n'
                  '\td["offline_party"] = offline_party\n\treturn true\n')
        changed = MOD.patch_run_save(source)
        self.assertIn('d["svv_w45_guest"] = {"schema": 1, "serial": svv_w45_serial, "hero": offline_record}', changed)
        self.assertIn('elif svv_w45_job == "archer":', changed)
        self.assertIn('d["svv_w45_elowen_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": svv_w45_stage, "phase": svv_w45_phase, "hero": offline_record}', changed)
        self.assertIn('svv_w45_stage not in ["payon", "pay_cave"]', changed)
        self.assertIn('d.has("svv_w45_guest") or d.has("svv_w45_elowen_guest") or d.has("svv_w45_eira_guest")', changed)
        self.assertIn('elif svv_w45_job == "mage":', changed)
        self.assertIn('elif svv_w45_job == "doram":', changed)
        self.assertIn('d["svv_w45_lumi_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "payon", "phase": svv_lumi_phase, "hero": offline_record}', changed)
        self.assertIn('or d.has("svv_w45_lumi_guest")', changed)
        self.assertIn('elif svv_w45_job == "novice":', changed)
        self.assertIn('or d.has("svv_w45_nao_guest")', changed)
        self.assertIn('or d.has("svv_w45_alden_guest")', changed)
        self.assertIn('or d.has("svv_w45_mino_guest")', changed)
        self.assertIn('or d.has("svv_w45_riku_guest")', changed)
        self.assertIn('or d.has("svv_w45_cole_guest")', changed)
        self.assertIn('or d.has("svv_w45_haneul_guest")', changed)
        self.assertIn('elif svv_w45_job == "taekwon":', changed)
        self.assertIn('d["svv_w45_haneul_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "turtle", "phase": svv_haneul_phase, "hero": offline_record, "martial": svv_haneul_martial.duplicate(true)}', changed)
        self.assertIn('elif svv_w45_job == "gunslinger":', changed)
        self.assertIn('d["svv_w45_cole_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "mjolnir", "phase": svv_cole_phase, "hero": offline_record, "bounty": svv_cole_bounty.duplicate(true)}', changed)
        self.assertIn('elif svv_w45_job == "thief":', changed)
        self.assertIn('d["svv_w45_riku_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "pyramid", "phase": svv_riku_phase, "hero": offline_record, "relic": svv_riku_relic.duplicate(true)}', changed)
        self.assertIn('elif svv_w45_job == "merchant":', changed)
        self.assertIn('d["svv_w45_mino_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "orc", "phase": svv_mino_phase, "hero": offline_record, "cargo": svv_mino_cargo.duplicate(true)}', changed)
        self.assertIn('elif svv_w45_job == "swordsman":', changed)
        self.assertIn('d["svv_w45_alden_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "orc", "phase": svv_alden_phase, "hero": offline_record}', changed)
        self.assertIn('d["svv_w45_nao_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "prontera", "phase": svv_nao_phase, "hero": offline_record}', changed)
        self.assertIn('d["svv_w45_eira_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "pay_cave", "phase": svv_eira_phase, "hero": offline_record}', changed)
        self.assertIn('\t\t\tcontinue\n\t\toffline_party.append(offline_record)', changed)
        self.assertTrue(changed.endswith('\td["offline_party"] = offline_party\n\treturn true\n'))
        with self.assertRaises(ValueError):
            MOD.patch_run_save(changed)
        with self.assertRaises(ValueError):
            MOD.patch_run_save("func save():\n\tpass\n")


if __name__ == "__main__":
    unittest.main()
