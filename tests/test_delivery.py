import json
import copy
import hashlib
import contextlib
import io
from pathlib import Path
import subprocess
import tempfile
import types
import unittest
import warnings
from unittest.mock import patch
from zipfile import ZipFile

import importlib.util

_SPEC = importlib.util.spec_from_file_location("orom_assemble_delivery", Path(__file__).resolve().parents[1] / "tools" / "assemble_delivery.py")
pack = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(pack)

COMMIT="a"*40
RUN=12345


class PackagerIntegrityTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory(prefix="orom-packager-test-")
        self.root=Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def archive(self,rows):
        path=self.root/"artifact.zip"
        with warnings.catch_warnings():
            warnings.simplefilter("ignore",UserWarning)
            with ZipFile(path,"w") as output:
                for name,value in rows:output.writestr(name,value)
        return path

    def receipt(self):
        return {"name":"orom-build-evidence","id":7,"crc_verified":True,"digest":"sha256:"+"b"*64,"workflow_run":{"id":RUN,"head_sha":COMMIT}}

    def test_normal_archive_path(self):
        self.assertEqual(str(pack.archive_name("build/report.json")),"build/report.json")

    def test_unsafe_archive_paths(self):
        for name in ("../a","/a","a/../b","a\\b","C:/a","a//b","a/./b",""):
            with self.subTest(name=name), self.assertRaises(pack.Refusal):pack.archive_name(name)

    def test_duplicate_zip_member(self):
        archive=self.archive([("report.json","a"),("report.json","b")])
        with self.assertRaises(pack.Refusal):pack.inspect_archive(archive)

    def test_private_signing_material(self):
        for name in ("signing.jks","test.keystore","keys/private.key",".env"):
            with self.subTest(name=name), self.assertRaises(pack.Refusal):pack.inspect_archive(self.archive([(name,"secret")]))

    def test_extracted_file_mutation(self):
        archive=self.archive([("report.json","original")]);out=self.root/"extracted";out.mkdir()
        (out/"report.json").write_text("changed")
        with self.assertRaises(pack.Refusal):pack.inspect_archive(archive,out)

    def test_extra_extracted_file(self):
        archive=self.archive([("report.json","original")]);out=self.root/"extracted";out.mkdir()
        (out/"report.json").write_text("original");(out/"old.json").write_text("stale")
        with self.assertRaises(pack.Refusal):pack.inspect_archive(archive,out)

    def test_exact_receipt(self):
        pack.artifact_identity(self.receipt(),"orom-build-evidence",COMMIT,RUN,None)

    def test_other_run(self):
        with self.assertRaises(pack.Refusal):pack.artifact_identity(self.receipt(),"orom-build-evidence",COMMIT,RUN+1,None)

    def test_other_commit(self):
        with self.assertRaises(pack.Refusal):pack.artifact_identity(self.receipt(),"orom-build-evidence","c"*40,RUN,None)

    def test_ambiguous_old_receipt_needs_provider_binding(self):
        old=self.receipt();old.pop("workflow_run");old["source_commit"]=COMMIT
        with self.assertRaises(pack.Refusal):pack.artifact_identity(old,"orom-build-evidence",COMMIT,RUN,None)
        row=self.receipt();index={"artifacts":[row]}
        pack.artifact_identity(old,"orom-build-evidence",COMMIT,RUN,index)

    def test_failed_and_unproven_numeric_reports(self):
        for report in ({"passed":False,"checks":[{"passed":True}]},{"checks":12},{"checks":12,"failures":["bad"]},
                       {}, {"checks":True}, {"checks":[]}, {"checks":[{"passed":True}],"completed":False},
                       {"checks":[{"passed":True}],"source_stable":False}):
            with self.subTest(report=report),self.assertRaises(pack.Refusal):pack.check_report(report,"fixture")
        self.assertEqual(pack.check_report({"checks":14,"failures":[]},"fixture"),14)

    def test_engine_error_is_not_unavailable(self):
        path=self.root/"voice-logcat.log"
        path.write_text("E godot : ERROR: add_child failed\n")
        with self.assertRaises(pack.Refusal):pack.scan_logs(path)

    def vehicle_lifecycle_fixture(self):
        rows=[]
        for kind in ('suv','pickup'):
            for label,states in {'focus-before-resume':(True,True,True,False),
                'resume-before-focus':(True,True,True,False),
                'duplicate-pause':(True,True,False,False),
                'duplicate-focus':(True,True,False,False)}.items():
                for index,blocked in enumerate(states):
                    rows.append({'kind':kind,'label':f'{label}-{index}','expected_blocked':blocked,
                        'identity':{'passed':True},'cursor':{'passed':True},
                        'ack':{'acknowledged':True,'limit_ms':600,'wall_usec':25000},
                        'pcm':{'saved':True,'frames':4096,'peak':0 if blocked else .1,
                               'rms':0 if blocked else .02,
                               'path':f'res://build/vehicle-audio-focus-candidate-{kind}-{label}-{index}.wav'}})
        return {'mix_rate':44100,'audio_driver':'Dummy','max_fps':120,
                'checks':[{'passed':True} for _ in range(85)],'transitions':rows}

    def test_vehicle_lifecycle_requires_both_vehicle_kinds_and_original_sequences(self):
        good=self.vehicle_lifecycle_fixture()
        self.assertEqual(pack.inspect_vehicle_audio_lifecycle(good)['transitions'],32)
        for mutation in ('missing_pickup','duplicate','wrong_blocker'):
            bad=copy.deepcopy(good)
            if mutation=='missing_pickup':bad['transitions']=bad['transitions'][:16]
            elif mutation=='duplicate':bad['transitions'][-1]=bad['transitions'][0]
            else:bad['transitions'][0]['expected_blocked']=False
            with self.subTest(mutation=mutation),self.assertRaises(pack.Refusal):
                pack.inspect_vehicle_audio_lifecycle(bad)

    def test_vehicle_lifecycle_cannot_relabel_leaking_or_unsaved_pcm_as_pass(self):
        for mutation in ('leak','no_ack','cursor','identity','unsaved','no_resume','old_tag'):
            bad=self.vehicle_lifecycle_fixture();row=bad['transitions'][0]
            if mutation=='leak':row['pcm']['peak']=.01
            elif mutation=='no_ack':row['ack']['acknowledged']=False
            elif mutation=='cursor':row['cursor']['passed']=False
            elif mutation=='identity':row['identity']['passed']=False
            elif mutation=='unsaved':row['pcm']['saved']=False
            elif mutation=='no_resume':bad['transitions'][3]['pcm']['rms']=0
            else:row['pcm']['path']='res://build/vehicle-audio-focus-before.wav'
            with self.subTest(mutation=mutation),self.assertRaises(pack.Refusal):
                pack.inspect_vehicle_audio_lifecycle(bad)

    def test_workflow_echo_only_explicit_workflow_mode(self):
        path=self.root/"job.log";path.write_text("grep -Ei 'ERROR:|SCRIPT ERROR' build/output.log\n")
        pack.scan_logs(path,workflow=True)
        with self.assertRaises(pack.Refusal):pack.scan_logs(path)
        path.write_text(path.read_text()+"E godot : ERROR: a real later failure\n")
        with self.assertRaises(pack.Refusal):pack.scan_logs(path,workflow=True)

    def test_workflow_error_cannot_hide_behind_validator_words(self):
        path=self.root/"job.log"
        for text in ("ERROR: validation failed near grep -Ei 'ERROR:' output.log",
                     "SCRIPT ERROR: re.search('ERROR:', log) failed",
                     "FATAL EXCEPTION: broken native input", "Fatal signal 11 (SIGSEGV)",
                     "ANR in com.orom.stillwaters"):
            path.write_text(text+"\n")
            with self.subTest(text=text),self.assertRaises(pack.Refusal):pack.scan_logs(path,workflow=True)

    def test_workflow_commands_do_not_count_as_gate_success(self):
        path=self.root/"swimming.log"
        for line in ("grep -F OROM_SWIMMING_OK build/swimming.log", '"OROM_SWIMMING_OK"',
                     "OROM_SWIMMING_OK_OLD", "prefix OROM_SWIMMING_OK"):
            path.write_text(line+"\n")
            with self.subTest(line=line),self.assertRaises(pack.Refusal):pack.require_gate_marker(path,"OROM_SWIMMING_OK")
        path.write_text("OROM_SWIMMING_OK checks=35\n")
        self.assertEqual(pack.require_gate_marker(path,"OROM_SWIMMING_OK")["marker"],"OROM_SWIMMING_OK")
        path.write_text("FAIL actual support\nOROM_SWIMMING_OK\n")
        with self.assertRaises(pack.Refusal):pack.require_gate_marker(path,"OROM_SWIMMING_OK")

    def test_exact_workflow_wrapped_and_render_gate_discovery(self):
        text="""          run_fixed_gate res://qa/swimming_test.gd OROM_SWIMMING_OK build/swimming-native.log 120
          run_gate res://qa/phone_audio_test.gd OROM_PHONE_AUDIO_OK build/phone-audio.log
          grep -F 'OROM_SWIMMING_RENDER_OK' build/swimming-render.log
          grep -F "$marker" "$log"
"""
        gates=pack.workflow_gates(text)
        self.assertEqual({(r['log'],r['marker']) for r in gates},{('swimming-native.log','OROM_SWIMMING_OK'),('phone-audio.log','OROM_PHONE_AUDIO_OK'),('swimming-render.log','OROM_SWIMMING_RENDER_OK')})
        with self.assertRaises(pack.Refusal):pack.workflow_gates('echo "OROM_SWIMMING_OK"')

    def test_android_process_attribution_retains_other_process_errors(self):
        path=self.root/"voice-logcat.txt"
        prefix="12-15 09:09:49.730"
        message="[oemcrypto_adapter_dynamic.cpp(1531):OEMCrypto_InitializeAndCheckKeybox] Keybox error: 25. Falling back to L3."
        path.write_text(f"{prefix} 3010 3010 I godot : OROM ready\n{prefix} 425 425 W WVCdm : {message}\n")
        proof=pack.scan_logs(path)
        self.assertEqual(len(proof[0]["classified_external_process_messages"]),1)
        self.assertEqual(proof[0]["classified_external_process_messages"][0]["process_id"],425)
        self.assertEqual(proof[0]["observed_game_process_ids"],[3010])
        for variant in (f"{prefix} 3010 3010 W WVCdm : {message}",f"{prefix} 425 425 F WVCdm : {message}",f"{prefix} 425 425 W godot : {message}",f"{prefix} 425 425 E AndroidRuntime : FATAL EXCEPTION: native",f"{prefix} 425 425 I Other : SCRIPT ERROR: rejected",message):
            path.write_text(f"{prefix} 3010 3010 I godot : OROM ready\n"+variant+"\n")
            with self.subTest(variant=variant),self.assertRaises(pack.Refusal):pack.scan_logs(path)
        path.write_text(f"{prefix} 552 552 I ActivityManager: Start proc 3010:com.orom.stillwaters/u0a93 for top-activity\n{prefix} 3010 3011 E IPCThreadState: ERROR: game plugin failed\n")
        with self.assertRaises(pack.Refusal):pack.scan_logs(path)
        path.write_text(f"{prefix} 425 425 W WVCdm : {message}\n")
        with self.assertRaises(pack.Refusal):pack.scan_logs(path) # No game identity: no attribution exception.

    def test_stale_profile_rejected(self):
        report={"source_commit":"c"*40,"physical_A35":False,"samples":[{"scenario":"coast","sample_frames":60,"frame_p50_ms":12,"frame_p95_ms":18,"mean_fps":60}]}
        with self.assertRaises(pack.Refusal):pack.profile_valid(report,COMMIT,"fixture")

    def paired_profile_fixture(self):
        """Small Git/PNG receipts only; this fixture never runs a game/profile."""
        from PIL import Image, ImageDraw
        repo,unused=self.make_repo()
        (repo/"assets/visual").mkdir(parents=True)
        (repo/"assets/visual/lighting.hdr").write_bytes(b"fixture HDR fingerprint; not rendered\n")
        (repo/"assets/visual/lighting.hdr.import").write_bytes(b"fixture import settings\n")
        pack.git(repo,"add","assets");pack.git(repo,"commit","-m","baseline fixture")
        baseline=pack.git(repo,"rev-parse","HEAD").decode().strip()
        actual=Path(__file__).resolve().parents[1]
        for name in ("qa/profile_route.gd","tools/profile_compare.py","tools/local_render.py"):
            target=repo/name;target.parent.mkdir(exist_ok=True);target.write_bytes((actual/name).read_bytes())
        (repo/"game.py").write_text("current committed fixture\n")
        pack.git(repo,"add",".");pack.git(repo,"commit","-m","current fixture")
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        historical=self.root/"historical";historical.mkdir()
        paired=self.root/"paired";paired.mkdir()
        def fingerprint(path):
            return {"bytes":path.stat().st_size,"sha256":pack.digest(path)}
        def snapshot(sha):
            return {name:{"blob":blob,"bytes":len(data),"sha256":pack.hashlib.sha256(data).hexdigest()}
                    for name,blob in pack.source_tree(repo,sha).items()
                    for data in [pack.git(repo,"cat-file","blob",blob)]}
        assets={str(path.relative_to(repo)):fingerprint(path) for path in (repo/"assets").rglob("*") if path.is_file()}
        sources={"baseline":snapshot(baseline),"current":snapshot(commit)}
        row={"scenario":"coast","sample_frames":60,"elapsed_seconds":2.0,"frame_p50_ms":32.0,"frame_p95_ms":40.0,"mean_fps":30.0,"render_scale":.85,"median_draw_calls":10,"median_primitives":100,"engine_static_mib":20,"reported_video_mib":15}
        report={"physical_A35":False,"engine":"4.6.3-stable (official)","engine_build_hash":pack.PROFILE_ENGINE_BUILD,"platform":"Linux","renderer":"mobile","adapter":"llvmpipe (fixture)","resolution":[1280,720],"quality":"fixture settings","physics_backend_setting":"GodotPhysics3D","physics_backend_observed":{"space_state_class":"GodotPhysicsDirectSpaceState3D","body_state_class":"GodotPhysicsDirectBodyState3D"},"physics_threaded":False,"inspection_scope":{"inspection_mode":True,"excludes":["persistence_autosave","ambient_soundscape","vehicle_audio"],"full_shipping_cpu_audio_benchmark":False},"physics_ticks":60,"samples":[row]}
        original=(repo/"qa/profile_route.gd").read_text()
        prefix,tail=original.split('\tawait sample("coast")',1)
        old_harness=prefix+'\tawait sample("coast")\n'+tail[tail.index('\tvar result:={'):]
        old_path=historical/"profile04-external-harness.gd";old_path.write_text(old_harness)
        image=Image.new("RGB",(1280,720),(20,40,60));ImageDraw.Draw(image).rectangle((640,0,1279,719),fill=(120,150,190))
        old_image=historical/"profile04-engine46-coast.png";image.save(old_image)
        old_report=dict(report,source_commit=baseline,label="historical",renderer="gl_compatibility")
        old_report_path=historical/"profile04-engine46.json";pack.write_json(old_report_path,old_report)
        old_log=historical/"profile04-engine46-run.log";old_log.write_text("OROM_PROFILE_OK historical\n")
        old_proof={"source_commit":baseline,"has_run":True,"source_unchanged_after_capture":True,"engine_unchanged":True,"all_assets_unchanged_after_capture":True,
                   "tracked_source_sha256_before":"a"*64,"tracked_source_sha256_after":"a"*64,"all_assets_sha256_before":"b"*64,"all_assets_sha256_after":"b"*64,
                   "engine_sha256_before":pack.PROFILE_ENGINE_SHA256,"engine_sha256_after":pack.PROFILE_ENGINE_SHA256,
                   "tracked_files":sources["baseline"],"all_asset_files_after":assets,
                   "hdr_before":assets["assets/visual/lighting.hdr"],"hdr_after":assets["assets/visual/lighting.hdr"],
                   "hdr_import_before":assets["assets/visual/lighting.hdr.import"],"hdr_import_after":assets["assets/visual/lighting.hdr.import"],
                   "profile_sha256":pack.digest(old_report_path),"capture_sha256":pack.digest(old_image),"raw_log_sha256":pack.digest(old_log),"external_harness_sha256":pack.digest(old_path)}
        old_proof_path=historical/"profile04-engine46-source-proof.json";pack.write_json(old_proof_path,old_proof)
        generator=pack.source_module(repo,commit,"tools/profile_compare.py")
        for label,source,sha in (("baseline04",old_harness,baseline),("current",original,commit)):
            (paired/(label+"-harness.gd")).write_text(generator.external_harness(source,paired,label,sha))
            (paired/(label+"-runner.py")).write_text("# test fixture; never executed\n")
            measured=dict(report,source_commit=sha,label=label,physics_backend_setting="DEFAULT" if label=="baseline04" else "GodotPhysics3D")
            pack.write_json(paired/(label+".json"),measured)
            observation=generator.validate_physics_evidence(measured,pack.PROFILE_ENGINE_SHA256)
            (paired/(label+".log")).write_text("OROM_LOCAL_ENGINE_BEFORE sha256="+pack.PROFILE_ENGINE_SHA256+"\nVulkan 1.4.305 - Forward Mobile - Using Device #0: Unknown - llvmpipe (fixture)\nOROM_PROFILE_SAMPLE "+json.dumps(row)+"\nOROM_PROFILE_PHYSICS "+json.dumps(observation)+"\nOROM_PROFILE_OK "+label+"\nOROM_LOCAL_ENGINE_AFTER sha256="+pack.PROFILE_ENGINE_SHA256+"\n")
            image.save(paired/(label+"-coast.png"))
        before={"scope":"Unit fixture only; no engine/native measurements", "baseline_commit":baseline,"current_commit":commit,"renderer":"mobile","engine_sha256_before":pack.PROFILE_ENGINE_SHA256,
                "source_profiler_sha256":pack.digest(repo/"qa/profile_route.gd"),"historical_baseline_proof_sha256":pack.digest(old_proof_path),"historical_baseline_harness_sha256":pack.digest(old_path),
                "baseline_harness_sha256":pack.digest(paired/"baseline04-harness.gd"),"current_harness_sha256":pack.digest(paired/"current-harness.gd"),"backend_files_before":{"/fixture/icd.json":"a"*64,"/fixture/lvp.so":"b"*64}}
        for label in ("baseline","current"):
            before[label+"_source_before"]=sources[label]
            before[label+"_assets_before"]=copy.deepcopy(assets)
        pack.write_json(paired/"before.json",before)
        proof=copy.deepcopy(before)
        for key in ("baseline_source","current_source","baseline_assets","current_assets","backend_files"):
            proof[key+"_after"]=copy.deepcopy(before[key+"_before"])
        proof.update(passed=True,engine_sha256_after=pack.PROFILE_ENGINE_SHA256,baseline_profile=pack.read_json(paired/"baseline04.json"),current_profile=pack.read_json(paired/"current.json"))
        proof["physics_backend_evidence"]={"baseline":generator.validate_physics_evidence(proof["baseline_profile"],pack.PROFILE_ENGINE_SHA256),"current":generator.validate_physics_evidence(proof["current_profile"],pack.PROFILE_ENGINE_SHA256),"engine_sha256":pack.PROFILE_ENGINE_SHA256,"basis":"Unit fixture of observed direct-state classes, not a native measurement."}
        proof["outputs"]={path.name:fingerprint(path) for path in paired.iterdir()}
        pack.write_json(paired/"source-proof.json",proof)
        args=types.SimpleNamespace(repo=repo,commit=commit,baseline_dir=historical,local_profile_dir=paired)
        return args,baseline,proof

    def reseal_profile_fixture(self,args,proof,*,before=False,outputs=()):
        if before:
            initial=pack.read_json(args.local_profile_dir/"before.json")
            pack.write_json(args.local_profile_dir/"before.json",{key:proof[key] for key in initial if key in proof})
            outputs=(*outputs,"before.json")
        for name in outputs:
            path=args.local_profile_dir/name
            proof["outputs"][name]={"bytes":path.stat().st_size,"sha256":pack.digest(path)}
        pack.write_json(args.local_profile_dir/"source-proof.json",proof)

    def test_paired_profile_format_is_read_only_and_does_not_reuse_historical_timing(self):
        args,baseline,proof=self.paired_profile_fixture()
        original={str(path):pack.digest(path) for root in (args.local_profile_dir,args.baseline_dir) for path in root.iterdir()}
        (args.repo/"game.py").write_text("dirty workspace is not the selected Git tree\n")
        with patch.object(pack,"BASELINE_COMMIT",baseline):result,files=pack.inspect_local_profiles(args)
        self.assertTrue(result["comparison_available"])
        self.assertEqual(result["format"],"profile_compare.source-proof")
        self.assertEqual(result["baseline_0_4_same_engine_evaluation"]["renderer"],"mobile")
        self.assertEqual(result["historical_0_4_retained_packet"]["renderer"],"gl_compatibility")
        self.assertTrue(result["same_effective_physics"])
        self.assertEqual(result["runtime_context"]["baseline04"]["raw_setting"],"DEFAULT")
        self.assertEqual(result["runtime_context"]["current"]["raw_setting"],"GodotPhysics3D")
        self.assertIn("not complete shipping CPU cost",result["limitations"])
        self.assertEqual(set(result["verified_source_inventories"]["current"]["verified_git_files"]),set(proof["current_source_before"]))
        self.assertTrue(all(pack.evidence_file_allowed(name) for _,name in files))
        self.assertIn("paired-current-0.4/baseline04.json",{name for _,name in files})
        self.assertFalse(any(path.suffix in (".py",".gd") for path,_ in files))
        self.assertEqual(original,{str(path):pack.digest(path) for root in (args.local_profile_dir,args.baseline_dir) for path in root.iterdir()})

    def test_paired_profile_complete_exact_sources_and_unchanged_assets_are_required(self):
        args,baseline,valid=self.paired_profile_fixture()
        variants=[]
        for label in ("baseline","current"):
            for damage in ("missing","sha256","blob","bytes"):
                bad=copy.deepcopy(valid)
                for suffix in ("before","after"):
                    value=bad[label+"_source_"+suffix]
                    if damage=="missing":value.pop("game.py")
                    else:value["game.py"][damage]={"sha256":"f"*64,"blob":"f"*40,"bytes":999}[damage]
                variants.append(bad)
        bad=copy.deepcopy(valid);bad["current_assets_after"]["assets/visual/lighting.hdr"]["sha256"]="f"*64;variants.append(bad)
        bad=copy.deepcopy(valid);bad["current_source_after"]["game.py"]["sha256"]="f"*64;variants.append(bad)
        bad=copy.deepcopy(valid);bad["baseline_assets_before"].pop("assets/visual/lighting.hdr");bad["baseline_assets_after"].pop("assets/visual/lighting.hdr");variants.append(bad)
        with patch.object(pack,"BASELINE_COMMIT",baseline):
            for bad in variants:
                self.reseal_profile_fixture(args,bad,before=True)
                with self.subTest(damage=bad),self.assertRaises(pack.Refusal):pack.inspect_local_profiles(args)

    def test_paired_profile_rejects_engine_backend_commit_and_renderer_mismatch(self):
        args,baseline,valid=self.paired_profile_fixture()
        variants=[]
        bad=copy.deepcopy(valid);bad["engine_sha256_before"]="f"*64;bad["engine_sha256_after"]="f"*64;variants.append(bad)
        bad=copy.deepcopy(valid);bad["backend_files_after"]["/fixture/lvp.so"]="f"*64;variants.append(bad)
        bad=copy.deepcopy(valid);bad["current_commit"]="f"*40;variants.append(bad)
        bad=copy.deepcopy(valid);bad["renderer"]="gl_compatibility";variants.append(bad)
        bad=copy.deepcopy(valid);bad["physics_backend_evidence"]["engine_sha256"]="f"*64;variants.append(bad)
        bad=copy.deepcopy(valid);bad["physics_backend_evidence"]["baseline"]["observed"].pop("body_state_class");variants.append(bad)
        with patch.object(pack,"BASELINE_COMMIT",baseline):
            for bad in variants:
                self.reseal_profile_fixture(args,bad,before=True)
                with self.subTest(damage=bad),self.assertRaises(pack.Refusal):pack.inspect_local_profiles(args)
            self.reseal_profile_fixture(args,copy.deepcopy(valid),before=True)
            bad=copy.deepcopy(valid);bad["current_profile"]["physics_ticks"]=30
            pack.write_json(args.local_profile_dir/"current.json",bad["current_profile"])
            self.reseal_profile_fixture(args,bad,outputs=("current.json",))
            with self.assertRaisesRegex(pack.Refusal,"conditions differ"):pack.inspect_local_profiles(args)

    def test_paired_default_requires_observed_implementation_not_a_label_alias(self):
        args,baseline,valid=self.paired_profile_fixture();variants=[]
        for field in ("engine_build_hash","physics_backend_observed","physics_threaded","inspection_scope"):
            bad=copy.deepcopy(valid);bad["baseline_profile"].pop(field);variants.append(bad)
        for key,value in (("engine_build_hash","f"*40),("physics_backend_setting","unspecified"),("physics_threaded",True)):
            bad=copy.deepcopy(valid);bad["baseline_profile"][key]=value;variants.append(bad)
        for space,body in (("PhysicsDirectSpaceState3D","PhysicsDirectBodyState3D"),("JoltPhysicsDirectSpaceState3D","JoltPhysicsDirectBodyState3D")):
            bad=copy.deepcopy(valid);bad["baseline_profile"]["physics_backend_observed"]={"space_state_class":space,"body_state_class":body};variants.append(bad)
        bad=copy.deepcopy(valid);bad["baseline_profile"]["inspection_scope"]["full_shipping_cpu_audio_benchmark"]=True;variants.append(bad)
        with patch.object(pack,"BASELINE_COMMIT",baseline):
            for bad in variants:
                pack.write_json(args.local_profile_dir/"baseline04.json",bad["baseline_profile"])
                self.reseal_profile_fixture(args,bad,outputs=("baseline04.json",))
                with self.subTest(profile=bad["baseline_profile"]),self.assertRaises(pack.Refusal):pack.inspect_local_profiles(args)

    def test_effective_backend_proof_rejects_even_matching_names_on_another_engine(self):
        valid={"engine":"4.6.3-stable (official)","engine_build_hash":pack.PROFILE_ENGINE_BUILD,"physics_backend_setting":"GodotPhysics3D","physics_backend_observed":{"space_state_class":"GodotPhysicsDirectSpaceState3D","body_state_class":"GodotPhysicsDirectBodyState3D"},"physics_threaded":False,"inspection_scope":{"inspection_mode":True,"excludes":["persistence_autosave","ambient_soundscape","vehicle_audio"],"full_shipping_cpu_audio_benchmark":False}}
        self.assertEqual(pack.inspect_profile_runtime_context(valid,pack.PROFILE_ENGINE_SHA256,"fixture")["effective_implementation"],"GodotPhysics3D")
        with self.assertRaisesRegex(pack.Refusal,"verified engine/build"):pack.inspect_profile_runtime_context(valid,"f"*64,"fixture")

    def test_paired_profile_missing_or_mutated_output_cannot_be_hidden_by_hashes(self):
        args,baseline,valid=self.paired_profile_fixture()
        root=args.local_profile_dir
        original_log=(root/"current.log").read_text()
        variants=(original_log+"ERROR: concrete native failure\n",
                  original_log.replace("OROM_LOCAL_ENGINE_AFTER","REMOVED_ENGINE_AFTER"),
                  original_log.replace("OROM_PROFILE_PHYSICS","REMOVED_PROFILE_PHYSICS"),
                  original_log.replace('"raw_setting": "GodotPhysics3D"','"raw_setting": "DEFAULT"'),
                  original_log.replace("Vulkan 1.4.305 - Forward Mobile","OpenGL API 4.5 - Compatibility"),
                  original_log.replace('"mean_fps": 30.0','"mean_fps": 29.0'))
        with patch.object(pack,"BASELINE_COMMIT",baseline):
            runner=root/"current-runner.py";original_runner=runner.read_text()
            runner.write_text(original_runner+"# changed after capture\n")
            with self.assertRaisesRegex(pack.Refusal,"output bytes changed"):pack.inspect_local_profiles(args)
            runner.write_text(original_runner)
            for changed in variants:
                (root/"current.log").write_text(changed)
                self.reseal_profile_fixture(args,copy.deepcopy(valid),outputs=("current.log",))
                with self.subTest(log=changed),self.assertRaises(pack.Refusal):pack.inspect_local_profiles(args)
            (root/"current.log").write_text(original_log)
            self.reseal_profile_fixture(args,copy.deepcopy(valid),outputs=("current.log",))
            (root/"unlisted.json").write_text("{}")
            with self.assertRaisesRegex(pack.Refusal,"unlisted files"):pack.inspect_local_profiles(args)
            (root/"unlisted.json").unlink()
            from PIL import Image
            Image.new("RGB",(1280,720),(0,0,0)).save(root/"current-coast.png")
            self.reseal_profile_fixture(args,copy.deepcopy(valid),outputs=("current-coast.png",))
            with self.assertRaisesRegex(pack.Refusal,"Blank/invalid"):pack.inspect_local_profiles(args)
            (root/"source-proof.json").unlink()
            with self.assertRaisesRegex(pack.Refusal,"Missing/unsafe JSON"):pack.inspect_local_profiles(args)

    def test_paired_profile_resigned_harness_cannot_change_sampler(self):
        args,baseline,proof=self.paired_profile_fixture()
        path=args.local_profile_dir/"current-harness.gd"
        path.write_text(path.read_text().replace("for frame in 60:","for frame in 1:"))
        proof["current_harness_sha256"]=pack.digest(path)
        self.reseal_profile_fixture(args,proof,before=True,outputs=(path.name,))
        with patch.object(pack,"BASELINE_COMMIT",baseline),self.assertRaisesRegex(pack.Refusal,"changed measurement/scene"):pack.inspect_local_profiles(args)

    def test_legacy_current_profile_still_supported(self):
        repo,commit=self.make_repo();root=self.root/"legacy";root.mkdir()
        report={"source_commit":commit,"physical_A35":False,"samples":[{"scenario":"coast","sample_frames":60,"frame_p50_ms":12,"frame_p95_ms":18,"mean_fps":60}]}
        pack.write_json(root/("profile-"+commit[:7]+".json"),report)
        pack.write_json(root/("profile-source-"+commit[:7]+".json"),{"source_commit":commit,"verified_against_git_tree":True,"unchanged_after_capture":True,"files":{"game.py":pack.digest(repo/"game.py")}})
        (root/("profile-"+commit[:7]+".log")).write_text("OROM_PROFILE_OK legacy\n")
        (root/"profile-coast.png").write_bytes(b"historical filename contract fixture")
        result,files=pack.inspect_local_profiles(types.SimpleNamespace(repo=repo,commit=commit,baseline_dir=None,local_profile_dir=root))
        self.assertEqual(result["current"],report);self.assertFalse(result["comparison_available"])
        self.assertEqual(len(files),4)

    def make_repo(self):
        repo=self.root/"repo";repo.mkdir()
        def command(*args):
            return subprocess.check_output(["git","-C",str(repo),*args],stderr=subprocess.DEVNULL).decode().strip()
        command("init");command("config","user.name","Packager QA");command("config","user.email","fixture@example.invalid")
        (repo/"game.py").write_text("committed\n")
        (repo/"docs").mkdir();(repo/"docs"/"PROOF.md").write_text("committed docs\n")
        command("add","game.py","docs/PROOF.md");command("commit","-m","fixture")
        return repo,command("rev-parse","HEAD")

    def test_source_archive_ignores_dirty_worktree(self):
        repo,commit=self.make_repo();(repo/"game.py").write_text("dirty\n")
        output=self.root/"source.zip";proof=pack.make_source_zip(repo,commit,output)
        with ZipFile(output) as bundle:
            self.assertEqual(bundle.read("orom-game-"+commit[:12]+"/game.py"),b"committed\n")
            self.assertEqual(bundle.comment.decode(),commit)
        self.assertEqual(proof["source_commit"],commit)

    def test_recorded_source_hash_uses_exact_blob_bytes(self):
        repo,commit=self.make_repo();blob=pack.source_tree(repo,commit)["game.py"]
        good={"game.py":{"git_blob":blob,"sha256":pack.digest(repo/"game.py")}}
        (repo/"game.py").write_text("dirty current workspace\n")
        self.assertIn("game.py",pack.verify_source_hashes(repo,commit,good,"fixture")["verified_git_files"])
        good["game.py"]["sha256"]="f"*64
        with self.assertRaises(pack.Refusal):pack.verify_source_hashes(repo,commit,good,"fixture")

    def test_prepared_asset_is_not_misrepresented_as_git_source(self):
        repo,commit=self.make_repo()
        record={"assets/ignored.ogg":"d"*64}
        with self.assertRaises(pack.Refusal):pack.verify_source_hashes(repo,commit,record,"fixture")
        proof=pack.verify_source_hashes(repo,commit,record,"fixture",allow_prepared_assets=True)
        self.assertEqual(proof["verified_git_files"],{})
        self.assertEqual(proof["prepared_asset_hashes_recorded_by_CI"],record)
        with self.assertRaises(pack.Refusal):pack.verify_source_hashes(repo,commit,{"game/missing.gd":"d"*64},"fixture",allow_prepared_assets=True)

    def test_missing_new_gate_report_is_not_ignored(self):
        repo,commit=self.make_repo()
        workflow=repo/".github/workflows";workflow.mkdir(parents=True)
        (workflow/"android.yml").write_text("run_gate res://game.py OROM_PHONE_AUDIO_OK build/phone-audio.log\n")
        subprocess.check_call(["git","-C",str(repo),"add",".github"],stdout=subprocess.DEVNULL)
        subprocess.check_call(["git","-C",str(repo),"commit","-m","gate"],stdout=subprocess.DEVNULL)
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        native=self.root/"native";native.mkdir();product=self.root/"product";product.mkdir()
        (native/"phone-audio.log").write_text("OROM_PHONE_AUDIO_OK\n")
        floor=(("game.py","phone-audio.log","phone-audio.json","OROM_PHONE_AUDIO_OK"),)
        with patch.object(pack,"REQUIRED_GATES",floor):
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)
            (native/"phone-audio.json").write_text(json.dumps({"checks":[{"passed":True}]}))
            self.assertIn("phone-audio.json",pack.inspect_required_gates(repo,commit,native,product)["required_reports"])

    def test_required_gate_removed_from_workflow_fails_closed(self):
        repo,commit=self.make_repo()
        workflow=repo/".github/workflows";workflow.mkdir(parents=True)
        (workflow/"android.yml").write_text("grep -F OROM_OTHER_OK build/other.log\n")
        subprocess.check_call(["git","-C",str(repo),"add",".github"],stdout=subprocess.DEVNULL)
        subprocess.check_call(["git","-C",str(repo),"commit","-m","gate"],stdout=subprocess.DEVNULL)
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        with patch.object(pack,"REQUIRED_GATES",(("game.py","phone-audio.log","phone-audio.json","OROM_PHONE_AUDIO_OK"),)):
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,self.root,self.root)

    def test_npc_sources_require_complete_stable_exact_commit_hashes(self):
        repo,commit=self.make_repo()
        workflow=repo/".github/workflows";workflow.mkdir(parents=True)
        (workflow/"android.yml").write_text("run_fixed_gate res://qa/npc_obstacles_test.gd OROM_NPC_OBSTACLES_OK build/npc-obstacles.log 180\n")
        (repo/"qa").mkdir();(repo/"qa/npc_obstacles_test.gd").write_text('const SOURCES=["game.py","docs/PROOF.md"]\n')
        subprocess.check_call(["git","-C",str(repo),"add",".github","qa"],stdout=subprocess.DEVNULL)
        subprocess.check_call(["git","-C",str(repo),"commit","-m","NPC gate fixture"],stdout=subprocess.DEVNULL)
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        hashes={name:pack.digest(repo/name) for name in ("game.py","docs/PROOF.md")}
        (repo/"game.py").write_text("dirty local code is not the selected commit\n")
        native=self.root/"native";native.mkdir();product=self.root/"product";product.mkdir()
        (native/"npc-obstacles.log").write_text("OROM_NPC_OBSTACLES_OK\n")
        output=native/"npc-obstacles.json"
        valid={"passed":True,"checks":[{"test":"fixture","passed":True}],"source_stable":True,"sources":hashes}
        floor=(("qa/npc_obstacles_test.gd","npc-obstacles.log","npc-obstacles.json","OROM_NPC_OBSTACLES_OK"),)
        with patch.object(pack,"REQUIRED_GATES",floor):
            output.write_text(json.dumps(valid))
            proof=pack.inspect_required_gates(repo,commit,native,product)
            self.assertEqual(proof["required_reports"]["npc-obstacles.json"]["source_proof"]["verified_git_files"],hashes)
            variants=[]
            for field in ("sources","source_stable"):
                bad=copy.deepcopy(valid);bad.pop(field);variants.append(bad)
            bad=copy.deepcopy(valid);bad["source_stable"]=False;variants.append(bad)
            bad=copy.deepcopy(valid);bad["sources"].pop("docs/PROOF.md");variants.append(bad)
            bad=copy.deepcopy(valid);bad["sources"]["game.py"]="f"*64;variants.append(bad)
            for bad in variants:
                output.write_text(json.dumps(bad))
                with self.subTest(report=bad),self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)

    def source_gate_fixture(self,script,report_name,marker):
        repo,unused=self.make_repo()
        path=repo/script;path.parent.mkdir(parents=True,exist_ok=True)
        path.write_text('const SOURCES:=["game.py","docs/PROOF.md"]\n')
        log_name=report_name.replace(".json",".log")
        workflow=repo/".github/workflows/android.yml";workflow.parent.mkdir(parents=True)
        workflow.write_text("run_fixed_gate res://"+script+" "+marker+" build/"+log_name+" 180\n")
        pack.git(repo,"add",".");pack.git(repo,"commit","-m","source inventory fixture")
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        native=self.root/"native";native.mkdir();product=self.root/"product";product.mkdir()
        (native/log_name).write_text(marker+"\n")
        hashes={name:pack.digest(repo/name) for name in ("game.py","docs/PROOF.md")}
        return repo,commit,native,product,hashes,((script,log_name,report_name,marker),)

    def test_coast_native_source_hashes_are_complete_exact_and_unchanged(self):
        repo,commit,native,product,hashes,floor=self.source_gate_fixture("qa/coast_haze_test.gd","coast-haze-native.json","OROM_COAST_HAZE_OK")
        path=native/"coast-haze-native.json"
        valid={"passed":True,"checks":[{"test":"fixture","passed":True}],"source_hashes":hashes,"source_unchanged":True}
        with patch.object(pack,"REQUIRED_GATES",floor):
            pack.write_json(path,valid)
            self.assertEqual(pack.inspect_required_gates(repo,commit,native,product)["required_reports"][path.name]["source_proof"]["verified_git_files"],hashes)
            variants=[]
            for field in ("source_hashes","source_unchanged"):
                row=copy.deepcopy(valid);row.pop(field);variants.append(row)
            row=copy.deepcopy(valid);row["source_unchanged"]=False;variants.append(row)
            row=copy.deepcopy(valid);row["source_hashes"].pop("game.py");variants.append(row)
            row=copy.deepcopy(valid);row["source_hashes"]["game.py"]="f"*64;variants.append(row)
            for row in variants:
                pack.write_json(path,row)
                with self.subTest(report=row),self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)

    def test_coast_haze_string_file_refs_require_all_matched_images(self):
        from PIL import Image
        repo,commit,native,product,hashes,floor=self.source_gate_fixture("qa/coast_haze_capture.gd","coast-haze-render.json","OROM_COAST_HAZE_RENDER_OK")
        labels=[name+"-"+side for name in ("far-day","coast-day","rain","fog","night") for side in ("before","after")]
        files=["res://build/coast-haze-"+name+".png" for name in labels]
        for name in files:Image.new("RGB",(1280,720),(40,60,80)).save(native/Path(name).name)
        report={"passed":True,"checks":[{"test":"fixture","passed":True}],"source_hashes":hashes,"renderer":"mobile","samples":[{"label":name} for name in labels],"files":files}
        path=native/"coast-haze-render.json";pack.write_json(path,report)
        with patch.object(pack,"REQUIRED_GATES",floor):
            proof=pack.inspect_required_gates(repo,commit,native,product)["required_reports"][path.name]
            self.assertEqual(len(proof["media"]),10)
            report["files"]=files[:-1];pack.write_json(path,report)
            with self.assertRaisesRegex(pack.Refusal,"file inventory"):pack.inspect_required_gates(repo,commit,native,product)
            report["files"]=files;pack.write_json(path,report)
            (native/Path(files[-1]).name).unlink()
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)

    def test_coast_equivalence_requires_its_declared_unchanged_sources(self):
        repo,commit,native,product,hashes,floor=self.source_gate_fixture("qa/coast_boundary_equivalence_test.gd","coast-boundary-equivalence.json","OROM_COAST_BOUNDARY_EQUIVALENCE_OK")
        path=native/"coast-boundary-equivalence.json"
        valid={"passed":True,"checks":[{"test":"native array fixture","passed":True}],"source_hashes":hashes,"source_unchanged":True}
        with patch.object(pack,"REQUIRED_GATES",floor):
            pack.write_json(path,valid)
            proof=pack.inspect_required_gates(repo,commit,native,product)
            self.assertEqual(proof["required_reports"][path.name]["source_proof"]["verified_git_files"],hashes)
            for field in ("source_unchanged","source_hashes"):
                bad=copy.deepcopy(valid);bad.pop(field);pack.write_json(path,bad)
                with self.subTest(missing=field),self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)

    def worker_profile_fixture(self):
        samples=[]
        orders=(("baseline","unoptimized","optimized"),("optimized","baseline","unoptimized"),("unoptimized","optimized","baseline"),("baseline","optimized","unoptimized"))
        for index,names in enumerate(orders):
            for name in names:
                samples.append({"variant":name,"round":index,"worker_ms":100.+len(samples),"worker_main":False,"main_stage_ms":[.5+index,.02,.04],"vertices":100,"triangles":150,"array_bytes":2400,"horizon_nodes":1})
        report={"passed":True,"checks":[{"test":"worker fixture","passed":True}],"engine_sha256":pack.PROFILE_ENGINE_SHA256,"engine_unchanged":True,"display":"headless","timing_threshold_applied":False,"errors":[],"samples":samples}
        for name in ("baseline","unoptimized","optimized"):
            rows=[row for row in samples if row["variant"]==name and row["round"]>0]
            worker=sorted(row["worker_ms"] for row in rows);stages=sorted(row["main_stage_ms"][0] for row in rows)
            report[name]={"samples":3,"worker_median_ms":worker[1],"worker_min_ms":worker[0],"worker_max_ms":worker[-1],"mesh_finalize_median_ms":stages[1],"mesh_finalize_max_ms":stages[-1]}
        return report

    def test_worker_profile_is_source_bound_actual_cpu_work_without_timing_threshold(self):
        repo,commit,native,product,hashes,floor=self.source_gate_fixture("qa/coast_boundary_profile.gd","coast-boundary-worker-profile.json","OROM_COAST_BOUNDARY_PROFILE_OK")
        valid=self.worker_profile_fixture();valid.update(source_hashes=hashes,source_unchanged=True)
        path=native/"coast-boundary-worker-profile.json"
        with patch.object(pack,"REQUIRED_GATES",floor):
            pack.write_json(path,valid)
            proof=pack.inspect_required_gates(repo,commit,native,product)["required_reports"][path.name]
            self.assertEqual(proof["worker_profile"]["jobs"],12)
            self.assertEqual(proof["source_proof"]["verified_git_files"],hashes)
            bad=copy.deepcopy(valid);bad["source_hashes"].pop("game.py");pack.write_json(path,bad)
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)

    def test_worker_profile_rejects_wrong_engine_missing_jobs_and_forged_summary(self):
        valid=self.worker_profile_fixture();variants=[]
        for key,value in (("engine_sha256","0"*64),("engine_unchanged",False),("timing_threshold_applied",True),("display","X11"),("errors",["native failure"])):
            bad=copy.deepcopy(valid);bad[key]=value;variants.append(bad)
        bad=copy.deepcopy(valid);bad["samples"].pop();variants.append(bad)
        bad=copy.deepcopy(valid);bad["samples"][0]["worker_main"]=True;variants.append(bad)
        bad=copy.deepcopy(valid);bad["samples"][0]["main_stage_ms"]=[.2];variants.append(bad)
        bad=copy.deepcopy(valid);bad["optimized"]["worker_median_ms"]=1.;variants.append(bad)
        for bad in variants:
            with self.subTest(report=bad),self.assertRaises(pack.Refusal):pack.inspect_boundary_worker_profile(bad)

    def startup_fixture(self,rendered):
        created={"event":"main_ready_before_first_draw","physics_events":0,"draw_events":0,"first_person_intent":False,"first_person_arms":False,"arms_visible":False,"body_shadow_modes":[1,1],"camera_is_current":True,"camera_distance":3.5}
        first=dict(created,event="first_completed_frame",physics_events=1,draw_events=1 if rendered else 0)
        return {"passed":True,"checks":[{"test":"first-frame fixture","passed":True}],"phase":"after","rendered":rendered,"renderer":"mobile","first_frame_defect_observed":False,"observations":[created,first],"views":[{"path":"res://build/player-startup-after-"+name+".png","saved":True} for name in ("first-frame","settled","first-person","returned")] if rendered else []}

    def test_startup_gate_checks_actual_first_frame_full_source_inventory_and_images(self):
        from PIL import Image
        repo,commit,native,product,hashes,floor=self.source_gate_fixture("qa/player_startup_test.gd","player-startup-render.json","OROM_PLAYER_STARTUP_OK")
        report=self.startup_fixture(True);report.update(source_before=hashes,source_after=hashes)
        for row in report["views"]:Image.new("RGB",(1280,720),(40,60,80)).save(native/Path(row["path"]).name)
        path=native/"player-startup-render.json";pack.write_json(path,report)
        with patch.object(pack,"REQUIRED_GATES",floor):
            proof=pack.inspect_required_gates(repo,commit,native,product)["required_reports"][path.name]
            self.assertEqual(len(proof["media"]),4)
            self.assertEqual(proof["source_proof"]["verified_git_files"],hashes)
            bad=copy.deepcopy(report);bad["source_before"].pop("game.py");bad["source_after"]=bad["source_before"];pack.write_json(path,bad)
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)
            pack.write_json(path,report);(native/"player-startup-after-first-frame.png").unlink()
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)

    def test_startup_before_or_warmed_observation_cannot_claim_first_frame_fix(self):
        self.assertFalse(pack.inspect_player_startup(self.startup_fixture(False),False)["rendered"])
        valid=self.startup_fixture(True);variants=[]
        for key,value in (("phase","before"),("first_frame_defect_observed",True),("rendered",False)):
            bad=copy.deepcopy(valid);bad[key]=value;variants.append(bad)
        for key,value in (("arms_visible",True),("body_shadow_modes",[3,3]),("draw_events",2),("camera_distance",0.0)):
            bad=copy.deepcopy(valid);bad["observations"][1][key]=value;variants.append(bad)
        for bad in variants:
            with self.subTest(report=bad),self.assertRaises(pack.Refusal):pack.inspect_player_startup(bad,True)

    def test_npc_observer_movie_stays_distinct_and_requires_source_cadence_and_stills(self):
        from PIL import Image
        video=self.root/"OROM-NPC-obstacles.mp4";video.write_bytes(b"unit fixture; media decoding mocked")
        media={"source_commit":COMMIT,"input":{"file":"build/npc-obstacles.avi"},"output":{"file":"build/OROM-NPC-obstacles.mp4"},"video":{"encoded_fps":20},"audio_source":"Original Godot MovieMaker master mix retained, no external soundtrack"}
        path=self.root/"npc-obstacles-media.json";pack.write_json(path,media)
        capture={"renderer":"mobile","encoded_fps":20,"frames_observed":352,"arrival_frame":332,"closing_frames":20,"samples":[{"frame":40,"seconds":2.0},{"frame":329,"seconds":16.45}]}
        for name in ("start","waiting","detour","arrived"):Image.new("RGB",(1280,720),(40,60,80)).save(self.root/("npc-obstacles-"+name+".png"))
        decoded={"dimensions":[1280,720],"duration_seconds":18.0,"video_frames":360}
        with patch.object(pack,"inspect_movie",return_value=decoded) as check:
            proof=pack.inspect_npc_movie(self.root,capture,COMMIT)
            self.assertEqual(proof["additional_movie_frames"],8)
            check.assert_called_once_with(video,media,minimum_rms=.00001)
            bad=copy.deepcopy(media);bad["source_commit"]="f"*40;pack.write_json(path,bad)
            with self.assertRaisesRegex(pack.Refusal,"another source"):pack.inspect_npc_movie(self.root,capture,COMMIT)
            pack.write_json(path,media)
            bad=copy.deepcopy(capture);bad["samples"][1]["seconds"]=19.0
            with self.assertRaisesRegex(pack.Refusal,"sequence"):pack.inspect_npc_movie(self.root,bad,COMMIT)
            bad=copy.deepcopy(capture);bad["encoded_fps"]=30
            with self.assertRaisesRegex(pack.Refusal,"cadence"):pack.inspect_npc_movie(self.root,bad,COMMIT)
            bad=copy.deepcopy(capture);bad["closing_frames"]=19
            with self.assertRaisesRegex(pack.Refusal,"phase boundary"):pack.inspect_npc_movie(self.root,bad,COMMIT)
            for tail in (7,9):
                count=capture["frames_observed"]+tail
                check.return_value=dict(decoded,video_frames=count,duration_seconds=count/20)
                with self.subTest(tail=tail),self.assertRaisesRegex(pack.Refusal,"encoded frames"):pack.inspect_npc_movie(self.root,capture,COMMIT)
            check.return_value=decoded
            (self.root/"npc-obstacles-arrived.png").unlink()
            with self.assertRaises(pack.Refusal):pack.inspect_npc_movie(self.root,capture,COMMIT)

    def test_npc_observer_gate_reads_product_artifact_and_native_source_inventory(self):
        repo,commit,native,product,hashes,unused=self.source_gate_fixture("qa/npc_obstacles_test.gd","npc-obstacles-capture.json","OROM_NPC_OBSTACLES_CAPTURE_OK")
        (repo/"qa/npc_obstacles_capture.gd").write_text('const Proof=preload("res://qa/npc_obstacles_test.gd")\n')
        (repo/".github/workflows/android.yml").write_text("render --script res://qa/npc_obstacles_capture.gd\ngrep -F OROM_NPC_OBSTACLES_CAPTURE_OK build/npc-obstacles-capture.log\n")
        pack.git(repo,"add",".");pack.git(repo,"commit","-m","observer artifact fixture")
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        (native/"npc-obstacles-capture.log").rename(product/"npc-obstacles-capture.log")
        report={"passed":True,"checks":[{"test":"fixture","passed":True}],"sources":hashes,"source_stable":True}
        path=product/"npc-obstacles-capture.json";pack.write_json(path,report)
        floor=(("qa/npc_obstacles_capture.gd","npc-obstacles-capture.log",path.name,"OROM_NPC_OBSTACLES_CAPTURE_OK"),)
        with patch.object(pack,"REQUIRED_GATES",floor),patch.object(pack,"inspect_npc_movie",return_value={"fixture":True}) as movie:
            proof=pack.inspect_required_gates(repo,commit,native,product)
            movie.assert_called_once_with(product,report,commit)
            self.assertEqual(proof["required_reports"][path.name]["source_proof"]["verified_git_files"],hashes)
            path.rename(native/path.name)
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)

    def test_mixer_file_bytes_and_reported_energy_are_checked(self):
        import wave
        import struct
        path=self.root/"phone-audio-full.wav"
        with wave.open(str(path),"wb") as wav:
            wav.setnchannels(1);wav.setsampwidth(2);wav.setframerate(44100)
            wav.writeframes(struct.pack("<100h",*([8192]*100)))
        row={"path":"res://build/phone-audio-full.wav","sha256":pack.digest(path),"rms":.25,"peak":.25,"samples":100}
        proof=pack.inspect_report_media(self.root,{"detail":row},"fixture")
        self.assertEqual(proof[path.name]["decoded_rms"],.25)
        row["rms"]=0
        with self.assertRaises(pack.Refusal):pack.inspect_report_media(self.root,{"detail":row},"fixture")
        row["rms"]=.25;row["sha256"]="0"*64
        with self.assertRaises(pack.Refusal):pack.inspect_report_media(self.root,{"detail":row},"fixture")

    def test_read_only_inspector_rejects_output_equal_form(self):
        args=["--ci",str(self.root),"--repo",str(self.root),"--commit",COMMIT,"--run",str(RUN),"--apksig-jar",str(self.root/"apksig.jar"),"--expected-certificate-sha256","b"*64,"--output="+str(self.root/"must-not-exist")]
        with patch.object(pack,"inspect") as inspect, contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(pack.main(args,inspect_only=True),2)
            inspect.assert_not_called()
        self.assertFalse((self.root/"must-not-exist").exists())

    def test_visual_review_is_separate_and_exact_file_bound(self):
        self.assertEqual(pack.inspect_visual_receipt(self.root,COMMIT,RUN)["status"],"pending")
        image=self.root/"orom-build-evidence"/"grip-after.png";image.parent.mkdir();image.write_bytes(b"fixture-image-bytes")
        row={"source_sha":COMMIT,"artifact_relative_path":"orom-build-evidence/grip-after.png","file_sha256":pack.digest(image),"reviewer":"test-only fixture","observed_notes":"fixture only","accepted_scope":"hash binding test","limitations":"not a product image or real visual review"}
        receipt=self.root/"visual-inspection.json";receipt.write_text(json.dumps({"source_commit":COMMIT,"run_id":RUN,"reviews":[row]}))
        self.assertEqual(pack.inspect_visual_receipt(self.root,COMMIT,RUN)["status"],"recorded")
        image.write_bytes(b"changed fixture")
        with self.assertRaises(pack.Refusal):pack.inspect_visual_receipt(self.root,COMMIT,RUN)
        row["file_sha256"]=pack.digest(image);row["source_sha"]="e"*40
        receipt.write_text(json.dumps({"source_commit":COMMIT,"run_id":RUN,"reviews":[row]}))
        with self.assertRaises(pack.Refusal):pack.inspect_visual_receipt(self.root,COMMIT,RUN)

    def voice_fixture(self):
        row={"microphone_active":True,"microphone_player_playing":True,"microphone_capture_available":True,"microphone_permission_granted":True,"microphone_capture_pushed_frames":6400,"lan_call_state":"active","audio_driver":"OpenSL ES"}
        return {"checks":[{"passed":True}],"runtime_log_captured":True,"runtime_errors":[],"offline_restored":True,"synthetic_voice_injected":False,"capture_status":"verified_virtual_native_input","native_capture_verified":True,"native_calls_verified":2,"native_capture_restart_verified":True,"permission_dialog_tapped":True,"physical_microphone_tested":False,"acoustic_quality_tested":False,"callee":{"invalid_packets":0,"synthetic_audio_sent":False,"received_packets":20,"received_bytes":8800,"calls":[{"index":i+1,"active":True,"ended":True,"received_packets":10,"received_bytes":4400,"packets_at_start":i*10,"packets_at_end":(i+1)*10} for i in range(2)]},"timeline":[dict(row,event="first-native"),dict(row,event="second-native")]}

    def test_second_native_call_cannot_reuse_old_packets_or_missing_buffers(self):
        voice=self.voice_fixture();self.assertEqual(pack.inspect_voice(voice)["native_calls"],2)
        broken=copy.deepcopy(voice);broken["callee"]["calls"][1]["packets_at_start"]=0
        with self.assertRaises(pack.Refusal):pack.inspect_voice(broken)
        broken=copy.deepcopy(voice);broken["callee"]["received_packets"]=10;broken["callee"]["received_bytes"]=4400
        with self.assertRaises(pack.Refusal):pack.inspect_voice(broken)
        broken=copy.deepcopy(voice);broken["timeline"][1]["microphone_capture_pushed_frames"]=0
        with self.assertRaises(pack.Refusal):pack.inspect_voice(broken)

    def test_old_movie_without_continuous_motion_is_rejected(self):
        with self.assertRaises(pack.Refusal):pack.inspect_movie_motion({"checks":[{"passed":True}],"motion_samples":[]},self.root)

    def test_continuous_movie_stills_and_real_motion_observations_required(self):
        from PIL import Image
        phases=["jump","wading","stroke","treading","first-person-water","return","landed"]
        report={"motion_samples":[{"phase":phase,"grounded":phase not in ("jump","stroke"),"swimming":phase=="stroke","first_person":phase=="first-person-water","water_y":0,"camera_y":.3} for phase in phases],"contact_events":[{"surface":"sand"},{"surface":"water"},{"surface":"water"}]}
        for name in ("jump-airborne","jump-landed","wading","swimming","treading","water-first-person","water-return","shore-return"):
            Image.new("RGB",(8,8),(30,40,50)).save(self.root/("gameplay-"+name+".png"))
        self.assertEqual(len(pack.inspect_movie_motion(report,self.root)["stills"]),8)
        (self.root/"gameplay-water-first-person.png").unlink()
        with self.assertRaises(pack.Refusal):pack.inspect_movie_motion(report,self.root)

    def test_evidence_filter_excludes_git_code_docs_archives(self):
        for name in ("game/player.gd","source.zip","docs/README.md","README.txt","LICENSE.txt","tools/test.py","workflow.yaml","archive.tar.gz","project.godot"):
            with self.subTest(name=name):self.assertFalse(pack.evidence_file_allowed(name))
        for name in ("profile.json","runtime.log","signature.txt","SOURCE_COMMIT","phone.jpg","phone.avi","gameplay.mp4","permission.xml"):
            with self.subTest(name=name):self.assertTrue(pack.evidence_file_allowed(name))

    def test_source_links_do_not_embed_repository_documents(self):
        repo,commit=self.make_repo();proof=pack.source_links(repo,commit,"tree-fixture")
        row=proof["files"]["docs/PROOF.md"]
        self.assertEqual(set(row),{"git_blob","url"})
        self.assertIn("/blob/"+commit+"/docs/PROOF.md",row["url"])
        self.assertNotIn("committed docs",json.dumps(proof))

    def test_phone_memory_round_requires_controls_retired_watchdog_and_exact_sources(self):
        repo, commit, native, product, hashes, floor = self.source_gate_fixture(
            "qa/phone_memory_lifecycle_test.gd", "phone-memory-lifecycle.json", "OROM_PHONE_MEMORY_LIFECYCLE_OK")
        checks = [{"passed": True, "test": str(i)} for i in range(33)]
        valid = {"passed": True, "checks": checks, "source_hashes": hashes,
                 "fixture_watchdog_retired": True, "source_unchanged": True}
        path = native / "phone-memory-lifecycle.json"
        with patch.object(pack, "REQUIRED_GATES", floor):
            path.write_text(json.dumps(valid))
            pack.inspect_required_gates(repo, commit, native, product)
            for change in ({"fixture_watchdog_retired": False}, {"source_hashes": {}},
                           {"source_unchanged": False}, {"checks": checks[:-1]},
                           {"checks": checks[:-1] + [{"passed": False}]}):
                path.write_text(json.dumps({**valid, **change}))
                with self.subTest(change=change), self.assertRaises(pack.Refusal):
                    pack.inspect_required_gates(repo, commit, native, product)

    def test_phone_idle_requires_complete_unchanged_source_inventory(self):
        repo,commit,native,product,hashes,floor = self.source_gate_fixture(
            "qa/phone_idle_test.gd", "phone-idle.json", "OROM_PHONE_IDLE_OK")
        valid={"passed":True,"checks":[{"passed":True}],"source_hashes":hashes,"source_unchanged":True}
        path=native/"phone-idle.json"
        with patch.object(pack,"REQUIRED_GATES",floor):
            path.write_text(json.dumps(valid));pack.inspect_required_gates(repo,commit,native,product)
            for mutation in ("changed", "missing", "wrong"):
                bad=copy.deepcopy(valid)
                if mutation=="changed":bad["source_unchanged"]=False
                elif mutation=="missing":bad["source_hashes"].pop("game.py")
                else:bad["source_hashes"]["game.py"]="f"*64
                path.write_text(json.dumps(bad))
                with self.subTest(mutation=mutation),self.assertRaises(pack.Refusal):
                    pack.inspect_required_gates(repo,commit,native,product)

    def test_declared_skin_inventory_cannot_omit_an_original_asset(self):
        repo,_=self.make_repo()
        (repo/"skin.gd").write_text('const ASSETS := ["assets/a.glb","assets/b.png"]\n')
        pack.git(repo,"add","skin.gd");pack.git(repo,"commit","-m","skin inventory fixture")
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        hashes={"assets/a.glb":"a"*64,"assets/b.png":"b"*64}
        pack.verify_declared_gate_sources(repo,commit,"skin.gd",hashes,"skin",constant="ASSETS",allow_prepared_assets=True)
        for bad in ({"assets/a.glb":"a"*64},{**hashes,"assets/unrelated.glb":"c"*64}):
            with self.assertRaises(pack.Refusal):
                pack.verify_declared_gate_sources(repo,commit,"skin.gd",bad,"skin",constant="ASSETS",allow_prepared_assets=True)

    def test_render_work_rejects_reordered_missing_or_invented_timings(self):
        rows=[]
        for stage,kind in (("coast-day","water"),("orchard-profile","orchard")):
            for index in range(4):
                rows.append({"stage":stage,"kind":kind,"pass_index":index,"candidate":index in (1,2),
                    "simulation_frozen":True,"inspection":True,"sample_frames":60,"render_scale":.85,
                    "raw_frame_intervals_ms":[40.0]*60,"raw_draw_calls":[30]*60,"raw_primitives":[100]*60,
                    "elapsed_seconds":2.4,"mean_fps":25.0,"frame_p50_ms":40.0,"frame_p95_ms":40.0,
                    "median_draw_calls":30,"median_primitives":100,
                    "stream":{"backdrop_ready":True,"worker_active":False,"finalizing":False,"queued_cells":0,"queued_unloads":0}})
        valid={"measurements":rows,"loading":[{"stage":"coast","wall_ms":100},{"stage":"orchard","wall_ms":200}]}
        self.assertEqual(pack.inspect_render_work_measurements(valid)["passes"],8)
        variants=[]
        bad=copy.deepcopy(valid);bad["measurements"]=rows[1:];variants.append(bad)
        bad=copy.deepcopy(valid);bad["measurements"][0]["mean_fps"]=120;variants.append(bad)
        bad=copy.deepcopy(valid);bad["measurements"][0]["raw_frame_intervals_ms"][5]=850;variants.append(bad)
        bad=copy.deepcopy(valid);bad["measurements"][0]["stream"]["worker_active"]=True;variants.append(bad)
        bad=copy.deepcopy(valid);bad["measurements"][0]["inspection"]=False;variants.append(bad)
        bad=copy.deepcopy(valid);bad["loading"]=[];variants.append(bad)
        for bad in variants:
            with self.assertRaises(pack.Refusal):pack.inspect_render_work_measurements(bad)

    def test_verified_copy_refuses_changed_source(self):
        source=self.root/"input.json";source.write_text("original")
        proof={"bytes":source.stat().st_size,"sha256":pack.digest(source)}
        source.write_text("modified")
        with self.assertRaises(pack.Refusal):pack.copy_verified(source,self.root/"copy.json",proof)

    def test_render_readiness_requires_observed_stability_and_matching_saved_pixels(self):
        from PIL import Image
        # Small explicit admission fixture. It is not a screenshot or a claim
        # about a real engine run; real captures must pass the separate gate.
        def side(name, channel):
            image=Image.new("RGBA",(2,2),(channel,20,30,255));image.save(self.root/name)
            sha=hashlib.sha256(image.tobytes()).hexdigest()
            frames=[{"actual_draw":i,"sha256_pixels":sha,"elapsed_wall_ms":i*10,
                     "unchanged_from_previous":i>1,"stable_streak":i-1} for i in range(1,25)]
            return {"path":"res://build/"+name,"image_channels":4,"image_format":"RGBA8",
                    "image_size":[2,2],"pixel_sha256":sha,"settling":{
                        "ready":True,"minimum_draws":24,"required_stable_observations":12,
                        "maximum_draws":60,"maximum_wall_ms":90000,"actual_draws":24,
                        "stable_consecutive_observations":23,"elapsed_wall_ms":241,"observations":frames}}
        valid={"image_pairs":[{"stage":"water-near-day","before":side("before.png",10),
                               "after":side("after.png",11),"difference":{"maximum_channel_delta":1}}]}
        self.assertEqual(pack.inspect_render_settling(self.root,valid)["observed_frames"],48)
        variants=[]
        bad=copy.deepcopy(valid);bad["image_pairs"][0]["after"]["settling"]["ready"]=False;variants.append(bad)
        bad=copy.deepcopy(valid);bad["image_pairs"][0]["after"]["settling"]["observations"][20]["sha256_pixels"]="f"*64;variants.append(bad)
        bad=copy.deepcopy(valid);bad["image_pairs"][0]["after"]["settling"]["observations"][-1]["elapsed_wall_ms"]=90001;variants.append(bad)
        bad=copy.deepcopy(valid);bad["image_pairs"][0]["after"]["settling"]["observations"].pop();variants.append(bad)
        bad=copy.deepcopy(valid);bad["image_pairs"][0]["difference"]["maximum_channel_delta"]=0;variants.append(bad)
        for bad in variants:
            with self.assertRaises(pack.Refusal):pack.inspect_render_settling(self.root,bad)
        Image.new("RGBA",(2,2),(12,20,30,255)).save(self.root/"after.png")
        with self.assertRaises(pack.Refusal):pack.inspect_render_settling(self.root,valid)
        valid["image_pairs"][0]["after"]=side("after.png",12)
        valid["image_pairs"][0]["difference"]["maximum_channel_delta"]=2
        with self.assertRaises(pack.Refusal):pack.inspect_render_settling(self.root,valid)

    def test_owner_benchmark_recomputes_real_intervals_and_keeps_menu_time_separate(self):
        # Explicit admission fixture with hand-calculated statistics, not a
        # runtime performance measurement or generated game evidence.
        base={"available":True,"quantile_method":"nearest_rank","initial_cap_frame_budget_ms":1000/30,
              "slow_frames_over_250_ms":0}
        gameplay=dict(base,sample_count=4,duration_seconds=.33,average_fps=4000/330,
                      frame_p50_ms=20,frame_p95_ms=200,frame_p99_ms=200,p99_equivalent_fps=5,
                      maximum_frame_ms=200,slow_frames_over_50_ms=2,slow_frames_over_100_ms=1,
                      frames_over_1_5x_initial_cap_budget=2)
        menus=dict(base,sample_count=1,duration_seconds=.05,average_fps=20,
                   frame_p50_ms=50,frame_p95_ms=50,frame_p99_ms=50,p99_equivalent_fps=20,
                   maximum_frame_ms=50,slow_frames_over_50_ms=0,slow_frames_over_100_ms=0,
                   frames_over_1_5x_initial_cap_budget=0)
        valid={"raw_frame_intervals_ms":[10,50,20,100,200],"raw_settings_menu_flags":[0,1,0,0,0],
               "initial_state":{"settings":{"effective_frame_cap":30}},"gameplay":gameplay,"menus":menus}
        self.assertEqual(pack.inspect_benchmark_metrics(valid)["gameplay"]["sample_count"],4)
        godot_numbers=copy.deepcopy(valid)
        godot_numbers["raw_settings_menu_flags"]=[0.0,1.0,0.0,0.0,0.0]
        godot_numbers["initial_state"]["settings"]["effective_frame_cap"]=30.0
        self.assertEqual(pack.inspect_benchmark_metrics(godot_numbers)["gameplay"]["sample_count"],4)
        variants=[]
        wrong=copy.deepcopy(valid);wrong["gameplay"]["average_fps"]=30;variants.append(wrong)
        wrong=copy.deepcopy(valid);wrong["raw_settings_menu_flags"][1]=0;variants.append(wrong)
        wrong=copy.deepcopy(valid);wrong["raw_frame_intervals_ms"][-1]=float("nan");variants.append(wrong)
        wrong=copy.deepcopy(valid);wrong["gameplay"]["frame_p99_ms"]=20;variants.append(wrong)
        wrong=copy.deepcopy(valid);wrong["gameplay"]["slow_frames_over_100_ms"]=0;variants.append(wrong)
        wrong=copy.deepcopy(valid);wrong["raw_settings_menu_flags"][1]=True;variants.append(wrong)
        wrong=copy.deepcopy(valid);wrong["raw_settings_menu_flags"][1]=.5;variants.append(wrong)
        wrong=copy.deepcopy(valid);wrong["initial_state"]["settings"]["effective_frame_cap"]=30.5;variants.append(wrong)
        for wrong in variants:
            with self.assertRaises(pack.Refusal):pack.inspect_benchmark_metrics(wrong)

        shipping={"inspection":False,"audio_enabled":True,"autosave_enabled":True,
                  "beach_ai_processing":True,"autosave_error":"","autosave_remote_write_blocked":False}
        owner=copy.deepcopy(godot_numbers)
        owner.update(kind="owner_operated_shipping_playtest",timing_source="monotonic_rendering_server_frame_post_draw",
                     presentation_frame_timing={"available":False},scenario_source="owner_selected_label_not_automatic_activity_verification",
                     build={"source_commit":COMMIT,"embedded_build_info":True},
                     device={"engine":"4.6.3-stable (official)","engine_build":pack.PROFILE_ENGINE_BUILD,
                             "renderer":"mobile","display_server":"X11","physical_device_independently_verified":False},
                     thermal={"available":False},battery={"available":False},requested_gameplay_seconds=30.0,
                     wall_duration_seconds=.38,end_reason="owner_stopped",completed_requested_duration=False)
        owner["initial_state"]["shipping"]=shipping;owner["initial_state"]["settings"]["time_scale"]=1.0
        owner["final_state"]=copy.deepcopy(owner["initial_state"])
        owner["observations"]=[{"state":copy.deepcopy(owner["initial_state"])}]
        self.assertEqual(pack.inspect_owner_benchmark(owner,COMMIT)["gameplay"]["sample_count"],4)
        for duration in (True,30.5,float("nan"),301.0):
            owner["requested_gameplay_seconds"]=duration
            with self.assertRaises(pack.Refusal):pack.inspect_owner_benchmark(owner,COMMIT)

    def test_cold_settings_wrapper_requires_actual_three_phase_logs_and_source(self):
        repo,commit,native,product,hashes,floor=self.source_gate_fixture(
            "qa/performance_settings_test.gd","performance-settings.json","OROM_PERFORMANCE_SETTINGS_OK")
        wrapper=repo/"tools/test_performance_settings.py";wrapper.parent.mkdir()
        wrapper.write_text("command = ['godot', '--script', 'res://qa/performance_settings_test.gd']\n")
        workflow=repo/".github/workflows/android.yml"
        workflow.write_text("timeout 150 python tools/test_performance_settings.py --godot godot\n"
                            "grep -F OROM_PERFORMANCE_SETTINGS_OK build/performance-settings.log\n")
        pack.git(repo,"add",".");pack.git(repo,"commit","-m","ordinary wrapper admission fixture")
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        rows=[]
        for phase in ("write","read","off"):
            row={"passed":True,"phase":phase,"checks":[{"passed":True}],"source_unchanged":True,
                 "source_hashes":hashes,"saved_settings":{"show_fps":phase=="write","fps":2 if phase=="write" else 0,"diagnostics":False}}
            pack.write_json(native/("performance-settings-"+phase+".json"),row)
            log=native/("performance-settings-"+phase+".log");log.write_text("OROM_PERFORMANCE_SETTINGS_PHASE_OK\n")
            rows.append(dict(row,exit_code=0,clean_log=True,raw_log_sha256=pack.digest(log)))
        report={"passed":True,"native_processes":3,"engine_sha256":pack.PROFILE_ENGINE_SHA256,
                "engine_unchanged":True,"source_unchanged":True,"source_hashes":hashes,"phases":rows}
        path=native/"performance-settings.json";pack.write_json(path,report)
        with patch.object(pack,"REQUIRED_GATES",floor):
            actual=pack.inspect_required_gates(repo,commit,native,product)
            self.assertEqual(actual["required_reports"][path.name]["processes"],3)
            report["phases"]=rows[:-1];pack.write_json(path,report)
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)
            report["phases"]=rows;pack.write_json(path,report)
            (native/"performance-settings-read.log").write_text("OROM_PERFORMANCE_SETTINGS_PHASE_OK\nchanged\n")
            with self.assertRaises(pack.Refusal):pack.inspect_required_gates(repo,commit,native,product)

    def test_render_label_checks_its_real_display_snapshot_separately_from_latest_window(self):
        # Legitimate4Hz text refresh while the newer frame-window is already
        # different. Both arithmetic paths remain exact and caps are absent.
        value={"warming":False,"window_intervals":2,"window_ms":500,"fps":4.0,"observed_intervals":11,
               "displayed_measurement":{"warming":False,"window_intervals":3,"window_ms":1000,
                                          "fps":3.0,"observed_index":10,"draw_index":120}}
        self.assertEqual(pack.inspect_display_measurement(value,"FPS: 3.0")["latest_observed_index"],11)
        for label in ("FPS: 4.0","FPS: 30","FPS: NaN","FPS: …","3.0"):
            with self.assertRaises(pack.Refusal):pack.inspect_display_measurement(value,label)
        for field,wrong in (("observed_index",12),("window_ms",900),("warming",True),("window_intervals",True)):
            bad=copy.deepcopy(value);bad["displayed_measurement"][field]=wrong
            with self.assertRaises(pack.Refusal):pack.inspect_display_measurement(bad,"FPS: 3.0")

    def test_complete_day_cannot_accept_a_partial_stale_or_leaking_artifact(self):
        # Tiny explicit files exercise artifact admission, not a real-time run.
        repo,_=self.make_repo();actual=Path(__file__).resolve().parents[1]
        for name in ("tools/run_session_soak.py","qa/session_soak.gd"):
            target=repo/name;target.parent.mkdir(parents=True,exist_ok=True)
            target.write_bytes((actual/name).read_bytes())
        pack.git(repo,"add",".");pack.git(repo,"commit","-m","observer admission fixture")
        commit=pack.git(repo,"rev-parse","HEAD").decode().strip()
        root=self.root/"soak";root.mkdir()
        before={"source_commit":commit,"tracked":{name:pack.digest(repo/name) for name in pack.source_tree(repo,commit)},
                "prepared_assets":{"assets/fixture.ogg":{"bytes":1,"sha256":"a"*64}}}
        pack.write_json(root/"source-before.json",before);pack.write_json(root/"source-after.json",before)
        opaque = b"explicit test fixture, not an actual Godot world"
        save_bytes = b"OROMWORLD2" + len(opaque).to_bytes(4,"little") + hashlib.sha256(opaque).digest() + opaque
        save_file = root/"OROM-world-v2.save";save_file.write_bytes(save_bytes)
        modes={"inspection":False,"smoke_test":False,"android_test":False,"time_scale":1.0,"max_fps":30,
               "frame_sampling_active":True,"soundscape_enabled":True,"guest_saving_enabled":True,
               "household_saving_enabled":True,"world_saving_enabled":True}
        snapshots=[{"minute":i,"elapsed_seconds":float(i*60),"clock_delta_seconds":float(i*60),"invariant_failures":0,
                    "runtime_mode":dict(modes),"persistence":{"checksum_valid":i>0,"saves":i,
                    "bytes":len(save_bytes),"sha256":pack.digest(save_file)}} for i in range(25)]
        native={"source_commit":commit,"passed":True,"completed":True,"duration_required_seconds":1440,
                "samples_written":25,"checks":[{"passed":True}],"first":snapshots[0],"last":snapshots[-1],
                "display":"headless","audio_driver":"Dummy","failures":{}}
        proof={"source_commit":commit,"passed":True,"source_stable":True,"engine_stable":True,"observer_errors":[],
               "physical_android":False,"engine_sha256_before":pack.PROFILE_ENGINE_SHA256,"engine_sha256_after":pack.PROFILE_ENGINE_SHA256,
               "required_duration_seconds":1440,"process_deadline_seconds":1590,"process_exit_code":0,"observed_heartbeats":289,
               "python_harness_sha256":pack.digest(repo/"tools/run_session_soak.py"),"native_harness_sha256":pack.digest(repo/"qa/session_soak.gd")}
        heartbeats=[{"pid":72,"process_elapsed_seconds":float(i),"owned_ip_sockets":[],
                     "metrics":{"VmRSS_kib":100,"VmHWM_kib":110,"VmSize_kib":200,"Threads":4}} for i in range(0,1441,5)]
        heartbeat_file=root/"process-heartbeats.jsonl"
        heartbeat_file.write_text("".join(json.dumps(row)+"\n" for row in heartbeats))
        (root/"session-soak.log").write_text("OROM_OFFLINE_SOAK_OK\n")
        def write_case(rows,report,extra_log=""):
            pack.write_json(root/"session-soak.json",report)
            (root/"observations.jsonl").write_text("".join(json.dumps(row)+"\n" for row in rows))
            (root/"engine.log").write_text("".join("OROM_SOAK_PROGRESS "+json.dumps({"minute":r["minute"],"elapsed_seconds":r["elapsed_seconds"]})+"\n" for r in rows)+"OROM_SESSION_SOAK_OK\n"+extra_log)
            for name,field in (("session-soak.json","native_report_sha256"),("observations.jsonl","observations_sha256"),("engine.log","raw_log_sha256"),("process-heartbeats.jsonl","process_heartbeats_sha256")):
                proof[field]=pack.digest(root/name)
            pack.write_json(root/"source-proof.json",proof)
        write_case(snapshots,native)
        self.assertEqual(pack.inspect_offline_soak(repo,commit,root)["real_seconds"],1440)
        write_case(snapshots[:-1],native)
        with self.assertRaises(pack.Refusal):pack.inspect_offline_soak(repo,commit,root)
        stale=copy.deepcopy(native);stale["source_commit"]="e"*40;write_case(snapshots,stale)
        with self.assertRaises(pack.Refusal):pack.inspect_offline_soak(repo,commit,root)
        write_case(snapshots,native,"ERROR: 6 resources still in use at exit\n")
        with self.assertRaises(pack.Refusal):pack.inspect_offline_soak(repo,commit,root)
        failed=copy.deepcopy(native);failed["failures"]={"normal_save":"failed"};write_case(snapshots,failed)
        with self.assertRaises(pack.Refusal):pack.inspect_offline_soak(repo,commit,root)
        altered=copy.deepcopy(snapshots);altered[12]["runtime_mode"]["soundscape_enabled"]=False
        write_case(altered,native)
        with self.assertRaises(pack.Refusal):pack.inspect_offline_soak(repo,commit,root)
        write_case(snapshots,native)
        save_file.write_bytes(save_bytes[:-1]+b"!")
        with self.assertRaises(pack.Refusal):pack.inspect_offline_soak(repo,commit,root)
        damaged=copy.deepcopy(snapshots);damaged[-1]["persistence"]["sha256"]=pack.digest(save_file)
        report=copy.deepcopy(native);report["last"]=damaged[-1];write_case(damaged,report)
        with self.assertRaises(pack.Refusal):pack.inspect_offline_soak(repo,commit,root)
        save_file.write_bytes(save_bytes);save_file.rename(root/"OROM-world-v2.save.bak")
        write_case(snapshots,native)
        self.assertEqual(pack.inspect_offline_soak(repo,commit,root)["ordinary_save"]["bytes"],len(save_bytes))
        heartbeat_file.write_text(json.dumps(heartbeats[0])+"\n");proof["observed_heartbeats"]=1
        write_case(snapshots,native)
        with self.assertRaises(pack.Refusal):pack.inspect_offline_soak(repo,commit,root)


if __name__=="__main__":unittest.main()
