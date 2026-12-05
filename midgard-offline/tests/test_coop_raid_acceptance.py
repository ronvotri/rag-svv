import importlib.util
from pathlib import Path
import unittest

path=Path(__file__).resolve().parents[1]/"tools/run-local-coop-qa.py"
spec=importlib.util.spec_from_file_location("coop_runtime",path)
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class CoopRaidAcceptance(unittest.TestCase):
    def test_paid_requires_both_real_receipts(self):
        self.assertEqual(mod.classify_raid({"host":"paid","guest":"paid"},True),"paid")
        self.assertEqual(mod.classify_raid({"host":"paid","guest":"downed"},True),"downed")
        self.assertEqual(mod.classify_raid({"host":"downed","guest":"downed"},True),"downed")
    def test_missing_unknown_or_failed_result_never_retries(self):
        for outcomes, clean in [({"host":"paid"},True),({"host":"paid","guest":"failed"},True),({"host":"paid","guest":"downed"},False),({},True),({"host":"paid","guest":"paid","extra":"paid"},True)]:
            self.assertEqual(mod.classify_raid(outcomes,clean),"failed")
    def test_retry_cannot_substitute_for_paid_result(self):
        source=path.read_text(encoding="utf-8")
        self.assertEqual(source.count("run_attempt(args, 1)"),1)
        self.assertIn('if first == "downed" and args.activity == "world_boss" and not args.disconnect:',source)
        self.assertIn('if second != "paid":',source)
        self.assertIn('lines.count("COOP_RUNTIME_QA COMPLETE "+side+" errors=0") != 1',source)
