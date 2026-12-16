#!/usr/bin/env python3
"""Second peer: frozen consumer CLI, selected source effects, and observed atomic directory rename pairs."""
import argparse
import ctypes
import struct
import errno
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile

FROZEN={
 "README.md":"d9339cbe6c938c2adda1d43f03c5327b191cac5595a65215eef5e78425420257",
 "consume_overlay.py":"df01182089a4a9063c35aaaca7ae34225e617ec4ce296ba5d5c1fa42bf7e0546",
 "test_overlay_consumer.py":"f95d8d044b9518d3cfa80bb803c347e611b498451e1c64a1f873e81fc2a3ddd6",
 "independent-overlay-result.json":"c44087a9b4b88254855ada2e15f841fc3359f2dfbcbeb7f2c862fa11d1e31587",
}
CUT="b402a920d00f62de5029602d6838eff4b93b6097"
CAT="88d1c004665140eb3b83123af35b7f825b796edd6463a7bbf7c1ff97919b6f45"
DEFAULT="a2f83f73e2c1be7aa909f43d581210314f4bc21b977dcd677f01fbceb8d6c9f9"
MAT="0e9c00a87ef2d556202093d0dd350db528f777731deb474150c114e1b2d2762b"
PACK="docs/evidence/lr053-rural-assets/asset-pack/"
KIT=PACK+"lr087/"
PAYLOAD={
 "clinic-porch-v2":{
   "bindings": ["clinic-porch-v2/clinic-proxies-v2.json"],
   "evidence":["clinic-porch-v2/clinic-route-evidence.json","clinic-porch-v2/independent-clinic-result.json"],
   "roles":{"clinic.fixed_proxy_contract":""},
 },
 "school-lod-v1":{
   "bindings":["school-lod-v1/school-lod-contract.json"],
   "evidence":["school-lod-v1/school-lod-evidence.json","school-lod-v1/independent-evidence.json"],
   "roles":{"school.lod_policy":"/policy"},
 },
 "shop-edges-v1":{
   "bindings":["shop-edges-v1/shop-edge-contract.json"],
   "evidence":["shop-edges-v1/independent-shop-edges-result.json"],
   "roles":{shop+".support_additions":"/shops/"+shop+"/paired_proposal/support_additions"
            for shop in ("general","grocery")},
 },
 "civic-visual-v1":{
   "bindings":[],"roles":{},
   "evidence":["civic-visual-v1/"+f for f in ("reference.json","contact-sheet.png","peer-visual.json")],
 },
 "house-transport-stock-v1":{
   "bindings":[],"roles":{},
   "evidence":["house-transport-v1/stock-index-v1.zip","house-transport-v1/independent-transport-result.json"],
 },
 "house-transport-entry-v2":{
   "bindings":[],"roles":{},
   "evidence":["house-transport-v1/entry-index-v2.zip","house-transport-v1/independent-transport-result.json"],
 },
 "materializer-v1":{
   "bindings":[],"roles":{},
   "evidence":["../lr097/consumer-v1/replay.json","../lr097/consumer-v1/independent-materializer-result.json"],
 },
 "du-mat-v3":{
   "bindings":["houses-entry-mat-v3/du_hujra_mat_near_indexed.glb","houses-entry-mat-v3/mat-contract-v3.json"],
   "evidence":["houses-entry-mat-v3/independent-entry-mat-result.json"],
   "roles":{"du_hujra.near":"","du_hujra.matched_selector":"","du_hujra.overhead_contract":"/overhead"},
 },
}
SEAL="overlay-receipt.json"
DEST="overlay-handoff"
COMMON=("clinic-porch-v2","school-lod-v1","shop-edges-v1","civic-visual-v1","materializer-v1")


def need(ok,label):
    if not ok:raise ValueError(label)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def blob(raw):
    return hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest()


def enc(x):
    return json.dumps(x,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False).encode()+b"\n"


def witness_tree(root):
    result={}
    for p in root.rglob("*"):
        st=p.lstat()
        rel=p.relative_to(root).as_posix()
        if stat.S_ISDIR(st.st_mode):
            result[rel]=[stat.S_IMODE(st.st_mode),"dir",st.st_ino,st.st_mtime_ns]
        elif stat.S_ISREG(st.st_mode):
            result[rel]=[stat.S_IMODE(st.st_mode),"file",st.st_ino,st.st_mtime_ns,st.st_nlink,sha(p.read_bytes())]
        else:raise ValueError("unexpected special form in review tree")
    return result


def expected(ids):
    out=set()
    roles={}
    for n in ids:
        value=PAYLOAD[n]
        for group in ("bindings","evidence"):
            for suffix in value[group]:
                src=PACK+suffix[3:] if suffix.startswith("../") else KIT+suffix
                out.add(group+"/"+src)
        roles.update(value["roles"])
    return out,roles


def receipt(raw, ids, bundle, scratch=None):
    record=json.loads(raw)
    need(raw==enc(record) and record["schema"]=="orom.j2.lr101.sealed-overlay-preview/1"
         and record["request"]==CUT and record["source_only"] is record["native_hold_unchanged"] is True
         and record["activation_permitted"] is record["apk_authorized"] is record["native_or_physical_A35_verified"] is False
         and record["catalog_sha256"]==CAT and record["untouched_default_materializer_receipt_sha256"]==DEFAULT
         and record["untouched_optional_reference_sha256"]==MAT and record["selected_ids"]==sorted(ids),
         "wrong source/selection scope")
    static=json.loads((bundle/"anchors/catalog-v2.json").read_bytes())
    holds=record["holds"]
    legacy=static["remaining_acceptance_holds"]
    need(set(holds)==set(legacy)|{"clinic_site_join","shop_site_joins","source_view_native"},
         "hold set changed")
    for k,v in holds.items():
        need(v["status"]=="HOLD" and v["owner"]==("OWNER" if k=="release" else "J1") and bool(v["reason"]),
             "authority inflated")
        if k in legacy:
            need(v["reason"]==legacy[k],"old blocker weakened or rewritten")
    paths,roles=expected(ids)
    refs=record["payload"]
    need(set(refs)==paths,"nonselected or missing fixture data")
    changed=record["binding_proposals_not_installed_in_baseline"]
    need(set(changed)==set(roles),"partial atom or evidence entered true bindings")
    prior=json.loads((bundle/"anchors/materializer-default.json").read_bytes())
    for role,key in changed.items():
        item=key["proposed_exact_source"]
        need(item["json_pointer"]==roles[role] and item["file"] in paths and item["file"].startswith("bindings/")
             and refs[item["file"]]["git_blob"]==item["git_blob"],"wrong binding role")
        scope,slot=role.split(".",1)
        old=prior["buildings"][scope]["roles"].get(slot)
        need(key["previous_baseline"]==(old and prior["payload_files"][old["file"]]),"wrong fallback reference")
    for ref,r in refs.items():
        p=(bundle/"sources"/ref.split("/",1)[1]).read_bytes()
        need(r=={"bytes":len(p),"sha256":sha(p),"git_blob":blob(p)},"wrong selected provenance")
        if scratch:
            dst=scratch/DEST/ref
            need(dst.read_bytes()==p and stat.S_IMODE(dst.stat().st_mode)==0o600 and dst.stat().st_nlink==1,
                 "selected tree isn't sealed")
    if scratch:
        dirs={d.as_posix() for p in paths for d in Path(p).parents if d!=Path(".")}
        actual=witness_tree(scratch/DEST)
        need(set(actual)==paths|dirs|{SEAL} and (scratch/DEST/SEAL).read_bytes()==raw,"stage contains extra paths")
    return record


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("consumer","planner","bundle"):
        p.add_argument("--"+k,type=Path,required=True)
    p.add_argument("--observe-directory-events",action="store_true")
    args=p.parse_args()
    frozen=args.consumer.resolve()
    need(set(FROZEN)=={p.name for p in frozen.iterdir() if not p.name.startswith(".")},"unexpected consumer artifact")
    for k,h in FROZEN.items():need(sha((frozen/k).read_bytes())==h,"frozen bytes changed")
    inputs=[args.bundle.resolve(),args.planner.resolve(),frozen]
    before=[witness_tree(p) for p in inputs]
    replay={}
    refusals=[]
    atom_notes={}
    did_trace={}
    with tempfile.TemporaryDirectory(prefix="orom-lr101-audit-",dir="/tmp") as t:
        root=Path(t)/"scratch"
        root.mkdir(mode=0o700); inode=root.stat().st_ino
        conditions=() if not args.observe_directory_events else ("stage","rollback","preview","verify")
        base=[sys.executable,"-IB",str(frozen/"consume_overlay.py"),
              "--planner",str(inputs[1]),"--bundle",str(inputs[0]),"--scratch",str(root)]
        def call(action,ids,extra=(),expect=0,trace=False):
            fd=None
            if trace:
                libc=ctypes.CDLL(None,use_errno=True)
                fd=libc.inotify_init1(os.O_NONBLOCK|os.O_CLOEXEC)
                need(fd>=0,"own scratch directory events unavailable")
                add=libc.inotify_add_watch(fd,os.fsencode(root),0x040|0x080|0x100|0x200|0x004)
                need(add>=0,"cannot watch own scratch root")
            try:
                data=subprocess.run(base+[action]+[x for k in ids for x in ("--select",k)]+list(extra),
                                    capture_output=True,timeout=20)
                events=[]
                if fd is not None:
                    try:
                        pending=os.read(fd,65536)
                    except BlockingIOError:
                        pending=b""
                    off=0
                    while off<len(pending):
                        wd,mask,cookie,n=struct.unpack_from("iIII",pending,off)
                        off+=16
                        name=os.fsdecode(pending[off:off+n].split(b"\0",1)[0])
                        off+=n
                        events.append((mask,cookie,name))
            finally:
                if fd is not None:os.close(fd)
            need(data.returncode==expect,f"{action}: expected {expect}; got {data.returncode}: {data.stderr[:220]!r}")
            if expect==1:
                need(data.stdout==b"" and b"OVERLAY_REFUSED:" in data.stderr,"failed plan returned a partial result")
            if trace:
                moved_from=[(cookie,name) for mask,cookie,name in events if mask&0x040]
                moved_to=[(cookie,name) for mask,cookie,name in events if mask&0x080]
                if action in ("stage","rollback"):
                    need(len(moved_from)==len(moved_to)==1 and moved_from[0][0]==moved_to[0][0]!=0,
                         "consumer did not move the whole tree as one paired directory event")
                    if action=="stage":
                        need(moved_from[0][1].startswith(".lr101-new-") and moved_to[0][1]==DEST,
                             "visible tree reached via malformed move")
                    else:
                        need(moved_from[0][1]==DEST and moved_to[0][1].startswith(".lr101-retired-"),
                             "retirement was not separate from deletion")
                else:
                    need(not events,"read-only scratch observed a filesystem change")
                did_trace[action]={"paired_directory_renames":len(moved_from),"root_change_events":len(events)}
            return data.stdout
        cases={
            "baseline": [],"clinic_only":["clinic-porch-v2"],"school_only":["school-lod-v1"],
            "shop_atom":["shop-edges-v1"],"civic_historical":["civic-visual-v1"],
            "stock_archive":["house-transport-stock-v1"],"corrected_archive":["house-transport-entry-v2"],
            "materializer_runbook":["materializer-v1"],"optional_du_atom":["du-mat-v3","materializer-v1"],
            "all_six_handoffs":[*COMMON,"house-transport-entry-v2"],
            "all_source_bindings_with_du":[*COMMON,"du-mat-v3"],
        }
        for label,ids in cases.items():
            dry=call("preview",ids,trace=label=="all_source_bindings_with_du" and "preview" in conditions)
            need(not list(root.iterdir()),"preview unexpectedly wrote")
            stage=call("stage",ids,trace=label=="all_source_bindings_with_du" and "stage" in conditions)
            prior=witness_tree(root)
            verified=call("verify",ids,trace=label=="all_source_bindings_with_du" and "verify" in conditions)
            need(dry==stage==verified and witness_tree(root)==prior,"receipt or verify writes diverged")
            r=receipt(verified,ids,inputs[0],root)
            if label=="all_source_bindings_with_du":
                held=call("rollback",ids,extra=("--activation",),expect=2)
                need(held==verified and witness_tree(root)==prior,"apparent activation retired a tree")
                refusals.append("explicit activation refuses without altering a sealed tree")
                file=root/DEST/SEAL
                file.chmod(0o400)
                bad=witness_tree(root)
                call("rollback",ids,expect=1)
                need(witness_tree(root)==bad,"bad mode caused destructive rollback")
                file.chmod(0o600)
                refusals.append("same receipt bytes at 0400 cannot retire the seal")
                contract=next(p for p in r["payload"] if p.endswith("shop-edge-contract.json"))
                f=root/DEST/contract
                x=f.read_bytes();f.write_bytes(x.replace(b'"moving_shape_count": 6',b'"moving_shape_count": 5',1))
                need(f.read_bytes()!=x,"did not construct staged same-length semantic mutation")
                call("verify",ids,expect=1)
                refusals.append("reduced moving-door collider count in staged contract is rejected")
                f.write_bytes(x)
            retired=call("rollback",ids,trace=label=="all_source_bindings_with_du" and "rollback" in conditions)
            need(json.loads(retired)["removed_receipt_sha256"]==sha(verified)
                 and json.loads(retired)["scratch_restored_empty"] is True
                 and not list(root.iterdir()) and inode==root.stat().st_ino,"rollback did not restore original scratch")
            replay[label]={"receipt_sha256":sha(verified),"source_payloads":len(r["payload"]),
                           "rollback_sha256":sha(retired),"binding_roles":len(r["binding_proposals_not_installed_in_baseline"])}
        # Exercise full CLI proposal boundary using valid but deliberately wrong source bindings.
        orig=Path(t)/"proposal.json"
        cli=[sys.executable,"-IB",str(inputs[1]/"overlay.py"),"--bundle",str(inputs[0])]
        planned=[*COMMON,"du-mat-v3"]
        candidate=json.loads(subprocess.check_output(cli+[v for id_ in planned for v in ("--select",id_)]))
        mutations=[
            ("different valid pinned pointer in same source",lambda p:p["binding_operations"]["shop-edges-v1"]["roles"]["general.support_additions"].update(
                 json_pointer="/shops/grocery/paired_proposal/support_additions")),
            ("stock archival substitute for corrected role",lambda p:p["binding_operations"]["du-mat-v3"]["roles"].update(
                 {"du_hujra.near":p["binding_operations"]["du-mat-v3"]["requires"]["du_hujra.near"]})),
            ("alter hold text but keep status",lambda p:p["hold_states"]["legacy_siting"].update(reason="no blocker")),
            ("remove live evidence role",lambda p:p["evidence_operations"]["civic-visual-v1"]["roles"].pop("civic.peer")),
        ]
        import copy
        for name,fn in mutations:
            altered=copy.deepcopy(candidate);fn(altered);orig.write_bytes(enc(altered))
            call("stage",planned,extra=("--compare-plan",str(orig)),expect=1)
            need(not list(root.iterdir()),"altered proposed plan partially staged")
            refusals.append(name)
        good=enc(candidate);orig.write_bytes(good)
        need(call("preview",planned,extra=("--compare-plan",str(orig)))==call("preview",planned),"exact compare failed")
        atom_notes["only_one_archive_never_extracted"]=True
        atom_notes["fallback_is_reviewed_reference_not_a_write"]=True
    need(before==[witness_tree(p) for p in inputs],"input inode/byte/mode census changed")
    out={"schema":"orom.lr101.overlay-consumer-cross-peer/1",
         "artifact_sha256":FROZEN,"verified_lifecycles":replay,"independent_additional_refusals":refusals,
         "owned_scratch_directory_observations":did_trace,"upstream_input_census_preserved":True,
         "boundaries":atom_notes,
         "scope":"No activation, deployment, build, runtime, site or device authority. Portable static receipts only."}
    sys.stdout.buffer.write(enc(out))


if __name__=="__main__":
    main()
