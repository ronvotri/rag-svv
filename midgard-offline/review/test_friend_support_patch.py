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

    def test_explicit_source_forwarding_preserves_defaults_and_nested_calls(self):
        main='''func damage_enemy(e: Enemy, base: float, push: = Vector3.ZERO, elem := "neutral", tag := "", owner := "") -> float:
    var dealt = base
    e.hurt(dealt, push)
    return dealt
func line_shot(p: Player, e: Enemy, dmg: float):
    var result = damage_enemy(e, maxf(dmg, 1.0), Vector3.ZERO)
    return result
func _flush_basic():
    damage_enemy(target, 10.0)
'''
        player='''class_name Player
func _basic_attack(delta: float, world: World):
    world.damage_enemy(target, base)
func _tick_dash(world: World):
    world.damage_enemy(target, base)
'''
        skills='''static func cast(world: World, p: Player, sk: Dictionary):
    world.damage_enemy(target, maxf(2.0, 1.0), Vector3.ZERO, "neutral")
    other.damage_enemy(target, 4.0)
'''
        m,p,k=mod.patch_explicit_project(main,player,skills)
        self.assertIn('owner := "", svv_w46_source_actor: Player = null) -> float:',m)
        self.assertIn("var svv_w46_actor: Variant = svv_w46_source_actor",m)
        self.assertIn("svv_w46_damage_from(p, e, maxf(dmg, 1.0), Vector3.ZERO)",m)
        self.assertIn('func svv_w46_damage_from(svv_w46_source: Player, e: Enemy, base: float, push: = Vector3.ZERO, elem := "neutral", tag := "", owner := "") -> float:',m)
        self.assertIn("return damage_enemy(e, base, push, elem, tag, owner, svv_w46_source)",m)
        self.assertIn("damage_enemy(target, 10.0)",m)
        self.assertIn("world.svv_w46_damage_from(self, target, base)",p)
        self.assertEqual(p.count("world.damage_enemy(target, base)"),1)
        self.assertIn("world.svv_w46_damage_from(p, target, maxf(2.0, 1.0)",k)
        self.assertIn("other.damage_enemy(target, 4.0)",k)
        for wrong in (player.replace("world: World","world: Node"), player.replace("class_name Player","class_name Other")):
            with self.assertRaises(ValueError):
                mod.patch_explicit_project(main,wrong,skills)

    def test_first_body_line_and_await_are_distinguished(self):
        audit=mod._load_audit("audit-combat-contract-wave46")
        api=mod._load_audit("audit-world-boss-maps")
        for kind,source in (
            ("main","func line_shot(p: Player, e: Enemy):\n\tdamage_enemy(e, 2.0)\n"),
            ("player","class_name Player\nfunc _basic_attack(delta: float, world: World):\n\tworld.damage_enemy(target, 2.0)\n"),
            ("skills","static func cast(world: World, p: Player):\n\tworld.damage_enemy(target, 2.0)\n"),
        ):
            forwarded, counts=mod._forward_verified_calls(source,kind,audit,api)
            self.assertEqual(sum(counts.values()),1)
            self.assertIn("svv_w46_damage_from(",forwarded)
            deferred=source.replace("\tdamage_enemy(","\tawait damage_enemy(").replace("\tworld.damage_enemy(","\tawait world.damage_enemy(")
            unchanged, counts=mod._forward_verified_calls(deferred,kind,audit,api)
            self.assertEqual(counts,{})
            self.assertEqual(unchanged,deferred)

    def test_wrapper_name_in_forwarded_call_is_not_duplicate_declaration(self):
        audit=mod._load_audit("audit-combat-contract-wave46")
        api=mod._load_audit("audit-world-boss-maps")
        source='''func damage_enemy(e: Enemy, base: float, push := Vector3.ZERO, element := "", tag := "", source := "") -> void:
    e.hurt(base, push)
func line_shot(p: Player, e: Enemy):
    svv_w46_damage_from(p, e, 2.0)
'''
        result=mod._explicit_damage_entry(source,audit,api)
        self.assertEqual(result.count("func svv_w46_damage_from("),1)
        self.assertIn("svv_w46_damage_from(p, e, 2.0)",result)
        with self.assertRaises(ValueError):
            mod._explicit_damage_entry(result,audit,api)

    def test_basic_attack_lexical_lambda_and_world_alias(self):
        audit=mod._load_audit("audit-combat-contract-wave46")
        api=mod._load_audit("audit-world-boss-maps")
        source='''class_name Player
func _basic_attack(delta: float, world: World):
    var w := world
    var callback = func attack_later():
        w.damage_enemy(target, 2.0)
    world.damage_enemy(target, 3.0)
    callback.call()
var unrelated = func(): pass
func other():
    pass
'''
        forwarded, counts=mod._forward_verified_calls(source,"player",audit,api)
        self.assertEqual(counts,{"_basic_attack":2})
        self.assertIn("w.svv_w46_damage_from(self, target, 2.0)",forwarded)
        self.assertIn("world.svv_w46_damage_from(self, target, 3.0)",forwarded)
        self.assertIn("var unrelated = func(): pass",forwarded)
        shadowed=source.replace("func attack_later():","func attack_later(world: World):")
        unchanged, counts=mod._forward_verified_calls(shadowed,"player",audit,api)
        self.assertEqual(counts,{})
        self.assertEqual(unchanged,shadowed)
        reassigned=source.replace("callback.call()","world = other_world\n    callback.call()")
        unchanged, counts=mod._forward_verified_calls(reassigned,"player",audit,api)
        self.assertEqual(counts,{})
        self.assertEqual(unchanged,reassigned)

    def test_typed_skill_lambda_actor_shadow_rejected(self):
        audit=mod._load_audit("audit-combat-contract-wave46")
        api=mod._load_audit("audit-world-boss-maps")
        source='''static func cast(world: World, p: Player):
    var later = func():
        world.damage_enemy(target, 2.0)
    world.damage_enemy(target, 3.0)
'''
        forwarded, counts=mod._forward_verified_calls(source,"skills",audit,api)
        self.assertEqual(counts,{"cast":2})
        self.assertIn("world.svv_w46_damage_from(p, target, 2.0)",forwarded)
        shadowed=source.replace("func():","func(p: Player):")
        unchanged, counts=mod._forward_verified_calls(shadowed,"skills",audit,api)
        self.assertEqual(counts,{})
        self.assertEqual(unchanged,shadowed)

    def test_recovered_declaration_blank_lines_and_nested_defaults(self):
        audit=mod._load_audit("audit-combat-contract-wave46")
        api=mod._load_audit("audit-world-boss-maps")
        source='''func damage_enemy(
    e: Enemy, base: float,
    push := Vector3(0, 0, 0), elem := "neutral",
    tag := "", owner := ""
) -> float:

    var dealt = base
    e.hurt(dealt, push)
    return dealt
'''
        result=mod._explicit_damage_entry(source,audit,api)
        self.assertIn("var svv_w46_actor: Variant = svv_w46_source_actor",result)
        self.assertIn("return damage_enemy(e, base, push, elem, tag, owner, svv_w46_source)",result)
        self.assertEqual(result.count("e.hurt("),1)
        self.assertIn("push := Vector3(0, 0, 0)",result)
        self.assertIn('owner := ""',result)
        self.assertIn(") -> float:\n",result)
        no_type=source.replace(") -> float:","):")
        result=mod._explicit_damage_entry(no_type,audit,api)
        self.assertIn("return damage_enemy(e, base, push, elem, tag, owner, svv_w46_source)",result)

    def test_explicit_void_entry_uses_native_call_without_return(self):
        audit=mod._load_audit("audit-combat-contract-wave46")
        api=mod._load_audit("audit-world-boss-maps")
        source='''func damage_enemy(e: Enemy, base: float, push := Vector3.ZERO, element := "", tag := "", source := "") -> void:
    e.hurt(base, push)
'''
        result=mod._explicit_damage_entry(source,audit,api)
        self.assertIn("\tdamage_enemy(e, base, push, element, tag, source, svv_w46_source)\n",result)
        self.assertNotIn("return damage_enemy(",result)

if __name__ == "__main__":
    unittest.main()
