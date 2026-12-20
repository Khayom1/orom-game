import unittest
from tools.android.verify_update_path import continuity,parse_badging,parse_verification,PACKAGE
class Update(unittest.TestCase):
    def test_actual_not_key_text(self):
        cert='a'*64
        data=f'Verifies\nVerified using v3 scheme (APK Signature Scheme v3): true\nNumber of signers: 1\nSigner #1 public key SHA-256 digest: {"b"*64}\nSigner #1 certificate SHA-256 digest: {cert}\n'
        self.assertEqual(parse_verification(data),cert)
        for broken in [data.replace('Verifies',''),data.replace('true','false'),data.replace('Number of signers: 1','Number of signers: 2')]:
            with self.assertRaises(ValueError):parse_verification(broken)
    def test_badging(self):
        self.assertEqual(parse_badging(f"package: name='{PACKAGE}' versionCode='24' versionName='0.5.8'").get('version_code'),24)
        with self.assertRaises(ValueError):parse_badging("package: name='wrong'")
    def test_gate(self):
        old={'apk_sha256':'1','package':PACKAGE,'version_code':24,'certificate_sha256':'a'}
        new=dict(old,apk_sha256='2')
        self.assertTrue(continuity(old,new)[0]);self.assertFalse(continuity(old,old)[0])
        for changed in [dict(new,version_code=23),dict(new,certificate_sha256='b'),dict(new,package='x')]:
            self.assertFalse(continuity(old,changed)[0])
