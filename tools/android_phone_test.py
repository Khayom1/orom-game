#!/usr/bin/env python3
"""Tap the shipped 3D phone on Android and verify actual app-private photographs.

Only Android InputManager events change gameplay. Diagnostics provide state and
read-only projected screen coordinates; this script never invokes game methods.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import time
from typing import Callable

from PIL import Image, ImageStat

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.check_android_metrics import parse_sample, wait_for_diagnostic  # noqa: E402


def projected_point(sample: dict, target: str) -> tuple[float, float]:
    if sample.get('phone_focus') is not True:
        raise ValueError('Phone touch projection is only valid in Phone Focus')
    point = sample.get('phone_touch_points', {}).get(target)
    if (not isinstance(point, list) or len(point) != 2
            or any(type(v) not in (int, float) or not math.isfinite(v) for v in point)
            or not (0 < point[0] < 1280 and 0 < point[1] < 720)):
        raise ValueError(f'Missing or invalid actual screen projection: {target}')
    return float(point[0]), float(point[1])


def phone_focus_ready(sample: dict) -> bool:
    hold = sample.get('phone_hold_weight')
    return (sample.get('phone_open') is True and sample.get('phone_focus') is True
            and sample.get('phone_focus_pending') is False
            and sample.get('phone_contact_ready') is True
            and type(hold) in (int, float) and math.isfinite(hold) and hold >= .999)


def verify_photo(item: dict, data: bytes) -> dict:
    filename = item.get('file', '')
    if (not isinstance(filename, str) or not re.fullmatch(r'OROM-\d+-\d+\.jpg', filename)
            or item.get('type') != 'photo'):
        raise ValueError('Gallery did not register a safe, actual JPEG photograph')
    if len(data) < 1024 or not data.startswith(b'\xff\xd8'):
        raise ValueError('Captured photograph is missing or is not JPEG data')
    with Image.open(io.BytesIO(data)) as photograph:
        photograph.load()
        width, height = photograph.size
        if width < 240 or height < 240 or photograph.format != 'JPEG':
            raise ValueError('Captured world photograph has invalid dimensions or codec')
        spread = ImageStat.Stat(photograph.convert('RGB')).stddev
        if max(spread) < 0.15:
            raise ValueError('Captured world photograph is a uniform/empty texture')
    return {'filename': filename, 'bytes': len(data), 'width': width, 'height': height,
            'sha256': hashlib.sha256(data).hexdigest(), 'rgb_standard_deviation': spread,
            'world_position': item.get('world_position'), 'world_time': item.get('world_time')}


def verify_live_preview(data: bytes, sample: dict) -> dict:
    """Inspect the actual display's daytime shore preview, excluding UI chrome.

    A saved JPEG alone does not prove the in-world screen showed a live preview.
    Use three observed points on the same plane to locate its inner rectangle.
    This reads pixels without modifying the captured Android screenshot.
    """
    a, b, c = (projected_point(sample, name) for name in ('gallery', 'shutter', 'home'))
    ux = tuple((b[i] - a[i]) / 162 for i in (0, 1))
    uy = tuple((c[i] - b[i]) / 97 for i in (0, 1))
    corners = [tuple(a[i] + (x - 78) * ux[i] + (y - 875) * uy[i] for i in (0, 1))
               for x, y in ((30, 130), (450, 130), (30, 710), (450, 710))]
    box = (math.ceil(min(p[0] for p in corners)), math.ceil(min(p[1] for p in corners)),
           math.floor(max(p[0] for p in corners)), math.floor(max(p[1] for p in corners)))
    with Image.open(io.BytesIO(data)) as screenshot:
        screenshot.load()
        left, top, right, bottom = box
        if not (0 <= left < right <= screenshot.width and 0 <= top < bottom <= screenshot.height
                and right - left >= 32 and bottom - top >= 32):
            raise ValueError('Live preview projection is outside the actual screenshot')
        stats = ImageStat.Stat(screenshot.crop(box).convert('RGB'))
        if max(stats.mean) <= 12 or max(stats.stddev) <= 4:
            raise ValueError('Expected daytime shore preview is still black or uniform')
    return {'actual_screen_bounds': list(box), 'rgb_mean': stats.mean,
            'rgb_standard_deviation': stats.stddev, 'rendered_frames': sample.get('rendered_frames')}


class AndroidPhoneTest:
    def __init__(self, output: Path, package: str, activity: str, width: int, height: int):
        self.output, self.package, self.activity = output, package, activity
        self.width, self.height = width, height
        self.latest: dict | None = None
        self.checks: list[dict] = []
        self.photo: dict = {}

    def adb(self, *args: str, timeout: int = 25) -> bytes:
        return subprocess.run(['adb', *args], check=True, capture_output=True, timeout=timeout).stdout

    def record(self, label: str, passed: bool, detail=None) -> None:
        self.checks.append({'test': label, 'passed': bool(passed), 'detail': detail})
        print(('PASS ' if passed else 'FAIL ') + label, flush=True)
        if not passed:
            raise AssertionError(label)

    def wait(self, name: str, predicate: Callable[[dict], bool] = lambda _: True,
             timeout: int = 30, fresh: bool = True) -> dict:
        deadline = time.monotonic() + timeout
        previous_frames = self.latest['physics_frames'] if self.latest and fresh else -1
        failure = 'No complete Android diagnostic'
        while time.monotonic() < deadline:
            try:
                sample = parse_sample(self.adb('exec-out', 'run-as', self.package,
                                              'cat', 'files/diagnostics.json').decode())
                if sample['physics_frames'] > previous_frames and predicate(sample):
                    (self.output / f'{name}.json').write_text(json.dumps(sample, indent=2) + '\n')
                    self.latest = sample
                    return sample
                failure = f'Expected new {name} state, last diagnostic: {sample}'
            except (ValueError, OSError, subprocess.SubprocessError) as error:
                failure = str(error)
            time.sleep(.4)
        raise TimeoutError(f'{name}: no matching live state within {timeout}s; {failure}')

    def replay(self, action: str, *point: float) -> None:
        self.adb('shell', 'CLASSPATH=/data/local/tmp/orom-input.jar', 'app_process', '/system/bin',
                 'com.orom.qa.TouchReplay', action, str(self.width), str(self.height),
                 *(f'{value:.4f}' for value in point))

    def tap(self, target: str) -> None:
        # Coordinates come from the same real 3D screen being rendered. This does
        # not provide an app-open shortcut or bypass its ray/touch hit testing.
        self.replay('tap', *projected_point(self.latest, target))

    def screenshot(self, name: str) -> None:
        data = self.adb('exec-out', 'screencap', '-p')
        with Image.open(io.BytesIO(data)) as image:
            image.load()
            if image.width < 640 or image.height < 360:
                raise ValueError('Unexpected Android screenshot dimensions')
        (self.output / f'{name}.png').write_bytes(data)

    def focus_phone(self, prefix: str) -> None:
        self.replay('phone')
        self.wait(prefix + '-open', lambda state: state.get('phone_open') is True)
        taps = self.reach_phone_focus(prefix)
        self.record(prefix + ': camera control reaches Phone Focus with settled hand contact',
                    phone_focus_ready(self.latest), {'camera_taps': taps, 'rendered_frames': self.latest.get('rendered_frames'),
                                                     'hold_weight': self.latest.get('phone_hold_weight')})
        drawn = self.latest.get('rendered_frames')
        if type(drawn) is not int:
            raise ValueError('No observed rendered-frame counter after Phone Focus')
        # The diagnostic is written before this frame is drawn. Require an
        # actual subsequent rendered frame with contact still clear, instead
        # of treating a fixed wall-clock sleep as a completed camera render.
        self.wait(prefix + '-focus', lambda state: phone_focus_ready(state)
                  and state.get('rendered_frames', -1) > drawn
                  and 'maps' in state.get('phone_touch_points', {}))

    def reach_phone_focus(self, prefix: str) -> int:
        """Issue camera actions only after observing the previous transition.

        On the actual 1 FPS Android run, each tap advanced only one rendered
        frame. A third tap therefore cancelled the pending second request.
        Pending means wait for real hand contact, never send another tap.
        """
        taps = 0
        for step in range(3):
            current = self.latest
            if current.get('phone_open') is not True:
                raise ValueError('Cannot focus a handset that Android reports pocketed')
            for key in ('phone_focus', 'phone_focus_pending', 'phone_contact_ready', 'player_first_person'):
                if type(current.get(key)) is not bool:
                    raise ValueError('Missing actual camera/contact observation: ' + key)
            if current['phone_focus'] or current['phone_focus_pending']:
                if not phone_focus_ready(current):
                    self.wait(prefix + '-contact-settled', phone_focus_ready, timeout=40)
                return taps
            previous_first_person = current['player_first_person']
            self.replay('camera')
            taps += 1
            current = self.wait(f'{prefix}-camera-{step}', lambda state:
                                state.get('phone_open') is True
                                and (state.get('phone_focus') is True
                                     or state.get('phone_focus_pending') is True
                                     or (type(state.get('player_first_person')) is bool
                                         and state['player_first_person'] != previous_first_person)), timeout=30)
            if current.get('phone_focus') is True or current.get('phone_focus_pending') is True:
                if not phone_focus_ready(current):
                    self.wait(prefix + '-contact-settled', phone_focus_ready, timeout=40)
                return taps
        raise AssertionError('Actual camera transitions did not reach Phone Focus')

    def gallery_index(self) -> dict:
        return json.loads(self.adb('exec-out', 'run-as', self.package,
                                   'cat', 'files/OROM-qa-phone/state.json').decode())

    def photo_bytes(self, filename: str) -> bytes:
        # validate before passing any pathname into adb/run-as
        if not re.fullmatch(r'OROM-\d+-\d+\.jpg', filename):
            raise ValueError('Unsafe captured media filename')
        return self.adb('exec-out', 'run-as', self.package, 'cat',
                        'files/OROM-qa-phone/media/' + filename)

    def run(self) -> None:
        cold = json.loads((self.output / 'before.json').read_text())
        self.record('Offline cold start opens neither LAN nor microphone',
                    cold.get('lan_state') == 'offline' and cold.get('microphone_active') is False)
        self.record('Cold start keeps handset pocketed', cold.get('phone_open') is False
                    and cold.get('phone_focus') is False)
        self.wait('phone-baseline')
        before_count = self.latest.get('phone_media_count')
        self.record('Gallery baseline is an observed count', type(before_count) is int and before_count >= 0)
        self.focus_phone('phone')
        self.screenshot('phone-home')
        self.tap('maps')
        self.wait('phone-maps', lambda state: state.get('phone_app') == 'maps')
        self.record('Android touch opens actual world Maps', True)
        self.screenshot('phone-maps')
        self.tap('home')
        self.wait('phone-home-return', lambda state: state.get('phone_app') == '')
        self.tap('dock_camera')
        opened = self.wait('phone-camera-open', lambda state: state.get('phone_app') == 'camera')
        self.record('Android dock touch opens in-world camera', True)
        # The camera viewport, UI viewport and physical phone consume successive
        # draw results. A physics diagnostic can precede that first displayed
        # texture; wait for observed rendered frames, never an assumed FPS.
        if type(opened.get('rendered_frames')) is not int:
            raise ValueError('Native display frame evidence is missing')
        self.wait('phone-camera', lambda state: state.get('phone_app') == 'camera'
                  and state.get('rendered_frames', -1) >= opened['rendered_frames'] + 3)
        self.screenshot('phone-camera')
        preview = verify_live_preview((self.output / 'phone-camera.png').read_bytes(), self.latest)
        self.record('Actual Android screen shows live world preview before shutter', True, preview)
        self.tap('shutter')
        self.wait('phone-photograph', lambda state: state.get('phone_media_count') == before_count + 1)
        self.record('Real shutter touch adds one saved photograph', True)
        index = self.gallery_index()
        media = index.get('media', [])
        self.record('Gallery records the newly saved photograph', isinstance(media, list) and bool(media))
        item = media[0]
        data = self.photo_bytes(item.get('file', ''))
        self.photo = verify_photo(item, data)
        (self.output / 'phone-captured-world.jpg').write_bytes(data)
        (self.output / 'phone-gallery-before-restart.json').write_text(json.dumps(index, indent=2, ensure_ascii=False) + '\n')
        self.record('Saved camera JPEG contains rendered pixels', True, self.photo)
        self.tap('gallery')
        self.wait('phone-gallery', lambda state: state.get('phone_app') == 'gallery')
        self.record('Camera Gallery control opens actual saved media', True)
        self.screenshot('phone-gallery')
        self.tap('gallery_thumb')
        self.wait('phone-viewer', lambda state: state.get('phone_app') == 'gallery'
                  and state.get('phone_gallery_viewing') is True)
        self.record('Android thumbnail touch opens photograph viewer', True)
        self.screenshot('phone-viewer')
        self.replay('phone')
        self.wait('phone-pocketed', lambda state: state.get('phone_open') is False
                  and state.get('phone_focus') is False)
        self.record('Pocket action leaves Phone Focus', True)
        # Preserve gallery data, kill the native process and genuinely cold-start
        # again. No file is inserted into the app by this test.
        previous_pid = self.adb('shell', 'pidof', self.package).decode().strip()
        self.adb('shell', 'am', 'force-stop', self.package)
        self.adb('shell', 'run-as', self.package, 'rm', '-f', 'files/diagnostics.json')
        self.adb('shell', 'am', 'start', '-W', '-n', self.activity,
                 '--esa', 'command_line_params', '--,--android-test')
        restarted, first = wait_for_diagnostic(self.package, 120, startup=True)
        self.latest = restarted
        new_pid = self.adb('shell', 'pidof', self.package).decode().strip()
        self.record('Cold restart replaces the native Android process', bool(previous_pid) and bool(new_pid)
                    and previous_pid != new_pid)
        (self.output / 'phone-restart-first.json').write_text(json.dumps(first, indent=2) + '\n')
        (self.output / 'phone-restarted.json').write_text(json.dumps(restarted, indent=2) + '\n')
        self.record('Native restart retains saved media count', restarted.get('phone_media_count') == before_count + 1)
        self.record('Native restart remains offline with microphone closed', restarted.get('lan_state') == 'offline'
                    and restarted.get('microphone_active') is False)
        restored = self.gallery_index()
        self.record('Gallery index survives native process restart',
                    any(media.get('file') == item['file'] for media in restored.get('media', [])))
        restored_bytes = self.photo_bytes(item['file'])
        self.record('Original JPEG bytes survive restart unchanged', restored_bytes == data,
                    hashlib.sha256(restored_bytes).hexdigest())
        self.focus_phone('phone-reopened')
        self.tap('dock_gallery')
        self.wait('phone-gallery-restored', lambda state: state.get('phone_app') == 'gallery')
        self.tap('gallery_thumb')
        self.wait('phone-viewer-restored', lambda state: state.get('phone_app') == 'gallery'
                  and state.get('phone_gallery_viewing') is True)
        self.screenshot('phone-gallery-restored')
        self.record('Persisted Gallery reopens through real Android touch', True)
        self.replay('phone')
        self.wait('phone-final', lambda state: state.get('phone_open') is False
                  and state.get('phone_focus') is False)

    def report(self, error: str = '') -> None:
        if error:
            self.checks.append({'test': 'Android phone execution completed', 'passed': False, 'detail': error})
        result = {'passed': not error and bool(self.checks) and all(row['passed'] for row in self.checks),
                  'platform': 'Native Android x86_64 emulator', 'physical_galaxy_a35_test': False,
                  'performance_claim': None, 'input': 'Actual Android InputManager MotionEvents',
                  'scope': '3D Phone Focus, Maps, camera JPEG, Gallery, pocket and persistent native restart',
                  'voice_microphone_hardware_tested': False, 'checks': self.checks, 'photograph': self.photo}
        (self.output / 'android-phone-report.json').write_text(json.dumps(result, indent=2, ensure_ascii=False) + '\n')


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--package', default='com.orom.stillwaters')
    parser.add_argument('--activity', required=True)
    parser.add_argument('--width', required=True, type=int)
    parser.add_argument('--height', required=True, type=int)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    test = AndroidPhoneTest(args.output, args.package, args.activity, args.width, args.height)
    try:
        test.run()
    except (OSError, ValueError, AssertionError, TimeoutError, subprocess.SubprocessError) as error:
        test.report(str(error))
        try:
            test.screenshot('phone-failure')
        except (OSError, ValueError, subprocess.SubprocessError):
            pass
        print(f'OROM_ANDROID_PHONE_FAILED: {error}', file=sys.stderr)
        return 1
    test.report()
    print('OROM_ANDROID_PHONE_OK')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
