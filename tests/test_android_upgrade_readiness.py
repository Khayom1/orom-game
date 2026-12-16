"""Offline tests for the source16 upgrade metadata gate; no APK or device claim."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_android_upgrade_candidate as guard


PRESET = '''
[preset.0]
name="Android"
platform="Android"

[preset.0.options]
version/code=17
version/name="0.5.0"
package/unique_name="com.orom.stillwaters"
package/signed=true
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
'''
BADGING = "package: name='com.orom.stillwaters' versionCode='17' versionName='0.5.0'\nnative-code: 'arm64-v8a'\n"
PERMISSIONS = (
    "package: com.orom.stillwaters\nuses-permission: name='android.permission.INTERNET'\n"
    "uses-permission: name='android.permission.RECORD_AUDIO'\n"
)
SIGNER = (
    f"Signer #1 certificate SHA-256 digest: {guard.EXPECTED_CERTIFICATE_SHA256}\n"
    "Verified using v2 scheme (APK Signature Scheme v2): true\n"
    "Verified using v3 scheme (APK Signature Scheme v3): true\n"
)


class UpgradeMetadataGate(unittest.TestCase):
    def test_new_source_and_expected_witness_agree(self):
        parsed = guard.parse_preset(PRESET)
        guard.accept_version(parsed)
        self.assertEqual(set(guard.verify_badging(BADGING, PERMISSIONS, parsed)), guard.ALLOWED_PERMISSIONS)
        self.assertEqual(guard.verify_signature(SIGNER), guard.EXPECTED_CERTIFICATE_SHA256)

    def test_baseline_version_cannot_be_candidate(self):
        for code in (1, 15, 16):
            with self.subTest(code=code), self.assertRaisesRegex(ValueError, "not above installed"):
                guard.accept_version(guard.parse_preset(PRESET.replace("code=17", f"code={code}")))

    def test_invalid_source_package_arch_or_signing_refused(self):
        for old, new in (("code=17", "code=2147483648"), ("code=17", "code=0"),
                         ("com.orom.stillwaters", "com.orom.newapp"),
                         ("package/signed=true", "package/signed=false"), ("x86_64=false", "x86_64=true")):
            if old not in PRESET:
                continue
            with self.subTest(change=old), self.assertRaises(ValueError):
                guard.parse_preset(PRESET.replace(old, new))

    def test_output_version_and_permission_mismatch_refused(self):
        preset = guard.parse_preset(PRESET)
        for changed in (BADGING.replace("'17'", "'16'"), BADGING.replace("arm64-v8a", "x86_64"),
                        BADGING.replace("com.orom.stillwaters", "wrong.package")):
            with self.subTest(witness=changed), self.assertRaises(ValueError):
                guard.verify_badging(changed, PERMISSIONS, preset)
        with self.assertRaises(ValueError):
            guard.verify_badging(BADGING, PERMISSIONS + "uses-permission: name='android.permission.READ_CONTACTS'\n", preset)

    def test_missing_v2_v3_or_wrong_certificate_refused(self):
        for altered in (SIGNER.replace(guard.EXPECTED_CERTIFICATE_SHA256, "d"*64),
                        SIGNER.replace("v3): true", "v3): false"),
                        SIGNER.replace("v2): true", "v2): false"),
                        SIGNER + f"Signer #2 certificate SHA-256 digest: {guard.EXPECTED_CERTIFICATE_SHA256}\n"):
            with self.assertRaises(ValueError):
                guard.verify_signature(altered)


if __name__ == "__main__":
    unittest.main()
