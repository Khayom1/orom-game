#!/usr/bin/env python3
"""Two full rural worlds over real loopback ENet; staged positions, actual authority."""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.environ.get('OROM_GODOT', 'godot'))
    args = parser.parse_args()
    output = ROOT / 'build/rural-lan'
    output.mkdir(parents=True, exist_ok=True)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as reservation:
        reservation.bind(('127.0.0.1', 0))
        port = reservation.getsockname()[1]
    peers: list[tuple[str, subprocess.Popen, object]] = []
    with tempfile.TemporaryDirectory(prefix='orom-rural-lan-') as userdata:
        try:
            for role in ('host', 'client'):
                (output / f'{role}.json').unlink(missing_ok=True)
                log = (output / f'{role}.log').open('w')
                env = os.environ.copy()
                env['XDG_DATA_HOME'] = str(Path(userdata) / role)
                process = subprocess.Popen(
                    [args.godot, '--headless', '--verbose', '--path', str(ROOT), '--script',
                     'res://qa/rural_lan_peer.gd', '--', role, str(port)],
                    stdout=log, stderr=subprocess.STDOUT, cwd=ROOT, env=env)
                peers.append((role, process, log))
                if role == 'host':
                    time.sleep(0.8)
            deadline = time.monotonic() + 220
            while any(process.poll() is None for _, process, _ in peers) and time.monotonic() < deadline:
                time.sleep(0.15)
            reports = []
            passed = True
            for role, process, log in peers:
                timed_out = process.poll() is None
                if timed_out:
                    process.terminate()
                    process.wait(timeout=5)
                log.close()
                text = (output / f'{role}.log').read_text()
                result_path = output / f'{role}.json'
                result = json.loads(result_path.read_text()) if result_path.exists() else {'role': role, 'passed': False, 'checks': []}
                result.update(exit_code=process.returncode, timed_out=timed_out,
                              error_log=any(value in text for value in ('SCRIPT ERROR', 'Parse Error', 'ERROR:', 'above the MTU', 'ObjectDB instances leaked')))
                passed &= result['passed'] and process.returncode == 0 and not result['error_log'] and not timed_out
                reports.append(result)
                print(json.dumps({'role': role, 'passed': result['passed'], 'exit_code': process.returncode,
                                  'checks': len(result['checks']), 'error_log': result['error_log'], 'timed_out': timed_out}, ensure_ascii=False))
            report = {'passed': passed, 'peers': reports, 'physical_android_devices_tested': False,
                      'scope': 'Two native headless production scenes over loopback ENet; real streamed villages and authority; disclosed position staging'}
            (output / 'results.json').write_text(json.dumps(report, indent=2, ensure_ascii=False) + '\n')
            print('OROM_RURAL_LAN_OK' if passed else 'OROM_RURAL_LAN_FAILED')
            return int(not passed)
        finally:
            for _, process, log in peers:
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=5)
                if not log.closed:
                    log.close()


if __name__ == '__main__':
    raise SystemExit(main())
