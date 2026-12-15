#!/usr/bin/env python3
"""Run owner-style shipping benchmark QA in isolated userdata and real time."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
ENGINE_SHA256 = 'f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3'
ERROR = re.compile(r'SCRIPT ERROR|Parse Error|ERROR:|ObjectDB instances leaked|resources still in use at exit|Segmentation fault', re.I)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.environ.get('OROM_GODOT', 'godot'))
    parser.add_argument('--local-render', action='store_true', help='Use the repository local Xorg wrapper; CI uses its own DISPLAY')
    args = parser.parse_args()
    engine = Path(shutil.which(args.godot) or args.godot).resolve()
    before = hashlib.sha256(engine.read_bytes()).hexdigest()
    if before != ENGINE_SHA256:
        raise ValueError('The pinned official Godot4.6.3 binary is required')
    output = ROOT / 'build/performance-render.json'
    output.parent.mkdir(exist_ok=True)
    output.unlink(missing_ok=True)
    with tempfile.TemporaryDirectory(prefix='orom-device-qa-') as userdir:
        env = os.environ.copy()
        env.update(XDG_DATA_HOME=userdir, OROM_PERFORMANCE_QA_USERDATA=userdir,
                   OROM_GODOT=str(engine), OROM_RENDER_METHOD='mobile', OROM_RENDER_TIMEOUT='290')
        if args.local_render:
            command = [sys.executable, str(ROOT / 'tools/local_render.py'), '--script', 'res://qa/performance_capture.gd']
        else:
            command = [str(engine), '--verbose', '--audio-driver', 'Dummy', '--path', str(ROOT),
                       '--rendering-method', 'mobile', '--rendering-driver', 'vulkan',
                       '--resolution', '1280x720', '--script', 'res://qa/performance_capture.gd']
        result = subprocess.run(command, cwd=ROOT, env=env, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=300)
    log = ROOT / 'build/performance-render.log'
    log.write_text(result.stdout)
    after = hashlib.sha256(engine.read_bytes()).hexdigest()
    report = json.loads(output.read_text()) if output.exists() else {'passed': False, 'checks': []}
    clean = ERROR.search(result.stdout) is None
    passed = (report.get('passed') is True and report.get('source_unchanged') is True
              and report.get('renderer') == 'mobile' and bool(report.get('checks'))
              and all(row.get('passed') is True for row in report['checks'])
              and result.returncode == 0 and clean and before == after
              and 'OROM_PERFORMANCE_RENDER_OK' in result.stdout)
    receipt = {'passed': passed, 'exit_code': result.returncode, 'clean_log': clean,
               'engine_sha256': before, 'engine_unchanged': before == after,
               'raw_log_sha256': hashlib.sha256(log.read_bytes()).hexdigest(),
               'native_report_sha256': hashlib.sha256(output.read_bytes()).hexdigest() if output.exists() else None,
               'isolated_user_data': True, 'inspection_mode': False, 'fixed_fps': False,
               'scope': 'Real software-rendered shipping-mode instrumentation QA. No physical GalaxyA35 performance claim.'}
    (ROOT / 'build/performance-render-proof.json').write_text(json.dumps(receipt, indent=2) + '\n')
    print(json.dumps(receipt), flush=True)
    if not passed:
        print(result.stdout[-16000:], flush=True)
    print('OROM_PERFORMANCE_CAPTURE_OK' if passed else 'OROM_PERFORMANCE_CAPTURE_FAILED', flush=True)
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
