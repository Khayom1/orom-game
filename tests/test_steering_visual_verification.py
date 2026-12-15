"""Synthetic verifier/controller fixtures; no engine, import, display or movie run."""
import builtins
import contextlib
import copy
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import shlex
import signal
import subprocess
import sys
import tempfile
import time
import types
import unittest
from unittest import mock

from PIL import Image
import yaml

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('steering_actions_fixture', ROOT / 'tools/run_steering_visual_verification.py')
V = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(V)


class WorkflowTests(unittest.TestCase):
    def setUp(self):
        self.text = (ROOT / '.github/workflows/steering-visual-verification.yml').read_text()
        self.workflow = yaml.safe_load(self.text)
        self.job = self.workflow['jobs']['verify-steering']

    def test_only_reserved_reviewed_run_ref_public_standard_runner_is_allowed(self):
        self.assertEqual(self.workflow['on'], {'push': {'branches': ['verification/orom-steering-visual-run']}})
        self.assertEqual(self.job['runs-on'], 'ubuntu-24.04')
        self.assertIn('github.event.repository.private == false', self.job['if'])
        self.assertEqual(self.workflow['permissions'], {'contents': 'read', 'actions': 'read'})
        self.assertEqual(self.job['timeout-minutes'], 55)
        for forbidden in ('workflow_dispatch', 'pull_request', 'self-hosted', '--export', 'cache/save', 'fetch_character.py', 'fetch_wildlife.py'):
            self.assertNotIn(forbidden, self.text)

    def test_checkout_has_no_retained_write_credentials_and_original_build_exclusion_is_first(self):
        checkout = self.job['steps'][0]
        self.assertIs(checkout['with']['persist-credentials'], False)
        self.assertLess(self.text.index('touch build/.gdignore'), self.text.index('--stage source'))
        self.assertEqual(checkout['with']['fetch-depth'], 0)

    def blender_expression(self):
        setup = self.job['steps'][2]['run']
        line = next(s for s in setup.splitlines() if 'blender --background' in s)
        words = shlex.split(line)
        self.assertEqual(words[:7], ['timeout', '30', 'blender', '--background', '--factory-startup', '--python-exit-code', '1'])
        return words[words.index('--python-expr') + 1]

    def test_distro_numpy_is_checked_in_actual_blender_interpreter(self):
        setup = self.job['steps'][2]['run']
        install = next(s for s in setup.splitlines() if 'apt-get install' in s)
        self.assertIn('python3-numpy', shlex.split(install))
        expression = self.blender_expression()
        output = io.StringIO()
        fake_bpy = types.SimpleNamespace(app=types.SimpleNamespace(version_string='synthetic Blender'))
        fake_numpy = types.SimpleNamespace(__version__='synthetic NumPy', __file__='/synthetic/distro/numpy')
        with mock.patch.dict(sys.modules, {'bpy': fake_bpy, 'numpy': fake_numpy}), contextlib.redirect_stdout(output):
            exec(compile(expression, '<actual workflow expression>', 'exec'), {})
        self.assertIn('OROM_BLENDER_NUMPY_OK', output.getvalue())
        self.assertIn('/synthetic/distro/numpy', output.getvalue())

    def test_missing_distro_numpy_never_prints_preflight_success(self):
        expression = self.blender_expression(); original_import = builtins.__import__
        def importer(name, *args, **kwargs):
            if name == 'bpy': return types.SimpleNamespace(app=types.SimpleNamespace(version_string='fixture'))
            if name == 'numpy': raise ModuleNotFoundError('Explicit absent fixture NumPy')
            return original_import(name, *args, **kwargs)
        output = io.StringIO()
        with mock.patch('builtins.__import__', side_effect=importer), contextlib.redirect_stdout(output):
            with self.assertRaises(ModuleNotFoundError): exec(compile(expression, '<preflight>', 'exec'), {})
        self.assertNotIn('OROM_BLENDER_NUMPY_OK', output.getvalue())

    def test_token_is_download_step_only_and_redirect_never_trusts_another_origin(self):
        uses = [s for s in self.job['steps'] if 'GH_TOKEN' in s.get('env', {})]
        self.assertEqual(len(uses), 1)
        self.assertNotIn('GH_TOKEN', self.job.get('env', {}))
        run = uses[0]['run']
        commands = [shlex.split(s) for s in run.splitlines() if s.strip().startswith('curl ')]
        self.assertEqual(len(commands), 4)
        for args in commands:
            self.assertIn('--location', args)
            self.assertNotIn('--location-trusted', args)
            self.assertEqual(args[args.index('--proto') + 1], '=https')
            self.assertEqual(args[args.index('--proto-redir') + 1], '=https')
            self.assertIn('--max-time', args)
        archive = next(a for a in commands if any('/zip' in s for s in a))
        self.assertEqual(archive[archive.index('--max-filesize') + 1], '100663296')
        self.assertEqual(archive[archive.index('--max-time') + 1], '180')

    def test_immutable_original_artifact_and_every_native_phase_are_required(self):
        for text in ('actions/artifacts/16884718147', 'actions/runs/49544759209', 'restore_verified_raw_assets.py',
                     'initial-import configure-imports configured-reimport textures bake', '--stage skin',
                     '--stage steering', '--stage six', '--stage thirteen', '--stage movie-audit', '--stage summary'):
            self.assertIn(text, self.text)
        self.assertNotIn('actions/cache/', self.text)
        self.assertNotIn('--fixed-fps', self.text)  # Exact bounds/argv live in the reviewed controller.

    def test_failed_evidence_is_retained_for_one_day_without_userdata_or_rebuild(self):
        upload = self.job['steps'][-1]
        self.assertEqual(upload['if'], 'always()')
        self.assertEqual(upload['with']['retention-days'], 1)
        self.assertEqual(upload['with']['compression-level'], 0)
        self.assertNotIn('.godot', upload['with']['path'])
        self.assertNotIn('userdata', upload['with']['path'])
        self.assertIn('build/cabin-quality-*.png', upload['with']['path'])
        self.assertIn('!build/steering-visual-verification/*-display/authority', upload['with']['path'])

    def backend_suffix(self, workflow=None):
        job = (workflow or self.workflow)['jobs']['verify-steering']
        step = next(s for s in job['steps'] if s.get('name') == 'Select and record the actual installed64-bit lavapipe')
        before, delimiter, suffix = step['run'].partition('\nPY\n')
        self.assertTrue(delimiter)
        self.assertIn("Path(os.environ['GITHUB_ENV']).open('a')", before)
        return suffix

    def run_backend_environment_suffix(self, suffix, inherited=None):
        # Execute the actual post-selection shell, including its pipe, with a
        # synthetic environment-only controller. This does not launch Vulkan.
        with tempfile.TemporaryDirectory(prefix='steering environment ') as folder:
            root = Path(folder)
            proof = root / 'build/steering-visual-verification'
            proof.mkdir(parents=True)
            selected = proof / 'runner-lavapipe.json'
            selected.write_text('{"fixture": "environment visibility only"}\n')
            environment_file = root / 'step environment'
            environment_file.write_text('VK_ICD_FILENAMES=' + str(selected) + '\nLIBGL_ALWAYS_SOFTWARE=1\n')
            (root / 'tools').mkdir()
            (root / 'tools/run_steering_visual_verification.py').write_text('''import json, os, sys
from pathlib import Path
selected = Path(os.environ['GITHUB_WORKSPACE']) / 'build/steering-visual-verification/runner-lavapipe.json'
values = dict(line.split('=', 1) for line in Path(os.environ['GITHUB_ENV']).read_text().splitlines())
actual = os.environ.get('VK_ICD_FILENAMES')
if not actual:
    raise RuntimeError('prepared fixture: current step missing explicit Vulkan ICD')
assert actual == values['VK_ICD_FILENAMES'] == str(selected)
assert selected.is_file()
assert os.environ.get('LIBGL_ALWAYS_SOFTWARE') == values['LIBGL_ALWAYS_SOFTWARE'] == '1'
assert sys.argv[1:] == ['--stage', 'prepared', '--verification-commit', 'e' * 40, '--godot', 'godot']
(selected.parent / 'environment-observed.json').write_text(json.dumps({'vk': actual, 'software': os.environ['LIBGL_ALWAYS_SOFTWARE'], 'argv': sys.argv[1:]}))
''')
            (root / 'bin').mkdir()
            (root / 'bin/python').symlink_to(sys.executable)
            env = os.environ.copy()
            for name in ('VK_ICD_FILENAMES', 'LIBGL_ALWAYS_SOFTWARE'):
                env.pop(name, None)
            env.update(inherited or {})
            env.update(GITHUB_WORKSPACE=str(root), GITHUB_ENV=str(environment_file), GITHUB_SHA='e' * 40,
                       PATH=str(root / 'bin') + os.pathsep + env['PATH'])
            result = subprocess.run(['bash', '-c', 'set -euo pipefail\n' + suffix], cwd=root, env=env,
                                    capture_output=True, text=True, timeout=8)
            observed = proof / 'environment-observed.json'
            return result, json.loads(observed.read_text()) if observed.exists() else None, str(selected)

    def test_selected_vulkan_environment_reaches_current_step_with_spaces(self):
        result, observed, selected = self.run_backend_environment_suffix(self.backend_suffix())
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(observed['vk'], selected)
        self.assertEqual(observed['software'], '1')

    def test_original_e282_environment_file_does_not_export_current_step(self):
        original = subprocess.check_output(['git', 'show', 'e282548e4d4a5e09a9957e8c03ffab9a105d22c5:.github/workflows/steering-visual-verification.yml'], cwd=ROOT, text=True)
        result, observed, _selected = self.run_backend_environment_suffix(self.backend_suffix(yaml.safe_load(original)))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('current step missing explicit Vulkan ICD', result.stdout + result.stderr)
        self.assertIsNone(observed)

    def test_selected_vulkan_environment_replaces_stale_inherited_values(self):
        result, observed, selected = self.run_backend_environment_suffix(self.backend_suffix(), {
            'VK_ICD_FILENAMES': '/synthetic/incorrect-other-driver.json', 'LIBGL_ALWAYS_SOFTWARE': '0'})
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(observed['vk'], selected)
        self.assertEqual(observed['software'], '1')


class PreparedInputComparisonTests(unittest.TestCase):
    # Exact ldd witnesses from failed run49631279601/artifact16923481097.
    # Only process addresses differ; the complete original inventories remain
    # in the retained failure bundle. No renderer runs in these regressions.
    BEFORE_LDD = '\tlinux-vdso.so.1 (0x00007f312d5ae000)\n\tlibLLVM.so.20.1 => /lib/x86_64-linux-gnu/libLLVM.so.20.1 (0x00007f3124000000)\n\tlibz.so.1 => /lib/x86_64-linux-gnu/libz.so.1 (0x00007f312c9e4000)\n\tlibzstd.so.1 => /lib/x86_64-linux-gnu/libzstd.so.1 (0x00007f3123f46000)\n\tlibdrm.so.2 => /lib/x86_64-linux-gnu/libdrm.so.2 (0x00007f312c9cd000)\n\tlibexpat.so.1 => /lib/x86_64-linux-gnu/libexpat.so.1 (0x00007f312c99e000)\n\tlibxcb.so.1 => /lib/x86_64-linux-gnu/libxcb.so.1 (0x00007f3123f1d000)\n\tlibxcb-randr.so.0 => /lib/x86_64-linux-gnu/libxcb-randr.so.0 (0x00007f3123f0c000)\n\tlibX11-xcb.so.1 => /lib/x86_64-linux-gnu/libX11-xcb.so.1 (0x00007f312d591000)\n\tlibxcb-dri3.so.0 => /lib/x86_64-linux-gnu/libxcb-dri3.so.0 (0x00007f312c997000)\n\tlibxcb-present.so.0 => /lib/x86_64-linux-gnu/libxcb-present.so.0 (0x00007f312c992000)\n\tlibxcb-xfixes.so.0 => /lib/x86_64-linux-gnu/libxcb-xfixes.so.0 (0x00007f3123f02000)\n\tlibxcb-sync.so.1 => /lib/x86_64-linux-gnu/libxcb-sync.so.1 (0x00007f3123ef9000)\n\tlibxcb-shm.so.0 => /lib/x86_64-linux-gnu/libxcb-shm.so.0 (0x00007f3123ef4000)\n\tlibxshmfence.so.1 => /lib/x86_64-linux-gnu/libxshmfence.so.1 (0x00007f3123eef000)\n\tlibwayland-client.so.0 => /lib/x86_64-linux-gnu/libwayland-client.so.0 (0x00007f3123edf000)\n\tlibstdc++.so.6 => /lib/x86_64-linux-gnu/libstdc++.so.6 (0x00007f3123c00000)\n\tlibm.so.6 => /lib/x86_64-linux-gnu/libm.so.6 (0x00007f3123b17000)\n\tlibgcc_s.so.1 => /lib/x86_64-linux-gnu/libgcc_s.so.1 (0x00007f3123eb1000)\n\tlibc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x00007f3123800000)\n\tlibffi.so.8 => /lib/x86_64-linux-gnu/libffi.so.8 (0x00007f3123ea5000)\n\tlibedit.so.2 => /lib/x86_64-linux-gnu/libedit.so.2 (0x00007f3123add000)\n\tlibxml2.so.2 => /lib/x86_64-linux-gnu/libxml2.so.2 (0x00007f312361e000)\n\t/lib64/ld-linux-x86-64.so.2 (0x00007f312d5b0000)\n\tlibXau.so.6 => /lib/x86_64-linux-gnu/libXau.so.6 (0x00007f3123e9f000)\n\tlibXdmcp.so.6 => /lib/x86_64-linux-gnu/libXdmcp.so.6 (0x00007f3123e97000)\n\tlibtinfo.so.6 => /lib/x86_64-linux-gnu/libtinfo.so.6 (0x00007f3123aa9000)\n\tlibbsd.so.0 => /lib/x86_64-linux-gnu/libbsd.so.0 (0x00007f3123e81000)\n\tlibicuuc.so.74 => /lib/x86_64-linux-gnu/libicuuc.so.74 (0x00007f3123400000)\n\tliblzma.so.5 => /lib/x86_64-linux-gnu/liblzma.so.5 (0x00007f3123a77000)\n\tlibmd.so.0 => /lib/x86_64-linux-gnu/libmd.so.0 (0x00007f3123a68000)\n\tlibicudata.so.74 => /lib/x86_64-linux-gnu/libicudata.so.74 (0x00007f3121600000)\n'
    AFTER_LDD = '\tlinux-vdso.so.1 (0x00007f496c8ed000)\n\tlibLLVM.so.20.1 => /lib/x86_64-linux-gnu/libLLVM.so.20.1 (0x00007f4963200000)\n\tlibz.so.1 => /lib/x86_64-linux-gnu/libz.so.1 (0x00007f496c8bb000)\n\tlibzstd.so.1 => /lib/x86_64-linux-gnu/libzstd.so.1 (0x00007f496c801000)\n\tlibdrm.so.2 => /lib/x86_64-linux-gnu/libdrm.so.2 (0x00007f496c7ea000)\n\tlibexpat.so.1 => /lib/x86_64-linux-gnu/libexpat.so.1 (0x00007f496c7bb000)\n\tlibxcb.so.1 => /lib/x86_64-linux-gnu/libxcb.so.1 (0x00007f496c790000)\n\tlibxcb-randr.so.0 => /lib/x86_64-linux-gnu/libxcb-randr.so.0 (0x00007f496bbef000)\n\tlibX11-xcb.so.1 => /lib/x86_64-linux-gnu/libX11-xcb.so.1 (0x00007f496bbea000)\n\tlibxcb-dri3.so.0 => /lib/x86_64-linux-gnu/libxcb-dri3.so.0 (0x00007f496bbe3000)\n\tlibxcb-present.so.0 => /lib/x86_64-linux-gnu/libxcb-present.so.0 (0x00007f496bbde000)\n\tlibxcb-xfixes.so.0 => /lib/x86_64-linux-gnu/libxcb-xfixes.so.0 (0x00007f496bbd4000)\n\tlibxcb-sync.so.1 => /lib/x86_64-linux-gnu/libxcb-sync.so.1 (0x00007f496bbcb000)\n\tlibxcb-shm.so.0 => /lib/x86_64-linux-gnu/libxcb-shm.so.0 (0x00007f496bbc6000)\n\tlibxshmfence.so.1 => /lib/x86_64-linux-gnu/libxshmfence.so.1 (0x00007f496bbc1000)\n\tlibwayland-client.so.0 => /lib/x86_64-linux-gnu/libwayland-client.so.0 (0x00007f496bbb1000)\n\tlibstdc++.so.6 => /lib/x86_64-linux-gnu/libstdc++.so.6 (0x00007f4962e00000)\n\tlibm.so.6 => /lib/x86_64-linux-gnu/libm.so.6 (0x00007f4963117000)\n\tlibgcc_s.so.1 => /lib/x86_64-linux-gnu/libgcc_s.so.1 (0x00007f49630e9000)\n\tlibc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x00007f4962a00000)\n\tlibffi.so.8 => /lib/x86_64-linux-gnu/libffi.so.8 (0x00007f496bba3000)\n\tlibedit.so.2 => /lib/x86_64-linux-gnu/libedit.so.2 (0x00007f49630af000)\n\tlibxml2.so.2 => /lib/x86_64-linux-gnu/libxml2.so.2 (0x00007f4962c1e000)\n\t/lib64/ld-linux-x86-64.so.2 (0x00007f496c8ef000)\n\tlibXau.so.6 => /lib/x86_64-linux-gnu/libXau.so.6 (0x00007f496bb9b000)\n\tlibXdmcp.so.6 => /lib/x86_64-linux-gnu/libXdmcp.so.6 (0x00007f496bb93000)\n\tlibtinfo.so.6 => /lib/x86_64-linux-gnu/libtinfo.so.6 (0x00007f49629cc000)\n\tlibbsd.so.0 => /lib/x86_64-linux-gnu/libbsd.so.0 (0x00007f4963099000)\n\tlibicuuc.so.74 => /lib/x86_64-linux-gnu/libicuuc.so.74 (0x00007f4962600000)\n\tliblzma.so.5 => /lib/x86_64-linux-gnu/liblzma.so.5 (0x00007f496299a000)\n\tlibmd.so.0 => /lib/x86_64-linux-gnu/libmd.so.0 (0x00007f496308a000)\n\tlibicudata.so.74 => /lib/x86_64-linux-gnu/libicudata.so.74 (0x00007f4960800000)\n'

    def snapshot(self, ldd):
        return {'source': {'game/example.gd': {'sha256': 'a' * 64}},
                'raw_assets': {'assets/example.png': {'bytes': 10, 'sha256': 'b' * 64}},
                'asset_sidecars': {'assets/example.png.import': {'sha256': 'c' * 64}},
                'imported': {'example.ctex': {'bytes': 32, 'sha256': 'd' * 64}},
                'baked': {'example.res': {'sha256': 'e' * 64}}, 'engine_sha256': 'f' * 64,
                'backend': {'icd_path': '/fixture/runner-lavapipe.json', 'icd_sha256': '1' * 64,
                            'library_path': '/fixture/libvulkan_lvp.so',
                            'libraries': {'/fixture/libvulkan_lvp.so': {'bytes': 64, 'sha256': '2' * 64}},
                            'ldd': ldd, 'LIBGL_ALWAYS_SOFTWARE': '1'}}

    def test_actual_original_ldd_addresses_do_not_change_input_identity(self):
        before = self.snapshot(self.BEFORE_LDD); after = self.snapshot(self.AFTER_LDD)
        original_before = copy.deepcopy(before); original_after = copy.deepcopy(after)
        self.assertEqual(len(self.BEFORE_LDD.splitlines()), 32)
        self.assertEqual(len(self.AFTER_LDD.splitlines()), 32)
        self.assertNotEqual(before, after)  # The original comparison really fails.
        self.assertEqual(V.comparable_inputs(before), V.comparable_inputs(after))
        self.assertEqual(before, original_before)
        self.assertEqual(after, original_after)  # Raw evidence is never rewritten.

    def test_actual_dependency_and_every_other_input_change_still_fail(self):
        before = self.snapshot(self.BEFORE_LDD); after = self.snapshot(self.AFTER_LDD)
        changes = [
            ('source', lambda x: x['source']['game/example.gd'].update(sha256='9' * 64)),
            ('raw bytes', lambda x: x['raw_assets']['assets/example.png'].update(bytes=11)),
            ('sidecar', lambda x: x['asset_sidecars']['assets/example.png.import'].update(sha256='9' * 64)),
            ('import bytes', lambda x: x['imported']['example.ctex'].update(bytes=33)),
            ('bake hash', lambda x: x['baked']['example.res'].update(sha256='9' * 64)),
            ('engine', lambda x: x.update(engine_sha256='9' * 64)),
            ('ICD path', lambda x: x['backend'].update(icd_path='/fixture/other-ICD.json')),
            ('ICD hash', lambda x: x['backend'].update(icd_sha256='9' * 64)),
            ('library path', lambda x: x['backend'].update(library_path='/fixture/other.so')),
            ('library hash', lambda x: x['backend']['libraries']['/fixture/libvulkan_lvp.so'].update(sha256='9' * 64)),
            ('library bytes', lambda x: x['backend']['libraries']['/fixture/libvulkan_lvp.so'].update(bytes=65)),
            ('environment', lambda x: x['backend'].update(LIBGL_ALWAYS_SOFTWARE='0')),
            ('dependency SONAME', lambda x: x['backend'].update(ldd=x['backend']['ldd'].replace('libLLVM.so.20.1 =>', 'other.so =>', 1))),
            ('dependency path', lambda x: x['backend'].update(ldd=x['backend']['ldd'].replace('/lib/x86_64-linux-gnu/libLLVM.so.20.1', '/different/libLLVM.so.20.1', 1))),
            ('missing dependency', lambda x: x['backend'].update(ldd='\n'.join(x['backend']['ldd'].splitlines()[:-1])+'\n')),
            ('new dependency', lambda x: x['backend'].update(ldd=x['backend']['ldd']+'\tnew.so => /fixture/new.so (0x00000001)\n')),
        ]
        for name, change in changes:
            with self.subTest(change=name):
                changed = copy.deepcopy(after); change(changed)
                self.assertNotEqual(V.comparable_inputs(before), V.comparable_inputs(changed))

    def test_only_terminal_64_bit_address_tokens_are_normalized(self):
        before = self.snapshot('\tlib(0x123).so => /fixture/lib(0x123).so (0x1234)\n')
        after = self.snapshot('\tlib(0x124).so => /fixture/lib(0x123).so (0x9876)\n')
        self.assertNotEqual(V.comparable_inputs(before), V.comparable_inputs(after))
        after = copy.deepcopy(before)
        after['backend']['ldd'] = before['backend']['ldd'].replace('(0x1234)', '(0x00000000000000000)')
        self.assertNotEqual(V.comparable_inputs(before), V.comparable_inputs(after))
        after = copy.deepcopy(before)
        before['source']['address_text'] = '(0x1234)'
        after['source']['address_text'] = '(0x9876)'
        self.assertNotEqual(V.comparable_inputs(before), V.comparable_inputs(after))


class SourceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='steering-actions-git-')
        self.root = Path(self.tmp.name)
        self.git('init', '-q'); self.git('config', 'user.name', 'Synthetic verifier')
        self.git('config', 'user.email', 'fixture@example.invalid')
        (self.root / 'tools').mkdir()
        (self.root / 'tools/local_render.py').write_bytes((ROOT / 'tools/local_render.py').read_bytes())
        (self.root / 'project.godot').write_text('; explicit synthetic source; never launched\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic base')
        self.base = self.git('rev-parse', 'HEAD').strip(); self.tree = self.git('rev-parse', 'HEAD^{tree}').strip()
        for name in V.ADDITIONS:
            path = self.root / name; path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((ROOT / name).read_bytes() if name == 'tools/recovery_owned_display.py' else b'synthetic support\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic support')
        self.head = self.git('rev-parse', 'HEAD').strip()
        self.patches = [mock.patch.object(V, 'CANDIDATE', self.base), mock.patch.object(V, 'CANDIDATE_TREE', self.tree),
                        mock.patch.object(V, 'CANDIDATE_FILES', 2)]
        for p in self.patches: p.start()

    def tearDown(self):
        for p in reversed(self.patches): p.stop()
        self.tmp.cleanup()

    def git(self, *args):
        return subprocess.check_output(['git', *args], cwd=self.root, text=True, stderr=subprocess.PIPE)

    def test_exact_base_and_only_seven_additions_pass(self):
        result = V.sources(self.head, self.root)
        self.assertEqual(len(result), 2 + len(V.ADDITIONS))

    def test_runtime_delta_and_working_change_fail(self):
        (self.root / 'project.godot').write_text('modified runtime\n')
        with self.assertRaisesRegex(ValueError, 'not clean'): V.sources(self.head, self.root)
        self.git('add', '.'); self.git('commit', '-qm', 'forbidden runtime')
        with self.assertRaisesRegex(ValueError, 'seven support'): V.sources(self.git('rev-parse', 'HEAD').strip(), self.root)

    def test_wrong_head_count_and_owned_display_fail(self):
        with self.assertRaises(ValueError): V.sources(self.base, self.root)
        with mock.patch.object(V, 'CANDIDATE_FILES', 3), self.assertRaisesRegex(ValueError, '656'):
            V.sources(self.head, self.root)
        path = self.root / 'tools/recovery_owned_display.py'; path.write_text('altered wrapper\n')
        self.git('add', '.'); self.git('commit', '-qm', 'bad wrapper')
        with self.assertRaisesRegex(ValueError, 'display helper'): V.sources(self.git('rev-parse', 'HEAD').strip(), self.root)

    def test_removal_or_extra_support_path_is_rejected(self):
        good = dict.fromkeys(V.ADDITIONS, 'A')
        for bad in ({**good, 'game/vehicle.gd': 'M'}, {**good, next(iter(good)): 'M'}, dict(list(good.items())[1:])):
            with self.assertRaises(ValueError): V.checked_source_delta(bad)


class EvidenceTests(unittest.TestCase):
    def test_actual_actions_identity_rejects_private_wrong_ref_or_retry(self):
        with tempfile.TemporaryDirectory() as folder:
            event = Path(folder) / 'event.json'; event.write_text('{"repository":{"private":false}}')
            env = {'GITHUB_ACTIONS': 'true', 'GITHUB_REPOSITORY': 'Khayom1/orom-game',
                   'GITHUB_REF': 'refs/heads/verification/orom-steering-visual-run', 'GITHUB_SHA': 'a' * 40,
                   'GITHUB_RUN_ATTEMPT': '1', 'GITHUB_RUN_ID': '123', 'GITHUB_EVENT_PATH': str(event)}
            self.assertEqual(V.action_identity('a' * 40, env)['workflow_run_id'], 123)
            for key, value in [('GITHUB_ACTIONS', 'false'), ('GITHUB_REF', 'refs/heads/main'), ('GITHUB_RUN_ATTEMPT', '2')]:
                with self.subTest(key=key), self.assertRaises(ValueError): V.action_identity('a' * 40, {**env, key: value})
            event.write_text('{"repository":{"private":true}}')
            with self.assertRaisesRegex(ValueError, 'not public'): V.action_identity('a' * 40, env)

    def test_original_check_counts_and_every_additional_boolean_are_strict(self):
        V.check_rows({'passed': True, 'checks': [{'passed': True}] * 120}, 120)
        for bad in ({'passed': True, 'checks': [{'passed': True}] * 119},
                    {'passed': True, 'checks': [{'passed': True}] * 119 + [{'passed': 1}]},
                    {'passed': True, 'checks': [{'passed': True}] * 120 + [{'passed': False}]}):
            with self.assertRaises(ValueError): V.check_rows(bad, 120, extra=True)

    def test_fixed_native_and_original_unfixed_six_arguments_are_kept(self):
        for stage in ('skin', 'steering'):
            argv = V.gate_argv(stage, Path('/engine'))
            self.assertEqual(argv[argv.index('--fixed-fps') + 1], '60')
            self.assertIn('--headless', argv)
        six = V.gate_argv('six', Path('/engine'))
        self.assertNotIn('--fixed-fps', six); self.assertNotIn('--write-movie', six)
        self.assertEqual(six[six.index('--resolution') + 1], '1280x720')
        thirteen = V.gate_argv('thirteen', Path('/engine'), movie=Path('/fresh/movie.avi'))
        self.assertEqual(thirteen[thirteen.index('--fixed-fps') + 1], '20')

    def test_display_success_requires_original_bounds_complete_argv_and_cleanup(self):
        argv = ['explicit engine', '--script', 'original observer']
        receipt = {'passed': True, 'command': argv, 'child_exit_code': 0, 'wrapper_exit_code': 0,
                   'timeout_seconds': 285, 'startup_timeout_seconds': 15, 'wrapper_sha256': V.DISPLAY_SHA,
                   'config_source_sha256': V.CONFIG_SHA, 'authority_removed': True,
                   'child_cleanup': {'reaped': True}, 'server_cleanup': {'reaped': True}}
        V.check_display(receipt, argv)
        for key, value in [('timeout_seconds', 286), ('command', argv + ['changed']), ('child_exit_code', -9),
                           ('authority_removed', False), ('child_cleanup', {'reaped': False}), ('wrapper_sha256', 'x')]:
            with self.subTest(key=key), self.assertRaises(ValueError): V.check_display({**receipt, key: value}, argv)

    def test_native_raw_errors_and_resource_leaks_are_hard_failures(self):
        for text in ('SCRIPT ERROR: fixture', 'SHADER ERROR: fixture', 'ERROR: native fixture',
                     'WARNING: ObjectDB instances leaked', 'ERROR: 2 resources still in use', 'Segmentation fault'):
            self.assertIsNotNone(V.ERRORS.search(text))
        self.assertIsNone(V.ERRORS.search('PASS actual fixture\nOROM_CABIN_RENDER_OK'))

    def test_image_path_cannot_escape_or_use_symlink(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder); (root / 'build').mkdir(); (root / 'other.png').write_bytes(b'fixture')
            (root / 'build/linked.png').symlink_to(root / 'other.png')
            for path in ('../other.png', 'nested/file.png', 'linked.png', 'missing.png', 'not-an-image.txt'):
                with self.subTest(path=path), self.assertRaises(ValueError): V.image_path(path, root)

    def test_images_bind_real_original_bytes_size_and_order(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder); (root / 'build').mkdir(); path = root / 'build/view.png'
            Image.new('RGB', (1280, 720), '#1e3344').save(path)
            row = {'view': 'one', 'file': 'view.png', 'sha256': V.sha(path)}
            self.assertEqual(len(V.check_images([row], ['one'], 'view', root)), 1)
            with self.assertRaises(ValueError): V.check_images([row], ['other'], 'view', root)
            with self.assertRaises(ValueError): V.check_images([{**row, 'sha256': '0' * 64}], ['one'], 'view', root)
            Image.new('RGB', (640, 360), '#1e3344').save(path); row['sha256'] = V.sha(path)
            with self.assertRaisesRegex(ValueError, 'dimensions'): V.check_images([row], ['one'], 'view', root)

    def test_raw_character_sources_are_bound_independently_of_tracked_source(self):
        report = {'passed': True, 'checks': [{'passed': True}] * 120, 'engine': '4.6.3-stable (official)',
                  'source_unchanged': True, 'source_hashes': {'raw.glb': 'original raw'}}
        before = {'source': {'tracked.gd': {'sha256': 'tracked'}}, 'raw_assets': {'raw.glb': {'sha256': 'original raw'}}}
        with mock.patch.object(V, 'expected_native_sources', side_effect=lambda stage, rows, root: {'raw.glb': rows['raw.glb']['sha256']}):
            self.assertEqual(V.verify_report('skin', report, before)['checks'], 120)
            before['raw_assets']['raw.glb']['sha256'] = 'tampered'
            with self.assertRaisesRegex(ValueError, 'source map'): V.verify_report('skin', report, before)

    def test_declared_source_map_empty_duplicate_or_missing_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder); path = root / 'qa.gd'
            for text in ('no declaration', 'const SOURCES := []', 'const SOURCES := ["a", "a"]'):
                path.write_text(text)
                with self.assertRaises(ValueError): V.declared('qa.gd', root=root)

    def test_serial_override_has_owned_identity_exact_bytes_and_finally_cleanup(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder); receipt = {}
            with self.assertRaisesRegex(RuntimeError, 'fixture interruption'):
                with V.serial_override(root, receipt):
                    self.assertEqual((root / 'override.cfg').read_bytes(), V.OVERRIDE_BYTES)
                    raise RuntimeError('fixture interruption')
            self.assertTrue(receipt['removed']); self.assertFalse((root / 'override.cfg').exists())
            (root / 'override.cfg').write_bytes(b'preexisting owner settings')
            with self.assertRaisesRegex(ValueError, 'preexisting'):
                with V.serial_override(root, {}): pass
            self.assertEqual((root / 'override.cfg').read_bytes(), b'preexisting owner settings')

    def test_serial_cleanup_does_not_delete_a_replaced_or_modified_file(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            with self.assertRaisesRegex(ValueError, 'identity/bytes'):
                with V.serial_override(root, {}): (root / 'override.cfg').write_bytes(b'changed while importer active')
            self.assertEqual((root / 'override.cfg').read_bytes(), b'changed while importer active')

    def movie_fixture(self):
        movie = Path('/synthetic/original.avi'); argv = V.gate_argv('thirteen', Path('/engine'), movie=movie)
        deltas = [1 / 24, 7 / 120, 1 / 24, 1 / 20]
        report = {'encoding_fps': 20, 'native_movie_path': str(movie),
                  'engine_arguments': ['--script', 'res://' + V.GATES['thirteen'][0]], 'frames_observed': 4,
                  'first_engine_drawn_frame': 0, 'last_engine_drawn_frame': 3,
                  'samples': [{'frame': i + 1, 'engine_drawn_frame': i, 'process_delta_seconds': d} for i, d in enumerate(deltas)]}
        probe = {'streams': [{'codec_type': 'video', 'codec_name': 'mjpeg', 'width': 1280, 'height': 720,
                              'avg_frame_rate': '20/1', 'r_frame_rate': '20/1', 'nb_read_frames': '7'}],
                 'format': {'duration': '.35'}}
        return report, probe, movie, argv

    def test_movie_uses_actual_frame_index_and_retained_jitter_not_each_delta_point05(self):
        result = V.verify_movie_metrics(*self.movie_fixture())
        self.assertEqual(result['decoded_frames'], 7)
        self.assertEqual(result['teardown_frames_after_last_index'], 3)
        self.assertIsNone(result['measured_gameplay_FPS'])

    def test_missing_frame_wrong_rate_or_extra_tail_cannot_pass_movie_audit(self):
        report, probe, movie, argv = self.movie_fixture()
        for key, value in [('nb_read_frames', '8'), ('avg_frame_rate', '60/1'), ('width', 640)]:
            bad = copy.deepcopy(probe); bad['streams'][0][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError): V.verify_movie_metrics(report, bad, movie, argv)
        report['samples'][1]['frame'] = 8
        with self.assertRaises(ValueError): V.verify_movie_metrics(report, probe, movie, argv)

    def test_movie_does_not_accept_unbounded_clock_drift_or_unknown_script(self):
        report, probe, movie, argv = self.movie_fixture()
        report['samples'][0]['process_delta_seconds'] = .2
        with self.assertRaisesRegex(ValueError, 'cadence'): V.verify_movie_metrics(report, probe, movie, argv)
        report, probe, movie, argv = self.movie_fixture(); report['engine_arguments'] = ['--script', 'other.gd']
        with self.assertRaisesRegex(ValueError, 'script'): V.verify_movie_metrics(report, probe, movie, argv)

    def test_actual_native_movie_banner_and_completion_cannot_be_replaced_by_a_report_flag(self):
        movie = Path('/synthetic/original.avi')
        text = ('Movie Maker mode enabled, recording movie in 1280×720 @ 20 FPS...\n'
                'Done recording movie at path: /synthetic/original.avi\n'
                '7 frames at 20 FPS (movie length: synthetic), recorded in synthetic.\n')
        self.assertEqual(V.verify_movie_banner(text, movie), 7)
        for bad in (text.replace('20 FPS...', '60 FPS...'), text.replace('1280×720', '640×360'),
                    text.replace('Done recording movie at path:', 'Missing completion:'),
                    text.replace('7 frames', 'no frames'), text + text):
            with self.assertRaises(ValueError): V.verify_movie_banner(bad, movie)

    def test_process_failure_timeout_and_owned_cleanup_are_preserved(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(V, 'ROOT', Path(folder)):
            root = Path(folder)
            failed = V.process([sys.executable, '-c', 'raise SystemExit(7)'], root / 'failed.log', 2, os.environ.copy())
            self.assertFalse(failed['passed']); self.assertEqual(failed['returncode'], 7); self.assertTrue(failed['reaped'])
            timed = V.process([sys.executable, '-c', 'import time; time.sleep(10)'], root / 'timed.log', .12, os.environ.copy(), .2, .2)
            self.assertFalse(timed['passed']); self.assertIn('TimeoutError', timed['failure']); self.assertTrue(timed['reaped'])

    def test_signal_between_popen_and_caller_assignment_still_has_registered_ownership(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(V, 'ROOT', Path(folder)):
            root = Path(folder); original = subprocess.Popen
            interrupted = False
            def interrupt_after_spawn(*args, **kwargs):
                nonlocal interrupted
                child = original(*args, **kwargs)
                if not interrupted and args[0][0] == sys.executable:
                    interrupted = True
                    signal.raise_signal(signal.SIGTERM)
                return child
            with mock.patch.object(V.subprocess, 'Popen', side_effect=interrupt_after_spawn):
                result = V.process([sys.executable, '-c', 'import time; time.sleep(10)'], root / 'interrupted.log', 2,
                                   os.environ.copy(), .2, .2)
            self.assertFalse(result['passed']); self.assertTrue(result['reaped'])
            self.assertIn('InterruptedError', result['failure'])
            self.assertTrue((root / 'interrupted.launch.json').is_file())
            self.assertIn(result['pid'], result['owned_processes'])
            persisted = json.loads((root / 'interrupted.process.json').read_text())
            self.assertFalse(persisted['passed']); self.assertFalse(persisted['cleanup_pending'])
            self.assertEqual(persisted['interruption_signals'], [signal.SIGTERM])

    def test_separate_session_descendant_is_stopped_even_if_wrapper_does_not_clean_it(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(V, 'ROOT', Path(folder)):
            root = Path(folder)
            nested = 'import signal,time; signal.signal(signal.SIGTERM,signal.SIG_IGN); time.sleep(30)'
            wrapper = 'import subprocess,sys,time; subprocess.Popen([sys.executable,"-c",%r],start_new_session=True); time.sleep(30)' % nested
            result = V.process([sys.executable, '-c', wrapper], root / 'nested.log', .3, os.environ.copy(), .2, .2)
            self.assertFalse(result['passed']); self.assertTrue(result['reaped'])
            self.assertGreaterEqual(len(result['owned_processes']), 2)
            self.assertEqual(result['cleanup']['remaining_running'], [])
            self.assertTrue(any(row['kill_sent'] for row in result['cleanup']['groups']))

    def test_exec_does_not_inherit_a_blocked_termination_mask(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(V, 'ROOT', Path(folder)):
            root = Path(folder)
            command = 'import pathlib; print(next(x for x in pathlib.Path("/proc/self/status").read_text().splitlines() if x.startswith("SigBlk:")))'
            result = V.process([sys.executable, '-c', command], root / 'mask.log', 2, os.environ.copy(), .2, .2)
            self.assertTrue(result['passed'], result)
            mask = int((root / 'mask.log').read_text().split(':')[1].strip(), 16)
            self.assertEqual(mask & (1 << (signal.SIGTERM - 1)), 0)

    def test_reused_pid_identity_is_not_an_owned_cleanup_target(self):
        current = V.process_identity(os.getpid())
        self.assertIsNotNone(current)
        self.assertIsNone(V.same_owned({**current, 'start_ticks': current['start_ticks'] + 1}))

    def test_failed_final_descendant_inventory_does_not_strand_a_stopped_owned_child(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(V, 'ROOT', Path(folder)):
            root = Path(folder); original = V.discover_owned_descendants; children = []
            original_spawn = subprocess.Popen
            def spawn(*args, **kwargs):
                child = original_spawn(*args, **kwargs); children.append(child); return child
            def inspect(pid, owned):
                identity = V.process_identity(pid)
                if identity is not None and identity['state'] in ('T', 't'):
                    raise RuntimeError('Synthetic final ancestry read failure after the actual STOP')
                return original(pid, owned)
            try:
                with mock.patch.object(V, 'discover_owned_descendants', side_effect=inspect), mock.patch.object(V.subprocess, 'Popen', side_effect=spawn):
                    result = V.process([sys.executable, '-c', 'import time; time.sleep(30)'], root / 'inventory.log', .15,
                                       os.environ.copy(), .2, .2)
                self.assertFalse(result['passed']); self.assertTrue(result['reaped'])
                self.assertFalse(result['cleanup']['inventory_complete'])
                self.assertIn('after the actual STOP', result['cleanup']['inventory_failure'])
                self.assertEqual(result['cleanup']['remaining_running'], [])
            finally:
                for child in children:
                    if child.poll() is None:
                        os.killpg(child.pid, signal.SIGKILL)
                    child.wait(timeout=2)


class ActualInterruptionTests(unittest.TestCase):
    """Real OS signals and Python subprocesses; all Godot inputs are synthetic."""
    def spawn_controller(self, root, body):
        setup = ('import importlib.util,json,os,sys,time\n'
                 'from pathlib import Path\n'
                 'spec=importlib.util.spec_from_file_location("real_signal_fixture",%r)\n'
                 'V=importlib.util.module_from_spec(spec); spec.loader.exec_module(V)\n'
                 'root=Path(%r); V.ROOT=root; V.OUT=root/"out"\n' %
                 (str(ROOT / 'tools/run_steering_visual_verification.py'), str(root)))
        return subprocess.Popen([sys.executable, '-c', setup + body], stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)

    def ready(self, child, marker):
        deadline = time.monotonic() + 5
        while not marker.exists() and child.poll() is None and time.monotonic() < deadline:
            time.sleep(.01)
        self.assertTrue(marker.exists(), 'Python fixture did not reach its real interruption point')

    def release(self, child):
        if child.poll() is None:
            os.killpg(child.pid, signal.SIGKILL)
        child.communicate(timeout=2)

    def final_validation_signal(self, signum):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            body = '''
V.action_identity=lambda commit: {'verification_commit':commit}
V.prior=lambda *args: None
V.original_raw_proof=lambda *args: {'synthetic':True}
os.environ['RUNNER_TEMP']=str(root/'tmp'); os.environ['GITHUB_RUN_ID']='123'
calls=0
def fake_inputs(*args):
    global calls
    calls+=1
    if calls==2:
        (root/'hashing-ready').write_text('Real interruption point during synthetic final input hashing')
        time.sleep(30)
    return {'source':{},'raw_assets':{},'engine_sha256':'synthetic','imported':{},'asset_sidecars':{},'baked':{}}
V.inputs=fake_inputs
raise SystemExit(V.stage_run('assets','a'*40,Path('/synthetic-never-launched-engine')))
'''
            child = self.spawn_controller(root, body)
            try:
                self.ready(child, root / 'hashing-ready')
                before = json.loads((root / 'out/assets.json').read_text())
                self.assertFalse(before['passed']); self.assertEqual(before['phase'], 'final_validation')
                self.assertTrue(before['body_validated']); self.assertFalse(before['final_validation_complete'])
                began = time.monotonic(); os.kill(child.pid, signum)
                stdout, stderr = child.communicate(timeout=3)
                self.assertEqual(child.returncode, 1, stderr.decode())
                self.assertLess(time.monotonic() - began, 3)
                result = json.loads((root / 'out/assets.json').read_text())
                self.assertFalse(result['passed']); self.assertFalse(result['final_validation_complete'])
                self.assertTrue(result['interrupted']); self.assertEqual(result['interruption_signal'], signum)
                self.assertEqual(result['interrupted_phase'], 'final_validation')
                self.assertIn('OROM_STEERING_ACTIONS_FAILED', stdout.decode())
                self.assertNotIn('OROM_STEERING_ACTIONS_OK', stdout.decode())
            finally:
                self.release(child)

    def test_actual_sigterm_during_final_validation_retains_failed_phase_without_waiting_for_hash(self):
        self.final_validation_signal(signal.SIGTERM)

    def test_actual_sigint_during_final_validation_is_failure_not_acceptance(self):
        self.final_validation_signal(signal.SIGINT)

    def test_actual_controller_signal_releases_two_detached_python_children_and_keeps_unrelated_witness(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            nested = 'import signal,time; signal.signal(signal.SIGTERM,signal.SIG_IGN); time.sleep(30)'
            wrapper = ('import subprocess,sys,time\nfrom pathlib import Path\n'
                       'children=[subprocess.Popen([sys.executable,"-c",%r],start_new_session=True) for _ in range(2)]\n'
                       'Path(%r).write_text("ready")\ntime.sleep(30)\n' % (nested, str(root / 'children-ready')))
            body = ('result=V.process([sys.executable,"-c",%r],root/"signal.log",8,os.environ.copy(),.3,.3)\n'
                    '(root/"result.json").write_text(json.dumps(result))\n'
                    'raise SystemExit(0 if result["passed"] else 1)\n' % wrapper)
            witness = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'], start_new_session=True)
            child = self.spawn_controller(root, body)
            try:
                self.ready(child, root / 'children-ready')
                os.kill(child.pid, signal.SIGTERM)
                stdout, stderr = child.communicate(timeout=3)
                self.assertEqual(child.returncode, 1, stderr.decode())
                result = json.loads((root / 'result.json').read_text())
                self.assertFalse(result['passed']); self.assertTrue(result['reaped'])
                self.assertFalse(result['cleanup_pending']); self.assertGreaterEqual(len(result['owned_processes']), 3)
                self.assertEqual(result['cleanup']['remaining_running'], [])
                self.assertIsNone(witness.poll(), 'An unrelated process was incorrectly included in owned cleanup')
                persisted = json.loads((root / 'signal.process.json').read_text())
                self.assertFalse(persisted['passed']); self.assertTrue(persisted['reaped'])
                self.assertEqual(persisted['interruption_signals'], [signal.SIGTERM])
            finally:
                self.release(child)
                self.release(witness)


if __name__ == '__main__':
    unittest.main()
