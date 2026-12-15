"""Reject unsupported connectivity and capture claims in native voice QA.

These format fixtures follow AOSP android-15.0.0_r1 dump methods. They test the
parser only and are never presented as an actual Android connectivity result.
"""
from pathlib import Path
import tempfile
import time
import unittest
from unittest.mock import Mock

from tools.test_android_voice import AndroidVoiceTest, cellular_isolation, peer_call_evidence, unavailable_capture_reason, voice_runtime_errors


REGISTRY = """last known state:
  Phone Id=0
    mServiceState={mVoiceRegState=3(POWER_OFF), mDataRegState=3(POWER_OFF)}
    mDataConnectionState=0
    mIsDataEnabled=false
  mRadioPowerState=0
local logs:
  historical notifyDataConnectionState=2
listen logs:
registrations: count=1
"""
WIFI = """Current Networks:
  NetworkAgentInfo{network{101} ni{WIFI CONNECTED} nc{[ Transports: WIFI Capabilities: INTERNET&TRUSTED ]}}
    Requests:
      NetworkRequest [LISTEN Transports: CELLULAR|WIFI]
Status for known UIDs:
Network Requests:
  NetworkRequest [BACKGROUND_REQUEST Transports: CELLULAR]
"""

# Actual ce1cf9a Android failure headlines, preserved as a regression fixture.
# These ordinary engine errors did not contain the old SCRIPT ERROR marker.
RESUME_ERRORS = """12-15 05:16:02.110  4094  4114 E godot   : ERROR: Parent node is busy setting up children, `add_child()` failed. Consider using `add_child.call_deferred(child)` instead.
12-15 05:16:02.110  4094  4114 E godot   : ERROR: Playback can only happen when a node is inside the scene tree
12-15 05:16:02.110  4094  4114 E godot   : ERROR: Player is inactive. Call play() before requesting get_stream_playback().
"""


class NativeCaptureEvidenceTest(unittest.TestCase):
    def sample(self, **changes):
        sample = {'audio_driver': 'Dummy', 'lan_voice_available': False,
                  'microphone_active': False, 'microphone_player_playing': False,
                  'microphone_capture_available': False, 'lan_microphone_requested': False,
                  'microphone_capture_pushed_frames': 0, 'lan_voice_sent_packets': 0}
        return sample | changes

    def test_actual_android_resume_engine_errors_are_rejected(self):
        self.assertEqual(len(voice_runtime_errors(RESUME_ERRORS)), 3)
        with self.assertRaisesRegex(AssertionError, 'Godot/runtime error'):
            unavailable_capture_reason(self.sample(audio_driver='OpenSL ES', lan_voice_available=True,
                                                  lan_microphone_detail='Микрофон оғоз нашуд; дастгоҳи сабти овозро санҷед'),
                                       RESUME_ERRORS)

    def test_translated_failure_does_not_prove_device_unavailability(self):
        with self.assertRaisesRegex(AssertionError, 'without proven unavailable-driver evidence'):
            unavailable_capture_reason(self.sample(audio_driver='OpenSL ES', lan_voice_available=True,
                                                  lan_microphone_detail='Микрофон оғоз нашуд; дастгоҳи сабти овозро санҷед'), '')

    def test_observed_dummy_driver_and_consistent_closed_state(self):
        self.assertIn('Observed Dummy', unavailable_capture_reason(self.sample(), ''))

    def test_dummy_driver_cannot_mask_engine_error(self):
        with self.assertRaisesRegex(AssertionError, 'Godot/runtime error'):
            unavailable_capture_reason(self.sample(), RESUME_ERRORS)

    def test_service_flag_without_native_driver_evidence_is_rejected(self):
        for name in ('OpenSL ES', 'AAudio', '', None):
            with self.subTest(driver=name), self.assertRaises(AssertionError):
                unavailable_capture_reason(self.sample(audio_driver=name), '')

    def test_inconsistent_dummy_state_is_rejected(self):
        for key, value in (('lan_voice_available', True), ('microphone_active', True),
                           ('microphone_player_playing', True), ('microphone_capture_available', True),
                           ('lan_microphone_requested', True), ('microphone_capture_pushed_frames', 220),
                           ('lan_voice_sent_packets', 1)):
            with self.subTest(field=key), self.assertRaises(AssertionError):
                unavailable_capture_reason(self.sample(**{key: value}), '')

    def test_active_player_with_zero_buffers_has_no_proven_hardware_cause(self):
        with self.assertRaises(AssertionError):
            unavailable_capture_reason(self.sample(audio_driver='OpenSL ES', lan_voice_available=True,
                                                  microphone_active=True, microphone_player_playing=True,
                                                  microphone_capture_available=True, lan_microphone_requested=True), '')

    def test_positive_capture_frames_without_transport_is_a_failure(self):
        with self.assertRaises(AssertionError):
            unavailable_capture_reason(self.sample(audio_driver='OpenSL ES', lan_voice_available=True,
                                                  microphone_active=True, microphone_player_playing=True,
                                                  microphone_capture_available=True, lan_microphone_requested=True,
                                                  microphone_capture_pushed_frames=7680), '')

    def test_unknown_engine_error_priority_is_not_whitelisted(self):
        self.assertTrue(voice_runtime_errors('12-15 05:16:02.110 4094 4114 E godot : Unrecognized native failure'))
        self.assertTrue(voice_runtime_errors('12-15 05:16:02.110 4094 4114 I godot : ERROR: failure'))

    def test_engine_warning_and_other_process_error_are_not_engine_failures(self):
        text = ('12-15 05:16:02.110 4094 4114 W godot : Optional feature warning\n'
                '12-15 05:16:02.110 1332 1674 E UnrelatedService: Background task failed\n')
        self.assertEqual(voice_runtime_errors(text), [])

    def test_existing_script_and_native_crash_failures_remain_rejected(self):
        for message in ('SCRIPT ERROR: invalid method', 'FATAL EXCEPTION: main', 'Fatal signal 11',
                        'Shader compilation failed', 'QueuePresentKHR failed', 'ANR in com.orom.stillwaters'):
            with self.subTest(message=message):
                self.assertTrue(voice_runtime_errors('12-15 05:16:02.110 4094 4114 E AndroidRuntime: ' + message))

    def test_start_marker_retries_if_collector_attaches_after_first_write(self):
        # Simulate the concrete adb attachment race only. These file bytes are
        # a harness fixture, never reported as actual Android log evidence.
        with tempfile.TemporaryDirectory() as directory:
            test = AndroidVoiceTest(Path(directory), 'com.orom.stillwaters', 'activity', 1280, 720, 'godot')
            path = Path(directory) / 'voice-logcat.txt'
            path.write_text('12-15 05:16:02.110 1332 1674 I Other: newer history\n')
            test.log_process = Mock()
            test.log_process.poll.return_value = None
            writes = []

            def adb(*args, **kwargs):
                writes.append(args)
                if len(writes) >= 2:
                    path.write_text('12-15 05:16:02.500 4000 4000 I OROMVoiceQA: ' + test.log_begin + '\n')
                return b''

            test.adb = adb
            started = time.monotonic()
            text = test.log_boundary(test.log_begin, repeat_until_observed=True)
            self.assertIn(test.log_begin, text)
            self.assertEqual(len(writes), 2)
            self.assertLess(time.monotonic() - started, 2)


class RepeatedCallEvidenceTest(unittest.TestCase):
    def report(self, index=2, packets=10, ended=False):
        previous = {'index': 1, 'peer': 7, 'active': True, 'ended': True,
                    'received_packets': 20, 'received_bytes': 8800,
                    'packets_at_start': 0, 'packets_at_end': 20}
        start = 20 if index == 2 else 0
        current = {'index': index, 'peer': 7, 'active': True, 'ended': ended,
                   'received_packets': packets, 'received_bytes': packets * 440,
                   'packets_at_start': start, 'packets_at_end': start + packets if ended else -1}
        return {'incoming': True, 'active': True, 'ended': True,
                'incoming_calls': index, 'active_calls': index,
                'ended_calls': index if ended else index - 1,
                'call_state': 'ended' if ended else 'active', 'source_peer': 7,
                'received_packets': start + packets,
                'calls': [previous, current] if index == 2 else [current]}

    def test_first_call_sticky_flags_cannot_prove_second_call(self):
        self.assertFalse(peer_call_evidence(self.report(index=1), 2, 'active', 10))

    def test_old_total_packets_cannot_prove_new_native_capture(self):
        self.assertFalse(peer_call_evidence(self.report(packets=0), 2, 'active', 10))

    def test_distinct_second_call_with_ten_new_packets(self):
        self.assertTrue(peer_call_evidence(self.report(), 2, 'active', 10))

    def test_second_hangup_requires_its_own_end_and_packet_boundary(self):
        ended = self.report(ended=True)
        self.assertTrue(peer_call_evidence(ended, 2, 'ended', 10))
        ended['ended_calls'] = 1
        self.assertFalse(peer_call_evidence(ended, 2, 'ended', 10))
        ended['ended_calls'] = 2
        ended['calls'][-1]['packets_at_end'] = 20
        self.assertFalse(peer_call_evidence(ended, 2, 'ended', 10))


class CellularIsolationTest(unittest.TestCase):
    def test_wifi_agent_with_pending_cellular_requests(self):
        result = cellular_isolation(REGISTRY, WIFI, '1')
        self.assertEqual(result['current_network_transports'], [['WIFI']])
        self.assertFalse(result['cellular_agent_present'])

    def test_complete_empty_current_network_section(self):
        result = cellular_isolation(REGISTRY, 'Current Networks:\n\nStatus for known UIDs:\n', '1')
        self.assertEqual(result['current_network_transports'], [])

    def test_inactive_modem_requires_positive_power_off(self):
        result = cellular_isolation(REGISTRY.replace('mDataConnectionState=0', 'mDataConnectionState=-1'), WIFI, '1')
        self.assertEqual(result['modems'][0]['data_connection_state'], -1)

    def test_unknown_data_without_power_evidence_is_rejected(self):
        unknown = REGISTRY.replace('mDataConnectionState=0', 'mDataConnectionState=-1').replace('3(POWER_OFF)', '1(OUT_OF_SERVICE)').replace('mRadioPowerState=0', 'mRadioPowerState=2')
        with self.assertRaises(ValueError):
            cellular_isolation(unknown, WIFI, '1')

    def test_live_data_cannot_hide_behind_radio_off(self):
        for value in ('1', '2', '3', '4'):
            with self.subTest(value=value), self.assertRaises(ValueError):
                cellular_isolation(REGISTRY.replace('mDataConnectionState=0', 'mDataConnectionState=' + value), WIFI, '1')

    def test_live_radio_rejected(self):
        online = REGISTRY.replace('3(POWER_OFF)', '0(IN_SERVICE)').replace('mRadioPowerState=0', 'mRadioPowerState=1')
        with self.assertRaises(ValueError):
            cellular_isolation(online, WIFI, '1')

    def test_missing_current_data_not_replaced_by_history(self):
        missing = REGISTRY.replace('    mDataConnectionState=0\n', '').replace('historical notifyDataConnectionState=2', 'mDataConnectionState=0')
        with self.assertRaises(ValueError):
            cellular_isolation(missing, WIFI, '1')

    def test_current_cellular_agent_rejected(self):
        with self.assertRaises(ValueError):
            cellular_isolation(REGISTRY, WIFI.replace('Transports: WIFI Capabilities:', 'Transports: CELLULAR Capabilities:'), '1')

    def test_truncated_registry_rejected(self):
        with self.assertRaises(ValueError):
            cellular_isolation(REGISTRY.split('local logs:')[0], WIFI, '1')

    def test_unknown_nonempty_network_section_rejected(self):
        with self.assertRaises(ValueError):
            cellular_isolation(REGISTRY, 'Current Networks:\n  unknown format\nStatus for known UIDs:\n', '1')

    def test_missing_network_transport_rejected(self):
        with self.assertRaises(ValueError):
            cellular_isolation(REGISTRY, WIFI.replace('Transports: WIFI ', ''), '1')

    def test_airplane_mode_required(self):
        for value in ('0', '', 'null'):
            with self.subTest(value=value), self.assertRaises(ValueError):
                cellular_isolation(REGISTRY, WIFI, value)

    def test_second_active_modem_not_hidden_by_scalar_radio_field(self):
        two = REGISTRY.replace('  mRadioPowerState=0', '  Phone Id=1\n    mServiceState={mVoiceRegState=0(IN_SERVICE), mDataRegState=0(IN_SERVICE)}\n    mDataConnectionState=0\n  mRadioPowerState=0')
        with self.assertRaises(ValueError):
            cellular_isolation(two, WIFI, '1')


if __name__ == '__main__':
    unittest.main()
