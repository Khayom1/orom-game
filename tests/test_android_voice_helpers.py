"""Reject stale or unknown connectivity evidence in the native voice QA harness.

These format fixtures follow AOSP android-15.0.0_r1 dump methods. They test the
parser only and are never presented as an actual Android connectivity result.
"""
import unittest

from tools.test_android_voice import cellular_isolation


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
