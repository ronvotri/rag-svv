"""Wave 44 identity resolver and direct English skill alias regression."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class FriendIdentityAndAliases(unittest.TestCase):
    def test_each_portrait_has_same_gender_identity_profile(self):
        source = (ROOT / "original-addons/companions_town.gd").read_text(encoding="utf-8")
        profile = (ROOT / "original-addons/offline_assistant.gd").read_text(encoding="utf-8")
        for job, gender in {"acolyte": "f", "swordsman": "m", "mage": "f",
                            "archer": "f", "thief": "m", "merchant": "m",
                            "novice": "m", "gunslinger": "m", "taekwon": "m",
                            "ninja": "f", "doram": "f"}.items():
            self.assertIn('"' + job + '": {"gender": "' + gender + '"', source)
            self.assertIn('"' + job + '":', profile)
        self.assertIn("func friend_look(job: String, native_look: Dictionary)", source)
        self.assertIn("native_look.duplicate(true)", source)
        self.assertIn('for key in ["gender", "hair", "hair_color", "cloth"]', source)

    def test_existing_combat_description_gets_exact_english_alias(self):
        path = ROOT / "tools/localize_original.py"
        spec = importlib.util.spec_from_file_location("loc", path)
        loc = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(loc)
        english = "Your attack skill deals 10% more damage."
        vietnamese = "Kỹ năng tấn công của bạn gây thêm 10% sát thương."
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp) / "work" / "project"
            (project / "scripts/ui").mkdir(parents=True)
            (project / "locale").mkdir()
            (project / "project.godot").write_text("[application]\n")
            (project / "scripts/ui/lang.gd").write_text('const DEFAULT: = "en"\n')
            (project / "locale/en.po").write_text('msgid "spanish_key"\nmsgstr ' + json.dumps(english) + '\n\nmsgid "name_key"\nmsgstr "Recognized Spell"\n\n')
            dictionary = project / "translations.json"
            dictionary.write_text(json.dumps({english: vietnamese}, ensure_ascii=False), encoding="utf-8")
            loc.localize(project, dictionary)
            entries = {row["id"]: row["en"] for row in loc.read_po(project / "locale/vi.po")}
            self.assertEqual(entries["spanish_key"], vietnamese)
            self.assertEqual(entries[english], vietnamese)
            self.assertEqual(entries["name_key"], "Recognized Spell")
            self.assertNotIn("Recognized Spell", entries)


if __name__ == "__main__":
    unittest.main()
