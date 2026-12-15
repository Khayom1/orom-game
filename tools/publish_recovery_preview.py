#!/usr/bin/env python3
"""Publish bounded verified previews to one recovery ref; never alter game source."""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import urllib.error
import urllib.request

REPOSITORY = "Khayom1/orom-game"
BRANCH = "recovery/orom-16-delivery"
SOURCE = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
SOURCE_RUN = 49544759209
PREFIX = "verification/source16"
ARTIFACTS = {
    "orom-android-arm64", "orom-build-evidence", "orom-android-evidence",
    "orom-native-product-evidence", "orom-offline-soak",
}
IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp"}
ALLOWED_EXTENSIONS = IMAGE_EXTENSIONS | {".json", ".txt"}
MAX_FILE = 4 * 1024 * 1024
MAX_TOTAL = 32 * 1024 * 1024
MAX_FILES = 160


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def safe_path(value):
    require(isinstance(value, str) and value and "\\" not in value and "\x00" not in value,
            "Invalid preview path")
    require(not value.startswith("/") and not re.match(r"^[A-Za-z]:", value),
            "Absolute preview path")
    require(all(part not in ("", ".", "..") and not part.startswith(".")
                for part in value.split("/")), "Unsafe preview path component")
    path = PurePosixPath(value)
    require(path.suffix.lower() in ALLOWED_EXTENSIONS, "Unsupported preview file type")
    require(not any(part.lower() in {"private", "secrets", "credentials", "signing"}
                    for part in path.parts), "Private material is not a preview")
    return path


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "Duplicate JSON key")
        result[key] = value
    return result


def load_json(data):
    return json.loads(data.decode("utf-8"), object_pairs_hook=unique_object)


def hash_value(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value) is not None


def git_sha(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{40}", value) is not None


def validate_preview(directory, manifest_hash, scope, expected_head, recovery_run):
    require(scope in ("technical", "profile"), "Unexpected preview scope")
    require(hash_value(manifest_hash) and git_sha(expected_head), "Missing immutable preview identity")
    directory = Path(directory)
    require(directory.is_dir() and not directory.is_symlink(), "Missing/unsafe preview directory")
    manifest_path = directory / "PREVIEW_MANIFEST.json"
    require(manifest_path.is_file() and not manifest_path.is_symlink(), "Missing preview manifest")
    require(manifest_path.stat().st_size <= MAX_FILE, "Oversized preview manifest")
    raw = manifest_path.read_bytes()
    require(len(raw) <= MAX_FILE and sha256(raw) == manifest_hash, "Preview manifest digest mismatch")
    manifest = load_json(raw)
    require(manifest.get("source_commit") == SOURCE and manifest.get("run_id") == SOURCE_RUN,
            "Preview belongs to another source/run")
    require(manifest.get("controller_commit") == expected_head,
            "Preview belongs to another controller commit")
    require(str(manifest.get("recovery_workflow_run_id")) == str(recovery_run),
            "Preview belongs to another recovery workflow")
    require(manifest.get("review_status") == "pending",
            "This publisher cannot create or infer visual acceptance")
    rows = manifest.get("files")
    require(isinstance(rows, list) and 0 < len(rows) <= MAX_FILES, "Invalid preview inventory")
    declared = {}
    total = len(raw)
    files = {f"{PREFIX}/{scope}/PREVIEW_MANIFEST.json": raw}
    for row in rows:
        require(isinstance(row, dict), "Invalid preview member")
        path = safe_path(row.get("path"))
        name = str(path)
        require(name != "PREVIEW_MANIFEST.json" and name not in declared, "Duplicate preview member")
        require(type(row.get("bytes")) is int and 0 <= row["bytes"] <= MAX_FILE
                and hash_value(row.get("sha256")), "Invalid member size/hash")
        actual = directory.joinpath(*path.parts)
        require(actual.is_file() and not actual.is_symlink()
                and actual.resolve().is_relative_to(directory.resolve()), "Missing/unsafe preview member")
        require(actual.stat().st_size == row["bytes"], "Preview member size changed")
        data = actual.read_bytes()
        require(len(data) == row["bytes"] and sha256(data) == row["sha256"],
                "Preview member changed")
        if scope == "technical" and path.suffix.lower() in IMAGE_EXTENSIONS:
            require(row.get("artifact") in ARTIFACTS and type(row.get("artifact_id")) is int
                    and row["artifact_id"] > 0 and hash_value(row.get("archive_sha256")),
                    "Original image lacks provider artifact identity")
            member = safe_path(row.get("member"))
            require(member.suffix.lower() == path.suffix.lower()
                    and row.get("source_commit") == SOURCE and row.get("run_id") == SOURCE_RUN,
                    "Original image lacks source/member identity")
        total += len(data)
        require(total <= (20 * 1024 * 1024 if scope == "technical" else 12 * 1024 * 1024),
                "Preview scope byte limit exceeded")
        declared[name] = row
        files[f"{PREFIX}/{scope}/{name}"] = data
    actual_names = set()
    for path in directory.rglob("*"):
        require(not path.is_symlink(), "Symlink inside preview directory")
        if path.is_file():
            actual_names.add(path.relative_to(directory).as_posix())
    require(actual_names == set(declared) | {"PREVIEW_MANIFEST.json"},
            "Preview includes an unrecorded/missing file")
    return files, {
        "scope": scope, "manifest_sha256": manifest_hash, "files": len(files),
        "bytes": total, "review_status": "pending",
        "render_origin": ("Original source-run artifact members" if scope == "technical"
                          else "Fresh independent recovery profile, not original-run render output"),
    }


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, new_url):
        return None


class GitHub:
    def __init__(self, token):
        require(bool(token), "GITHUB_TOKEN unavailable")
        self.token = token
        self.opener = urllib.request.build_opener(NoRedirect())

    def api(self, method, tail, body=None):
        require(tail.startswith("/git/") and "\n" not in tail, "Unexpected API operation")
        url = "https://api.github.com/repos/" + REPOSITORY + tail
        data = None if body is None else json.dumps(body, separators=(",", ":")).encode()
        request = urllib.request.Request(url, data=data, method=method, headers={
            "Authorization": "Bearer " + self.token,
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "Content-Type": "application/json",
            "User-Agent": "OROM-source16-preview-publisher",
        })
        try:
            with self.opener.open(request, timeout=40) as response:
                require(response.status in (200, 201), "Unexpected GitHub response")
                raw = response.read(2 * 1024 * 1024 + 1)
                require(len(raw) <= 2 * 1024 * 1024, "Oversized GitHub response")
                return load_json(raw)
        except urllib.error.HTTPError as error:
            raise RuntimeError(f"GitHub preview API refused {method} {tail}: HTTP {error.code}") from None
        except urllib.error.URLError:
            raise RuntimeError("GitHub preview API transport failed") from None


def publish(github, files, expected_head):
    require(0 < len(files) <= MAX_FILES + 3 and sum(map(len, files.values())) <= MAX_TOTAL,
            "Combined preview budget exceeded")
    require(git_sha(expected_head), "Invalid expected proof-branch head")
    ref_tail = "/git/ref/heads/" + BRANCH
    head = github.api("GET", ref_tail)
    require(head.get("object", {}).get("sha") == expected_head,
            "Proof branch changed; refusing to overwrite or force")
    previous = github.api("GET", "/git/commits/" + expected_head)
    base_tree = previous.get("tree", {}).get("sha")
    require(git_sha(base_tree), "Missing current proof tree")
    entries = []
    for path, data in sorted(files.items()):
        safe_path(path)
        require(path.startswith(PREFIX + "/") and path.split("/")[2] in ("technical", "profile"),
                "Publication outside the proof directory")
        result = github.api("POST", "/git/blobs", {
            "content": base64.b64encode(data).decode("ascii"), "encoding": "base64",
        })
        expected_blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        require(result.get("sha") == expected_blob, "Published Git blob identity mismatch")
        entries.append({"path": path, "mode": "100644", "type": "blob", "sha": expected_blob})
    tree = github.api("POST", "/git/trees", {"base_tree": base_tree, "tree": entries})
    require(git_sha(tree.get("sha")), "Invalid published preview tree")
    commit = github.api("POST", "/git/commits", {
        "message": "Preserve source16 delivery and profile previews with original byte identities",
        "tree": tree["sha"], "parents": [expected_head],
    })
    require(git_sha(commit.get("sha")), "Invalid preview commit")
    require(github.api("GET", ref_tail).get("object", {}).get("sha") == expected_head,
            "Proof branch advanced during publication; source objects retained, ref untouched")
    updated = github.api("PATCH", "/git/refs/heads/" + BRANCH, {
        "sha": commit["sha"], "force": False,
    })
    require(updated.get("object", {}).get("sha") == commit["sha"], "Proof ref update not confirmed")
    return commit["sha"]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--technical-preview", type=Path, required=True)
    parser.add_argument("--technical-manifest-sha256", required=True)
    parser.add_argument("--profile-preview", type=Path)
    parser.add_argument("--profile-manifest-sha256")
    parser.add_argument("--expected-head", required=True)
    parser.add_argument("--recovery-run", type=int, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--validate-only", action="store_true")
    args = parser.parse_args(argv)
    try:
        require(args.recovery_run > 0 and not args.output.exists(), "Invalid run or existing output")
        files, technical = validate_preview(args.technical_preview, args.technical_manifest_sha256,
                                            "technical", args.expected_head, args.recovery_run)
        receipts = [technical]
        require(bool(args.profile_preview) == bool(args.profile_manifest_sha256),
                "Profile path/hash must be provided together")
        if args.profile_preview:
            more, receipt = validate_preview(args.profile_preview, args.profile_manifest_sha256,
                                             "profile", args.expected_head, args.recovery_run)
            require(not set(files) & set(more), "Overlapping preview scopes")
            files.update(more)
            receipts.append(receipt)
        require(sum(map(len, files.values())) <= MAX_TOTAL, "Combined preview budget exceeded")
        result = {
            "source_commit": SOURCE, "source_run_id": SOURCE_RUN,
            "controller_commit": args.expected_head, "recovery_workflow_run_id": args.recovery_run,
            "branch": BRANCH, "scopes": receipts, "visual_review_status": "pending",
            "validated_only": args.validate_only,
        }
        if not args.validate_only:
            result["published_commit"] = publish(GitHub(os.environ.get("GITHUB_TOKEN", "")),
                                                 files, args.expected_head)
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with args.output.open("x", encoding="utf-8") as stream:
            stream.write(json.dumps(result, indent=2) + "\n")
        print(json.dumps(result, indent=2))
        return 0
    except (ValueError, OSError, RuntimeError, KeyError, TypeError) as error:
        print("OROM_PREVIEW_REFUSED: " + str(error))
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
