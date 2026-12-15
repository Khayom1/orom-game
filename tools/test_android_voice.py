#!/usr/bin/env python3
"""Exercise a real Android runtime microphone request and LAN call through UI.

The emulator runs without host audio. Silent PCM can verify native capture and
transport, never acoustic quality. A genuinely unavailable virtual input has a
separate result; it cannot produce the native-capture success marker.
"""
from __future__ import annotations

import argparse
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.android_phone_test import AndroidPhoneTest, projected_point, phone_focus_ready  # noqa: E402
from tools.check_android_metrics import parse_sample  # noqa: E402


def screen_point(sample: dict, x: float, y: float) -> tuple[float, float]:
    """Map UI pixels using three actual projections on the focused phone plane.

The Phone Focus camera is a child of the handset and normal to its glass. The
three points therefore define an affine transform. A fourth observed point
checks this geometry before any input is injected.
"""
    a = projected_point(sample, 'gallery')       # 78, 875
    b = projected_point(sample, 'shutter')       # 240, 875
    c = projected_point(sample, 'home')          # 240, 972
    ux = tuple((b[i] - a[i]) / 162 for i in (0, 1))
    uy = tuple((c[i] - b[i]) / 97 for i in (0, 1))

    def convert(px: float, py: float) -> tuple[float, float]:
        return tuple(a[i] + (px - 78) * ux[i] + (py - 875) * uy[i] for i in (0, 1))

    if math.dist(convert(70, 407), projected_point(sample, 'maps')) > 1.5:
        raise ValueError('Actual Phone Focus screen is not the expected plane')
    result = convert(x, y)
    if not all(math.isfinite(v) for v in result) or not (0 < result[0] < 1280 and 0 < result[1] < 720):
        raise ValueError('Requested phone touch lies outside the actual viewport')
    return result


def permission_button(xml: bytes, width: int, height: int) -> tuple[int, int, str] | None:
    """Find the actual Android microphone permission dialog's allow control."""
    root = ET.fromstring(xml)
    nodes = list(root.iter('node'))
    controllers = ('com.android.permissioncontroller', 'com.google.android.permissioncontroller')
    messages = [node.get('text', '') for node in nodes
                if node.get('package') in controllers and
                node.get('resource-id', '').endswith('/permission_message')]
    # The disposable API 35 guest is English. Refuse to tap a different runtime
    # permission (or arbitrary similarly named game control).
    if not any('record audio' in text.lower() or 'microphone' in text.lower() for text in messages):
        return None
    for suffix in ('/permission_allow_foreground_only_button', '/permission_allow_button'):
        for node in nodes:
            if (node.get('package') not in controllers or not node.get('resource-id', '').endswith(suffix)
                    or node.get('enabled') != 'true' or node.get('clickable') != 'true'):
                continue
            match = re.fullmatch(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds', ''))
            if not match:
                raise ValueError('Permission button has invalid actual screen bounds')
            left, top, right, bottom = map(int, match.groups())
            if not (0 <= left < right <= width and 0 <= top < bottom <= height):
                raise ValueError('Permission button is outside the Android display')
            return (left + right) // 2, (top + bottom) // 2, node.get('resource-id', '')
    return None


def cellular_isolation(registry: str, connectivity: str, airplane: str) -> dict:
    """Prove live radio/path isolation; a legacy preference is not this state.

    Section names and constants follow AOSP android-15.0.0_r1's
    TelephonyRegistry.dump, ConnectivityService.doDump/dumpNetworks,
    TelephonyManager and ServiceState. Historical logs and pending network
    requests are deliberately outside the observed current state.
    """
    if airplane != '1':
        raise ValueError('Airplane mode is not enabled')

    def section(text: str, start: str, end: str) -> str:
        match = re.search(r'^\s*' + re.escape(start) + r'\s*$([\s\S]*?)^\s*'
                          + re.escape(end) + r'\s*$', text, re.MULTILINE)
        if match is None:
            raise ValueError('Missing complete current-state section: ' + start)
        return match.group(1)

    current = section(registry, 'last known state:', 'local logs:')
    matches = list(re.finditer(r'^\s*Phone Id=(\d+)\s*$', current, re.MULTILINE))
    if not matches:
        raise ValueError('No observed modem state in TelephonyRegistry')
    radio = re.findall(r'^\s*mRadioPowerState=(-?\d+)\s*$', current, re.MULTILINE)
    radio_off = len(radio) == 1 and radio[0] == '0'
    phones = []
    for index, match in enumerate(matches):
        block = current[match.end():matches[index + 1].start() if index + 1 < len(matches) else len(current)]
        data = re.findall(r'^\s*mDataConnectionState=(-?\d+)\s*$', block, re.MULTILINE)
        if len(data) != 1 or data[0] not in ('-1', '0'):
            raise ValueError(f'Phone {match.group(1)} has active or unobserved cellular data: {data}')
        service = re.search(r'^\s*mServiceState=(.*)$', block, re.MULTILINE)
        voice_reg = re.search(r'\bmVoiceRegState=3\(POWER_OFF\)', service.group(1)) if service else None
        data_reg = re.search(r'\bmDataRegState=3\(POWER_OFF\)', service.group(1)) if service else None
        registration_off = bool(voice_reg and data_reg)
        # DATA_UNKNOWN is the documented initial/no-connection value. It is
        # never sufficient by itself: require positively observed power-off.
        # The registry's scalar radio field cannot prove every modem in a
        # multi-modem guest, so that case requires each modem's service state.
        if not registration_off and not (len(matches) == 1 and radio_off):
            raise ValueError(f'Phone {match.group(1)} lacks positive radio power-off evidence')
        phones.append({'phone_id': int(match.group(1)), 'data_connection_state': int(data[0]),
                       'power_off_source': 'voice_and_data_registration' if registration_off else 'radio_power_state'})
    networks = section(connectivity, 'Current Networks:', 'Status for known UIDs:')
    agents = [line.strip() for line in networks.splitlines() if line.lstrip().startswith('NetworkAgentInfo{')]
    if networks.strip() and not agents:
        raise ValueError('Current Networks is nonempty but contains no recognized network agents')
    transports = []
    for agent in agents:
        match = re.search(r'\bnc\{.*?\bTransports:\s*([A-Z_]+(?:[|&][A-Z_]+)*)', agent)
        if match is None:
            raise ValueError('Current network agent has unobserved transport capabilities')
        values = re.split(r'[|&]', match.group(1))
        if 'CELLULAR' in values:
            raise ValueError('A current cellular network agent is still present')
        transports.append(values)
    return {'airplane_mode': True, 'modems': phones, 'radio_power_state': radio,
            'current_network_transports': transports, 'cellular_agent_present': False,
            'evidence': 'TelephonyRegistry current modem state + ConnectivityService current agents'}


def voice_runtime_errors(logcat: str) -> list[str]:
    """Reject native engine errors, including ones with no SCRIPT ERROR prefix.

    ce1cf9a emitted three ordinary E/godot errors during application resume:
    add_child while the child list was locked, playback outside the scene tree,
    and inactive playback. None is evidence of an unavailable microphone.
    Backtraces remain in the raw artifact; every error-level engine line fails.
    """
    faults = []
    for line in logcat.splitlines():
        engine_error = re.search(r'\s[EF]\s+godot\s*:', line, re.IGNORECASE)
        engine_message = re.search(r'\sgodot\s*:\s*(?:ERROR:|SCRIPT ERROR:|Parse Error:)', line, re.IGNORECASE)
        fatal = re.search(r'FATAL EXCEPTION|Fatal signal|SCRIPT ERROR|Shader compilation failed|'
                          r'QueuePresentKHR failed|Couldn.t present to Vulkan queue|ANR in com\.orom', line)
        if engine_error or engine_message or fatal:
            faults.append(line)
    return faults


def unavailable_capture_reason(sample: dict, logcat: str) -> str:
    """Accept only directly observed unavailable-driver evidence.

    A translated UI failure, a -no-audio emulator flag, no PCM, or even a
    running player with no capture frames cannot establish a hardware cause.
    Real-driver failures remain failures until their native cause is known.
    """
    faults = voice_runtime_errors(logcat)
    if faults:
        raise AssertionError('Android voice emitted a Godot/runtime error: ' + faults[0])
    if (sample.get('audio_driver') == 'Dummy'
            and sample.get('lan_voice_available') is False
            and sample.get('microphone_active') is False
            and sample.get('microphone_player_playing') is False
            and sample.get('microphone_capture_available') is False
            and sample.get('lan_microphone_requested') is False
            and sample.get('microphone_capture_pushed_frames') == 0
            and sample.get('lan_voice_sent_packets') == 0):
        return 'Observed Dummy audio driver has no native capture capability'
    observation = {key: value for key, value in sample.items()
                   if key.startswith(('lan_', 'microphone_')) or key == 'audio_driver'}
    raise AssertionError('Native capture failed without proven unavailable-driver evidence: '
                         + json.dumps(observation, ensure_ascii=False))


def peer_call_evidence(report: dict, index: int, state: str, minimum_packets: int = 0) -> bool:
    """Require the current call's state and bytes, never earlier sticky flags."""
    calls = report.get('calls')
    if not isinstance(calls, list) or len(calls) != index or not isinstance(calls[-1], dict):
        return False
    call = calls[-1]
    packets = call.get('received_packets')
    if not isinstance(packets, int) or packets < minimum_packets or state not in ('active', 'ended'):
        return False
    return (report.get('incoming_calls') == index and report.get('active_calls') == index
            and report.get('ended_calls') == (index if state == 'ended' else index - 1)
            and report.get('call_state') == state and call.get('index') == index
            and call.get('active') is True and call.get('ended') is (state == 'ended')
            and call.get('peer') == report.get('source_peer') and int(call.get('peer', 0)) > 0
            and call.get('received_bytes') == packets * 440
            and report.get('received_packets') == call.get('packets_at_start', -1) + packets
            and (state != 'ended' or call.get('packets_at_end') == report.get('received_packets')))


class AndroidVoiceTest(AndroidPhoneTest):
    def __init__(self, output: Path, package: str, activity: str, width: int, height: int, godot: str):
        super().__init__(output, package, activity, width, height)
        self.godot = godot
        self.deadline = time.monotonic() + 200
        self.peer: subprocess.Popen | None = None
        self.peer_log = None
        self.peer_report: dict = {}
        self.capture_status = 'not_tested'
        self.native_calls_verified = 0
        self.unavailable_reason = ''
        self.permission_clicked = False
        self.wifi_enabled = False
        self.timeline: list[dict] = []
        self.started = time.monotonic()
        self.clean_restored = False
        self.network_observation: dict = {}
        self.focus_restore_events: list[dict] = []
        self.log_process: subprocess.Popen | None = None
        self.log_output = None
        self.log_error_output = None
        self.log_begin = 'orom-native-voice-' + str(time.monotonic_ns())
        self.log_started = False
        self.runtime_errors: list[str] = []

    def start_runtime_log(self) -> None:
        # Keep the whole phase, including permission UI and a changed PID after
        # cold restart. Do not clear the earlier offline/phone logcat evidence.
        self.log_output = (self.output / 'voice-logcat.txt').open('wb')
        self.log_error_output = (self.output / 'voice-logcat-stderr.txt').open('wb')
        self.log_process = subprocess.Popen(['adb', 'logcat', '-v', 'threadtime', '-T', '1'],
                                            stdin=subprocess.DEVNULL, stdout=self.log_output,
                                            stderr=self.log_error_output)
        self.log_boundary(self.log_begin, repeat_until_observed=True)
        self.log_started = True

    def log_boundary(self, marker: str, repeat_until_observed: bool = False) -> str:
        # The real Android log service acknowledges the boundary; absence of
        # the collector is a test failure, never evidence of an error-free run.
        self.adb('shell', 'log', '-p', 'i', '-t', 'OROMVoiceQA', marker, timeout=5)
        deadline = min(time.monotonic() + 4, self.deadline)
        retry_at = time.monotonic() + .25
        while time.monotonic() < deadline:
            if self.log_process is None or self.log_process.poll() is not None:
                raise AssertionError('Continuous Android voice logcat collector exited unexpectedly')
            text = (self.output / 'voice-logcat.txt').read_text(errors='replace')
            if marker in text:
                return text
            if repeat_until_observed and time.monotonic() >= retry_at:
                # At startup adb logcat may attach after the first shell marker
                # has left its one-line history. Repeat only this handshake;
                # no game action begins until a real marker is collected.
                self.adb('shell', 'log', '-p', 'i', '-t', 'OROMVoiceQA', marker, timeout=5)
                retry_at = time.monotonic() + .25
            time.sleep(.08)
        raise TimeoutError('Continuous Android voice logcat did not observe boundary ' + marker)

    def observe_runtime_log(self, context: str) -> str:
        text = self.log_boundary(self.log_begin + '-' + context)
        if not self.log_started or self.log_begin not in text:
            raise AssertionError('Android voice logcat start was not observed')
        phase = text.split(self.log_begin, 1)[1]
        self.runtime_errors = voice_runtime_errors(phase)
        if self.runtime_errors:
            self.record('Android voice phase has no Godot/runtime errors', False,
                        {'context': context, 'errors': self.runtime_errors[:30]})
        return phase

    def stop_runtime_log(self) -> str:
        collector_failure = ''
        if self.log_process is not None:
            if self.log_process.poll() is not None:
                collector_failure = 'Continuous Android voice logcat collector exited before cleanup'
            else:
                self.log_process.terminate()
                try:
                    self.log_process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    self.log_process.kill()
                    self.log_process.wait(timeout=1)
        for stream in (self.log_output, self.log_error_output):
            if stream is not None and not stream.closed:
                stream.close()
        path = self.output / 'voice-logcat.txt'
        text = path.read_text(errors='replace') if path.exists() else ''
        if not self.log_started or self.log_begin not in text:
            return collector_failure or 'Complete Android voice logcat was not captured'
        self.runtime_errors = voice_runtime_errors(text.split(self.log_begin, 1)[1])
        if self.runtime_errors:
            return 'Android voice emitted a Godot/runtime error: ' + self.runtime_errors[0]
        return collector_failure

    def remaining(self) -> float:
        left = self.deadline - time.monotonic()
        if left <= 0:
            raise TimeoutError('Android voice QA reached its 200-second bound')
        return left

    def adb(self, *args: str, timeout: int = 25) -> bytes:
        return subprocess.run(['adb', *args], check=True, capture_output=True,
                              timeout=min(timeout, self.remaining())).stdout

    def wait(self, name: str, predicate=lambda _: True, timeout: int = 25, fresh: bool = True) -> dict:
        sample = super().wait(name, predicate, min(timeout, max(1, int(self.remaining()))), fresh)
        self.timeline.append({'event': name, 'elapsed_seconds': round(time.monotonic() - self.started, 3),
                              **{key: value for key, value in sample.items()
                                 if key.startswith(('lan_', 'microphone_')) or key in ('phone_open', 'phone_focus', 'audio_driver')}})
        return sample

    def ui_tap(self, x: float, y: float) -> None:
        self.replay('tap', *screen_point(self.latest, x, y))

    def peer_state(self) -> dict:
        self.peer_report = json.loads((self.output / 'voice-peer.json').read_text())
        return self.peer_report

    def peer_wait(self, predicate, timeout: float = 10) -> dict:
        deadline = min(time.monotonic() + timeout, self.deadline)
        error = 'No host evidence yet'
        while time.monotonic() < deadline:
            try:
                report = self.peer_state()
                if predicate(report):
                    return report
                error = str(report)
            except (OSError, ValueError) as cause:
                error = str(cause)
            if self.peer is not None and self.peer.poll() is not None:
                break
            time.sleep(.15)
        raise TimeoutError('Real LAN peer did not reach expected state: ' + error)

    def start_peer(self, userdata: Path) -> None:
        target = self.output / 'voice-peer.json'
        for file in (target, Path(str(target) + '.stop')):
            file.unlink(missing_ok=True)
        self.peer_log = (self.output / 'voice-peer.log').open('w')
        environment = os.environ.copy()
        environment['XDG_DATA_HOME'] = str(userdata)
        self.peer = subprocess.Popen([self.godot, '--headless', '--path', str(ROOT), '--script',
                                      'res://qa/android_voice_peer.gd', '--', str(target.resolve())],
                                     cwd=ROOT, env=environment, stdout=self.peer_log, stderr=subprocess.STDOUT)
        report = self.peer_wait(lambda state: state.get('ready') is True)
        self.record('Actual callee binds the production LAN RPC path',
                    report.get('rpc_path') == '/root/StillWaters/WorldSystems/LAN'
                    and report.get('synthetic_audio_sent') is False)

    def accept_permission(self) -> None:
        deadline = min(time.monotonic() + 22, self.deadline)
        last_error = 'Microphone permission dialog not yet present'
        while time.monotonic() < deadline:
            try:
                self.adb('shell', 'uiautomator', 'dump', '--compressed', '/sdcard/orom-microphone-permission.xml', timeout=8)
                xml = self.adb('exec-out', 'cat', '/sdcard/orom-microphone-permission.xml', timeout=5)
                (self.output / 'microphone-permission.xml').write_bytes(xml)
                target = permission_button(xml, self.width, self.height)
                if target is not None:
                    self.screenshot('microphone-permission')
                    self.adb('shell', 'input', 'tap', str(target[0]), str(target[1]))
                    self.permission_clicked = True
                    self.record('Actual Android microphone permission is accepted with a native tap', True,
                                {'resource_id': target[2], 'actual_pixel': target[:2]})
                    return
                last_error = 'Current Android hierarchy is not a microphone permission dialog'
            except (OSError, ValueError, ET.ParseError, subprocess.SubprocessError) as cause:
                last_error = str(cause)
            time.sleep(.35)
        raise TimeoutError(last_error)

    def verify_cellular_isolation(self) -> None:
        # svc data uses the telephony service. Its effective state can differ
        # from the legacy global mobile_data setting (including subscription
        # variants). Preserve raw evidence before assertions, then observe the
        # actual modem and network agents. No setting is rewritten to pass QA.
        deadline = min(time.monotonic() + 12, self.deadline)
        attempt = 0
        failure = 'No live network observation'
        while time.monotonic() < deadline:
            raw = {}
            for name, command in (
                ('global-settings', ('shell', 'settings', 'list', 'global')),
                ('telephony-registry', ('shell', 'dumpsys', 'telephony.registry')),
                ('connectivity', ('shell', 'dumpsys', 'connectivity')),
            ):
                raw[name] = self.adb(*command, timeout=6).decode(errors='replace')
                (self.output / f'network-{attempt}-{name}.txt').write_text(raw[name])
            if attempt == 0:
                # Extra native telephony policy detail for diagnosis, separate
                # from the current radio/path proof used by the gate.
                phone = self.adb('shell', 'dumpsys', 'phone', timeout=6).decode(errors='replace')
                (self.output / 'network-phone.txt').write_text(phone)
            settings = dict(line.split('=', 1) for line in raw['global-settings'].splitlines() if '=' in line)
            self.network_observation = {'legacy_mobile_data': settings.get('mobile_data'),
                                        'mobile_data_preferences': {key: value for key, value in settings.items()
                                                                    if re.fullmatch(r'mobile_data\d*', key)},
                                        'airplane_mode_on': settings.get('airplane_mode_on'),
                                        'wifi_on': settings.get('wifi_on'), 'attempt': attempt}
            try:
                self.network_observation['effective_state'] = cellular_isolation(
                    raw['telephony-registry'], raw['connectivity'], settings.get('airplane_mode_on', ''))
            except ValueError as cause:
                failure = str(cause)
                self.network_observation['error'] = failure
                (self.output / f'network-{attempt}-observation.json').write_text(
                    json.dumps(self.network_observation, indent=2) + '\n')
                attempt += 1
                time.sleep(.4)
                continue
            (self.output / f'network-{attempt}-observation.json').write_text(
                json.dumps(self.network_observation, indent=2) + '\n')
            self.record('Cellular radio and current network path remain isolated during local Wi-Fi',
                        True, self.network_observation)
            return
        self.record('Cellular radio and current network path remain isolated during local Wi-Fi',
                    False, {'error': failure, 'observation': self.network_observation})

    def ensure_phone_focus(self, context: str) -> None:
        # ProductWorld intentionally leaves Phone Focus when Android takes
        # application focus (including its permission dialog). Return through
        # the player's actual camera control, without pocketing/reopening the
        # phone, invoking game methods, or changing microphone/call intent.
        if phone_focus_ready(self.latest):
            self.focus_restore_events.append({'context': context, 'needed': False, 'camera_taps': 0})
            return
        self.record(context + ': Android retained the open handset', self.latest.get('phone_open') is True)
        observation = {'context': context, 'needed': True, 'camera_taps': 0, 'restored': False}
        self.focus_restore_events.append(observation)
        observation['camera_taps'] = self.reach_phone_focus(context + '-refocus')
        observation['restored'] = phone_focus_ready(self.latest)
        self.record(context + ': actual camera HUD returns to Phone Focus', observation['restored'], observation)
        drawn = self.latest.get('rendered_frames', -1)
        self.wait(context + '-focus-ready', lambda state: phone_focus_ready(state)
                  and state.get('rendered_frames', -1) > drawn
                  and 'home' in state.get('phone_touch_points', {}), timeout=30)

    def run(self, userdata: Path) -> None:
        baseline = self.wait('voice-baseline')
        self.record('Voice QA starts after offline phone validation with microphone closed',
                    baseline.get('lan_state') == 'offline' and baseline.get('microphone_active') is False
                    and baseline.get('microphone_capture_available') is False
                    and baseline.get('microphone_player_playing') is False)
        self.record('Fresh Android install has not granted microphone permission implicitly',
                    baseline.get('microphone_permission_granted') is False)
        self.start_peer(userdata)
        self.adb('shell', 'svc', 'data', 'disable')
        self.adb('shell', 'svc', 'wifi', 'enable')
        self.wifi_enabled = True
        # Airplane mode remains enabled; only the local emulator Wi-Fi link is
        # used. The service rejects DNS/public addresses and this literal maps
        # solely to the CI host, which listens on a real ENet socket.
        self.verify_cellular_isolation()
        self.focus_phone('voice-phone')
        self.tap('home')
        self.wait('voice-home', lambda state: state.get('phone_app') == '')
        self.ui_tap(184, 547)  # Home Settings icon, through the real 3D glass.
        self.wait('voice-settings', lambda state: state.get('phone_app') == 'settings')
        self.ui_tap(230, 820)  # Visible IP LineEdit in the Settings scroll view.
        self.adb('shell', 'input', 'text', '10.0.2.2')
        ime = self.adb('shell', 'dumpsys', 'input_method').decode(errors='replace')
        (self.output / 'input-method.txt').write_text(ime)
        if re.search(r'(?:mInputShown|mIsInputViewShown)\s*=\s*true', ime):
            self.adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
        self.wait('voice-address-entered', lambda state: state.get('phone_app') == 'settings')
        self.screenshot('voice-join-address')
        self.ui_tap(230, 892)  # Actual Join button; no service method shortcut.
        self.wait('voice-joined', lambda state: state.get('lan_state') == 'connected', timeout=22)
        self.record('Phone Settings joins the real Linux callee over private LAN', True)
        self.tap('home')
        self.wait('voice-home-joined', lambda state: state.get('phone_app') == '')
        self.ui_tap(70, 547)
        contacts = self.wait('voice-contacts', lambda state: state.get('phone_app') == 'contacts')
        self.screenshot('voice-contacts')
        self.ui_tap(238.5, 233.5)  # First live contact's actual Call button.
        if contacts.get('lan_voice_available') is True:
            self.accept_permission()
            self.wait('voice-permission-granted', lambda state: state.get('microphone_permission_granted') is True,
                      timeout=20)
            self.record('Android reports RECORD_AUDIO granted after the system dialog tap', True)
            self.ensure_phone_focus('voice-permission-return')
        active = self.wait('voice-active', lambda state: state.get('lan_call_state') == 'active', timeout=20)
        self.peer_wait(lambda state: peer_call_evidence(state, 1, 'active'))
        self.record('Real outgoing UI call is accepted by the independent ENet peer', True)
        self.screenshot('voice-active')
        if contacts.get('lan_voice_available') is not True:
            self.unavailable_reason = unavailable_capture_reason(active, self.observe_runtime_log('driver-unavailable'))
            self.capture_status = 'unavailable'
        else:
            try:
                captured = self.wait('voice-native-pcm', lambda state:
                                    state.get('microphone_active') is True
                                    and state.get('microphone_player_playing') is True
                                    and state.get('microphone_capture_available') is True
                                    and state.get('microphone_capture_pushed_frames', 0) > 0
                                    and state.get('lan_voice_sent_packets', 0) >= 10, timeout=14)
            except TimeoutError:
                observed = self.wait('voice-capture-observation', timeout=5, fresh=False)
                self.unavailable_reason = unavailable_capture_reason(observed, self.observe_runtime_log('capture-timeout'))
                self.capture_status = 'unavailable'
            else:
                self.observe_runtime_log('native-capture')
                peer = self.peer_wait(lambda state: peer_call_evidence(state, 1, 'active', 10))
                self.record('Actual Android AudioStreamMicrophone playback opens native input',
                            captured.get('microphone_player_playing') is True
                            and captured.get('microphone_capture_pushed_frames', 0) > 0,
                            {'capture_pushed_frames': captured.get('microphone_capture_pushed_frames'),
                             'capture_discarded_frames': captured.get('microphone_capture_discarded_frames'),
                             'audio_driver': captured.get('audio_driver')})
                self.record('Native Android capture produces PCM received by the real LAN peer',
                            peer.get('received_bytes', 0) == peer.get('received_packets', 0) * 440
                            and peer.get('invalid_packets') == 0,
                            {'packets': peer.get('received_packets'), 'bytes': peer.get('received_bytes'),
                             'silence_only': peer.get('silence_only'), 'acoustic_quality_tested': False})
                self.capture_status = 'verified_virtual_native_input'
                self.native_calls_verified = 1
        self.wait('voice-before-hangup', lambda state: state.get('phone_app') == 'phone'
                  and state.get('lan_call_state') == 'active')
        self.ensure_phone_focus('voice-hangup-controls')
        self.ui_tap(231, 576)
        stopped = self.wait('voice-hung-up', lambda state: state.get('lan_call_state') == 'ended'
                            and state.get('microphone_active') is False
                            and state.get('microphone_player_playing') is False
                            and state.get('microphone_capture_available') is False
                            and state.get('lan_microphone_requested') is False)
        self.record('Actual phone Hangup closes native playback, capture and microphone intent', True)
        self.peer_wait(lambda state: peer_call_evidence(state, 1, 'ended')
                       and state.get('ended_elapsed_ms', 0) >= 1100)
        stable = self.wait('voice-hangup-stable')
        peer = self.peer_state()
        self.record('No voice packets continue after Hangup',
                    stable.get('lan_voice_sent_packets') == stopped.get('lan_voice_sent_packets')
                    and peer.get('received_packets') == peer.get('packets_at_end')
                    and peer.get('invalid_packets') == 0)
        self.screenshot('voice-hung-up')
        self.second_call(stable, peer)
        self.replay('phone')
        self.wait('voice-pocketed', lambda state: state.get('phone_open') is False)
        self.stop_peer()
        self.restore_offline()
        self.observe_runtime_log('completed')
        self.record('Android voice phase and offline restart have no Godot/runtime errors', True)

    def second_call(self, previous: dict, previous_peer: dict) -> None:
        # A second actual UI call proves that Hangup released the native input
        # so the retained-permission path can open it again. First-call totals
        # or sticky incoming/active flags cannot satisfy this fresh proof.
        sent_at_start = int(previous['lan_voice_sent_packets'])
        received_at_start = int(previous_peer['received_packets'])
        self.ensure_phone_focus('voice-second-call-controls')
        self.tap('home')
        self.wait('voice-second-home', lambda state: state.get('phone_app') == '')
        self.ui_tap(70, 547)
        self.wait('voice-second-contacts', lambda state: state.get('phone_app') == 'contacts')
        self.ui_tap(238.5, 233.5)
        active = self.wait('voice-second-active', lambda state: state.get('lan_call_state') == 'active', timeout=20)
        self.peer_wait(lambda state: peer_call_evidence(state, 2, 'active'))
        self.record('Second explicit UI call creates a distinct accepted call at the callee', True)
        if self.capture_status == 'verified_virtual_native_input':
            self.record('Second call retains the permission granted by the first system dialog',
                        previous.get('microphone_permission_granted') is True
                        and active.get('microphone_permission_granted') is True)
            captured = self.wait('voice-second-native-pcm', lambda state:
                                 state.get('microphone_active') is True
                                 and state.get('microphone_player_playing') is True
                                 and state.get('microphone_capture_available') is True
                                 and state.get('microphone_capture_pushed_frames', 0) > 0
                                 and state.get('lan_voice_sent_packets', 0) >= sent_at_start + 10, timeout=14)
            self.observe_runtime_log('second-native-capture')
            peer = self.peer_wait(lambda state: peer_call_evidence(state, 2, 'active', 10)
                                  and state.get('received_packets', 0) >= received_at_start + 10)
            self.record('Second call reopens native capture and delivers new PCM to Linux',
                        peer.get('invalid_packets') == 0,
                        {'capture_pushed_frames': captured.get('microphone_capture_pushed_frames'),
                         'capture_discarded_frames': captured.get('microphone_capture_discarded_frames'),
                         'additional_sent_packets': captured['lan_voice_sent_packets'] - sent_at_start,
                         'additional_received_packets': peer['received_packets'] - received_at_start,
                         'call': peer['calls'][-1], 'audio_driver': captured.get('audio_driver'),
                         'acoustic_quality_tested': False})
            self.native_calls_verified = 2
        else:
            unavailable_capture_reason(active, self.observe_runtime_log('second-driver-unavailable'))
        self.screenshot('voice-second-active')
        self.wait('voice-second-before-hangup', lambda state: state.get('phone_app') == 'phone'
                  and state.get('lan_call_state') == 'active')
        self.ensure_phone_focus('voice-second-hangup-controls')
        self.ui_tap(231, 576)
        stopped = self.wait('voice-second-hung-up', lambda state: state.get('lan_call_state') == 'ended'
                            and state.get('microphone_active') is False
                            and state.get('microphone_player_playing') is False
                            and state.get('microphone_capture_available') is False
                            and state.get('lan_microphone_requested') is False)
        self.peer_wait(lambda state: peer_call_evidence(state, 2, 'ended')
                       and state.get('ended_elapsed_ms', 0) >= 1100)
        stable = self.wait('voice-second-hangup-stable')
        peer = self.peer_state()
        self.record('Second Hangup closes capture and leaves a silent packet tail',
                    stable['lan_voice_sent_packets'] == stopped['lan_voice_sent_packets']
                    and peer_call_evidence(peer, 2, 'ended')
                    and peer.get('received_packets') == peer.get('packets_at_end')
                    and peer.get('invalid_packets') == 0)
        self.screenshot('voice-second-hung-up')

    def stop_peer(self) -> None:
        if self.peer is not None and self.peer.poll() is None:
            (self.output / 'voice-peer.json.stop').write_text('finished\n')
            self.peer.wait(timeout=min(5, self.remaining()))
        if self.peer_log is not None and not self.peer_log.closed:
            self.peer_log.close()
        if self.peer is not None:
            report = self.peer_state()
            log = (self.output / 'voice-peer.log').read_text()
            self.record('Independent callee finishes accepted-call and hangup validation cleanly',
                        self.peer.returncode == 0 and report.get('finished') is True
                        and not report.get('failure')
                        and report.get('incoming_calls') == 2 and report.get('active_calls') == 2
                        and report.get('ended_calls') == 2
                        and not any(marker in log for marker in ('SCRIPT ERROR', 'Parse Error', 'ERROR:')))

    def restore_offline(self) -> None:
        # A real lifecycle restart also proves no capture resumes after hangup.
        # Only the disposable diagnostics cache is removed; saved game/media is
        # retained, and no app preference or gameplay file is injected.
        self.adb('shell', 'am', 'force-stop', self.package)
        self.adb('shell', 'svc', 'wifi', 'disable')
        self.wifi_enabled = False
        self.adb('shell', 'run-as', self.package, 'rm', '-f', 'files/diagnostics.json')
        self.latest = None
        self.adb('shell', 'am', 'start', '-W', '-n', self.activity,
                 '--esa', 'command_line_params', '--,--android-test')
        self.wait('voice-offline-first', timeout=45)
        final = self.wait('voice-offline-restored', lambda state: state.get('lan_state') == 'offline'
                          and state.get('phone_open') is False
                          and state.get('microphone_active') is False
                          and state.get('microphone_capture_available') is False
                          and state.get('microphone_player_playing') is False, timeout=20)
        self.record('Offline cold restart stays silent with no LAN socket or microphone', True,
                    {'physics_frames': final['physics_frames'], 'permission_retained': final.get('microphone_permission_granted')})
        self.record('Local Wi-Fi is disabled again after the isolated voice phase',
                    self.adb('shell', 'settings', 'get', 'global', 'wifi_on').decode().strip() == '0')
        self.clean_restored = True

    def cleanup(self) -> None:
        # Cleanup must also run after a failed platform observation; never leave
        # a test microphone/call running merely because a check timed out.
        for command in (['adb', 'shell', 'am', 'force-stop', self.package] if not self.clean_restored else [],
                        ['adb', 'shell', 'svc', 'wifi', 'disable']):
            if command:
                try:
                    subprocess.run(command, check=True, capture_output=True, timeout=8)
                except (OSError, subprocess.SubprocessError):
                    pass
        if self.peer is not None and self.peer.poll() is None:
            self.peer.terminate()
            try:
                self.peer.wait(timeout=4)
            except subprocess.TimeoutExpired:
                self.peer.kill()
                self.peer.wait(timeout=2)
        if self.peer_log is not None and not self.peer_log.closed:
            self.peer_log.close()
        try:
            self.peer_state()
        except (OSError, ValueError):
            pass

    def report(self, error: str = '') -> None:
        result = {'passed': not error and bool(self.checks) and all(row['passed'] for row in self.checks),
                  'platform': 'Native Android x86_64 emulator with -no-audio; independent Linux ENet callee',
                  'input': 'Real Android MotionEvents, KeyEvents and actual runtime permission dialog',
                  'capture_status': self.capture_status, 'unavailable_reason': self.unavailable_reason,
                  'native_capture_verified': self.capture_status == 'verified_virtual_native_input',
                  'native_calls_verified': self.native_calls_verified,
                  'native_capture_restart_verified': self.native_calls_verified == 2,
                  'permission_dialog_tapped': self.permission_clicked,
                  'focus_restore_events': self.focus_restore_events,
                  'physical_microphone_tested': False, 'acoustic_quality_tested': False,
                  'physical_galaxy_a35_test': False, 'synthetic_voice_injected': False,
                  'offline_restored': self.clean_restored, 'error': error,
                  'runtime_log_captured': self.log_started,
                  'runtime_errors': self.runtime_errors,
                  'network_observation': self.network_observation,
                  'elapsed_seconds': round(time.monotonic() - self.started, 3),
                  'checks': self.checks, 'timeline': self.timeline, 'callee': self.peer_report}
        (self.output / 'android-voice-report.json').write_text(json.dumps(result, indent=2, ensure_ascii=False) + '\n')


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--package', default='com.orom.stillwaters')
    parser.add_argument('--activity', required=True)
    parser.add_argument('--width', required=True, type=int)
    parser.add_argument('--height', required=True, type=int)
    parser.add_argument('--godot', default=os.environ.get('OROM_GODOT', 'godot'))
    args = parser.parse_args()
    args.output = args.output.resolve()
    args.output.mkdir(parents=True, exist_ok=True)
    test = AndroidVoiceTest(args.output, args.package, args.activity, args.width, args.height, args.godot)
    error = ''
    with tempfile.TemporaryDirectory(prefix='orom-native-voice-') as userdata:
        try:
            test.start_runtime_log()
            test.run(Path(userdata))
        except (OSError, ValueError, ET.ParseError, AssertionError, TimeoutError, subprocess.SubprocessError) as cause:
            error = str(cause)
            try:
                test.screenshot('voice-failure')
            except (OSError, ValueError, TimeoutError, subprocess.SubprocessError):
                pass
            print('OROM_ANDROID_VOICE_FAILED: ' + error, file=sys.stderr, flush=True)
        finally:
            test.cleanup()
            try:
                log_error = test.stop_runtime_log()
            except (OSError, subprocess.SubprocessError) as cause:
                log_error = 'Could not finish Android voice runtime log: ' + str(cause)
            if log_error:
                if not error:
                    error = log_error
                    print('OROM_ANDROID_VOICE_FAILED: ' + error, file=sys.stderr, flush=True)
                elif log_error not in error:
                    error += '; ' + log_error
            test.report(error)
    if error:
        return 1
    print('OROM_ANDROID_VOICE_OK' if test.capture_status == 'verified_virtual_native_input'
          else 'OROM_ANDROID_VOICE_UNAVAILABLE: ' + test.unavailable_reason, flush=True)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
