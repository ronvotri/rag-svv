"""Status capability gate must refuse unknown or unobservable statuses."""
from pathlib import Path
import importlib.util
import unittest
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("control",ROOT/"tools/patch-friend-control-wave46.py")
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class ControlContract(unittest.TestCase):
    def test_declared_status_members_and_native_literal(self):
        main='func apply_status(e: Enemy, kind: String, duration: float):\n\te.set_status(kind,duration)\n'
        enemy='var status_kind = ""\nvar status_t = 0.0\nfunc set_status(kind: String, duration: float):\n\tstatus_kind = kind\n\tstatus_t = duration\nfunc tick():\n\tif status_kind == "stun":\n\t\tpass\n'
        report=mod.inspect(main,enemy)
        self.assertEqual(report["keys"],{"stun":True,"slow":False,"blind":False})
        self.assertEqual(report["state_fields"],["status_kind","status_t"])
        self.assertEqual(mod.inspect(main.replace("Enemy","Node"),enemy)["state_fields"],[])
        self.assertEqual(mod.inspect(main.replace("e.set_status","e.other"),enemy)["state_fields"],[])
        self.assertFalse(any(mod.inspect(main,enemy.replace("var status_","var other_"))["keys"].values()))
    def test_missing_exact_literal(self):
        main='func apply_status(e: Enemy, kind: String, duration: float):\n\te.set_status(kind,duration)\n'
        enemy='var status_kind = ""\nfunc set_status(kind: String, duration: float):\n\tstatus_kind = kind\nfunc tick():\n\tif status_kind == "stunned":\n\t\tpass\n'
        self.assertFalse(mod.inspect(main,enemy)["keys"]["stun"])
if __name__=="__main__":
    unittest.main()
