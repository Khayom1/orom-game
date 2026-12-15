#!/usr/bin/env python3
"""Source16 collector for one tool-materialized artifact URL, supplied on stdin.

No GitHub credentials, build, engine, repository mutation or delivery approval.
Input is one compact JSON line: {"artifact": <API row>, "download_url": <URL>}.
"""
from __future__ import annotations

import argparse
import contextlib
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import socket
import ssl
import sys
import tempfile
import time
import types
import urllib.error
import urllib.parse
import urllib.request
from zipfile import ZipFile

HELPER_SHA256 = "370bf55b43df6f2450a73dc5205d6f7515bf8487626bda34ac5ca3d6ad696fea"
SOURCE_COMMIT = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
RUN_ID = 49544759209
NAMES = ("orom-android-arm64", "orom-build-evidence", "orom-android-evidence",
         "orom-native-product-evidence", "orom-offline-soak", "orom-prepared-assets")
MAX_BYTES = 512 * 1024 * 1024
MAX_INPUT = 128 * 1024
MAX_SECONDS = 240
CHUNK = 1024 * 1024


class Refusal(RuntimeError):
    pass


def need(value, reason):
    if not value:
        raise Refusal(reason)


def sha256(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def load_helper(path):
    path = Path(path)
    need(path.is_file() and not path.is_symlink(), "Pinned recovery helper is absent or unsafe")
    data = path.read_bytes()
    need(hashlib.sha256(data).hexdigest() == HELPER_SHA256, "Recovery helper differs from its verified pin")
    module = types.ModuleType("orom_artifact_ref_verified_helper")
    module.__file__ = str(path)
    sys.modules[module.__name__] = module
    exec(compile(data, str(path), "exec"), module.__dict__)
    need(module.SOURCE_COMMIT == SOURCE_COMMIT and module.RUN_ID == RUN_ID
         and tuple(module.ARTIFACTS) == NAMES[:-1], "Pinned helper has another source/run contract")
    return module


def default_helper():
    adjacent = Path(__file__).with_name("recovery_delivery.py")
    if adjacent.is_file():
        return adjacent
    return Path(__file__).resolve().parent.parent / "orom-restored/tools/recovery_delivery.py"


def unique_object(pairs):
    value = {}
    for key, item in pairs:
        need(key not in value, "Duplicate stdin JSON key")
        value[key] = item
    return value


def content_url(value):
    need(isinstance(value, str) and 0 < len(value) <= 32768
         and not any(ord(char) < 33 or ord(char) == 127 for char in value), "Invalid file-reference URL")
    try:
        parts = urllib.parse.urlsplit(value)
        port = parts.port
    except ValueError:
        raise Refusal("Malformed file-reference URL") from None
    host = (parts.hostname or "").lower()
    allowed = (host in ("chatgpt.com", "oaiusercontent.com", "files.openai.com")
               or host.endswith(".oaiusercontent.com")
               or bool(re.fullmatch(r"oai[a-z0-9-]*\.blob\.core\.windows\.net", host))
               or bool(re.fullmatch(r"oai[a-z0-9-]*\.s3[.-][a-z0-9.-]+\.amazonaws\.com", host)))
    need(parts.scheme == "https" and port in (None, 443) and allowed
         and parts.username is None and parts.password is None and not parts.fragment,
         "File-reference host or credentials are outside the content allowlist")
    return value


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def budget(started, clock=time.monotonic):
    need(clock() - started <= MAX_SECONDS, "Artifact operation exceeded its 240-second budget")


def stream_download(url, target, row, *, opener=None, clock=time.monotonic):
    started = clock()
    if opener is None:
        ca = os.environ.get("SSL_CERT_FILE") or os.environ.get("REQUESTS_CA_BUNDLE")
        context = ssl.create_default_context(cafile=ca)
        opener = urllib.request.build_opener(NoRedirect(), urllib.request.HTTPSHandler(context=context))
    current = content_url(url)
    response = None
    try:
        for _ in range(4):
            budget(started, clock)
            request = urllib.request.Request(current, method="GET", headers={
                "Accept": "application/octet-stream", "Accept-Encoding": "identity",
                "User-Agent": "OROM-source16-file-reference-verifier/1"})
            try:
                response = opener.open(request, timeout=min(30.0, max(.1, MAX_SECONDS - (clock() - started))))
            except urllib.error.HTTPError as error:
                if error.code not in (301, 302, 303, 307, 308):
                    code = error.code; error.close()
                    raise Refusal("Content HTTP status " + str(code)) from None
                response = error
            if response.getcode() in (301, 302, 303, 307, 308):
                location = response.headers.get("Location")
                response.close(); response = None
                # A new request is created for every hop, without credentials,
                # cookies or headers copied from the previous response.
                current = content_url(location)
                continue
            need(response.getcode() == 200, "Unexpected content response status")
            break
        else:
            raise Refusal("Too many content redirects")
        need(response is not None, "No artifact content response")
        encoding = response.headers.get("Content-Encoding", "identity").lower()
        need(encoding in ("", "identity"), "Unexpected encoded artifact body")
        length = response.headers.get("Content-Length")
        if length is not None:
            need(re.fullmatch(r"[0-9]+", length) is not None and int(length) == row["size_in_bytes"],
                 "Content length differs from provider artifact bytes")
        count = 0; digest = hashlib.sha256()
        with Path(target).open("xb") as output:
            os.chmod(target, 0o600)
            while True:
                budget(started, clock)
                block = response.read(min(CHUNK, row["size_in_bytes"] - count + 1))
                if not block:
                    break
                count += len(block)
                need(count <= row["size_in_bytes"] and count <= MAX_BYTES, "Artifact exceeded the accepted byte bound")
                digest.update(block); output.write(block)
            output.flush(); os.fsync(output.fileno())
        need(count == row["size_in_bytes"], "Artifact content is truncated")
        need("sha256:" + digest.hexdigest() == row["digest"], "Artifact content differs from provider digest")
        return {"bytes": count, "sha256": digest.hexdigest()}
    except Refusal:
        raise
    except (OSError, urllib.error.URLError, TimeoutError, socket.timeout):
        # urllib errors may contain the full signed URL. Never stringify them.
        raise Refusal("Content transport failed; signed URL omitted") from None
    finally:
        if response is not None:
            response.close()


@contextlib.contextmanager
def hard_deadline():
    def expired(_signum, _frame):
        raise Refusal("Artifact operation exceeded its 240-second budget")
    previous = signal.getsignal(signal.SIGALRM)
    signal.signal(signal.SIGALRM, expired)
    signal.setitimer(signal.ITIMER_REAL, MAX_SECONDS)
    try:
        yield
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0)
        signal.signal(signal.SIGALRM, previous)


def ensure_root(value):
    root = Path(value).absolute()
    need(all(not path.is_symlink() for path in (root, *root.parents)), "Artifact destination contains a symlink")
    root.mkdir(parents=True, exist_ok=True)
    need(root.is_dir(), "Artifact destination is not a directory")
    return root


def flush_directory(path):
    descriptor = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(descriptor)
    finally:
        os.close(descriptor)


def collect(payload, destination, name, helper, *, downloader=stream_download):
    need(name in NAMES and isinstance(payload, dict) and set(payload) == {"artifact", "download_url"},
         "Expected one allowed artifact and its in-memory file reference")
    row = payload["artifact"]
    limits = helper.Limits(archive_bytes=MAX_BYTES, transfer_seconds=MAX_SECONDS, collection_seconds=MAX_SECONDS)
    helper.select_artifacts({"artifacts": [row]}, limits, names=(name,))
    url = content_url(payload["download_url"])
    root = ensure_root(destination)
    targets = [root / (name + ".zip"), root / name, root / (name + "-members.json"), root / (name + "-receipt.json")]
    need(all(not path.exists() and not path.is_symlink() for path in targets), "Existing artifact evidence will not be overwritten")
    stage = Path(tempfile.mkdtemp(prefix=".artifact-ref-", dir=root))
    published = []
    try:
        archive = stage / "artifact.zip"
        observed = downloader(url, archive, row)
        url = None
        helper.check_download(archive, row)
        helper.archive_preflight(archive, limits)
        with ZipFile(archive) as bundle:
            # zipfile preserves the original NUL-containing filename here even
            # though filename itself is truncated. Do not accept that ambiguity.
            need(all(item.orig_filename == item.filename for item in bundle.infolist()), "Truncated ZIP member filename")
        extraction = helper.extract_archive(archive, stage / "files", limits)
        for relative, expected in extraction["members"].items():
            path = stage / "files" / relative
            need(path.stat().st_size == expected["bytes"] and sha256(path) == expected["sha256"],
                 "Extracted artifact differs after writing")
            os.chmod(path, 0o600)
            with path.open("rb") as stream:
                os.fsync(stream.fileno())
        # Provider API URLs are already retained by the parent separately.
        # Persist only identity fields here; no materialized or signed URL.
        receipt = {key: row[key] for key in ("id", "name", "size_in_bytes", "digest", "expired")}
        receipt["workflow_run"] = {key: row["workflow_run"][key]
                                   for key in ("id", "head_sha", "repository_id", "head_repository_id")}
        receipt.update({"source_commit": SOURCE_COMMIT, "downloaded_zip_sha256": observed["sha256"],
                        "downloaded_zip_bytes": observed["bytes"], "files": len(extraction["members"]),
                        "crc_verified": True, "expanded_bytes": extraction["bounds"]["expanded_bytes"],
                        "members_sha256": hashlib.sha256(json.dumps(extraction["members"], sort_keys=True,
                            separators=(",", ":")).encode()).hexdigest(),
                        "helper_sha256": HELPER_SHA256, "collector_sha256": sha256(__file__),
                        "collected_at_utc": datetime.now(timezone.utc).isoformat(),
                        "file_reference_url_retained": False, "maximum_download_bytes": MAX_BYTES,
                        "operation_deadline_seconds": MAX_SECONDS})
        for path, value in ((stage / "members.json", extraction["members"]), (stage / "receipt.json", receipt)):
            with path.open("x", encoding="utf-8") as stream:
                os.chmod(path, 0o600)
                json.dump(value, stream, ensure_ascii=False, indent=2); stream.write("\n")
                stream.flush(); os.fsync(stream.fileno())
        for path in sorted([stage / "files", *[p for p in (stage / "files").rglob("*") if p.is_dir()]],
                           key=lambda path: len(path.parts), reverse=True):
            flush_directory(path)
        need(sha256(helper.__file__) == HELPER_SHA256, "Recovery helper changed before publication")
        for source, target in zip((archive, stage / "files", stage / "members.json", stage / "receipt.json"), targets):
            need(not target.exists() and not target.is_symlink(), "Artifact destination appeared during collection")
            source.rename(target); published.append(target); flush_directory(root)
        need(sha256(targets[0]) == observed["sha256"], "Final archive changed after publication")
        return {"collected": True, "name": name, "artifact_id": row["id"], "source_commit": SOURCE_COMMIT,
                "run_id": RUN_ID, "bytes": observed["bytes"], "sha256": observed["sha256"],
                "files": len(extraction["members"]), "receipt": str(targets[-1]),
                "scope": "Artifact bytes and extraction only; not final delivery acceptance"}
    except BaseException:
        for path in reversed(published):
            if path.is_dir():
                shutil.rmtree(path)
            else:
                path.unlink(missing_ok=True)
        raise
    finally:
        shutil.rmtree(stage, ignore_errors=True)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--destination", type=Path, required=True)
    parser.add_argument("--name", choices=NAMES, required=True)
    parser.add_argument("--helper", type=Path, default=default_helper())
    args = parser.parse_args(argv)
    try:
        helper = load_helper(args.helper)
        raw = sys.stdin.buffer.readline(MAX_INPUT + 1)
        need(0 < len(raw) <= MAX_INPUT, "stdin JSON is absent or too large")
        payload = json.loads(raw, object_pairs_hook=unique_object)
        del raw
        with hard_deadline():
            result = collect(payload, args.destination, args.name, helper)
        need(sha256(args.helper) == HELPER_SHA256, "Recovery helper changed during collection")
        print(json.dumps(result, ensure_ascii=False), flush=True)
        return 0
    except (Refusal, KeyboardInterrupt) as error:
        reason = str(error) if isinstance(error, Refusal) else "Collection interrupted"
    except Exception as error:
        # Do not print exception text: JSON/network exceptions may carry tokens.
        reason = "Collection refused (" + type(error).__name__ + ")"
    print(json.dumps({"collected": False, "error": reason}), file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
