"""Synthetic Fauna delivery-contract fixtures, never native/render evidence.

Each test uses a tiny temporary Git source and invented report/movie bytes.
The actual committed-loader/launcher validator is exercised. ffprobe metadata
and decoded PCM are explicit fixtures: no engine, display, encoder or decoder
is started. Positive fixtures do not constitute a game or media PASS.
"""
from copy import deepcopy
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("orom_fauna_delivery_test", ROOT / "tools/assemble_delivery.py")
pack = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(pack)

SCENARIOS = ("near-idle", "near-walk", "mid-walk", "far-logical", "near-walk-fog", "remote-near-host-far")
PNG = bytes.fromhex("89504e470d0a1a0a") + b"SYNTHETIC picture bytes; no image validation claim"
PROBE = {"streams": [
    {"codec_type": "video", "codec_name": "mjpeg", "r_frame_rate": "15/1",
     "avg_frame_rate": "15/1", "duration": "26.800000", "nb_frames": "402"},
    {"codec_type": "audio", "codec_name": "pcm_s16le", "r_frame_rate": "0/0", "nb_frames": "1286400"},
]}


class FaunaDeliveryContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source_temp = tempfile.TemporaryDirectory(prefix="orom-fauna-synthetic-git-")
        cls.repo = Path(cls.source_temp.name)
        cls.contents = {
            "project.godot": b"; SYNTHETIC source fixture, never loaded by Godot\n",
            "game/rural_fauna.gd": b"# SYNTHETIC manager source identity\n",
            "game/fauna_quality_audio.gd": b"# SYNTHETIC dynamic source inventory entry\n",
            "game/fauna_quality_audio.gd.uid": b"uid://synthetic-ignore\n",
            "shaders/fauna_quality_fixture.gdshader": b"// SYNTHETIC dynamic shader inventory\n",
            "assets/rural_fauna/goat.glb": b"SYNTHETIC asset hash only, never decoded\n",
            "assets/audio/fauna/bleat_0.wav": b"SYNTHETIC PCM asset hash only\n",
            "assets/audio/fauna/LICENSE.txt": b"SYNTHETIC source inventory notice\n",
            "assets/audio/fauna/bleat_0.wav.import": b"SYNTHETIC ignored import sidecar\n",
            "qa/fauna_quality_json.gd": b"# SYNTHETIC declared writer dependency\n",
            "tools/fauna_quality_render.py": (ROOT / "tools/fauna_quality_render.py").read_bytes(),
            "tools/local_render.py": (ROOT / "tools/local_render.py").read_bytes(),
        }
        cls.declared = {}
        for mode in ("capture", "profile"):
            script = "qa/fauna_quality_" + mode + ".gd"
            files = [script, "game/rural_fauna.gd", "project.godot", "assets/rural_fauna/goat.glb"]
            if mode == "capture": files.append("qa/fauna_quality_json.gd")
            cls.declared[mode] = set(files)
            cls.contents[script] = ("# SYNTHETIC fixture declaration; never executed\nfunc hashes():\n\tvar files:Array[String]=" + json.dumps(files) + "\n").encode()
        for name, data in cls.contents.items():
            path = cls.repo / name; path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(data)
        subprocess.run(["git", "init", "-q"], cwd=cls.repo, check=True)
        subprocess.run(["git", "add", "."], cwd=cls.repo, check=True)
        subprocess.run(["git", "-c", "user.name=Synthetic Fixture", "-c", "user.email=fixture@example.invalid",
                        "-c", "commit.gpgsign=false", "commit", "-qm", "Synthetic contract data only"], cwd=cls.repo, check=True)
        cls.commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=cls.repo, text=True).strip()

    @classmethod
    def tearDownClass(cls): cls.source_temp.cleanup()

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="orom-fauna-synthetic-evidence-")
        self.addCleanup(self.temp.cleanup)
        self.evidence = Path(self.temp.name)
        self.probe = deepcopy(PROBE)
        self.pcm = struct.pack("<8f", .01, -.01, .02, -.02, .03, -.03, .01, -.01)
        self.make("capture")

    def source_hashes(self, paths):
        return {name: hashlib.sha256(self.contents[name]).hexdigest() for name in paths}

    def make(self, mode):
        self.mode = mode
        stem = "fauna-quality-after-all-combined" if mode == "capture" else "fauna-quality-profile-after-combined"
        self.path = self.evidence / (stem + ".json")
        self.launch_path = self.evidence / (stem + "-launch.json")
        self.result_path = self.evidence / (stem + "-launch-result.json")
        self.log_path = self.evidence / (stem + "-native.log")
        self.progress = self.evidence / (stem + "-progress.json")
        self.movie = self.evidence / (stem + ".avi")
        if mode == "capture": self.movie.write_bytes(b"SYNTHETIC movie hash only; ffprobe and PCM are mocked explicitly")
        launched = {"tools/fauna_quality_render.py", "tools/local_render.py", "qa/fauna_quality_" + mode + ".gd", "project.godot"}
        if mode == "capture": launched.add("qa/fauna_quality_json.gd")
        self.launch = {"schema": 1, "source_commit": self.commit, "mode": mode, "preflight_only": False,
                       "label": "after", "segment": "all", "run": "combined", "engine_sha256": pack.PROFILE_ENGINE_SHA256,
                       "fixed_fps": 15 if mode == "capture" else None, "movie": str(self.movie) if mode == "capture" else "",
                       "source_hashes": self.source_hashes(launched),
                       "native_argv": ["/SYNTHETIC/godot", "--rendering-method", "mobile", "--rendering-driver", "vulkan",
                                       "--script", "res://qa/fauna_quality_" + mode + ".gd"]}
        if mode == "capture": self.launch["native_argv"] += ["--fixed-fps", "15", "--write-movie", str(self.movie)]
        expected = self.declared[mode] | {"game/fauna_quality_audio.gd", "shaders/fauna_quality_fixture.gdshader",
                                         "assets/audio/fauna/bleat_0.wav", "assets/audio/fauna/LICENSE.txt"}
        self.report = {"complete": True, "passed": True, "label": "after", "run": "combined", "segment": "all",
                       "physical_A35": False, "source_commit_supplied_by_runner": self.commit,
                       "engine_sha256": pack.PROFILE_ENGINE_SHA256, "renderer": "mobile", "driver": "vulkan",
                       "source_hashes": self.source_hashes(expected), "encoded_fps": 15,
                       "movie_path": str(self.movie) if mode == "capture" else "", "frame_cap": 0,
                       "cleanup": {"world_freed": True}, "scope": "SYNTHETIC fixture, not native evidence"}
        if mode == "profile":
            self.report["samples"] = []
            for name in SCENARIOS:
                picture = self.evidence / ("synthetic-" + name + ".png"); picture.write_bytes(PNG + name.encode())
                self.report["samples"].append({"scenario": name, "sample_frames": 60,
                  "raw_frame_intervals_ms": [20.0] * 60, "observations": [{"synthetic": True}] * 60,
                  "picture": "res://build/" + picture.name, "picture_sha256": pack.digest(picture)})
        self.log = ("Movie Maker mode enabled, recording movie in 1280×720 @ 15 FPS...\n"
                    "OROM_FAUNA_QUALITY_CAPTURE_OK\nDone recording movie at path: " + str(self.movie) +
                    "\n402 frames at 15 FPS (movie length: 00:00:26:12), recorded in SYNTHETIC TIME.\n"
                    if mode == "capture" else "OROM_FAUNA_QUALITY_PROFILE_OK\n")
        self.write()

    def write(self, refresh_result=True, refresh_progress=True):
        self.launch_path.write_text(json.dumps(self.launch))
        self.report["launch"] = deepcopy(self.launch)
        self.report["launch_sha256"] = pack.digest(self.launch_path)
        self.path.write_text(json.dumps(self.report))
        self.log_path.write_text(self.log)
        if refresh_progress:
            self.progress.write_text(json.dumps({"complete": True, "passed": True, "sha256": pack.digest(self.path)}))
        if refresh_result:
            result = {"source_unchanged": True, "engine_unchanged": True, "returncode": 0, "passed": True,
                      "launch_sha256": pack.digest(self.launch_path), "log_sha256": pack.digest(self.log_path),
                      "movie_sha256": pack.digest(self.movie) if self.mode == "capture" else None,
                      "final_report": {"sha256": pack.digest(self.path), "bytes": self.path.stat().st_size,
                                       "parsed": True, "passed": True, "complete": True, "valid": True},
                      "complete_progress": {"sha256": pack.digest(self.progress), "bytes": self.progress.stat().st_size,
                                            "valid": True} if self.mode == "capture" else None}
            self.result_path.write_text(json.dumps(result))

    def evaluate(self):
        original_run = pack.run
        def safe_run(command, *args, **kwargs):
            if command[0] == "git": return original_run(command, *args, **kwargs)
            self.assertEqual(command[0], "ffmpeg", "Only the explicit decoder fixture may be substituted")
            return self.pcm
        with patch.object(pack, "ffprobe", return_value=deepcopy(self.probe)), patch.object(pack, "run", side_effect=safe_run):
            return pack.inspect_fauna_render(self.repo, self.commit, self.evidence, self.path, self.report, self.mode)

    def rejected(self):
        with self.assertRaises(pack.Refusal): self.evaluate()

    def test_complete_synthetic_capture_contract(self):
        result = self.evaluate()
        self.assertTrue(result["completion"]["passed"])
        self.assertGreater(result["movie"]["decoded_mix_rms"], 0)
        self.assertIn("qa/fauna_quality_json.gd", result["launch_sources"]["verified_git_files"])

    def test_complete_synthetic_six_scenario_profile(self):
        self.make("profile"); result = self.evaluate()
        self.assertEqual([row["name"] for row in result["scenarios"]], list(SCENARIOS))
        self.assertEqual([row["elapsed_seconds"] for row in result["scenarios"]], [1.2] * 6)

    def test_missing_declared_runtime_or_dynamic_audio_or_shader_is_refused(self):
        for name in ("game/rural_fauna.gd", "game/fauna_quality_audio.gd", "shaders/fauna_quality_fixture.gdshader", "assets/audio/fauna/bleat_0.wav"):
            with self.subTest(name=name):
                self.make("capture"); self.report["source_hashes"].pop(name); self.write(); self.rejected()

    def test_extra_import_uid_or_uncommitted_source_is_refused(self):
        for name in ("game/fauna_quality_audio.gd.uid", "assets/audio/fauna/bleat_0.wav.import", "game/not-committed.gd"):
            with self.subTest(name=name):
                self.make("capture"); self.report["source_hashes"][name] = "f" * 64; self.write(); self.rejected()

    def test_wrong_actual_git_blob_hash_is_refused(self):
        self.report["source_hashes"]["game/rural_fauna.gd"] = "0" * 64; self.write(); self.rejected()

    def test_missing_launcher_inventory_is_refused(self):
        self.launch["source_hashes"].pop("tools/fauna_quality_render.py"); self.write(); self.rejected()

    def test_missing_capture_writer_launcher_inventory_is_refused(self):
        self.launch["source_hashes"].pop("qa/fauna_quality_json.gd"); self.write(); self.rejected()

    def test_wrong_source_run_engine_or_backend_is_refused(self):
        for key, value in (("source_commit_supplied_by_runner", "f" * 40), ("run", "old"),
                           ("engine_sha256", "0" * 64), ("renderer", "gl_compatibility"),
                           ("driver", "opengl3"), ("physical_A35", True)):
            with self.subTest(key=key):
                self.make("capture"); self.report[key] = value; self.write(); self.rejected()

    def test_preflight_or_incomplete_report_cannot_replace_full_capture(self):
        for key, value in (("complete", False), ("label", "before"), ("segment", "drink")):
            with self.subTest(key=key):
                self.make("capture"); self.report[key] = value; self.write(); self.rejected()
        self.make("capture"); self.launch["preflight_only"] = True; self.write(); self.rejected()

    def test_changed_launch_file_is_refused(self):
        data=json.loads(self.launch_path.read_text()); data["run"]="different"; self.launch_path.write_text(json.dumps(data)); self.rejected()

    def test_wrong_result_launch_or_log_hash_is_refused(self):
        for key in ("launch_sha256", "log_sha256"):
            with self.subTest(key=key):
                self.make("capture"); row=json.loads(self.result_path.read_text()); row[key]="0"*64
                self.result_path.write_text(json.dumps(row)); self.rejected()

    def test_native_failure_and_source_or_engine_mutation_are_refused(self):
        for key,value in (("passed",False),("returncode",1),("source_unchanged",False),("engine_unchanged",False)):
            with self.subTest(key=key):
                self.make("capture"); row=json.loads(self.result_path.read_text()); row[key]=value
                self.result_path.write_text(json.dumps(row)); self.rejected()

    def test_raw_report_is_bound_to_original_launch_result(self):
        self.report["scope"] += " changed after native receipt"
        self.write(refresh_result=False); self.rejected()

    def test_original_result_binds_exact_report_byte_count(self):
        row=json.loads(self.result_path.read_text()); row["final_report"]["bytes"]+=1
        self.result_path.write_text(json.dumps(row)); self.rejected()

    def test_original_result_binds_exact_progress_bytes(self):
        row=json.loads(self.progress.read_text()); row["changed_after_native_receipt"]=True
        self.progress.write_text(json.dumps(row)); self.rejected()

    def test_missing_or_incomplete_progress_is_refused(self):
        self.progress.unlink(); self.rejected()
        self.write(); self.progress.write_text(json.dumps({"complete":False,"passed":True,"sha256":pack.digest(self.path)})); self.rejected()

    def test_progress_for_a_different_report_is_refused(self):
        self.progress.write_text(json.dumps({"complete":True,"passed":True,"sha256":"0"*64})); self.rejected()

    def test_raw_runtime_error_cannot_hide_behind_success_marker(self):
        self.log += "ERROR: real fixture failure\n"; self.write(); self.rejected()

    def test_missing_or_duplicate_exact_marker_is_refused(self):
        for text in ("", "OROM_FAUNA_QUALITY_CAPTURE_OK\nOROM_FAUNA_QUALITY_CAPTURE_OK\n"):
            with self.subTest(text=text):
                self.make("capture"); self.log = text; self.write(); self.rejected()

    def test_changed_or_missing_original_movie_is_refused(self):
        self.movie.write_bytes(b"different bytes"); self.rejected()
        self.movie.unlink(); self.rejected()

    def test_interrupted_avi_metadata_never_counts_as_complete(self):
        self.probe["streams"][0].pop("nb_frames"); self.probe["streams"][0]["duration"]="0.000000"; self.rejected()

    def test_movie_footer_and_container_frames_must_match(self):
        self.probe["streams"][0]["nb_frames"]="401"; self.rejected()

    def test_encoding_rate_is_not_substituted_or_claimed_as_profile(self):
        self.probe["streams"][0]["r_frame_rate"]="30/1"; self.rejected()
        self.make("profile"); self.launch["fixed_fps"]=15; self.write(); self.rejected()

    def test_silent_clipped_or_nonfinite_decoded_mix_is_refused(self):
        for value in (0.0, 1.0, float("nan"), float("inf")):
            with self.subTest(value=value):
                self.pcm=struct.pack("<4f",value,value,value,value); self.rejected()

    def test_unfreed_whole_world_is_refused(self):
        self.report["cleanup"]["world_freed"]=False; self.write(); self.rejected()

    def test_profile_requires_all_original_distinct_scenarios(self):
        self.make("profile"); self.report["samples"][-1]=deepcopy(self.report["samples"][0]); self.write(); self.rejected()

    def test_profile_requires_sixty_real_positive_intervals_and_observations(self):
        for change in ("missing_frame","nonfinite","zero","missing_observation"):
            with self.subTest(change=change):
                self.make("profile"); row=self.report["samples"][0]
                if change=="missing_frame":row["raw_frame_intervals_ms"].pop()
                elif change=="nonfinite":row["raw_frame_intervals_ms"][0]=float("nan")
                elif change=="zero":row["raw_frame_intervals_ms"][0]=0
                else:row["observations"].pop()
                self.write(); self.rejected()

    def test_profile_picture_bytes_are_bound(self):
        self.make("profile"); picture=self.evidence/Path(self.report["samples"][0]["picture"]).name
        picture.write_bytes(b"changed image"); self.rejected()

    def test_ambiguous_original_native_log_is_refused(self):
        extra=self.evidence/"duplicate";extra.mkdir();(extra/self.log_path.name).write_bytes(self.log_path.read_bytes());self.rejected()


if __name__ == "__main__": unittest.main()
