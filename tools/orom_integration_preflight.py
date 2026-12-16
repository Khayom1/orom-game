#!/usr/bin/env python3
"""Offline, read-only LR-047 promotion preflight for a reviewer-owned plan."""

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path, PurePosixPath


SOURCE16 = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
FIXTURES = (
    "lr042-signed-reference", "world-traversal-streaming", "terrain-physics",
    "fauna-gameplay", "vehicle-gameplay", "graphics-audio", "save-lan-offline",
    "galaxy-a35-performance",
)
GENERATORS = {
    "assets/rural/manifest.json": "tools/rural_assets.py",
    "assets/rural_fauna/manifest.json": "tools/rural_fauna_assets.py",
    "assets/rural_vehicle/manifest.json": "tools/rural_vehicle_assets.py",
    "assets/settlement/manifest.json": "tools/settlement_assets.py",
}
PROTECTED = (
    ".git", ".github", "android", "tools/android", "tools/emulator.sh",
    "export_presets.cfg", "tools/check_development_signing.py",
    "LIVE_REQUESTS.md", "JARVIS_START.md",
)
FILE_MODES = {b"100644", b"100755"}
SHA = re.compile(r"[0-9a-f]{40}\Z")
DIGEST = re.compile(r"[0-9a-f]{64}\Z")
TOKEN = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9_.:-]{0,127}\Z")
MAX_JSON_BYTES = 4 * 1024**2


class Refusal(Exception):
    """The plan, repository or combined evidence did not meet the gate."""


def require(condition, reason):
    if not condition:
        raise Refusal(reason)


def exact_keys(obj, fields, label):
    require(isinstance(obj, dict) and obj.keys() == set(fields.split()),
            f"{label}: unexpected or missing fields")


def flag_value(pattern, value, label):
    require(isinstance(value, str) and pattern.fullmatch(value) is not None,
            f"{label}: malformed value")
    return value


def path_value(value, label):
    require(isinstance(value, str) and 0 < len(value) < 1024 and value.isprintable()
            and "\\" not in value and not value.startswith("/"), f"{label}: malformed path")
    require(all(part not in {"", ".", "..", ".git"} for part in value.split("/")),
            f"{label}: noncanonical path")
    require(PurePosixPath(value).as_posix() == value, f"{label}: noncanonical path")
    return value


def own_path(value):
    path = path_value(value, "owned path")
    require(not any(path == p or path.startswith(p + "/") for p in PROTECTED)
            and not path.lower().endswith((".keystore", ".jks", ".p12", ".apk"))
            and not PurePosixPath(path).name.startswith(".env"),
            f"protected path {path}")
    return path


def read_json(path, label):
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, f"{label}: duplicate JSON key")
            result[key] = value
        return result
    with path.open("rb") as stream:
        raw = stream.read(MAX_JSON_BYTES + 1)
    require(len(raw) <= MAX_JSON_BYTES, f"{label}: JSON size limit exceeded")
    return json.loads(raw, object_pairs_hook=pairs)


def file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def git(repo, *args):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update(GIT_OPTIONAL_LOCKS="0", GIT_TERMINAL_PROMPT="0", GIT_NO_LAZY_FETCH="1",
               GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
    result = subprocess.run(
        ["git", "--no-replace-objects", "--no-pager",
         "-c", "core.ignorestat=false", "-c", "core.untrackedCache=false",
         "-c", "core.fsmonitor=false", "-c", "core.hooksPath=" + os.devnull,
         "-C", str(repo), *args],
        env=env, stdin=subprocess.DEVNULL, capture_output=True, timeout=60, check=False,
    )
    require(result.returncode == 0, f"Git {args[0]} failed; verify local objects and worktree availability")
    return result.stdout


def validate_commit(repo, value, label):
    sha = flag_value(SHA, value, label)
    require(git(repo, "cat-file", "-t", sha) == b"commit\n", f"{label}: not a commit")
    return sha


def parents(repo, sha):
    info = git(repo, "rev-list", "--parents", "-n", "1", sha).decode("ascii").split()
    require(info and info[0] == sha, "Git returned a different commit")
    return info[1:]


def snapshot(repo, sha):
    rows = git(repo, "ls-tree", "-rz", "--full-tree", sha).split(b"\0")
    tree = {}
    for row in filter(None, rows):
        meta, name = row.split(b"\t", 1)
        mode, typ, oid = meta.split()
        tree[name.decode("utf-8")] = (mode, typ, oid.decode("ascii"))
    return tree


def changed(before, after):
    return {path for path in before.keys() | after.keys() if before.get(path) != after.get(path)}


def check_change(before, after, path, label):
    a, b = before.get(path), after.get(path)
    require(b is not None, f"{label}: deletion or rename of {path}")
    require(b[0] in FILE_MODES and b[1] == b"blob", f"{label}: unsupported type at {path}")
    require(a is None or a[:2] == b[:2], f"{label}: mode or type change at {path}")


def clean(repo, expected, label):
    require(git(repo, "rev-parse", "HEAD").decode("ascii").strip() == expected,
            f"{label}: worktree HEAD does not match exact commit")
    # Skip-worktree and assume-unchanged make ordinary Git status lie about
    # a local test checkout. Refuse both rather than mutating the index.
    flags = git(repo, "ls-files", "-v", "-z").split(b"\0")
    require(not any(row[:1] == b"S" or row[:1].islower() for row in flags),
            f"{label}: skip-worktree or assume-unchanged index entry")
    require(not git(repo, "status", "--porcelain=v1", "-z",
                    "--untracked-files=all", "--ignore-submodules=none"),
            f"{label}: dirty worktree (tracked, staged or untracked)")


def retained_worktrees(repo, heads):
    found = set()
    for record in git(repo, "worktree", "list", "--porcelain", "-z").split(b"\0\0"):
        fields = dict((k, v) for k, _, v in (row.partition(b" ") for row in record.split(b"\0")) if k)
        if b"HEAD" not in fields:
            continue
        head = fields[b"HEAD"].decode("ascii")
        if head in heads:
            clean(Path(os.fsdecode(fields[b"worktree"])), head, heads[head])
            found.add(head)
    return found


def write_allowlist(plan_row):
    entries = plan_row["paths"]
    require(isinstance(entries, list) and entries, "empty worker allowlist")
    paths = [own_path(value) for value in entries]
    require(len(set(paths)) == len(paths), "duplicate owned paths")
    return set(paths)


def verify_trees(repo, plan, worker_checkouts=()):
    exact_keys(plan, "schema base candidate workers coordination generated fixtures", "plan")
    require(type(plan["schema"]) is int and plan["schema"] == 1, "unsupported plan schema")
    base = validate_commit(repo, plan["base"], "integration base")
    candidate = validate_commit(repo, plan["candidate"], "combined candidate")
    clean(repo, candidate, "combined candidate")
    work = plan["workers"]
    require(isinstance(work, dict) and 1 <= len(work) <= 64, "empty or excessive worker ledger")
    previous = {}
    scopes = {}
    snaps = {}
    touched = {}
    saved = {base: snapshot(repo, base)}
    for label, row in work.items():
        flag_value(TOKEN, label, "worker ID")
        exact_keys(row, "base head paths dependencies", label)
        head = validate_commit(repo, row["head"], label + " head")
        require(head != base and head != candidate and head not in previous.values(),
                f"{label}: non-distinct worker head")
        start = validate_commit(repo, row["base"], label + " base")
        deps = row["dependencies"]
        require(isinstance(deps, list) and len(deps) <= 1
                and all(isinstance(d, str) and d in previous for d in deps),
                f"{label}: dependencies must name an earlier reviewed worker")
        require(start == (previous[deps[0]] if deps else base),
                f"{label}: wrong worker base or dependency")
        scope = write_allowlist(row)
        revisions = git(repo, "rev-list", "--first-parent", "--reverse", start + ".." + head).decode("ascii").split()
        require(1 <= len(revisions) <= 64, f"{label}: empty or excessive worker history")
        last = start
        local = saved[start]
        for rev in revisions:
            require(parents(repo, rev) == [last], f"{label}: worker history is not linear from declared base")
            current = snapshot(repo, rev)
            for path in sorted(changed(local, current)):
                check_change(local, current, path, label)
                require(path in scope, f"{label}: out-of-scope change {path}")
            last, local = rev, current
        require(last == head, f"{label}: wrong worker tip")
        actual = changed(saved[start], local)
        require(actual, f"{label}: no net reviewed changes")
        scopes[label], snaps[label], touched[label] = scope, local, actual
        previous[label] = head
        saved[head] = local

    tops = parents(repo, candidate)
    require(tops and tops[0] == base and set(tops[1:]) <= set(previous.values()),
            "candidate must be one checkpoint on the exact base; extra parents must be reviewed heads")
    combined = snapshot(repo, candidate)
    allowed = {}
    for label, scopeset in scopes.items():
        for path in scopeset:
            allowed.setdefault(path, set()).add(label)
    require(isinstance(plan["coordination"], dict), "invalid coordination map")
    overlap = {p for p, labels in allowed.items() if len(labels) > 1}
    require(set(plan["coordination"]) == overlap,
            "every overlapping owned path needs explicit coordination, with no stale entries")
    expected = dict(saved[base])
    actual_labels = {p: {n for n in touched if p in touched[n]} for p in set().union(*touched.values())}
    for path, entry in plan["coordination"].items():
        exact_keys(entry, "workers from_worker approval_id", "coordination")
        involved, winner = entry["workers"], entry["from_worker"]
        flag_value(TOKEN, entry["approval_id"], "coordination approval ID")
        require(isinstance(involved, list) and involved == sorted(allowed[path])
                and isinstance(winner, str) and winner in actual_labels.get(path, ()),
                f"invalid overlap resolution for {path}")
    for path, labels in actual_labels.items():
        selected = plan["coordination"][path]["from_worker"] if path in overlap else next(iter(labels))
        expected[path] = snaps[selected][path]

    require(isinstance(plan["generated"], dict), "invalid generated map")
    for path, entry in plan["generated"].items():
        own_path(path)
        exact_keys(entry, "generator generator_blob inputs sha256 approval_id", "generated file")
        require(path in GENERATORS and entry["generator"] == GENERATORS[path],
                f"unapproved generated output {path}")
        flag_value(TOKEN, entry["approval_id"], "generated approval ID")
        flag_value(SHA, entry["generator_blob"], "generator blob ID")
        flag_value(DIGEST, entry["sha256"], "generated SHA256")
        require(entry["generator"] in combined
                and combined[entry["generator"]][2] == entry["generator_blob"], f"generator changed for {path}")
        inputs = entry["inputs"]
        require(isinstance(inputs, dict) and inputs, f"missing generator inputs for {path}")
        for name, oid in inputs.items():
            name = path_value(name, "generator input")
            flag_value(SHA, oid, "input blob ID")
            require(name != path and name in combined and combined[name][1:] == (b"blob", oid),
                    f"wrong generator input {name}")
        require(path in combined and combined.get(path) != expected.get(path),
                f"unnecessary generated exception for {path}")
        check_change(saved[base], combined, path, "generated")
        payload = git(repo, "cat-file", "blob", combined[path][2])
        require(hashlib.sha256(payload).hexdigest() == entry["sha256"], f"wrong generated bytes at {path}")
        expected[path] = combined[path]

    bad = sorted(changed(expected, combined))
    require(not bad, "combined tree differs from reviewed content: " + ", ".join(bad))
    worktree_heads = {sha: label for label, sha in previous.items()}
    found = retained_worktrees(repo, worktree_heads)
    for pair in worker_checkouts:
        label, sep, path = pair.partition("=")
        require(sep and label in previous and path, "--worker-checkout requires WORKER=PATH")
        clean(Path(path), previous[label], label)
        found.add(previous[label])
    return {"base": base, "candidate": candidate, "workers": previous,
            "checked_worker_worktrees": sorted(worktree_heads[head] for head in found),
            "changed_paths": sorted(changed(saved[base], combined))}


def evidence_path(root, value):
    target = (root / path_value(value, "evidence path")).resolve(strict=True)
    require(target.is_relative_to(root) and target.is_file(), "evidence cannot escape its directory")
    return target


def verify_evidence(plan, root):
    require(isinstance(plan["fixtures"], dict) and set(plan["fixtures"]) == set(FIXTURES),
            "missing, unknown or incomplete combined fixture IDs")
    result_ids = set()
    raw_hashes = set()
    for name in FIXTURES:
        entry = plan["fixtures"][name]
        exact_keys(entry, "path sha256", name)
        digest = flag_value(DIGEST, entry["sha256"], "receipt SHA256")
        path = evidence_path(root, entry["path"])
        require(file_hash(path) == digest, f"{name}: receipt bytes do not match")
        receipt = read_json(path, name)
        exact_keys(receipt, "fixture candidate result_id passed raw raw_sha256 kind", name + " receipt")
        require(receipt["fixture"] == name and receipt["candidate"] == plan["candidate"]
                and receipt["passed"] is True, f"{name}: not a PASS for this exact combined commit")
        result_id = flag_value(TOKEN, receipt["result_id"], "result ID")
        require(result_id not in result_ids, f"{name}: reused result ID")
        result_ids.add(result_id)
        raw_digest = flag_value(DIGEST, receipt["raw_sha256"], "raw evidence SHA256")
        raw = evidence_path(root, receipt["raw"])
        require(raw != path and raw.stat().st_size > 0 and file_hash(raw) == raw_digest
                and raw_digest not in raw_hashes, f"{name}: empty, altered or reused raw evidence")
        raw_hashes.add(raw_digest)
        if name == "lr042-signed-reference":
            require(receipt["kind"] == "signed-reference-check", "missing strict LR-042 reference result")
            comparison = read_json(raw, name)
            require(isinstance(comparison, dict), "invalid LR-042 comparison")
            old = comparison.get("source16")
            new = comparison.get("candidate_source_only")
            world = comparison.get("world")
            require(isinstance(old, dict) and old.get("commit") == SOURCE16
                    and isinstance(new, dict) and new.get("commit") == plan["candidate"]
                    and isinstance(world, dict) and world.get("larger_envelope") is True
                    and world.get("connected_road_vertex_beyond_reference") is True,
                    "LR-042 strict comparison did not demonstrate expansion against source16")
        elif name == "galaxy-a35-performance":
            require(receipt["kind"] == "physical-galaxy-a35",
                    "headless, desktop and emulator results cannot fill Galaxy A35 acceptance")
        else:
            require(receipt["kind"] in ("native-runtime", "physical-galaxy-a35"),
                    f"{name}: source-only evidence is not runtime")
    return sorted(result_ids)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("plan", type=Path, nargs="?")
    parser.add_argument("--repo", type=Path, default=Path("."))
    parser.add_argument("--evidence-dir", type=Path)
    parser.add_argument("--worker-checkout", action="append", default=[], metavar="WORKER=PATH")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--tree-only", action="store_true", help="source rehearsal only, never promotable")
    mode.add_argument("--list-fixtures", action="store_true")
    args = parser.parse_args(argv)
    if args.list_fixtures:
        print(*FIXTURES, sep="\n")
        return 0
    if args.plan is None or not (args.tree_only or args.evidence_dir):
        parser.error("provide a reviewer plan and --evidence-dir (or --tree-only for rehearsal)")
    try:
        plan = read_json(args.plan, "plan")
        result = verify_trees(args.repo.resolve(), plan, args.worker_checkout)
        if not args.tree_only:
            result["fixture_receipt_ids"] = verify_evidence(plan, args.evidence_dir.resolve(strict=True))
            result["status"] = "PREFLIGHT_PASS_RECEIPTS_VERIFIED"
        else:
            result["status"] = "TREE_ONLY_NOT_PROMOTABLE"
        print(json.dumps(result, indent=2, sort_keys=True))
        return 0
    except Refusal as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
    except (OSError, ValueError, RecursionError, subprocess.TimeoutExpired):
        # Do not echo untrusted file contents, raw subprocess stderr or secrets.
        print("REFUSED: invalid input or unavailable local file, evidence or Git process", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
