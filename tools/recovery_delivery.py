#!/usr/bin/env python3
"""Collect and independently inspect only the five source16 delivery artifacts.

No build, emulator, engine, soak, repository mutation, or visual approval occurs.
The original archives and unmodified API/log bytes remain available on failure.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import socket
import stat
import subprocess
import sys
import time
import types
import urllib.error
import urllib.parse
import urllib.request
from zipfile import ZipFile, ZIP_STORED, ZIP_DEFLATED, BadZipFile

REPOSITORY = "Khayom1/orom-game"
REPOSITORY_ID = 1496545339
SOURCE_COMMIT = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
SOURCE_TREE = "f8faa0893de3858cf0817f9612856d8917aff082"
RUN_ID = 49544759209
WORKFLOW_ID = 453799921
ARTIFACTS = (
    "orom-android-arm64", "orom-build-evidence", "orom-android-evidence",
    "orom-native-product-evidence", "orom-offline-soak",
)
JOBS = ("build", "offline-session-soak")
RUN_ATTEMPT = 1
JOB_IDS = {"build": 152542974979, "offline-session-soak": 152542975432}
CERTIFICATE_SHA256 = "f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162"
API_ROOT = "https://api.github.com/repos/" + REPOSITORY
API_VERSION = "2022-11-28"
MAX_PREVIEW_BYTES = 20 * 1024 * 1024


class Refusal(RuntimeError):
    pass


def require(condition, message):
    if not condition:
        raise Refusal(message)


def sha256(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def fresh_bytes(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("xb") as stream:
        stream.write(data)


def fresh_json(path, value):
    fresh_bytes(path, (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode("utf-8"))


def integer(value):
    return type(value) is int


@dataclass(frozen=True)
class Limits:
    archive_bytes: int = 1024 * 1024 * 1024
    total_archive_bytes: int = 2 * 1024 * 1024 * 1024
    member_bytes: int = 512 * 1024 * 1024
    expanded_bytes: int = 2 * 1024 * 1024 * 1024
    total_expanded_bytes: int = 6 * 1024 * 1024 * 1024
    members: int = 20000
    expansion_ratio: int = 1000
    metadata_bytes: int = 8 * 1024 * 1024
    log_bytes: int = 128 * 1024 * 1024
    socket_seconds: float = 30.0
    transfer_seconds: float = 240.0
    collection_seconds: float = 1200.0


def api_url(url):
    parsed = urllib.parse.urlsplit(url)
    require(parsed.scheme == "https" and parsed.hostname == "api.github.com"
            and parsed.port in (None, 443) and not parsed.username and not parsed.password
            and not parsed.fragment and parsed.path.startswith("/repos/" + REPOSITORY + "/"),
            "Refusing a non-repository API URL")
    return url


def storage_url(url):
    parsed = urllib.parse.urlsplit(url)
    host = parsed.hostname or ""
    require(parsed.scheme == "https" and parsed.port in (None, 443)
            and not parsed.username and not parsed.password and not parsed.fragment,
            "Refusing an unsafe artifact/log redirect")
    require(host.endswith(".blob.core.windows.net") or host.endswith(".githubusercontent.com"),
            "Artifact/log redirect storage host is outside the allowlist")
    return url


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class GitHub:
    """Only the first repository API request carries Authorization.

    Signed storage URLs are used in memory only. Neither exceptions nor receipts
    include them. urllib's automatic redirect handling is disabled.
    """
    def __init__(self, token, limits=Limits(), opener=None, clock=time.monotonic):
        require(bool(token) and "\n" not in token and "\r" not in token,
                "A scoped GITHUB_TOKEN/GH_TOKEN is required")
        self.token = token
        self.limits = limits
        self.opener = opener or urllib.request.build_opener(NoRedirect())
        self.clock = clock
        self.started = clock()

    def budget(self):
        require(self.clock() - self.started <= self.limits.collection_seconds,
                "Collection wall-time budget exceeded")

    def _request(self, url, authenticated):
        self.budget()
        if authenticated:
            api_url(url)
            headers = {
                "Accept": "application/vnd.github+json",
                "Authorization": "Bearer " + self.token,
                "X-GitHub-Api-Version": API_VERSION,
                "User-Agent": "OROM-source16-readonly-proof",
            }
        else:
            storage_url(url)
            headers = {"Accept": "application/octet-stream",
                       "User-Agent": "OROM-source16-readonly-proof"}
        request = urllib.request.Request(url, headers=headers, method="GET")
        try:
            response = self.opener.open(request, timeout=self.limits.socket_seconds)
        except urllib.error.HTTPError as error:
            if error.code in (301, 302, 303, 307, 308):
                return error
            code = error.code
            error.close()
            raise Refusal("GitHub/storage HTTP status " + str(code)) from None
        except (urllib.error.URLError, TimeoutError, socket.timeout, OSError):
            raise Refusal("GitHub/storage transport failed; no signed URL was recorded") from None
        return response

    def _response(self, url, redirects):
        current = api_url(url)
        authenticated = True
        for _ in range(4):
            response = self._request(current, authenticated)
            status = response.getcode()
            if status in (301, 302, 303, 307, 308):
                location = response.headers.get("Location")
                response.close()
                require(redirects and isinstance(location, str),
                        "Unexpected or missing API redirect")
                current = storage_url(location)
                authenticated = False
                continue
            require(status == 200, "Unexpected GitHub/storage response status")
            return response
        raise Refusal("Too many artifact/log redirects")

    def _read(self, url, maximum, output=None, expected_size=None, redirects=False):
        response = self._response(url, redirects)
        started = self.clock()
        total = 0
        digest = hashlib.sha256()
        memory = io.BytesIO() if output is None else None
        stream = memory if output is None else Path(output).open("xb")
        try:
            length = response.headers.get("Content-Length")
            if length is not None:
                require(re.fullmatch(r"[0-9]+", length) is not None,
                        "Invalid response Content-Length")
                require(int(length) <= maximum, "Response exceeds the byte limit")
                if expected_size is not None:
                    require(int(length) == expected_size, "Provider/response length differs")
            while True:
                self.budget()
                require(self.clock() - started <= self.limits.transfer_seconds,
                        "One download exceeded its wall-time limit")
                try:
                    block = response.read(1024 * 1024)
                except (urllib.error.URLError, TimeoutError, socket.timeout, OSError):
                    raise Refusal("Download read failed; partial bytes retained") from None
                if not block:
                    break
                total += len(block)
                require(total <= maximum and (expected_size is None or total <= expected_size),
                        "Downloaded bytes exceed the accepted limit")
                digest.update(block)
                stream.write(block)
            if expected_size is not None:
                require(total == expected_size, "Truncated or oversized download")
            stream.flush()
            if output is not None:
                os.fsync(stream.fileno())
            return (memory.getvalue() if memory is not None else None,
                    {"bytes": total, "sha256": digest.hexdigest()})
        finally:
            response.close()
            stream.close()

    def json(self, url):
        raw, _ = self._read(url, self.limits.metadata_bytes)
        try:
            value = json.loads(raw.decode("utf-8"))
        except (ValueError, UnicodeError):
            raise Refusal("Malformed GitHub API JSON") from None
        require(isinstance(value, dict), "API response must be an object")
        return value, raw

    def download(self, url, path, maximum, expected_size=None):
        _, receipt = self._read(url, maximum, output=path, expected_size=expected_size,
                                redirects=True)
        return receipt


def validate_run(value):
    require(isinstance(value, dict) and value.get("id") == RUN_ID
            and value.get("head_sha") == SOURCE_COMMIT, "Run/source mismatch")
    require(value.get("status") == "completed" and value.get("conclusion") == "success",
            "Source16 workflow is not completed successfully")
    require(value.get("workflow_id") == WORKFLOW_ID
            and value.get("path") == ".github/workflows/android.yml"
            and value.get("event") == "push"
            and value.get("head_branch") == "feature/orom-sarband",
            "Unexpected workflow/event/branch")
    require(value.get("repository", {}).get("id") == REPOSITORY_ID
            and value.get("repository", {}).get("full_name") == REPOSITORY
            and value.get("repository", {}).get("private") is False
            and value.get("head_repository", {}).get("id") == REPOSITORY_ID,
            "Run is not the expected public source repository")
    require(value.get("run_attempt") == RUN_ATTEMPT,
            "Original workflow attempt changed or is missing")
    return value


def select_artifacts(index, limits=Limits(), names=ARTIFACTS):
    rows = index.get("artifacts")
    require(isinstance(rows, list), "Missing provider artifact rows")
    selected = []
    for name in names:
        found = [row for row in rows if isinstance(row, dict) and row.get("name") == name]
        require(len(found) == 1, "Missing or duplicate required artifact: " + name)
        row = found[0]
        require(integer(row.get("id")) and row["id"] > 0, "Invalid artifact ID")
        require(row.get("expired") is False, "Artifact expired or expiry unknown")
        require(integer(row.get("size_in_bytes"))
                and 0 < row["size_in_bytes"] <= limits.archive_bytes,
                "Artifact archive exceeds the byte limit")
        require(re.fullmatch(r"sha256:[0-9a-f]{64}", str(row.get("digest", ""))) is not None,
                "Provider SHA-256 digest is missing")
        identity = row.get("workflow_run", {})
        require(identity.get("id") == RUN_ID and identity.get("head_sha") == SOURCE_COMMIT
                and identity.get("repository_id") == REPOSITORY_ID
                and identity.get("head_repository_id") == REPOSITORY_ID,
                "Artifact belongs to another source/run/repository")
        expected = API_ROOT + "/actions/artifacts/" + str(row["id"]) + "/zip"
        require(row.get("archive_download_url") == expected, "Unexpected artifact endpoint")
        selected.append(row)
    require(len({row["id"] for row in selected}) == len(names),
            "Artifact IDs are not unique")
    require(sum(row["size_in_bytes"] for row in selected) <= limits.total_archive_bytes,
            "Selected archives exceed the aggregate byte limit")
    return selected


def select_jobs(index, attempt):
    rows = index.get("jobs")
    require(isinstance(rows, list), "Missing provider jobs")
    require(len(rows) == len(JOBS) and {row.get("name") for row in rows} == set(JOBS),
            "Expected both original workflow jobs, with no substituted job")
    for row in rows:
        require(integer(row.get("id")) and row["id"] == JOB_IDS[row["name"]]
                and row.get("run_id") == RUN_ID and row.get("head_sha") == SOURCE_COMMIT
                and row.get("run_attempt") == attempt
                and row.get("status") == "completed" and row.get("conclusion") == "success",
                "Job identity/completion differs from the accepted run")
    return {row["name"]: row for row in rows}


def member_name(name):
    clean = name[:-1] if name.endswith("/") else name
    require(isinstance(clean, str) and clean and "\0" not in clean and "\\" not in clean
            and not clean.startswith("/") and not re.match(r"^[A-Za-z]:", clean)
            and all(part not in ("", ".", "..") for part in clean.split("/")),
            "Unsafe archive member path")
    return PurePosixPath(clean)


def private_path(name):
    path = PurePosixPath(name.lower())
    return (any(part in (".git", ".ci-test-signing", ".ssh", ".env") for part in path.parts)
            or path.suffix in (".keystore", ".jks", ".p12", ".pfx", ".key")
            or path.name in ("id_rsa", "id_ed25519", "credentials")
            or path.name.startswith(".env."))


def archive_preflight(path, limits=Limits()):
    """Read central-directory bounds before any unbounded decompression."""
    require(Path(path).is_file() and not Path(path).is_symlink(), "Unsafe archive file")
    names, files, expanded = set(), set(), 0
    with ZipFile(path) as bundle:
        members = bundle.infolist()
        require(0 < len(members) <= limits.members, "Archive member-count limit exceeded")
        for item in members:
            relative = member_name(item.filename)
            name = str(relative)
            folded = name.casefold()
            require(folded not in names, "Duplicate/case-colliding archive member")
            names.add(folded)
            mode = item.external_attr >> 16
            kind = stat.S_IFMT(mode)
            require(kind in (0, stat.S_IFREG, stat.S_IFDIR) and not stat.S_ISLNK(mode),
                    "Archive contains a symlink or special file")
            require(not private_path(name), "Archive contains private material")
            require(not (item.flag_bits & 1) and item.compress_type in (ZIP_STORED, ZIP_DEFLATED),
                    "Encrypted or unsupported ZIP member")
            require(0 <= item.file_size <= limits.member_bytes, "Archive member too large")
            require(item.file_size <= max(1, item.compress_size) * limits.expansion_ratio,
                    "Archive expansion ratio exceeds limit")
            require(not item.is_dir() or item.file_size == 0, "Nonempty archive directory")
            expanded += item.file_size
            require(expanded <= limits.expanded_bytes, "Expanded archive exceeds byte limit")
            if not item.is_dir():
                files.add(folded)
        for name in names:
            require(all(str(parent) not in files for parent in PurePosixPath(name).parents
                        if str(parent) != "."), "Archive path shadows a directory")
    return {"entries": len(names), "files": len(files), "expanded_bytes": expanded}


def extract_archive(path, destination, limits=Limits()):
    bounds = archive_preflight(path, limits)
    destination = Path(destination)
    require(not destination.exists(), "Refusing to replace an extraction directory")
    destination.mkdir(parents=True)
    members = {}
    with ZipFile(path) as bundle:
        for item in bundle.infolist():
            relative = member_name(item.filename)
            target = destination.joinpath(*relative.parts)
            if item.is_dir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            require(target.resolve().is_relative_to(destination.resolve()),
                    "Extraction escaped its root")
            digest = hashlib.sha256()
            count = 0
            with bundle.open(item) as source, target.open("xb") as output:
                while True:
                    block = source.read(1024 * 1024)
                    if not block:
                        break
                    count += len(block)
                    require(count <= item.file_size and count <= limits.member_bytes,
                            "Expanded member differs from ZIP metadata")
                    digest.update(block)
                    output.write(block)
            require(count == item.file_size, "Truncated ZIP member")
            members[str(relative)] = {"bytes": count, "sha256": digest.hexdigest()}
        # Opening every stream to EOF checks each CRC. testzip checks all members,
        # including any directory entries, after size bounds are already known.
        require(bundle.testzip() is None, "ZIP CRC failed")
    return {"bounds": bounds, "members": members, "crc_verified": True}


def check_download(path, row):
    require(Path(path).stat().st_size == row["size_in_bytes"],
            "Provider archive size differs from downloaded bytes")
    require("sha256:" + sha256(path) == row["digest"],
            "Provider archive SHA-256 differs from downloaded bytes")


def exact_assembler(repo):
    def git(*args):
        result = subprocess.run(["git", "-C", str(repo), *args], capture_output=True,
                                timeout=120, check=False)
        require(result.returncode == 0, "Cannot read the exact selected Git object")
        return result.stdout
    require(git("rev-parse", SOURCE_COMMIT + "^{commit}").decode().strip() == SOURCE_COMMIT,
            "Selected source is missing")
    require(git("rev-parse", SOURCE_COMMIT + "^{tree}").decode().strip() == SOURCE_TREE,
            "Selected source tree differs")
    path = "tools/assemble_delivery.py"
    data = git("show", SOURCE_COMMIT + ":" + path)
    module = types.ModuleType("orom_source16_assembler")
    module.__file__ = "git:" + SOURCE_COMMIT + ":" + path
    exec(compile(data, module.__file__, "exec"), module.__dict__)
    require(tuple(module.ARTIFACTS) == ARTIFACTS, "Collector/committed verifier contract differs")
    return module, {
        "source_commit": SOURCE_COMMIT, "source_tree": SOURCE_TREE,
        "path": path, "git_blob": git("rev-parse", SOURCE_COMMIT + ":" + path).decode().strip(),
        "sha256": hashlib.sha256(data).hexdigest(),
    }


def controller_identity():
    path = Path(__file__).resolve()
    command = ["git", "-C", str(path.parent), "rev-parse", "--show-toplevel"]
    result = subprocess.run(command, capture_output=True, timeout=30, check=False)
    require(result.returncode == 0, "Collector must run from its committed recovery checkout")
    root = Path(result.stdout.decode().strip())
    relative = str(path.relative_to(root))
    head = subprocess.run(["git", "-C", str(root), "rev-parse", "HEAD"],
                          capture_output=True, timeout=30, check=True).stdout.decode().strip()
    original = subprocess.run(["git", "-C", str(root), "show", head + ":" + relative],
                              capture_output=True, timeout=30, check=True).stdout
    require(original == path.read_bytes(), "Recovery controller differs from its own committed blob")
    run = os.environ.get("GITHUB_RUN_ID")
    require(run is None or re.fullmatch(r"[0-9]+", run) is not None,
            "Invalid recovery workflow run ID")
    return {"controller_commit": head, "controller_path": relative,
            "controller_sha256": hashlib.sha256(original).hexdigest(),
            "recovery_workflow_run_id": int(run) if run else None,
            "original_source_commit": SOURCE_COMMIT, "original_run_id": RUN_ID}


def pages(client, suffix, key, directory, label):
    aggregate = []
    total = None
    for page in range(1, 11):
        separator = "&" if "?" in suffix else "?"
        value, raw = client.json(API_ROOT + suffix + separator + "per_page=100&page=" + str(page))
        fresh_bytes(directory / (label + "-page-" + str(page) + ".json"), raw)
        count, rows = value.get("total_count"), value.get(key)
        require(integer(count) and 0 <= count <= 1000 and isinstance(rows, list),
                "Malformed paginated provider metadata")
        require(total is None or total == count, "Provider metadata changed during pagination")
        total = count
        aggregate.extend(rows)
        require(len(aggregate) <= total, "Duplicate or excess provider metadata")
        if len(aggregate) == total:
            return {"total_count": total, key: aggregate}
        require(len(rows) == 100, "Incomplete provider metadata page")
    raise Refusal("Provider pagination exceeds limit")


def audit_logs(assembler, ci, jobs):
    audits = {}
    for name in ARTIFACTS[1:]:
        audits[name] = assembler.scan_logs(ci / name)
    for name in JOBS:
        filename = "workflow-job.log" if name == "build" else "workflow-soak-job.log"
        audits[name] = assembler.scan_logs(ci / filename, workflow=True)
    return {
        "source_commit": SOURCE_COMMIT, "run_id": RUN_ID,
        "raw_runtime_logs_accepted": True,
        "job_ids": {name: jobs[name]["id"] for name in JOBS},
        "scope": "Unmodified raw logs scanned by the exact source16 assembler; not visual or acoustic approval.",
        "audits": audits,
    }


def preview(ci, output, proof, receipts, controller, maximum=MAX_PREVIEW_BYTES):
    """Copy bounded original images/reports. Never generate a visual receipt."""
    from PIL import Image
    require(not output.exists(), "Refusing to replace a preview")
    output.mkdir(parents=True)
    used = 0
    rows = []
    omitted = []

    def copy_file(source, relative, kind, member=None):
        nonlocal used
        size = source.stat().st_size
        if used + size > maximum - 512 * 1024:
            omitted.append({"path": relative, "reason": "20 MiB preview cap; original retained"})
            return False
        target = output / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        fresh_bytes(target, source.read_bytes())
        require(sha256(target) == sha256(source), "Preview copy changed bytes")
        row = {"path": relative, "bytes": size, "sha256": sha256(target), "kind": kind}
        if member is not None:
            artifact, name = member
            recorded = proof["artifact_archive_proof"][artifact]["members"].get(name)
            require(recorded == {"bytes": size, "sha256": row["sha256"]},
                    "Preview member is not in the verified original archive")
            row.update({"artifact": artifact, "artifact_id": receipts[artifact]["id"],
                        "archive_sha256": receipts[artifact]["downloaded_zip_sha256"],
                        "member": name, "source_commit": SOURCE_COMMIT, "run_id": RUN_ID})
        rows.append(row)
        used += size
        return True

    summary = {
        "source_commit": SOURCE_COMMIT, "run_id": RUN_ID,
        "technical_inspection_passed": True, "visual_review": "pending",
        "apk_sha256": proof["apk"]["sha256"], "signature": proof["signature"],
        "packaged_notice_count": proof["packaged_notice_count"],
        "native_gate_report_count": len(proof["native_gate_reports"]),
        "required_report_count": len(proof["required_gate_proof"]["required_reports"]),
        "profile_pair_available": False,
        "scope": "Existing source16 technical evidence verified; these images await independent inspection.",
    }
    fresh_json(output / "TECHNICAL_SUMMARY.json", summary)
    summary_path = output / "TECHNICAL_SUMMARY.json"
    used += summary_path.stat().st_size
    rows.append({"path": summary_path.name, "bytes": summary_path.stat().st_size,
                 "sha256": sha256(summary_path), "kind": "generated technical summary"})
    # Identity/verification metadata is copied before optional pictures.
    for name in ("verified-run.json", "artifact-provider-index.json", "workflow-job-audit.json"):
        copy_file(ci / name, "metadata/" + name, "collector metadata")
    for name in ARTIFACTS:
        copy_file(ci / (name + "-receipt.json"), "metadata/" + name + "-receipt.json",
                  "provider and verified-download receipt")

    wanted_images = (
        "phone-close-after-home.png", "phone-close-after-camera.png",
        "phone-close-after-back-contact.png", "phone-close-after-first-person.png",
        "performance-fps-on.png", "performance-fps-stall.png",
        "performance-fps-off.png", "performance-benchmark-summary.png",
        "render-work-water-near-day-before.png", "render-work-water-near-day-after.png",
        "render-work-orchard-profile-before.png", "render-work-orchard-profile-after.png",
        "scene.png", "lakeshore.png", "rain.png", "night.png",
        "phone-home.png", "phone-selfie.png", "phone-camera.png",
        "gameplay-driving-cabin.png", "gameplay-village.png", "gameplay-herd.png",
        "gameplay-jump-airborne.png", "gameplay-swimming.png",
        "gameplay-water-first-person.png", "gameplay-shore-return.png",
        "rural-fauna-drinking.png", "rural-life-carried-flour.png",
    )
    wanted_reports = (
        "apk.json", "permission-check.json", "development-signing.json",
        "android-input-report.json", "android-phone-report.json",
        "android-voice-report.json", "android-performance-report.json",
        "gameplay.json", "gameplay-media.json", "profile.json",
        "render-work.json", "orchard-lod.json", "phone-close-after.json", "performance-render.json",
        "performance-render-proof.json",
    )
    for suffixes, kind in ((wanted_reports, "original technical report"),
                           (wanted_images, "original rendered image")):
        for filename in suffixes:
            for artifact in ARTIFACTS:
                for path in sorted((ci / artifact).rglob(filename)):
                    if not path.is_file():
                        continue
                    member = str(path.relative_to(ci / artifact))
                    if kind == "original rendered image":
                        with Image.open(path) as image:
                            require(image.format == "PNG"
                                    and 0 < image.width <= 8192 and 0 < image.height <= 8192,
                                    "Unsafe/unexpected preview image")
                            image.verify()
                    copy_file(path, artifact + "/" + member, kind, (artifact, member))
    require(any(row["kind"] == "original rendered image" for row in rows),
            "No original PNG fits the preview")
    index = {
        "source_commit": SOURCE_COMMIT, "run_id": RUN_ID,
        "controller_commit": controller["controller_commit"],
        "recovery_workflow_run_id": controller["recovery_workflow_run_id"],
        "review_status": "pending",
        "scope": "Original artifact bytes only; no resizing, re-encoding, visual approval, or new gameplay run.",
        "maximum_bytes": maximum, "files": rows, "omitted": omitted,
        "profile_pair_status": "Local source16/0.4 pair interrupted by executor loss; no completed paired proof supplied.",
    }
    fresh_json(output / "PREVIEW_MANIFEST.json", index)
    require(sum(path.stat().st_size for path in output.rglob("*") if path.is_file()) <= maximum,
            "Preview including its manifest exceeds 20 MiB")
    return index


def collect(args, client=None):
    output = args.output.resolve()
    repo = args.repo.resolve()
    require(not output.exists(), "Use a fresh output directory; previous proof is immutable")
    require(not output.is_relative_to(repo), "Keep collected artifacts outside the Git checkout")
    assembler, verifier = exact_assembler(repo)
    require(args.apksig_jar.is_file() and not args.apksig_jar.is_symlink()
            and sha256(args.apksig_jar) == assembler.APKSIG_SHA256,
            "Missing or wrong independently pinned apksig JAR")
    controller = controller_identity()
    output.mkdir(parents=True)
    args._created_output = True
    ci = output / "ci"
    ci.mkdir()
    fresh_json(output / "collector-source.json", {
        **controller, "selected_verifier": verifier,
        "scope": "Read-only recovery verification; no APK, emulator, engine or soak execution.",
    })
    client = client or GitHub(os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN") or "")
    run, raw = client.json(API_ROOT + "/actions/runs/" + str(RUN_ID))
    fresh_bytes(ci / "provider-run.json", raw)
    validate_run(run)
    index = pages(client, "/actions/runs/" + str(RUN_ID) + "/artifacts",
                  "artifacts", ci, "provider-artifacts")
    selected = select_artifacts(index, client.limits)
    fresh_json(ci / "artifact-provider-index.json", index)
    jobs_index = pages(client, "/actions/runs/" + str(RUN_ID) + "/jobs?filter=latest",
                       "jobs", ci, "provider-jobs")
    jobs = select_jobs(jobs_index, run["run_attempt"])
    fresh_json(ci / "provider-jobs.json", jobs_index)

    receipts = {}
    expanded = 0
    for row in selected:
        client.budget()
        name = row["name"]
        partial = ci / (name + ".zip.partial")
        client.download(row["archive_download_url"], partial, client.limits.archive_bytes,
                        expected_size=row["size_in_bytes"])
        check_download(partial, row)
        bounds = archive_preflight(partial, client.limits)
        expanded += bounds["expanded_bytes"]
        require(expanded <= client.limits.total_expanded_bytes,
                "All extracted archives exceed the total expansion limit")
        archive = ci / (name + ".zip")
        partial.rename(archive)
        extracted = extract_archive(archive, ci / name, client.limits)
        # Independent existing checker rehashes ZIP and extracted bytes.
        observed = assembler.inspect_archive(archive, ci / name)
        require(observed["members"] == extracted["members"], "Independent archive inspection differs")
        receipt = dict(row)
        receipt.update({
            "source_commit": SOURCE_COMMIT,
            "downloaded_zip_sha256": observed["sha256"],
            "downloaded_zip_bytes": observed["bytes"],
            "files": len(observed["members"]), "crc_verified": True,
            "expanded_bytes": bounds["expanded_bytes"],
            "members_sha256": hashlib.sha256(json.dumps(observed["members"],
                sort_keys=True, separators=(",", ":")).encode()).hexdigest(),
        })
        fresh_json(ci / (name + "-receipt.json"), receipt)
        fresh_json(ci / (name + "-members.json"), observed["members"])
        receipts[name] = receipt
        print("OROM_RECOVERY_ARCHIVE " + name + " " + observed["sha256"], flush=True)

    log_receipts = {}
    for name in JOBS:
        row = jobs[name]
        filename = "workflow-job.log" if name == "build" else "workflow-soak-job.log"
        metadata = client.download(API_ROOT + "/actions/jobs/" + str(row["id"]) + "/logs",
                                   ci / filename, client.limits.log_bytes)
        log_receipts[name] = {"job_id": row["id"], "run_attempt": run["run_attempt"],
                              "source_commit": SOURCE_COMMIT, "run_id": RUN_ID,
                              "file": filename, **metadata}
    fresh_json(ci / "workflow-logs-receipt.json", log_receipts)
    audits = audit_logs(assembler, ci, jobs)
    fresh_json(ci / "workflow-job-audit.json", audits)

    final_run, raw = client.json(API_ROOT + "/actions/runs/" + str(RUN_ID))
    fresh_bytes(ci / "provider-run-after.json", raw)
    validate_run(final_run)
    require(final_run["run_attempt"] == run["run_attempt"], "Run attempt changed while collecting")
    final_index = pages(client, "/actions/runs/" + str(RUN_ID) + "/artifacts",
                        "artifacts", ci, "provider-artifacts-after")
    final_selected = select_artifacts(final_index, client.limits)
    identity = lambda rows: [(r["id"], r["name"], r["digest"], r["size_in_bytes"]) for r in rows]
    require(identity(final_selected) == identity(selected), "Provider artifact identity changed")
    fresh_json(ci / "verified-run.json", {
        "id": RUN_ID, "source_commit": SOURCE_COMMIT, "status": "completed",
        "conclusion": "success", "run_attempt": run["run_attempt"],
        "raw_runtime_logs_accepted": True,
        "raw_log_audit_sha256": sha256(ci / "workflow-job-audit.json"),
        "provider_run_before_sha256": sha256(ci / "provider-run.json"),
        "provider_run_after_sha256": sha256(ci / "provider-run-after.json"),
        "scope": "Provider completion plus exact-source raw-log scan; technical inspection follows, visual review remains pending.",
    })
    inspection = argparse.Namespace(
        ci=ci, repo=repo, commit=SOURCE_COMMIT, run=RUN_ID,
        acceptance=ci / "verified-run.json", artifact_index=ci / "artifact-provider-index.json",
        apksig_jar=args.apksig_jar.resolve(), apksig_sha256=assembler.APKSIG_SHA256,
        expected_certificate_sha256=CERTIFICATE_SHA256,
        baseline_dir=None, local_profile_dir=None,
        output=args.assemble_output, check_only=args.assemble_output is None,
    )
    proof = assembler.inspect(inspection)
    require(proof["visual_inspection"]["status"] == "pending",
            "Collector must not invent a visual inspection")
    require(proof["local_profile_comparison"]["comparison_available"] is False,
            "Unavailable local pair cannot be claimed by remote recovery")
    client.budget()
    fresh_json(output / "technical-proof.json", assembler.public_proof(proof))
    preview_index = preview(ci, output / "preview", proof, receipts, controller)
    assembly = assembler.assemble(inspection, proof) if args.assemble_output else None
    result = {
        "validated": True, "source_commit": SOURCE_COMMIT, "run_id": RUN_ID,
        "controller_commit": controller["controller_commit"],
        "recovery_workflow_run_id": controller["recovery_workflow_run_id"],
        "artifacts": list(ARTIFACTS), "apk_sha256": proof["apk"]["sha256"],
        "signature": proof["signature"], "packaged_notice_count": proof["packaged_notice_count"],
        "visual_review": "pending", "local_baseline_comparison_available": False,
        "preview_files": len(preview_index["files"]), "assembly": assembly,
        "scope": "Existing exact-source artifacts verified; no new APK, soak, native run, or hardware performance claim.",
    }
    fresh_json(output / "RESULT.json", result)
    return result


def collect_prepared(args, client=None):
    """Separate single-artifact input recovery, never delivery acceptance."""
    output, repo = args.output.resolve(), args.repo.resolve()
    require(not output.exists() and not output.is_relative_to(repo),
            "Prepared recovery needs a fresh output outside the checkout")
    require(args.assemble_output is None, "Prepared-only recovery cannot assemble a delivery")
    assembler, verifier = exact_assembler(repo)
    controller = controller_identity()
    output.mkdir(parents=True)
    args._created_output = True
    ci = output / "ci"
    ci.mkdir()
    fresh_json(output / "collector-source.json", {**controller, "selected_verifier": verifier})
    client = client or GitHub(os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN") or "")
    run, raw = client.json(API_ROOT + "/actions/runs/" + str(RUN_ID))
    fresh_bytes(ci / "provider-run.json", raw)
    validate_run(run)
    jobs_index = pages(client, "/actions/runs/" + str(RUN_ID) + "/jobs?filter=latest",
                       "jobs", ci, "provider-jobs")
    select_jobs(jobs_index, RUN_ATTEMPT)
    index = pages(client, "/actions/runs/" + str(RUN_ID) + "/artifacts",
                  "artifacts", ci, "provider-artifacts")
    fresh_json(ci / "artifact-provider-index.json", index)
    name = "orom-prepared-assets"
    row = select_artifacts(index, client.limits, names=(name,))[0]
    partial = ci / (name + ".zip.partial")
    client.download(row["archive_download_url"], partial, client.limits.archive_bytes,
                    expected_size=row["size_in_bytes"])
    check_download(partial, row)
    archive_preflight(partial, client.limits)
    archive = ci / (name + ".zip")
    partial.rename(archive)
    extracted = extract_archive(archive, ci / name, client.limits)
    observed = assembler.inspect_archive(archive, ci / name)
    require(observed["members"] == extracted["members"], "Prepared asset inspection differs")
    receipt = dict(row)
    receipt.update({
        "source_commit": SOURCE_COMMIT, "downloaded_zip_sha256": observed["sha256"],
        "downloaded_zip_bytes": observed["bytes"], "files": len(observed["members"]),
        "crc_verified": True, "expanded_bytes": extracted["bounds"]["expanded_bytes"],
        "members_sha256": hashlib.sha256(json.dumps(observed["members"], sort_keys=True,
                                  separators=(",", ":")).encode()).hexdigest(),
    })
    fresh_json(ci / (name + "-receipt.json"), receipt)
    fresh_json(ci / (name + "-members.json"), observed["members"])
    final_run, raw = client.json(API_ROOT + "/actions/runs/" + str(RUN_ID))
    fresh_bytes(ci / "provider-run-after.json", raw)
    validate_run(final_run)
    final_index = pages(client, "/actions/runs/" + str(RUN_ID) + "/artifacts",
                        "artifacts", ci, "provider-artifacts-after")
    final = select_artifacts(final_index, client.limits, names=(name,))[0]
    require(all(final[key] == row[key] for key in ("id", "digest", "size_in_bytes")),
            "Prepared artifact changed during recovery")
    client.budget()
    result = {
        **controller, "source_commit": SOURCE_COMMIT, "run_id": RUN_ID,
        "prepared_asset_archive_verified": True, "artifact_id": row["id"],
        "archive_sha256": observed["sha256"], "archive_bytes": observed["bytes"],
        "members": len(observed["members"]), "technical_delivery_verified": False,
        "profile_performed": False,
        "scope": "One original prepared-assets archive only; no delivery acceptance, visual review, or profiling.",
    }
    fresh_json(output / "PREPARED_RESULT.json", result)
    return result


def parser():
    result = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    result.add_argument("--repo", type=Path, required=True, help="Git object database containing source16")
    result.add_argument("--output", type=Path, required=True, help="Fresh directory outside repository")
    result.add_argument("--apksig-jar", type=Path, help="Required unless --prepared-only; official apksig8.6.1")
    result.add_argument("--prepared-only", action="store_true", help="Recover only original prepared assets; no delivery acceptance")
    result.add_argument("--assemble-output", type=Path, help="Optional fresh exact-source delivery directory")
    return result


def failure_diagnostic(error):
    """Retain actionable trusted-verifier failures without leaking credentials."""
    known_verifier = (type(error).__module__ == "orom_source16_assembler"
                      and type(error).__name__ == "Refusal")
    if not isinstance(error, Refusal) and not known_verifier:
        # HTTP/transport exceptions may embed their complete signed URL.
        return type(error).__name__
    message = ("Source16 verifier: " if known_verifier else "") + str(error)
    message = re.sub(r"https?://[^\s<>\"']+", "[redacted URL]", message, flags=re.I)
    message = re.sub(
        r"\b(?:authorization\s*:\s*)?(?:bearer|token)\s+[A-Za-z0-9._~+/=-]+",
        "[redacted authorization]", message, flags=re.I)
    message = re.sub(r"\b(?:github_pat_[A-Za-z0-9_]+|gh[pousr]_[A-Za-z0-9_]+)\b",
                     "[redacted token]", message)
    message = re.sub(
        r"\b(?:sig|signature|access_token|token|x-amz-signature|x-amz-credential|jwt)"
        r"\s*=\s*(?:\"[^\"]*\"|'[^']*'|[^\s&]+)",
        "[redacted credential]", message, flags=re.I)
    message = re.sub(r"[\x00-\x1f\x7f]+", " ", message).strip()
    return message[:2000]


def main(argv=None):
    args = parser().parse_args(argv)
    args._created_output = False
    try:
        require(args.prepared_only or args.apksig_jar is not None,
                "--apksig-jar is required for delivery inspection")
        result = collect_prepared(args) if args.prepared_only else collect(args)
        marker = "OROM_RECOVERY_PREPARED_OK" if args.prepared_only else "OROM_RECOVERY_DELIVERY_OK"
        print(marker + " " + json.dumps(result, ensure_ascii=False))
        return 0
    except (Refusal, OSError, ValueError, TypeError, KeyError, BadZipFile,
            subprocess.SubprocessError, RuntimeError) as error:
        # Do not stringify transport exceptions: they can contain signed URLs.
        message = failure_diagnostic(error)
        # Known source16 verifier reasons stay actionable; API/storage failures
        # remain generic. Unmodified raw evidence is retained separately.
        if args._created_output and args.output.exists() and args.output.is_dir():
            failure = args.output / "COLLECTION_FAILED.json"
            if not failure.exists():
                fresh_json(failure, {"source_commit": SOURCE_COMMIT, "run_id": RUN_ID,
                                     "accepted": False, "reason": message,
                                     "partial_original_bytes_preserved": True})
        print("OROM_RECOVERY_DELIVERY_REFUSED: " + message, file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
