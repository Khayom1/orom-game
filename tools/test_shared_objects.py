#!/usr/bin/env python3
"""Two real production worlds validate finite-object authority over local ENet."""
import argparse
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("OROM_GODOT", "godot"))
    args = parser.parse_args()
    output = ROOT / "build/shared-objects"
    output.mkdir(parents=True, exist_ok=True)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as reservation:
        reservation.bind(("127.0.0.1", 0))
        port = reservation.getsockname()[1]
    peers = []
    with tempfile.TemporaryDirectory(prefix="orom-shared-objects-") as userdata:
        try:
            for role in ("host", "client"):
                (output / f"{role}.json").unlink(missing_ok=True)
                log = (output / f"{role}.log").open("w")
                env = os.environ.copy()
                env["XDG_DATA_HOME"] = str(Path(userdata) / role)
                command = [args.godot, "--headless", "--path", str(ROOT), "--script",
                           "res://qa/shared_objects_peer.gd", "--", role, str(port)]
                process = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT, cwd=ROOT, env=env)
                peers.append((role, process, log))
                if role == "host":
                    time.sleep(0.8)
            deadline = time.monotonic() + 110
            while any(process.poll() is None for _, process, _ in peers) and time.monotonic() < deadline:
                time.sleep(0.15)
            reports = []
            passed = True
            for role, process, log in peers:
                if process.poll() is None:
                    process.terminate()
                    process.wait(timeout=5)
                log.close()
                text = (output / f"{role}.log").read_text()
                path = output / f"{role}.json"
                result = json.loads(path.read_text()) if path.exists() else {"role": role, "passed": False, "checks": []}
                result["exit_code"] = process.returncode
                result["error_log"] = any(word in text for word in ("SCRIPT ERROR", "Parse Error", "ERROR:"))
                passed &= result["passed"] and process.returncode == 0 and not result["error_log"]
                reports.append(result)
                print(json.dumps({"role": role, "passed": result["passed"], "checks": len(result["checks"]),
                                  "exit_code": process.returncode, "error_log": result["error_log"]}), flush=True)
            report = {"passed": passed, "peers": reports, "physical_android_devices_tested": False,
                      "scope": "Two actual Godot main scenes; animation contact, ENet claims, host rigid-water physics and bird snapshots"}
            (output / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
            print("OROM_SHARED_OBJECTS_OK" if passed else "OROM_SHARED_OBJECTS_FAILED")
            return int(not passed)
        finally:
            for _, process, log in peers:
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=5)
                if not log.closed:
                    log.close()


if __name__ == "__main__":
    raise SystemExit(main())
