#!/usr/bin/env python3
"""Compile the exact, additive J2 source intake. No placement or release path."""
import argparse
import copy
import hashlib
import json
from pathlib import Path
import runpy
import stat
import struct
import subprocess
import sys
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
BASE_DIR = HERE.parent / "lr092-catalog-v1"
BASE_COMMIT = "bb500a5ffd037e75d6883c19f6e38558999f7bb0"
BASE_CATALOG_SHA = "13d00a8f295d1597dfc930ab3d2d90c7c688d3ed30da39a440efd552b2ba04f7"
DELTA_SHA = "a9af3a28a314b64b8ca6de491f477ac147e5a1bcbe21fdee043ce46483bde30e"
PACK = "docs/evidence/lr053-rural-assets/asset-pack/"
KIT = PACK + "lr087/"
HOUSES = {"gil_i_safed": (26, 12), "havlii_bogh": (42, 36), "du_hujra": (46, 32)}
SCHOOL = "school-route-v1/"
INDEX = "houses-index-v1/"
PINS = {
    "school_route": ("8c710e18bc76e46c8f5ec870778329f44d858be9", "school", 6),
    "stock_index": ("5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab", "houses", 16),
    "threshold": ("f737c298592d4a77d4ff2b44c18de1a3699f26aa", "houses", 13),
    "entry_index": ("e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea", "stock_index", 9),
}


def need(ok, why):
    if not ok:
        raise ValueError(why)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def fixed_file(path, expected):
    mode = path.lstat().st_mode
    need(stat.S_ISREG(mode) and not mode & 0o111, "unsafe metadata file: " + path.name)
    data = path.read_bytes()
    need(sha(data) == expected, "wrong immutable bytes: " + path.name)
    return data


def baseline(folder):
    """Only load our byte-verified v1 checker, never any executable in the source packs."""
    lock = json.loads(fixed_file(HERE / "delta.lock.json", DELTA_SHA))
    base = lock["base_catalog"]
    need(lock["schema"] == "orom.j2.release-delta-lock.v2"
         and lock["repository"] == "Khayom1/orom-game"
         and base["commit"] == BASE_COMMIT and len(base["files"]) == 8,
         "unrecognized delta identity")
    need(folder.is_dir() and not folder.is_symlink(), "unsafe v1 directory")
    for name, (mode, oid, size, checksum) in base["files"].items():
        need(name == PACK + "lr092-catalog-v1/" + Path(name).name and mode == "100644",
             "unsafe v1 source path")
        data = fixed_file(folder / Path(name).name, checksum)
        need(size == len(data) and oid == hashlib.sha1(
            b"blob " + str(size).encode() + b"\0" + data).hexdigest(), "v1 blob mismatch")
    core = SimpleNamespace(**runpy.run_path(str(folder / "check_catalog.py")))
    original = core.source_lock()
    pk = original["packages"]
    need(base["parent"] == core.BASE and set(lock["packages"]) == set(PINS), "wrong base or additions")
    for key, (commit, parent, count) in PINS.items():
        package = lock["packages"][key]
        need(package["commit"] == commit and len(package["files"]) == count
             and package["parent"] == (pk | lock["packages"])[parent]["commit"],
             "unrecognized correction lineage: " + key)
    return core, original, lock


class Intake:
    def __init__(self, folder, *, git=None, bundle=None):
        self.core, base, self.lock = baseline(folder)
        pk = base["packages"] | self.lock["packages"]
        self.pk = pk
        self.files, self.origins, previous = self.core.collect(
            base | {"packages": pk}, git=git, bundle=bundle)
        inherited = {k: v for k, v in self.files.items() if self.origins[k] not in PINS}
        old = self.core.build(base, inherited, self.origins, previous)
        self.core.compare(old, self.core.parse((folder / "catalog.json").read_bytes()))
        need(sha(self.core.encode(old)) == BASE_CATALOG_SHA
             and set(old["blocking_source_holds"]) == set(HOUSES), "different v1 baseline")
        self.old = old
        self.profiles = self.lock["historical_profiles"]
        self.check_profiles()

    def ref(self, name):
        path = KIT + name
        data = self.files[path]
        return {"path": path, "commit": self.pk[self.origins[path]]["commit"],
                "sha256": sha(data), "bytes": len(data)}

    def document(self, name):
        return self.core.parse(self.files[KIT + name])

    def mesh(self, name):
        item = self.ref(name)
        return item | self.core.decode_mesh(self.files[item["path"]])

    def check_profiles(self):
        # Each alias certifies one exact historical file in the stated tree. No runtime mix.
        expected = {"general_grocery": "1cefb799ad4b6519b02ead0aded31d546c5cdf31",
                    "visitor_office": self.pk["visit"]["commit"],
                    "school": self.pk["school"]["commit"]}
        need(set(self.profiles) == set(expected), "unknown historical motion group")
        for key, commit in expected.items():
            group = self.profiles[key]
            need(group["commit"] == commit and self.core.is_oid(group["tree"])
                 and set(group["files"]) == {"game/player.gd", "project.godot"},
                 "missing historical group")
            for filename, ref in group["files"].items():
                path = ref["verified_bytes_at"]
                need(self.origins[path] == "historical-motion-input" and path.endswith("/" + filename)
                     and self.core.git_oid(self.files[path]) == ref["git_blob"],
                     "wrong historical profile member")
        a, b, c = (self.motion(k) for k in ("general_grocery", "visitor_office", "school"))
        need(a["game/player.gd"] != b["game/player.gd"] and b == c
             and a["project.godot"] == b["project.godot"], "historical pair mismatch")
        for name, group in (("general", "general_grocery"), ("grocery", "general_grocery"),
                            ("visitor-office", "visitor_office")):
            need(self.old["buildings"][name]["historical_motion_commit"] ==
                 self.profiles[group]["commit"], "v1 historical profile superseded")

    def motion(self, key):
        return {name: item["git_blob"] for name, item in self.profiles[key]["files"].items()}

    def school(self, item):
        previous = self.document("school/school.json")
        new = self.document(SCHOOL + "school-proxies-v2.json")
        route = self.document(SCHOOL + "route-evidence.json")
        peer = self.document(SCHOOL + "independent-school-result.json")
        policy = new["replacement_contract"]
        contract = self.ref(SCHOOL + "school-proxies-v2.json")
        origin = self.pk["school"]["commit"]
        need(route["source_commit"] == peer["source_commit"] == policy["source_commit"] == origin
             and peer["contract_sha256"] == route["replacement_sha256"] == contract["sha256"],
             "school stock or replacement mismatch")
        inputs = {name: self.core.git_oid(self.files[KIT + "school/" + name])
                  for name in ("school.json", "school_near.glb", "school_far.glb")}
        need(route["source_git_blobs"] == inputs | self.motion("school"), "school source inputs")
        adjusted = copy.deepcopy(previous)
        desks = {"east_desks_inner", "east_desks_outer", "west_desks_inner", "west_desks_outer"}
        changed = set()
        for box in adjusted["proxies"]:
            if box["name"] in desks:
                changed.add(box["name"])
                box["center_m"][2] = 0.24375
                box["size_m"][2] = 4.0627
        adjusted["replacement_contract"] = policy
        self.core.compare(adjusted, new)
        self.core.check_boxes(new["proxies"], 23, kind="school")
        need(changed == set(peer["desk_correction"]) == desks
             and all(v == {"old_deficit_mm": 2.5, "source_triangles": 276}
                     for v in peer["desk_correction"].values()), "school desk corrections")
        checked = peer["continuous_projected_triangle_and_proxy_routes"]
        trace = route["swept_center_route_xz_m"]
        need(len(trace) == 14 and trace[0] == trace[-1] == [0, 4.03]
             and peer["route_segments"] == 13 and peer["forecourt_verified"] is False
             and peer["proxy_beyond_visual_deck_m"] == 0.02
             and checked["near"]["walk_turn_return_margin_m"] >= 0.32
             and checked["proxy"]["walk_turn_return_margin_m"] == 0.3
             and all(checked[k]["actual_portal_rays_clear"] == 9 for k in ("near", "far"))
             and all(peer["vertical_jump_witnesses"][z]["first_proxy_tick"] == 9
                     for z in ("2.55", "2.73")) and len(peer["negative_controls"]) == 9,
             "school swept-route proof incomplete")
        item.update({
            "superseded_reference_only": item["proxy_contract"], "proxy_contract": contract,
            "lod_contract_pointer": "/replacement_contract/far_policy",
            "route_evidence": self.ref(SCHOOL + "route-evidence.json"),
            "route_peer": self.ref(SCHOOL + "independent-school-result.json"),
            "historical_motion_commit": origin, "forecourt_verified": False,
            "static_source_route": {"segments": 13, "start_z_m": 4.03,
                                    "unverified_site_join_z_m": 4.35,
                                    "near_margin_m": 0.32, "proxy_margin_m": 0.30},
        })
        item["constraints"].extend([
            "Use 23 proxies once, not both contracts. Only four desk-bank Z bounds change.",
            "The separate source sweep starts at +4.03 m. The final 20 mm of forecourt lack visual support proof.",
            "Keep parked leaves. Near on occupancy, approach, view or uncertainty; otherwise defer if required near is missing.",
        ])

    def expanded(self, path, indexed, *, raw=False):
        """Rebuild the three-attribute, ordered per-primitive digests in the peer receipt."""
        data = self.files[path]
        n = struct.unpack_from("<I", data, 12)[0]
        doc = self.core.parse(data[20:20+n])
        binary = data[28+n:]
        views, accessors = doc.pop("bufferViews"), doc.pop("accessors")
        need(doc.pop("buffers") == [{"byteLength": len(binary)}], "nonlocal GLB")
        streams, count = [], 0

        def decode(ref, kind, component, width):
            accessor = accessors[ref]
            view = views[accessor["bufferView"]]
            need(accessor["type"] == kind and accessor["componentType"] == component
                 and accessor.get("normalized", False) is (kind == "VEC4")
                 and accessor.get("byteOffset", 0) == 0 and "sparse" not in accessor
                 and view.get("byteStride", width) == width and view["buffer"] == 0
                 and view["byteLength"] == width * accessor["count"], "index format")
            start = view["byteOffset"]
            need(start % 4 == 0 and start + view["byteLength"] <= len(binary), "index view")
            return [binary[i:i+width] for i in range(start, start + view["byteLength"], width)]

        for mesh in doc["meshes"]:
            for p in mesh["primitives"]:
                refs = p.pop("attributes")
                need(set(refs) == {"POSITION", "NORMAL", "COLOR_0"}
                     and ("indices" in p) == indexed, "index semantics")
                pos = decode(refs["POSITION"], "VEC3", 5126, 12)
                norm = decode(refs["NORMAL"], "VEC3", 5126, 12)
                color = decode(refs["COLOR_0"], "VEC4", 5121, 4)
                need(len(pos) == len(norm) == len(color), "attribute counts")
                count += len(pos)
                rows = [b"".join(row) for row in zip(pos, norm, color)]
                if indexed:
                    ids = [int.from_bytes(x, "little") for x in decode(
                        p.pop("indices"), "SCALAR", 5123, 2)]
                    need(len(set(rows)) == len(rows) and set(ids) == set(range(len(rows)))
                         and len(rows) <= 65535, "index coverage")
                    rows = [rows[i] for i in ids]
                packet = b"".join(rows)
                streams.append(packet if raw else sha(packet))
        return doc, streams, count, len(binary)

    def stock_index(self, records):
        index = self.document(INDEX + "index.json")
        proof = self.document(INDEX + "review.json")
        overhead = self.document(INDEX + "overhead.json")
        peer = self.document(INDEX + "independent-house-overhead-result.json")
        original = self.pk["houses"]["commit"]
        shape = self.ref(INDEX + "overhead.json")
        motion = self.profiles["general_grocery"]["commit"]
        need(index["commit"] == proof["stock_commit"] == overhead["source"] == peer["stock_commit"] == original
             and index["overhead_contract_sha256"] == peer["contract_sha256"] == shape["sha256"]
             and peer["motion_commit"] == overhead["motion"]["git_commit"] == motion
             and overhead["motion"]["blob_ids"] == self.motion("general_grocery")
             and set(index["compounds"]) == set(overhead["compounds"]) == set(peer["compounds"]) == set(HOUSES)
             and len(proof["negative_controls"]) == 10 and len(peer["negative_controls"]) == 4,
             "historical stock indexing proof")
        for name, oid in index["git_blobs"].items():
            need(self.core.git_oid(self.files[KIT + "houses/" + name]) == oid, "stock source mismatch")
        compared = {}
        for name, (old, added) in HOUSES.items():
            receipt = peer["compounds"][name]
            boxes = overhead["compounds"][name]
            self.core.check_boxes(boxes["additive_local_aabbs"], added)
            need(old == receipt["stock_proxy_count"] == boxes["old_boxes_unchanged"]
                 and added == receipt["source_closed_solids"]
                 and receipt["near_far_common_porch_triangle_count"] == 12
                 and receipt["minimum_added_height_m"] == 2.13, "wrong stock overhead or proxy count")
            entry = {"additional_solid_count": added, "base_box_count": old,
                     "overhead_pointer": "/compounds/" + name}
            for tier in ("near", "far"):
                source = records[name][tier]
                claim = index["compounds"][name][tier]
                file = name + "_" + tier + "_indexed.glb"
                item = self.mesh(INDEX + file)
                row = proof["files"][file]
                need(file == claim["file"] and item["sha256"] == claim["sha256"] == row["indexed_sha256"]
                     and row["source_sha256"] == source["sha256"]
                     and all(source[k] == item[k] for k in ("bounds_m", "triangles", "primitives", "materials")),
                     "wrong indexed mesh pair")
                a, streams, before, raw = self.expanded(source["path"], False)
                b, replay, after, packed = self.expanded(item["path"], True)
                self.core.compare(a, b)
                need(streams == replay == row["per_primitive_expanded_sha256"]
                     and [before, after, raw, packed] == [row[k] for k in (
                         "vertices_before", "vertices_after", "bin_before", "bin_after")],
                     "indexed attributes, order or accounting differ")
                entry[tier] = item
            compared[name] = entry
        total = proof["totals"]["all"]
        need([total[k] for k in ("triangles", "primitives", "vertices_before", "vertices_after",
              "glb_before", "glb_after", "bin_before", "bin_after")] ==
             [6768, 14, 20304, 14452, 579624, 458796, 568512, 445264], "stock storage mismatch")
        return {
            "state": "STOCK_ONLY_REFERENCE_HOLD", "selected": False,
            "rule": "Never bind stock-index meshes or stock triangle IDs to a cropped near or a ramp.",
            "compounds": compared, "index": self.ref(INDEX + "index.json"),
            "overhead": shape, "historical_motion_commit": motion,
            "geometry_peer": self.ref(INDEX + "review.json"),
            "overhead_peer": self.ref(INDEX + "independent-house-overhead-result.json"),
            "storage_only_not_runtime_cost": total,
        }

    def threshold(self, records):
        d = "houses-threshold-v1/"
        contract = self.ref(d + "threshold-contract.json")
        rule = self.document(d + "threshold-contract.json")
        proof = self.document(d + "threshold-evidence.json")
        peer = self.document(d + "independent-evidence.json")
        homes = self.document("houses/inventory.json")["compounds"]
        origin = self.pk["houses"]["commit"]
        need(rule["stock_commit"] == proof["stock_source"] == peer["source_commit"] == origin
             and contract["sha256"] == proof["threshold_contract_sha256"] == peer["reviewed_contract_sha256"]
             and rule["stock_inputs_git_blobs"] == peer["reviewed_source_git_blobs"]
             and set(rule["compound_assets"]) == set(peer["compounds"]) == set(HOUSES)
             and len(peer["negative_controls"]) == 14, "missing threshold lineage")
        for name, oid in rule["stock_inputs_git_blobs"].items():
            need(self.core.git_oid(self.files[KIT + "houses/" + name]) == oid, "wrong threshold base")
        surface = rule["surfacing"]
        need([surface[k] for k in ("rise_m", "run_m", "central_top_width_m",
                                   "ramp_width_with_side_flares_m")] == [0.07, 0.84, 0.84, 2.52],
             "wrong threshold geometry")
        checked = cropped = 0
        for name in HOUSES:
            item = records[name]
            a = rule["compound_assets"][name]
            near = self.mesh(d + a["corrected_near"]["file"])
            far = item["far"]
            ramp = self.mesh(d + a["optional_static_ramps"]["file"])
            detail = proof["results"][name]
            independent = peer["compounds"][name]
            gate = homes[name]["entrances"][0]
            doors = homes[name]["entrances"][1:]
            need(near["sha256"] == a["corrected_near"]["sha256"] != item["near"]["sha256"]
                 and near["triangles"] == detail["corrected_near_triangles"]
                 and far["sha256"] == a["matching_unchanged_far"]["sha256"]
                 and self.core.git_oid(self.files[far["path"]]) == a["matching_unchanged_far"]["immutable_git_blob"]
                 and ramp["sha256"] == a["optional_static_ramps"]["sha256"]
                 and ramp["primitives"] == 1 and ramp["triangles"] == 16 * len(doors)
                 and a["optional_static_ramps"]["instantiate_once_across_lods"] is True
                 and a["optional_static_ramps"]["preserve_existing_ground_shapes"] is True,
                 "wrong threshold meshes")
            before, old_streams, _, _ = self.expanded(item["near"]["path"], False)
            after, corrected, _, _ = self.expanded(near["path"], False)
            self.core.compare(before, after)
            need(old_streams[1:] == corrected[1:] and old_streams[0] != corrected[0]
                 and independent["checked_gate_mesh_unchanged"] is True and gate["threshold_y_m"] == -0.07
                 and len(doors) == len(a["entries"]), "gate or leaf pose changed")
            cropped += independent["localized_cut"]["eligible_stock_plinth_cuboids"]
            entries = {}
            for spec, door in zip(a["entries"], doors):
                key = spec["id"]
                shape = spec["paired_shape"]
                direction = [-1, 0, 0] if (name, key) == ("du_hujra", "канорӣ_дар_1") else [0, 0, -1]
                hit = independent["entries"][key]["exact_aperture_triangle_hits"]
                points = shape["points_compound_local_m"]
                need(door["id"] == key == shape["room_entry_id"] and key not in entries
                     and spec["inward_direction_stock_record"] == door["inward_direction"]
                     and spec["inward_direction_contract"] == direction
                     and spec["ramp_entry_outward"] == [-q for q in direction]
                     and shape["shape"] == "convex_hull" and shape["same_shape_near_far"] is True
                     and shape["visual_and_collision_origin"] == [0, 0, 0]
                     and len(points) == len(set(map(tuple, points))) == 10
                     and hit["stock_near"] > 0 and hit["paired_near"] == hit["pinned_far"] == 0
                     and independent["entries"][key]["door_ramp_inward_gap_m"] >= 0.12999,
                     "threshold door, aperture or ramp mismatch")
                entries[key] = direction
                checked += 1
            item.update({
                "replaced_near_reference_only": item["near"], "near": near, "ramp": ramp,
                "threshold_contract": contract,
                "threshold_pointer": "/compound_assets/" + name,
                "inward_directions_overriding_stock": entries, "ramp_hulls": len(entries),
                "overhead": None, "source_hold": "CORRECTED_HOUSE_OVERHEAD_BINDING_REQUIRED",
                "constraints": [
                    "70 mm datum change via one persistent flared ramp per entry. Keep the stock ground shapes.",
                    "Stock inventory controls fixed boxes; threshold directions override stock entrance metadata.",
                    "Hold the corrected near and original far until their own reviewed overhead binding is present.",
                    "Preserve parked gates and leaves. No native navigation, camera, physics or placement claim.",
                    "If this complete kit is unavailable defer the site. Do not restore obstructed stock geometry.",
                ],
            })
        need(checked == 5 and cropped == 15, "threshold count changed")
        return {"state": "ENTRANCE_SOURCE_ONLY", "selected": False, "contract": contract,
                "source_evidence": self.ref(d + "threshold-evidence.json"),
                "independent_evidence": self.ref(d + "independent-evidence.json"),
                "license": self.ref(d + "LICENSE.txt"), "original_blocked_entrances": checked,
                "cropped_plinth_cuboids": cropped,
                "rule": "Never activate this entrance-only kit without its reviewed corrected-source overhead."}

    def entry_binding(self, records):
        """Resolve the three holds only against the reviewed, corrected-source combination."""
        d = "houses-entry-index-v2/"
        index = self.document(d + "entry-index-v2.json")
        header = self.ref(d + "entry-index-v2.json")
        contract = self.ref(d + "entry-overhead-v2.json")
        heights = self.document(d + "entry-overhead-v2.json")
        old_heights = self.document(INDEX + "overhead.json")
        original = self.document(INDEX + "index.json")
        lower = self.document("houses-threshold-v1/threshold-contract.json")
        peer = self.document(d + "independent-entry-index-result.json")
        need(index["original_commit"] == peer["stock_asset_commit"] == self.pk["houses"]["commit"]
             and index["threshold_commit"] == peer["threshold_commit"] == self.pk["threshold"]["commit"]
             and index["index_tools_commit"] == peer["stock_index_tools_commit"] == self.pk["stock_index"]["commit"]
             and index["original_git_blobs"] == original["git_blobs"]
             and header["sha256"] == peer["index_manifest_sha256"]
             and contract["sha256"] == index["overhead_sha256"] == peer["overhead_manifest_sha256"]
             and heights["stock_proof_sha256"] == original["overhead_contract_sha256"]
             and heights["threshold_contract_sha256"] == index["threshold_sha256"]["threshold-contract.json"]
             and heights["motion"] == old_heights["motion"] and len(peer["negative_controls"]) >= 11,
             "unverified mixed house lineage")
        for child, hashes in ((INDEX, index["index_tools_sha256"]),
                              ("houses-threshold-v1/", index["threshold_sha256"])):
            for filename, expected in hashes.items():
                need(self.ref(child + filename)["sha256"] == expected, "rebind anchor mismatch")
        need(set(peer["compounds"]) == set(index["compounds"]) == set(heights["compounds"]) == set(HOUSES),
             "missing corrected compound")
        for name, (retained, added) in HOUSES.items():
            item = records[name]
            cfg = index["compounds"][name]
            base = lower["compound_assets"][name]
            details = peer["compounds"][name]
            near = self.mesh(d + name + "_entry_near_indexed.glb")
            upper = heights["compounds"][name]
            stock = old_heights["compounds"][name]
            fixed = item["near"]
            need(near["sha256"] == upper["indexed_source_sha256"] == cfg["near"]["sha256"]
                 and cfg["reference_corrected_near"] == base["corrected_near"]
                 and cfg["reference_corrected_near"]["sha256"] == fixed["sha256"]
                 and cfg["original_far"] == base["matching_unchanged_far"]
                 and cfg["original_far"]["sha256"] == item["far"]["sha256"]
                 and cfg["threshold_ramps"]["sha256"] == item["ramp"]["sha256"]
                 and cfg["threshold_ramps"]["cost"]["hulls"] == item["ramp_hulls"] == details["ramp_hulls"]
                 and cfg["use_entries_from"] == "threshold-contract.json#" + item["threshold_pointer"] + "/entries",
                 "rebind cannot replace a shell or threshold")
            unindexed, corrected, count, old_bytes = self.expanded(fixed["path"], False, raw=True)
            indexed, bound, unique, new_bytes = self.expanded(near["path"], True, raw=True)
            self.core.compare(unindexed, indexed)
            cost = cfg["near"]["cost"]
            need(bound == corrected and count == details["exact_ordered_expanded_corners"] == 3 * near["triangles"]
                 and details["local_unique_verts"] == unique and fixed["bounds_m"] == near["bounds_m"]
                 and cost["v_after"] == unique and cost["v_before"] == count
                 and old_bytes - new_bytes == details["byte_saving_embedded"]
                 and fixed["bytes"] - near["bytes"] == details["byte_saving_glb"],
                 "corrected corner sequence or count changed")
            _, blocked, _, _ = self.expanded(item["replaced_near_reference_only"]["path"], False, raw=True)
            previous = stock["additive_local_aabbs"]
            boxes = upper["additive_local_aabbs"]
            need(len(previous) == len(boxes) == added == details["exactly_rebound_boxes"]
                 and upper["old_boxes_unchanged"] == details["unchanged_old_proxies"] == retained
                 and upper["far_common_porch_first_triangle"] == stock["far_common_porch_first_triangle"]
                 and upper["stock_proxy_jump_was_unblocked"] == stock["stock_proxy_jump_was_unblocked"],
                 "missing corrected overhead")
            used, changes = set(), 0
            for old, now in zip(previous, boxes):
                x, y = old["first_triangle"], now["first_triangle"]
                need(old | {"stock_first_triangle": x, "first_triangle": y} == now
                     and type(y) is int and y >= 0 and not used.intersection(range(y, y + 12)),
                     "wrong overhead map or duplicate box")
                # Each closed cuboid consists of 12 triangles, with three 28-byte records per triangle.
                packet = bound[0][84*y:84*(y+12)]
                need(len(packet) == 1008 and packet == blocked[0][84*x:84*(x+12)],
                     "stale triangle selector after cropping")
                used.update(range(y, y + 12))
                changes += x != y
            need(changes == details["remapped_starts"] == cfg["updated_overhead_start_ids"]
                 and len(cfg["aperture_sat"]) == item["ramp_hulls"], "incomplete remap or aperture proof")
            for entry in cfg["aperture_sat"]:
                hits = entry["touching_triangles"]
                need(hits["bound_near"] == hits["original_far"] == 0 and hits["stock_near"] > 0
                     and entry["inward"] == item["inward_directions_overriding_stock"][entry["id"]],
                     "inconsistent aperture proof")
            item.update({
                "corrected_unindexed_reference_only": fixed, "near": near, "source_hold": None,
                "overhead": contract, "overhead_pointer": "/compounds/" + name,
                "new_overhead_boxes": added, "remapped_triangle_starts": changes,
                "fixed_shape_count_including_ramps": retained + added + item["ramp_hulls"],
                "historical_motion_commit": heights["motion"]["git_commit"],
                "selected_recipe": header, "recipe_pointer": "/compounds/" + name,
                "constraints": [
                    "Only corrected indexed near OR original unindexed far. Never use a stock-index LOD here.",
                    "Retain original fixed boxes. Add each corrected overhead once; stock triangle IDs are historical.",
                    "Keep one shared visual ramp mesh and one persistent ten-point convex hull per room entry.",
                    "Threshold inward directions override the original metadata. Keep parked leaves and gates.",
                    "Force near before occupancy, contact, approach or uncertain visibility. Defer if unavailable.",
                    "No native approval. Prove the 70 mm level transition, jump, camera, support and actual import.",
                ],
            })
        total = index["totals_near_plus_specified_extras"]
        need([total[k] for k in ("retained_boxes", "hulls", "overhead_boxes", "remapped_starts",
              "glb_before", "glb_after", "ramps_bytes", "original_far_bytes", "triangles", "v_after")]
             == [114, 5, 80, 37, 431824, 344672, 9504, 139996, 5040, 10871],
             "corrected-kit accounting mismatch")
        return {"state": "STATIC_SOURCE_ONLY", "selected": True, "binding": header,
                "overhead": contract, "peer": self.ref(d + "independent-entry-index-result.json"),
                "geometry_totals_not_runtime_cost": total,
                "rule": "One matched kit per compound. Never add stock index savings, shapes or tiers."}

    def compile(self):
        current = copy.deepcopy(self.old)
        records = current["buildings"]
        self.school(records["school"])
        stock = self.stock_index(records)
        variants = {"stock_index": stock}
        variants["threshold"] = self.threshold(records)
        current["persistent_ramp_triangles_excluding_shells"] = sum(
            records[name]["ramp"]["triangles"] for name in HOUSES)
        variants["corrected_entry_index"] = self.entry_binding(records)
        current["remaining_acceptance_holds"] = {
            "legacy_siting": "Retain all LR-084 restrictions including low apricot and willow exclusions.",
            "school_forecourt": "Prove the +4.35 m join and actual support; the route starts at +4.03 m.",
            "native": "One J1 game SHA: placement, player/NPC, leaf and head clearance, terrain, cameras, LOD and persistence.",
            "mobile": "Compare baseline and candidate import, memory, frame times, cold start, thermal and real A35 behavior.",
            "packaging": "Only raw GLB sizes improve here. Per-file raw DEFLATE grew; no package savings assumed.",
            "release": "No build, CI, signing, upload, protected merge or APK authority.",
        }
        holds = {key: item["source_hold"] for key, item in records.items() if item["source_hold"]}
        need(len(records) == 8 and all(r["native"] == "UNVERIFIED" and not r["placement_authorized"]
                                        for r in records.values()), "false placement claim")
        current["package_pins"].update({
            k: {field: p[field] for field in ("commit", "parent", "tree")} | {"file_count": len(p["files"])}
            for k, p in self.lock["packages"].items()})
        current["reviewed_corrections"].update({k: self.pk[k]["commit"] for k in PINS})
        current.update({
            "schema": "orom.j2.integration-catalog.v2", "delta_lock_sha256": DELTA_SHA,
            "base_catalog": {"commit": BASE_COMMIT, "catalog_sha256": BASE_CATALOG_SHA},
            "verified_files": len(self.files), "verified_bytes": sum(map(len, self.files.values())),
            "blocking_source_holds": holds, "paired_source_preflight": "HOLD" if holds else "SOURCE_ONLY",
            "house_variants": variants, "historical_evidence_profiles": self.profiles,
            "shell_triangle_sum_excluding_leaves": {
                t: sum(item[t]["triangles"] for item in records.values()) for t in ("near", "far")},
        })
        current["historical_motion_inputs"]["candidate_requirement"] = (
            "All historical player/project pairs are evidence only. Use one independently pinned J1 game "
            "commit for every route, jump, approach, occupancy, camera and physics test.")
        current["rules"].extend([
            "Stock-index storage is not an active house tier or a runtime cost claim.",
            "Never mix stock geometry with a corrected house overlay. No partial compound revisions.",
            "Use the replacement school proxies once. Prove the external +4.35 m terrain join independently.",
        ])
        return current

    def delta(self, current):
        # The release-facing catalog is reproduced in full, not merged from unchecked user data.
        changed = {key: value for key, value in current.items()
                   if key != "buildings" and value != self.old.get(key)}
        changed["buildings"] = {key: value for key, value in current["buildings"].items()
                                if value != self.old["buildings"][key]}
        return {
            "schema": "orom.j2.reviewed-delta.v2", "changes": changed,
            "compiled_catalog_sha256": sha(self.core.encode(current)),
            "inherited_unchanged_buildings": sorted(set(current["buildings"]) - set(changed["buildings"])),
            "native_acceptance": "UNVERIFIED", "device_acceptance": "UNVERIFIED",
            "placement_authorized": False, "apk_authorized": False,
        }

    def replay(self, proposed=None):
        catalog = self.compile()
        self.core.compare(self.delta(catalog), self.core.parse((HERE / "delta.json").read_bytes()))
        if proposed is not None:
            self.core.compare(catalog, self.core.parse(proposed.read_bytes()))
        return catalog


def main():
    p = argparse.ArgumentParser(description=__doc__)
    src = p.add_mutually_exclusive_group(required=True)
    src.add_argument("--git", type=Path, help="trusted, prepopulated local Git store")
    src.add_argument("--bundle", type=Path, help="exact, stationary non-executable regular-file union")
    p.add_argument("--base", type=Path, default=BASE_DIR, help="trusted eight-file v1 catalog directory")
    p.add_argument("--print-catalog", action="store_true", help="emit full compiled JSON")
    p.add_argument("--compare", type=Path, help="require an exact full compiled catalog")
    p.add_argument("--intake", action="store_true", help="exit 2 for outstanding building source holds")
    p.add_argument("--integration", action="store_true", help="exit 2 on any remaining acceptance hold")
    opt = p.parse_args()
    try:
        intake = Intake(opt.base, bundle=opt.bundle, git=opt.git)
        catalog = intake.replay(opt.compare)
        if opt.print_catalog:
            sys.stdout.buffer.write(intake.core.encode(catalog))
        else:
            print(json.dumps({key: catalog[key] for key in (
                "verified_files", "verified_bytes", "static_sources_verified", "blocking_source_holds",
                "paired_source_preflight", "remaining_acceptance_holds", "native_acceptance", "device_acceptance",
                "placement_authorized", "apk_authorized")}, sort_keys=True))
        if opt.integration and (catalog["remaining_acceptance_holds"] or catalog["blocking_source_holds"]):
            return 2
        return 2 if opt.intake and catalog["blocking_source_holds"] else 0
    except (ValueError, OSError, TypeError, KeyError, IndexError, struct.error,
            subprocess.SubprocessError) as exc:
        print("SOURCE_REFUSED:", exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
