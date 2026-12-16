#!/usr/bin/env python3
"""Read-only static regression budgets for selected OROM mobile UI source."""
import argparse
import json
import os
import re
import subprocess
import sys
from html.parser import HTMLParser
from pathlib import PurePosixPath
from xml.etree import ElementTree

BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
HUD = "04b3f7403dfba379e0029824ae1ece4897c22f4d"
PHONE = "8334f547a1fdbc846b79d086f1101e7a79c58bb4"
LIMIT_READ = 2 * 1024 * 1024
LFS_HEADER = b"version https://git-lfs.github.com/spec/v1"
NATIVE_CODE = ("game/phone_ui.gd", "game/phone_map.gd",
               "game/settings_panel.gd", "game/touch_controls.gd")
WEB_SUFFIXES = frozenset({".html", ".js", ".mjs", ".css", ".svg", ".png",
                         ".webp", ".jpg", ".jpeg", ".woff2"})


def group(required, dirs, suffixes, **limits):
    return (required, dirs, suffixes, limits)


def web_group(slug, **limits):
    path = f"tools/jarvis4/{slug}"
    return group((path + "/index.html",), (path,), WEB_SUFFIXES, **limits)


PROFILES = {
    "stock": (BASE, {
        "phone_map_touch_settings_scripts": group(
            NATIVE_CODE, (), {".gd"}, total_bytes=100_000, max_file_bytes=55_000,
            files=4, frame_hook_declarations=4),
        "phone_icons_wallpaper": group(
            ("assets/phone/wallpaper.svg",), ("assets/phone/icons",), {".svg"},
            total_bytes=20_000, max_file_bytes=1_536, files=20, svg_elements=288),
    }),
    "hud": (HUD, {"hud_prototype": web_group(
        "j4-011-contextual-hud", total_bytes=6_144, max_file_bytes=4_096,
        files=3, html_start_tags=50, svg_elements=60)}),
    "phone": (PHONE, {"phone_prototype": web_group(
        "j4-013-phone-interactions", total_bytes=5_632, max_file_bytes=4_096,
        files=3, html_start_tags=64, svg_elements=60)}),
}
METRICS = ("files", "total_bytes", "max_file_bytes", "frame_hook_declarations",
           "html_start_tags", "svg_elements")
FRAME_HOOK = re.compile(r"^func\s+_(?:process|physics_process)\s*\(", re.M)
XML_DECL = re.compile(br"<\s*!\s*(?:DOCTYPE|ENTITY)\b", re.I)
GIT_OID = re.compile(r"[0-9a-f]{40}(?:[0-9a-f]{24})?\Z")


class AuditError(Exception):
    pass


class StartTags(HTMLParser):
    def __init__(self):
        super().__init__()
        self.count = 0

    def handle_starttag(self, tag, attrs):
        self.count += 1

    def handle_startendtag(self, tag, attrs):
        self.count += 1


def run_git(repo, *args):
    env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0",
               GIT_OPTIONAL_LOCKS="0", GIT_ALLOW_PROTOCOL="")
    result = subprocess.run(
        ["git", "--no-replace-objects", "-C", repo, *args],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, check=False,
    )
    if result.returncode:
        raise AuditError(result.stderr.decode("utf-8", "replace").strip()
                         or f"git {args[0]} failed with exit {result.returncode}")
    return result.stdout


def revision(repo, ref):
    resolved = run_git(repo, "rev-parse", "--verify", "--end-of-options",
                       f"{ref}^{{commit}}").decode("ascii").strip()
    if not GIT_OID.fullmatch(resolved):
        raise AuditError("git did not return a full commit ID")
    return resolved


def entries(repo, commit, files, dirs):
    selectors = [f":(literal){p}" for p in sorted(set(files) | set(dirs))]
    raw = run_git(repo, "ls-tree", "--full-tree", "-rzl", commit, "--", *selectors)
    for record in raw.split(b"\0")[:-1]:
        fields, name = record.split(b"\t", 1)
        mode, kind, oid, size = fields.decode("ascii").split()
        path = name.decode("utf-8")
        if path in files or any(path.startswith(d + "/") or path == d for d in dirs):
            yield path, mode, kind, oid, None if size == "-" else int(size)


def source_metrics(suffix, raw):
    if suffix not in {".gd", ".html", ".svg"}:
        return {}
    text = raw.decode("utf-8", "strict")
    if suffix == ".html":
        parser = StartTags()
        parser.feed(text)
        parser.close()
        return {"html_start_tags": parser.count}
    if suffix == ".svg":
        if XML_DECL.search(raw):
            raise AuditError("SVG document types/entity declarations are not measured")
        root = ElementTree.fromstring(text)
        if root.tag not in {"svg", "{http://www.w3.org/2000/svg}svg"}:
            raise AuditError("expected SVG root")
        return {"svg_elements": sum(1 for _ in root.iter())}
    return {"frame_hook_declarations": len(FRAME_HOOK.findall(text))}


def scan_group(repo, commit, spec):
    files, dirs, suffixes, limits = spec
    inventory = {}
    findings = []
    for path, mode, kind, oid, size in entries(repo, commit, files, dirs):
        row = inventory[path] = {"git_oid": oid, "bytes": size, "mode": mode}
        if kind != "blob" or mode not in {"100644", "100755"} or size is None:
            findings.append({"code": "NON_REGULAR_RESOURCE", "path": path})
            continue
        suffix = PurePosixPath(path).suffix.lower()
        if path in dirs or suffix not in suffixes:
            findings.append({"code": "UNSUPPORTED_RESOURCE", "path": path})
            continue
        if size > LIMIT_READ:
            findings.append({"code": "RESOURCE_TOO_LARGE_TO_PARSE", "path": path,
                             "actual": size, "limit": LIMIT_READ})
            continue
        blob = run_git(repo, "cat-file", "blob", oid)
        if len(blob) != size:
            raise AuditError(f"git blob size mismatch for {path}")
        if blob.lstrip().startswith(LFS_HEADER):
            findings.append({"code": "GIT_LFS_POINTER", "path": path})
            continue
        try:
            row.update(source_metrics(suffix, blob))
        except (UnicodeError, ValueError, ElementTree.ParseError, AuditError) as error:
            findings.append({"code": "UNMEASURED_RESOURCE", "path": path,
                             "reason": str(error)})
    for path in sorted(set(files) - inventory.keys()):
        findings.append({"code": "REQUIRED_RESOURCE_MISSING", "path": path})
    sizes = [row["bytes"] for row in inventory.values() if row["bytes"] is not None]
    totals = {"files": len(inventory), "total_bytes": sum(sizes),
              "max_file_bytes": max(sizes, default=0)}
    for metric in METRICS[3:]:
        if metric in limits:
            totals[metric] = sum(row.get(metric, 0) for row in inventory.values())
    return {"inventory": inventory, "metrics": totals, "complete": not findings}, findings


def evaluate(repo, profile, base, candidate, groups):
    report = {"schema": 1, "evidence_type": "static_source_only",
              "profile": profile, "base_commit": base, "candidate_commit": candidate,
              "runtime": "NOT_MEASURED", "groups": {}}
    failures = []
    for name, spec in groups.items():
        baseline, base_errors = scan_group(repo, base, spec)
        if base_errors:
            raise AuditError(f"invalid baseline {name}: {json.dumps(base_errors, ensure_ascii=True)}")
        measured, findings = (baseline, []) if candidate == base else scan_group(repo, candidate, spec)
        before, after = baseline["inventory"], measured["inventory"]
        for path in sorted(set(before) - set(after) - set(spec[0])):
            findings.append({"code": "BASELINE_RESOURCE_MISSING", "path": path})
        for path in sorted(before.keys() & after.keys()):
            previous, current = before[path]["bytes"], after[path]["bytes"]
            if previous is None or current is None:
                continue
            limit = previous + max(256, (previous + 9) // 10)
            if current > limit:
                findings.append({"code": "PER_FILE_GROWTH", "path": path,
                                 "before": previous, "actual": current, "limit": limit})
        limits = spec[3]
        for metric, limit in limits.items():
            actual = measured["metrics"][metric]
            if actual > limit:
                findings.append({"code": "GROUP_BUDGET", "metric": metric,
                                 "actual": actual, "limit": limit})
        report["groups"][name] = {
            "baseline": baseline, "candidate": measured, "limits": limits,
            "delta": {metric: measured["metrics"][metric] - baseline["metrics"][metric]
                      for metric in limits},
        }
        failures.extend({"group": name, **finding} for finding in findings)
    report["findings"] = sorted(failures, key=lambda item: json.dumps(item, sort_keys=True))
    report["status"] = "FAIL" if failures else "PASS"
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Check Git snapshots with static mobile UI budgets (no engine/device run).")
    parser.add_argument("--repo", default=".", help="local OROM Git checkout")
    parser.add_argument("--profile", choices=PROFILES, default="stock")
    parser.add_argument("--candidate", help="commit/ref to compare; omit to reproduce baseline")
    args = parser.parse_args(argv)
    pin, groups = PROFILES[args.profile]
    try:
        base = revision(args.repo, pin)
        candidate = revision(args.repo, args.candidate) if args.candidate else base
        report = evaluate(args.repo, args.profile, base, candidate, groups)
    except (AuditError, OSError, UnicodeError, ValueError) as error:
        report = {"schema": 1, "evidence_type": "static_source_only",
                  "runtime": "NOT_MEASURED", "profile": args.profile,
                  "status": "ERROR", "reason": str(error)}
    print(json.dumps(report, indent=2, sort_keys=True, ensure_ascii=True))
    return {"PASS": 0, "FAIL": 1, "ERROR": 2}[report["status"]]


if __name__ == "__main__":
    sys.exit(main())
