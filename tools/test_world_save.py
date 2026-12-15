#!/usr/bin/env python3
"""Cold native process boundary, corrupted-file recovery, and offline isolation."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--godot', default='godot')
args = p.parse_args()
reports = []
with tempfile.TemporaryDirectory(prefix='orom-world-cold-') as userdir:
    env = os.environ.copy()
    env['XDG_DATA_HOME'] = userdir
    for phase in ('write', 'read'):
        dest = ROOT / f'build/world-save-{phase}.log'
        result = subprocess.run([args.godot, '--headless', '--path', str(ROOT), '--script',
                                 'res://qa/world_save_test.gd', '--', phase],
                                env=env, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=145)
        dest.write_text(result.stdout)
        path = ROOT / f'build/world-save-{phase}.json'
        data = json.loads(path.read_text()) if path.exists() else {'passed': False}
        data['exit_code'] = result.returncode
        data['clean_log'] = not any(x in result.stdout for x in ('ERROR:', 'SCRIPT ERROR', 'leaked'))
        data['passed'] = data['passed'] and result.returncode == 0 and data['clean_log']
        reports.append(data)
        print(json.dumps({'phase': phase, 'passed': data['passed'], 'checks': len(data.get('checks', [])),
                          'exit_code': result.returncode, 'clean_log': data['clean_log']}), flush=True)
        if not data['passed']:
            print(result.stdout[-12000:], flush=True)
            break
passed = len(reports) == 2 and all(r['passed'] for r in reports)
(ROOT / 'build/world-save.json').write_text(json.dumps({'passed': passed, 'native_processes': len(reports),
    'phases': reports}, indent=2) + '\n')
print('OROM_WORLD_COLD_SAVE_OK' if passed else 'OROM_WORLD_COLD_SAVE_FAIL', flush=True)
raise SystemExit(0 if passed else 1)
