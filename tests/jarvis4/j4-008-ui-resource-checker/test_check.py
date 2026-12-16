import importlib.util,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[3]
spec=importlib.util.spec_from_file_location("check",ROOT/"tools/jarvis4/j4-008-ui-resource-checker/check.py")
a=importlib.util.module_from_spec(spec); spec.loader.exec_module(a)
class References(unittest.TestCase):
    def test_real(self):
        r=a.inspect(str(ROOT))
        self.assertEqual(len(r["results"]),5)
        self.assertTrue(any(row["reference_uses"]>0 for row in r["results"]))
    def test_gd_literal_and_dynamic(self):
        self.assertEqual(a.gd('# preload("res://no")\nload("res://existing.svg")\nload("res://"+key)\nload("res://missing.gd")'),[(2,"existing.svg"),(4,"missing.gd")])
    def test_scene_rejections(self):
        src='[ext_resource path="res://missing.svg" id="1"]\n[node name="root"]\n[node name="child" parent="missing"]\ntexture=ExtResource("2")\n'
        self.assertEqual({e[1] for e in a.scene(src,lambda _:False)},{"missing resource","missing static parent","undeclared resource id"})
    def test_scene_positive(self):
        src='[ext_resource path="res://label.gd" id="1"]\n[sub_resource type="Resource" id="y"]\n[node name="root"]\n[node name="child" parent="."]\nscript=ExtResource("1")\nmetadata/test=SubResource("y")\n'
        self.assertEqual(a.scene(src,lambda p:p=="label.gd"),[])
if __name__=="__main__":unittest.main()
