import json
import copy
import contextlib
import io
from pathlib import Path
import subprocess
import tempfile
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

    def test_verified_copy_refuses_changed_source(self):
        source=self.root/"input.json";source.write_text("original")
        proof={"bytes":source.stat().st_size,"sha256":pack.digest(source)}
        source.write_text("modified")
        with self.assertRaises(pack.Refusal):pack.copy_verified(source,self.root/"copy.json",proof)


if __name__=="__main__":unittest.main()
