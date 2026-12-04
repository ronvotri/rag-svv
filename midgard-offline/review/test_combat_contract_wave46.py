"""Audit reports names/signatures and counts, not recovered bodies."""
from pathlib import Path
import importlib.util
import json
import unittest

ROOT = Path(__file__).resolve().parents[1]
def load(name):
    spec=importlib.util.spec_from_file_location(name,ROOT/"tools"/(name+".py"))
    module=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

class CombatAudit(unittest.TestCase):
    def test_discover_non_hurt_incoming_path(self):
        audit=load("audit-combat-contract-wave46")
        api=load("audit-world-boss-maps")
        source='''func receive_hit(
    e: Enemy,
    dmg: float,
    critical = false
) -> void:
    hp -= dmg
    print("private body marker")
func unrelated():
    print("private unrelated")
'''
        result=audit.inspect(source,("hurt",),api)
        self.assertIn("receive_hit",result)
        self.assertEqual(result["receive_hit"]["hp_debits"],1)
        self.assertEqual(result["receive_hit"]["hp_writes"],1)
        self.assertNotIn("private",json.dumps(result))
        self.assertNotIn("unrelated",result)
    def test_nested_attack_arguments_and_source_indices(self):
        audit=load("audit-combat-contract-wave46")
        api=load("audit-world-boss-maps")
        source='''func damage_enemy(e: Enemy, p = null, other = null, dmg: float = 0.0):
    if p is Player:
        e.hurt(maxf(dmg, 1.0), p, other)
'''
        result=audit.inspect(source,("damage_enemy",),api)["damage_enemy"]
        self.assertEqual(result["combat_calls"][0]["receiver_parameter_index"],0)
        self.assertEqual(result["combat_calls"][0]["argument_count"],3)
        self.assertEqual(result["combat_calls"][0]["argument_parameter_indices"],[-1,1,2])
        self.assertEqual(result["parameter_player_checks"],[1])
        self.assertEqual(result["combat_calls"][0]["first_argument_shape"],"expression")

if __name__=="__main__":
    unittest.main()
