#!/usr/bin/env python3
"""Receive one bounded payload without terminal echo, forward through a pipe.

The command runner closes non-TTY stdin. This launcher owns its PTY settings;
the actual collector receives a non-TTY pipe. Payloads are never printed/saved.
"""
import os
import signal
import subprocess
import sys
import termios


def main():
    if len(sys.argv) < 2 or not sys.stdin.isatty():
        raise SystemExit("A collector command and owned terminal are required")
    fd = sys.stdin.fileno()
    original = termios.tcgetattr(fd)
    private = termios.tcgetattr(fd)
    private[3] &= ~(termios.ECHO | termios.ECHONL | termios.ICANON)
    private[6][termios.VMIN] = 1
    private[6][termios.VTIME] = 0
    def timed_out(_sig, _frame):
        raise TimeoutError("Payload not received within sixty seconds")
    old_signal = signal.signal(signal.SIGALRM, timed_out)
    try:
        termios.tcsetattr(fd, termios.TCSANOW, private)
        signal.alarm(60)
        print("READY: echo disabled; collector input will be a pipe", flush=True)
        payload = bytearray()
        while len(payload) <= 128 * 1024:
            chunk = os.read(fd, 4096)
            if not chunk:
                raise ValueError("Input ended before one complete payload")
            payload.extend(chunk)
            if b"\n" in chunk:
                break
        signal.alarm(0)
        if not payload.endswith(b"\n") or payload.count(b"\n") != 1 or len(payload) > 128 * 1024:
            raise ValueError("Expected one bounded JSON line")
        result = subprocess.run(sys.argv[1:], input=bytes(payload), timeout=250, check=False)
        payload.clear()
        return result.returncode
    finally:
        signal.alarm(0)
        signal.signal(signal.SIGALRM, old_signal)
        termios.tcsetattr(fd, termios.TCSANOW, original)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, OSError, TimeoutError, subprocess.TimeoutExpired):
        print("Artifact input bridge failed; payload omitted", file=sys.stderr)
        sys.exit(1)
