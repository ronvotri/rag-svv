"""Regression for removal of monetary-support menu rows, not gameplay support."""
import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("menu_cleanup", ROOT / "tools/patch-offline-menu-cleanup.py")
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)


class NoDonationMenu(unittest.TestCase):
    def test_donation_rows_removed_and_other_rows_preserved(self):
        keep = '\topts.append([icon, "Discord", "Community", func():\n\t\topen_discord()])\n'
        keep += '\topts.append([icon, "Hỗ trợ hồi phục", "Bạn bè", func():\n\t\tplay()])\n'
        donation = '\topts.append([icon, tr("Support Midgard Survivors ♥"), "Ko-fi", func():\n\t\topen_kofi()])\n'
        donation += '\topts.append([icon, "Ủng hộ", "Donate", func():\n\t\topen_support()])\n'
        donation += '\topts.append([icon, "Donate", "", callback])\n'
        original = keep + donation + "var retained = 1\n"
        clean = MOD.remove_donation_rows(original)
        self.assertEqual(clean, keep + "var retained = 1\n")
        self.assertEqual(MOD.remove_donation_rows(clean), clean)

    def test_no_owner_payment_data_in_accessibility(self):
        source = (ROOT / "original-addons/ui_accessibility.gd").read_text(encoding="utf-8")
        self.assertNotIn("SUPPORT_ACCOUNT", source)
        self.assertNotIn("func _open_support(", source)
        self.assertNotIn("func _copy_support_account(", source)


if __name__ == "__main__":
    unittest.main()
