#!/usr/bin/env python3
"""Build and verify a sealed source-only J2 handoff. No checkout or native actions."""
import argparse
from collections import Counter
import ctypes
import errno
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import runpy
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import uuid

HERE = Path(__file__).resolve().parent
LOCK_SHA = "86396584763089fe33ed856d147114f501879981ffaf6ba3bf0a6db6b4c31341"
CATALOG_SHA = "88d1c004665140eb3b83123af35b7f825b796edd6463a7bbf7c1ff97919b6f45"
OWNER_PIN = "09a557063245b8ff5a7da2e96b9dae0f88660aaa"
CATALOG_COMMIT = "87ceda1d0357d6167d7c74414710edcebabc0fbc"
MAT_COMMIT = "d67bc39369146c246ac293c4ca9152c96cf86fb7"
PACK = "docs/evidence/lr053-rural-assets/asset-pack/"
KIT = PACK + "lr087/"
ASSET = "assets/rural/reference_pack_lr053/"
MAT = KIT + "houses-entry-mat-v3/"
BUNDLE_NAME = "source-handoff"
RECEIPT = "receipt.json"
COMPOUNDS = {"du_hujra", "gil_i_safed", "havlii_bogh"}
REQUIRED = COMPOUNDS | {"general", "grocery", "visitor-office", "clinic", "school"}
FOOTPRINT_HOLD = "No placement, engine import, native tests, APK, CI, merge or release."


class Refused(ValueError):
    pass


def need(ok, why):
    if not ok:
        raise Refused(why)


def jbytes(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2,
                      allow_nan=False).encode("utf-8") + b"\n"


def pairs(rows):
    values = dict(rows)
    need(len(values) == len(rows), "duplicate JSON key")
    return values


def json_bytes(raw):
    def bad(value):
        raise Refused("non-finite JSON: " + value)
    return json.loads(raw.decode("utf-8"), object_pairs_hook=pairs, parse_constant=bad)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git_blob(raw):
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


def real_dir(path):
    path = Path(os.path.abspath(path))
    need(path.resolve(strict=True) == path and path.is_dir(), "stationary real directory required")
    return path


def regular(path, mode=None):
    s = path.lstat()
    need(stat.S_ISREG(s.st_mode) and not s.st_mode & 0o111 and
         (mode is None or (stat.S_IMODE(s.st_mode) == mode and s.st_nlink == 1)),
         "unsupported file, mode or link: " + path.name)
    return s


def relative(path):
    p = PurePosixPath(path)
    need(not p.is_absolute() and p.parts and p.as_posix() == path and
         not set(p.parts) & {".", "..", ".git", ".github", ".godot"} and
         not any(c in path for c in ("\0", "\\", ":", "\n", "\r")), "unsafe relative path")
    return p


def parents_of(paths):
    return {a.as_posix() for p in paths for a in relative(p).parents if a != PurePosixPath(".")}


def inventory(root, *, strict=False):
    """Returns file and directory paths; does not follow aliases or special entries."""
    files, folders = set(), set()
    for p in root.rglob("*"):
        rel = p.relative_to(root).as_posix()
        relative(rel)
        m = p.lstat().st_mode
        if stat.S_ISDIR(m):
            need(not strict or stat.S_IMODE(m) == 0o700, "unsafe snapshot directory")
            folders.add(rel)
        else:
            regular(p, 0o600 if strict else None)
            files.add(rel)
    return files, folders


def verify_bytes(raw, pin):
    need(pin["mode"] == "100644" and len(raw) == pin["bytes"]
         and sha(raw) == pin["sha256"] and git_blob(raw) == pin["git_blob"],
         "upstream byte pin failed: " + pin["source_path"])


def load_pins():
    path = HERE / "upstream.lock.json"
    regular(path)
    raw = path.read_bytes()
    need(sha(raw) == LOCK_SHA, "unreviewed consumer source lock")
    sealed = json_bytes(raw)
    pins = sealed["pins"]
    need(sealed["schema"] == "orom.j2.consumer-upstream-lock/1"
         and sealed["request_git"] == OWNER_PIN and sealed["repo"] == "Khayom1/orom-game"
         and set(pins) == {"catalog", "mat"}
         and pins["catalog"]["commit"] == CATALOG_COMMIT and len(pins["catalog"]["files"]) == 7
         and pins["mat"]["commit"] == MAT_COMMIT and len(pins["mat"]["files"]) == 9,
         "consumer lock identity")
    return pins


def read_flat_release(folder, pin, prefix):
    paths, dirs = inventory(folder)
    need(paths == set(pin["files"]) and not dirs, "immutable release subtree missing or expanded")
    out = {}
    for name, spec in pin["files"].items():
        need(spec["source_path"] == prefix + name and relative(name).name == name, "release path scope")
        regular(folder / name)
        blob = (folder / name).read_bytes()
        verify_bytes(blob, spec)
        out[spec["source_path"]] = blob
    return out


class Sources:
    def __init__(self, args):
        self.pins = load_pins()
        self.catalog_dir = real_dir(args.catalog)
        self.base_dir = real_dir(args.base)
        self.bundle = None if args.bundle is None else real_dir(args.bundle)
        self.git = None if args.git is None else real_dir(args.git)
        self.mat_from = None if args.mat_source is None else real_dir(args.mat_source)
        need(self.mat_from is None or args.opt_in_du_mat, "unused overlay input requires explicit opt-in")
        need(not args.opt_in_du_mat or self.mat_from is not None or self.git is not None,
             "opt-in requires pinned mat subtree or mat blobs preloaded in Git")
        self.opt_in = args.opt_in_du_mat
        catalog_files = read_flat_release(self.catalog_dir, self.pins["catalog"], PACK + "lr092-catalog-v2/")
        # The only upstream code loaded is the byte-verified catalog verifier and its reviewed v1 core.
        v2 = SimpleNamespace(**runpy.run_path(str(self.catalog_dir / "check_delta.py")))
        i = self.intake = v2.Intake(self.base_dir, bundle=self.bundle, git=self.git)
        base_paths, base_dirs = inventory(self.base_dir)
        need(base_paths == {Path(p).name for p in i.lock["base_catalog"]["files"]} and not base_dirs,
             "unregistered file in v1 verifier folder")
        if self.bundle is not None:
            b_paths, b_dirs = inventory(self.bundle)
            need(b_paths == i.files.keys() and b_dirs == parents_of(b_paths), "unregistered source subtree")
        self.catalog = i.replay()
        need(sha(i.core.encode(self.catalog)) == CATALOG_SHA
             and self.catalog["base_catalog"]["commit"] == self.pins["catalog"]["parent"]
             and self.catalog["paired_source_preflight"] == "SOURCE_ONLY"
             and set(self.catalog["buildings"]) == REQUIRED
             and not self.catalog["blocking_source_holds"]
             and self.catalog["placement_authorized"] is self.catalog["apk_authorized"] is False
             and self.catalog["native_acceptance"] == self.catalog["device_acceptance"] == "UNVERIFIED",
             "catalog acceptance boundary")
        need(sha(catalog_files[PACK + "lr092-catalog-v2/delta.lock.json"]) ==
             self.catalog["delta_lock_sha256"], "wrong delta lock link")
        self.files = dict(i.files)
        self.origins = {p: i.pk[name]["commit"] for p, name in i.origins.items() if name in i.pk}
        lock = json_bytes(self.files[PACK + "lr084-quality-gates/assets.lock.json"])
        self.legacy = {}
        for pkg in lock["packages"]:
            for path in pkg["files"]:
                self.origins[path] = pkg["head"]
                self.legacy[path] = pkg["pr"]
        self.mat = {}
        if self.opt_in:
            pin = self.pins["mat"]
            if self.mat_from is not None:
                self.mat = read_flat_release(self.mat_from, pin, MAT)
            else:
                spec = {item["source_path"]: [item[k] for k in ("mode", "git_blob", "bytes", "sha256")]
                        for item in pin["files"].values()}
                self.mat = i.core.read_git(self.git, spec)
                for item in pin["files"].values():
                    verify_bytes(self.mat[item["source_path"]], item)
            need(not (self.mat.keys() & self.files.keys()), "overlapping derivation source paths")
            self.files.update(self.mat)
            self.origins.update(dict.fromkeys(self.mat, pin["commit"]))

    def doc(self, path):
        return json_bytes(self.files[path])

    def foreign_roots(self):
        return [p for p in (HERE, self.base_dir, self.catalog_dir, self.bundle, self.git, self.mat_from)
                if p is not None]

    def test_mat_compatibility(self):
        """Assert an exact rebind, not a visual or physics upgrade claim."""
        contract = self.doc(MAT + "mat-contract-v3.json")
        peer = self.doc(MAT + "independent-entry-mat-result.json")
        d = self.catalog["buildings"]["du_hujra"]
        rule = self.doc(d["selected_recipe"]["path"])["compounds"]["du_hujra"]
        prior = self.doc(d["overhead"]["path"])["compounds"]["du_hujra"]
        th = self.doc(d["threshold_contract"]["path"])["compound_assets"]["du_hujra"]
        frozen = self.doc(KIT + "houses-index-v1/index.json")
        overlay = MAT + contract["near"]["file"]
        need(overlay == MAT + "du_hujra_mat_near_indexed.glb"
             and self.pins["mat"]["parent"] == contract["v2_commit"] == peer["v2_commit"] == d["near"]["commit"]
             and contract["stock_commit"] == d["far"]["commit"] == d["proxy_contract"]["commit"]
             and contract["threshold_commit"] == d["ramp"]["commit"] == d["threshold_contract"]["commit"]
             and contract["schema"] == "orom.lr093.du-mat-v3" and contract["compound"] == "du_hujra"
             and contract["stock_git_blobs"] == frozen["git_blobs"]
             and contract["first_triangles"] == [982, 994, 1006]
             and contract["mat_translation_in_compound_m"] == [0, 0, -0.26], "wrong optional art lineage")
        for origin, mapping in ((KIT + "houses-entry-index-v2/", contract["v2_source_sha256"]),
                                (KIT + "houses-threshold-v1/", contract["threshold_sha256"])):
            for name, digest in mapping.items():
                need(sha(self.files[origin + name]) == digest, "mat dependency hash")
        raw = self.mat[overlay]
        need(contract["near"]["sha256"] == peer["frozen_variant_sha256"] == sha(raw)
             and contract["evidence_sha256"] == sha(self.mat[MAT + "mat-evidence-v3.json"])
             and contract["original_far"] == th["matching_unchanged_far"]
             and contract["threshold_ramps"] == rule["threshold_ramps"]
             and contract["original_far"]["sha256"] == d["far"]["sha256"]
             and contract["threshold_ramps"]["sha256"] == d["ramp"]["sha256"]
             and contract["use_entries_from"] == rule["use_entries_from"]
             and d["ramp_hulls"] == peer["shared_threshold_hulls"] == 2
             and d["base_box_count"] == peer["stock_proxies_kept"] == 46
             and d["new_overhead_boxes"] == peer["unchanged_overhead_slots"] == 32
             and contract["overhead"] == prior | {"indexed_source_sha256": sha(raw)}, "wrong combined mat binding")
        # Reuse pinned accessor decoder with a separate byte snapshot, never overwrite catalog records.
        import copy
        probe = copy.copy(self.intake)
        probe.files = self.files
        a, old, old_rows, old_length = probe.expanded(d["near"]["path"], True, raw=True)
        b, new, new_rows, new_length = probe.expanded(overlay, True, raw=True)
        need(a == b and [old_rows, old_length] == [new_rows, new_length]
             and len(old) == len(new) == 4 and old[1:] == new[1:]
             and len(old[0]) == len(new[0]), "mat mesh descriptors, gates or leaves changed")
        expected_corners = set()
        for first in contract["first_triangles"]:
            expected_corners.update(range(3 * first, 3 * (first + 12)))
        changed = set()
        for off in range(0, len(old[0]), 28):
            left, right = old[0][off:off+28], new[0][off:off+28]
            if left != right:
                need(left[:8] == right[:8] and left[12:] == right[12:]
                     and abs(struct.unpack_from("<f", right, 8)[0] -
                             struct.unpack_from("<f", left, 8)[0] + 0.26) < 2e-7,
                     "mat change outside reviewed translation")
                changed.add(off // 28)
        need(changed == expected_corners and len(changed) == peer["only_changed_ordered_corners"] == 108,
             "incomplete or broad art substitution")
        for box in prior["additive_local_aabbs"]:
            first = box["first_triangle"]
            need(old[0][84*first:84*(first+12)] == new[0][84*first:84*(first+12)], "mat hit overhead packet")
        return overlay


def pointer(document, key):
    if not key:
        return document
    need(key.startswith("/"), "invalid recipe pointer")
    for entry in key.split("/")[1:]:
        document = document[entry.replace("~1", "/").replace("~0", "~")]
    return document


class Selection:
    def __init__(self, source):
        self.source = source
        self.payload = {}
        self.descriptors = {}
        c = source.catalog
        selected = self.buildings()
        foundation = self.foundation()
        self.receipt = {
            "schema": "orom.j2.source-materialization/1", "repository": "Khayom1/orom-game",
            "owner_request": OWNER_PIN, "catalog_commit": CATALOG_COMMIT,
            "compiled_catalog_sha256": CATALOG_SHA, "upstream_lock_sha256": LOCK_SHA,
            "source_acceptance": "EXACT_STATIC_SOURCE_ONLY",
            "native_acceptance": "UNVERIFIED", "device_acceptance": "UNVERIFIED",
            "game_integration": "HOLD", "placement_authorized": False,
            "release_authorized": False, "apk_authorized": False,
            "remaining_acceptance_holds": c["remaining_acceptance_holds"],
            "legacy_restrictions": c["lineage_lr084"]["restrictions"],
            "verified_catalog_source_files": c["verified_files"],
            "verified_catalog_source_bytes": c["verified_bytes"],
            "verified_optional_input_files": len(source.mat),
            "optional_du_mat": {
                "selected": source.opt_in, "commit": MAT_COMMIT if source.opt_in else None,
                "rule": "One local Du-only visual variant; rest of v2 unchanged. Explicit opt-in never becomes default.",
                "default_caveat": "Two modeled capsule-to-mat visual contacts on the detached room route, not native blockage.",
                "scope": "Static above-floor visual witness only; no test of site, support, camera, movement or runtime.",
            },
            "buildings": selected, "foundation": foundation, "payload_files": self.descriptors,
            "payload_file_count": len(self.payload), "payload_bytes": sum(map(len, self.payload.values())),
            "digest_of_payload_inventory": sha(jbytes(self.descriptors)),
            "scope": FOOTPRINT_HOLD,
        }
        self.receipt_bytes = jbytes(self.receipt)
        self.records = self.payload | {RECEIPT: self.receipt_bytes}

    def add(self, source, *, at=None):
        relative(source)
        p = PurePosixPath(source)
        need(source.startswith((PACK, ASSET)) and p.suffix in (".glb", ".json", ".png", ".md", ".txt"),
             "non-data import refused")
        raw = self.source.files[source]
        path = "payload/" + source
        self.payload[path] = raw
        self.descriptors[path] = {
            "source_path": source, "source_commit": self.source.origins[source],
            "sha256": sha(raw), "git_blob": git_blob(raw), "bytes": len(raw),
        }
        if at is not None:
            need(p.suffix == ".json", "pointer on non-JSON")
            pointer(json_bytes(raw), at)
        if p.suffix == ".glb":
            need(struct.unpack_from("<4sII", raw) == (b"glTF", 2, len(raw)), "mesh header")
            count, tag = struct.unpack_from("<I4s", raw, 12)
            need(tag == b"JSON", "mesh header JSON")
            doc = json_bytes(raw[20:20+count])
            need(not any("uri" in blob for group in ("buffers", "images") for blob in doc.get(group, [])),
                 "non-local mesh content")
        return {"file": path} if at is None else {"file": path, "json_pointer": at}

    def ref(self, spec, *, at=None):
        p = spec["path"]
        b = self.source.files[p]
        need(spec["sha256"] == sha(b) and spec["bytes"] == len(b)
             and spec["commit"] == self.source.origins[p], "unbound source choice")
        return self.add(p, at=at)

    def buildings(self):
        c = self.source.catalog
        houses = self.source.opt_in
        alt = self.source.test_mat_compatibility() if houses else None
        rows = {}
        for name, b in c["buildings"].items():
            need(b["source_hold"] is None and b["placement_authorized"] is False
                 and b["native"] == "UNVERIFIED", "building has unresolved source pairing")
            proxy_pointer = b.get("json_pointer", "")
            roles = {
                "near": self.ref(b["near"]) if not (alt and name == "du_hujra") else self.add(alt),
                "far": self.ref(b["far"]),
                "fixed_proxy_contract": self.ref(b["proxy_contract"], at=proxy_pointer),
                "provenance": self.ref(b["provenance"]),
            }
            policy = {
                "active_visual_tiers": 1,
                "near_required_for": ["approach", "interaction", "occupancy", "visibility", "uncertainty"],
                "defer_when_required_near_unavailable": True,
                "never_instantiate_shared_shapes_on_lod_switch": True,
                "native_or_placement_approval": False,
                "catalog_constraints": b["constraints"],
            }
            if name in COMPOUNDS:
                new = (alt is not None and name == "du_hujra")
                roles |= {
                    "persistent_ramp_mesh": self.ref(b["ramp"]),
                    "threshold_hulls_and_directions": self.ref(b["threshold_contract"], at=b["threshold_pointer"]),
                    "matched_selector": (self.add(MAT + "mat-contract-v3.json", at="") if new else
                                         self.ref(b["selected_recipe"], at=b["recipe_pointer"])),
                    "overhead_contract": (self.add(MAT + "mat-contract-v3.json", at="/overhead") if new else
                                          self.ref(b["overhead"], at=b["overhead_pointer"])),
                    "source_rights": self.add(KIT + "houses-threshold-v1/LICENSE.txt"),
                    "original_rights": self.add(KIT + "houses/LICENSE.txt"),
                }
                if new:
                    roles["local_visual_evidence"] = self.add(MAT + "mat-evidence-v3.json")
                policy |= {
                    "mode": "DU_MAT_OPT_IN_LOCAL_ONLY" if new else "V2_MATCHED_EXACT",
                    "original_fixed_boxes": b["base_box_count"], "overhead_boxes_append_once": b["new_overhead_boxes"],
                    "persistent_ramp_visuals": 1, "persistent_ramp_hulls": b["ramp_hulls"],
                    "selected_far_unindexed_stock": True,
                    "direction_override": b["inward_directions_overriding_stock"],
                    "mat_translation_already_baked_do_not_reapply": bool(new),
                }
            elif name in {"general", "grocery"}:
                roles |= {"moving_leaf_mesh": self.ref(b["leaf"]),
                          "overhead_contract": self.ref(b["overhead"], at="/shape"),
                          "hinge_evidence": self.ref(b["hinge_evidence"]),
                          "overhead_evidence": self.ref(b["overhead_evidence"])}
                policy |= {"mode": "PINNED_LEAF_AND_OVERHEAD_SET",
                           "base_fixed_boxes": b["base_box_count"], "overhead_hulls_append_once": 1,
                           "moving_leaf_boxes": b["leaf_boxes"], "hinge_m": b["hinge_m"], "yaw_deg_y": b["yaw_deg_y"]}
            elif name == "visitor-office":
                roles |= {"lod_policy": self.ref(b["proxy_contract"], at=b["lod_contract_pointer"]),
                          "overhead_evidence": self.ref(b["overhead_evidence"])}
                policy |= {"mode": "REPLACE_FIXED_SET_NOT_ADD", "fixed_boxes": b["base_box_count"]}
            elif name == "school":
                roles |= {"lod_policy": self.ref(b["proxy_contract"], at=b["lod_contract_pointer"]),
                          "route_evidence": self.ref(b["route_evidence"]), "route_peer": self.ref(b["route_peer"])}
                policy |= {"mode": "REPLACE_FIXED_SET_NOT_ADD", "fixed_boxes": b["base_box_count"],
                           "verified_site_join": False, "doors_parked": True}
            else:
                policy |= {"mode": "SOURCE_STATIC_CLINIC", "rigid_ramp_and_walkable_planes_from_contract": True,
                           "fixed_boxes": b["base_box_count"], "doors_parked": True}
            rows[name] = {"roles": roles, "policy": policy}
        return rows

    def foundation(self):
        # A conservative, explicit source profile, not a choice of in-game locations or seasons.
        staged, excluded_meshes, used = {}, {}, set()
        expected_assets = {p for p in self.source.legacy if p.startswith(ASSET)}
        held = {ASSET + "apricot", ASSET + "lr061/orchard/bank_willow"}
        allowed = {49, 64, 79, 82}
        alternatives = {69: "MATERIAL_COMPARISON", 80: "SEASON_PHASE_NEEDS_EXPLICIT_POLICY", 93: "FAR_ALTERNATE"}
        for path, pr in sorted(self.source.legacy.items()):
            if not (path.startswith(ASSET) and path.endswith("_near.glb")):
                continue
            stem = path[:-len("_near.glb")]
            far = stem + "_far.glb"
            need(self.source.legacy[far] == pr, "legacy cross-family pair")
            if pr in allowed and stem not in held:
                staged[stem.removeprefix(ASSET)] = {"near": self.add(path), "far": self.add(far),
                    "recipe": "ORIGINAL_PAIR_DEFER_SITING"}
            else:
                reason = "SITING_HOLD_DEFERRED" if stem in held else alternatives[pr]
                excluded_meshes[path] = excluded_meshes[far] = reason
            used.update([path, far])
        more_far = {path for path in expected_assets if path.endswith(".glb")} - used
        need(len(staged) == 69 and len(more_far) == 3 and all(self.source.legacy[p] == 93 for p in more_far),
             "legacy choice omitted or added a pair")
        excluded_meshes.update(dict.fromkeys(sorted(more_far), "FAR_ALTERNATE"))
        folder = ASSET + "lr074/"
        inventory_file = folder + "inventory.json"
        materials = {}
        for m in self.source.doc(inventory_file)["materials"]:
            need(set(m["maps"]) == {"albedo", "normal", "roughness"} and m["id"] not in materials,
                 "incomplete base material triplet")
            maps = {}
            for role, info in m["maps"].items():
                path = folder + info["file"]
                raw = self.source.files[path]
                need(self.source.legacy[path] == 76 and len(raw) == info["bytes"] and sha(raw) == info["sha256"],
                     "material role is not a pinned base map")
                maps[role] = self.add(path)
            materials[m["id"]] = maps
        need(len(materials) == 8, "missing base material set")
        base_inventory = self.add(inventory_file)
        provenance = [self.add(path) for path, pr in sorted(self.source.legacy.items())
                      if pr in (49, 64, 76, 79, 82) and path.startswith((ASSET, PACK))
                      and path.endswith(("/README.md", "/PROVENANCE.md"))]
        deferred = {}
        for p in sorted(expected_assets):
            dst = "payload/" + p
            if dst not in self.payload:
                deferred[p] = excluded_meshes.get(p) or ("LONG_REPEAT_TRIPLET_ALTERNATE" if self.source.legacy[p] == 92
                                                       else "REFERENCE_METADATA_NOT_SELECTED")
        return {
            "profile": "ORIGINAL_CONSERVATIVE_SOURCE_PROFILE_NOT_RUNTIME",
            "pair_count": len(staged), "near_far_pairs": staged, "base_material_triplets": materials,
            "base_material_inventory": base_inventory, "source_provenance": provenance,
            "verified_legacy_total_inputs": len(self.source.legacy), "deferred_assets_by_source_path": deferred,
            "evidence": [self.add(PACK + path) for path in (
                "lr084-quality-gates/assets.lock.json", "lr084-quality-gates/expected.json",
                "lr080/placement/placement_inputs.json", "lr080/placement/placement_report.json")],
            "rule": "Both mesh files form a source pair; never instantiate both tiers. Omitted alternates are verified, not lost.",
            "color_space": {"albedo": "sRGB", "normal": "linear", "roughness": "linear"},
        }


def same_tree(root, planned):
    need(root.is_dir() and not root.is_symlink() and stat.S_IMODE(root.stat().st_mode) == 0o700,
         "not a private sealed handoff tree")
    files, dirs = inventory(root, strict=True)
    need(files == planned.keys() and dirs == parents_of(files), "handoff missing or extra entry")
    for path, raw in planned.items():
        f = root / path
        s = regular(f, 0o600)
        need(s.st_size == len(raw) and f.read_bytes() == raw, "handoff byte mismatch: " + path)


def refuse_live_workspace(root, foreign):
    need(root != Path("/") and root != Path.home() and stat.S_IMODE(root.stat().st_mode) == 0o700
         and root.stat().st_uid == os.geteuid(), "use an owned 0700 disposable scratch root")
    for protected in foreign:
        need(not (protected == root or protected.is_relative_to(root) or root.is_relative_to(protected)),
             "destination overlaps a trusted source")
    for directory in (root, *root.parents):
        for marker in (".git", "project.godot", ".godot", ".github"):
            need(not os.path.lexists(directory / marker), "destination inside project or worktree: " + str(directory / marker))
        need(not all(os.path.lexists(directory / path) for path in ("HEAD", "objects", "refs")),
             "destination inside bare Git store")


def rename_once(a, b):
    """One atomic Linux rename, refusing any destination (even empty). No copy fallback."""
    libc = ctypes.CDLL(None, use_errno=True)
    fn = getattr(libc, "renameat2", None)
    need(fn is not None and sys.platform.startswith("linux"), "atomic no-replace rename unavailable")
    fn.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    fn.restype = ctypes.c_int
    result = fn(-100, os.fsencode(a), -100, os.fsencode(b), 1)
    if result:
        code = ctypes.get_errno()
        if code in (errno.ENOSYS, errno.EINVAL, errno.ENOTSUP):
            raise Refused("filesystem lacks atomic no-replace rename")
        raise OSError(code, os.strerror(code), b)


def names(root):
    return {p.name for p in root.iterdir()}


def write_private(path, raw):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, "wb", closefd=False) as f:
            f.write(raw)
        os.fchmod(fd, 0o600)
        os.fsync(fd)
    finally:
        os.close(fd)


def operate(command, work, plan):
    root = real_dir(work)
    refuse_live_workspace(root, plan.source.foreign_roots())
    fd = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    final = root / BUNDLE_NAME
    try:
        lock = fcntl.LOCK_SH if command in {"dry-run", "verify"} else fcntl.LOCK_EX
        fcntl.flock(fd, lock | fcntl.LOCK_NB)
        if command in {"dry-run", "stage"}:
            need(not names(root), "scratch root must be empty")
        else:
            need(names(root) == {BUNDLE_NAME}, "unexpected scratch root layout")
        if command == "dry-run":
            return plan.receipt_bytes
        if command == "verify":
            same_tree(final, plan.records)
            return plan.receipt_bytes
        if command == "stage":
            staged = Path(tempfile.mkdtemp(dir=root, prefix=".orom-stage-"))
            try:
                for name, raw in plan.records.items():
                    f = staged / relative(name)
                    f.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
                    # Intermediate mkdir modes are affected by the inherited umask; use exact modes below.
                    write_private(f, raw)
                for p in staged.rglob("*"):
                    if p.is_dir():
                        p.chmod(0o700)
                same_tree(staged, plan.records)
                need(names(root) == {staged.name}, "scratch root changed before commit")
                rename_once(staged, final)
                os.fsync(fd)
                return plan.receipt_bytes
            finally:
                # Only the temporary tree created by this call, never the destination.
                if staged.is_dir() and not staged.is_symlink():
                    shutil.rmtree(staged)
        need(command == "rollback", "unknown handoff action")
        same_tree(final, plan.records)   # No deletion if an operator or other tool touched any byte or path.
        retired = root / (".orom-retired-" + uuid.uuid4().hex)
        rename_once(final, retired)
        for file in plan.records:
            (retired / file).unlink()
        for relative_dir in sorted(parents_of(plan.records), key=lambda s: (-s.count("/"), s)):
            (retired / relative_dir).rmdir()
        retired.rmdir()
        os.fsync(fd)
        need(not names(root), "scratch root was not restored empty")
        return jbytes({
            "catalog_commit": CATALOG_COMMIT, "exact_receipt_sha256": sha(plan.receipt_bytes),
            "optional_du_mat": plan.source.opt_in, "result": "BYTE_EXACT_HANDOFF_REMOVED",
            "restored_pre_stage_tree": [], "scope": FOOTPRINT_HOLD,
        })
    finally:
        os.close(fd)


def cli(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("action", choices=["dry-run", "stage", "verify", "rollback"])
    p.add_argument("--scratch", type=Path, required=True, help="owned empty mode-0700 scratch root for stage")
    p.add_argument("--catalog", type=Path, required=True, help="seven exact files at published catalog-v2 commit")
    p.add_argument("--base", type=Path, required=True, help="eight exact files at published catalog-v1 commit")
    src = p.add_mutually_exclusive_group(required=True)
    src.add_argument("--bundle", type=Path, help="stationary exact 497-input catalog union; no optional overlay here")
    src.add_argument("--git", type=Path, help="trusted local Git store preloaded with exact blobs")
    p.add_argument("--opt-in-du-mat", action="store_true", help="select exact optional Du mat art, never save preference")
    p.add_argument("--mat-source", type=Path, help="separate exact nine-file d67bc393 subtree (requires opt-in)")
    args = p.parse_args(argv)
    try:
        source = Sources(args)
        plan = Selection(source)
        sys.stdout.buffer.write(operate(args.action, args.scratch, plan))
        return 0
    except (ValueError, OSError, RuntimeError, TypeError, KeyError, IndexError, struct.error,
            subprocess.SubprocessError) as e:
        print("HANDOFF_REFUSED:", e, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(cli())
