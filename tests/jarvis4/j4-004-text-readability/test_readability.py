import importlib.util,os,unittest
from pathlib import Path
from PIL import ImageFont
root=Path(__file__).resolve().parents[3]
spec=importlib.util.spec_from_file_location("tool",root/"tools/jarvis4/j4-004-text-readability/readability.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
FONT=os.getenv("OROM_FIXTURE_FONT","/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf")
class Tests(unittest.TestCase):
    def test_fixtures(self):
        r=m.audit(root,FONT)
        self.assertEqual({x["scale"] for x in r["measurements"]},{100,125,150,200})
        self.assertEqual({tuple(x["fixture"]) for x in r["measurements"]},{(150,48),(240,72)})
        self.assertGreater(len(r["measurements"]),40)
        self.assertEqual(r["missing_glyphs"],[])
        self.assertGreaterEqual(r["contrast"]["light"],4.5)
        self.assertLess(r["contrast"]["negative_fixture"],4.5)
        self.assertTrue(any(x["vertical_overflow"] for x in r["measurements"]))
    def test_width_and_height_rejections(self):
        font=ImageFont.truetype(FONT,36)
        self.assertTrue(m.measure("Мутобиқсозии худкор",font,30,10)["vertical_overflow"])
        self.assertTrue(m.measure("Мутобиқсозии",font,25,100)["horizontal_overflow"])
        self.assertFalse(m.measure("Салом",font,240,72)["horizontal_overflow"])
        with self.assertRaises(ValueError): m.wrap("x",font,0)
    def test_real_label_provenance(self):
        labels,_=m.extract(root)
        self.assertIn("Зернависҳои тоҷикӣ",{x["label"] for x in labels})
if __name__=="__main__": unittest.main()
