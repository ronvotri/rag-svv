"""Authored source patch tests; do not assert recovered source matches."""
from pathlib import Path
import importlib.util
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("support", ROOT / "tools/patch-friend-support-wave46.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class SupportPatch(unittest.TestCase):
    def test_real_authored_mira_heal_anchor(self):
        source = (ROOT / "original-addons/offline_assistant.gd").read_text(encoding="utf-8")
        result = mod.patch_heal(source)
        self.assertIn('call("mira_heal", acolyte, recipient, recovered)', result)
        self.assertIn("recipient.hp = minf(recipient.max_hp, recipient.hp + recovered)", result)
        self.assertEqual(result.count("recipient.hp = minf("), 1)
        with self.assertRaises(ValueError):
            mod.patch_heal(result.replace("ceilf(recipient.max_hp * 0.17)", "17"))
    def test_native_damage_fixture_preserves_call(self):
        source = 'func damage_enemy(e: Enemy, p: Player, dmg: float):\n\tvar killed = e.hurt(dmg, false)\n\treturn killed\nfunc other():\n\tpass\n'
        result = mod.patch_damage(source)
        self.assertIn("e.hurt(svv_w46_support_damage(e, svv_w46_actor, dmg), false)", result)
        self.assertIn("svv_w46_support_mark(e, svv_w46_actor, svv_w46_before)", result)
        self.assertEqual(result.count("e.hurt("), 1)
        self.assertIn("func other():\n\tpass", result)
        self.assertIn("var svv_w46_actor: Variant = p", result)
        for bad in (source.replace("p: Player","p: Node"), source.replace("dmg, false","dmg * 2, false"), source.replace("var killed = e.hurt(dmg, false)","e.hurt(dmg, false)\n\te.hurt(dmg, false)"),result):
            with self.assertRaises(ValueError):
                mod.patch_damage(bad)

    def test_untyped_native_attribution_requires_typed_attack_context(self):
        source = 'func damage_enemy(e: Enemy, base: float, tag := "", source := -1):\n\tvar final_damage = base\n\te.hurt(final_damage, Vector3.ZERO)\nfunc _hitscan_hit(p: Player, e: Enemy, dmg: float):\n\tdamage_enemy(e, dmg, "tag")\n'
        result = mod.patch_damage(source)
        self.assertIn("var svv_w46_actor: Variant = _svv_w46_hit_source(e)",result)
        self.assertIn('\t_svv_w46_push_hit_source(e, p)\n\tdamage_enemy(e, dmg, "tag")\n\t_svv_w46_pop_hit_source()',result)
        for invalid in (source.replace("_hitscan_hit","other"), source.replace("p: Player","p: Node"),source.replace("damage_enemy(e, dmg,","damage_enemy(other, dmg,"),source.replace("\tdamage_enemy(e, dmg,","\treturn damage_enemy(e, dmg,")):
            with self.assertRaises(ValueError):
                mod.patch_damage(invalid)

if __name__ == "__main__":
    unittest.main()
