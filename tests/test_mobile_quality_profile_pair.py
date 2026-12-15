import copy
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

PATH=Path(__file__).resolve().parents[1]/"tools/mobile_quality_profile_pair.py"
spec=importlib.util.spec_from_file_location("mobile_quality_profile_pair",PATH)
pair=importlib.util.module_from_spec(spec);spec.loader.exec_module(pair)


def report(mode="static"):
    value={"engine":{"hash":pair.ENGINE_BUILD},"renderer":"mobile","driver":"vulkan","adapter":"llvmpipe (LLVM19.1.7)",
           "resolution":[1280,720],"window_size":[1280,720],"visible_rect":[1280,720],"scaled_3d_size_estimate":[1088,612],
           "max_fps":30,"physics_ticks_per_second":60,"time_scale":1,"vsync_mode":0,"audio_driver":"Dummy",
           "initial_weather":{"hour":14.4,"fog":.37,"rain":0},"settings":{"quality":1,"adaptive":False,"fps":0},
           "case":{"mode":mode,"place":"village","weather":"fog","frames":"60","seconds":"20","width":"1280","height":"720"},"blocks":[]}
    states=[False,True,True,False] if mode=="static" else [True]
    for i,on in enumerate(states):
        value["blocks"].append({"label":str(i),"fog_enabled":on,"fog_density":.02807,"camera_position":[4,8.05,114],
                                 "camera_basis":"orthonormal-yaw-pi","camera_far":240,"sun_shadows":True,"shadow_distance":40})
    return value


class PairConditions(unittest.TestCase):
    def test_matching_static_accepts(self):
        self.assertTrue(pair.validate_pair(report(),report())["matched"])

    def changed(self,field,value):
        a=report();b=copy.deepcopy(a);b[field]=value
        with self.assertRaises(pair.Refusal):pair.validate_pair(a,b)

    def test_physical_resolution_difference_rejected(self):self.changed("window_size",[2340,1080])
    def test_scaled_pixel_budget_difference_rejected(self):self.changed("scaled_3d_size_estimate",[1404,648])
    def test_compatibility_renderer_rejected(self):self.changed("renderer","gl_compatibility")
    def test_other_gpu_adapter_rejected(self):self.changed("adapter","hardware-other")
    def test_time_scale_change_rejected(self):self.changed("time_scale",2)
    def test_reduced_physics_frequency_rejected(self):self.changed("physics_ticks_per_second",30)
    def test_different_weather_rejected(self):self.changed("initial_weather",{"hour":9,"fog":0})
    def test_arbitrary_engine_alias_rejected(self):self.changed("engine",{"hash":"7d41c59c4-forged"})

    def test_adaptive_setting_change_rejected(self):
        a=report();b=copy.deepcopy(a);b["settings"]["adaptive"]=True
        with self.assertRaises(pair.Refusal):pair.validate_pair(a,b)

    def test_changed_route_place_rejected(self):
        a=report();b=copy.deepcopy(a);b["case"]["place"]="open"
        with self.assertRaises(pair.Refusal):pair.validate_pair(a,b)

    def test_partial_pair_rejected(self):
        a=report();b=copy.deepcopy(a);b["blocks"].pop()
        with self.assertRaises(pair.Refusal):pair.validate_pair(a,b)

    def test_static_viewpoint_change_rejected(self):
        a=report();b=copy.deepcopy(a);b["blocks"][1]["camera_position"][0]+=.1
        with self.assertRaises(pair.Refusal):pair.validate_pair(a,b)

    def test_static_shadow_quality_change_rejected(self):
        a=report();b=copy.deepcopy(a);b["blocks"][2]["shadow_distance"]=15
        with self.assertRaises(pair.Refusal):pair.validate_pair(a,b)

    def test_fog_order_change_rejected(self):
        a=report();b=copy.deepcopy(a);b["blocks"][2]["fog_enabled"]=False
        with self.assertRaises(pair.Refusal):pair.validate_pair(a,b)

    def test_actual_dynamic_motion_is_retained_not_pixel_equated(self):
        a=report("walk");b=copy.deepcopy(a);b["blocks"][0]["camera_position"][2]+=1.2
        self.assertTrue(pair.validate_pair(a,b)["matched"])
        self.assertNotEqual(a["blocks"][0]["camera_position"],b["blocks"][0]["camera_position"])


class ProjectIdentity(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.root=Path(self.temp.name)
        self.head=pair.SOURCE16;self.dirty=False;self.files=set(pair.CAPSULE_DIFF)
        for name in pair.OBSERVER_FILES:
            path=self.root/name;path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(("pinned-content:"+name).encode())

    def tearDown(self):self.temp.cleanup()

    def git(self,root,*args):
        if args==("rev-parse","HEAD"):return self.head.encode()+b"\n"
        if args==("diff","--name-only",pair.SOURCE16,pair.CAPSULE):return ("\n".join(sorted(self.files))+"\n").encode()
        if args[0]=="show":return ("pinned-content:"+args[1].split(":",1)[1]).encode()
        if args[0]=="rev-parse":return b"verified-tree\n"
        raise AssertionError(args)

    def invoke(self,expected):
        with mock.patch.object(pair,"git",side_effect=self.git),mock.patch.object(pair.subprocess,"run",return_value=subprocess.CompletedProcess([],1 if self.dirty else 0)):
            return pair.verify_project(self.root,expected)

    def test_exact_source16_with_pinned_observer(self):
        self.assertEqual(self.invoke(pair.SOURCE16)["source_commit"],pair.SOURCE16)

    def test_exact_capsule_with_same_observer(self):
        self.head=pair.CAPSULE
        self.assertEqual(self.invoke(pair.CAPSULE)["observer_commit"],pair.OBSERVER)

    def test_wrong_head_rejected(self):
        self.head="0"*40
        with self.assertRaises(pair.Refusal):self.invoke(pair.SOURCE16)

    def test_uncommitted_runtime_rejected(self):
        self.dirty=True
        with self.assertRaises(pair.Refusal):self.invoke(pair.SOURCE16)

    def test_unapproved_source_rejected(self):
        with self.assertRaises(pair.Refusal):self.invoke("1"*40)

    def test_extra_runtime_change_rejected(self):
        self.files.add("game/main.gd")
        with self.assertRaises(pair.Refusal):self.invoke(pair.SOURCE16)

    def test_modified_observer_rejected(self):
        (self.root/pair.OBSERVER_FILES[0]).write_text("silently increased readiness deadline")
        with self.assertRaises(pair.Refusal):self.invoke(pair.SOURCE16)


class ControllerIdentity(unittest.TestCase):
    def test_exact_published_controller_bytes_required(self):
        with mock.patch.object(pair,"git",return_value=PATH.read_bytes()):
            receipt=pair.verify_controller(Path("/unused"),"2"*40)
        self.assertEqual(receipt["controller_commit"],"2"*40)
        self.assertEqual(len(receipt["controller_git_blob_sha1"]),40)

    def test_different_code_cannot_claim_published_controller(self):
        with mock.patch.object(pair,"git",return_value=PATH.read_bytes()+b"#changed"):
            with self.assertRaises(pair.Refusal):pair.verify_controller(Path("/unused"),"2"*40)

    def test_branch_alias_is_not_exact_controller_identity(self):
        with self.assertRaises(pair.Refusal):pair.verify_controller(Path("/unused"),"quality/orom-mobile-profile")


if __name__=="__main__":unittest.main()
