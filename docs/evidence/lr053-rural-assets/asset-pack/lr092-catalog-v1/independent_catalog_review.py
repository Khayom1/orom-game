#!/usr/bin/env python3
"""Independent CLI audit of the frozen LR-092 catalog; no Git writes."""
import argparse
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

FROZEN={
    "README.md":"abfe0baefa17b0754c8f6b0b83c2597f2ebe5d84c7fda4076a1b7d4144fc576d",
    "catalog.json":"13d00a8f295d1597dfc930ab3d2d90c7c688d3ed30da39a440efd552b2ba04f7",
    "check_catalog.py":"63093738792b14c1af2837dc4df8bc3d89d7e12df78f5c70b2062193dd47c8dc",
    "sources.lock.json":"528ce0c776fd5c7254eda1e65042856f6e2b911809f7abfc381cccd37d299b50",
    "test_catalog.py":"2da8479e7a8a224891c88b9f9d3da1174fee9d146afed049e020a4d24568d069",
}
HOLDS={"gil_i_safed","havlii_bogh","du_hujra"}
SHOPS="docs/evidence/lr053-rural-assets/asset-pack/lr087/shops/"


def need(good,note):
    if not good:
        raise ValueError(note)


def cli(options,argv,expected, check_rejection=False):
    target=options.catalog/"check_catalog.py"
    p=subprocess.run([sys.executable,"-IOB",str(target),*map(str,argv)],capture_output=True,timeout=30)
    need(p.returncode==expected,f"{argv!r}: code {p.returncode}, output {p.stderr[:250]!r}")
    if check_rejection:
        need(p.stderr.startswith(b"SOURCE_REFUSED:"),"Unexpected negative-control failure")
    return p.stdout


def local_byte_rehash(options):
    def hashb(b):
        from hashlib import sha1
        return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()

    master=json.loads((options.catalog/"sources.lock.json").read_bytes())
    kitfiles={p:v for k,s in master["packages"].items() for p,v in s["files"].items()}
    history=master["motion_references"]
    q=options.bundle/"docs/evidence/lr053-rural-assets/asset-pack/lr084-quality-gates/assets.lock.json"
    old=json.loads(q.read_bytes())
    legacy={p:v for row in old["packages"] for p,v in row["files"].items()}
    combo=kitfiles|legacy|history
    need(len(kitfiles)==92 and len(legacy)==358 and len(history)==3 and len(combo)==453,
         "unexpected identity domain")
    need(set(combo)=={p.relative_to(options.bundle).as_posix() for p in options.bundle.rglob("*") if p.is_file()},
         "bundle path coverage")
    bytes_=0
    for name,(_mode,oid,n,*expected_sha) in combo.items():
        b=(options.bundle/name).read_bytes()
        need(len(b)==n and hashb(b)==oid,"independent Git hash/size: "+name)
        if expected_sha:
            need(sha256(b).hexdigest()==expected_sha[0],"independent SHA-256: "+name)
        bytes_+=n
    need(bytes_==20_683_719,"identity byte total")
    return len(combo),bytes_,list(history)


def main():
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("--catalog",type=Path,required=True)
    args.add_argument("--bundle",type=Path,required=True)
    args.add_argument("--git",type=Path,required=True)
    o=args.parse_args()
    saved={n:(o.catalog/n).read_bytes() for n in FROZEN}
    need({k:sha256(v).hexdigest() for k,v in saved.items()}==FROZEN,"not the reviewed frozen files")
    count,octets,motion=local_byte_rehash(o)
    plan=json.loads(saved["catalog.json"])
    results={}
    for mode,path in (("--git",o.git),("--bundle",o.bundle)):
        prefix=[mode,path]
        normal=cli(o,prefix,0)
        blocked=cli(o,prefix+["--intake"],2)
        need(normal==blocked,"Hold summary changed by CLI switch")
        full=cli(o,prefix+["--print-catalog"],0)
        held_full=cli(o,prefix+["--intake","--print-catalog"],2)
        need(full==held_full==saved["catalog.json"],"non-identical replay")
        note=json.loads(normal)
        need(set(note["blocking_source_holds"])==HOLDS and note["paired_source_preflight"]=="HOLD"
             and note["native_acceptance"]==note["device_acceptance"]=="UNVERIFIED" and
             note["apk_authorized"] is note["placement_authorized"] is False,"lost hold")
        results[mode[2:]]={"ordinary":0,"hold":2,"canonical_sha256":sha256(full).hexdigest()}
    b=plan["buildings"]
    need(all(r["native"]=="UNVERIFIED" and r["placement_authorized"] is False for r in b.values()),
         "hidden building-native claim")
    need({k for k,r in b.items() if r["source_hold"]}==HOLDS,"incorrect source-hold list")
    need(b["general"]["leaf_boxes"]==b["grocery"]["leaf_boxes"]==6 and
         b["general"]["base_box_count"]==20 and b["grocery"]["base_box_count"]==19 and
         b["visitor-office"]["base_box_count"]==18,"incoherent integration counts")
    h=plan["historical_motion_inputs"]
    historic=list(h["files"].items())
    player_blobs={v["blob"] for k,v in historic if k.endswith("player.gd")}
    need(len(player_blobs)==2 and "Evidence only" in h["scope"] and "one J1 candidate SHA" in h["candidate_requirement"],
         "mixed historical motion approval")
    need(not any(k.startswith(("game/","project.godot",".github/")) for k in motion)
         and all(k.startswith("references/") for k in motion),"unscoped historical witness")
    rejected=[]
    with tempfile.TemporaryDirectory(prefix="orom-catalog-independent-") as d:
        tmp=Path(d).resolve()
        proposal=tmp/"proposal.json"
        def mutate(name,edit):
            copy=deepcopy(plan)
            edit(copy)
            proposal.write_text(json.dumps(copy))
            cli(o,["--bundle",o.bundle,"--intake","--compare",proposal],1,True)
            rejected.append(name)
        def alter(name,field,val):
            return lambda p:p["buildings"][name].__setitem__(field,val)

        # Distinct from the frozen suite: paths, permissions and source
        # classes must be exact in addition to recorded version numbers.
        controls=[
            ("general_swapped_lod_labels",alter("general","near",b["general"]["far"])),
            ("general_wrong_proxy_digest",lambda p:p["buildings"]["general"]["proxy_contract"].update(sha256="0"*64)),
            ("general_imports_grocery_canopy",alter("general","overhead",b["grocery"]["overhead"])),
            ("general_claims_excess_static_colliders",alter("general","base_box_count",21)),
            ("general_overshoot",alter("general","yaw_deg_y",[-101,0])),
            ("grocery_stock_near",alter("grocery","near",b["grocery"]["replaced_shells_reference_only"]["near"])),
            ("grocery_stock_leaf",alter("grocery","leaf",b["grocery"]["stock_leaf_reference_only"])),
            ("grocery_raw_stock_proxy_selection",alter("grocery","json_pointer","/grocery")),
            ("office_double_collision_install",alter("visitor-office","base_box_count",33)),
            ("office_native_acceptance_impersonation",alter("visitor-office","native","PASS")),
            ("school_new_swept_evidence_not_in_frozen_lock",lambda p:p["buildings"]["school"].update(swept_route="PASS")),
            ("house_source_class_promoted",lambda p:p["buildings"]["du_hujra"].update(source_hold="SOURCE_READY")),
            ("house_world_placement_added",lambda p:p["buildings"]["gil_i_safed"].update(world_site_id="invented")),
            ("house_licensing_change",alter("havlii_bogh","source_rights","Ownership review waived")),
            ("catalog_package_parent_swapped",lambda p:p["package_pins"]["hinge"].update(parent="0"*40)),
            ("catalog_unsupported_source_output_path",lambda p:p["buildings"]["clinic"]["far"].update(path="game/main.tscn")),
            ("drop_motion_references",lambda p:p["historical_motion_inputs"].update(files={})),
            ("promote_historical_references_to_runtime",lambda p:p["historical_motion_inputs"].update(scope="For runtime")),
            ("promote_evidence_to_device_FPS",lambda p:p.update(max_device_fps=120)),
            ("false_boolean_as_string",lambda p:p.update(placement_authorized="false")),
            ("false_boolean_as_null",lambda p:p.update(apk_authorized=None)),
            ("empty_global_hold_but_buildings_retained",lambda p:p.update(blocking_source_holds={})),
            ("discard_native_work_requirements",lambda p:p.update(rules=[])),
        ]
        for name,fn in controls:
            mutate(name,fn)
        # When only JSON formatting/order changes, this remains the same
        # exact data plan (expected acceptance, while --intake remains 2).
        proposal.write_text(json.dumps(plan,separators=(",",":"),ensure_ascii=False))
        cli(o,["--git",o.git,"--intake","--compare",proposal],2)
        src=tmp/"union"
        shutil.copytree(o.bundle,src)
        refs=[(src/k).resolve() for k in motion if k.endswith("player.gd")]
        need(len(refs)==2,"two independent player refs expected")
        previous=refs[0].read_bytes()
        refs[0].write_bytes(refs[1].read_bytes())
        cli(o,["--bundle",src],1,True)
        rejected.append("historical_player_blobs_swapped_in_bundle")
        refs[0].write_bytes(previous)
        staged=src/SHOPS/"README.md"
        mode=staged.stat().st_mode
        staged.chmod(0o600)
        cli(o,["--bundle",src,"--intake"],2)
        staged.chmod(mode&0o777)
        # Document the accepted safe private permission. The tool is not an
        # exact POSIX rw-bit audit; its security line is non-executable files.
        cli(o,["--bundle",src,"--intake"],2)
    print(json.dumps({"manifest_sha256":FROZEN["catalog.json"],"mode_replays":results,
                      "independently_rehashed_files":count,"independently_rehashed_bytes":octets,
                      "independent_negative_controls":rejected,"authored_controls_run_separately":29,
                      "source_holds":sorted(HOLDS),"motion_player_blob_count":len(player_blobs),
                      "documentation_observation":"regular private chmod 0600 accepted by design of the code; executable bits, path/mode at source and bytes are the checks; README overstates arbitrary chmod rejection",
                      "scope":"trusted source identity only; exact frozen HOLD; no placement, native, mobile, or APK authority"},
                     sort_keys=True,indent=2))


if __name__=="__main__":
    main()
