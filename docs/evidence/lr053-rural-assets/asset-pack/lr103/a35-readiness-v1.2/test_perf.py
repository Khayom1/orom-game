#!/usr/bin/env python3
"""Offline LR-103 controls. Synthetic replay and syntax only; engine never started."""
from copy import deepcopy
from hashlib import sha256
import os
import json
from pathlib import Path
from subprocess import run
import sys
from tempfile import TemporaryDirectory
import unittest

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
import analyze_perf as ap
from generate_fixtures import fixtures
from stock_benchmark_ingest import ingest as stock_import

REFERENCE=Path(os.environ.get("LR103_REFERENCE",str(HERE/"reference"))).resolve()
STOCK_KEYS={"peak_sampled_engine_static_bytes","peak_sampled_reported_video_bytes"}
PEER={
 "steady":"synthetic_pair_eligible_only","auto_floor":"hold_no_stock_scale_headroom",
 "thermal_hot":"hold_thermal_pressure","thermal_unknown":"hold_missing_or_stale_thermal",
 "thermal_stale":"hold_missing_or_stale_thermal","missing_pss":"hold_unmeasured_android_process_memory",
 "plateau":"hold_baseline_frame_budget_already_ok","menu_overlap":"hold_transitional_unpaced_window",
 "physics_bound":"hold_cpu_or_physics_pressure","surface_rebase":"hold_surface_or_context_epoch_changed",
 "unpaced":"hold_transitional_unpaced_window","memory_pressure":"revert_process_memory_regression",
 "counter_unavailable":"synthetic_pair_eligible_only","no_gain":"revert_no_stable_tail_gain",
 "unstable_bracket":"hold_unstable_baseline_brackets","cap_above_pace":"synthetic_pair_eligible_only",
 "active_stall":"revert_severe_tail_regression",
 "severe_under_p99_100":"revert_severe_tail_regression","severe_under_p99_250":"revert_severe_tail_regression",
 "context_rebase":"hold_live_render_context_changed","token_rebase":"hold_live_render_context_changed",
 "eco_headroom":"hold_balanced_adaptive_opt_in_only","render_profile_split":"synthetic_pair_eligible_only",
 "raw_triplet_alias":"synthetic_pair_eligible_only",
}

def small_stock():
    return {"version":1,"kind":"owner_operated_shipping_playtest","scenario":"village_drive",
            "scenario_source":"owner_selected_label_not_automatic_activity_verification",
            "timing_source":"monotonic_rendering_server_frame_post_draw",
            "presentation_frame_timing":{"available":False},"configuration_changed":False,
            "build":{"source_commit":ap.BASE,"embedded_build_info":True},
            "device":{"renderer":"mobile","rendering_driver":"vulkan","engine":ap.ENGINE+"-stable (official)",
                      "platform":"Android","architecture":"arm64",
                      "physical_device_independently_verified":False},
            "initial_state":{"settings":{"effective_frame_cap":60}},
            "raw_frame_intervals_ms":[16.666,17.2,60.05,280.003,500.0,16.667,18.000],
            "raw_settings_menu_flags":[0,1,0,0,1,0,0],
            "peak_sampled_engine_static_bytes":0,"peak_sampled_reported_video_bytes":2600000}

class Analysis(unittest.TestCase):
    def test_fixture_byte_readback(self):
        raw=(HERE/"fixtures/synthetic-aba.json").read_bytes()
        self.assertEqual(raw,ap.canonical(fixtures()))
        r=ap.analyze(ap.strict_json(HERE/"fixtures/synthetic-aba.json"))
        self.assertEqual(len(r["results"]),26)
        self.assertEqual({x["pattern"]:x["decision"] for x in r["results"]},PEER)
        self.assertEqual(sum(x["decision"]=="synthetic_pair_eligible_only" for x in r["results"]),7)
        self.assertFalse(any(r[k] for k in ("physical_device_verified","android_present_verified",
            "actual_gpu_time_verified","real_memory_or_thermal_verified","native_patch_activated",
            "independent_physical_visits_verified")))
        useful=[x for x in r["repetition"] if x["stable_fixture_signal_only"]]
        self.assertEqual([(x["route"],x["seen_visits"]) for x in useful],[("dense_fog",3)])
        self.assertEqual({x["pattern"] for x in r["results"] if x["raw_triplet_reused"]},
                         {"cap_above_pace","raw_triplet_alias"})
        e=next(x for x in r["results"] if x["pattern"]=="active_stall")
        self.assertGreaterEqual(e["phases"]["B"]["over_250ms"],2)
        self.assertGreater(e["phases"]["B"]["p99_us"],250000)
        m=next(x for x in r["results"] if x["pattern"]=="counter_unavailable")
        self.assertIsNone(m["phases"]["B"]["renderer_video_bytes_peak"])
        self.assertIsNone(m["phases"]["B"]["engine_static_bytes_peak"])
        c=next(x for x in r["results"] if x["pattern"]=="cap_above_pace")
        self.assertEqual((c["cap_fps"],c["paced_goal_fps"]),(120,60))

    def test_frame_nearest_rank_and_active_thresholds(self):
        self.assertEqual(ap.nearest(list(range(1,101)),95),95)
        self.assertEqual(ap.nearest([1121,1230,2280],95),2280)
        f=ap.frame_stats([16666,16667,25000,25001,50000,50001,100000,250000,250001],60)
        self.assertEqual([f[k] for k in ("count","over_150pct_goal_budget","over_50ms","over_100ms","over_250ms")],
                          [9,6,4,2,1])
        self.assertEqual(f["p99_us"],250001)
        for bad in ([0,1000], [1000,True], [1.2], [], [10_000_001]):
            with self.subTest(bad=bad):
                with self.assertRaises(ap.Refused): ap.frame_stats(bad,60)

    def test_stock_limits_edge_matrix(self):
        for q in range(3):
            for width,height in ((2340,1080),(3199,1399),(1280,720),(1080,2340),(800,600),(1,1),(8192,8192)):
                for adaptive in (False,True):
                    with self.subTest(q=q,size=(width,height),adaptive=adaptive):
                        b=ap.stock_limits(width,height,q,adaptive)
                        self.assertLessEqual(b["floor"],b["ceiling"])
                        self.assertLessEqual(b["ceiling"],(680,850,1000)[q])
                        if q<2 and adaptive:
                            self.assertLessEqual(b["ceiling"]*min(width,height),(540,720)[q]*1000)
                            self.assertLessEqual(b["ceiling"]*max(width,height),(1200,1600)[q]*1000)
        self.assertEqual(ap.stock_limits(2340,1080,0,True)["floor"],500)
        self.assertEqual(ap.stock_limits(2340,1080,1,True)["ceiling"],666)

    def test_closed_scope_and_tampered_payload(self):
        patches=[
            lambda d:d.update(actual_device="Galaxy A35"),
            lambda d:d.update(timing_source="perfetto"),
            lambda d:d.update(engine_reference="4.5.1"),
            lambda d:d.update(tree="fake"),
            lambda d:d["traces"][0]["conditions"].update(npc_simulation=False),
            lambda d:d["traces"][0]["conditions"].update(fog_original=False),
            lambda d:d["traces"][0]["conditions"].update(physics_ticks_per_second=30),
            lambda d:d["traces"][0]["conditions"].update(quality=True),
            lambda d:d["traces"][0]["conditions"].update(cap_fps=30,paced_goal_fps=60),
            lambda d:d["traces"][0]["windows"][1].update(scale_milli=500),
            lambda d:d["traces"][0]["windows"][1]["frames_us"].__setitem__(2,d["traces"][0]["windows"][1]["frames_us"][1]),
            lambda d:d["traces"][0]["windows"][0].update(begin_us=d["traces"][0]["windows"][0]["begin_us"]+1),
            lambda d:d["traces"][0]["windows"][2].update(phase="B"),
            lambda d:d["traces"][0]["windows"][0]["memory"]["rss_bytes"].__setitem__(0,1000),
            lambda d:d["traces"][0]["windows"][0]["memory"]["pss_bytes"].__setitem__(0,0),
            lambda d:d["traces"][0]["windows"][0]["thermal"].update(sample_us=None),
            lambda d:d["traces"].append(deepcopy(d["traces"][0])),
            lambda d:d["traces"][0]["windows"][0]["physics_us"].__setitem__(0,float("nan")),
            lambda d:d["traces"][0]["windows"][0].update(presentation_time_ms=33),
            lambda d:d["traces"][0]["windows"][0].update(observed_goal_fps=30),
            lambda d:d["traces"][0]["windows"][0].pop("render_context"),
        ]
        for j,mutation in enumerate(patches):
            d=fixtures(); mutation(d)
            with self.subTest(j=j):
                with self.assertRaises(ap.Refused): ap.analyze(d)
        with TemporaryDirectory() as root:
            p=Path(root)/"bad.json"
            for text in ('{"x":1,"x":2}','{"x":NaN}','{"x":Infinity}','{"x":1e309}'):
                p.write_text(text)
                with self.assertRaises(ap.Refused): ap.strict_json(p)
            alias=p.with_name("alias.json");alias.symlink_to(p)
            with self.assertRaises(ap.Refused): ap.strict_json(alias)

    @staticmethod
    def _context(trace, **values):
        trace["conditions"].update(values)
        for phase in trace["windows"]:
            phase["render_context"].update(deepcopy(values))
            phase["observed_goal_fps"]=phase["render_context"]["paced_goal_fps"]

    def test_repeat_group_same_settings_including_ordered_framebuffer_and_display(self):
        for changes in ({"display_hz":60},{"framebuffer":[1080,2340]},{"framebuffer":[2200,1080]},
                        {"paced_goal_fps":30}):
            d=fixtures()
            d["traces"]=d["traces"][:3]
            self._context(d["traces"][2],**changes)
            with self.subTest(changes=changes):
                rows=ap.analyze(d)["repetition"]
                self.assertEqual(sorted(x["seen_visits"] for x in rows),[1,2])
                self.assertFalse(any(x["stable_fixture_signal_only"] for x in rows))

    def test_relabel_shift_context_and_reorder_does_not_create_raw_visits(self):
        d=fixtures()
        kept=d["traces"][0]
        aliases=[deepcopy(kept) for _ in range(2)]
        for n,alias in enumerate(aliases,2):
            alias["visit"]=n
            alias["conditions"]["epoch"]+=n
            alias["conditions"]["policy_token"]+=n
            for w in alias["windows"]:
                for k in ("epoch","policy_token","window"): w[k]+=n
                w["begin_us"]+=n*8_000_000
                w["frames_us"]=[t+n*8_000_000 for t in w["frames_us"]]
                w["thermal"]["sample_us"]+=n*8_000_000
        d["traces"]=[aliases[1],kept,aliases[0]]
        report=ap.analyze(d)
        self.assertEqual(len({x["raw_timing_fingerprint_sha256"] for x in report["results"]}),1)
        self.assertEqual(len(report["repetition"]),1)
        rep=report["repetition"][0]
        self.assertEqual((rep["synthetic_eligible_pairs"],rep["unique_eligible_raw_triplets"],
                          rep["reused_raw_triplet_rows"],rep["stable_fixture_signal_only"]),(3,0,3,False))
        aliases[0]["route"]="drive_crossing"
        self._context(aliases[0],display_hz=60,framebuffer=[2200,1080])
        moved=ap.analyze(d)
        self.assertTrue(all(x["raw_triplet_reused"] for x in moved["results"]))
        self.assertFalse(moved["independent_physical_visits_verified"])

    def test_no_regression_in_severe_tails_even_below_p99_and_good_50ms_rate(self):
        r=ap.analyze(fixtures())
        for threshold in (100,250):
            report=next(x for x in r["results"] if x["pattern"]==f"severe_under_p99_{threshold}")
            self.assertEqual(report["decision"],"revert_severe_tail_regression")
            a,b,c=[report["phases"][k] for k in ap.PHASES]
            for stock in (a,c):
                self.assertLessEqual(b["p95_us"]*100,stock["p95_us"]*92)
                self.assertLessEqual(b["p99_us"]*100,stock["p99_us"]*102)
                self.assertTrue(ap.no_worse_ratio(b,"over_50ms",stock,100))
                self.assertTrue(ap.no_worse_ratio(b,"over_150pct_goal_budget",stock,100))
                self.assertFalse(ap.no_worse_ratio(b,f"over_{threshold}ms",stock,100))
                if threshold==250:
                    self.assertTrue(ap.no_worse_ratio(b,"over_100ms",stock,100))
        self.assertTrue(ap.no_worse_ratio({"duration_us":4_000_000,"over_250ms":2}, "over_250ms",
                                         {"duration_us":2_000_000,"over_250ms":1},100))
        self.assertFalse(ap.no_worse_ratio({"duration_us":2_000_000,"over_250ms":1}, "over_250ms",
                                          {"duration_us":2_000_001,"over_250ms":1},100))

    def test_profile_parity_and_opaque_phase_identity(self):
        for opt in (False,True):
            for q in range(3):
                t=deepcopy(fixtures()["traces"][0])
                self._context(t,adaptive=opt,quality=q,framebuffer=[1280,720])
                l=ap.stock_limits(1280,720,q,opt)
                for w in t["windows"]:
                    w["scale_milli"]=max(l["floor"],l["ceiling"]-60) if w["phase"]=="B" else l["ceiling"]
                want="synthetic_pair_eligible_only" if opt and q==1 else "hold_balanced_adaptive_opt_in_only"
                self.assertEqual(ap.analyze_trace(t)["decision"],want)
        for which,predicate,want in [
            ("epoch",lambda w:w.update(epoch=w["epoch"]-1),"hold_surface_or_context_epoch_changed"),
            ("policy",lambda w:w.update(policy_token=w["policy_token"]+1),"hold_live_render_context_changed"),
            ("framebuffer",lambda w:w["render_context"].update(framebuffer=[1080,2340]),"hold_live_render_context_changed"),
            ("foreground",lambda w:w.update(foreground=False),"hold_transitional_unpaced_window"),
        ]:
            t=deepcopy(fixtures()["traces"][0])
            predicate(t["windows"][1])
            with self.subTest(which=which):
                self.assertEqual(ap.analyze_trace(t)["decision"],want)
        for value in (True,0,9,10,12,15,2**31):
            t=deepcopy(fixtures()["traces"][0])
            t["windows"][1]["window"]=value
            with self.subTest(stale=value):
                with self.assertRaises(ap.Refused): ap.analyze_trace(t)
        d=fixtures()
        d["schema"]="orom.lr103.synthetic-aba/1"
        with self.assertRaises(ap.Refused): ap.analyze(d)

    def test_stock_exact_sources_and_declared_cli(self):
        result=ap.pin_stock(HERE/"stock.lock.json",REFERENCE)
        self.assertEqual((result["source_files"],result["source_bytes"],result["engine"]),(18,425779,"4.6.3"))
        with TemporaryDirectory() as root:
            p=Path(root)/"wrong.lock"
            p.write_bytes((HERE/"stock.lock.json").read_bytes()+b"\n")
            with self.assertRaises(ap.Refused): ap.pin_stock(p,REFERENCE)
        command=[str(HERE/"analyze_perf.py"),str(HERE/"fixtures/synthetic-aba.json"),
                 "--reference",str(REFERENCE)]
        r=run([sys.executable,"-IB",*command],capture_output=True,check=True)
        s=run([sys.executable,"-IOB",*command],capture_output=True,check=True)
        self.assertEqual(r.stdout,s.stdout)
        self.assertIn(b'"physical_device_verified": false',r.stdout)

    def test_memory_comparison_not_combined(self):
        d=fixtures()
        trial=d["traces"][0]["windows"][1]
        trial["memory"]["rss_bytes"]=[800*1024**2]*4
        trial["memory"]["pss_bytes"]=[700*1024**2]*4
        trial["memory"]["renderer_video_bytes"]=[500*1024**2]*4
        r=ap.analyze(d)["results"][0]
        self.assertEqual(r["phases"]["B"]["renderer_video_bytes_peak"],500*1024**2)
        self.assertEqual(r["phases"]["B"]["rss_bytes_peak"],800*1024**2)
        self.assertFalse(any("rss_plus" in k for k in r["phases"]["B"]))

    def test_stock_import_distinct_from_device_claim(self):
        d=small_stock()
        r=stock_import(d)
        self.assertEqual([r["gameplay"][k] for k in ("count","max_us","over_250ms","p99_us")],[5,280003,1,280003])
        self.assertEqual((r["menu"]["count"],r["menu"]["max_us"]),(2,500000))
        self.assertFalse(r["physical_device_verified"])
        self.assertFalse(r["paired_candidate_eligible"])
        self.assertFalse(r["observable_route_verified"])
        self.assertIsNone(r["android_process_pss_peak"])
        self.assertIsNone(r["engine_static_bytes_peak"])
        self.assertEqual(r["renderer_reported_video_bytes_peak"],2600000)
        for m in (lambda x:x.update(version=True),lambda x:x["presentation_frame_timing"].update(available=True),
                  lambda x:x["build"].update(source_commit="43"*20),lambda x:x["raw_settings_menu_flags"].pop(),
                  lambda x:x["raw_settings_menu_flags"].__setitem__(0,True),
                  lambda x:x["device"].update(physical_device_independently_verified=True),
                  lambda x:x["device"].update(engine=ap.ENGINE+".stable.official"),
                  lambda x:x["device"].update(engine=ap.ENGINE+"-rc1 (official)"),
                  lambda x:x["device"].update(architecture="x86_64"),
                  lambda x:x["raw_frame_intervals_ms"].__setitem__(0,float("inf")),
                  lambda x:x.update(peak_sampled_engine_static_bytes=False)):
            t=deepcopy(d);m(t)
            with self.assertRaises(ap.Refused): stock_import(t)

    def test_default_off_passive_source_witnesses(self):
        d=HERE/"game/lr103_perf"
        files=["a35_render_trial.gd","a35_frame_windows.gd"]
        text={name:(d/name).read_text() for name in files}
        for name,source in text.items():
            for forbidden in ("Engine.max_fps =","scaling_3d_scale =","set_capture_enabled(", "FileAccess.",
                              "HTTPClient","DirAccess.",'preload("res://game/main','user://','Engine.physics_ticks_per_second ='):
                with self.subTest(name=name,token=forbidden):
                    self.assertNotIn(forbidden,source)
        t=text[files[0]]
        for required in ("approved: bool = false","_max_lease","row[\"begin\"] <= _last_end",
                         "expect_window","interrupt_window","_no_worse_severe","trial_hint","restore_hint","no_quality_raise","stock_floor_no_headroom", "cap", "goal"):
            self.assertIn(required,t)
        f=text[files[1]]
        self.assertIn('source.has_signal(&"frame_observed")',f)
        self.assertIn("foreground_lost_discard_entire_window",f)
        self.assertIn('\"complete\": _gaps == 0 and n >= 40',f)

if __name__=="__main__": unittest.main(verbosity=2)

