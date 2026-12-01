"""Reproducible town support row and reported level-up text contracts."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), ROOT / "tools" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Wave44SupportAndSkill(unittest.TestCase):
    def test_menu_support_is_adjacent_idempotent_and_preserves_members(self):
        patch = load("patch-offline-menu-cleanup")
        original = "func show_town_menu():\n" + patch.DISCORD_ROW + "\treturn\nvar keep: int = 42\n"
        changed = patch.insert_support_row(original)
        self.assertEqual(changed, original.replace(patch.DISCORD_ROW, patch.DISCORD_ROW + patch.SUPPORT_ROW))
        self.assertEqual(patch.insert_support_row(changed), changed)
        self.assertTrue(changed.endswith("var keep: int = 42\n"))
        with self.assertRaises(ValueError):
            patch.insert_support_row("func show_town_menu():\n\tpass\n")
        with self.assertRaises(ValueError):
            patch.insert_support_row(changed + patch.SUPPORT_ROW)

    def test_reported_descriptions_keep_names_and_support_direct_english_keys(self):
        loc = load("localize_original")
        batch = json.loads((ROOT / "patches/vi-ui-batch-074.json").read_text(encoding="utf-8"))
        translations = loc.load_translations(ROOT / "patches/vi-ui.json")
        self.assertEqual(set(batch), set(loc.SKILL_UI_KEYS_WAVE44))
        for key, value in batch.items():
            self.assertEqual(translations[key], value)
            self.assertNotEqual(key, value)
            self.assertEqual(loc.placeholders(key), loc.placeholders(value))
        with tempfile.TemporaryDirectory() as directory:
            project = Path(directory) / "work" / "project"
            (project / "scripts/ui").mkdir(parents=True)
            (project / "scripts/autoload").mkdir()
            (project / "locale").mkdir()
            (project / "project.godot").write_text("[application]\n", encoding="utf-8")
            (project / "scripts/ui/lang.gd").write_text('const DEFAULT: = "en"\n', encoding="utf-8")
            (project / "scripts/autoload/game_data.gd").write_text('const SKILLS: = {"spell": {"name": "Recognized Spell"}}\n', encoding="utf-8")
            first, second = loc.SKILL_UI_KEYS_WAVE44
            catalog = [{"id": "old_source_id", "en": first}, {"id": "Recognized Spell", "en": "Recognized Spell"},
                       {"id": "old_untranslated", "en": "Every attack skill gains additional damage while your barrier is active."}]
            (project / "locale/en.po").write_text("\n".join("msgid " + json.dumps(row["id"]) + "\nmsgstr " + json.dumps(row["en"]) + "\n" for row in catalog), encoding="utf-8")
            dictionary = project / "translations.json"
            dictionary.write_text(json.dumps(batch, ensure_ascii=False), encoding="utf-8")
            report = loc.localize(project, dictionary)
            output = {row["id"]: row["en"] for row in loc.read_po(project / "locale/vi.po")}
            self.assertEqual(output["old_source_id"], batch[first])
            self.assertEqual(output[first], batch[first])
            self.assertEqual(output[second], batch[second])
            self.assertEqual(output["Recognized Spell"], "Recognized Spell")
            review = report["skill_description_review"]
            self.assertEqual(review["missing_prose_count"], 1)
            self.assertEqual(review["review_keys"], [catalog[-1]["en"]])
            self.assertTrue(all(row["authored"] for row in review["reported_keys"]))
            self.assertFalse(review["complete_translation_claimed"])


if __name__ == "__main__":
    unittest.main()
