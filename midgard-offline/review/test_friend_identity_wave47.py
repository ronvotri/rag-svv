import importlib.util
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]
p=ROOT/"tools/patch-friend-identity-wave47.py"
spec=importlib.util.spec_from_file_location("identity",p)
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class IdentityPatch(unittest.TestCase):
    def test_only_actual_party_setup(self):
        source='func _add_party_hero(class_id: String, at: Vector3, profile: = {}) -> void :\n\tvar h := Player.new()\n\th.setup(class_id, profile)\nfunc other():\n\th.setup(class_id, profile)\n'
        result=mod.patch_main(source)
        self.assertIn('profile.is_empty() and _svv_w45_runtime_enabled()',result)
        self.assertIn('SVVAssistant._party_members()',result)
        self.assertIn('h.get_meta("svv_w45_guest_job", "")',result)
        self.assertEqual(result.split('func other():')[1],source.split('func other():')[1])
        with self.assertRaises(ValueError):
            mod.patch_main(result)

    def test_native_name_key_and_copy(self):
        source='func setup():\n\tdef = GameData.CLASSES[class_id]\n\tappearance = profile.look\n\t_build_visual()\nstatic func profile_of(class_id: String):\n\tlook["nick"] = Save.char_name(class_id)\n'
        result=mod.patch_player(source)
        self.assertIn('appearance["nick"] = svv_display',result)
        self.assertIn('appearance = appearance.duplicate(true)',result)
        self.assertIn('def = def.duplicate(true)',result)
        self.assertIn('def["name"] = svv_display',result)
        self.assertNotIn('GameData.CLASSES[class_id]["name"] =',result)
        with self.assertRaises(ValueError):
            mod.patch_player(source.replace('Save.char_name(class_id)','"unknown"'))

    def test_ui_square_focus_and_quest_notice(self):
        ui=(ROOT/"original-addons/offline_assistant.gd").read_text()
        self.assertIn('friend_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN',ui)
        self.assertIn('friend_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED',ui)
        self.assertIn('font_focus_color", Color("253d74")',ui)
        self.assertIn('focus.draw_center = false',ui)
        nao=(ROOT/"original-addons/friend_nao_native.gd").read_text()
        self.assertIn('completion_notice_left = COMPLETION_NOTICE_SECONDS',nao)
        self.assertIn('completion_notice_left = maxf(0.0, completion_notice_left - maxf(delta, 0.0))',nao)
        self.assertIn('completion_notice_left = 0.0\n\t\tpanel.hide()',nao)

if __name__=="__main__":
    unittest.main()
