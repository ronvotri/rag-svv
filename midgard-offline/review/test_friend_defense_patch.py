"""Verify the incoming damage patch refuses uncertain contracts."""
from pathlib import Path
import importlib.util
import unittest
ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("defense", ROOT / "tools/patch-friend-defense-wave46.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class DefensePatch(unittest.TestCase):
    def test_final_debit_preserves_native_body(self):
        source = 'func _take_damage(enemy: Enemy, amount: float, world: World):\n\tif amount <= 0:\n\t\treturn\n\tvar final_damage = amount * 0.5\n\thp -= final_damage\n\tif hp <= 0:\n\t\tdie()\nfunc other():\n\tpass\n'
        result = mod.patch_player(source)
        self.assertIn("hp -= svv_w46_defend(enemy, final_damage)",result)
        self.assertIn("if hp <= 0:\n\t\tdie()",result)
        self.assertIn("func other():\n\tpass",result)
        self.assertEqual(result.count("hp -="),1)
        for invalid in (source.replace("Enemy","Node"),source.replace("World","Node"),source.replace("_take_damage","take_damage"),source.replace("hp -= final_damage","hp -= final_damage * 2"),source.replace("hp -= final_damage","hp -= final_damage\n\thp -= amount"),result):
            with self.assertRaises(ValueError):
                mod.patch_player(invalid)
    def test_clamped_debit(self):
        source = 'func _take_damage(e: Enemy, dmg: float, world: World):\n\thp = maxf(0.0, hp - dmg)\n'
        self.assertIn("hp = maxf(0.0, hp - svv_w46_defend(e, dmg))",mod.patch_player(source))
    def test_contract_only_counts(self):
        self.assertEqual(mod.contract("func _take_damage(e: Enemy, dmg: float, world: World):\n\thp -= dmg\n"),{"hurt_methods":1,"enemy_parameters":1,"debit_matches":1,"other_hp_debits":0})
        self.assertEqual(mod.contract("func other():\n\tpass\n")["hurt_methods"],0)
if __name__ == "__main__":
    unittest.main()
