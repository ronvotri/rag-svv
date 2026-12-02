"""Source-anchor regression for disposable Wave 45 native slice."""
import importlib.util
from pathlib import Path
import unittest

PATH = Path(__file__).resolve().parents[1] / "tools/patch-friend-encounter-wave45.py"
SPEC = importlib.util.spec_from_file_location("wave45_patch", PATH)
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)


class NativeSlicePatch(unittest.TestCase):
    def test_party_marker_only_before_native_setup(self):
        source = ("func _add_party_hero(class_id: String, at: Vector3, profile: = {}) -> void :\n"
                  "\tvar h := Player.new()\n\th.setup(class_id, profile)\n\theroes.append(h)\n"
                  "func unrelated():\n\tother.setup()\n")
        changed = MOD.patch_party(source)
        self.assertIn('h.set_meta("svv_w45_guest_job", class_id)\n\th.setup', changed)
        self.assertTrue(changed.endswith("func unrelated():\n\tother.setup()\n"))
        with self.assertRaises(ValueError):
            MOD.patch_party(changed)

    def test_appearance_is_scoped_and_copied(self):
        changed = MOD.patch_appearance("func setup():\n\tappearance = profile.look\n\t_build_visual()\n")
        self.assertIn('if str(get_meta("svv_w45_guest_job", "")) == "acolyte":', changed)
        self.assertIn("appearance = appearance.duplicate(true)", changed)
        self.assertTrue(changed.endswith("\t_build_visual()\n"))
        with self.assertRaises(ValueError):
            MOD.patch_appearance("func setup():\n\tpass\n")

    def test_missing_party_anchor_rejected(self):
        with self.assertRaises(ValueError):
            MOD.patch_party("func _add_party_hero():\n\tpass\n")


if __name__ == "__main__":
    unittest.main()
