import copy,importlib.util,json,unittest
from pathlib import Path
root=Path(__file__).resolve().parents[3]
spec=importlib.util.spec_from_file_location("receipt",root/"tools/jarvis4/j4-007-evidence-receipt/receipt.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Receipts(unittest.TestCase):
    def setUp(self): self.r=json.loads((root/"docs/evidence/jarvis4/j4-007-evidence-receipt/published-icons.json").read_text())
    def test_published(self): self.assertTrue(m.validate(self.r,root))
    def test_rejections(self):
        for patch in [{"commit":"a"*40},{"paths":self.r["paths"][:-1]},{"paths":["tools/jarvis4/j4-003-accessible-icons/../escape"]},{"claims":["device"]}]:
            with self.subTest(patch=patch):
                with self.assertRaises(ValueError):m.validate({**self.r,**patch},root)
    def test_failed_or_unrun_not_pass(self):
        for state in ("failed","not_run"):
            r=copy.deepcopy(self.r);r["checks"][0]["status"]=state
            with self.assertRaisesRegex(ValueError,"unsubstantiated"):m.validate(r)
        r=copy.deepcopy(self.r);r["checks"][-1]["status"]="passed"
        with self.assertRaisesRegex(ValueError,"cannot substantiate"):m.validate(r)
    def test_duplicate(self):
        with self.assertRaisesRegex(ValueError,"duplicate"):json.loads('{"a":1,"a":2}',object_pairs_hook=m.unique)
if __name__=="__main__":unittest.main()
