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
                       'encounter.call("score")', 'festival_sixty_second_timer_not_shortened',
                       'festival_record_and_build_survive_profile_reload',
                       'activities_preserve_progress_except_verified_reward'):
            self.assertIn(marker, source)
        self.assertNotIn('Save.data[', source)
        self.assertIsNone(re.search(r'Save\.data\.[A-Za-z_]\w*\s*=', source))


if __name__ == '__main__':
    unittest.main()
