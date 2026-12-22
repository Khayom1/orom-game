#!/usr/bin/env python3
"""Actual normal-main FPS preferences across three isolated cold processes."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
ENGINE_SHA256 = 'f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3'
ERROR = re.compile(r'SCRIPT ERROR|Parse Error|ERROR:|ObjectDB instances leaked|resources still in use at exit|Segmentation fault', re.I)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.environ.get('OROM_GODOT', 'godot'))
    args = parser.parse_args()
    engine = Path(shutil.which(args.godot) or args.godot).resolve()
    before = hashlib.sha256(engine.read_bytes()).hexdigest()
    if before != ENGINE_SHA256:
        raise ValueError('The official pinned Godot4.6.3 binary is required')
    reports = []
    (ROOT / 'build').mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='orom-fps-cold-') as userdir:
        env = os.environ.copy()
        env['XDG_DATA_HOME'] = userdir
        env['OROM_PERFORMANCE_QA_USERDATA'] = userdir
        for phase in ('write', 'read', 'off'):
            output = ROOT / f'build/performance-settings-{phase}.json'
            output.unlink(missing_ok=True)
            result = subprocess.run([str(engine), '--headless', '--verbose', '--audio-driver', 'Dummy',
                                     '--path', str(ROOT), '--script', 'res://qa/performance_settings_test.gd',
                                     '--', phase], env=env, text=True, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, timeout=45)
            log = ROOT / f'build/performance-settings-{phase}.log'
            log.write_text(result.stdout)
            report = json.loads(output.read_text()) if output.exists() else {'passed': False}
            report.update(exit_code=result.returncode, clean_log=ERROR.search(result.stdout) is None,
                          raw_log_sha256=hashlib.sha256(log.read_bytes()).hexdigest())
            report['passed'] = (report.get('passed') is True and report.get('source_unchanged') is True
                                and bool(report.get('checks')) and all(c.get('passed') is True for c in report['checks'])
                                and report['clean_log'] and result.returncode == 0
                                and 'OROM_PERFORMANCE_SETTINGS_PHASE_OK' in result.stdout)
            reports.append(report)
            print(json.dumps({'phase': phase, 'passed': report['passed'], 'checks': len(report.get('checks', []))}), flush=True)
            if not report['passed']:
                print(result.stdout[-14000:], flush=True)
                break
    after = hashlib.sha256(engine.read_bytes()).hexdigest()
    passed = len(reports) == 3 and all(row['passed'] for row in reports) and before == after
    inventories = [row.get('source_hashes') for row in reports]
    passed = passed and bool(inventories) and all(value == inventories[0] for value in inventories)
    report = {'passed': passed, 'native_processes': len(reports), 'phases': reports,
              'engine_sha256': before, 'engine_unchanged': before == after,
              'source_hashes': inventories[0] if inventories else {}, 'source_unchanged': passed,
              'scope': 'Ordinary main scenes with shipping audio/AI/autosave enabled; actual config persistence. Not physical-device FPS.'}
    (ROOT / 'build/performance-settings.json').write_text(json.dumps(report, indent=2, ensure_ascii=False) + '\n')
    print('OROM_PERFORMANCE_SETTINGS_OK' if passed else 'OROM_PERFORMANCE_SETTINGS_FAILED', flush=True)
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
