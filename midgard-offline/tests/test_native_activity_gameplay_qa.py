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

    def test_acceptance_observes_combat_without_faking_enemy_damage_or_time(self):
        source = (ROOT / 'review/native-activity-gameplay-qa.gd').read_text(encoding='utf-8')
        for pattern in (r'\.hp\s*=', r'\.max_hp\s*=', r'\.left\s*=',
                        r'\.banked\s*=', r'\.checks\s*=', r'\.take_damage\(',
                        r'\.hurt\(', r'\.die\('):
            self.assertIsNone(re.search(pattern, source), pattern)
        for marker in ('Input.action_press("move_right")', 'world.training_dummies(1)',
                       'dummy.get_meta("svv_activity_hit_hp"', 'world.meter_stats.get("total"',
                       'RunSave.hero_snapshot(world)', 'world.training_levels(',
                       'select.pressed.emit()', 'encounter.call("begin")',
                       'encounter.call("score")', 'festival_sixty_second_timer_not_shortened',
                       'festival_record_and_build_survive_profile_reload',
                       'activities_preserve_wallet_inventory_cards_and_class_progress'):
            self.assertIn(marker, source)
        self.assertNotIn('Save.data[', source)
        self.assertIsNone(re.search(r'Save\.data\.[A-Za-z_]\w*\s*=', source))


if __name__ == '__main__':
    unittest.main()
