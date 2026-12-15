import copy
import hashlib
import json
import os
import zipfile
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

class WarmCacheContract(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory();self.root = Path(self.temp.name)
        self.seedroot = self.root / "original";self.seedroot.mkdir()
        self.backend = {"icd_path":"/verified/icd.json","icd_sha256":"1"*64,"library":"/verified/lvp.so","library_sha256":"2"*64}
        self.paths = ["cache/mesa_shader_cache_db/index", "cache/mesa_shader_cache_db/marker",
                      "cache/mesa_shader_cache_db/part0/mesa_cache.db",
                      "user-data/godot/app_userdata/ОРОМ/shader_cache/TestShaderRD/"+"a"*64+"/"+"b"*40+".vulkan.cache"]
        for i, name in enumerate(self.paths):
            p = self.seedroot/name;p.parent.mkdir(parents=True,exist_ok=True)
            p.write_bytes(b"" if name.endswith("marker") else ("native-cache-"+str(i)).encode())
        self.files = pair.cache_inventory(self.seedroot)
        self.raw = {"engine":{"hash":pair.ENGINE_BUILD},"renderer":"mobile","driver":"vulkan","complete":True,"passed":True}
        self.log = "OROM_MOBILE_QUALITY_OK\n"
        self.origin = {"source_commit":pair.CAPSULE,"exit_code":0,"source_unchanged":True,
                       "engine_sha256_before":pair.ENGINE,"engine_sha256_after":pair.ENGINE,
                       "backend_before":self.backend,"backend_after":self.backend,
                       "passed":False,"failure":"Explicit historical final-audio metadata refusal"}
        self.archive=self.root/"origin.zip";self.manifest=self.root/"seed.json"
        self.pin=mock.patch.object(pair,"CACHE_EVIDENCE_SHA256","");self.pin.start()
        self.rewrite_origin()

    def tearDown(self):self.pin.stop();self.temp.cleanup()

    def rewrite_origin(self, manifest_rows=None):
        raw=json.dumps(self.raw).encode();log=self.log.encode()
        self.origin["outputs"]={"raw.json":{"sha256":hashlib.sha256(raw).hexdigest()},"engine.log":{"sha256":hashlib.sha256(log).hexdigest()}}
        proof=json.dumps(self.origin).encode()
        for name,data in (("raw.json",raw),("engine.log",log),("proof.json",proof)):(self.seedroot/name).write_bytes(data)
        rows=manifest_rows or [{"path":p,**v} for p,v in self.files.items()]
        with zipfile.ZipFile(self.archive,"w") as z:
            z.writestr("shader-cache-inventory.json",json.dumps({"capsule":{"files":rows}}))
            z.writestr("capsule-standalone/observation/proof.json",proof)
            z.writestr("capsule-standalone/observation/raw.json",raw)
            z.writestr("capsule-standalone/observation/engine.log",log)
        pair.CACHE_EVIDENCE_SHA256=pair.sha(self.archive)

    def load(self):
        receipt=pair.cache_origin(self.seedroot,self.archive)
        pair.json_write(self.manifest,receipt)
        return pair.load_cache_seed(self.seedroot,self.manifest,self.archive,self.backend)

    def consumers(self):return [self.root/"before",self.root/"after"]

    def test_native_origin_does_not_reclassify_rejected_profile(self):
        seed=self.load()
        self.assertIs(seed["receipt"]["origin_technical_passed"],False)
        self.assertIn("refusal",seed["receipt"]["origin_technical_failure"])

    def test_two_exact_independent_copies_and_no_saved_state(self):
        private=self.seedroot/"user-data/godot/app_userdata/ОРОМ/OROM-save.json"
        private.write_text("private prior gameplay state")
        seed=self.load();consumers=self.consumers();result=pair.prepare_cache_pair(seed,consumers)
        for c in consumers:
            self.assertTrue(result[str(c)]["ready"])
            self.assertEqual(pair.cache_inventory(c,True),seed["receipt"]["files"])
            self.assertFalse((c/private.relative_to(self.seedroot)).exists())
            for name in self.paths:self.assertFalse(os.path.samefile(self.seedroot/name,c/name))
        for name in self.paths:self.assertFalse(os.path.samefile(consumers[0]/name,consumers[1]/name))
        pair.check_seed_unchanged(seed)

    def test_wrong_archive_digest_refused(self):
        with self.archive.open("ab") as f:f.write(b"tampered")
        with self.assertRaises(pair.Refusal):self.load()

    def test_wrong_engine_origin_refused(self):
        self.origin["engine_sha256_after"]="f"*64;self.rewrite_origin()
        with self.assertRaises(pair.Refusal):self.load()

    def test_wrong_source_origin_refused(self):
        self.origin["source_commit"]="0"*40;self.rewrite_origin()
        with self.assertRaises(pair.Refusal):self.load()

    def test_nonzero_native_exit_refused(self):
        self.origin["exit_code"]=1;self.rewrite_origin()
        with self.assertRaises(pair.Refusal):self.load()

    def test_native_error_not_hidden_by_marker(self):
        self.log += "ERROR: a resource leaked\n";self.rewrite_origin()
        with self.assertRaises(pair.Refusal):self.load()

    def test_actual_backend_must_match_origin(self):
        seed=self.load();wrong=dict(self.backend,library_sha256="9"*64)
        with self.assertRaises(pair.Refusal):pair.load_cache_seed(self.seedroot,self.manifest,self.archive,wrong)

    def test_source_payload_mismatch_refused(self):
        (self.seedroot/self.paths[0]).write_bytes(b"different compiled bytes")
        with self.assertRaises(pair.Refusal):self.load()

    def test_source_file_symlink_refused(self):
        target=self.seedroot/self.paths[0];copy=self.root/"outside";copy.write_bytes(target.read_bytes());target.unlink();target.symlink_to(copy)
        with self.assertRaises(pair.Refusal):self.load()

    def test_source_directory_symlink_refused(self):
        old=self.seedroot/"cache/mesa_shader_cache_db";moved=self.root/"moved";old.rename(moved);old.symlink_to(moved,target_is_directory=True)
        with self.assertRaises(pair.Refusal):self.load()

    def test_seed_root_alias_refused(self):
        alias=self.root/"alias";alias.symlink_to(self.seedroot,target_is_directory=True)
        with self.assertRaises(pair.Refusal):pair.cache_origin(alias,self.archive)

    def test_unapproved_file_inside_cache_refused(self):
        (self.seedroot/"cache/mesa_shader_cache_db/settings.json").write_text("must not copy")
        with self.assertRaises(pair.Refusal):self.load()

    def test_unsafe_manifest_paths_refused(self):
        bad=["../secret","/absolute","cache/mesa_shader_cache_db/../secret","cache//mesa_shader_cache_db/index",
             "cache/mesa_shader_cache_db/./index","cache\\mesa_shader_cache_db\\index",
             "user-data/godot/app_userdata/ОРОМ/OROM-world.json","cache/mesa_shader_cache_db/index\0suffix"]
        for name in bad:
            with self.subTest(name=name),self.assertRaises(pair.Refusal):pair.cache_relative(name)

    def test_duplicate_manifest_record_refused(self):
        rows=[{"path":p,**v} for p,v in self.files.items()];rows.append(dict(rows[0]));self.rewrite_origin(rows)
        with self.assertRaises(pair.Refusal):self.load()

    def test_manifest_tamper_refused(self):
        seed=self.load();d=json.loads(self.manifest.read_text());d["files"][self.paths[0]]["sha256"]="0"*64;pair.json_write(self.manifest,d)
        with self.assertRaises(pair.Refusal):pair.load_cache_seed(self.seedroot,self.manifest,self.archive,self.backend)

    def test_existing_consumer_not_overwritten(self):
        seed=self.load();dirs=self.consumers();dirs[0].mkdir();(dirs[0]/"existing.txt").write_text("keep")
        with self.assertRaises(pair.Refusal):pair.prepare_cache_pair(seed,dirs)
        self.assertEqual((dirs[0]/"existing.txt").read_text(),"keep")

    def test_same_consumer_not_independent(self):
        seed=self.load();d=self.consumers()[0]
        with self.assertRaises(pair.Refusal):pair.prepare_cache_pair(seed,[d,d])

    def test_consumer_inside_preserved_seed_refused(self):
        seed=self.load()
        with self.assertRaises(pair.Refusal):pair.prepare_cache_pair(seed,[self.seedroot/"new",self.root/"other"])

    def test_copy_error_preserves_failure_and_never_returns_ready(self):
        seed=self.load();original=pair.copy_cache_file;calls=[]
        def fail(source,target,expected):
            calls.append(target)
            if len(calls)==2:raise OSError("synthetic disk write refusal")
            return original(source,target,expected)
        dirs=self.consumers()
        with mock.patch.object(pair,"copy_cache_file",side_effect=fail):
            with self.assertRaises(OSError):pair.prepare_cache_pair(seed,dirs)
        proof=json.loads((dirs[0]/"cache-inputs.json").read_text())
        self.assertFalse(proof["ready"]);self.assertFalse(proof["engine_launched"])
        self.assertEqual(proof["copied_files"],1);pair.check_seed_unchanged(seed)

    def test_accidental_hardlink_copy_refused(self):
        seed=self.load()
        def link(source,target,expected):target.parent.mkdir(parents=True,exist_ok=True);os.link(source,target)
        with mock.patch.object(pair,"copy_cache_file",side_effect=link):
            with self.assertRaises(pair.Refusal):pair.prepare_cache_pair(seed,self.consumers())
        pair.check_seed_unchanged(seed)

    def test_corrupt_copy_refused(self):
        seed=self.load()
        def corrupt(source,target,expected):target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(b"corrupted")
        with mock.patch.object(pair,"copy_cache_file",side_effect=corrupt):
            with self.assertRaises(pair.Refusal):pair.prepare_cache_pair(seed,self.consumers())
        pair.check_seed_unchanged(seed)

    def test_immutable_seed_guard_detects_later_cache_mutation(self):
        seed=self.load();pair.prepare_cache_pair(seed,self.consumers());(self.seedroot/self.paths[0]).write_bytes(b"changed")
        with self.assertRaises(pair.Refusal):pair.check_seed_unchanged(seed)

    def test_immutable_seed_guard_detects_later_origin_mutation(self):
        seed=self.load();(self.seedroot/"raw.json").write_text("changed")
        with self.assertRaises(pair.Refusal):pair.check_seed_unchanged(seed)

    def test_consumer_tampering_stops_before_engine(self):
        seed=self.load();dirs=self.consumers();prepared=pair.prepare_cache_pair(seed,dirs)
        (dirs[0]/self.paths[0]).write_bytes(b"mutated after prepare")
        with mock.patch.object(pair,"verify_project",return_value={}),mock.patch.object(pair,"load_observer",return_value=object()),mock.patch.object(pair.subprocess,"Popen") as launch:
            with self.assertRaises(pair.Refusal):pair.run_case(self.root,pair.SOURCE16,object(),"static-village",dirs[0],999999,prepared[str(dirs[0])])
            launch.assert_not_called()

    def test_missing_cache_family_refused(self):
        target=self.seedroot/self.paths[-1];target.unlink()
        with self.assertRaises(pair.Refusal):self.load()

    def test_explicit_byte_and_file_limits(self):
        for name,value in (("CACHE_LIMIT_FILE_BYTES",1),("CACHE_LIMIT_BYTES",2),("CACHE_LIMIT_FILES",1)):
            with self.subTest(name=name),mock.patch.object(pair,name,value),self.assertRaises(pair.Refusal):self.load()

    def test_fresh_policy_cannot_accept_silent_warm_seed(self):
        args=["--baseline",str(self.root/"baseline"),"--candidate",str(self.root/"candidate"),"--godot","/unused/godot",
              "--output",str(self.root/"output"),"--controller-commit","2"*40,"--cache-seed-root",str(self.seedroot)]
        with mock.patch.object(pair,"verify_project",return_value={}),mock.patch.object(pair,"verify_controller",return_value={}),mock.patch.object(pair.subprocess,"Popen") as launch:
            with self.assertRaises(pair.Refusal):pair.main(args)
            launch.assert_not_called()

    def test_manifest_symlink_parent_cannot_write_into_seed(self):
        alias = self.root / "manifest-alias"
        alias.symlink_to(self.seedroot, target_is_directory=True)
        args = ["--source-case", str(self.seedroot), "--evidence-zip", str(self.archive),
                "--output", str(alias / "new.json"), "--controller-project", str(self.root),
                "--controller-commit", "2" * 40]
        with mock.patch.object(pair, "verify_controller", return_value={}):
            with self.assertRaises(pair.Refusal): pair.cache_manifest_main(args)
        self.assertFalse((self.seedroot / "new.json").exists())

    def test_failed_native_cache_output_preserves_separate_seed_proof(self):
        seed = self.load(); dirs = self.consumers()
        pair.prepare_cache_pair(seed, dirs)
        (dirs[0] / "cache/mesa_shader_cache_db/unexpected-output").write_bytes(b"refuse")
        receipt = {"passed": True}
        pair.record_cache_final(receipt, dirs[0], seed)
        self.assertIs(receipt["passed"], False)
        self.assertIs(receipt["original_seed_unchanged"], True)
        self.assertIn("cache_output_failure", receipt)
        self.assertNotIn("cache_failure", receipt)


if __name__=="__main__":unittest.main()
