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

    def test_outgoing_inferred_source_and_nested_arguments(self):
        audit=load("audit-combat-contract-wave46")
        api=load("audit-world-boss-maps")
        source='''func damage_enemy(e: Enemy, base: float, extra: = null, tag := "private,label"):
    if extra is Player:
        e.hurt(base, Vector3.ZERO)
func _hitscan_hit(p: Player, e: Enemy, dmg: float):
    damage_enemy(e, maxf(dmg, 1.0), p, "private, value")
func other():
    world.damage_enemy(enemy, 12, null)
    print("damage_enemy(fake, 8)")
'''
        result=audit.outgoing_routes(source,api)
        self.assertEqual(result["distinct_call_shapes"],2)
        self.assertEqual(result["damage_enemy_parameters"][2]["default"],"null")
        self.assertTrue(result["damage_enemy_parameters"][2]["checked_player"])
        direct=result["calls"][0]
        self.assertEqual(direct["arguments"][0],{"shape":"parameter","index":1,"type":"Enemy"})
        self.assertEqual(direct["arguments"][2],{"shape":"parameter","index":0,"type":"Player"})
        self.assertTrue(direct["source_forwarded"])
        self.assertEqual(direct["arguments"][3],{"shape":"string"})
        self.assertEqual(result["calls"][1]["receiver"],"qualified")
        self.assertFalse(result["calls"][1]["source_forwarded"])
        self.assertNotIn("private",json.dumps(result))

    def test_await_cue_is_local_to_current_body_line(self):
        audit=load("audit-combat-contract-wave46")
        api=load("audit-world-boss-maps")
        source='''func previous():
    await something()
func attack(p: Player, e: Enemy):
    damage_enemy(e, 2.0)
    await damage_enemy(e, 3.0)
'''
        calls=audit.outgoing_routes(source,api)["calls"]
        self.assertEqual(len(calls),2)
        self.assertFalse(calls[0]["call_in_await_line"])
        self.assertTrue(calls[1]["call_in_await_line"])

    def test_outgoing_ignores_comments_and_unbalanced_calls(self):
        audit=load("audit-combat-contract-wave46")
        api=load("audit-world-boss-maps")
        source='''func attack(p: Player, e: Enemy):
    # damage_enemy(e, 5, p)
    damage_enemy(e, [1,2], p)
func unfinished(p: Player):
    damage_enemy(
'''
        result=audit.outgoing_routes(source,api)
        self.assertEqual(result["distinct_call_shapes"],1)
        self.assertEqual(len(result["calls"][0]["arguments"]),3)
        self.assertTrue(result["calls"][0]["source_forwarded"])

if __name__=="__main__":
    unittest.main()
