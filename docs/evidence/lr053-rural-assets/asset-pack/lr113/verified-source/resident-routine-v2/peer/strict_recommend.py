#!/usr/bin/env python3
"""Local strict archival query. Read one synthetic packet once; only an inert HOLD may be emitted."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).absolute().parent
AUDIT_HASH = "f3335514d5b53380a185e1667ae8f6e54d6899f7a90ab95bf395c6cfbd32ee46"


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False, description=__doc__)
    parser.add_argument("--shared", required=True, type=Path)
    parser.add_argument("--stock-git", required=True, type=Path)
    args = parser.parse_args()
    try:
        ref = HERE / "audit_routine.py"
        if not sys.flags.isolated or not sys.dont_write_bytecode or ref.is_symlink() or hashlib.sha256(ref.read_bytes()).hexdigest() != AUDIT_HASH:
            raise ValueError("use the exact peer bundle with -IB")
        sys.path.insert(0, str(HERE))
        import audit_routine as peer
        peer.read(HERE / "strict_probe.py", peer.PEERS["strict_probe.py"])
        import strict_probe as guard
        # No second path read; the validated scalar object is the evaluator input.
        row = guard.check_packet(sys.stdin.buffer.read(guard.MAX+1))
        shared, db = args.shared.absolute(), args.stock_git.absolute()
        root = shared/"orom-lr106-resident-routine-v2"
        data = peer.inspect_freeze(root)
        src = data[peer.GD].decode()
        peer.pure(src)
        sys.path.insert(0, str(root))
        import recommend_routine as original
        pins, stock, related, text = original.P.pin(db, shared)
        snap = original.P.build_snapshot(pins, stock, related)
        peer.need(text == src and peer.dump(snap) == data[peer.SNAP], "archived cut moved")
        roles = snap["covered_roles"]
        storm = any(row[k] > float(boundary) for k, boundary in guard.WEATHER.items())
        want = peer.expected(row["actor_id"], row["minute"], row["ordinary_stock_priority"],
                             row["was_working"], storm, roles)
        result = original.evaluate(row, snap, original.policy(src))
        peer.check_response(row, result, want, roles, guard)
        sys.stdout.buffer.write(peer.dump(result))
        return 3
    except (OSError, ValueError, ImportError, TypeError, KeyError, IndexError, SyntaxError,
            OverflowError, RecursionError, subprocess.SubprocessError):
        print("INVALID_INERT_QUERY", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
