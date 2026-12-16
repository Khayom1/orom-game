#!/usr/bin/env python3
"""Fail-closed OROM source identity handoff. Never imports or runs game code."""
import argparse
import errno
import hashlib
import json
import os
import re
import shutil
import stat
import struct
import subprocess
import sys
import unicodedata
from fractions import Fraction
from pathlib import Path

REPO = "Khayom1/orom-game"
PREFIX = "docs/evidence/lr053-rural-assets/asset-pack/"
OWNER = "b402a920d00f62de5029602d6838eff4b93b6097"
HANDOFF = "ab4adf8eda62fb51d43d907b801464003f9a930b"
PUBLIC = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
PUBLIC_TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
PUBLIC_PARENT = "1b0cf1f72ecc85d584c7ae139f794431363768fb"
PRIVATE_HISTORICAL_TREE = "2e6aa94fff9b4564c575fc302b00125c340fbe25"
ENGINE = "4.6.3.stable.official.7d41c59c4"
LANES = {
    "school_lod": ("2cc0f4639cb2e38fb409dfc33747c1585887bdb1", "lr087/school-lod-v1/", 6),
    "clinic_porch": ("04ad5381a6babcd1660f4a0ce921ead7d085ff93", "lr087/clinic-porch-v2/", 6),
    "shop_edges": ("73964ecaa1b61e0b455eb97cdecd1f9ba12c5100", "lr087/shop-edges-v1/", 7),
    "civic_visual": ("9cf0e32eb8248aca0c8b9787cc40c34b514e4511", "lr087/civic-visual-v1/", 9),
    "house_transport": ("b5a09666331acedc5c156273c289c3320ab1b239", "lr087/house-transport-v1/", 11),
    "materializer": ("b07e2056efbec859b2d14ca28d576ab3c528f9bf", "lr097/consumer-v1/", 7),
}
GROUPS = {
    "engine_configuration": ("project.godot",),
    "player_motion": ("game/player.gd", "game/swim_motion.gd", "game/touch_controls.gd"),
    "collision": ("game/model.gd", "game/rural_layout.gd", "game/rural_world.gd",
                  "game/settlement.gd", "game/settlement_door.gd", "game/village_layout.gd",
                  "game/world_stream.gd"),
    "lod": ("game/orchard_lod.gd", "game/rural_world.gd", "game/world_stream.gd"),
    "pickup": ("assets/rural_vehicle/rural_pickup.glb", "game/interaction.gd",
               "game/pickup_tailgate.gd", "game/rural_carry_visual.gd",
               "game/rural_delivery.gd", "game/rural_pickup.gd", "game/stone.gd",
               "game/vehicle_directory.gd"),
    "checkpoint_context": ("game/main.gd", "game/main.tscn", "game/lan_session.gd",
                           "game/world_save.gd", "qa/checkpoint_recovery_test.gd"),
}
STRICT_MOTION = ("engine_configuration", "player_motion")
MODEL = "static_dry_unobstructed_no_native_player_test"
HOLDS = (
    "checkpoint_restore_and_old_saves",
    "physical_a35_performance_and_input",
    "native_civic_and_shop_placement_collision_lod_and_pickup",
    "real_lan_and_ownership_continuity",
    "runtime_rendering_streaming_and_import",
    "signed_apk_release_and_deployment",
)
FORMAT = "orom.j2.lr101.compatibility/1"
RECEIPT = "orom.j2.lr101.j1-source-check-receipt/1"
ZERO = "0" * 40
REGULAR = {"100644", "100755"}
LOCK_PATH = Path(__file__).with_name("source-lock.json")
MAX_GIT_OBJECT = 12 * 1024 * 1024


class Hold(ValueError):
    pass


def need(ok, why):
    if not ok:
        raise Hold(why)


def fullhex(s, n):
    return isinstance(s, str) and re.fullmatch("[0-9a-f]{%d}" % n, s) is not None and s != "0" * n


def exact_id(s, n, label):
    need(fullhex(s, n), label + ": exact lowercase nonzero digest required")
    return s


def canonical(value):
    return (json.dumps(value, ensure_ascii=True, allow_nan=False, sort_keys=True,
                       indent=2, separators=(",", ": ")) + "\n").encode("ascii")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def ident(kind, data):
    return hashlib.sha1(kind.encode() + b" " + str(len(data)).encode() + b"\x00" + data).hexdigest()


def json_read(data):
    def pairs(rows):
        out = {}
        for k, value in rows:
            need(k not in out, "duplicate JSON field: " + k)
            out[k] = value
        return out

    def invalid(value):
        raise Hold("non-finite JSON field: " + value)

    return json.loads(data, object_pairs_hook=pairs, parse_constant=invalid)


def bounded_file(path, limit, minimum=1):
    """Return regular opened file, refusing symbolic or special leaf paths."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
    except OSError as exc:
        if exc.errno == errno.ELOOP:
            raise Hold("input file must not be a symbolic link") from exc
        raise Hold("required local input file is unavailable") from exc
    try:
        entry = os.fstat(fd)
        need(stat.S_ISREG(entry.st_mode) and minimum <= entry.st_size <= limit,
             "file type or size outside bound")
        return os.fdopen(fd, "rb"), entry.st_size
    except BaseException:
        os.close(fd)
        raise


def file_bytes(path, limit):
    stream, count = bounded_file(path, limit)
    with stream:
        data = stream.read(limit + 1)
    need(len(data) == count, "input changed while reading")
    return data


def clean_component(name):
    need(name and name not in {".", ".."} and "/" not in name and "\\" not in name
         and unicodedata.normalize("NFC", name) == name and not name.endswith((".", " "))
         and all(ord(c) >= 32 and ord(c) != 127 for c in name)
         and name.casefold() not in {".git", ".godot"}, "non-canonical Git path component")
    return name


class Git:
    """Explicit local object database only: no refs, checkout, lazy fetch, or replacements."""

    def __init__(self, path):
        self.path = Path(path).resolve(strict=True)
        need(self.path.is_dir(), "Git database path is not a directory")
        binary = shutil.which("git")
        need(binary is not None, "local Git executable unavailable")
        self.cmd = [binary, "--no-replace-objects", "--git-dir=" + str(self.path),
                    "-c", "protocol.allow=never", "-c", "core.fsmonitor=false"]
        self.env = {"PATH": os.defpath, "LC_ALL": "C", "GIT_CONFIG_NOSYSTEM": "1",
                    "GIT_CONFIG_GLOBAL": os.devnull, "GIT_NO_LAZY_FETCH": "1",
                    "GIT_NO_REPLACE_OBJECTS": "1", "GIT_TERMINAL_PROMPT": "0",
                    "GIT_OPTIONAL_LOCKS": "0", "GIT_ALLOW_PROTOCOL": ""}
        self.commits = {}
        self.trees = {}
        self.records = {}
        need(self.run("rev-parse", "--show-object-format").strip() == b"sha1",
             "only SHA-1 Git repositories are valid for this inventory")

    def run(self, *parts):
        try:
            res = subprocess.run(self.cmd + list(parts), env=self.env, stdout=subprocess.PIPE,
                                 stderr=subprocess.PIPE, check=False, timeout=25)
        except subprocess.TimeoutExpired as exc:
            raise Hold("local Git read timed out") from exc
        need(res.returncode == 0, "missing or unreadable exact Git object")
        return res.stdout

    def obj(self, kind, oid, maximum=MAX_GIT_OBJECT):
        exact_id(oid, 40, "Git object")
        need(self.run("cat-file", "-t", oid).strip() == kind.encode(), "wrong exact Git object kind")
        size = int(self.run("cat-file", "-s", oid))
        need(0 < size <= maximum, "Git object size outside scope")
        data = self.run("cat-file", kind, oid)
        need(len(data) == size and ident(kind, data) == oid, "Git object bytes/identity mismatch")
        return data

    def commit(self, oid):
        if oid not in self.commits:
            header = self.obj("commit", oid, 1024 * 1024).split(b"\n\n", 1)[0].splitlines()
            need(header and header[0].startswith(b"tree "), "invalid Git commit header")
            tree = exact_id(header[0][5:].decode("ascii"), 40, "commit tree")
            parents = tuple(exact_id(r[7:].decode("ascii"), 40, "commit parent")
                            for r in header if r.startswith(b"parent "))
            need(len(parents) <= 8 and len(set(parents)) == len(parents), "invalid Git parent list")
            self.commits[oid] = tree, parents
        return self.commits[oid]

    def node(self, oid):
        if oid not in self.trees:
            data = self.obj("tree", oid, 1024 * 1024)
            rows, at, seen, last = [], 0, set(), b""
            while at < len(data):
                space = data.find(b" ", at)
                end = data.find(b"\0", space + 1)
                need(at < space < end and end + 21 <= len(data), "invalid Git tree frame")
                mode = data[at:space].decode("ascii")
                name = data[space+1:end]
                child = data[end+1:end+21].hex()
                need(mode in {"40000", "100644", "100755", "120000", "160000"},
                     "invalid Git mode")
                is_dir = mode == "40000"
                order = name + (b"/" if is_dir else b"")
                name = clean_component(name.decode("utf-8"))
                need(order > last and name.casefold() not in seen, "ambiguous or unordered Git paths")
                seen.add(name.casefold())
                rows.append((name, mode, child))
                last, at = order, end + 21
            self.trees[oid] = rows
        return self.trees[oid]

    def index(self, tree):
        result = {}
        visits = 0

        def walk(oid, prefix, depth):
            nonlocal visits
            visits += 1
            need(depth <= 28 and visits <= 3500, "Git tree traversal bound")
            for name, mode, child in self.node(oid):
                path = prefix + name
                if mode == "40000":
                    walk(child, path + "/", depth + 1)
                else:
                    need(path not in result and len(result) < 20000, "Git path coverage bound")
                    result[path] = (mode, child)

        walk(tree, "", 0)
        return result

    def record(self, index, path):
        need(path in index, "missing exact path: " + path)
        mode, oid = index[path]
        need(mode in REGULAR, "non-regular exact path: " + path)
        if oid not in self.records:
            data = self.obj("blob", oid)
            self.records[oid] = {"git_blob": oid, "bytes": len(data), "sha256": sha(data)}
        return {"mode": mode, **self.records[oid]}

    def text(self, index, path):
        self.record(index, path)
        return self.obj("blob", index[path][1]).decode("utf-8")

    def check_first_parent(self, commit):
        at = commit
        for hops in range(1, 257):
            _, parents = self.commit(at)
            need(parents and at != PUBLIC_PARENT, "not a descendant of exact #90 on first-parent chain")
            at = parents[0]
            if at == PUBLIC:
                need(self.commit(at)[0] == PUBLIC_TREE, "public #90 object unavailable")
                return hops
        raise Hold("first-parent proof exceeds limit or lacks exact #90")


def delta(g, head, exact_prefix, count):
    tree, parents = g.commit(head)
    need(len(parents) == 1, "source addition must have exactly one parent")
    parent = parents[0]
    inherited = g.index(g.commit(parent)[0])
    current = g.index(tree)
    needs = set(current) ^ set(inherited)
    changed = {p for p in current.keys() & inherited.keys() if current[p] != inherited[p]}
    need(not changed and needs <= current.keys() and len(needs) == count,
         "delta is not the exact additions-only allowlist")
    need(all(p.startswith(exact_prefix) and "/" not in p[len(exact_prefix):]
             and current[p][0] == "100644" for p in needs), "unexpected source path or mode")
    return {"commit": head, "tree": tree, "parent": parent,
            "directory": exact_prefix[:-1],
            "files": {p: g.record(current, p) for p in sorted(needs)}}


def build_lock(g):
    result = {name: delta(g, comm, PREFIX + base, size)
              for name, (comm, base, size) in LANES.items()}
    ledgers = {}
    for commit in (OWNER, HANDOFF):
        tree, parents = g.commit(commit)
        need(len(parents) == 1, "ledger ancestry invalid")
        paths = g.index(tree)
        record = g.record(paths, "LIVE_REQUESTS.md")
        text = g.text(paths, "LIVE_REQUESTS.md")
        if commit == OWNER:
            need("### LR-101 — Conditional J2 productive backlog refill" in text
                 and PRIVATE_HISTORICAL_TREE in text, "LR-101 owner ledger witness mismatch")
        else:
            need(all(c[:8] in text for c, _, _ in LANES.values())
                 and "SOURCE HANDOFF COMPLETE" in text, "LR-097 handoff ledger witness mismatch")
        ledgers[commit] = {"tree": tree, "parent": parents[0], "path": "LIVE_REQUESTS.md", **record}
    return {"repository": REPO, "schema": "orom.j2.lr101.source-lock/1",
            "ledgers": ledgers, "packages": result,
            "packages_inventory_sha256": sha(canonical(result)),
            "package_files": sum(len(pkg["files"]) for pkg in result.values()),
            "package_bytes": sum(a["bytes"] for pkg in result.values() for a in pkg["files"].values())}


def load_lock(g):
    found = build_lock(g)
    need(file_bytes(LOCK_PATH, 256 * 1024) == canonical(found),
         "local source lock does not match six re-read exact Git deltas")
    return found


def lane_states(g, index, lock):
    result = {}
    folded = {k.casefold(): k for k in index}
    directories = {}
    for leaf in index:
        parent, _, _ = leaf.rpartition("/")
        while parent:
            key = parent.casefold()
            need(directories.setdefault(key, parent) == parent, "ambiguous candidate directory path")
            parent, _, _ = parent.rpartition("/")
    for lane, info in lock["packages"].items():
        directory = info["directory"]
        prefix = directory + "/"
        # A missing package is clean only if its exact namespace remains
        # available. Do not follow leaf entries (including symlinks/gitlinks)
        # or disguise a differently cased ancestor as an absent directory.
        ancestor = directory
        while ancestor:
            key = ancestor.casefold()
            need(key not in folded, "candidate directory shadow: " + lane + " at " + ancestor)
            need(directories.get(key, ancestor) == ancestor,
                 "candidate directory alias: " + lane + " at " + ancestor)
            ancestor, _, _ = ancestor.rpartition("/")
        have = {real for key, real in folded.items() if key.startswith(prefix.casefold())}
        expected = info["files"]
        if not have:
            result[lane] = "absent"
            continue
        need(have == expected.keys(), "partial/alias/unexpected J2 package paths: " + lane)
        for p, rec in expected.items():
            need(g.record(index, p) == rec, "candidate J2 package byte/mode mismatch: " + p)
        result[lane] = "exact_source_present"
    return result


def only(regex, text, code):
    hit = re.findall(regex, text, re.M)
    need(len(hit) == 1, "nonunique or absent " + code)
    return hit[0]


def config_value(text, section, key):
    selected = only(r"^\[" + re.escape(section) + r"\]\s*\n([\s\S]*?)(?=^\[|\Z)",
                    text, "project section " + section)
    return only(r"^" + re.escape(key) + r"\s*=\s*([^\r\n]+)$", selected, key).strip()


def measure_motion(player, project, swim):
    def scalar(field, verb):
        return Fraction(only(r"^" + verb + r" " + field +
                             r"\s*:=\s*(\d+(?:\.\d+)?)\s*$", player, field))

    def integer(num):
        need(num.denominator == 1, "non-integral fixed motion projection")
        return num.numerator

    h = scalar("_standing_height", "var")
    r = Fraction(only(r"^\t+capsule\.radius\s*=\s*(\d+(?:\.\d+)?)\s*$", player, "radius"))
    v, gravity, prep = (scalar(name, "const") for name in ("JUMP_SPEED", "GRAVITY", "JUMP_PREPARATION"))
    hz = int(config_value(project, "physics", "common/physics_ticks_per_second"))
    layer = int(only(r"^\tcollision_layer\s*=\s*(\d+)$", player, "collision layer"))
    masks = only(r"^\tcollision_mask\s*=\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)$",
                 player, "collision mask")
    required_player = (
        "extends CharacterBody3D", "capsule.height = _standing_height",
        "collision_shape.position.y = _standing_height * 0.5",
        "velocity.y = JUMP_SPEED * (0.68 if in_water else 1.0)",
        "velocity.y -= GRAVITY * delta", "move_and_slide()", "if not bool(terrain_ready.call(next)):",
    )
    need(all(x in player for x in required_player)
         and "Transform3D(Basis.IDENTITY,Vector3(0,height*.5,0))" in swim,
         "unsupported capsule/jump source sequence")
    need(2*r < h and 1 <= hz <= 480 and 0 < v < 25 and 0 < gravity < 60,
         "impossible dry motion dimensions or rates")
    dt = Fraction(1, hz)
    rise = [Fraction(0)]
    velocity = v
    for _ in range(4000):
        rise.append(rise[-1] + velocity * dt)
        if rise[-1] <= 0:
            break
        velocity -= gravity * dt
    need(rise[-1] <= 0, "motion projection not bounded")
    apex = max(rise)
    return {"scope": MODEL, "height_mm": integer(h*1000), "radius_mm": integer(r*1000),
            "upright_center_mm": integer(h*500), "jump_mm_s": integer(v*1000),
            "gravity_mm_s2": integer(gravity*1000), "prepare_ms": integer(prep*1000),
            "physics_hz": hz, "physics_backend": config_value(project, "physics", "3d/physics_engine").strip('"'),
            "authored_main": config_value(project, "application", "run/main_scene").strip('"'),
            "device_render_profile": config_value(project, "rendering", "renderer/rendering_method.mobile").strip('"'),
            "layer": layer, "mask": int(masks[0]) | int(masks[1]) | int(masks[2]),
            "apex_ticks_after_takeoff": [i for i, y in enumerate(rise) if y == apex],
            "first_return_tick_at_or_below_launch_y": len(rise)-1,
            "dry_delta_apex_um": integer(apex*1_000_000),
            "dry_capsule_apex_above_launch_y_um": integer((h+apex)*1_000_000),
            "continuous_capsule_apex_above_launch_y_um": integer((h + v*v/(2*gravity))*1_000_000)}


def snapshot(g, commit, tree, lock):
    need(g.commit(commit)[0] == tree, "candidate commit/tree mismatch")
    index = g.index(tree)
    groups = {key: {p: g.record(index, p) for p in paths} for key, paths in GROUPS.items()}
    core = {"commit": commit, "tree": tree, "tracked_paths": len(index),
            "path_inventory_sha256": sha(canonical(index)), "source_groups": groups,
            "motion": measure_motion(g.text(index, "game/player.gd"), g.text(index, "project.godot"),
                                     g.text(index, "game/swim_motion.gd")),
            "lr097_source_packages": lane_states(g, index, lock)}
    return core


def public_snapshot(g, j2, lock):
    need(g.commit(PUBLIC) == (PUBLIC_TREE, (PUBLIC_PARENT,)), "public #90 immutable ancestry mismatch")
    result = snapshot(g, PUBLIC, PUBLIC_TREE, lock)
    need(result["tracked_paths"] == 812, "public #90 exact path count mismatch")
    clinic = lock["packages"]["clinic_porch"]
    evidence = json_read(j2.text(j2.index(clinic["tree"]), clinic["directory"] + "/clinic-route-evidence.json"))
    motion = result["motion"]
    need(evidence["input_git_blobs"]["game/player.gd"] ==
         result["source_groups"]["player_motion"]["game/player.gd"]["git_blob"]
         and evidence["input_git_blobs"]["project.godot"] ==
         result["source_groups"]["engine_configuration"]["project.godot"]["git_blob"],
         "public #90 is not the exact clinic modeled-motion source comparator")
    use = evidence["jump_model"]
    numeric_compare = {"stock_radius_m": motion["radius_mm"]/1000, "stock_height_m": motion["height_mm"]/1000,
                       "speed_m_s": motion["jump_mm_s"]/1000, "gravity_m_s2": motion["gravity_mm_s2"]/1000,
                       "tick_hz": motion["physics_hz"]}
    need(all(use.get(k) == val for k, val in numeric_compare.items()), "clinic motion model discrepancy")
    shop = lock["packages"]["shop_edges"]
    prior = json_read(j2.text(j2.index(shop["tree"]), shop["directory"] + "/shop-edge-contract.json"))["historical_capsule_input"]
    need(prior["path"] == "game/player.gd" and prior["oid"] != evidence["input_git_blobs"]["game/player.gd"],
         "historical storefront reference unexpectedly conflated with J1 player")
    return result, {"exact_motion_input_pair_from": "clinic LR-097", "matched": numeric_compare,
                    "distinct_historical_shop_capsule_input": prior,
                    "historical_has_no_current_motion_authority": True}


def engine_identity(path):
    file, count = bounded_file(path, 512 * 1024 * 1024, 64)
    h = hashlib.sha256()
    actual = 0
    with file:
        header = file.read(64)
        need(header[:7] == b"\x7fELF\x02\x01\x01" and len(header) == 64,
             "expected a Linux x86_64 ELF evidence file")
        kind, machine, version = struct.unpack_from("<HHI", header, 16)
        need(kind in {2, 3} and machine == 62 and version == 1, "engine binary format is incompatible")
        h.update(header)
        actual += len(header)
        while True:
            chunk = file.read(1024 * 1024)
            if not chunk:
                break
            actual += len(chunk)
            need(actual <= count, "engine evidence grew while reading")
            h.update(chunk)
    need(actual == count, "engine evidence changed while reading")
    return {"platform": "linux.x86_64", "binary_bytes": count, "binary_sha256": h.hexdigest()}


def receipt_template(candidate, inventory_id, challenge, engine):
    return {"schema": RECEIPT, "repository": REPO, "challenge": challenge,
            "scope": "exact_source_check_not_native",
            "apply_policy": "later_opt_in_source_use_only_never_auto_apply",
            "j2_inventory_sha256": inventory_id, "candidate": candidate,
            "engine_report": {"reported_version": ENGINE, **engine,
                              "authority": "external_j1_check_receipt_version_not_executed"},
            "native_device_and_save_holds": list(HOLDS)}


def candidate_check(g, baseline, lock, commit, tree, challenge, receipt_bytes,
                    receipt_sha, engine_path):
    for obj, size, meaning in ((commit, 40, "candidate commit"), (tree, 40, "candidate tree"),
                               (challenge, 64, "current challenge"), (receipt_sha, 64, "receipt pin")):
        exact_id(obj, size, meaning)
    need(sha(receipt_bytes) == receipt_sha, "receipt digest differs from external trusted pin")
    need(commit not in {PUBLIC, PUBLIC_PARENT, PRIVATE_HISTORICAL_TREE} and
         tree not in {PUBLIC_TREE, PRIVATE_HISTORICAL_TREE}, "historical J1 comparator/receipt cannot become current")
    normalized = json_read(receipt_bytes)
    need(isinstance(normalized, dict) and receipt_bytes == canonical(normalized),
         "receipt must be single strict canonical JSON record")
    need(normalized.get("candidate", {}).get("commit") == commit and
         normalized.get("candidate", {}).get("tree") == tree,
         "receipt candidate is not the externally selected current commit/tree")
    need(normalized.get("challenge") == challenge, "stale receipt, wrong current challenge")
    readback = snapshot(g, commit, tree, lock)
    depth = g.check_first_parent(commit)
    for group in STRICT_MOTION:
        need(readback["source_groups"][group] == baseline["source_groups"][group],
             "incompatible changed engine/player input: " + group)
    need(readback["motion"] == baseline["motion"], "not the modeled stock capsule/motion")
    engine = engine_identity(engine_path)
    expected = receipt_template(readback, lock["packages_inventory_sha256"], challenge, engine)
    need(receipt_bytes == canonical(expected),
         "receipt fields differ from exact candidate/engine/slots or assert unsupported compatibility")
    changed = sorted(key for key, old in baseline["source_groups"].items()
                     if readback["source_groups"][key] != old)
    return {"state": ("EXACT_SOURCE_BOUND_CONTEXT_REVIEW_REQUIRED" if changed else "EXACT_SOURCE_BOUND_NATIVE_HOLD"),
            "first_parent_steps_to_public_90": depth, "candidate": readback,
            "changed_source_groups_vs_historical_90": changed, "bound_receipt_sha256": receipt_sha,
            "receipt_binding_method": "external_sha256_and_challenge_not_a_signature",
            "engine_byte_identity": engine, "engine_reported_version_not_executed": ENGINE,
            "current_native_runtime_certificate": False}


def base_output(lock):
    return {"schema": FORMAT, "repository": REPO, "policy": "later_opt_in_source_use_only_never_auto_apply",
            "owner_revision": OWNER, "j2_inventory_sha256": lock["packages_inventory_sha256"],
            "j2_addition_files": lock["package_files"], "j2_addition_bytes": lock["package_bytes"],
            "native_device_and_save_holds": list(HOLDS), "current_native_runtime_certificate": False,
            "historical_private_ledger_tree": PRIVATE_HISTORICAL_TREE,
            "private_ledger_tree_read_or_reused": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--j2-git-dir", required=True, type=Path, help="preloaded local Git object database")
    p.add_argument("--j1-git-dir", type=Path, help="preloaded public #90 and, for candidate mode, exact J1 objects")
    p.add_argument("--commit")
    p.add_argument("--tree")
    p.add_argument("--challenge")
    p.add_argument("--receipt", type=Path)
    p.add_argument("--trusted-receipt-sha256")
    p.add_argument("--engine-file", type=Path)
    p.add_argument("mode", choices=["inventory", "historical", "draft-receipt", "check"])
    a = p.parse_args()
    try:
        j2 = Git(a.j2_git_dir)
        lock = load_lock(j2)
        if a.mode == "inventory":
            need(not any((a.j1_git_dir, a.commit, a.tree, a.challenge, a.receipt,
                          a.trusted_receipt_sha256, a.engine_file)), "unexpected inventory parameters")
            out = {**base_output(lock), "state": "HOLD_NO_EXACT_CURRENT_J1_RECEIPT", "source_lock": lock}
        else:
            need(a.j1_git_dir is not None, "no local exact J1 Git database supplied")
            j1 = Git(a.j1_git_dir)
            baseline, comparable = public_snapshot(j1, j2, lock)
            if a.mode == "historical":
                need(not any((a.commit, a.tree, a.challenge, a.receipt,
                              a.trusted_receipt_sha256, a.engine_file)), "unexpected historical parameters")
                out = {**base_output(lock), "state": "HOLD_HISTORICAL_PUBLIC_COMPARISON_ONLY",
                       "public_historical_snapshot": baseline, "comparable": comparable,
                       "recorded_public_pr": "https://github.com/Khayom1/orom-game/pull/90"}
            else:
                exact_id(a.commit, 40, "candidate commit")
                exact_id(a.tree, 40, "candidate tree")
                exact_id(a.challenge, 64, "current challenge")
                need(a.engine_file is not None, "engine byte evidence required")
                if a.mode == "draft-receipt":
                    need(a.receipt is None and a.trusted_receipt_sha256 is None,
                         "draft command does not take a trusted receipt")
                    need(a.commit not in {PUBLIC, PUBLIC_PARENT, PRIVATE_HISTORICAL_TREE} and
                         a.tree not in {PUBLIC_TREE, PRIVATE_HISTORICAL_TREE},
                         "historical J1 comparator/receipt cannot become current")
                    j1.check_first_parent(a.commit)
                    readback = snapshot(j1, a.commit, a.tree, lock)
                    need(all(readback["source_groups"][k] == baseline["source_groups"][k]
                             for k in STRICT_MOTION), "incompatible changed engine/player input")
                    need(readback["motion"] == baseline["motion"], "not the modeled stock capsule/motion")
                    out = {"state": "DRAFT_ONLY_NOT_EXTERNAL_APPROVAL",
                           "unsigned_receipt_candidate": receipt_template(
                               readback, lock["packages_inventory_sha256"], a.challenge,
                               engine_identity(a.engine_file))}
                else:
                    need(a.receipt is not None, "no externally pinned J1 receipt supplied")
                    result = candidate_check(j1, baseline, lock, a.commit, a.tree, a.challenge,
                                             file_bytes(a.receipt, 512 * 1024),
                                             a.trusted_receipt_sha256, a.engine_file)
                    out = {**base_output(lock), **result}
        sys.stdout.buffer.write(canonical(out))
        return 0
    except (Hold, OSError, ValueError, TypeError, AttributeError, KeyError, RecursionError) as exc:
        print("HOLD: " + str(exc), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
