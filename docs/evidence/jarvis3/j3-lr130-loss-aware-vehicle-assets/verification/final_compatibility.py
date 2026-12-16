#!/usr/bin/env python3
"""Final independent LR130 scoped checklist across separately authored native proofs."""
from __future__ import annotations
import argparse
from pathlib import Path
import json
import re
import sys
from contract import (BASE_ART_SHA,BASE_MOUNT_SHA,BASE_RELEASE,ENGINE_SHA,HASH,MODELS,ROLES,
                      Held,digest,json_clean,need,promotion_gate,safe_file)

PACK="fd2d09f7f1987a096c462e0eb659f58ba43c62ac9d506652689417455cb51d20"
GATES={
 "transport":("orom.lr130.glb-lossless-receipt/1","orom.lr130.glb-native-author-receipt/1"),
 "independent":("orom.lr130.independent-asset-compatibility/1","orom.lr130.independent-resource-statistics-review/1"),
 "loading":("orom.lr130.detached-loading-custody/1",),
 "visual_rigid":("orom.lr130.rigid_visual_sequence_receipt/1","orom.lr130.synthetic_skin_morph_fail_closed/1"),
 "physical":("orom.lr130.physical-invariance-receipt/1","orom.lr130.disposable-glb-physical-stage-pin/1"),
 "textures":("orom.lr130.texture.receipt/1",)
}
KEYS={"transport_pack","author_native","independent","stats","loading","visual_sequence",
      "rig_rejects","physical","physical_stage","textures","texture_native","texture_desktop_variance"}  # mandatory; optional software graphics separately scoped

def load(root,bundle):
    need(type(bundle) is dict and set(bundle)=={"schema","packed_manifest_sha256","receipts"} and
         bundle.get("schema")=="orom.lr130.combined-evidence-bundle/1" and bundle.get("packed_manifest_sha256")==PACK,
         "COMBINED_INTAKE","exact known revised pack and typed proof bundle required")
    rows=bundle.get("receipts",{})
    need(type(rows) is dict and KEYS<=set(rows)<=KEYS|{"texture_software"},
         "COMBINED_INCOMPLETE","final compatibility requires independent asset/timing, loader, physics, animation and texture witness files")
    out={}
    for label,r in rows.items():
        need(type(r) is dict and set(r)=={"rel","sha256"} and type(r["sha256"]) is str and HASH.fullmatch(r["sha256"]),
             "COMBINED_RECEIPT_PIN","named frozen receipt required "+label)
        raw=safe_file(root,r["rel"],480_000)
        need(digest(raw)==r["sha256"],"COMBINED_RECEIPT_PIN","peer receipt bytes changed "+label)
        out[label]=json_clean(raw)
    return out

def same_schema(r,s):
    need(r.get("schema")==s,"COMBINED_RECEIPT_SCHEMA","receipt doesn't implement "+s)

def check_transport(t,a,m):
    same_schema(t,GATES["transport"][0]); same_schema(a,GATES["transport"][1])
    need(t["source_public_commit"]==a["source_commit"]==BASE_RELEASE and
         t["source_art_manifest_sha256"]==BASE_ART_SHA and t["source_public_mount_sha256"]==BASE_MOUNT_SHA and
         t["packed_art_manifest_sha256"]==a["packed_art_lock_sha256"]==PACK and a["engine_executable_sha256"]==ENGINE_SHA and
         t["asset_roles"]==40 and t["mesh_quantization"] is False and t["mesh_decoder_dependency"] is False and
         t["external_resources"] is False and t["runtime_physics_changed"] is False,
         "TRANSPORT_COHORT","exact appropriate untextured/unskinned source and simple logical bytes only")
    need(a["bit_identical_pack_normal_and_optimized"] is True and
         a["native_graph"]["failures"]==[] and a["native_full_envelope"]["failures"]==[] and a["tested_wheel_poses"]==2880,
         "TRANSPORT_AUTHOR_ART_GUARDS","not all author semantic/native and wheel geometry controls passed")
    need(len(a["native_graph"]["roles"])==40 and set(a["native_graph"]["roles"])==set(m["native_per_role"]),
         "TRANSPORT_AUTHOR_ROLE_COUNT","actual native reader roles missing")
    for role,r in a["native_graph"]["roles"].items():
        ours=m["native_per_role"][role]["surface_readback"]
        theirs=r["native_surface_results"]
        need(len(theirs)==len(ours) and all(x["native_array_sha256"]==y["geometry_arrays_sha256"] and x["name"]==y["material_name"]
              and x["native_index_count"]==y["triangles"]*3 and x["native_vertex_count"]==y["vertices"] for x,y in zip(theirs,ours)),
             "TRANSPORT_CROSS_CHECK","author and independent native imported surface data differ: "+role)
    need(t["raw_only_meshes"]["source_bytes"]==m["before_transport_bytes_all_40"] and
         t["raw_only_meshes"]["packed_bytes"]==m["after_transport_bytes_all_40"],"TRANSPORT_RAW_MEASUREMENT","byte cohort sizes differ")
    return {"paired_logical_and_native_art_roles":40,"native_geometry_pose_samples":2880,"cross_checked_independent_and_author":True}

def check_independent(m,s):
    same_schema(m,GATES["independent"][0]);same_schema(s,GATES["independent"][1])
    need(m["manifest_sha256"]=={"before":BASE_ART_SHA,"after":PACK} and m["source_release"]==BASE_RELEASE and
         m["all_40_native_readbacks_equal"] and m["all_40_semantic_equal"] and m["paired_iterations"]>=3 and
         m["exact_engine_sha256"]==ENGINE_SHA,
         "INDEPENDENT_PAIRED_MOUNT","actual independent exact semantic and native reads required")
    promotion_gate(m["claims"],m)
    need(s["transport"]["raw_40_roles"]["before"]==m["before_transport_bytes_all_40"] and
         s["transport"]["raw_40_roles"]["after"]==m["after_transport_bytes_all_40"],
         "INDEPENDENT_TRANSPORT_MATH","cross-check exact same byte cohorts")
    return {"transport":s["transport"],"timing_scope":m["timing_scope"],"measured_memory_categories":s["os_linux_memory_categories"],
            "timing_and_cpu_counter_summary":m["summary"],
            "scope_limits":s["interpretation"],"production_speedup_or_memory_claim":False}

def check_loading(r):
    same_schema(r,GATES["loading"][0])
    need(r["engine_sha256"]==ENGINE_SHA and r["baseline_commit"]==BASE_RELEASE and
         r["public_manifest_sha256"]==BASE_MOUNT_SHA and r["art_manifest_sha256"]==BASE_ART_SHA and r["packed_manifest_sha256"]==PACK and
         r["release_inputs_read_only"] is True and r["non_visual_physics_scene_active"] is False and
         r["exact_identity_count"]==24 and r["repeat_count_independent_process"]>=3,
         "LOADING_EXACT_OR_SCOPE","custody must replay exact cohort as isolated visual-only")
    need(r["native_missing_import_negative"]["fault_stopped_before_spawning"] is True and
         r["native_missing_import_negative"]["fault_resource_is_canonical"] is True,"LOADING_NEGATIVE",
         "loader must prove missing imported art fails before any spawn")
    runs=r["runs"]
    kinds={(a["mode"],a["suffix"]) for a in runs}
    count=r["repeat_count_independent_process"]
    need(len(runs)==count*3 and kinds=={("eager","gltf"),("staged","gltf"),("staged","glb")} and
         len({a["far"]["ids_ordered_hash"] for a in runs})==1,
         "LOADING_REPEAT_CUSTODY","unique exact 24 and all three loading paths in each rotated experiment")
    for t in runs:
        if t["mode"]=="staged":
            need(t["far_cache"]["cached_mesh_roles"]==16 and t["far"]["mesh_nodes_total"]==120 and
                 t["near"]["mesh_nodes_visible"]==144 and t["far_again"]["mesh_nodes_visible"]==120,
                 "LOADING_PROGRESSIVE_VISIBILITY","expected far-first resources, later near, and restored far-visible count")
        else:
            need(t["far_cache"]["cached_mesh_roles"]==40 and t["far"]["mesh_nodes_total"]==264,
                 "LOADING_EAGER_SCOPE","measured all-resource baseline must be honest")
    return {"cold_repeat_each_mode":count,"cold_cases":sorted([list(k) for k in kinds]),"same_24_fictional_ids":True,
            "near_far_geometry_equal":True,"missing_import_blocks_spawn":True,
            "materialization":"eager 40 loaded roles / 264 linked mesh nodes; staged initial far 16 / 120",
            "estimated_category_only":"geometry payload/disk/CPU stats, not GPU residency",
            "loader_critiqued_in_isolated_visual_scene_not_playable_yard":True}

def check_animation(seq,synthetic):
    same_schema(seq,GATES["visual_rigid"][0]);same_schema(synthetic,GATES["visual_rigid"][1])
    need(seq["released_commit"]==BASE_RELEASE and seq["published_gltf_manifest_sha256"]==BASE_ART_SHA and
         seq["published_mount_sha256"]==BASE_MOUNT_SHA and seq["candidate_glb_manifest_sha256"]==PACK and
         seq["engine_sha256"]==synthetic["engine_sha256"]==ENGINE_SHA and seq["native_per_side_replays"]>=2 and
         seq["identical_entire_native_rows"] is True and seq["rigid_assets_losslessly_paired"]==40,
         "RIGID_SEQUENCE_COHORT","native rigid-only adapter sequence and exact pack cannot be conflated with stock")
    need(seq["sequence"]["errors"]==[] and seq["sequence"]["scheduled_frames"]==610 and
         set(seq["sequence"]["models"])==MODELS and seq["sequence"]["checks"]>=171594 and
         set(seq["negative_controls"])=={"cue_variant","far_wheel_offset","reset_roll"} and
         all(r.get("detected") and r.get("coincident_errors") for r in seq["negative_controls"].values()),
         "RIGID_SEQUENCE_NEGATIVE","expected LOD/wheel rotation/condition cue sequence and negative masks")
    prod=synthetic["production_primitive"]
    rig=synthetic["native"]["cases"]["rig_morph_animation"]
    need(synthetic["fixture_not_vehicle_art"] is True and synthetic["native"]["errors"]==[] and
         rig["skin_bound"] is True and rig["animation_track_count"]>=2 and rig["morph_half_weight_milli"]==500 and
         rig["bone_half_delta_deg_milli"]==15000 and
         all(prod[k]["disposition"]=="refused with no candidate bytes" for k in ("skin_only","morph_only","rig_morph_animation")),
         "SKIN_MORPH_SUPPORT_PROMOTION","sandbox rig proof is not production support; unsupported inputs must refuse")
    return {"rigid_visual_sequence_checks":seq["sequence"]["checks"],"scheduled_frames_per_model":610,
            "format_pair_native_repeats":seq["native_per_side_replays"],"separate_synthetic_rig_proof":True,
            "production_packer_rig_skin_morph_claim":False,"stock_animation_claim":False}

def check_physical(phys,pin):
    same_schema(phys,GATES["physical"][0]);same_schema(pin,GATES["physical"][1])
    need(pin["predecessor_mount_sha256"]==BASE_MOUNT_SHA and pin["glb_transport_manifest_sha256"]==PACK and
         pin["protected_non_visual_files_changed"] is False and pin["only_runtime_edit"]["path"]=="runtime/stage/stage_visual.gd" and
         phys["inputs"]["baseline_manifest_sha256"]==BASE_MOUNT_SHA and
         phys["inputs"]["published_curb_predecessor_commit"]==BASE_RELEASE and
         phys["baseline"]["public_stage_models"]==24 and phys["baseline"]["checks"]>=770 and
         phys["same_24_packed_invariance"]=="PASS" and
         phys["packed"]["assets_and_runtime_sha256"]==pin["stage_input_tree_for_physical_guard_sha256"] and
         phys["packed"]["candidate_comparison"]["difference_beyond_tolerance_count"]==0,
         "PHYSICAL_STAGE_MISMATCH","physical comparison must actually have run for same exact witnessed packed stage")
    need(set(phys["negative_controls"])=={"visual_collider","shape_edit","seat_pose","no_tire_support","no_motion"} and
         all(x["detected"] is True for x in phys["negative_controls"].values()),
         "PHYSICAL_NEGATIVES_INCOMPLETE","all five deliberate stage changes must actually have been caught")
    for n,h in phys["inputs"]["protected_runtime"].items():
        need(pin["files"].get(n)==h,"PHYSICAL_PROTECTED_FILE_CHANGED","unrelated runtime/source file changed: "+n)
    return {"exact_protected_same_24_vehicles":24,"native_before_checks":phys["baseline"]["checks"],
            "native_packed_checks":phys["packed"]["checks"],"difference_beyond_tolerance_count":0,
            "negative_controls":len(phys["negative_controls"]),"controlled_workload":"separate suffix-only scratch playable yard",
            "progressive_loader_part_of_physical_stage":False}

def check_textures(t,native,variance,software=None):
    same_schema(t,GATES["textures"][0]);q=t["baseline_art"]
    need(q["commit"]==BASE_RELEASE and q["sha256"]==BASE_ART_SHA and q["reverified_gltf_role_files"]==40 and
         q["texture_entries"]==q["image_entries"]==q["production_texture_savings_bytes"]==q["external_texture_bytes"]==0 and
         q["production_texture_settings_changed"] is False and t["godot_sha256"]==ENGINE_SHA and
         t["native_cold_runs"]>=2 and t["accepted_native_rows"]>0 and t["rejected_native_rows"]>0 and
         t["actual_godot_gpu_renderer"]=="UNTESTED_headless_dummy" and t["actual_android_a35_device"]=="UNTESTED",
         "TEXTURE_FIXTURE_OR_DEVICE_SCOPE","texture lab must not claim production savings or Godot graphics/hardware")
    same_schema(native,"orom.lr130.texture.native/1")
    rows=native["rows"]
    rejects=[v for k,v in rows.items() if k.startswith("reject_")]
    structural=[v for k,v in rows.items() if "bptc" in k]
    need(native["display_driver"]=="headless" and native["faults"]==[] and native["fixture"]["device_gpu_checked"] is False and
         len(rows)==17 and len(rejects)==2 and all(r["observed_native_rejection"] for r in rejects) and
         len(structural)==2 and all(r.get("byte_exact_gate") and "native_payload_sha256" not in r for r in structural),
         "TEXTURE_AUXILIARY_PROOF","native fixture decode/reject or structural-only BPTC handling changed")
    need(variance["pin_godot_sha256"]==ENGINE_SHA and
         variance["exact_stable_trace_sha256"]==t["native_trace_sha256"] and variance["opaque_bptc_payloads_differ"] is True and
         variance["opaque_bptc_payload_differing_bytes"]>0 and variance["opaque_bptc_decode_differing_pixels"]>0,
         "TEXTURE_BPTC_DETERMINISM_PROMOTION","desktop BPTC variation must not be presented as byte-exact")
    optional="not supplied"
    if software is not None:
        need(software.get("schema")=="orom.lr130.texture.surfaceless/1" and software.get("native_trace_sha256")==t["native_trace_sha256"] and
             software.get("same_driver_cold_runs")==2 and software.get("status")=="SOFTWARE_GRAPHICS_CONTROL_PASS" and
             software.get("actual_physical_gpu_measured") is False and software.get("gpu_residency_measured") is False,"TEXTURE_SOFTWARE_SCOPE","only same exact fixture and pinned software renderer evidence")
        optional="supplied as separate surfaceless software fixture; never a physical device or game's GPU"
    return {"production_authored_texture_slots":0,"production_texture_savings_bytes":0,
      "auxiliary_accepted_native_rows":t["accepted_native_rows"],"auxiliary_fail_closed_rows":t["rejected_native_rows"],
      "auxiliary_exact_repeat_native_rows":len(rows)-len(rejects)-len(structural),
      "auxiliary_bptc_native_structural_only_rows":len(structural),
      "opaque_desktop_bptc_native_variation":{"payload_differing_bytes":variance["opaque_bptc_payload_differing_bytes"],
        "decoded_differing_pixels":variance["opaque_bptc_decode_differing_pixels"]},
      "software_graphics_auxiliary":optional,"hardware_gpu_and_actual_a35":"UNTESTED"}

def assemble(d,links):
    independent=check_independent(d["independent"],d["stats"])
    need(d["textures"]["native_trace_sha256"]==links["texture_native"]["sha256"],
         "COMBINED_TEXTURE_REPLAY_LINK","texture receipt/native raw trace hash mismatch")
    need(d["stats"]["native_receipt_sha256"]==links["independent"]["sha256"],"COMBINED_STATS_REPLAY_LINK",
         "derived stats are not bound to independent paired run")
    return {"schema":"orom.lr130.combined-independent-compatibility/1","source_published_commit":BASE_RELEASE,
       "packed_manifest_sha256":PACK,"gates":{
         "transport":check_transport(d["transport_pack"],d["author_native"],d["independent"]),
         "independent":independent,
         "loader_visual_only":check_loading(d["loading"]),
         "rigid_visual_and_synthetic_rejects":check_animation(d["visual_sequence"],d["rig_rejects"]),
         "physical_suffix_only":check_physical(d["physical"],d["physical_stage"]),
         "texture_auxiliary_only":check_textures(d["textures"],d["texture_native"],d["texture_desktop_variance"],d.get("texture_software"))},
       "scoped_decision":"PASS exact 40-role lossless GLB transport alternative; suffix-only detached physical parity; staged loader separate",
       "holds":{"combined_progressive_loader_in_playable_yard":"not tested as an assembled exact path",
           "production_or_stock":"no stock installation or permission, no J2 inventory change",
           "device":"no Android/A35, commercial or device-specific claims",
           "texture_or_animation_authority":"zero production texture slots; rigid transport; no skinned/morph support",
           "performance":"raw/ZIP transport savings only; no attributable RAM/loading/FPS gain"},
       "verified_receipts":links}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("root","bundle","receipt"):
        p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args()
    try:
        b=json_clean(a.bundle.read_bytes())
        obj=assemble(load(a.root,b),b["receipts"])
        a.receipt.write_text(json.dumps(obj,sort_keys=True,indent=2,allow_nan=False)+"\n",encoding="utf-8")
        print(obj["scoped_decision"])
    except (Held,OSError,ValueError,KeyError,TypeError) as e:
        print("HOLD:",getattr(e,"code","COMBINED_GATE"),str(e),file=sys.stderr)
        return 2
    return 0

if __name__=="__main__":
    raise SystemExit(main())
