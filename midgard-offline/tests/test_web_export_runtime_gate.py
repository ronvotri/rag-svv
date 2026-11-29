"""Exercise the runtime gate with actual unittest runner output, no Godot needed."""
import importlib.util
import io
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("web_export_probe", ROOT / "review/run-web-export-probe.py")
PROBE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PROBE)


class RuntimeFixtureGate(unittest.TestCase):
    def test_pass_skip_and_failure_with_real_unittest_output(self):
        class Passing(unittest.TestCase):
            def test_ok(self):
                self.assertTrue(True)

        class Skipping(unittest.TestCase):
            @unittest.skip("engine not installed")
            def test_missing(self):
                pass

        class Failing(unittest.TestCase):
            def test_failed(self):
                self.fail("fixture failure")

        for case, expected in [(Passing, True), (Skipping, False), (Failing, False)]:
            with self.subTest(case=case.__name__):
                out = io.StringIO()
                result = unittest.TextTestRunner(stream=out, verbosity=2).run(
                    unittest.defaultTestLoader.loadTestsFromTestCase(case))
                actual = PROBE.runtime_fixture_result(out.getvalue(), 0 if result.wasSuccessful() else 1)
                self.assertEqual(actual["test_count"], 1)
                self.assertEqual(actual["passed"], expected)

    def test_missing_zero_and_nonzero_exit_fail_closed(self):
        for output, code in [
            ("Ran 0 tests in 0.000s\n\nOK\n", 0),
            ("OK\n", 0),
            ("Ran 1 test in 0.1s\n\nOK\n", 1),
        ]:
            with self.subTest(output=output, code=code):
                self.assertFalse(PROBE.runtime_fixture_result(output, code)["passed"])


if __name__ == "__main__":
    unittest.main()
