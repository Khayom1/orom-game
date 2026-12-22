import unittest
from tools.check_android_permissions import inspect_permissions


class PermissionTests(unittest.TestCase):
    def dump(self, *permissions):
        return "package: com.orom.stillwaters\n" + ''.join(f"uses-permission: name='{name}'\n" for name in permissions)

    def test_offline_build_has_no_permissions(self):
        self.assertEqual(inspect_permissions(self.dump())['permissions'], [])

    def test_lan_voice_build_only_necessary_permissions(self):
        result = inspect_permissions(self.dump('android.permission.INTERNET', 'android.permission.RECORD_AUDIO'), True, True)
        self.assertEqual(len(result['permissions']), 2)

    def test_unimplemented_contact_storage_location_are_rejected(self):
        for extra in ('READ_CONTACTS', 'READ_EXTERNAL_STORAGE', 'ACCESS_FINE_LOCATION', 'CAMERA', 'READ_PHONE_STATE'):
            with self.subTest(permission=extra), self.assertRaises(ValueError):
                inspect_permissions(self.dump('android.permission.INTERNET', 'android.permission.' + extra), True)

    def test_missing_microphone_declaration_is_rejected(self):
        with self.assertRaises(ValueError):
            inspect_permissions(self.dump('android.permission.INTERNET'), True, True)

    def test_unexpected_microphone_is_rejected(self):
        with self.assertRaises(ValueError):
            inspect_permissions(self.dump('android.permission.INTERNET', 'android.permission.RECORD_AUDIO'), True, False)

    def test_preview_must_be_explicit(self):
        text = self.dump('android.permission.INTERNET', 'android.permission.RECORD_AUDIO').replace(
            'com.orom.stillwaters', 'com.orom.stillwaters.preview')
        with self.assertRaises(ValueError):
            inspect_permissions(text, True, True)
        report = inspect_permissions(text, True, True, preview=True)
        self.assertEqual(report['package'], 'com.orom.stillwaters.preview')
        self.assertFalse(report['runtime_verified'])
        self.assertIn('Not measured', report['microphone_runtime_gate'])
        with self.assertRaises(ValueError):
            inspect_permissions(text + "uses-permission: name='android.permission.CAMERA'\n", True, True, preview=True)

    def test_wrong_or_ambiguous_preview_identity_is_rejected(self):
        for package in ('com.orom.stillwaters', 'com.orom.stillwaters.preview.dev'):
            with self.subTest(package=package), self.assertRaises(ValueError):
                inspect_permissions('package: ' + package + '\n', preview=True)
        with self.assertRaises(ValueError):
            inspect_permissions(self.dump() + 'package: com.orom.stillwaters.preview\n', preview=True)

    def test_wrong_package_is_rejected(self):
        with self.assertRaises(ValueError):
            inspect_permissions('package: com.example.other\n')


if __name__ == '__main__':
    unittest.main()
