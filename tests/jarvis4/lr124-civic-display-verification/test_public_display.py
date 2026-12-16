import copy
from contextlib import redirect_stdout
from html.parser import HTMLParser
import importlib.util
import io
import json
from pathlib import Path
import sys
import unittest


ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "prototypes/jarvis4/lr124-civic-display-verification/public_display.py"
SPEC = importlib.util.spec_from_file_location("lr124_public_display", SCRIPT)
display = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = display
SPEC.loader.exec_module(display)

CANARY = "SYNTHETIC_TEST_IDENTIFIER"


class TagAudit(HTMLParser):
    def __init__(self, markup):
        super().__init__()
        self.tags = []
        self.words = []
        self.feed(markup)

    def handle_starttag(self, tag, fields):
        self.tags.append((tag, dict(fields)))

    def handle_data(self, text):
        self.words.append(text)


class PublicDisplayTests(unittest.TestCase):
    def setUp(self):
        self.fx = display.load_fixtures()
        self.good = self.fx["valid_reference"]
        self.late = self.fx["late_hold"]

    def safe(self, view, count=0):
        result = display.public_output(view)
        self.assertEqual(len(result["rows"]), count)
        self.assertEqual(set(result["effect_flags"]), set(display.FLAGS))
        self.assertEqual(len(result["effect_flags"]), 16)
        self.assertTrue(all(value is False for value in result["effect_flags"].values()))
        self.assertNotIn(CANARY, json.dumps(result))
        self.assertNotIn(CANARY, display.semantic_fragment(view))
        return result

    def rejected(self, raw):
        with self.assertRaises(display.Rejected) as caught:
            display.validate(raw)
        self.assertNotIn(CANARY, str(caught.exception))
        boundary = display.Presentation()
        token = boundary.begin(raw)
        boundary.finish(token, self.good)
        self.assertEqual(self.safe(boundary.view)["presentation_status"], "invalid")

    def test_published_extract_only_has_redacted_public_records(self):
        fixture = json.loads(display.FIXTURES.read_bytes())
        self.assertEqual(fixture["source_commit"], "83056ee4a986913a5e0040571a97a573d0fa5bbe")
        self.assertEqual(fixture["source_tree"], "a0e18444445f70da78c0693e6f4cead30488436a")
        self.assertEqual(fixture["independent_replay_blob"], "ae65fb17c41037aa55173d384f3001228edc0c55")
        self.assertEqual(set(fixture["records"]), {"valid_reference", "late_hold"})
        self.assertNotIn("name", self.good["fixture_scope"])
        self.assertIsNone(self.late["fixture_scope"])
        self.assertEqual(display.validate(self.good).status, display.SOURCE_READY)
        self.assertEqual(display.validate(self.late).status, display.SOURCE_LATE)

    def test_ready_localizes_three_reference_labels_without_scope_or_provenance_echo(self):
        view = display.run_case("reference", self.fx)
        out = self.safe(view, 3)
        self.assertEqual([row["label"] for row in out["rows"]], list(display.NAMES.values()))
        visible = display.semantic_fragment(view)
        for fixed in (self.good["rows"][0]["site"], self.good["rows"][1]["village"],
                      self.good["rows"][2]["pinned_public_source"], "not_upstream_live_proof", "fixture_scope"):
            self.assertNotIn(fixed, visible)
        self.assertIn("фаъолияти хизмат тасдиқ нашудааст", out["status_text"])

    def test_exact_late_bookend_never_leaks_previous_or_sibling_rows(self):
        gate = display.Presentation()
        first = gate.begin(self.good)
        self.safe(gate.view)
        gate.finish(first, self.good)
        self.safe(gate.view, 3)
        second = gate.begin(self.good)
        self.safe(gate.view)
        gate.finish(second, self.late)
        self.assertEqual(self.safe(gate.view)["presentation_status"], "late_hold")
        self.assertFalse(gate.finish(second, self.good))
        self.assertEqual(self.safe(gate.view)["presentation_status"], "late_hold")

    def test_all_source_hold_classes_must_be_blank(self):
        for stage in display.SOURCE_HOLDS:
            hold = copy.deepcopy(self.late)
            hold["status"] = stage
            gate = display.Presentation()
            gate.finish(gate.begin(hold), copy.deepcopy(hold))
            self.assertIn(self.safe(gate.view)["presentation_status"], ("late_hold", "source_hold"))
            for key in ("rows", "common_upstream_axes", "fixture_scope", "evidence_label_display_eligible"):
                with self.subTest(stage=stage, injected=key):
                    bad = copy.deepcopy(hold)
                    bad[key] = self.good[key]
                    self.rejected(bad)

    def test_cancel_and_opaque_ticket_do_not_restore_an_old_projection(self):
        gate = display.Presentation()
        old = gate.begin(self.good)
        self.assertFalse(gate.cancel(object()))
        self.assertTrue(gate.cancel(old))
        self.assertFalse(gate.finish(old, self.good))
        self.assertEqual(self.safe(gate.view)["presentation_status"], "cancelled")
        current = gate.begin(self.good)
        self.assertFalse(gate.finish(old, self.good))
        self.assertFalse(gate.cancel(old))
        self.assertEqual(self.safe(gate.view)["presentation_status"], "pending")
        self.assertTrue(gate.finish(current, copy.deepcopy(self.good)))
        accepted = gate.view
        self.assertFalse(gate.finish(old, self.late))
        self.assertFalse(gate.finish(current, self.late))
        self.assertEqual(gate.view, accepted)
        self.safe(gate.view, 3)

    def test_same_common_frame_minute_still_detects_changed_other_local_axes(self):
        for key in ("epoch", "day", "tick", "frame", "minute"):
            changed = copy.deepcopy(self.good)
            changed["fixture_scope"][key] += 1
            display.validate(changed)
            gate = display.Presentation()
            gate.finish(gate.begin(self.good), changed)
            self.assertEqual(self.safe(gate.view)["presentation_status"], "late_hold")

    def test_valid_changed_label_is_not_a_live_state_update(self):
        terminal = copy.deepcopy(self.good)
        terminal["rows"][2]["display_class"] = "outside_reference_window"
        display.validate(terminal)
        gate = display.Presentation()
        gate.finish(gate.begin(self.good), terminal)
        self.assertEqual(self.safe(gate.view)["presentation_status"], "late_hold")

    def test_mutation_after_capture_cannot_change_the_bound_public_record(self):
        mutable = copy.deepcopy(self.good)
        gate = display.Presentation()
        token = gate.begin(mutable)
        mutable["rows"][0]["closure_state"] = "unknown"
        gate.finish(token, mutable)
        self.assertEqual(self.safe(gate.view)["presentation_status"], "late_hold")

    def test_every_single_grant_is_false_and_json_false_is_not_zero(self):
        for key in display.FLAGS:
            for value in (True, 0, "", "false", None):
                with self.subTest(grant=key, value=value):
                    raw = copy.deepcopy(self.good)
                    raw["effect_flags"][key] = value
                    self.rejected(raw)
            raw = copy.deepcopy(self.good)
            del raw["effect_flags"][key]
            self.rejected(raw)
        raw = copy.deepcopy(self.good)
        raw["effect_flags"]["may_operate"] = False
        self.rejected(raw)

    def test_caller_identifiers_unrecognized_root_and_shape_fields_fail_closed(self):
        for locus, field in [("root", "caller"), ("scope", "name"), ("scope", "fixture"),
                             ("row", "label"), ("row", "route"), ("row", "service_url")]:
            raw = copy.deepcopy(self.good)
            container = {"root": raw, "scope": raw["fixture_scope"], "row": raw["rows"][0]}[locus]
            container[field] = CANARY
            self.rejected(raw)
        invented = copy.deepcopy(self.good)
        invented["schema"] += "v2"
        self.rejected(invented)

    def test_no_freshness_authority_from_axis_shape_or_wrong_pin(self):
        for field, value in [("minute", 1440), ("minute", -1), ("frame", True),
                             ("epoch", 0), ("day", "11"), ("tick", 1.0),
                             ("not_upstream_live_proof", False)]:
            raw = copy.deepcopy(self.good)
            raw["fixture_scope"][field] = value
            self.rejected(raw)
        for field, value in [("common_upstream_axes", ["epoch", "frame", "day", "tick", "minute"]),
                             ("evidence_label_display_eligible", 1), ("only_detached_reference", False)]:
            raw = copy.deepcopy(self.good)
            raw[field] = value
            self.rejected(raw)
        for field, value in [("site", CANARY), ("village", "sarband"), ("pinned_public_source", "0" * 40),
                             ("matching_upstream_axes", ["frame", "minute"]), ("axes_only_from_detached_envelope", [])]:
            raw = copy.deepcopy(self.good)
            raw["rows"][0][field] = value
            self.rejected(raw)

    def test_swapped_duplicate_missing_and_extra_rows_never_display_partially(self):
        for indexes in [(1, 0, 2), (0, 0, 2), (0, 1), (0, 1, 2, 2)]:
            raw = copy.deepcopy(self.good)
            raw["rows"] = [raw["rows"][i] for i in indexes]
            self.rejected(raw)

    def test_clinic_never_invents_closure_and_enum_labels_are_not_availability(self):
        for field, value in [("closure_state", "reported_fixture_closure"),
                             ("display_class", "reported_fixture_closure"),
                             ("display_class", "open"), ("display_class", "service_verified")]:
            raw = copy.deepcopy(self.good)
            raw["rows"][1][field] = value
            self.rejected(raw)
        reference = self.safe(display.run_case("reference", self.fx), 3)
        self.assertIn("маълумот надодааст", reference["rows"][1]["closure_text"])

    def test_valid_empty_weather_closed_and_outside_labels_stay_inert(self):
        for label, closure in [("outside_reference_window", "no_fixture_notice_not_live"),
                               ("unknown", "unknown"), ("weather_hold", "no_fixture_notice_not_live"),
                               ("reported_fixture_closure", "reported_fixture_closure")]:
            view = display.Presentation()
            candidate = copy.deepcopy(self.good)
            candidate["rows"][0].update(display_class=label, closure_state=closure)
            view.finish(view.begin(candidate), candidate)
            result = self.safe(view.view, 3)
            self.assertEqual(result["rows"][0]["status_text"], display.CLASSES[label])
            self.assertEqual(result["rows"][0]["closure_text"], display.CLOSURES[closure])
            self.assertIn("фаъолияти хизмат тасдиқ нашудааст", result["status_text"])
        self.assertIn("ягон маълумоти намунавӣ", self.safe(display.run_case("empty", self.fx))["status_text"])

    def test_fabricated_view_cannot_inject_freeform_label_or_effect(self):
        legit = display.run_case("reference", self.fx)
        forged = display.View("reference_only", (
            display.LabelRow("school", CANARY, "unknown"), *legit.rows[1:],
        ))
        self.assertEqual(self.safe(forged)["presentation_status"], "invalid")
        self.safe(display.View("cancelled", legit.rows))
        result = self.safe(legit, 3)
        result["effect_flags"]["may_serve"] = True
        self.safe(legit, 3)

    def test_inert_html_semantics_available_for_empty_ready_and_held(self):
        for case, expected_rows in [("empty", 0), ("reference", 3), ("late-hold", 0),
                                    ("cancelled", 0), ("stale-local", 0)]:
            view = display.run_case(case, self.fx)
            audit = TagAudit(display.semantic_fragment(view))
            tags = [tag for tag, _ in audit.tags]
            ids = [attrs["id"] for _, attrs in audit.tags if "id" in attrs]
            texts = "".join(audit.words)
            self.assertEqual(tags.count("h1"), 1)
            self.assertEqual(tags.count("main"), 1)
            self.assertEqual(tags.count("li"), expected_rows)
            self.assertEqual(tags.count("ul"), int(expected_rows > 0))
            self.assertEqual(len(ids), len(set(ids)))
            self.assertIn(("html", {"lang": "tg"}), audit.tags)
            self.assertIn(("main", {"aria-labelledby": "title"}), audit.tags)
            self.assertIn(("p", {"id": "status", "role": "status", "aria-live": "polite",
                                 "aria-atomic": "true"}), audit.tags)
            self.assertLess(tags.index("h1"), tags.index("h2") if expected_rows else len(tags))
            self.assertIn(display.MESSAGES[view.status], texts)
            self.assertIn(display.BANNER, texts)
            self.assertFalse(set(tags) & {"script", "iframe", "button", "form", "input", "a", "audio", "video"})
            for _, attrs in audit.tags:
                self.assertFalse(set(attrs) & {"href", "src", "tabindex", "contenteditable"})
                self.assertFalse(any(key.startswith("on") for key in attrs))
                if "aria-labelledby" in attrs:
                    self.assertIn(attrs["aria-labelledby"], ids)

    def test_static_text_contrast_and_cli_samples(self):
        def luminance(color):
            channels = [int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
            rgb = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
            return sum(c * w for c, w in zip(rgb, (0.2126, 0.7152, 0.0722)))
        dark, light = sorted(map(luminance, (display.INK, display.PAPER)))
        self.assertGreaterEqual((light + 0.05) / (dark + 0.05), 4.5)
        with redirect_stdout(io.StringIO()) as out:
            self.assertEqual(display.main(["--case", "late-hold"]), 0)
        self.assertEqual(json.loads(out.getvalue())["rows"], [])
        with redirect_stdout(io.StringIO()) as out:
            self.assertEqual(display.main(["--case", "empty", "--html"]), 0)
        self.assertIn('lang="tg"', out.getvalue())


if __name__ == "__main__":
    unittest.main()
