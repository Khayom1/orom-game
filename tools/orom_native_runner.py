#!/usr/bin/env python3
"""Exact-source, isolated OROM Godot checks with a cooperative Linux lease."""
from __future__ import annotations

import argparse
import ctypes
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import resource
import select
import signal
import stat
import subprocess
import sys
import tarfile
import tempfile
import time

ENV = {"PATH": "/usr/local/bin:/usr/bin:/bin", "LANG": "C.UTF-8", "TZ": "UTC"}
GIT_ENV = {**ENV, "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
           "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0"}
VERSION = "4.6.3.stable.official.7d41c59c4"
MIB = 1024 * 1024
ORIGIN = re.compile(r"(?:https://github\.com/|ssh://git@github\.com/|git@github\.com:)"
                    r"khayom1/orom-game(?:\.git)?/?\Z", re.I)
ASSET_PATH = re.compile(
    r"assets/(?:visual/(?:lighting\.hdr|ground_(?:diff|normal|rough)\.jpg|panorama_[48]k\.jpg|"
    r"rock/(?:rock\.glb|rock_rock_07_(?:arm|diff|nor)_1k\.jpg))|"
    r"characters/(?:(?:companion|firuz|kamol|manizha|nilufar|player(?:_arms)?|visitor)\.glb|"
    r"textures/[a-z0-9_]+\.png)|wildlife/(?:sparrow\.glb|sparrow_sparrow\.png)|"
    r"audio/(?:(?:bird|lake|reflections|ripple|stone|step_(?:[0-9]+|water))\.ogg|foley/[a-z0-9_]+\.ogg))\Z"
)
ANSI = re.compile(rb"\x1b\[[0-?]*[ -/]*[@-~]")
ERROR = (b"SCRIPT ERROR: ", b"ERROR: ")


class Refused(RuntimeError):
    pass


class Cancelled(Refused):
    pass


def git(root: Path, *args: str) -> str:
    return subprocess.check_output(["git", "-C", str(root), *args], env=GIT_ENV,
                                   stderr=subprocess.PIPE, encoding="utf-8", timeout=8).strip()


def identity(root: Path, head: str) -> str:
    if not re.fullmatch("[0-9a-f]{40}", head):
        raise Refused("Need the full expected commit SHA.")
    if Path(git(root, "rev-parse", "--show-toplevel")).resolve() != root:
        raise Refused("Need the Git worktree root.")
    origins = git(root, "config", "--local", "--get-all", "remote.origin.url").splitlines()
    if len(origins) != 1 or ORIGIN.fullmatch(origins[0]) is None:
        raise Refused("Need one canonical Khayom1/orom-game origin.")
    if git(root, "rev-parse", "--verify", "HEAD^{commit}") != head:
        raise Refused("Worktree HEAD does not match expected commit.")
    return git(root, "rev-parse", f"{head}^{{tree}}")


def private(path: Path) -> Path:
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    st = path.lstat()
    if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid() or st.st_mode & 0o077:
        raise Refused("Output/lease directory must be genuine, private and owned by the current UID.")
    return path


def budget(deadline: float, controller: int) -> None:
    if select.select([controller], [], [], 0)[0] and not os.read(controller, 1):
        raise Cancelled("Controller exited; stopped native group.")
    if time.monotonic() >= deadline:
        raise Refused("Wall-clock budget exhausted; stopped native group.")


def acquire(lock_dir: Path, deadline: float, controller: int) -> int:
    path = private(lock_dir) / "engine.lock"
    fd = os.open(path, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        st = os.fstat(fd)
        if (not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid() or
                st.st_mode & 0o077 or st.st_nlink != 1):
            raise Refused("Invalid native lock file.")
        while True:
            budget(deadline, controller)
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return fd
            except BlockingIOError:
                time.sleep(.045)
    except BaseException:
        os.close(fd)
        raise


def limits(parent: int, mask: list[int], cpu: int, max_file: int):
    def setup():
        # Invoked in the child of a single-threaded guardian only.
        if ctypes.CDLL(None).prctl(1, signal.SIGKILL, 0, 0, 0) or os.getppid() != parent:
            os._exit(125)
        resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
        for flag, value in ((resource.RLIMIT_AS, 6144*MIB), (resource.RLIMIT_CPU, cpu),
                            (resource.RLIMIT_FSIZE, max_file)):
            _, hard = resource.getrlimit(flag)
            value = value if hard == resource.RLIM_INFINITY else min(hard, value)
            resource.setrlimit(flag, (value, value))
        os.sched_setaffinity(0, mask)
    return setup


def run(argv, out, err, env, cwd, end, pipe, cpus, *, lease=-1, cap=128*MIB, watch=None):
    budget(end, pipe)
    setup = limits(os.getpid(), sorted(os.sched_getaffinity(0))[:cpus],
                   max(1, int(end-time.monotonic())+1), cap)
    proc = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=out, stderr=err, cwd=cwd,
                            env=env, start_new_session=True, preexec_fn=setup,
                            pass_fds=(lease,) if lease >= 0 else ())
    try:
        while True:
            budget(end, pipe)
            if watch:
                watch()
            # Keep the exited leader's PID reserved until group cleanup.
            if os.waitid(os.P_PID, proc.pid, os.WEXITED | os.WNOHANG | os.WNOWAIT):
                break
            time.sleep(.045)
    finally:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        proc.wait(timeout=8)
    return proc.returncode


def snapshot(root, head, target, end, pipe, cpus, logs):
    expected = {}
    for row in git(root, "ls-tree", "-rz", "--full-tree", head).split("\0"):
        if not row:
            continue
        fields, name = row.split("\t", 1)
        mode, kind, oid = fields.split()
        if mode not in ("100644", "100755") or kind != "blob":
            raise Refused("Unsafe committed object in source tree.")
        expected[name] = oid
    count, total = len(expected), 0
    if count > 40_000:
        raise Refused("Too many committed files.")
    target.mkdir(mode=0o700)
    with tempfile.TemporaryFile(dir=target.parent) as archive, (logs / "snapshot.log").open("wb") as err:
        rc = run(["git", "-C", str(root), "archive", "--format=tar", head], archive, err,
                 GIT_ENV, root, end, pipe, cpus, cap=512*MIB)
        if rc != 0:
            raise Refused("Could not produce a bounded local archive; see snapshot.log.")
        archive.seek(0)
        with tarfile.open(fileobj=archive, mode="r:") as tar:
            for member in tar:
                budget(end, pipe)
                name = PurePosixPath(member.name)
                if (name.is_absolute() or not name.parts or {"..", ".git", ".godot"}.intersection(name.parts)
                        or not (member.isfile() or member.isdir())):
                    raise Refused("Unsafe archive member.")
                if member.isfile():
                    expected_hash = expected.pop(str(name), None)
                    total += member.size
                    if expected_hash is None or total > 512*MIB:
                        raise Refused("Unexpected archive entry or source size exceeds cap.")
                tar.extract(member, target, filter="data")
                if member.isfile():
                    digest = hashlib.sha1(f"blob {member.size}\0".encode())
                    with (target / name).open("rb") as file:
                        while chunk := file.read(256*1024):
                            budget(end, pipe)
                            digest.update(chunk)
                    if digest.hexdigest() != expected_hash:
                        raise Refused("Archived file differs from the committed blob.")
    if expected or not (target / "project.godot").is_file():
        raise Refused("Archive omitted committed source (check Git export attributes).")
    return count, total


def add_assets(config, target, end, pipe):
    root = Path(config["assets"])
    manifest = Path(config["manifest"])
    if manifest.is_symlink() or not manifest.is_file():
        raise Refused("Require a regular local asset manifest.")
    with manifest.open("rb") as stream:
        encoded = stream.read(MIB+1)
    if len(encoded) > MIB or hashlib.sha256(encoded).hexdigest() != config["asset_sha256"]:
        raise Refused("Asset manifest hash or size mismatch.")
    try:
        payload = json.loads(encoded)
    except ValueError as exc:
        raise Refused("Invalid asset manifest JSON.") from exc
    entries = payload.get("files") if isinstance(payload, dict) and payload.get("version") == 1 else None
    if not isinstance(entries, list) or not 1 <= len(entries) <= 1024:
        raise Refused("Require asset manifest v1 and 1–1024 file records.")
    used, total = set(), 0
    for row in entries:
        budget(end, pipe)
        if not isinstance(row, dict):
            raise Refused("Invalid asset entry.")
        name, size, digest = row.get("path"), row.get("bytes"), row.get("sha256")
        if (not isinstance(name, str) or len(name)>192 or not ASSET_PATH.fullmatch(name) or name in used
                or type(size) is not int or not 1 <= size <= 128*MIB
                or not isinstance(digest, str) or not re.fullmatch("[0-9a-f]{64}", digest)):
            raise Refused("Duplicate, malformed or out-of-scope asset path.")
        used.add(name)
        total += size
        if total > 256*MIB:
            raise Refused("Prepared assets exceed 256 MiB.")
        source, dest = root / name, target / name
        if source.resolve() != source or dest.exists():
            raise Refused("Asset links or committed-file replacement are not permitted.")
        fd = os.open(source, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
        with os.fdopen(fd, "rb") as file:
            st = os.fstat(file.fileno())
            if not stat.S_ISREG(st.st_mode) or st.st_size != size:
                raise Refused(f"Wrong prepared asset size/type: {name}.")
            dest.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            remaining, actual = size, hashlib.sha256()
            with dest.open("xb") as out:
                while remaining:
                    budget(end, pipe)
                    data = file.read(min(remaining, 256*1024))
                    if not data:
                        raise Refused(f"Truncated prepared asset: {name}.")
                    remaining -= len(data)
                    actual.update(data)
                    out.write(data)
                if file.read(1) or actual.hexdigest() != digest:
                    raise Refused(f"Prepared asset digest mismatch: {name}.")
    return len(used), total


def guardian(config, pipe, gate):
    site = Path(config["run"])
    root, src, logs = Path(config["worktree"]), site / "project", private(site / "logs")
    env = {**ENV, "HOME": str(private(site / "home")), "TMPDIR": str(private(site / "tmp"))}
    for key in ("CONFIG", "STATE", "DATA", "CACHE", "RUNTIME"):
        env["XDG_RUNTIME_DIR" if key == "RUNTIME" else f"XDG_{key}_HOME"] = str(private(site / key.lower()))
    status = {k: config[k] for k in ("head", "worktree", "mode", "engine", "qa", "cpus", "timeout")}
    status.update(status="running", phases={})

    def receipt():
        swapped = site / ".receipt-tmp"
        swapped.write_text(json.dumps(status, indent=2, sort_keys=True)+"\n", encoding="utf-8")
        swapped.replace(site / "receipt.json")

    end = time.monotonic() + config["timeout"]
    locked = -1
    code = 1
    try:
        receipt()
        status["tree"] = identity(root, config["head"])
        status["source_files"], status["source_bytes"] = snapshot(
            root, config["head"], src, end, pipe, config["cpus"], logs)
        if config["manifest"]:
            status["asset_sha256"] = config["asset_sha256"]
            status["asset_files"], status["asset_bytes"] = add_assets(config, src, end, pipe)
        if config["qa"] and not (src / config["qa"]).is_file():
            raise Refused("QA script is absent from the committed snapshot.")
        # Main's existing smoke writes here. No worktree files are changed.
        build = src / "build"
        if build.exists():
            raise Refused("Reserved output path collides with committed source.")
        build.mkdir(mode=0o700)
        (build / ".gdignore").touch()
        receipt()
        locked = acquire(gate, end, pipe)
        status["leased"] = True
        receipt()

        def phase(name, args):
            log = logs / f"{name}.log"
            carry = b""
            with log.open("wb") as out, log.open("rb") as live:
                def monitor():
                    nonlocal carry
                    lines = (carry+live.read(65536)).split(b"\n")
                    carry = lines.pop()[-8192:]
                    if any(ANSI.sub(b"", line).startswith(ERROR) for line in lines):
                        raise Refused(f"Godot error in {name}; see {log.name}.")
                rc = run([config["engine"], *args], out, subprocess.STDOUT, env, src, end,
                         pipe, config["cpus"], lease=locked, watch=monitor if name != "version" else None)
            status["phases"][name] = rc
            receipt()
            if rc:
                raise Refused(f"{name} exited {rc}; see {log.name}.")
            if name != "version":
                with log.open("rb") as stream:
                    if any(ANSI.sub(b"", line).startswith(ERROR) for line in stream):
                        raise Refused(f"Godot error in {name}; see {log.name}.")
            return log

        with phase("version", ["--version"]).open(encoding="utf-8") as stream:
            version = stream.read(256).strip()
        if version != VERSION:
            raise Refused(f"Expected Godot {VERSION}.")
        status["godot_version"] = version
        standard = ["--headless", "--audio-driver", "Dummy", "--path", str(src), "--resolution", "1280x720"]
        if config["mode"] != "version":
            phase("import", standard + ["--import"])
        if config["mode"] in ("smoke", "qa"):
            trailing = ["--script", "res://" + config["qa"]] if config["qa"] else ["--", "--smoke-test"]
            phase("test", standard + ["--fixed-fps", "30", *trailing])
        if config["mode"] == "smoke":
            gameplay = build / "gameplay.json"
            if not gameplay.is_file() or not 1 <= gameplay.stat().st_size <= MIB:
                raise Refused("Smoke did not produce bounded gameplay evidence.")
            raw = gameplay.read_bytes()
            result = json.loads(raw)
            if not isinstance(result, dict) or result.get("passed") is not True:
                raise Refused("Smoke gameplay evidence is not a pass.")
            status["gameplay_sha256"] = hashlib.sha256(raw).hexdigest()
        status["status"], code = "pass", 0
    except (Refused, OSError, ValueError, subprocess.SubprocessError, tarfile.TarError) as exc:
        cancelled = isinstance(exc, Cancelled)
        code = 130 if cancelled else 1
        status.update(status="cancelled" if cancelled else "failed", error=str(exc))
    finally:
        if locked >= 0:
            os.close(locked)
        receipt()
    return code


def main(argv=None, *, gate=None):
    if sys.platform != "linux" or sys.version_info < (3, 12):
        print("Need Linux and Python 3.12+.", file=sys.stderr)
        return 2
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("worktree", "godot"):
        parser.add_argument(f"--{name}", type=Path, required=True)
    parser.add_argument("--head", required=True)
    parser.add_argument("--artifacts", type=Path)
    parser.add_argument("--assets-from", type=Path)
    parser.add_argument("--asset-manifest", type=Path)
    parser.add_argument("--asset-sha256")
    parser.add_argument("--timeout", type=int, default=150)
    parser.add_argument("--cpus", type=int, default=2)
    select_mode = parser.add_mutually_exclusive_group(required=True)
    for mode in ("version-only", "import-only", "smoke"):
        select_mode.add_argument(f"--{mode}", action="store_true")
    select_mode.add_argument("--qa")
    args = parser.parse_args(argv)
    if not 1 <= args.timeout <= 300 or not 1 <= args.cpus <= 4:
        parser.error("Use timeout 1–300 seconds and CPU affinity 1–4.")
    if args.qa and not re.fullmatch(r"qa/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+\.gd", args.qa):
        parser.error("Need a committed qa/ script path.")
    if any((args.assets_from, args.asset_manifest, args.asset_sha256)) and (
        not args.assets_from or not args.asset_manifest or
        not re.fullmatch("[0-9a-f]{64}", args.asset_sha256 or "")
    ):
        parser.error("Prepared assets require --assets-from, --asset-manifest and --asset-sha256 together.")
    try:
        root, engine = args.worktree.resolve(strict=True), args.godot.resolve(strict=True)
        identity(root, args.head)
        if not engine.is_file() or not os.access(engine, os.X_OK):
            raise Refused("Need a preinstalled executable Godot.")
        output = args.artifacts.absolute() if args.artifacts else root.parent / ".orom-native-artifacts"
        if output.resolve().is_relative_to(root):
            raise Refused("Artifacts must be outside the source checkout.")
        worker_dir = private(private(output) / hashlib.sha256(os.fsencode(root)).hexdigest()[:16])
        run_dir = Path(tempfile.mkdtemp(prefix=args.head[:12]+"-", dir=worker_dir)).resolve()
        config = dict(worktree=str(root), engine=str(engine), head=args.head, run=str(run_dir),
                      assets=str(args.assets_from.resolve(strict=True)) if args.assets_from else None,
                      manifest=str(args.asset_manifest.absolute()) if args.asset_manifest else None,
                      asset_sha256=args.asset_sha256, qa=args.qa, cpus=args.cpus, timeout=args.timeout,
                      mode="version" if args.version_only else "import" if args.import_only else
                      "smoke" if args.smoke else "qa")
    except (OSError, Refused, subprocess.SubprocessError) as exc:
        print(f"Refused: {exc}", file=sys.stderr)
        return 2
    print(f"Artifacts: {run_dir}", flush=True)
    reader, writer = os.pipe()
    pid = os.fork()
    if pid == 0:
        os.close(writer)
        try:
            os.setsid()
            rc = guardian(config, reader, gate or Path(f"/tmp/orom-native-runner-v1-{os.getuid()}"))
        except BaseException as exc:
            print(f"Guardian failed: {exc}", file=sys.stderr, flush=True)
            rc = 2
        os._exit(rc)
    os.close(reader)

    def interrupt(_signal, _frame):
        raise KeyboardInterrupt

    old = signal.signal(signal.SIGTERM, interrupt)
    try:
        _, wait = os.waitpid(pid, 0)
    except KeyboardInterrupt:
        os.close(writer)
        writer = -1
        os.waitpid(pid, 0)
        return 130
    finally:
        if writer >= 0:
            os.close(writer)
        signal.signal(signal.SIGTERM, old)
    path = run_dir / "receipt.json"
    if path.is_file():
        value = json.loads(path.read_text(encoding="utf-8"))
        print(f"Result: {value['status']}; {path}")
        if "error" in value:
            print(value["error"], file=sys.stderr)
    exit_code = os.waitstatus_to_exitcode(wait)
    return exit_code if exit_code >= 0 else 128-exit_code


if __name__ == "__main__":
    raise SystemExit(main())
