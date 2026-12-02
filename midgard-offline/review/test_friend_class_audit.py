import importlib.util
from pathlib import Path
import unittest

path = Path(__file__).with_name("audit-friend-class-wave45.py")
spec = importlib.util.spec_from_file_location("audit",path)
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)


class ClassAudit(unittest.TestCase):
    def test_class_key_not_body_alias(self):
        source = '''
const CLASSES = {
 "swordsman": {"body":"novice","weapon":"sword"},
 "mage": {"body":"mage"}
}
const STAGES = {
 "prontera": {"map":"prt_fild08","spawns":[{"id":"poring","time":0}]},
 "orc": {"map":"gef_fild14","unlock":"prontera","spawns":[["orc_warrior",1]],"boss":"orc_hero"}
}
const MONSTERS = {"poring":{"hp":20},"orc_warrior":{"hp":90},"orc_hero":{"max_hp":2000,"mvp":true}}
'''
        result = audit.class_stage_metadata(source)
        self.assertEqual(result["class_keys"],["mage","swordsman"])
        self.assertFalse(result["remaining_jobs"]["novice"]["present"])
        self.assertEqual(result["remaining_jobs"]["swordsman"]["body"],"novice")
        self.assertEqual(result["stages"]["orc"]["spawn_monsters"],["orc_warrior"])
        self.assertEqual(result["stages"]["orc"]["boss_candidates"],["orc_hero"])
        self.assertEqual(result["stages"]["orc"]["monster_stats"]["orc_hero"]["hp"],"2000")

    def test_no_fake_monster_from_unrelated_field(self):
        result = audit.class_stage_metadata('const STAGES = {"orc":{"map":"gef_fild14","title":"orc_hero","spawns":[]}}\nconst MONSTERS = {"orc_hero":{"hp":500}}\nconst CLASSES = {}')
        self.assertEqual(result["stages"]["orc"]["spawn_monsters"],[])
        self.assertEqual(result["stages"]["orc"]["boss_candidates"],[])

    def test_method_redaction(self):
        rows = audit.method_shapes('func setup(class_id: String):\n\tvar body = "novice"\n\tvar appearance = "secret-text"\n',{"setup"})
        self.assertTrue(rows[0]["novice_reference"])
        self.assertIn('"novice"',str(rows))
        self.assertNotIn("secret-text",str(rows))


if __name__ == "__main__":
    unittest.main()
