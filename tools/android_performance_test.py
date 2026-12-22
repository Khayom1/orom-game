#!/usr/bin/env python3
"""Actual Android settings touches, render-counter honesty and a bounded stall.

The disposable --android-test APK deliberately does not persist settings or
enable shipping autosave. Cold preference persistence and the owner benchmark
are covered separately in ordinary main scenes; this helper never bypasses it.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.android_phone_test import AndroidPhoneTest  # noqa: E402


def measured_rate(value: dict) -> float:
    count, span, fps = (value.get(key) for key in ('window_intervals', 'window_ms', 'fps'))
    if (value.get('warming') is not False or type(count) is not int or not 1 <= count <= 240
            or type(span) not in (int, float) or type(fps) not in (int, float)
            or not math.isfinite(span) or not math.isfinite(fps) or span <= 0 or fps <= 0):
        raise ValueError('Actual render interval window has not produced a valid measured FPS')
    if not math.isclose(fps, count * 1000.0 / span, rel_tol=1e-6, abs_tol=1e-6):
        raise ValueError('FPS is inconsistent with actual counted render intervals')
    return fps


def observed_meter(sample: dict, enabled: bool, cap: int) -> dict:
    value = sample.get('performance_display')
    if not isinstance(value, dict):
        raise ValueError('Actual FPS diagnostics are absent')
    if value.get('enabled') is not enabled or value.get('label_visible') is not enabled:
        raise ValueError('FPS setting and actual label visibility disagree')
    if value.get('frame_cap') != cap or value.get('timing_source') != 'monotonic_rendering_server_frame_post_draw':
        raise ValueError('Missing actual cap or monotonic render timing identity')
    if value.get('presentation_timing') is not False:
        raise ValueError('Callback timing must not claim Android presentation timing')
    if enabled:
        measured_rate(value)
        displayed = value.get('displayed_measurement')
        observed = value.get('observed_intervals')
        if (not isinstance(displayed, dict) or type(observed) is not int
                or type(displayed.get('observed_index')) is not int
                or not 1 <= displayed['observed_index'] <= observed):
            raise ValueError('Visible FPS lacks its actual measured display snapshot')
        fps = measured_rate(displayed)
        if not str(value.get('label_text', '')).startswith('FPS: ') or '…' in value['label_text']:
            raise ValueError('Visible FPS text is still warming or missing')
        shown = float(value['label_text'].removeprefix('FPS: '))
        if not math.isfinite(shown) or abs(shown - fps) > (.051 if fps < 10 else .501):
            raise ValueError('Actual visible text substitutes another value for measured FPS')
    return value


def observed_stall(sample: dict, after_index: int) -> dict | None:
    """Find a real retained slow interval, not an elapsed host-sleep inference."""
    value = sample.get('performance_display', {})
    rows = value.get('recent_slow_frames')
    observed = value.get('observed_intervals')
    if (not isinstance(rows, list) or len(rows) > 8 or type(observed) is not int
            or type(after_index) is not int or after_index < 0):
        raise ValueError('Actual bounded slow-frame evidence is absent or invalid')
    previous = -1
    match = None
    for row in rows:
        if not isinstance(row, dict):
            raise ValueError('Malformed slow-frame evidence')
        index, interval = row.get('observed_index'), row.get('interval_ms')
        if (type(index) is not int or not previous < index <= observed
                or type(interval) not in (int, float) or not math.isfinite(interval) or interval < 250
                or type(row.get('draw_index')) is not int or row['draw_index'] < 0
                or type(row.get('timestamp_usec')) is not int or row['timestamp_usec'] < 0):
            raise ValueError('Malformed or unordered actual slow-frame evidence')
        previous = index
        if index > after_index and interval >= 399:
            match = row
    return match


def settings_point(sample: dict, name: str) -> tuple[float, float]:
    point = sample.get('settings_touch_points', {}).get(name)
    if (sample.get('settings_visible') is not True or not isinstance(point, list) or len(point) != 2
            or any(type(v) not in (int, float) or not math.isfinite(v) for v in point)
            or not 0 < point[0] < 1280 or not 0 < point[1] < 720):
        raise ValueError('Missing actual visible settings target: ' + name)
    return float(point[0]), float(point[1])


def popup_point(sample: dict, index: int) -> tuple[float, float]:
    popup = sample.get('settings_fps_popup', {})
    position, size = popup.get('position'), popup.get('size')
    if (popup.get('visible') is not True or popup.get('item_count') != 3 or index not in (0, 1, 2)
            or not isinstance(position, list) or not isinstance(size, list)
            or len(position) != 2 or len(size) != 2
            or any(type(v) not in (int, float) or not math.isfinite(v) for v in position + size)
            or size[0] <= 0 or size[1] <= 0):
        raise ValueError('Missing observed three-item native FPS popup bounds')
    point = position[0] + size[0] * .5, position[1] + size[1] * (index + .5) / 3
    if not 0 < point[0] < 1280 or not 0 < point[1] < 720:
        raise ValueError('Native FPS dropdown target lies outside the actual viewport')
    return point


class AndroidPerformanceTest(AndroidPhoneTest):
    def __init__(self, *args):
        super().__init__(*args)
        self.deadline = time.monotonic() + 200
        self.stall: dict = {}

    def wait(self, name, predicate=lambda _: True, timeout=30, fresh=True):
        remaining = self.deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError('Bounded Android FPS phase exhausted its deadline')
        return super().wait(name, predicate, timeout=min(timeout, remaining), fresh=fresh)

    def toggle(self, enabled: bool, cap: int) -> dict:
        self.replay('tap', *settings_point(self.latest, 'show_fps'))
        state = self.wait('fps-on' if enabled else 'fps-off', lambda row:
                          row.get('performance_display', {}).get('enabled') is enabled
                          and (not enabled or (row['performance_display'].get('warming') is False
                               and row['performance_display'].get('displayed_measurement', {}).get('warming') is False)))
        value = observed_meter(state, enabled, cap)
        self.record('Actual Android touch turns FPS ' + ('ON' if enabled else 'OFF'), True, value)
        return state

    def select_cap(self, index: int) -> None:
        self.replay('tap', *settings_point(self.latest, 'fps'))
        self.wait('fps-popup-' + str(index), lambda row: row.get('settings_fps_popup', {}).get('visible') is True)
        self.replay('tap', *popup_point(self.latest, index))
        cap = (30, 60, 120)[index]
        state = self.wait('fps-cap-' + str(cap), lambda row:
                          row.get('performance_display', {}).get('frame_cap') == cap
                          and row.get('settings_fps_popup', {}).get('visible') is False
                          and row.get('performance_display', {}).get('warming') is False
                          and row.get('performance_display', {}).get('displayed_measurement', {}).get('warming') is False)
        self.record(f'Actual Android dropdown touch selects {cap} cap without fabricating FPS', True,
                    observed_meter(state, True, cap))

    def run(self) -> None:
        state = self.wait('fps-baseline')
        self.record('Native FPS phase starts offline with microphone closed',
                    state.get('lan_state') == 'offline' and state.get('microphone_active') is False)
        self.record('Cold test APK keeps independent FPS display off', True, observed_meter(state, False, 30))
        self.replay('tap', 1228, 56)
        self.wait('fps-settings', lambda row: row.get('settings_visible') is True)
        self.toggle(True, 30)
        self.screenshot('fps-on')
        self.select_cap(1)
        self.select_cap(2)
        self.screenshot('fps-cap120')
        # A real externally stopped process cannot render. No debug command,
        # fake timestamp or game-method mutation substitutes for this pause.
        pid = self.adb('shell', 'pidof', self.package).decode().strip()
        if not re.fullmatch(r'[1-9]\d*', pid):
            raise ValueError('Expected exactly one native Android process for bounded stall')
        self.wait('fps-before-stall', lambda row: row.get('performance_display', {}).get('warming') is False)
        before = self.latest['performance_display']['observed_intervals']
        start = time.monotonic()
        try:
            self.adb('shell', 'run-as', self.package, 'kill', '-STOP', pid)
            time.sleep(.40)
        finally:
            self.adb('shell', 'run-as', self.package, 'kill', '-CONT', pid)
        self.stall = {'method': 'SIGSTOP/SIGCONT of the actual owned Android process',
                      'requested_seconds': .4, 'host_elapsed_seconds': time.monotonic() - start,
                      'not_device_performance': True}
        state = self.wait('fps-stall', lambda row:
                          row.get('performance_display', {}).get('observed_intervals', 0) > before
                          and row['performance_display'].get('warming') is False
                          and observed_stall(row, before) is not None)
        value = observed_meter(state, True, 120)
        self.stall['observed_interval'] = observed_stall(state, before)
        self.stall['baseline_observed_index'] = before
        self.record('After actual process stall the meter remains a measured render rate, never120 substitute',
                    self.stall['observed_interval'] is not None,
                    {'meter': value, 'stall': self.stall})
        self.screenshot('fps-stall')
        self.select_cap(0)
        self.toggle(False, 30)
        self.screenshot('fps-off')
        self.adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
        state = self.wait('fps-final', lambda row: row.get('settings_visible') is False)
        self.record('Settings exit restores normal offline play with requested OFF and30 cap',
                    state.get('movement_finger') == -1 and state.get('look_finger') == -1
                    and state.get('lan_state') == 'offline' and state.get('microphone_active') is False,
                    observed_meter(state, False, 30))

    def report(self, error: str = '') -> None:
        if error:
            self.checks.append({'test': 'Android FPS execution completed', 'passed': False, 'detail': error})
        report = {'passed': not error and bool(self.checks) and all(row['passed'] for row in self.checks),
                  'checks': self.checks, 'stall': self.stall, 'platform': 'Native Android x86_64 emulator',
                  'physical_galaxy_a35_test': False, 'performance_claim': None,
                  'input': 'Actual Android InputManager MotionEvents; native Back key only to close Settings',
                  'persistence_scope': 'The disposable QA APK intentionally disables settings persistence. Separate three-process ordinary-main QA proves ON/OFF and cap persistence.',
                  'benchmark_scope': 'Owner benchmark is not run in --android-test because ordinary shipping autosave is disabled there.',
                  'scope': 'Independent FPS ON/OFF,30/60/120 selection, actual rendered-counter consistency, intentional active process stall and real screenshots.'}
        (self.output / 'android-performance-report.json').write_text(json.dumps(report, indent=2, ensure_ascii=False) + '\n')


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--package', default='com.orom.stillwaters')
    parser.add_argument('--activity', required=True)
    parser.add_argument('--width', required=True, type=int)
    parser.add_argument('--height', required=True, type=int)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    test = AndroidPerformanceTest(args.output, args.package, args.activity, args.width, args.height)
    try:
        test.run()
    except (OSError, ValueError, AssertionError, TimeoutError, subprocess.SubprocessError) as error:
        test.report(str(error))
        try:
            test.screenshot('fps-failure')
        except (OSError, ValueError, subprocess.SubprocessError):
            pass
        print('OROM_ANDROID_PERFORMANCE_FAILED: ' + str(error), file=sys.stderr)
        return 1
    test.report()
    print('OROM_ANDROID_PERFORMANCE_OK')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
