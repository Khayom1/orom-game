"""Foreground parser/control-flow regression; no claimed native emulator result."""
import json
from pathlib import Path
import re
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from android_foreground import LAUNCHER, PACKAGE, anr_owner, ensure_game_foreground, foreground_state

CAPTURED = (ROOT / "qa/fixtures/android937-launcher-anr.txt").read_text()
WINDOW = re.search(r"Window\{[^}]+\}", CAPTURED).group(0)
GAME_WINDOW = "Window{123 u0 " + PACKAGE + "/com.godot.game.GodotApp}"
RESUMED = "topResumedActivity: ActivityRecord{abc u0 " + PACKAGE + "/com.godot.game.GodotApp t8}"


class Clock:
    def __init__(self): self.now = 0.0
    def __call__(self): return self.now
    def pause(self, delta): self.now += delta


class AdbFixture:
    def __init__(self, states):
        self.states = states
        self.index = -1
        self.calls = []

    def __call__(self, *args, timeout):
        self.calls.append(args)
        if args == ("shell", "dumpsys", "window", "displays"):
            self.index = min(self.index + 1, len(self.states) - 1)
            return self.states[self.index][0].encode()
        if args == ("shell", "dumpsys", "activity", "activities"):
            return self.states[self.index][1].encode()
        if args == ("exec-out", "screencap", "-p"):
            return b"unit-test screenshot bytes, not engine evidence"
        if args == ("logcat", "-d"):
            return CAPTURED.encode()
        if args == ("shell", "am", "force-stop", LAUNCHER):
            return b""
        raise AssertionError("Unexpected shell mutation: " + repr(args))


def focused(window=GAME_WINDOW, resumed=RESUMED):
    return ("mCurrentFocus=" + window + "\n", resumed + "\n")


class AndroidForegroundTests(unittest.TestCase):
    def run_gate(self, states, error=None):
        fixture, clock = AdbFixture(states), Clock()
        with tempfile.TemporaryDirectory() as folder:
            if error:
                with self.assertRaises(error):
                    ensure_game_foreground(Path(folder), timeout=2, command=fixture, clock=clock, pause=clock.pause)
                result = json.loads((Path(folder) / "foreground.json").read_text())
            else:
                result = ensure_game_foreground(Path(folder), timeout=2, command=fixture, clock=clock, pause=clock.pause)
            files = {p.name: p.read_bytes() for p in Path(folder).iterdir()}
        return result, fixture.calls, files

    def test_captured937_window_identifies_exact_background_launcher(self):
        self.assertEqual(anr_owner(WINDOW), LAUNCHER)
        value = foreground_state(*focused(WINDOW))
        self.assertTrue(value["anr_window"])
        self.assertFalse(value["game_ready"])

    def test_exact_focused_and_resumed_game_needs_two_live_observations(self):
        result, calls, files = self.run_gate([focused()])
        self.assertTrue(result["passed"])
        self.assertEqual(len(result["observations"]), 2)
        self.assertEqual(result["launcher_recoveries"], 0)
        self.assertFalse(any("force-stop" in call for call in calls))
        self.assertIn("window-01.txt", files)

    def test_only_known_launcher_is_stopped_after_preserving_blocked_evidence(self):
        result, calls, files = self.run_gate([focused(WINDOW), focused(), focused()])
        self.assertTrue(result["passed"])
        self.assertEqual(result["launcher_recoveries"], 1)
        action = ("shell", "am", "force-stop", LAUNCHER)
        self.assertEqual(calls.count(action), 1)
        self.assertLess(calls.index(("exec-out", "screencap", "-p")), calls.index(action))
        self.assertLess(calls.index(("logcat", "-d")), calls.index(action))
        self.assertIn("blocked-00.png", files)

    def test_game_anr_is_never_dismissed(self):
        result, calls, _ = self.run_gate([focused(WINDOW.replace(LAUNCHER, PACKAGE))], RuntimeError)
        self.assertFalse(result["passed"])
        self.assertIn("OROM has", result["error"])
        self.assertFalse(any("force-stop" in call for call in calls))

    def test_unknown_anr_is_never_dismissed(self):
        result, calls, _ = self.run_gate([focused(WINDOW.replace(LAUNCHER, "com.android.systemui"))], RuntimeError)
        self.assertFalse(result["passed"])
        self.assertFalse(any("force-stop" in call for call in calls))

    def test_package_prefix_is_not_the_game_or_allowlisted_launcher(self):
        self.assertFalse(foreground_state(*focused(GAME_WINDOW.replace(PACKAGE, PACKAGE + ".fake")))["game_ready"])
        result, calls, _ = self.run_gate([focused(WINDOW.replace(LAUNCHER, LAUNCHER + ".fake"))], RuntimeError)
        self.assertFalse(result["passed"])
        self.assertFalse(any("force-stop" in call for call in calls))

    def test_repeated_launcher_anr_fails_without_repeated_force_stop(self):
        result, calls, _ = self.run_gate([focused(WINDOW)], RuntimeError)
        self.assertFalse(result["passed"])
        self.assertEqual(calls.count(("shell", "am", "force-stop", LAUNCHER)), 1)

    def test_focused_game_without_resumed_activity_times_out(self):
        result, calls, _ = self.run_gate([focused(resumed="mResumedActivity: null")], TimeoutError)
        self.assertFalse(result["passed"])
        self.assertFalse(any("force-stop" in call for call in calls))

    def test_background_anr_history_does_not_authorize_a_recovery(self):
        windows = "Window history: " + WINDOW + "\n" + focused()[0]
        result, calls, _ = self.run_gate([(windows, RESUMED)])
        self.assertTrue(result["passed"])
        self.assertFalse(any("force-stop" in call for call in calls))

    def test_resumed_launcher_or_unknown_overlay_cannot_pass(self):
        result, _, _ = self.run_gate([focused(resumed=RESUMED.replace(PACKAGE, LAUNCHER))], TimeoutError)
        self.assertFalse(result["passed"])
        result, _, _ = self.run_gate([focused("Window{abc u0 Permission dialog}")], TimeoutError)
        self.assertFalse(result["passed"])

    def test_top_resumed_activity_wins_over_a_stale_lower_record(self):
        activities = RESUMED.replace(PACKAGE, LAUNCHER) + "\nmResumedActivity: " + RESUMED
        self.assertFalse(foreground_state(focused()[0], activities)["game_ready"])

    def test_transitional_null_focus_is_waited_without_mutation(self):
        result, calls, _ = self.run_gate([focused("null"), focused(), focused()])
        self.assertTrue(result["passed"])
        self.assertEqual(len(result["observations"]), 3)
        self.assertFalse(any("force-stop" in call for call in calls))


if __name__ == "__main__":
    unittest.main()
