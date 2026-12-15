#!/usr/bin/env python3
"""Run an explicit child command on one owned, authenticated dummy Xorg display.

No engine, project import, benchmark, or rendering command is selected here.
The caller supplies argv after --. The wrapper retains its actual child status,
bounded readiness/timeout evidence, and shuts down its process groups in finally.
"""
from __future__ import annotations

import argparse
import ast
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import signal
import socket
import subprocess
import sys
import time


class Terminated(Exception):
    pass


def sha256(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def configuration(path):
    source = Path(path).read_text(encoding='utf-8')
    values = []
    for node in ast.parse(source).body:
        if isinstance(node, ast.Assign) and any(isinstance(target, ast.Name) and target.id == 'CONFIG' for target in node.targets):
            values.append(ast.literal_eval(node.value))
    if len(values) != 1 or not isinstance(values[0], str) or 'Driver "dummy"' not in values[0] or '1280x720' not in values[0]:
        raise RuntimeError('Expected the existing literal dummy-display CONFIG')
    return values[0]


def free_display():
    for _ in range(40):
        number = 200 + secrets.randbelow(1800)
        if Path('/tmp/.X%d-lock' % number).exists():
            continue
        with socket.socket() as probe:
            try:
                probe.bind(('127.0.0.1', 6000 + number))
            except OSError:
                continue
        return number
    raise RuntimeError('No unused bounded dummy display was found')


def stop_group(process):
    if process is None:
        return {'started': False, 'reaped': True}
    result = {'started': True, 'pid': process.pid, 'termination_sent': False, 'kill_sent': False}
    # The process-group leader was created with start_new_session=True. A child
    # that has already exited can still have descendants, so always signal its
    # owned group; never signal an inherited/current-process group.
    try:
        os.killpg(process.pid, signal.SIGTERM)
        result['termination_sent'] = True
    except ProcessLookupError:
        pass
    deadline = time.monotonic() + 5
    while True:
        process.poll()  # Reap the leader before checking for remaining descendants.
        try:
            os.killpg(process.pid, 0)
        except ProcessLookupError:
            break
        if time.monotonic() >= deadline:
            os.killpg(process.pid, signal.SIGKILL)
            result['kill_sent'] = True
            break
        time.sleep(.05)
    process.wait(timeout=5)
    result.update({'return_code': process.returncode, 'reaped': process.poll() is not None})
    return result


def write_json(path, data):
    temporary = Path(str(path) + '.tmp')
    temporary.write_text(json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False) + '\n')
    temporary.replace(path)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('--config-source', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--cwd', type=Path, default=Path.cwd())
    parser.add_argument('--timeout', type=float, default=1800)
    parser.add_argument('--startup-timeout', type=float, default=15)
    parser.add_argument('command', nargs=argparse.REMAINDER)
    args = parser.parse_args(argv)
    command = args.command[1:] if args.command[:1] == ['--'] else args.command
    if not command or not 1 <= args.timeout <= 3600 or not 1 <= args.startup_timeout <= 30:
        parser.error('Supply an explicit command and bounded timeout')
    for executable in ('Xorg', 'xauth', 'xdpyinfo'):
        if shutil.which(executable) is None:
            parser.error('Missing display prerequisite: ' + executable)
    if args.output.exists() or not args.cwd.is_dir():
        parser.error('Output must be fresh and cwd must exist')
    config_text = configuration(args.config_source)
    args.output.mkdir(parents=True, mode=0o700)
    config = args.output / 'xorg.conf'
    config.write_text(config_text)
    authority = args.output / 'authority'
    authority.touch(mode=0o600)
    number = free_display()
    env = os.environ.copy()
    env.update(DISPLAY='127.0.0.1:' + str(number), XAUTHORITY=str(authority.resolve()), LIBGL_ALWAYS_SOFTWARE='1')
    receipt = {'schema': 'orom-owned-local-display-v1', 'started_utc': datetime.now(timezone.utc).isoformat(),
               'command': command, 'cwd': str(args.cwd.resolve()), 'display': env['DISPLAY'],
               'config_source': str(args.config_source.resolve()), 'config_source_sha256': sha256(args.config_source),
               'config_sha256': sha256(config), 'wrapper_sha256': sha256(__file__),
               'display_authentication': 'MIT-MAGIC-COOKIE-1; temporary cookie deleted after shutdown',
               'timeout_seconds': args.timeout, 'startup_timeout_seconds': args.startup_timeout,
               'engine_automatically_selected': False, 'workflow_run_id': None, 'passed': False}
    server = child = None
    started = time.monotonic()
    exit_code = 2
    previous_term = signal.getsignal(signal.SIGTERM)
    def terminate_signal(_number, _frame):
        raise Terminated('Received SIGTERM')
    signal.signal(signal.SIGTERM, terminate_signal)
    try:
        subprocess.run(['xauth', '-f', str(authority), 'add', env['DISPLAY'], 'MIT-MAGIC-COOKIE-1', secrets.token_hex(16)],
                       check=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=5)
        server_argv = ['Xorg', ':' + str(number), '-noreset', '-nolisten', 'unix', '-nolisten', 'local', '-listen', 'tcp',
                       '-auth', str(authority.resolve()), '-logfile', str((args.output / 'xorg.log').resolve()),
                       '-config', str(config.resolve())]
        with (args.output / 'server.log').open('wb') as server_log, (args.output / 'child.log').open('wb') as child_log:
            server = subprocess.Popen(server_argv, stdin=subprocess.DEVNULL, stdout=server_log, stderr=subprocess.STDOUT,
                                      start_new_session=True)
            deadline = time.monotonic() + args.startup_timeout
            while True:
                if server.poll() is not None:
                    raise RuntimeError('Owned Xorg exited before readiness; inspect server/xorg logs')
                try:
                    with socket.create_connection(('127.0.0.1', 6000 + number), .2):
                        break
                except OSError:
                    if time.monotonic() >= deadline:
                        raise TimeoutError('Owned Xorg did not become ready')
                    time.sleep(.05)
            info = subprocess.run(['xdpyinfo'], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=5)
            (args.output / 'display-info.log').write_bytes(info.stdout)
            if info.returncode != 0 or not re.search(rb'dimensions:\s+1280x720\s+pixels', info.stdout):
                raise RuntimeError('Authenticated actual1280x720 display verification failed')
            receipt['display_ready_seconds'] = time.monotonic() - started
            print('OROM_OWNED_DISPLAY_READY ' + env['DISPLAY'], flush=True)
            child = subprocess.Popen(command, cwd=args.cwd, env=env, stdin=subprocess.DEVNULL,
                                     stdout=child_log, stderr=subprocess.STDOUT, start_new_session=True)
            child_started = time.monotonic()
            while child.poll() is None:
                if server.poll() is not None:
                    raise RuntimeError('Owned Xorg stopped while its child was running')
                if time.monotonic() - child_started >= args.timeout:
                    raise TimeoutError('Explicit child exceeded the bounded wall deadline')
                time.sleep(.05)
            exit_code = child.returncode if child.returncode >= 0 else 128 - child.returncode
            receipt.update(child_exit_code=child.returncode, child_seconds=time.monotonic() - child_started,
                           passed=child.returncode == 0)
    except (KeyboardInterrupt, Terminated) as error:
        exit_code = 130 if isinstance(error, KeyboardInterrupt) else 143
        receipt['error'] = str(error) or type(error).__name__
    except (OSError, RuntimeError, TimeoutError, subprocess.SubprocessError) as error:
        receipt['error'] = str(error)
        exit_code = 124 if isinstance(error, (TimeoutError, subprocess.TimeoutExpired)) else 2
    finally:
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        for label, process in (('child_cleanup', child), ('server_cleanup', server)):
            try:
                receipt[label] = stop_group(process)
            except (OSError, subprocess.SubprocessError) as error:
                receipt[label] = {'reaped': False, 'error': str(error)}
                receipt['passed'] = False
                exit_code = 2
        authority.unlink(missing_ok=True)
        receipt.update(wrapper_exit_code=exit_code, elapsed_seconds=time.monotonic() - started,
                       authority_removed=not authority.exists(), finished_utc=datetime.now(timezone.utc).isoformat())
        receipt['logs'] = {path.name: {'bytes': path.stat().st_size, 'sha256': sha256(path)}
                           for path in args.output.iterdir() if path.is_file()}
        write_json(args.output / 'display-receipt.json', receipt)
        signal.signal(signal.SIGTERM, previous_term)
    print(('OROM_OWNED_DISPLAY_OK ' if exit_code == 0 else 'OROM_OWNED_DISPLAY_FAILED ') + str(args.output), flush=True)
    return exit_code


if __name__ == '__main__':
    raise SystemExit(main())
