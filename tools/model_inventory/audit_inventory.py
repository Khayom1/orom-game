#!/usr/bin/env python3
"""Read-only census of the pinned source game and detached first-family delivery."""
from __future__ import annotations

import argparse
import collections
import hashlib
import io
import json
import re
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

GAME = "18be1d6d94d3acd9e60cd90cd4e31ce1369f38b0"
GAME_TREE = "2d63e97e0fbdc92693c10c9e8910d12a3cf3bafe"
FAMILY = "bbaa9aefd02f1d68080d73a7483f38a6a4e35458"
FAMILY_TREE = "53e7c26c2cc5b1582a74cd00292f251454dd5e78"
FAMILY_DIR = "prototypes/jarvis3-npc-40"
BANDS = {"adult": 71, "elder": 13, "adolescent": 30, "child": 45}
IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp", ".hdr", ".exr", ".ktx2"}
HYDRATED_PINS = ("assets/characters/sources.json", "tools/fetch_character.py",
                 "game/character_visual.gd")
PROCEDURAL = {
    "duck": "game/duck_art.gd", "hen": "game/courtyard_hen_art.gd",
    "vehicle": "game/pass_wagon.gd", "shore": "game/shore.gd",
    "settlement_bake": "tools/bake_settlements.gd",
}
LEGACY_PROFILES = (
    ("beach", "game/living_world.gd", "PEOPLE", False),
    ("inland", "game/village_residents.gd", "PROFILES", True),
    ("rural", "game/rural_profiles.gd", "PEOPLE", True),
)


class AuditError(ValueError):
    pass


def need(ok, label):
    if not ok:
        raise AuditError(label)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def from_json(raw):
    def no_repeated(pairs):
        obj = {}
        for key, val in pairs:
            need(key not in obj, f"duplicate JSON key: {key}")
            obj[key] = val
        return obj
    return json.loads(raw, object_pairs_hook=no_repeated)


class Git:
    def __init__(self, root, commit, tree):
        self.root = root
        self.commit = commit
        need(self.command("rev-parse", f"{commit}^{{tree}}").decode().strip() == tree,
             f"commit/tree mismatch: {commit}")

    def command(self, *bits, extra_codes=()):
        r = subprocess.run(["git", "--no-optional-locks", "-C", str(self.root), *bits],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
        need(r.returncode in (0, *extra_codes),
             f"Git command failed ({bits[0]}): {r.stderr.decode(errors='replace').strip()}")
        return r.stdout

    def read(self, path):
        return self.command("show", f"{self.commit}:{path}")

    def list(self, *paths):
        out = {}
        for entry in self.command("ls-tree", "-rlz", self.commit, "--", *paths).split(b"\0"):
            if entry:
                info, name = entry.split(b"\t", 1)
                _, kind, _, size = info.decode().split()
                if kind == "blob":
                    out[name.decode()] = int(size)
        return out

    def grep(self, pattern, *paths, fixed=False):
        mode = "-F" if fixed else "-E"
        raw = self.command("grep", "-l", mode, pattern, self.commit, "--", *paths, extra_codes=(1,))
        return [s.split(":", 1)[1] for s in raw.decode().splitlines()]


def glb_info(raw, anim_segments=None):
    need(len(raw) >= 20, "short GLB")
    magic, version, total = struct.unpack_from("<4sII", raw)
    need((magic, version, total) == (b"glTF", 2, len(raw)), "GLB header/size mismatch")
    chunks = []
    cur = 12
    while cur < total:
        need(cur + 8 <= total, "truncated GLB chunk")
        n, tag = struct.unpack_from("<I4s", raw, cur)
        cur += 8
        need(n % 4 == 0 and cur + n <= total, "invalid GLB chunk size")
        chunks.append((tag, cur, n))
        cur += n
    need(chunks and chunks[0][0] == b"JSON" and [x[0] for x in chunks] in
         ([b"JSON"], [b"JSON", b"BIN\0"]), "unrecognized GLB chunk order")
    _, jstart, jn = chunks[0]
    doc = from_json(raw[jstart:jstart + jn])
    need(doc.get("asset", {}).get("version") == "2.0", "unexpected GLB JSON version")
    accessors = doc.get("accessors", [])
    views = doc.get("bufferViews", [])
    buffers = doc.get("buffers", [])
    bin_start, bin_len = chunks[1][1:] if len(chunks) == 2 else (0, 0)
    if buffers and "uri" not in buffers[0]:
        need(0 <= bin_len - buffers[0]["byteLength"] <= 3, "BIN payload mismatch")

    def selected(items, i, label):
        need(type(i) is int and 0 <= i < len(items), f"bad GLB {label} index: {i}")
        return items[i]

    def accessor_views(i):
        a = selected(accessors, i, "accessor")
        found = {a["bufferView"]} if "bufferView" in a else set()
        if "sparse" in a:
            found |= {a["sparse"][k]["bufferView"] for k in ("indices", "values")}
        return found

    def view_range(i):
        v = selected(views, i, "buffer view")
        buf = selected(buffers, v["buffer"], "buffer")
        off, length = v.get("byteOffset", 0), v["byteLength"]
        need(type(off) is int and type(length) is int and
             0 <= off <= off + length <= buf["byteLength"], "GLB buffer view out of bounds")
        return v["buffer"], off, off + length

    def union_bytes(ids):
        total_n, end, last_buffer = 0, 0, -1
        for bi, start, stop in sorted(view_range(i) for i in ids):
            if bi != last_buffer:
                end, last_buffer = 0, bi
            total_n += max(0, stop - max(start, end))
            end = max(end, stop)
        return total_n

    primitive_n = tris = morph_n = 0
    non_triangle_modes = set()
    materials = set()
    mesh_triangle_totals = []
    mesh_primitive_totals = []
    for m in doc.get("meshes", []):
        base_tris = tris
        mesh_primitive_totals.append(len(m["primitives"]))
        for p in m["primitives"]:
            primitive_n += 1
            morph_n += len(p.get("targets", []))
            i = p.get("indices", p.get("attributes", {}).get("POSITION"))
            count = selected(accessors, i, "primitive accessor")["count"]
            mode = p.get("mode", 4)
            if mode == 4:
                need(count % 3 == 0, "triangle list not divisible by 3")
                tris += count // 3
            elif mode in (5, 6):
                tris += max(0, count - 2)
            else:
                non_triangle_modes.add(mode)
            if "material" in p:
                selected(doc.get("materials", []), p["material"], "material")
                materials.add(p["material"])
        mesh_triangle_totals.append(tris - base_tris)

    scenes = doc.get("scenes", [])
    nodes = doc.get("nodes", [])
    mesh_instances, scene_tris, scene_prims = 0, 0, 0
    if scenes:
        sc = selected(scenes, doc.get("scene", 0), "scene")
        pending = list(sc.get("nodes", []))
        visited = set()
        while pending:
            ni = pending.pop()
            need(ni not in visited, "node cycle or duplicate within active GLB scene")
            visited.add(ni)
            n = selected(nodes, ni, "node")
            pending.extend(n.get("children", []))
            if "mesh" not in n:
                continue
            need("EXT_mesh_gpu_instancing" not in n.get("extensions", {}),
                 "explicit GPU instancing needs a separate measurement model")
            k = n["mesh"]
            scene_tris += selected(mesh_triangle_totals, k, "node mesh")
            scene_prims += selected(mesh_primitive_totals, k, "node mesh")
            mesh_instances += 1

    images = doc.get("images", [])
    image_views = {p["bufferView"] for p in images if "bufferView" in p}
    image_hashes = []
    for v in sorted(image_views):
        b, i, j = view_range(v)
        need(b == 0 and bin_start and j <= bin_len, "embedded image not in GLB BIN chunk")
        image_hashes.append(digest(raw[bin_start + i: bin_start + j]))
    animations = doc.get("animations", [])
    anim_views = set()
    for a in animations:
        for s in a["samplers"]:
            for role in ("input", "output"):
                anim_views.update(accessor_views(s[role]))
    if anim_segments is not None:
        # These are exact byte identities of distinct stored native ranges, not
        # semantic retargetability, eligible exporter savings or APK estimates.
        ranges = sorted({view_range(i) for i in anim_views})
        if any(b1 == b2 and end1 > start2 for
               (b1, _, end1), (b2, start2, _) in zip(ranges, ranges[1:])):
            raise AuditError("overlapping animation ranges preclude repeat accounting")
        for b, i, j in ranges:
            need(b == 0 and bin_start and j <= bin_len, "animation repeat needs a stored BIN range")
            anim_segments.append((digest(raw[bin_start + i:bin_start + j]), j - i))
    externals = sorted({p["uri"] for p in images if "uri" in p and not p["uri"].startswith("data:")})
    skins = doc.get("skins", [])
    return {
        "sha256": digest(raw), "bytes": len(raw), "mesh_primitives": primitive_n,
        "triangles": tris, "non_triangle_modes": sorted(non_triangle_modes),
        "default_scene_mesh_instances": mesh_instances if scenes else None,
        "default_scene_triangle_instances": scene_tris if scenes else None,
        "default_scene_primitive_instances": scene_prims if scenes else None,
        "materials_used": len(materials), "skins": len(skins),
        "skin_joint_counts": [len(s["joints"]) for s in skins],
        "morph_targets_per_primitive_sum": morph_n,
        "animation_clips": len(animations), "animation_view_bytes": union_bytes(anim_views),
        "embedded_image_count": len(image_views), "embedded_image_bytes": union_bytes(image_views),
        "embedded_image_sha256": sorted(image_hashes), "external_image_refs": externals,
    }


def audit_family(repo, game):
    rp = f"{FAMILY_DIR}/roster/roster.json"
    mp = f"{FAMILY_DIR}/family-F01/release-manifest.json"
    roster_raw, manifest_raw = repo.read(rp), repo.read(mp)
    roster, manifest = from_json(roster_raw), from_json(manifest_raw)
    need(roster["schema"] == "orom.fictional-art-roster/1", "roster schema mismatch")
    need(manifest["schema"] == "orom.family-review/1", "family manifest schema mismatch")
    rows = {}
    households = collections.defaultdict(list)
    counts = collections.Counter()
    for r in roster["rows"]:
        actor, household, band = (r[k] for k in ("actor_id", "household_id", "age_band"))
        need(re.fullmatch(r"F\d{2}M\d{2}", actor) and household == actor[:3] and
             actor not in rows and band in BANDS, f"duplicate/malformed roster row: {actor}")
        rows[actor] = band
        households[household].append(actor)
        counts[band] += 1
    need(dict(counts) == BANDS and len(rows) == 159 and len(households) == 40,
         "roster population mismatch")
    edges = [tuple(e) for e in roster["edges"]]
    need(len(edges) == len(set(edges)) == 185 and
         all(len(e) == 3 and e[1] in rows and e[2] in rows for e in edges), "invalid kin edges")
    need(roster["counts"] == {"households": 40, "people": 159, "kin_edges": 185,
                              "age_bands": BANDS}, "declared roster counts mismatch")
    seen = set()
    delivered = []
    for a in manifest["actors"]:
        actor = a["actor"]
        need(actor in rows and actor not in seen and a["household"] == actor[:3] and
             a["archive"] == f"{actor}.zip", f"invalid family package row: {actor}")
        seen.add(actor)
        z = repo.read(f"{FAMILY_DIR}/family-F01/archives/{a['archive']}")
        need((len(z), digest(z)) == (a["bytes"], a["sha256"]), f"archive mismatch: {actor}")
        member_info = {}
        with zipfile.ZipFile(io.BytesIO(z)) as archive:
            names = [v.filename for v in archive.infolist()]
            need(len(names) == len(set(names)), f"duplicate archive members: {actor}")
            want = {f"{actor}_LOD{i}.glb": str(i) for i in (0, 1)}
            met = set()
            for m in a["members"]:
                name = m["file"]
                need(name in want and name not in met, f"unexpected member: {name}")
                met.add(name)
                raw = archive.read(name)
                need((len(raw), digest(raw)) == (m["bytes"], m["sha256"]),
                     f"archive member mismatch: {name}")
                member_info[want[name]] = glb_info(raw)
            need(met == set(want) and {n for n in names if n.lower().endswith(".glb")} == met,
                 f"archive lacks exact LOD coverage: {actor}")
        score = from_json(repo.read(f"{FAMILY_DIR}/family-F01/score/{actor}.json"))
        need(score["actor"] == actor and score["sha256"] == member_info["0"]["sha256"] and
             score["total"] == a["art_score"] and type(score["total"]) is int and
             0 <= score["total"] <= 100, f"visual evidence mismatch: {actor}")
        delivered.append({
            "id": actor, "band": rows[actor], "archive_bytes": len(z), "archive_sha256": digest(z),
            "package_art_score": score["total"], "rubric_review": score["review"],
            "render_context": score["render_context"], "notes": score["notes"], "lod": member_info,
            "strict_threshold_evidence": "below_or_equal_80" if score["total"] <= 80
            else "candidate_needs_independent_current_review",
        })
    family_refs = game.grep(r"F[0-9]{2}M[0-9]{2}|jarvis3-npc-40", "game", "assets", "project.godot")
    covered = collections.Counter(rows[x] for x in seen)
    hh = {h: {"planned": len(ids), "delivered": len(set(ids) & seen),
              "remaining_ids": sorted(set(ids) - seen)} for h, ids in sorted(households.items())}
    complete = sum(x["delivered"] == x["planned"] for x in hh.values())
    partial = sum(0 < x["delivered"] < x["planned"] for x in hh.values())
    need((complete, partial, len(seen)) == (1, 1, 6), "unexpected delivery coverage")
    gate_notes = repo.read(f"{FAMILY_DIR}/family-F01/README.md").decode()
    reviewer_baselines = {"F01M01": 73, "F01M03": 72, "F01M04": 70}
    for actor, expected in reviewer_baselines.items():
        need(any(actor in ln and re.search(rf"\b{expected}\b", ln)
                 for ln in gate_notes.splitlines()), f"baseline independent score absent: {actor}")
    return {
        "roster_sha256": digest(roster_raw), "manifest_sha256": digest(manifest_raw),
        "planned_people": 159, "planned_households": len(households), "kin_edges": len(edges),
        "delivered_people": len(seen), "detached_glb_lod_files": len(seen) * 2,
        "remaining_bands": {k: BANDS[k] - covered[k] for k in BANDS},
        "planned_bands": BANDS, "people_without_model_in_pins": len(rows) - len(seen),
        "full_modeled_households": complete, "partial_modeled_households": partial,
        "unmodeled_households": len(households) - complete - partial,
        "maintained_source_declared_reference_files": family_refs,
        "confirmed_over_80": sum(x["package_art_score"] > 80 and
                                 reviewer_baselines.get(x["id"], 0) > 80 for x in delivered),
        "independent_package_baselines": reviewer_baselines,
        "near_total": sum(x["lod"]["0"]["bytes"] for x in delivered),
        "world_total": sum(x["lod"]["1"]["bytes"] for x in delivered),
        "archive_total": sum(x["archive_bytes"] for x in delivered),
        "households": hh, "delivered": delivered,
    }


def bare_hydrated(base, game, source_model_names):
    source_pins = {p: (base / p).is_file() and (base / p).read_bytes() == game.read(p)
                   for p in HYDRATED_PINS}
    need(all(source_pins.values()), "the retained hydrate lacks matching relevant source pins")
    manifest_path = base / "assets/characters/manifest.json"
    legacy_manifest = from_json(manifest_path.read_bytes())
    needed_names = {Path(n).name for n in source_model_names}
    read_rows = {}
    per_body_ranges = {}
    external_texture_files = {}
    for a in legacy_manifest["models"]:
        name = a["file"]
        need(name in needed_names and name not in read_rows, f"bad hydrated manifest name: {name}")
        regions = []
        info = glb_info((manifest_path.parent / name).read_bytes(), regions)
        per_body_ranges[name] = regions
        for uri in info["external_image_refs"]:
            external_path = manifest_path.parent / uri
            need(external_path.is_file() and
                 external_path.resolve().is_relative_to(manifest_path.parent.resolve()),
                 f"outside or missing character texture: {uri}")
            external_texture_files[uri] = external_path.stat().st_size
        info["exact_repeated_animation_range_bytes_inside_body"] = (
            sum(x[1] for x in regions) - sum(x[1] for x in set(regions)))
        need(info["sha256"] == a["sha256"] and info["bytes"] == a["bytes"] and
             info["triangles"] == a["triangles"], f"hydrated manifest parity failed: {name}")
        read_rows[name] = info
    need(set(read_rows) == needed_names, "missing hydrated full-body assets")
    for name in [*sorted(needed_names), "player_arms.glb"]:
        relative = "assets/characters/" + name
        if name == "player_arms.glb":
            read_rows[name] = glb_info((base / relative).read_bytes())
        info = read_rows[name]
        imports = (base / (relative + ".import")).read_text()
        import_match = re.search(r'^path="res://(\.godot/imported/[A-Za-z0-9_.-]+\.scn)"$',
                                 imports, re.M)
        need(import_match and f'source_file="res://{relative}"' in imports,
             f"missing or invalid Godot remap: {name}")
        scn = base / import_match[1]
        need(scn.is_file() and scn.stat().st_size > 0 and
             scn.resolve().is_relative_to((base / ".godot/imported").resolve()),
             f"remapped Godot cache missing: {name}")
        info["native_import_cache_present"] = True
        info["native_import_cache_bytes"] = scn.stat().st_size

    files = []
    for d in ("visual", "surfaces", "wildlife", "characters", "shore"):
        folder = base / "assets" / d
        if not folder.is_dir():
            continue
        for a in folder.rglob("*"):
            if a.is_file() and a.suffix.lower() in IMAGE_SUFFIXES:
                files.append({"path": a.relative_to(base).as_posix(), "bytes": a.stat().st_size})
    across = [x for rows in per_body_ranges.values() for x in rows]
    rural_bakes = sorted((base / "assets/rural/baked").glob("**/*.res"))
    return {
        "state": "retained_native_import_separate_not_exact_full_game_tree_or_apk",
        "matching_source_inputs": source_pins, "character_manifest_sha256": digest(manifest_path.read_bytes()),
        "rocketbox_mit_full_body_count": len(source_model_names), "legacy_visuals": read_rows,
        "legacy_full_body_bytes": sum(read_rows[x]["bytes"] for x in needed_names),
        "legacy_full_body_animation_view_bytes": sum(read_rows[x]["animation_view_bytes"] for x in needed_names),
        "legacy_full_body_embedded_image_bytes": sum(read_rows[x]["embedded_image_bytes"] for x in needed_names),
        "legacy_full_body_triangles": sum(read_rows[x]["triangles"] for x in needed_names),
        "legacy_full_body_external_unique_path_count": len(external_texture_files),
        "legacy_full_body_external_unique_path_bytes": sum(external_texture_files.values()),
        "exact_repeated_animation_range_bytes_inside_bodies": sum(
            x["exact_repeated_animation_range_bytes_inside_body"] for k, x in read_rows.items()
            if k != "player_arms.glb"),
        "exact_repeated_animation_range_bytes_across_and_inside_bodies": (
            sum(x[1] for x in across) - sum(x[1] for x in set(across))),
        "exact_repeat_evidence_is_not_saving": True,
        "generated_settlement_render_resources": {"file_count": len(rural_bakes),
             "bytes": sum(p.stat().st_size for p in rural_bakes),
             "class": "baked_draw_chunks_not_semantic_models"},
        "texture_hotspots": sorted(files, key=lambda x: (-x["bytes"], x["path"]))[:18],
    }


def audit_game(game, hydrated=None):
    assets = game.list("assets")
    model_sources = re.findall(r'"res://(assets/characters/[^"]+\.glb)"',
                               game.read("game/character_visual.gd").decode())
    model_sources = list(dict.fromkeys(model_sources))
    arms = "assets/characters/player_arms.glb"
    need(arms in model_sources, "first person asset does not resolve")
    bodies = [p for p in model_sources if p != arms]
    need(len(bodies) == 7 and not any(x in assets for x in model_sources),
         "legacy authored/compiled inventory changed")
    ids = set()
    legacy_sources = {}
    for zone, p, key, dicts in LEGACY_PROFILES:
        txt = game.read(p).decode()
        seq = txt.split(f"const {key} := [", 1)[1].split("]", 1)[0]
        rows = re.findall(r'"id":"([a-z_0-9]+)"' if dicts else r'"([a-z_0-9]+)"', seq)
        need(rows and len(set(rows)) == len(rows) and not ids.intersection(rows), f"legacy overlap: {zone}")
        ids.update(rows)
        legacy_sources[zone] = {"path": p, "profiles": len(rows)}
    need(len(ids) == 24, "legacy profile count changed")

    committed = {}
    for p, n in sorted(assets.items()):
        if not p.endswith(".glb"):
            continue
        raw = game.read(p)
        need(len(raw) == n, f"Git tree length differs: {p}")
        committed[p] = glb_info(raw)
        committed[p]["source_reference_files"] = [r for r in game.grep(Path(p).name, "game", "assets", fixed=True)
                                                      if r.endswith((".gd", ".tscn", ".tres"))]
        committed[p]["art_status"] = "no_strict_over_80_receipt_in_this_audit"
        if p in {"assets/storefronts/grocery_near.glb", "assets/storefronts/pharmacy_near.glb"}:
            dynamic = "assets/storefronts/storefront_site.gd"
            need(b'shop_kind + "_near.glb"' in game.read(dynamic), "storefront dynamic join changed")
            committed[p]["source_reference_files"].append(dynamic)
            committed[p]["reference_kind"] = "derived_from_valid_shop_kind_plus_near_suffix"
        else:
            committed[p]["reference_kind"] = "literal_filename"
    need(len(committed) == 15, "tracked game GLB path count changed")
    visual_caps = game.read("assets/hospital/README.md").decode()
    evidence = re.search(r"exterior \*\*(\d+)/100.*lobby/reception \*\*(\d+)/100.*"
                         r"three-bed ward \*\*(\d+)/100.*exam room \*\*(\d+)/100", visual_caps)
    need(evidence is not None, "hospital editorial baseline not found")
    hospital = dict(zip(("exterior", "lobby_reception", "ward", "exam"), map(int, evidence.groups())))
    families = collections.defaultdict(dict)
    for p, info in committed.items():
        m = re.fullmatch(r"(.+)_(near|far)\.glb", p)
        if m:
            families[m[1]][m[2]] = {"bytes": info["bytes"], "triangles": info["triangles"],
                                   "default_scene_triangle_instances": info["default_scene_triangle_instances"],
                                   "default_scene_primitive_instances": info["default_scene_primitive_instances"],
                                   "materials_used": info["materials_used"]}
    need(len(families) == 6 and all(set(x) == {"near", "far"} for x in families.values()),
         "civic LOD family classification mismatch")
    project = game.read("project.godot").decode()
    need('run/main_scene="res://game/main.tscn"' in project and "Mobile" in project,
         "changed native entry point or declared renderer")
    workflow = game.read(".github/workflows/android.yml").decode()
    need("tools/fetch_character.py" in workflow, "generated character build step missing")
    runtime = game.read("game/rural_world.gd").decode()
    for source in ("school/school", "reception/reception", "hospital/hospital",
                   "bazaar/bazaar", "storefronts/storefront"):
        need(f'res://assets/{source}_site.gd' in runtime, f"civic runtime join absent: {source}")
    procedural = {k: {"class": "procedural_setup_traced_not_geometry_census",
                      "path": p, "bytes": len(game.read(p))}
                  for k, p in PROCEDURAL.items()}
    textures = [{"path": p, "bytes": n} for p, n in assets.items()
                if Path(p).suffix.lower() in IMAGE_SUFFIXES]
    wrong_scope = game.list("prototypes/jarvis3/j3-lr127-rural-fleet", "prototypes/astra_studio")
    return {
        "game_entry": "res://game/main.tscn", "declared_renderer": "Mobile", "apk_state": "not_inspected",
        "legacy_role_profiles": legacy_sources, "legacy_npc_profile_count": len(ids),
        "legacy_player_count": 1, "legacy_npc_mesh_pool_count": len(bodies) - 1,
        "legacy_full_body_source_references": bodies,
        "legacy_first_person_subset": arms, "legacy_source_committed_full_body_glbs": 0,
        "legacy_hydration_procedure": ".github/workflows/android.yml -> tools/fetch_character.py",
        "committed_glb_files": len(committed), "committed_civic_lod_pairs": len(families),
        "committed_other_known_glb_assets": sorted(p for p in committed
                                                  if not p.endswith(("_near.glb", "_far.glb"))),
        "committed_glb_total_raw_bytes": sum(x["bytes"] for x in committed.values()),
        "civic_lods": dict(families), "glb": committed, "procedural_non_exhaustive": procedural,
        "generated_prototypes_scope": "versioned prototype tree; not stock game placement",
        "tracked_files_in_two_known_prototype_trees": len(wrong_scope),
        "tracked_texture_hotspots": sorted(textures, key=lambda x: (-x["bytes"], x["path"]))[:15],
        "hospital_source_editorial_baselines": hospital,
        "hydrated_evidence": bare_hydrated(hydrated, game, bodies) if hydrated else {"state": "omitted"},
    }


def main(args=None):
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--game", type=Path, required=True, help="read-only clone at or containing pinned stock commit")
    cli.add_argument("--family", type=Path, required=True, help="read-only Git/bare archive containing family pin")
    cli.add_argument("--hydrated", type=Path, help="optional matching-source Godot-imported proof checkout")
    ns = cli.parse_args(args)
    try:
        game, family = Git(ns.game, GAME, GAME_TREE), Git(ns.family, FAMILY, FAMILY_TREE)
        report = {
            "schema": "orom.strict-visual-model-inventory/1",
            "pins": {"game_commit": GAME, "game_tree": GAME_TREE,
                     "family_commit": FAMILY, "family_tree": FAMILY_TREE},
            "threshold": {"comparison": "strictly_greater_than", "score": 80,
                          "meaning": "editorial target, not identity, APK, performance or percent match"},
            "family": audit_family(family, game), "game": audit_game(game, ns.hydrated),
        }
        print(json.dumps(report, ensure_ascii=False, sort_keys=True, indent=2))
        return 0
    except (AuditError, OSError, KeyError, IndexError, TypeError, ValueError, zipfile.BadZipFile, struct.error) as e:
        print(f"HOLD: {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
