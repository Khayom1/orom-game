"""Source-contract checks for observer-only diagnostics; no native-pass claim."""
import re
import unittest
from pathlib import Path


CAPTURE = (Path(__file__).resolve().parents[1] / "qa/render_budget_capture.gd").read_text()
BEGIN = CAPTURE.index("func settle_scene(")
END = CAPTURE.index("func stable_photo(", BEGIN)
SETTLE = CAPTURE[BEGIN:END]


class ReadinessDiagnosticsContract(unittest.TestCase):
    def test_snapshot_does_not_replace_the_real_success_gate(self):
        self.assertIn("while Time.get_ticks_msec()-begin<90000:", SETTLE)
        self.assertIn(
            "var ready:bool=stream.backdrop_ready and not stream.worker_active "
            "and not stream.finalizing and stream.queued_cells==0 and stream.queued_unloads==0 "
            "and not content.decor_pending and content.sites_building.is_empty()",
            SETTLE,
        )
        self.assertIn(
            "str([stream.resident_cells,content.decor_cells,content.sites_loaded,content.landmarks])",
            SETTLE,
        )
        self.assertIn("if not ready or state_changed:stable_since=Time.get_ticks_msec()", SETTLE)
        self.assertIn("if ready and Time.get_ticks_msec()-stable_since>=1500:", SETTLE)
        self.assertEqual(SETTLE.count("RenderingServer.set_render_loop_enabled(true)"), 2)
        self.assertLess(
            SETTLE.index('return check("real content finishes before each frozen view",true'),
            SETTLE.index("trace.observe("),
        )

    def test_failure_covers_each_predicate_without_unbounded_samples(self):
        labels = [
            "backdrop_not_ready", "stream_worker_active", "stream_finalizing",
            "queued_cells", "queued_unloads", "decor_pending", "sites_building",
        ]
        blocker_function = CAPTURE.split("static func readiness_blockers", 1)[1].split("return blocked", 1)[0]
        predicates = re.findall(r"if (.*):blocked\|=(\d+)", blocker_function)
        self.assertEqual(predicates, [
            ("not stream.backdrop_ready", "1"),
            ("stream.worker_active", "2"),
            ("stream.finalizing", "4"),
            ("stream.queued_cells!=0", "8"),
            ("stream.queued_unloads!=0", "16"),
            ("content.decor_pending", "32"),
            ("not content.sites_building.is_empty()", "64"),
        ])
        self.assertIn("const FIELDS=[" + ",".join(f'"{name}"' for name in labels) + "]", CAPTURE)
        self.assertIn("const SNAPSHOT_INTERVAL_MS=250", CAPTURE)
        self.assertIn("const TAIL_LIMIT=8", CAPTURE)
        self.assertIn("if recent_samples.size()==TAIL_LIMIT:recent_samples.pop_front()", CAPTURE)
        self.assertIn("if observed_ms>=trace.sample_due_ms:", SETTLE)
        for field in ("scenario", "stream", "content", "readiness_trace"):
            self.assertIn(f'"{field}":', SETTLE.split('return check("real content finishes before each frozen view",false,', 1)[1])
        self.assertIn('trace.summary(last_sample)', SETTLE)
        for field in ("blocked_frames", "transitions", "last_blocked_ms", "longest_observed_stability_ms"):
            self.assertIn(f'"{field}":', CAPTURE)

    def test_diagnostics_only_project_scalar_progress(self):
        snapshot = CAPTURE.split("func readiness_snapshot(", 1)[1].split("func settle_scene(", 1)[0]
        self.assertIn('var cell:Vector2i=decor_job.key', snapshot)
        self.assertIn('"cursor":int(decor_job.cursor)', snapshot)
        self.assertIn('"batch":int(decor_job.batch)', snapshot)
        self.assertIn('if int(decor_job.batch)>=9', snapshot)
        self.assertIn('var cursor:int=site._build_cursor', snapshot)
        self.assertIn('if site.is_built:stage="waiting_for_promotion"', snapshot)
        self.assertNotRegex(snapshot, r"\.(append|erase|clear|push_front|pop_back|queue_free)\(")
        self.assertNotRegex(snapshot, r'"(?:decor_job|pending_sites)":(?:game|site\W)')
        self.assertIn('"decor_job":decor_progress,"pending_sites":pending', snapshot)


if __name__ == "__main__":
    unittest.main()
