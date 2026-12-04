"""Guard destructive/proxy shortcuts out of real native-activity acceptance QA."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


class NativeGameplayAcceptance(unittest.TestCase):
    def test_probe_requires_isolation_before_any_profile_mutation(self):
        source = (ROOT / 'review/native-activity-gameplay-qa.gd').read_text(encoding='utf-8')
        run = source[source.index('func _run()'):]
        guard = run.index('explicit_isolated_flags_required')
        self.assertLess(guard, run.index('Save.set_setting('))
        self.assertLess(guard, run.index('packed.instantiate()'))
        for flag in ('--offline-test', '--offline-native-destinations', '--native-activity-gameplay-qa'):
            self.assertIn('args.has("' + flag + '")', run)
        self.assertIn('Save._name != "profile_offline_test"', run)
        self.assertIn('fresh_isolated_profile', run)
        self.assertNotIn('Save.reset_profile(', source)

    def test_matchmaking_uses_typed_roster_on_both_offline_and_lan_paths(self):
        source = (ROOT / 'original-addons/coop_activities.gd').read_text(encoding='utf-8')
        body = source[source.index('func start_activity('):source.index('func _show_waiting(')]
        self.assertIn('var _activity_roster: Array[String] = []', source)
        self.assertIn('_activity_roster.clear()', body)
        self.assertIn('_activity_roster.assign(_match_roster(w.coop_classes, _quick_class, 3))', body)
        self.assertNotIn('_activity_roster = ', body)
        self.assertLess(body.index('RunSave.exists()'), body.index('_activity_roster.clear()'))

    def test_quick_entry_never_loads_training_to_generate_a_build_in_player_runtime(self):
        source = (ROOT / 'original-addons/coop_activities.gd').read_text(encoding='utf-8')
        generator = (ROOT / 'review/quick-activity-template-build.gd').read_text(encoding='utf-8')
        builder = (ROOT / 'review/build-local-mvp-web-preview.py').read_text(encoding='utf-8')
        self.assertNotIn('_prepare_quick_build', source)
        self.assertNotIn('training_levels(', source)
        self.assertNotIn('RunSave.hero_snapshot(', source)
        self.assertIn('template = _entry_template(launch_class)', source)
        self.assertIn('RunSave.hero_snapshot(world)', generator)
        self.assertIn('GameData.CLASSES.keys()', generator)
        self.assertIn('fresh_profile_required', generator)
        self.assertIn('template_scene.unlink(missing_ok=True)', builder)

    def test_activity_admission_is_checked_before_loading_and_charged_at_native_launch(self):
        source = (ROOT / 'original-addons/coop_activities.gd').read_text(encoding='utf-8')
        self.assertNotIn('MVP_UNLOCK_KEY', source)
        self.assertNotIn('_observe_adventure_mvp', source)
        entry = source[source.index('func start_activity('):source.index('func _show_waiting(')]
        self.assertLess(entry.index('_entry_denial(activity)'), entry.index('kind = activity'))
        festival = source[source.index('func _start_festival('):source.index('func _start_boss(')]
        boss = source[source.index('func _start_boss('):source.index('func network_start_info(')]
        self.assertLess(festival.index('_charge_entry(w)'), festival.index('w.start_festival('))
        self.assertLess(boss.index('_charge_entry(w)'), boss.index('w.start_run('))
        multiplier = float(re.search(r'WORLD_BOSS_HEALTH_MULTIPLIER := ([0-9.]+)', source).group(1))
        # Removing the native 0.8 gentle-HP discount must preserve effective
        # health, rather than inflate it merely to prolong the encounter.
        self.assertAlmostEqual(multiplier, 12.0 * 0.8)
        patch = (ROOT / 'tools/patch-local-activity-gameplay.py').read_text(encoding='utf-8')
        self.assertIn('and not SVVCoopActivities.is_current("world_boss")', patch)

    def test_downed_team_victory_never_substitutes_for_paid_personal_victory(self):
        source = (ROOT / 'review/native-activity-gameplay-qa.gd').read_text(encoding='utf-8')
        self.assertIn('if victory and alive:',source)
        self.assertIn('raid_downed_team_win_no_reward_or_replay',source)
        self.assertIn('receipt.get("reason","") == "incomplete_native_result"',source)
        self.assertIn('if raid_outcome == "downed" and errors.size() == raid_error_count:',source)
        self.assertIn('_check(raid_outcome == "paid","raid_required_surviving_victory")',source)
        self.assertEqual(source.count('await _raid_phase_playtest(world, "mage")'),2)
        self.assertIn('raid_reward_replay_rejected',source)

    def test_acceptance_observes_combat_without_faking_enemy_damage_or_time(self):
        source = (ROOT / 'review/native-activity-gameplay-qa.gd').read_text(encoding='utf-8')
        for pattern in (r'\.hp\s*=', r'\.max_hp\s*=', r'\.left\s*=',
                        r'\.banked\s*=', r'\.checks\s*=', r'\.take_damage\(',
                        r'\.hurt\(', r'\.die\('):
            self.assertIsNone(re.search(pattern, source), pattern)
        for marker in ('Input.action_press("move_right")', 'world.training_dummies(1)',
                       'dummy.get_meta("svv_activity_hit_hp"', 'world.meter_stats.get("total"',
                       'RunSave.hero_snapshot(world)', 'world.training_levels(',
                       'button.pressed.emit()', 'picker.confirmed.emit()', 'encounter.call("begin")',
                       'quick_emp_without_saved_build_enters_native_arena',
                       'quick_emp_matches_three_native_npcs',
                       'quick_emp_temporary_build_not_persisted',
                       'quick_emp_keeps_saved_roster_and_progress',
                       'quick_world_boss_without_saved_build_spawns_native_mvp',
                       'quick_world_boss_matches_three_native_npcs',
                       'quick_world_boss_temporary_build_not_persisted',
                       'quick_world_boss_keeps_saved_roster_and_progress',
                       'quick_emp_reuses_current_class_saved_build',
                       'quick_emp_no_intermediate_training_at_normal_speed',
                       'quick_world_boss_no_intermediate_training_at_normal_speed',
                       'quick_world_boss_new_profile_locked',
                       'quick_world_boss_locked_entry_rejected',
                       'quick_world_boss_branch_survives_reload',
                       'quick_emp_one_attempt_consumed',
                       'quick_world_boss_one_branch_consumed',
                       'quick_world_boss_cancel_before_result',
                       'quick_world_boss_cancel_no_reward',
                       'raid_native_enemy_pressure_observed',
                       'raid_victory_duration_within_initial_balance_gate',
                       'raid_progress_changes_only_by_verified_reward',
                       'raid_reward_survives_encrypted_reload',
                       'quick_world_boss_native_health_multiplier_applied',
                       'encounter.call("score")', 'festival_sixty_second_timer_not_shortened',
                       'festival_record_and_build_survive_profile_reload',
                       'activities_preserve_progress_except_verified_reward'):
            self.assertIn(marker, source)
        self.assertNotIn('Save.data[', source)
        self.assertIsNone(re.search(r'Save\.data\.[A-Za-z_]\w*\s*=', source))


if __name__ == '__main__':
    unittest.main()
