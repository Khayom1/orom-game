import importlib.util,os,unittest
from pathlib import Path
root=Path(__file__).resolve().parents[3]
spec=importlib.util.spec_from_file_location("audit",root/"tools/jarvis4/j4-012-tajik-ui-coverage/audit.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Tests(unittest.TestCase):
 def test_source_scope(self):
    r=m.report(root,None);self.assertEqual(len(r['sources']),10);self.assertGreater(len(r['candidates']),40)
    self.assertNotIn('game/settings_panel.gd',m.FILES);self.assertNotIn('game/phone_ui.gd',m.FILES)
    self.assertIsNone(r['missing_glyphs_in_selected_font'])
 def test_comments_and_unicode(self):
    r=m.extract("x",'# "Салом"\n"Ғӯ" # "Хато"\n"И\u0304"\n"s"')
    self.assertEqual([x['line'] for x in r],[2,3]);self.assertEqual([x['nfc'] for x in r],[True,False])
 def test_review_only_for_two_forms(self):
    r=m.extract("x",'"Бозии танҳо"\n"Танҳо бозӣ"\n"танзимотӣ"')
    terms=m.terminology(r);self.assertTrue(terms['solo']['review']);self.assertEqual(terms['settings']['forms'],{})
 def test_known_font(self):
    font=os.getenv("OROM_FIXTURE_FONT","/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf")
    self.assertEqual(m.report(root,font)['missing_glyphs_in_selected_font'],[])
if __name__=="__main__":unittest.main()
