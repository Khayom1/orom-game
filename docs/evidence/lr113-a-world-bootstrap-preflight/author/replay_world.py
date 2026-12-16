#!/usr/bin/env python3
"""Independent readback of exact public topology, then portable refusal proofs."""
import argparse
from collections import Counter
from dataclasses import replace
import json
from pathlib import Path
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT))
import world_preflight as W

ENV={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
     "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":"",
     "GIT_TERMINAL_PROMPT":"0"}
N=Counter()
GROUPS={
 "school_shape_continue":("school_shape_and_continue",25,"docs/evidence/lr053-rural-assets/asset-pack/lr113/verified-source/"),
 "debland_staffing":("debland_staffing",9,"docs/evidence/lr118-debland-staffing-v11-review/"),
 "road":("chikal_road",9,"docs/evidence/lr113-a-road-v35-source-review/"),
}
E={
 "school_shape_manifest":("school_shape_continue","school-probe-v1.3/freeze-manifest.json","orom-lr116-school-v1.3/freeze-manifest.json"),
 "school_shape_peer":("school_shape_continue","school-probe-v1.3/peer/independent-school-v1.3.json",
                      "orom-lr116-school-v1.3-continue-peer/independent-school-v1.3.json"),
 "continue_source_version":("school_shape_continue","continue-pose-v3/handoff/source-version.json",
                            "orom-lr116-continue-pose-v3/handoff/source-version.json"),
 "continue_receipt":("school_shape_continue","continue-pose-v3/handoff/evidence.json",
                     "orom-lr116-continue-pose-v3/handoff/evidence.json"),
 "debland_staffing_manifest":("debland_staffing","author/freeze-manifest.json",
                              "orom-lr118-school-v11-public-j2/author/freeze-manifest.json"),
 "debland_staffing_peer":("debland_staffing","peer/peer-replay.json","orom-lr118-school-v11-public-j2/peer/peer-replay.json"),
 "road_manifest":("road","author/freeze-manifest.json","orom-lr113-road-v35-public-j2/author/freeze-manifest.json"),
 "road_handoff":("road","author/fixture-handoff.NON_RUNNABLE.json",
                  "orom-lr113-road-v35-public-j2/author/fixture-handoff.NON_RUNNABLE.json"),
 "road_peer":("road","peer/canonical-IB.json","orom-lr113-road-v35-public-j2/peer/canonical-IB.json"),
}


def ck(k,v):
    if not v:
        raise RuntimeError(k)
    N[k]+=1


def read(path):
    ck("named_exact_public_source_files_only",path.is_file() and path.absolute()==path.resolve() and path.stat().st_size<70000)
    return path.read_bytes()


def seal(gitdir,shared):
    def g(*args):
        return subprocess.run(["/usr/bin/git","-c","protocol.allow=never","--git-dir="+str(gitdir),*args],
                              env=ENV,capture_output=True,timeout=10,check=True).stdout
    docs=json.loads(read(ROOT/"public-readback.json"))
    ck("public_expected_original_stock",docs["stock"]["sha"]==W.C and set(x["path"] for x in docs["stock"]["readbacks"])==set(W.SOURCES))
    raw={"commit":g("cat-file","commit",W.C),"tree":g("cat-file","tree",W.TREE),
         "game":g("cat-file","tree",W.GAME),"assets":g("cat-file","tree",W.ASSETS_TREE),
         "visual":g("cat-file","tree",W.VISUAL_TREE)}
    files={}
    name_mode=g("ls-tree","-r",W.C,"--","assets/visual")
    ck("git_metadata_only_no_visual_payload_paths_in_stock",
       name_mode==("100644 blob "+W.SOURCES["assets/visual/.gitkeep"][0]+"\tassets/visual/.gitkeep\n").encode())
    for row in docs["stock"]["readbacks"]:
        p=row["path"]
        b=g("cat-file","blob",W.C+":"+p)
        ck("stock_public_github_byte_hash_and_git_blob_exact",
           (row["git_blob"],row["sha256"],row["bytes"])==W.SOURCES[p]==(W.oid("blob",b),W.sha(b),len(b)))
        files[p]=b
    k=W.prove_stock(raw,files)
    refs={};evidence={}
    for group,(real,n,prefix) in GROUPS.items():
        pack=docs[group]
        ck("all_changed_files_kept_under_detached_evidence_prefix",
           pack["sha"]==W.SOURCE_GROUPS[real] and len(set(pack["changed_paths"]))==n and
           all(f.startswith(prefix) and f not in W.VISUALS for f in pack["changed_paths"]))
        refs[real]=pack["sha"]
    for key,(group,suffix,local_name) in E.items():
        p=GROUPS[group][2]+suffix
        row=next(a for a in docs[group]["readbacks"] if a["path"]==p)
        b=read(shared/local_name)
        ck("public_detached_source_proof_byte_matches",
           row["sha256"]==W.EVIDENCE[key]==W.sha(b) and row["git_blob"]==W.oid("blob",b) and row["bytes"]==len(b))
        evidence[key]=b
    d=W.prove_detached(refs,evidence)
    return k,d,raw,files,refs,evidence


def rejected(k,f):
    try:
        f()
    except W.Rejected:
        ck(k,True)
    else:
        raise RuntimeError("accepted "+k)


def flipped(b):
    return b[:-1]+bytes((b[-1]^1,)) if b else b"\1"


def tests(stock,detached,raw,files,refs,evidence):
    for k in raw:
        rejected("altered_exact_git_commit_or_subtree_bits",lambda:W.prove_stock(dict(raw)|{k:flipped(raw[k])},files))
    for k in files:
        rejected("altered_source_bytes_or_placeholder",lambda:W.prove_stock(raw,dict(files)|{k:flipped(files[k])}))
    for p in W.VISUALS:
        rejected("unproved_asset_relative_path_does_not_join_stock_source_matrix",
                 lambda:W.prove_stock(raw,dict(files)|{p:b"synthetic image or scene"}))
    for key in E:
        rejected("tampered_source_or_receipt_does_not_bind_detached_cut",
                 lambda:W.prove_detached(refs,dict(evidence)|{key:flipped(evidence[key])}))
    for key in refs:
        for b in ("a"*40,W.C,next(v for k,v in refs.items() if k!=key)):
            rejected("wrong_stock_or_sibling_commit_not_substitution",
                     lambda:W.prove_detached(dict(refs)|{key:b},evidence))
    rejected("wrong_object_schema",lambda:W.prove_stock(list(raw),files))
    rejected("partial_object_schema",lambda:W.prove_stock({k:v for k,v in raw.items() if k!="visual"},files))
    rejected("mutable_source_bytes_refused",lambda:W.prove_stock(raw,dict(files)|{".gitignore":bytearray(files[".gitignore"])}))

    base=W.preflight(stock,detached)
    ck("positive_exact_stock_consistency_only_zero_public_required_assets",
       base["status"]=="hold_no_separate_owner_seat_evidence" and base["stock_source_topology_consistent"] is True and
       base["stock_source_sha256"]=={p:s[1] for p,s in W.SOURCES.items()} and
       base["required_assets_present_in_exact_public_stock_tree"]==0 and
       base["any_separate_owner_build_seat_contents"] is None and not base["native_startup_ready"])
    def gate(want,seat,group="expected_hold"):
        r=W.preflight(stock,detached,seat)
        ck(group,r["status"]==want and not r["native_startup_ready"] and not r["runtime_or_asset_bytes_observed"] and
           r["native_authority"] is None and r["verified_actual_asset_digests"] is None and r["verified_importer_loads"] is None)
        return r
    for f,b in ((None,detached),(str(stock),detached),(stock,dict(refs)),(stock,object.__new__(W.DetachedProof)),
                (replace(stock,topology_digest="f"*64),detached),
                (replace(stock,exact_digests=((".gitkeep","f"*64),)),detached),(stock,replace(detached,evidence_digest="a"*64))):
        x=W.preflight(f,b)
        ck("synthetic_or_rebound_stock_receipt_cannot_claim_exact_source_consistency",
           x["status"]=="hold_unproven_stock_or_detached_topology" and "stock_source_topology_consistent" not in x)

    for seat in ({"native_startup_ready":True,"schema":W.SEAT_SCHEMA,"roles":"J1","files":list(W.VISUALS)},list(W.VISUALS),
                 tuple(W.VISUALS),"readiness.json",b'{"seat":"J1","native_ready":true}',object.__new__(W.SeatClaim),
                 *evidence.values(),{"signed":True,"approves_world":True},{"all_paths_readable":True,"installer":"ready"}):
        gate("hold_wrong_seat_evidence_schema",seat,"file_names_detached_receipts_and_readiness_json_never_actual_proof")
    dig=lambda a:W.sha(("portable-test-only:"+a).encode())
    rows=tuple(W.AssetClaim(p,r,300+i,dig("raw"+str(i)),dig("import"+str(i))) for i,(p,r) in enumerate(W.VISUALS.items()))
    p=W.SeatClaim(W.SEAT_SCHEMA,W.TARGET,W.SCENE,W.C,W.TREE,stock.topology_digest,detached.evidence_digest,
                  dig("composition"),"declared_world_asset_receipt_only","J1","fixture_owner_j1",
                  "fixture_witness_operator","independent-seat-attestation","separate_owner_existing_world_build_stage",
                  rows,"","ed25519-detached",b"x"*64)
    completed=replace(p,payload_sha256=W.sha(W._seat_payload(p)))
    good=gate("hold_no_pinned_separate_owner_attestation_trust_root",completed,
              "even_shape_complete_self_supplied_fake_signature_has_no_authority")
    for k,b in (("target","j4-menu-ready"),("entry_scene","res://game/remote_scene.tscn"),
                ("stock_commit",refs["chikal_road"]),("stock_tree","f"*40),("topology_sha256","b"*64),
                ("detached_refs_sha256",stock.topology_digest),("stage","portable_fixture_only"),("observation_mode","synthetic_model")):
        gate("hold_wrong_world_target_or_topology",replace(completed,**{k:b}),"wrong_exact_scene_build_mode_or_public_topology")
    for k,b in (("lane","J2"),("witness_lane","J2"),("witness",p.seat_owner),("seat_owner",p.witness),
                ("witness","J4"),("seat_owner","../outside"),("seat_owner",True)):
        gate("hold_wrong_or_nonseparate_seat_custody",replace(completed,**{k:b}),"wrong_owner_witness_equal_or_nonseparate_lane")
    for b in (None,W.EMPTY,"0"*64,stock.topology_digest,detached.evidence_digest,W.EVIDENCE["road_handoff"],W.SOURCES["game/main.gd"][1]):
        gate("hold_missing_or_reused_composition_digest",replace(completed,world_composition_sha256=b),"composition_cannot_be_source_or_public_receipt")
    for q in ((),rows[:1],rows[:4],list(rows),rows+rows[:1]):
        gate("hold_partial_or_untyped_asset_receipts",replace(completed,rows=q),"partial_or_oversize_world_receipt_never_approves")
    for row in (replace(rows[0],relative_path="res://"+rows[0].relative_path),replace(rows[0],relative_path="../"+rows[0].relative_path),
                replace(rows[0],relative_path="assets/visual/.gitkeep"),replace(rows[0],relative_path=rows[0].relative_path.upper()),
                replace(rows[0],role="source_doc"),replace(rows[0],observed_byte_count=True),
                replace(rows[0],observed_byte_count=0),replace(rows[0],observed_byte_count=2**32+1),
                replace(rows[0],claimed_asset_sha256="0"*64),replace(rows[0],claimed_asset_sha256=W.EMPTY),
                replace(rows[0],claimed_asset_sha256=W.EVIDENCE["continue_receipt"]),
                replace(rows[0],claimed_asset_sha256=W.SOURCES["game/main.gd"][1]),
                replace(rows[0],claimed_import_receipt_sha256=W.EVIDENCE["road_manifest"]),
                replace(rows[0],claimed_import_receipt_sha256=rows[0].claimed_asset_sha256),
                replace(rows[0],claimed_import_receipt_sha256=rows[1].claimed_import_receipt_sha256),
                replace(rows[0],claimed_asset_sha256=rows[1].claimed_asset_sha256),rows[1],object.__new__(W.AssetClaim)):
        gate("hold_missing_aliased_or_synthetic_asset_proof",replace(completed,rows=(row,)+rows[1:]),
             "asset_claim_alias_duplicate_empty_hash_wrong_role_or_detached_payload_held")
    gate("hold_noncanonical_world_asset_receipt_order",replace(completed,rows=tuple(reversed(rows))),"ordered_exact_five_paths_only")
    for k,b in (("signature",b"\0"*64),("signature",b"x"*63),("signature","x"*64),
                ("signature_scheme","self_asserted"),("payload_sha256","f"*64),("rows",(replace(rows[0],observed_byte_count=500),)+rows[1:])):
        gate("hold_unbound_or_missing_attestation_input",replace(completed,**{k:b}),
             "unsigned_signature_placeholder_or_payload_mismatch_held")
    ck("no_attestation_data_or_signature_leaked_back",all(x not in json.dumps(good) for x in
          (p.seat_owner,p.witness,p.world_composition_sha256,p.rows[0].claimed_asset_sha256)))
    return {"world_source_consistent_no_seat":base,"structurally_complete_fictional_seat_still_held":good}


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--stock-git",type=Path,required=True);ap.add_argument("--shared",type=Path,required=True)
    args=ap.parse_args()
    ck("isolated_no_bytecode",sys.flags.isolated and sys.dont_write_bytecode)
    k,d,raw,files,refs,evidence=seal(args.stock_git.absolute(),args.shared.absolute())
    result=tests(k,d,raw,files,refs,evidence)
    print(json.dumps({"schema":"orom.lr113.world-only-preflight-replay/1","status":"CONSISTENT_PUBLIC_STOCK_SOURCE__ACTUAL_ASSETS_AND_NATIVE_HELD",
       "checked_portable_assertions":sum(N.values()),"controls":dict(sorted(N.items())),"evidence_outputs":result,
       "tree_observation_kind":"public Git regular metadata and exact source bytes only",
       "downloads_of_required_visual_asset_bytes":0,"private_j1_files_read":0,
       "separate_owner_key_or_authorization_available":False,"native_or_game_ci_android_packaging_performed":False,
       "model_configuration":{"model":"GPT-6.3 Astra","mode":"Persistent","basis":"coordinator-selected configuration only"}},
       sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
