"""Static source-bound lifecycle contracts; native/render gates prove runtime behavior."""
from __future__ import annotations
import itertools
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
PHONE = ROOT / "game/phone.gd"
PRODUCT = ROOT / "game/product_world.gd"
EVENTS = {
    "NOTIFICATION_APPLICATION_PAUSED": ("_application_paused", True),
    "NOTIFICATION_APPLICATION_FOCUS_OUT": ("_application_focused", False),
    "NOTIFICATION_APPLICATION_RESUMED": ("_application_paused", False),
    "NOTIFICATION_APPLICATION_FOCUS_IN": ("_application_focused", True),
}

def function(source: str, name: str) -> str:
    found = re.search(r"(?m)^func " + re.escape(name) + r"\([^\n]*\n", source)
    if found is None:
        raise ValueError(f"Missing function {name}")
    tail = source[found.end():]
    end = re.search(r"(?m)^(?:func |static func |@)", tail)
    return tail[:end.start()] if end else tail

def transitions(source: str) -> dict[str, tuple[str, bool]]:
    body = function(source, "_notification")
    result = {}
    for event, field, value in re.findall(r"\b(NOTIFICATION_APPLICATION_(?:PAUSED|FOCUS_OUT|RESUMED|FOCUS_IN))\s*:\s*(_application_(?:paused|focused))\s*=\s*(true|false)\b", body):
        if event in result:
            raise ValueError("Duplicate lifecycle event")
        result[event] = (field, value == "true")
    if result != EVENTS:
        raise ValueError("The OS flags must be independently acquired and released")
    if "_application_paused or not _application_focused" not in body:
        raise ValueError("Missing combined blocker predicate")
    return result

class PhoneLifecycleStaticTests(unittest.TestCase):
    def test_each_runtime_has_four_independent_notification_assignments(self):
        for path in [PHONE, PRODUCT]:
            with self.subTest(path=path.name):
                self.assertEqual(transitions(path.read_text()), EVENTS)

    def test_all_valid_acquire_release_orders_keep_remaining_blocker(self):
        # Derived from the assignments present in the source, not native timing.
        for path in [PHONE, PRODUCT]:
            mapping = transitions(path.read_text())
            events = list(EVENTS)
            for order in itertools.permutations(events):
                if order.index(events[0]) > order.index(events[2]) or order.index(events[1]) > order.index(events[3]):
                    continue
                flags = {"_application_paused": False, "_application_focused": True}
                live = set()
                for event in order:
                    field, value = mapping[event]; flags[field] = value
                    if event == events[0]: live.add("pause")
                    elif event == events[1]: live.add("focus")
                    elif event == events[2]: live.discard("pause")
                    else: live.discard("focus")
                    self.assertEqual(flags["_application_paused"] or not flags["_application_focused"], bool(live), order)

    def test_wrong_or_missing_release_is_rejected(self):
        source = PHONE.read_text()
        for broken in [
            source.replace("NOTIFICATION_APPLICATION_RESUMED:_application_paused=false", "NOTIFICATION_APPLICATION_RESUMED:_application_focused=true"),
            source.replace("NOTIFICATION_APPLICATION_FOCUS_IN:_application_focused=true", ""),
            source.replace("_application_paused or not _application_focused", "_application_paused"),
        ]:
            with self.assertRaises(ValueError): transitions(broken)

    def test_photo_completion_revalidates_its_captured_generation_after_each_draw(self):
        source = PHONE.read_text()
        capture = function(source, "_capture_photo")
        waits = list(re.finditer(r"await RenderingServer\.frame_post_draw", capture))
        self.assertEqual(len(waits), 2)
        for index, wait in enumerate(waits):
            segment = capture[wait.end(): waits[index+1].start() if index+1 < len(waits) else capture.index("var image")]
            self.assertIn("if not _photo_request_active(generation):return", segment)
        self.assertIn("generation==_photo_generation", function(source, "_photo_request_active"))
        self.assertIn("_capture_allowed()", function(source, "_photo_request_active"))
        self.assertIn("_capture_photo(_photo_generation)", function(source, "shutter"))

    def test_cancel_boundaries_invalidate_identity_not_just_pending_boolean(self):
        source = PHONE.read_text()
        cancel = function(source, "_cancel_photo_capture")
        self.assertIn("_photo_generation+=1", cancel)
        self.assertIn("_photo_pending=false", cancel)
        for name in ["put_away", "set_screen", "on_app_changed", "switch_lens", "set_camera_mode", "_notification", "_exit_tree"]:
            with self.subTest(boundary=name): self.assertIn("_cancel_photo_capture()", function(source, name))
        for term in ["is_inside_tree()", "not is_queued_for_deletion()", "not _background", "is_open", "screen_on", 'ui.current_app=="camera"']:
            self.assertIn(term, function(source, "_capture_allowed"))

    def test_music_and_video_cannot_restart_at_a_blocked_boundary(self):
        source = PHONE.read_text()
        for name in ["toggle_music", "music_select"]:
            body = function(source, name)
            self.assertLess(body.index("if _background:return"), body.index("music.play()"))
        self.assertIn("recorder==_video and _capture_allowed()", function(source, "_capture_video_frame"))
        self.assertIn("if not _capture_allowed():return", function(source, "start_recording"))

    def test_native_gate_is_real_propagation_and_retains_physical_transition_assertion(self):
        source = (ROOT / "qa/phone_lifecycle_test.gd").read_text()
        for required in ["root.propagate_notification(what)", "Input.parse_input_event(event)", 'product.handle_action(&"vehicle_enter")', "product._boarding_clock==boarding_clock", "game.soundscape.playbacks_retired()", "source_unchanged"]:
            self.assertIn(required, source)
        self.assertNotIn("game.player.position=", source)

    def test_both_gate_source_inventories_are_real_and_self_bound(self):
        for name in ["phone_lifecycle_test.gd", "phone_lifecycle_capture.gd"]:
            path = ROOT / "qa" / name
            match = re.search(r"const SOURCES\s*:=\s*(\[[^\n]+\])", path.read_text())
            self.assertIsNotNone(match)
            sources = json.loads(match.group(1))
            self.assertEqual(len(sources), len(set(sources)))
            self.assertIn("qa/" + name, sources)
            self.assertIn("game/phone.gd", sources)
            for relative in sources:
                self.assertFalse(Path(relative).is_absolute())
                self.assertNotIn("..", Path(relative).parts)
                self.assertTrue((ROOT / relative).is_file(), relative)

if __name__ == "__main__":
    unittest.main()
