"""Read-only LR-119 stock source pin and exclusive-writer checkpoint validator.

CLI exits: 0 = reviewable structure, NEVER permission to write; 2 = held by
ownership/provenance; 1 = malformed packet or immutable evidence mismatch.
No Git mutation, network, code replay, or game/user-save access.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
SHARED = frozenset({
    "game/product_world.gd", "game/world_save.gd", "game/rural_life.gd",
    "game/rural_layout.gd", "game/main.gd", "game/lan_session.gd",
    "game/vehicle_directory.gd", "project.godot", "game/settlement.gd",
    "game/village_layout.gd", "game/climate.gd",
})
# A pin alone does NOT make any vehicle file available to write.
TRANSFER_CANDIDATES = frozenset({
    "game/vehicle.gd", "game/village_vehicle.gd", "game/rural_pickup.gd",
    "game/pickup_tailgate.gd",
})
REQUIRED_STOCK = SHARED | TRANSFER_CANDIDATES
OWNER_LR119 = "7c1dc026198ad4fff0413b1822cdebeac1cec793"
OWNER_V2 = "702825d566770537e872e54a14023e51a65db456"
FREEZE_PREFIXES = frozenset({"4eb251b0", "f055962d", "aa71df34"})
FLEET_V32_FINGERPRINT = "d038a750068b941d572aed6500a676564ef0d4ead3349008f42eec761d45677b"
OFFER_HEAD = "3d5560bd35d69cac5e694b1737969a8b5aeeff1b"
OFFER_TREE = "7718553d004df73767261a4b99226e227a96c184"
OFFER_PREFIX = "docs/evidence/lr119-j2-transport-handoff"
OFFER_ALLOWLIST = "07ca1706ebae94228adc679f14eebea59e24f09a"
OFFER_LANES = {"fleet-v3.2": (FLEET_V32_FINGERPRINT,9,136856),
               "traction-source": ("aa71df34c67793dc1520b5d9251ce6249eccf9998eb30f24b4313bb379dfee3d",8,98008)}
PAST_FLEET_SHA256 = {"4eb251b0":"4eb251b078b6da78be8c91cd07d5c8f07c3726bb8753c8a08b0e59caf1d4d791",
                     "f055962d":"f055962d6691b243a2e8de4c4f7a01645dcfac50670fb67f29ae5438a552aa7e"}
FULL = re.compile(r"[0-9a-f]{40}\Z")
SHA256 = re.compile(r"[0-9a-f]{64}\Z")
HEAD = re.compile(r"refs/heads/(?![./])(?!.*\.\.)(?!.*//)[A-Za-z0-9_.\-/]+\Z")
SAFE = re.compile(r"(?:[A-Za-z0-9_][A-Za-z0-9_.-]*/)*[A-Za-z0-9_][A-Za-z0-9_.-]*\Z")
NOMINAL = "PROPOSAL_REVIEWABLE_NOT_AUTHORIZED"
CLOSED = "TRANSFER_HELD"
INVALID = "INVALID_EVIDENCE"


class Invalid(ValueError):
    """Bad/moved/tampered source evidence. Fails closed."""


def require(ok: bool, code: str) -> None:
    if not ok:
        raise Invalid(code)


def object_oid(x, why):
    require(type(x) is str and FULL.fullmatch(x) is not None, why)
    return x


def label(x, why):
    require(type(x) is str and 0 < len(x.strip()) <= 500, why)
    return x


def array(x, why):
    require(type(x) is list, why)
    return x


def fields(x, names, why):
    require(type(x) is dict and set(x) == set(names), why)
    return x


def unique_obj(pairs):
    data = {}
    for key, value in pairs:
        require(key not in data, "DUPLICATE_JSON_KEY")
        data[key] = value
    return data


def load(path):
    def refuse(_):
        raise Invalid("NONFINITE_JSON")
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_obj,
                      parse_constant=refuse)


def branch_name(x):
    require(type(x) is str and HEAD.fullmatch(x) is not None and
            all(not p.endswith((".lock", ".")) and not p.startswith(".")
                for p in x.removeprefix("refs/heads/").split("/")), "INVALID_BRANCH")
    return x


def safe_path(x):
    require(type(x) is str and SAFE.fullmatch(x) is not None and
            all(not p.startswith(".") for p in x.split("/")), "INVALID_SOURCE_PATH")
    return x


class Git:
    def __init__(self, gitdir):
        self.gitdir = str(gitdir)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.env |= {"GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": os.devnull,
                     "GIT_NO_REPLACE_OBJECTS": "1", "GIT_OPTIONAL_LOCKS": "0",
                     "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0",
                     "GIT_PROTOCOL_FROM_USER": "0"}
    def git(self, *args, ok=(0,)):
        p = subprocess.run(["git", "--no-pager", "--no-optional-locks", "--no-replace-objects",
                            "-c", "core.fsmonitor=false", "-c", "protocol.allow=never", "--git-dir", self.gitdir, *args],
                           capture_output=True, env=self.env, timeout=15, check=False)
        require(p.returncode in ok, "GIT_UNREADABLE:" + args[0])
        return p.stdout, p.returncode

    def sha(self, oid, kind):
        object_oid(oid, "INVALID_FULL_GIT_OID")
        output, _ = self.git("cat-file", "-t", oid)
        require(output.strip() == kind.encode(), "WRONG_OBJECT_KIND:" + oid)
        raw, _ = self.git("cat-file", kind, oid)
        # Pin object content, not a mutable ref or substitute-object configuration.
        actual = hashlib.sha1(kind.encode() + b" " + str(len(raw)).encode() + b"\x00" + raw).hexdigest()
        require(actual == oid, "OBJECT_DIGEST_MISMATCH:" + oid)
        return raw

    def commit(self, oid):
        return self.sha(oid, "commit")

    def tree(self, oid):
        raw = self.commit(oid)
        first = raw.splitlines()[0].decode("ascii")
        require(first.startswith("tree "), "COMMIT_TREE_MISSING")
        tree = object_oid(first[5:], "INVALID_TREE")
        self.sha(tree, "tree")
        return tree

    def paths(self, commit, names):
        names = sorted(safe_path(x) for x in names)
        if not names:
            return {}
        data, _ = self.git("--literal-pathspecs", "ls-tree", "-r", "-z", commit, "--", *names)
        answer = {}
        for entry in data.split(b"\0")[:-1]:
            row, path = entry.decode("utf-8").split("\t", 1)
            mode, kind, oid = row.split(" ", 2)
            require(path in names, "UNEXPECTED_GIT_PATH:" + path)
            require(mode in {"100755", "100644"} and kind == "blob", "UNSAFE_FILE_MODE:" + path)
            require(path not in answer, "REPEATED_GIT_PATH")
            self.sha(oid, "blob")
            answer[path] = oid
        return answer

    def ancestor(self, old, new):
        self.commit(old)
        self.commit(new)
        _, rc = self.git("merge-base", "--is-ancestor", old, new, ok=(0,1))
        return rc == 0

    def candidate_objects(self, prefix):
        require(prefix in FREEZE_PREFIXES, "UNKNOWN_FREEZE_PREFIX")
        data, _ = self.git("rev-parse", "--disambiguate=" + prefix)
        evidence = {}
        for row in data.decode("ascii").splitlines():
            oid = object_oid(row, "BAD_DISAMBIGUATION")
            kind, _ = self.git("cat-file", "-t", oid)
            kind = kind.decode("ascii").strip()
            self.sha(oid, kind)
            evidence[oid] = kind
        return evidence


def verify_paths(git, head, pinned):
    require(type(pinned) is dict and pinned, "MISSING_FILE_PINS")
    for path, oid in pinned.items():
        safe_path(path)
        if oid is not None:
            object_oid(oid, "INVALID_PIN_BLOB")
    checked = git.paths(head, list(pinned))
    require({name: checked.get(name) for name in pinned} == pinned, "SOURCE_PATH_PIN_MISMATCH")
    return checked


def verify_owner_boundaries(git):
    x = git.paths(OWNER_LR119, ["LIVE_REQUESTS.md"])
    y = git.paths(OWNER_V2, ["JARVIS_OPERATING_PROTOCOL_V2.md"])
    require(x.get("LIVE_REQUESTS.md") is not None, "LR119_ASSIGNMENT_BLOB_ABSENT")
    require(y.get("JARVIS_OPERATING_PROTOCOL_V2.md") == "9031f592182d4c4d90601358ad7898343d4f4126",
            "OWNER_V2_PROTOCOL_BLOB_MISMATCH")
    require(b"## LR-119" in git.sha(x["LIVE_REQUESTS.md"], "blob"), "LR119_ASSIGNMENT_MARKER_ABSENT")


def verify_freezes(git, records, offer):
    fields(records, FREEZE_PREFIXES, "UNEXPECTED_FREEZE_SET")
    report = {}
    for short, rec in records.items():
        fields(rec, {"scope","api_lookup","advertised_head_matches","source_object"}, "BAD_FREEZE_RECORD")
        label(rec["scope"], "BAD_FREEZE_SCOPE")
        matches = [branch_name(x) for x in array(rec["advertised_head_matches"], "BAD_ADVERTISED_MATCHES")]
        local = git.candidate_objects(short)
        supplied = rec["source_object"]
        if supplied is None and offer and short == "aa71df34":
            report[short] = {"scope":rec["scope"],"state":"SHA256_MANIFEST_BYTES_VERIFIED",
                             "manifest_sha256":offer["lanes"]["traction-source"]["manifest_sha256"],
                             "manifest_git_blob":offer["lanes"]["traction-source"]["manifest_git_blob"],
                             "historical_remote_abbreviated_commit_lookup":rec["api_lookup"]}
            continue
        if supplied is None and offer and short in PAST_FLEET_SHA256:
            report[short] = {"scope":rec["scope"],"state":"SHA256_REFERENCE_VERIFIED_BYTES_NOT_AVAILABLE",
                             "claimed_original_sha256":PAST_FLEET_SHA256[short],
                             "found_in_verified_fleet_manifest":offer["lanes"]["fleet-v3.2"]["manifest_git_blob"],
                             "historical_remote_abbreviated_commit_lookup":rec["api_lookup"]}
            continue
        if supplied is None:
            require(rec["api_lookup"] in ("HTTP_422_COMMIT_LOOKUP", "NOT_QUERIED"),
                    "UNSUPPORTED_UNRESOLVED_STATUS")
            report[short] = {"scope":rec["scope"],"state":"UNRESOLVED_SOURCE_FREEZE",
                             "remote_commit_lookup":rec["api_lookup"],"advertised_matches":matches,
                             "read_only_object_database_matches":local,
                             "not_evidence_of":"absence of private source, cleanliness, or writer exit"}
            continue
        fields(supplied, {"oid","kind","head","path"}, "BAD_RESOLVED_SOURCE_OBJECT")
        oid = object_oid(supplied["oid"], "FULL_FREEZE_OID_REQUIRED")
        require(oid.startswith(short), "FREEZE_PREFIX_MISMATCH")
        kind = supplied["kind"]
        require(kind in {"commit","blob","tree"}, "BAD_FREEZE_KIND")
        git.sha(oid, kind)
        head = object_oid(supplied["head"], "FULL_SOURCE_HEAD_REQUIRED")
        if kind == "commit":
            require(head == oid and supplied["path"] is None, "FREEZE_COMMIT_PATH_MISMATCH")
        elif kind == "tree":
            require(git.tree(head) == oid and supplied["path"] is None, "FREEZE_TREE_LINK_MISMATCH")
        else:
            path = safe_path(supplied["path"])
            require(git.paths(head, [path]).get(path) == oid, "FREEZE_BLOB_NOT_PINNED_IN_HEAD")
        report[short] = {"scope":rec["scope"],"state":"GIT_OBJECT_VERIFIED","object":supplied}
    return report


def verify_rendezvous(git, exchange, stock, writer):
    """Structural reciprocal agreement. Identity is independently observed, never inferred."""
    out = []
    if writer["status"] in ("SCOPE_NOT_RELEASED","OFFERED_DETACHED_DERIVATIVES_ONLY"):
        out.append("BROADER_WRITE_BOUNDARY_NOT_RELEASED")
    elif writer["status"] != "QUIESCED_AT_RELEASE":
        out.append("CURRENT_WRITER_NOT_QUIESCED")
    if exchange is None:
        return out + ["NO_RECIPROCAL_LEDGER_EXCHANGE"]
    fields(exchange, {"token","latest_inbox","post_release_reviewed_identity",
                      "from_j2","from_j3"}, "BAD_EXCHANGE")
    token = label(exchange["token"], "MISSING_SCOPE_TOKEN")
    latest = object_oid(exchange["latest_inbox"], "LATEST_INBOX_PIN_REQUIRED")
    require(type(exchange["post_release_reviewed_identity"]) is bool, "INVALID_IDENTITY_FLAG")
    if not exchange["post_release_reviewed_identity"]:
        out.append("RECIPROCAL_AUTHOR_IDENTITIES_NOT_INDEPENDENTLY_VERIFIED")
    responses = []
    for party in ("J2","J3"):
        signed = exchange["from_" + party.lower()]
        fields(signed, {"ledger_commit","ledger_blob","payload"}, "BAD_EXCHANGE_NOTE")
        note = signed["payload"]
        fields(note, {"role","action","token","baseline","source_head","source_tree","paths",
                      "writer","state","workspace_status","tests","defects"}, "BAD_EXCHANGE_PAYLOAD")
        require(note["role"] == party and note["token"] == token, "RECIPROCAL_ID_MISMATCH")
        require(note["action"] == ("RELEASE" if party == "J2" else "ACCEPT"),
                "WRONG_COORDINATOR_ACTION")
        require(note["baseline"] == BASE, "STOCK_REPIN_NOT_ALLOWED")
        head = object_oid(note["source_head"], "SOURCE_HEAD_MISSING")
        require(git.tree(head) == note["source_tree"], "SOURCE_TREE_CHANGED")
        verify_paths(git, head, note["paths"])
        require(set(note["paths"]) <= TRANSFER_CANDIDATES and all(note["paths"].values()),
                "FOREIGN_OR_SHARED_PATH_REQUESTED")
        require(set(note["paths"]).isdisjoint(SHARED), "SHARED_SCOPE_PROTECTED")
        if note["workspace_status"] not in {"CLEAN_AT_EXACT_PATHS", "GIT_ARTIFACT_WITHOUT_WORKTREE"}:
            out.append(party + "_DIRTY_OR_UNVERIFIED_SCOPED_WORKSPACE")
        require(note["writer"] == party and note["state"] == ("QUIESCED" if party == "J2" else "ACCEPTS_NO_OVERLAP"),
                "WRITER_ACK_MISMATCH")
        require(array(note["tests"], "NO_TEST_EVIDENCE") and
                all(label(t, "INVALID_TEST_ENTRY") for t in note["tests"]), "NO_TEST_EVIDENCE")
        require(all(label(x, "INVALID_DEFECT_ENTRY") for x in array(note["defects"], "BAD_DEFECTS")),
                "BAD_DEFECTS")
        ledger = object_oid(signed["ledger_commit"], "LEDGER_COMMIT_REQUIRED")
        pin = object_oid(signed["ledger_blob"], "LEDGER_BLOB_REQUIRED")
        require(git.paths(ledger, ["LIVE_REQUESTS.md"]).get("LIVE_REQUESTS.md")==pin,
                "EXCHANGE_LEDGER_BLOB_MISMATCH")
        expected = "LR119-HANDOFF " + json.dumps(note, ensure_ascii=True, sort_keys=True, separators=(",",":"))
        # Verify exact marker in exact file; Git strings do not authenticate its author.
        lines = git.sha(pin, "blob").decode("utf-8").splitlines()
        require(lines.count(expected) == 1, "EXACT_LEDGER_MARKER_MISSING_OR_DUPLICATED")
        responses.append((ledger, note))
    if writer["ledger_commit"] != responses[0][0] or writer["ledger_blob"] != exchange["from_j2"]["ledger_blob"]:
        out.append("QUIESCENCE_ATTESTATION_NOT_TIED_TO_RELEASE")
    if responses[0][0] == responses[1][0] or not git.ancestor(responses[0][0], responses[1][0]):
        out.append("ORDERED_RECIPROCAL_COMMITS_NOT_PROVEN")
    if not git.ancestor(responses[1][0], latest):
        out.append("RECIPROCAL_CHECKPOINT_NOT_ON_CHECKED_INBOX_HEAD")
    for field in ("baseline", "source_head", "source_tree", "paths", "tests", "defects"):
        require(responses[0][1][field] == responses[1][1][field], "RECIPROCAL_SCOPE_MISMATCH:" + field)
    return out


def inspect_sealed_candidate(git, candidate):
    fields(candidate, {"fingerprint","reported_file_count","state","peer_state",
                       "ledger_commit","ledger_blob","reported_marker","artifact"},
           "INVALID_SEALED_CANDIDATE")
    digest=candidate["fingerprint"]
    require(type(digest) is str and SHA256.fullmatch(digest) is not None and
            digest == FLEET_V32_FINGERPRINT, "EXPECTED_SHA256_CANDIDATE_FINGERPRINT")
    require(type(candidate["reported_file_count"]) is int and candidate["reported_file_count"]==9,
            "REPORTED_CANDIDATE_FILE_COUNT_MISMATCH")
    head=object_oid(candidate["ledger_commit"],"CANDIDATE_LEDGER_COMMIT_REQUIRED")
    blob=object_oid(candidate["ledger_blob"],"CANDIDATE_LEDGER_BLOB_REQUIRED")
    require(git.paths(head,["LIVE_REQUESTS.md"]).get("LIVE_REQUESTS.md")==blob,
            "CANDIDATE_LEDGER_BLOB_MISMATCH")
    marker=label(candidate["reported_marker"],"MISSING_CANDIDATE_LEDGER_MARKER")
    require(digest in marker and marker.encode() in git.sha(blob,"blob"),
            "CANDIDATE_LEDGER_MARKER_MISSING")
    require(candidate["state"]=="AUTHOR_SEALED_REPORTED", "UNSUPPORTED_CANDIDATE_WRITER_STATE")
    require(candidate["peer_state"]=="READ_ONLY_REVIEW_STARTED_REPORTED",
            "UNSUPPORTED_CANDIDATE_REVIEW_STATE")
    item=candidate["artifact"]
    if item is None:
        return {"reported_source_kind":"64-hex artifact fingerprint; not a Git commit",
                "artifact_bytes_verified":False,"writer_scope":"candidate author seal only",
                "file_count_verified":False,"repo_or_public_allowlist_verified":False,
                "reported_peer_scope":"read-only; review was reported started",**candidate}
    fields(item,{"head","path","blob"},"BAD_CANDIDATE_ARTIFACT_PIN")
    artifact_head=object_oid(item["head"],"CANDIDATE_ARTIFACT_HEAD_REQUIRED")
    path=safe_path(item["path"])
    oid=object_oid(item["blob"],"CANDIDATE_ARTIFACT_BLOB_REQUIRED")
    require(git.paths(artifact_head,[path]).get(path)==oid,"CANDIDATE_ARTIFACT_NOT_LINKED")
    require(hashlib.sha256(git.sha(oid,"blob")).hexdigest()==digest,"CANDIDATE_BYTE_DIGEST_MISMATCH")
    return {"reported_source_kind":"64-hex artifact fingerprints are not Git commits",
            "artifact_bytes_verified":True,"writer_scope":"candidate author seal only",
            "file_count_verified":False,"repo_or_public_allowlist_verified":False,
            "reported_peer_scope":"read-only; review was reported started",**candidate}


def inspect_offer(git, o):
    if o is None:
        return None
    fields(o, {"head","tree","allowlist_blob","ledger_commit","ledger_blob",
               "reported_marker","branch"}, "INVALID_DETACHED_OFFER")
    require(o["head"]==OFFER_HEAD and o["tree"]==OFFER_TREE and git.tree(OFFER_HEAD)==OFFER_TREE,
            "DETACHED_OFFER_COMMIT_OR_TREE_MISMATCH")
    require(o["allowlist_blob"]==OFFER_ALLOWLIST, "DETACHED_ALLOWLIST_BLOB_MISMATCH")
    branch_name(o["branch"])
    head=object_oid(o["ledger_commit"],"OFFER_LEDGER_COMMIT_MISSING")
    blob=object_oid(o["ledger_blob"],"OFFER_LEDGER_BLOB_MISSING")
    require(git.paths(head,["LIVE_REQUESTS.md"]).get("LIVE_REQUESTS.md")==blob,
            "OFFER_LEDGER_BLOB_MISMATCH")
    require(label(o["reported_marker"],"OFFER_TEXT_MISSING").encode() in git.sha(blob,"blob"),
            "OFFER_MARKER_NOT_PINNED")
    commit=git.commit(OFFER_HEAD)
    parents=[line.removeprefix(b"parent ") for line in commit.split(b"\n\n",1)[0].splitlines()
             if line.startswith(b"parent ")]
    require(parents==[BASE.encode()], "OFFER_NOT_ADDITIVE_ON_EXACT_STOCK")
    raw,_=git.git("diff","--no-ext-diff","--no-textconv","--no-renames","--name-status","-z",BASE,OFFER_HEAD)
    changes=raw.decode("utf-8").split(chr(0))[:-1]
    require(len(changes)==44, "DETACHED_TREE_NOT_22_ADDITIONS")
    paths=sorted(safe_path(name) for kind,name in zip(changes[::2],changes[1::2],strict=True)
                 if kind=="A" and name.startswith(OFFER_PREFIX+"/"))
    require(len(paths)==22 and len(set(paths))==22,"DETACHED_TREE_HAS_FOREIGN_DELTA")
    pins=git.paths(OFFER_HEAD,paths)
    y={name.removeprefix(OFFER_PREFIX+"/"):git.sha(oid,"blob") for name,oid in pins.items()}
    require(pins.get(OFFER_PREFIX+"/source-file-allowlist.json")==OFFER_ALLOWLIST,
            "DETACHED_ALLOWLIST_UNLINKED")
    allowlist=fields(json.loads(y["source-file-allowlist.json"],object_pairs_hook=unique_obj),
                     {"lanes","native_approval","stock","stock_approval","transfer_effected","tree"},
                     "DETACHED_ALLOWLIST_SCHEMA")
    require(allowlist["stock"]==BASE and allowlist["tree"]==TREE and
            all(allowlist[k] is False for k in ("native_approval","stock_approval","transfer_effected")),
            "DETACHED_PACKET_CLAIMS_UNAUTHORIZED_APPROVAL")
    fields(allowlist["lanes"],OFFER_LANES,"DETACHED_LANES_MISMATCH")
    inventory={}
    expected={"README.md","source-file-allowlist.json","verify_handoff.py"}
    for lane,(digest,count,nbytes) in OFFER_LANES.items():
        manifest_file=f"{lane}/freeze-manifest.json"
        actual=y[manifest_file]
        require(hashlib.sha256(actual).hexdigest()==digest,"DETACHED_MANIFEST_DIGEST_MISMATCH")
        index=json.loads(actual,object_pairs_hook=unique_obj)
        require(index["stock"]==BASE and index.get("tree",index.get("stock_tree"))==TREE,
                "DETACHED_MANIFEST_STOCK_PIN_MISMATCH")
        require(index.get("native_admission",False) is False and index.get("engine_or_native_run",False) is False,
                "DETACHED_MANIFEST_NATIVE_EVIDENCE_UNEXPECTED")
        ledger=allowlist["lanes"][lane]
        fields(ledger,index["files"],"DETACHED_MANIFEST_ALLOWLIST_ROW_MISMATCH")
        require(len(ledger)==count,"DETACHED_PAYLOAD_COUNT_MISMATCH")
        total=0
        for relative, sha in ledger.items():
            full=f"{lane}/{safe_path(relative)}"
            expected.add(full)
            raw=y[full]
            row=fields(index["files"][relative],{"bytes","sha256"},"INVALID_MANIFEST_FILE_ROW")
            require(sha==hashlib.sha256(raw).hexdigest()==row["sha256"] and
                    type(row["bytes"]) is int and len(raw)==row["bytes"],"DETACHED_PAYLOAD_MISMATCH")
            total+=len(raw)
        require(total==nbytes,"DETACHED_PAYLOAD_TOTAL_MISMATCH")
        expected.add(manifest_file)
        inventory[lane]={"payload_count":count,"payload_bytes":total,"manifest_sha256":digest,
                         "manifest_git_blob":pins[f"{OFFER_PREFIX}/{manifest_file}"]}
        if lane=="fleet-v3.2":
            require(index["v31_manifest_sha256"]==PAST_FLEET_SHA256["4eb251b0"] and
                    index["v31_independent_result_sha256"]==PAST_FLEET_SHA256["f055962d"],
                    "V31_REFERENCE_DIGEST_MISMATCH")
    require(set(y)==expected,"DETACHED_PATHS_OUTSIDE_ALLOWLIST")
    receipt={"state":"VERIFIED_DETACHED_DERIVATIVE_OFFER_NO_STOCK_GRANT",
             "authorization":"Read-only packet. Reciprocal derivative acceptance checked separately; no stock lease.",
             "file_count":len(paths),"lanes":inventory,"commit":OFFER_HEAD,"tree":OFFER_TREE,
             "allowlist_blob":OFFER_ALLOWLIST,"advertised_branch":o["branch"],
             "ledger_commit":head,"ledger_blob":blob}
    return receipt


def audit(git, snapshot):
    fields(snapshot, {"version","stock","related","freezes","sealed_candidate","detached_offer","writer","exchange"},
           "BAD_SNAPSHOT_VERSION_OR_FIELDS")
    require(type(snapshot["version"]) is int and snapshot["version"] == 1, "BAD_SNAPSHOT_VERSION")
    verify_owner_boundaries(git)
    stock = fields(snapshot["stock"], {"commit","tree","blobs"}, "BAD_STOCK_OBJECT")
    require(stock["commit"] == BASE and stock["tree"] == TREE and git.tree(BASE) == TREE,
            "STOCK_COMMIT_OR_TREE_MISMATCH")
    fields(stock["blobs"], REQUIRED_STOCK, "REQUIRED_STOCK_PINSET_NOT_COMPLETE")
    require(all(stock["blobs"].values()), "REQUIRED_STOCK_BLOB_ABSENT")
    verified_stock = verify_paths(git, BASE, stock["blobs"])
    history = []
    for h in array(snapshot["related"], "BAD_HISTORY"):
        fields(h, {"branch","commit","tree","blobs","role"}, "BAD_HISTORY_ENTRY")
        branch_name(h["branch"])
        require(git.tree(h["commit"]) == h["tree"], "HISTORICAL_TREE_MISMATCH")
        label(h["role"],"HISTORICAL_ROLE_REQUIRED")
        verify_paths(git, h["commit"], h["blobs"])
        modified_shared = sorted(p for p,d in h["blobs"].items() if p in SHARED and
                                 d != verified_stock[p])
        modified_transfer = sorted(p for p,d in h["blobs"].items() if p in TRANSFER_CANDIDATES and
                                   d != verified_stock[p])
        history.append({"branch":h["branch"],"commit":h["commit"],"tree":h["tree"],
                        "comparison":"selected historical snapshot blobs vs stock; not delta/merge proof",
                        "changed_shared":modified_shared,"changed_transfer_candidates":modified_transfer,
                        "role":h["role"]})
    offer = inspect_offer(git, snapshot["detached_offer"])
    unresolved = verify_freezes(git, snapshot["freezes"], offer)
    candidate = inspect_sealed_candidate(git, snapshot["sealed_candidate"])
    if offer and candidate["artifact_bytes_verified"]:
        candidate |= {"file_count_verified":True,"repo_or_public_allowlist_verified":True}
    writer = fields(snapshot["writer"], {"coordinator","status","lanes","source","ledger_commit","ledger_blob"},
                    "BAD_WRITER_ATTESTATION")
    require(writer["coordinator"] == "J2" and
            writer["status"] in ("ACTIVE", "UNKNOWN", "SCOPE_NOT_RELEASED", "OFFERED_DETACHED_DERIVATIVES_ONLY", "QUIESCED_AT_RELEASE"), "BAD_WRITER_STATE")
    for lane in array(writer["lanes"], "BAD_WRITER_LANES"):
        label(lane,"INVALID_LANE")
    claim = label(writer["source"], "MISSING_WRITER_ATTESTATION_LOCATION")
    writer_head = object_oid(writer["ledger_commit"],"WRITER_LEDGER_HEAD_REQUIRED")
    writer_blob = object_oid(writer["ledger_blob"],"WRITER_LEDGER_BLOB_REQUIRED")
    require(git.paths(writer_head, ["LIVE_REQUESTS.md"]).get("LIVE_REQUESTS.md")==writer_blob,
            "WRITER_LEDGER_BLOB_MISMATCH")
    require(claim.encode() in git.sha(writer_blob, "blob"), "WRITER_LEDGER_MARKER_MISSING")
    reasons = verify_rendezvous(git, snapshot["exchange"], verified_stock, writer)
    if not candidate["artifact_bytes_verified"]:
        reasons.append("SEALED_CANDIDATE_ARTIFACT_BYTES_UNAVAILABLE")
    if any(x["state"] in ("UNRESOLVED_SOURCE_FREEZE","SHA256_REFERENCE_VERIFIED_BYTES_NOT_AVAILABLE")
           for x in unresolved.values()):
        reasons.append("LEGACY_FREEZE_SOURCE_BYTES_NOT_VERIFIED")
    return {"decision": CLOSED if reasons else NOMINAL,"reasons":reasons,
            "writes_authorized":False,"stock":verified_stock,"references":history,
            "freezes":unresolved,"sealed_candidate":candidate,"detached_offer":offer,"writer":writer,
            "tests_scope":"immutable Git objects and ownership assertions only",
            "verified_owner_assignment":OWNER_LR119,"verified_owner_protocol":OWNER_V2,
            "nonclaims":["No authentication of human authors; use verified UI/oversight context",
                         "No dirty-tree/live-worker inference from Git",
                         "No native, device, save, integration, PR/CI or transfer authority"]}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--git-dir",type=Path,required=True)
    ap.add_argument("--snapshot",type=Path,required=True)
    opts = ap.parse_args()
    try:
        r = audit(Git(opts.git_dir), load(opts.snapshot))
    except (Invalid, ValueError, KeyError, TypeError, OSError, subprocess.TimeoutExpired) as ex:
        print(json.dumps({"decision":INVALID,"reason":str(ex),"writes_authorized":False},
                         sort_keys=True))
        return 1
    print(json.dumps(r,indent=2,sort_keys=True))
    return 2 if r["decision"] == CLOSED else 0


if __name__ == "__main__":
    sys.exit(main())
