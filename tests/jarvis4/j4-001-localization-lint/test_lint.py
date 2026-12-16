import importlib.util
from pathlib import Path
import tempfile
import unittest
ROOT=Path(__file__).resolve().parents[3]
spec=importlib.util.spec_from_file_location("lint",ROOT/"tools/jarvis4/j4-001-localization-lint/lint.py")
m=importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
class LintTests(unittest.TestCase):
    def test_actual_pinned_sources(self):
        report=m.audit(ROOT)
        self.assertEqual(report["baseline"],m.BASE)
        self.assertEqual(len(report["sources"]),2)
        self.assertTrue(all(s["count"] for s in report["sources"]))
        self.assertIn("ОРОМ · Танзимот",{r["text"] for r in report["rows"]})
    def test_duplicate_and_missing_keys(self):
        with tempfile.TemporaryDirectory() as d:
            file=Path(d)/"l.json"
            file.write_text('{"id":"a","id":"b"}')
            with self.assertRaisesRegex(ValueError,"duplicate"): m.load_table(file)
        self.assertEqual(m.validate_tables({"a":"{name}","b":"%d"},{"a":"%s","c":"1"}),
                         {"missing":["b"],"unexpected":["c"],"placeholder_mismatches":["a"]})
    def test_placeholder_escapes_and_order(self):
        self.assertEqual(m.placeholders("{v} {q} %% {{hi}}"),m.placeholders("{q} {v}"))
        self.assertNotEqual(m.placeholders("%s %d"),m.placeholders("%d %s"))
    def test_unicode_glyph_and_size(self):
        self.assertEqual(m.glyph_gaps("ҒӢ","Ғ"),["Ӣ"])
        self.assertIn("empty_or_malformed",m.issues("Ғ\ufffd"))
        self.assertIn("non_nfc",m.issues("И\u0304"))
        self.assertIn("truncation_risk_heuristic",m.issues("Ғ"*43))
    def test_comments_and_duplicate_settings(self):
        rows,dupes=m.scan("x",'# "Фиреб"\n_toggle(&"fps","Қимат")\n_toggle(&"fps","Дигар")'.encode())
        self.assertEqual([r["line"] for r in rows],[2,3])
        self.assertEqual(dupes,["fps"])
if __name__=="__main__": unittest.main()
