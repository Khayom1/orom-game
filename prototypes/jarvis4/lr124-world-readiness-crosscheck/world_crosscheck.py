#!/usr/bin/env python3
"""Join three frozen LR-124 world evidence axes without admitting a runtime."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys


SLUG = "lr124-world-readiness-crosscheck"
OFFER_HEAD = "218257810d4cef564776dc250cfce616b321d545"
OFFER_BLOB = "90b5e24ff4017e2deac5007f9ccb12d89c6d54f2"
STOCK = ("b4b69a392ca76e466fcdce5cdce02d6bed38a5a1", "c22088d6472efbd1a9651ac522fd330dc6aa524b")
WORLD_HEAD = "68a5c9ce085dccac080af9a7f27202148fe1628d"
NEW_HEAD = "dce065afee3012dab07b7e7f8c3379de5d246973"
SHAPE_HEAD = "e113d8ebe99a0cf6524817d1348b06b1a949ffe0"
FROZEN_TREES = {
    WORLD_HEAD: "2cc161a9d6d23283118606549e10c51dd5040149",
    NEW_HEAD: "cc91b7b879235c7e4997c736f3f1bbbf1139ebb0",
    SHAPE_HEAD: "65d77ff050c3f33d974059b9b16b7dbf4cffa994",
}
WORLD_DIR = "docs/evidence/lr113-a-world-bootstrap-preflight"
DESKTOP_DIR = "docs/evidence/lr053-rural-assets/asset-pack/lr103/desktop-entry-v1.3"
SHAPE_DIR = "docs/evidence/lr053-rural-assets/asset-pack/lr103/native-hydration"
PINS = {
    "world-source": (WORLD_HEAD, WORLD_DIR + "/author/source-replay.json", "7a3800ee8fcae82faf3d5ace38268aefadafad89", "c9cf5e6a6f458d74491f364e930cb22cafbe5d2f24a2db2b858c3ae27e256e8d"),
    "world-peer": (WORLD_HEAD, WORLD_DIR + "/peer/peer-IB.json", "0bb05d85f12bcd032bf7a2a0bd1ea10dfc021eaf", "f63e9f1a3973134abddf0108ccbbd520e37160cc3631cf2be4e597b5cdb6cc76"),
    "new-source": (NEW_HEAD, DESKTOP_DIR + "/desktop-source-receipt.json", "ce409d58805da37bed73b706ee127ed38b44bdae", "4c5c23f5612aa47ce53dce27f82440d1d30dca76b82640e74adaf991a9cf3bd3"),
    "new-peer": (NEW_HEAD, DESKTOP_DIR + "/peer/independent-stage3-result.json", "6a45c563494f81ef49c951e2b84f0ae46cc45767", "926f5b28e8179face80740250036c8fc7ade20ef5899fe87f18339f14ab97abc"),
    "shape-source": (SHAPE_HEAD, SHAPE_DIR + "/source-receipt.json", "4d9d27ab71e2a745d23a20070d224af7dae85336", "cd84333f647a7c1265f0cbecdeed80d0b477b19cb925618c0ad77667b5d8c32e"),
    "shape-peer": (SHAPE_HEAD, SHAPE_DIR + "/peer/independent-hydration-result.json", "c42f72d1ab8dd89c3c0fbc4bc7011ffaef194d7c", "fea8efa01c48679926d92794172fcd4d6bd5c5917aa78eaf482415043900ddbb"),
    "shape-cc0": (SHAPE_HEAD, SHAPE_DIR + "/new-cc0-baseline.NON_RUNNABLE.json", "642e3c3d0a9239085125770c6b2d6e1e9c627804", "28d3c2202f880272addf9ab46f5d6a5c3d94cf5a324681eaeb3367f74ddafaea"),
}
MANDATORY = [
    "assets/visual/lighting.hdr",
    "assets/visual/ground_diff.jpg",
    "assets/visual/ground_normal.jpg",
    "assets/visual/ground_rough.jpg",
    "assets/visual/rock/rock.glb",
]
OPTIONAL_ARMS = "assets/characters/player_arms.glb"
STOCK_SCENE = "res://game/main.tscn"
NEW_SCENE = "res://game/lr103_desktop/desktop_entry.tscn"
MAX_BYTES = 32_768
DIR = Path(__file__).resolve().parents[3] / "docs" / "evidence" / "jarvis4" / SLUG


class Rejected(ValueError):
    """The frozen source-only evidence cannot be composed as reviewed."""


def require(condition, message):
    if not condition:
        raise Rejected(message)


def field(mapping, key, expected, description):
    require(type(mapping) is dict and key in mapping and type(mapping[key]) is type(expected)
            and mapping[key] == expected, f"{description}: unexpected {key}")


def records(value):
    out = {}
    for key, entry in value:
        require(key not in out, f"duplicate receipt field: {key}")
        out[key] = entry
    return out


def reject_number(value):
    raise Rejected(f"not a JSON number: {value}")


def read_receipts(folder):
    """Read seven known regular receipt files; never open a referenced asset."""
    answers = {}
    root = os.open(folder, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        for key, (_, _, git_blob, digest) in PINS.items():
            with os.fdopen(os.open(key + ".json", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=root), "rb") as stream:
                require(stat.S_ISREG(os.fstat(stream.fileno()).st_mode), f"{key}: expected regular receipt bytes")
                raw = stream.read(MAX_BYTES + 1)
            require(len(raw) <= MAX_BYTES, f"{key}: receipt too large")
            require(hashlib.sha256(raw).hexdigest() == digest, f"{key}: receipt SHA-256 changed")
            calculated = hashlib.sha1(f"blob {len(raw)}\0".encode() + raw, usedforsecurity=False).hexdigest()
            require(calculated == git_blob, f"{key}: published Git blob mismatch")
            answers[key] = json.loads(raw.decode(), object_pairs_hook=records, parse_constant=reject_number)
    finally:
        os.close(root)
    return answers


def join(receipts):
    """Only the frozen hold can pass this join; future authority needs separate review."""
    require(type(receipts) is dict and set(receipts) == set(PINS), "missing or extra cross-bundle receipt")
    world, world_peer = receipts["world-source"], receipts["world-peer"]
    new, new_peer = receipts["new-source"], receipts["new-peer"]
    shape, shape_peer, cc0 = receipts["shape-source"], receipts["shape-peer"], receipts["shape-cc0"]

    field(world, "separate_owner_key_or_authorization_available", False, "world preflight")
    field(world, "native_or_game_ci_android_packaging_performed", False, "world preflight")
    field(world, "downloads_of_required_visual_asset_bytes", 0, "world preflight")
    plain = world["evidence_outputs"]["world_source_consistent_no_seat"]
    fake = world["evidence_outputs"]["structurally_complete_fictional_seat_still_held"]
    for evidence, hold in [(plain, "hold_no_separate_owner_seat_evidence"),
                           (fake, "hold_no_pinned_separate_owner_attestation_trust_root")]:
        label = "world/" + hold
        for key, value in {
            "status": hold, "stock_commit": STOCK[0], "stock_tree": STOCK[1], "entry_scene": STOCK_SCENE,
            "stock_source_topology_consistent": True, "required_stock_world_asset_paths": MANDATORY,
            "required_assets_present_in_exact_public_stock_tree": 0, "native_startup_ready": False,
            "runtime_or_asset_bytes_observed": False, "verified_actual_asset_digests": None,
            "verified_importer_loads": None, "verified_seat_signature": None, "native_authority": None,
            "asset_and_startup_authority": None, "any_separate_owner_build_seat_contents": None,
        }.items():
            field(evidence, key, value, label)
    topology = plain["stock_source_topology_sha256"]
    require(type(topology) is str and re.fullmatch(r"[a-f0-9]{64}", topology) is not None, "world topology digest shape")
    field(fake, "stock_source_topology_sha256", topology, "fictional seat contrast")
    field(world_peer, "topology", topology, "independent world hold")
    field(world_peer, "private_assets_verified", False, "independent world hold")
    field(world_peer, "tracked_assets", 0, "independent world hold")
    field(world_peer, "independent_custody_cases", 24, "independent world hold")

    for key, value in {
        "source_only": True, "desktop_new_source_path": True, "desktop_continue_terminal_hold": True,
        "default_stock_scene": STOCK_SCENE, "default_entry_changed": False,
        "explicit_opt_in_desktop_scene": NEW_SCENE, "existing_files_changed": [],
        "engine_executed": False, "runtime_integration": False, "native_semantics": False,
        "managed_writer_admitted": False, "optional_missing_for_visuals": ["res://" + OPTIONAL_ARMS],
    }.items():
        field(new, key, value, "detached New source")
    for key in ["native_playable_new", "native_exclusive_lease", "native_prevalidated_continue",
                "managed_checkpoint_and_sidecar_writes"]:
        field(new["holds"][key], "status", "HOLD", "detached New hold")
    stage_tree = new["stage_tree"]
    require(type(stage_tree) is str and re.fullmatch(r"[a-f0-9]{40}", stage_tree) is not None
            and stage_tree != STOCK[1], "detached assembly versus public stock tree")
    field(new["source_tests"], "stage_tree", stage_tree, "New source test subject")
    field(new_peer["physical"], "tree", stage_tree, "New peer source assembly subject")
    field(new_peer["physical"], "physical_replayed", True, "New source assembly replay")
    field(new_peer["physical"], "stock_default_entry", STOCK_SCENE, "New peer stock/opt-in separation")
    for key in ["native", "engine_executed", "real_save_profile_access"]:
        field(new_peer, key, False, "New peer")
    field(new_peer["app_source"], "continue_terminal_held_no_witness_issued", True, "New peer Continue barrier")

    for key, value in {
        "source_commit": STOCK[0], "source_tree": STOCK[1], "startup_main_missing_code_2": MANDATORY,
        "optional_generated_arms": OPTIONAL_ARMS, "engine_started": False,
        "authored_player_requires": "assets/characters/player.glb",
        "real_output_bytes_verified": False, "native_ready": False,
    }.items():
        field(shape, key, value, "shape source")
    for key, value in {
        "exact_public_head": STOCK[0], "public_tree": STOCK[1], "engine_started": False,
        "original_current_90_producer_verified": False, "real_generated_outputs_admitted": 0,
        "controls": 53, "new_compatibility_baseline_built": False,
    }.items():
        field(shape_peer, key, value, "shape peer")
    field(shape_peer["source_witness"], "required_outputs", MANDATORY, "shape peer mandatory targets")
    field(shape_peer["source_witness"], "arms_optional_nonblocking", True, "shape peer optional arms distinction")
    for witness in ["matching_header_is_not_material_role_pixel_identity",
                    "declared_but_unreachable_mesh_is_not_a_native_assertion_witness",
                    "degenerate_triangle_is_not_a_drawable_rock_assertion_witness",
                    "future_cc0_plan_is_distinct_and_has_zero_fake_real_outputs"]:
        field(shape_peer["results"], witness, "PASS", "higher-level non-substitution witness")
    for key, value in {"status": "HOLD_METADATA_TOOLCHAIN_AUTHORITY_AND_BYTES_NOT_COMPLETE",
                       "is_original_current_90_recovery": False, "runtime_or_assembly_authorization": False,
                       "generation_or_native_started": False, "network_media_or_tool_archive_fetched": False}.items():
        field(cc0, key, value, "held CC0 plan")
    field(cc0["compatible_source_base"], "commit", STOCK[0], "CC0 compatibility target only")
    field(cc0["compatible_source_base"], "tree", STOCK[1], "CC0 compatibility target only")
    require(type(cc0["assets"]) is list, "held CC0 output shape")
    output_slots = []
    for row in cc0["assets"]:
        for path, slot in row["outputs"].items():
            output_slots.append(path)
            field(slot, "bytes", None, "unbuilt CC0 slot")
            field(slot, "sha256", None, "unbuilt CC0 slot")
    require(output_slots == MANDATORY, "CC0 shaped filenames are not substitute assets")
    return {
        "result": "FROZEN_SOURCE_AXES_CONSISTENT__NATIVE_HELD",
        "detached_scope": {
            "offer_head": OFFER_HEAD, "offer_git_blob": OFFER_BLOB,
            "task_id": "LR-113-A/124-J4-WORLD-VERIFY", "branch": "jarvis4/" + SLUG,
            "mode": "DOWNSTREAM_EVIDENCE_ONLY",
            "new_prefixes": [f"{root}/jarvis4/{SLUG}/" for root in ("prototypes", "tests", "docs/evidence")],
        },
        "receipt_subjects": {key: {"head": pin[0], "tree": FROZEN_TREES[pin[0]], "path": pin[1],
                                    "published_git_blob": pin[2], "sha256": pin[3]} for key, pin in PINS.items()},
        "source_join": {"public_stock": {"head": STOCK[0], "tree": STOCK[1], "entry": STOCK_SCENE},
                        "detached_new": {"assembly_tree": stage_tree, "opt_in_entry": NEW_SCENE,
                                         "is_stock_tree": False, "source_assembly_replayed": True},
                        "mandatory_paths": MANDATORY, "public_stock_paths_observed": 0,
                        "actual_payloads_read": 0, "optional_arms_is_not_a_required_slot": True,
                        "these_five_are_not_a_complete_runtime_dependency_inventory": True},
        "separate_blockers": {
            "world_owner_seat": "NOT_VERIFIED",
            "owner_attestation_trust_root": "NOT_VERIFIED",
            "five_mandatory_actual_payloads_imported": "NOT_RUN",
            "cc0_compatibility_plan": "NON_RUNNABLE_NOT_ORIGINAL_STOCK_RECOVERY",
            "exact_engine_runtime": "NOT_RUN",
            "detached_playable_new_and_lease": "HOLD",
            "continue": "TERMINAL_HOLD_IN_NEW_ONLY_SOURCE",
            "checkpoint_sidecar_and_stock_writes": "NOT_ADMITTED",
            "stock_startup_and_integration": "HOLD",
        },
        "runtime_authority_granted": False,
    }


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--receipts", type=Path, default=DIR, help="directory with the named frozen JSON receipts only")
    cli.add_argument("--require-native", action="store_true", help="exit 2 after a valid-but-held crosscheck")
    args = cli.parse_args(argv)
    try:
        result = join(read_receipts(args.receipts))
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(f"rejected world evidence: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result, indent=2, sort_keys=True))
    return 2 if args.require_native else 0


if __name__ == "__main__":
    sys.exit(main())
