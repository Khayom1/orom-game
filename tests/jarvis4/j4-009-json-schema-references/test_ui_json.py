import importlib.util,unittest
from pathlib import Path
root=Path(__file__).resolve().parents[3]
spec=importlib.util.spec_from_file_location("ui_json",root/"tools/jarvis4/j4-009-json-schema-references/ui_json.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Tests(unittest.TestCase):
    def setUp(self):self.defaults,self.apps=m.baseline(root)
    def test_exact_source_default_and_export_fixture(self):
        x=m.parse((root/"docs/evidence/jarvis4/j4-009-json-schema-references/phone-settings.json").read_bytes())
        self.assertEqual(x,self.defaults);self.assertEqual(m.validate(x,self.defaults,self.apps),x)
    def test_bad_json_and_nested_duplicate(self):
        for raw in (b'{"a":',b'{"a":{"x":1,"x":2}}',b'{"x":NaN}'):
            with self.assertRaises(ValueError):m.parse(raw)
    def test_bad_values_and_refs(self):
        for patch in ({"installed":["other-app"]},{"installed":["notes","notes"]},{"brightness":False},{"brightness":0.1},{"volume":3},{"dark":"false"},{"reminder_minutes":-1},{"mystery":0}):
            with self.subTest(patch=patch),self.assertRaises(ValueError):m.validate({**self.defaults,**patch},self.defaults,self.apps)
    def test_missing_key(self):
        with self.assertRaisesRegex(ValueError,"missing"):m.validate({},self.defaults,self.apps)
if __name__=="__main__":unittest.main()
