#!/usr/bin/env python3
"""Run actual ENet peers, with no renderer or external server, and collect evidence."""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=os.environ.get('OROM_GODOT', 'godot'))
    args = parser.parse_args()
    output = ROOT / 'build/lan'
    output.mkdir(parents=True, exist_ok=True)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as reservation:
        reservation.bind(('127.0.0.1', 0))
        port = reservation.getsockname()[1]
    nonce = secrets.token_hex(5)
    processes: list[tuple[str, subprocess.Popen, object]] = []
    try:
        for role in ('host', 'client', 'observer'):
            (output / f'{role}.json').unlink(missing_ok=True)
            log = (output / f'{role}.log').open('w')
            cmd = [args.godot, '--headless', '--path', str(ROOT), '--script',
                   'res://qa/lan_peer.gd', '--', role, str(port), nonce]
            process = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, cwd=ROOT)
            processes.append((role, process, log))
            if role == 'host':
                time.sleep(0.5)
        deadline = time.monotonic() + 55
        while any(process.poll() is None for _, process, _ in processes) and time.monotonic() < deadline:
            time.sleep(0.15)
        results = []
        failed = False
        for role, process, log in processes:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=5)
                failed = True
            log.close()
            text = (output / f'{role}.log').read_text()
            file = output / f'{role}.json'
            result = json.loads(file.read_text()) if file.exists() else {'role': role, 'failures': ['No report']}
            result['exit_code'] = process.returncode
            result['error_log'] = any(word in text for word in ('SCRIPT ERROR', 'Parse Error', 'ERROR:'))
            failed |= process.returncode != 0 or result['error_log'] or bool(result['failures'])
            results.append(result)
            print(json.dumps(result, ensure_ascii=False))
        report = {'transport': 'ENet UDP', 'instances': 3, 'address': '127.0.0.1',
                  'physical_android_devices_tested': False, 'microphone_capture_tested': False,
                  'voice_evidence': 'Deterministic PCM samples transmitted through real ENet call relay; no microphone quality claim',
                  'passed': not failed, 'peers': results}
        (output / 'results.json').write_text(json.dumps(report, indent=2, ensure_ascii=False) + '\n')
        print('OROM_LAN_MULTIPROCESS_OK' if not failed else 'OROM_LAN_MULTIPROCESS_FAILED')
        return int(failed)
    finally:
        for _, process, log in processes:
            if process.poll() is None:
                process.kill()
                process.wait(timeout=5)
            if not log.closed:
                log.close()


if __name__ == '__main__':
    raise SystemExit(main())
