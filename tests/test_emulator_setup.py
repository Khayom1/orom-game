"""Exercise SDK preparation without downloads, emulator boot, or game changes."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
IMAGE = 'system-images;android-35;google_apis;x86_64'


class EmulatorSetupTests(unittest.TestCase):
    def executable(self, path, content):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text('#!/usr/bin/env bash\nset -eu\n' + content)
        path.chmod(0o755)

    def emulator(self, sdk):
        self.executable(sdk / 'emulator/emulator', 'test "$1" = -version\necho "Android emulator version fixture"\n')

    def image(self, sdk):
        directory = sdk / IMAGE.replace(';', '/')
        directory.mkdir(parents=True, exist_ok=True)
        for component in ('package.xml', 'system.img', 'ramdisk.img', 'kernel-ranchu'):
            (directory / component).write_text('fixture')

    def run_setup(self, folder, installer):
        folder = Path(folder)
        sdk, out, commands = folder / 'sdk', folder / 'evidence', folder / 'bin'
        out.mkdir(exist_ok=True)
        self.executable(commands / 'sdkmanager',
                        'printf "%s\\n" "$*" >> "$SDK_TEST_CALLS"\n' + installer)
        # Skip only the retry delay in this isolated fixture; timeout remains real.
        self.executable(commands / 'sleep', 'exit 0\n')
        environment = dict(os.environ, PATH=str(commands) + os.pathsep + os.environ['PATH'],
                           SDK_TEST_CALLS=str(folder / 'calls.txt'))
        script = 'source "$1"; sdk="$2"; out="$3"; image="$4"; prepare_sdk_components'
        return subprocess.run(['bash', '-c', script, 'test', str(ROOT / 'tools/emulator.sh'),
                               str(sdk), str(out), IMAGE], env=environment,
                              capture_output=True, text=True, timeout=10)

    def test_working_preinstalled_components_never_trigger_sdk_update(self):
        with tempfile.TemporaryDirectory() as folder:
            sdk = Path(folder) / 'sdk'
            self.emulator(sdk)
            self.image(sdk)
            result = self.run_setup(folder, 'exit 99\n')
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertFalse((Path(folder) / 'calls.txt').exists())
            self.assertIn('no SDK emulator update requested', result.stdout)
            self.assertIn('version fixture', (Path(folder) / 'evidence/emulator-version.txt').read_text())

    def test_corrupt_download_retries_only_missing_emulator_and_verifies_it(self):
        with tempfile.TemporaryDirectory() as folder:
            sdk = Path(folder) / 'sdk'
            self.image(sdk)
            installer = '''
if [[ $(wc -l < "$SDK_TEST_CALLS") == 1 ]]; then
  echo 'Error on ZipFile unknown archive' >&2
  exit 1
fi
mkdir -p "$(dirname "$SDK_TEST_CALLS")/sdk/emulator"
printf '#!/bin/sh\necho verified-version\n' > "$(dirname "$SDK_TEST_CALLS")/sdk/emulator/emulator"
chmod +x "$(dirname "$SDK_TEST_CALLS")/sdk/emulator/emulator"
'''
            result = self.run_setup(folder, installer)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((Path(folder) / 'calls.txt').read_text().splitlines(),
                             ['--install emulator', '--install emulator'])
            self.assertIn('attempt 2/2', result.stdout)
            self.assertIn('verified-version', (Path(folder) / 'evidence/emulator-version.txt').read_text())

    def test_success_exit_without_real_component_fails_after_two_attempts(self):
        with tempfile.TemporaryDirectory() as folder:
            result = self.run_setup(folder, 'exit 0\n')
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual((Path(folder) / 'calls.txt').read_text().splitlines(),
                             ['--install emulator', '--install emulator'])
            self.assertIn('attempt 2 failed installation or validation', result.stderr)

    def test_only_missing_system_image_is_installed(self):
        with tempfile.TemporaryDirectory() as folder:
            sdk = Path(folder) / 'sdk'
            self.emulator(sdk)
            installer = '''
directory="$(dirname "$SDK_TEST_CALLS")/sdk/${2//;/\\/}"
mkdir -p "$directory"
for component in package.xml system.img ramdisk.img kernel-ranchu; do
  echo fixture > "$directory/$component"
done
'''
            result = self.run_setup(folder, installer)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((Path(folder) / 'calls.txt').read_text().splitlines(), ['--install ' + IMAGE])


if __name__ == '__main__':
    unittest.main()
