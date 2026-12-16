#!/usr/bin/env python3
"""Check exact published LR-121 native evidence, not the OROM runtime."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys


REFERENCE_ENGINE = "4.8.stable.official.6b1d9928d"
TARGET_ENGINE = "4.6.3.stable.official.7d41c59c4"
FIXTURES = {
    "A-touch": ("A", "lr121-a-native-touch", "f6b0717ca54425ebd024bdd59ce90c47f6944717",
                "README.md", "604010e5acd12fe7592bdafaade08f016898ca7021b246d8091275812b85e024",
                77, "**77** checks passed"),
    "B-phone": ("B", "lr121-b-native-phone", "c2d0dc3aa2ea2af69f03277b25e4decfc1ebf4bd",
                "README.md", "0c617bb36d18554b0c922c5dfd1698c1481e807385999ce0f3f7323c525e86c5",
                84, "**84 fixture assertions** passed"),
    "C-workshop": ("C", "lr121-c-native-service-ux", "9f534121eac32f38bcdfcc1a66f04f44b511f5da",
                   "native-headless-receipt.txt", "fd55cfbc9903232e295f924c419c5acfd183526a1a0c69de0fd425ad461ce50e",
                   114, "114 passed / 0 failed"),
    "C-save-preview": ("C", "lr121-c-save-compat-ux", "5dedf341a8d7d43a8e717f1ba6ebfe2f28e159bc",
                       "native-headless-receipt.txt", "9b5dae426c7debc78bb80c60c44d07831c6525a317967d70157891e9e5550a92",
                       148, "148 passed / 0 failed"),
}
GATES = {
    "observed_headless": ("headless_host", "isolated_fixture"),
    "target_headless": ("headless_host", "isolated_fixture"),
    "rendered_native": ("graphical_host", "rendered_fixture"),
    "android_a35": ("physical_galaxy_a35", "device_acceptance"),
    "stock_integration": ("stock_game", "cross_bundle_integration"),
}
B_REPORT = {
    "kind": "author_inbox_report",
    "ledger_blob": "2b916bd8cf91d8feb2484433fe27eb35695bf916",
    "assertions": 84,
    "reported_exit": 0,
    "reported_os": "linux",
    "reported_archive_sha256": "d0bc2113065e481c9c2c2b2c37daa4e8be3fe9e27f0ab9ab0b6096e9a37907f3",
    "binary_sha256": None,
}
MAX_MANIFEST = 32_768
DEFAULT_MANIFEST = (Path(__file__).resolve().parents[3] / "docs" / "evidence" /
                    "jarvis4" / "lr121-native-readiness" / "published-native.json")


class InvalidEvidence(ValueError):
    """A manifest or repository no longer matches the reviewed snapshot."""


def require(ok, detail):
    if not ok:
        raise InvalidEvidence(detail)


def fields(value, expected, context):
    require(type(value) is dict and set(value) == set(expected.split()), context + ": unexpected or missing fields")


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate JSON key: {key}")
        result[key] = value
    return result


def reject_constant(value):
    raise InvalidEvidence(f"non-JSON number: {value}")


def load_manifest(path):
    with Path(path).open("rb") as stream:
        raw = stream.read(MAX_MANIFEST + 1)
    require(len(raw) <= MAX_MANIFEST, "manifest is too large")
    return json.loads(raw.decode("utf-8"), object_pairs_hook=unique_keys, parse_constant=reject_constant)


def scalar_types_equal(actual, expected):
    return (type(actual) is dict and set(actual) == set(expected)
            and all(type(actual[k]) is type(v) and actual[k] == v for k, v in expected.items()))


def check_manifest(manifest):
    fields(manifest, "schema target_engine fixtures", "manifest")
    require(type(manifest["schema"]) is int and manifest["schema"] == 1, "unsupported manifest schema")
    require(manifest["target_engine"] == TARGET_ENGINE, "exact target engine differs from reviewed target")
    packages = manifest["fixtures"]
    require(type(packages) is list, "fixtures must be an array")
    checked = {}
    for item in packages:
        fields(item, "fixture head gates", "fixture")
        name = item["fixture"]
        require(type(name) is str and name in FIXTURES and name not in checked, "unknown or duplicate fixture")
        _, _, head, _, _, count, _ = FIXTURES[name]
        require(item["head"] == head, name + ": changed or inexact subject head")
        gates = item["gates"]
        fields(gates, " ".join(GATES), name + " gates")
        for gate, (platform, scope) in GATES.items():
            where = name + "/" + gate
            evidence = gates[gate]
            fields(evidence, "status platform scope engine evidence", where)
            require(evidence["platform"] == platform and evidence["scope"] == scope, where + ": platform or scope mismatch")
            if gate == "observed_headless":
                require(evidence["status"] == "RECORDED_PASS" and evidence["engine"] == REFERENCE_ENGINE,
                        where + ": exact recorded native engine/status required")
                require(scalar_types_equal(evidence["evidence"], {"kind": "pinned_receipt", "assertions": count}),
                        where + ": mismatched recorded assertion evidence")
            elif gate == "target_headless" and name == "B-phone":
                require(evidence["status"] == "REPORTED_ONLY" and evidence["engine"] == TARGET_ENGINE,
                        where + ": the author's capture is not independent target acceptance")
                require(scalar_types_equal(evidence["evidence"], B_REPORT), where + ": mismatched author report provenance")
            else:
                require(evidence["status"] == "NOT_RUN" and evidence["engine"] is None and evidence["evidence"] is None,
                        where + ": explicit NOT_RUN without an engine or evidence is required")
        checked[name] = gates
    require(set(checked) == set(FIXTURES), "every reviewed native fixture (A/B/C) must be included")
    return checked


def read_only_git_environment():
    # Most Git commands honor repository selectors before their -C path.
    # Discard the full ambient Git namespace, including alternate objects,
    # indexed config injections, private namespaces and discovery overrides.
    clean = {key: value for key, value in os.environ.items() if not key.upper().startswith("GIT_")}
    clean.update(
        GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0",
        GIT_ALLOW_PROTOCOL="", GIT_CONFIG_NOSYSTEM="1",
        GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_SYSTEM=os.devnull,
    )
    return clean


class LocalGit:
    def __init__(self, path):
        target = Path(path).resolve(strict=True)
        marker = target / ".git"
        bare_marker = (target / "HEAD").is_file() and (target / "objects").is_dir()
        require(target.is_dir() and (marker.is_dir() or marker.is_file() or bare_marker),
                "--repo must point to a Git repository root, not a non-repository or nested path")
        self.path = str(target)
        self._environment = read_only_git_environment()
        mode = self._run("rev-parse", "--is-bare-repository").strip()
        require(mode in {b"true", b"false"}, "--repo did not produce a valid Git repository mode")
        option = "--absolute-git-dir" if mode == b"true" else "--show-toplevel"
        actual_path = Path(os.fsdecode(self._run("rev-parse", option).rstrip(b"\r\n"))).resolve(strict=True)
        require(actual_path == target, "--repo does not match Git's actual repository root")

    def _run(self, *args):
        try:
            result = subprocess.run(
                ["git", "--no-replace-objects", "-C", self.path, *args],
                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=self._environment, check=False, timeout=8,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            raise InvalidEvidence(f"cannot read local Git evidence: {error}") from error
        require(result.returncode == 0, "required published Git ref/object is unavailable locally")
        return result.stdout

    def head(self, ref):
        return self._run("rev-parse", "--verify", "--end-of-options", ref + "^{commit}").decode("ascii").strip()

    def blob(self, head, path):
        return self._run("cat-file", "blob", head + ":" + path)


def audit(manifest, repo):
    claims = check_manifest(manifest)
    fixtures = {}
    for name, (bundle, slug, expected, filename, digest, _, excerpt) in FIXTURES.items():
        ref = "refs/remotes/origin/jarvis4/" + slug
        require(repo.head(ref) == expected, name + ": local published ref moved or has not been refreshed")
        path = f"docs/evidence/jarvis4/{slug}/{filename}"
        raw = repo.blob(expected, path)
        require(hashlib.sha256(raw).hexdigest() == digest, name + ": published receipt bytes differ")
        line = raw.decode("utf-8")
        require(REFERENCE_ENGINE in line and "headless" in line and excerpt in line,
                name + ": pinned receipt lacks the recorded engine, headless boundary, or result")
        fixtures[name] = {"bundle": bundle, "head": expected, "local_tracking_ref": ref,
                          "receipt_path": path, "receipt_sha256": digest, "gates": claims[name]}
    return summarize(fixtures, claims)


def summarize(fixtures, claims):
    # Aggregate distinct evidence dimensions, not numeric checks or package PASSes.
    blockers = []
    for name, gate, why in [
        ("TARGET_ENGINE_HEADLESS", "target_headless", "No independent exact 4.6.3 replay for the selected heads; B capture is author-reported only."),
        ("RENDERED_NATIVE", "rendered_native", "No rendering, visual, or graphical timing evidence."),
        ("PHYSICAL_ANDROID_A35", "android_a35", "No measured A35 device behavior or platform lifecycle."),
        ("STOCK_CROSS_BUNDLE", "stock_integration", "No shared OROM execution, authority handoff, or cross-bundle integration evidence."),
    ]:
        not_run = [key for key in fixtures if claims[key][gate]["status"] == "NOT_RUN"]
        reported = [key for key in fixtures if claims[key][gate]["status"] == "REPORTED_ONLY"]
        blockers.append({"id": name, "why": why, "not_run": not_run, "reported_only": reported})
    return {"snapshot": "VERIFIED_LOCAL_RECEIPTS", "integration_readiness": "BLOCKED",
            "required_target_engine": TARGET_ENGINE, "fixtures": fixtures, "blockers": blockers}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, help="local Git mirror containing the approved refs")
    parser.add_argument("--manifest", default=DEFAULT_MANIFEST, help="manifest to validate; pin policy is not configurable")
    parser.add_argument("--require-ready", action="store_true", help="exit 2 if a verified snapshot is still blocked")
    args = parser.parse_args(argv)
    try:
        report = audit(load_manifest(args.manifest), LocalGit(args.repo))
    except (ValueError, OSError) as error:
        print(f"invalid native evidence: {error}", file=sys.stderr)
        return 1
    print(json.dumps(report, ensure_ascii=False, sort_keys=True, indent=2))
    return 2 if args.require_ready and report["integration_readiness"] != "READY" else 0


if __name__ == "__main__":
    sys.exit(main())
