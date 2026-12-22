import unittest

from tools.check_android_permissions import PREVIEW_ID, inspect_provider_tree


def dump(second="com.orom.stillwaters.preview.androidx-startup", package=PREVIEW_ID):
    android = "http://schemas.android.com/apk/res/android:"
    return f'''N: android=http://schemas.android.com/apk/res/android (line=2)
  E: manifest (line=2)
    A: package="{package}" (Raw: "{package}")
      E: application (line=22)
          E: provider (line=73)
            A: {android}name(0x01010003)="androidx.core.content.FileProvider" (Raw: "androidx.core.content.FileProvider")
            A: {android}authorities(0x01010018)="com.orom.stillwaters.preview.fileprovider" (Raw: "com.orom.stillwaters.preview.fileprovider")
              E: meta-data (line=78)
                A: {android}name(0x01010003)="android.support.FILE_PROVIDER_PATHS"
          E: provider (line=82)
            A: {android}name(0x01010003)="androidx.startup.InitializationProvider" (Raw: "androidx.startup.InitializationProvider")
            A: {android}authorities(0x01010018)="{second}" (Raw: "{second}")
              E: meta-data (line=86)
                A: {android}name(0x01010003)="androidx.profileinstaller.ProfileInstallerInitializer"
'''


class ProviderTests(unittest.TestCase):
    def test_distinct_real_provider_names(self):
        out = inspect_provider_tree(dump(), preview=True)
        self.assertEqual(set(out['provider_authorities'].values()),
                         {'androidx.core.content.FileProvider', 'androidx.startup.InitializationProvider'})
        self.assertFalse(out['provider_runtime_verified'])

    def test_preview_duplicate_authority_is_reported(self):
        for second in [PREVIEW_ID+'.fileprovider', PREVIEW_ID+'.startup;'+PREVIEW_ID+'.fileprovider']:
            with self.subTest(second=second), self.assertRaisesRegex(ValueError, 'Duplicate provider authority'):
                inspect_provider_tree(dump(second), preview=True)

    def test_must_match_package_and_both_provider_records(self):
        for text in [dump(package='com.orom.stillwaters'), dump().split('E: provider (line=82)')[0], dump(second='')]:
            with self.subTest(text=text[-80:]), self.assertRaises(ValueError):
                inspect_provider_tree(text, preview=True)
