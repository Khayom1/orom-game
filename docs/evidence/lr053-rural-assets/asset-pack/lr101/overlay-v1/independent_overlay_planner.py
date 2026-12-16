#!/usr/bin/env python3
"""Independent black-box planner audit. This never imports the planner or separate consumer."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
import hashlib
from itertools import product
import json
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile

EXPECTED = {
    "README.md":"c864970f83aef03d3174d757c8edd44170240009cf90547022a62e608865fdcd",
    "overlay.lock.json":"f4d2f3cdf57539071611ebedfccbb7d8e8fed97427fc0348edacfd90c0d61008",
    "overlay.py":"26fdeaa160061ad64de1d4ef80ebaf53828f176218ab74226f54dfe0d26f052b",
    "replay.json":"e48a89026f7e1a1343530b096c1f0eccf0dafdc3a43bd53f8e6c1573f6550cdb",
    "test_overlay.py":"c0f843a8642686d53dab044347eb9f47ab84055a865aeb95de433a3d15285431",
}
RELEASES = {
    "clinic_porch": {
        "commit": "04ad5381a6babcd1660f4a0ce921ead7d085ff93",
        "top_tree": "67f36442bdb0f76f4b7b6f4cb87914c088ab236c",
        "parent": "8e6b7fefacc2710a685c742ac873347f978f840e",
        "folder": "docs/evidence/lr053-rural-assets/asset-pack/lr087/clinic-porch-v2",
        "subtree": "52de4ab477da214af8c76b934d1cbdb4aecf383d",
        "files": 6,
        "bytes": 51935
    },
    "school_lod": {
        "commit": "2cc0f4639cb2e38fb409dfc33747c1585887bdb1",
        "top_tree": "8b024c9b2cd55208bf06b9ff8be2e24e38c0ef89",
        "parent": "8c710e18bc76e46c8f5ec870778329f44d858be9",
        "folder": "docs/evidence/lr053-rural-assets/asset-pack/lr087/school-lod-v1",
        "subtree": "181b4e5eda0555d4322e1bb4870622bad9fc78bd",
        "files": 6,
        "bytes": 69447
    },
    "shop_edges": {
        "commit": "73964ecaa1b61e0b455eb97cdecd1f9ba12c5100",
        "top_tree": "f17b8ef30128209fa86bd1b57dd452f71a451a94",
        "parent": "87ceda1d0357d6167d7c74414710edcebabc0fbc",
        "folder": "docs/evidence/lr053-rural-assets/asset-pack/lr087/shop-edges-v1",
        "subtree": "23d810d00e63c4b0caa0628cf5a1a6563f80931d",
        "files": 7,
        "bytes": 95381
    },
    "civic_visual": {
        "commit": "9cf0e32eb8248aca0c8b9787cc40c34b514e4511",
        "top_tree": "1921492795c4a3043db65d792a959bfdd73cf383",
        "parent": "2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b",
        "folder": "docs/evidence/lr053-rural-assets/asset-pack/lr087/civic-visual-v1",
        "subtree": "04800ea8c731b2347c2357633e520c676cb693ff",
        "files": 9,
        "bytes": 130303
    },
    "house_transport": {
        "commit": "b5a09666331acedc5c156273c289c3320ab1b239",
        "top_tree": "df21a3e5d3b96712df0dbd438a65dafd77f39313",
        "parent": "e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea",
        "folder": "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1",
        "subtree": "385c3864bf6b87a261cde597ea91007a3ca53e0c",
        "files": 11,
        "bytes": 137238
    },
    "du_mat": {
        "commit": "d67bc39369146c246ac293c4ca9152c96cf86fb7",
        "top_tree": "254850feff306550ba32b314dec608a3c442cf87",
        "parent": "e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea",
        "folder": "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-mat-v3",
        "subtree": "84cde8dfa2d072ad26368599df2e357d647602f0",
        "files": 9,
        "bytes": 282788
    },
    "materializer": {
        "commit": "b07e2056efbec859b2d14ca28d576ab3c528f9bf",
        "top_tree": "d4af79f59fbff535bc856eb6411ed6f0b54ff7d0",
        "parent": "87ceda1d0357d6167d7c74414710edcebabc0fbc",
        "folder": "docs/evidence/lr053-rural-assets/asset-pack/lr097/consumer-v1",
        "subtree": "eaed0e47d34d79388126680f9d84bad33071acfc",
        "files": 7,
        "bytes": 91518
    },
    "catalog": {
        "commit": "87ceda1d0357d6167d7c74414710edcebabc0fbc",
        "top_tree": "b979a55c1a1edd11e19c80fd77bc385b0097960b",
        "parent": "bb500a5ffd037e75d6883c19f6e38558999f7bb0",
        "folder": "docs/evidence/lr053-rural-assets/asset-pack/lr092-catalog-v2",
        "subtree": "8f75a0520a48c1aaa15b818eeff4dda9cb274387",
        "files": 7,
        "bytes": 155126
    }
}
REMOTE_COMPANION_DIGEST = "79b634d0d8058653c7cdedbdcb8013cd339008fd151f412e6cf2743dbb0d4c3c"
HOLDS = {"legacy_siting","mobile","native","packaging","release","school_forecourt",
         "clinic_site_join","shop_site_joins","source_view_native"}
IDS = ("clinic-porch-v2","school-lod-v1","shop-edges-v1","civic-visual-v1","house-transport-entry-v2",
       "house-transport-stock-v1","materializer-v1","du-mat-v3")
ROLES = {
    "clinic-porch-v2":{"clinic.fixed_proxy_contract"},
    "school-lod-v1":{"school.lod_policy"},
    "shop-edges-v1":{"general.support_additions","grocery.support_additions"},
    "du-mat-v3":{"du_hujra.near","du_hujra.matched_selector","du_hujra.overhead_contract"},
}
COVER = ("b402a920d00f62de5029602d6838eff4b93b6097","ab4adf8eda62fb51d43d907b801464003f9a930b")


def need(ok,reason):
    if not ok:
        raise ValueError(reason)


def object_id(kind,raw):
    return hashlib.sha1(f"{kind} {len(raw)}\0".encode()+raw).hexdigest()


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def canonical(obj):
    return (json.dumps(obj,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False)+"\n").encode()


def snapshot(folder):
    data={}
    for f in folder.rglob("*"):
        s=f.lstat()
        p=f.relative_to(folder).as_posix()
        if stat.S_ISDIR(s.st_mode):
            data[p]=("dir",s.st_mode,s.st_ino,s.st_mtime_ns)
        else:
            need(stat.S_ISREG(s.st_mode) and not s.st_mode&0o111,"unsafe fixture")
            data[p]=(sha(f.read_bytes()),s.st_mode,s.st_ino,s.st_mtime_ns)
    return data


def git_subtree(root):
    entries=[]
    for item in root.iterdir():
        name=item.name.encode()
        if item.is_dir() and not item.is_symlink():
            entries.append((name+b"/",b"40000 "+name+b"\0"+bytes.fromhex(git_subtree(item))))
        else:
            need(item.is_file() and not item.is_symlink() and not item.stat().st_mode&0o111,"wrong Git tree mode")
            entries.append((name,b"100644 "+name+b"\0"+bytes.fromhex(object_id("blob",item.read_bytes()))))
    return object_id("tree",b"".join(v for _,v in sorted(entries)))


def provenance(o, lock):
    files={}
    for name,r in lock["releases"].items():
        exp=RELEASES[name]
        need((r["commit"],r["tree"],r["parent"],len(r["files"]))==
             (exp["commit"],exp["top_tree"],exp["parent"],exp["files"]),"wrong publication chain")
        root=o.bundle/"sources"/exp["folder"]
        need(git_subtree(root)==exp["subtree"] and
             sum((o.bundle/"sources"/k).stat().st_size for k in r["files"])==exp["bytes"],
             "wrong exact published subtree")
        for k,v in r["files"].items():
            need(k.startswith(exp["folder"]+"/") and "sources/"+k not in files,"unexpected release path")
            files["sources/"+k]=v
    companions=[]
    for p,x in sorted(lock["dependency_files"].items()):
        need("sources/"+p not in files,"overlapping matched dependency")
        files["sources/"+p]=x
        companions.append([p,x["git_blob"],x["bytes"]])
    need(len(companions)==42 and sha(json.dumps(companions,ensure_ascii=False,separators=(",",":")).encode())
         ==REMOTE_COMPANION_DIGEST,"published dependency list drift")
    for tag,pin in lock["anchors"].items():
        files[pin["bundle_path"]]=pin
    need(set(files)=={p.relative_to(o.bundle).as_posix() for p in o.bundle.rglob("*") if p.is_file()},
         "unregistered fixture path")
    total=0
    for p,row in files.items():
        b=(o.bundle/p).read_bytes()
        need((row["mode"],row["bytes"],row["git_blob"],row["sha256"])==
             ("100644",len(b),object_id("blob",b),sha(b)),"mismatched exact data: "+p)
        total+=len(b)
    need((len(files),total)==(109,4387660),"incomplete fixture")
    return total


def cli(o,ids,*,expected=0,options=(),bundle=None):
    args=[sys.executable,"-IOB",str(o.planner/"overlay.py"),"--bundle",str(bundle or o.bundle),*map(str,options)]
    for k in ids:
        args.extend(("--select",k))
    p=subprocess.run(args,capture_output=True,timeout=20)
    need(p.returncode==expected,f"{ids!r} expected {expected}, got {p.returncode}: {p.stderr[:200]!r}")
    if expected==1:
        need(not p.stdout and p.stderr.startswith(b"OVERLAY_REFUSED:"),"not a clean planner refusal")
    return p.stdout


def proof(output,ids):
    x=json.loads(output)
    chosen=set(ids)
    bind,e=x["binding_operations"],x["evidence_operations"]
    need(x["schema"]=="orom.j2.post-lr097-opt-in-plan/1" and x["owner_cut"]==COVER[0]
         and x["ledger_cut"]==COVER[1] and canonical(x)==output,"wrong dated plan")
    need(set(x["selected_ids"])==chosen and len(x["selected_ids"])==len(ids)
         and set(bind)==chosen&ROLES.keys() and set(e)==chosen-ROLES.keys(),"choice resulted in partial selection")
    need(x["activation_permitted"] is x["placement_authorized"] is x["release_authorized"] is x["apk_authorized"] is False
         and x["native_acceptance"]==x["device_acceptance"]=="UNVERIFIED","invented native or APK authority")
    need(set(x["hold_states"])==HOLDS and all(h["status"]=="HOLD" for h in x["hold_states"].values()),
         "dropped hold")
    need(all(op["native_authority"] is False and op["roles"] for op in (*bind.values(),*e.values()))
         and all(set(v["roles"])==ROLES[k] for k,v in bind.items()),"partial or promoted role")
    if "du-mat-v3" in bind:
        need(bind["du-mat-v3"]["requires_selection"]==["materializer-v1"] and
             {r["repo_path"].split("/")[-1] for r in bind["du-mat-v3"]["roles"].values()}
             =={"du_hujra_mat_near_indexed.glb","mat-contract-v3.json"},"mat mixed with previous near or collider")
    return x


def valid(ids):
    a,b,c,d,entry,stock,consumer,mat=(k in ids for k in IDS)
    return not (entry and stock) and (not mat or (consumer and not entry and not stock))


def compare_mutations(o,tmp,base,x):
    chosen=x["selected_ids"]
    affected=["binding_operations","du-mat-v3","roles"]
    edits=[
        ("promoted activation",["activation_permitted"],True),
        ("APK claim",["apk_authorized"],1),
        ("unverified device promoted",["device_acceptance"],"PASS"),
        ("drop mobile hold",["hold_states","mobile"],Ellipsis),
        ("omit one selected ID",["selected_ids"],chosen[:-1]),
        ("mat old declared dependency",["binding_operations","du-mat-v3","requires_selection"],[]),
        ("copy prior selector into current role",affected+["du_hujra.matched_selector"],
          x["binding_operations"]["du-mat-v3"]["requires"]["du_hujra.selected_recipe"]),
        ("cache old collision into mat",affected+["du_hujra.overhead_contract"],
          x["binding_operations"]["du-mat-v3"]["requires"]["du_hujra.overhead"]),
        ("partial native replacement",["binding_operations","shop-edges-v1","roles","grocery.support_additions"],Ellipsis),
        ("fake custodian control",["hold_states","release","owner"],"J1"),
    ]
    dest=tmp/"comparison.json"
    negatives=[]
    dest.write_bytes(base)
    cli(o,chosen,options=("--compare",dest))
    for label,path,val in edits:
        wrong=canonical(_copy_replace(x,path,val))
        need(wrong!=base,"inert mutation")
        dest.write_bytes(wrong)
        cli(o,chosen,options=("--compare",dest),expected=1)
        negatives.append(label)
    for name,raw in (
        ("nested duplicate JSON",b'{"binding_operations":{"clinic":1,"clinic":2}}\n'),
        ("duplicate privileged field",b'{"activation_permitted":true,'+base[1:]),
        ("nonfinite bytes",b'{"verified_input_bytes":Infinity}\n'),
        ("truncated receipt",base[:-2]),
    ):
        dest.write_bytes(raw)
        cli(o,chosen,options=("--compare",dest),expected=1)
        negatives.append(name)
    copy=tmp/"exact-bundle-copy"
    shutil.copytree(o.bundle,copy)
    for label,path in (
        ("missing ownership ledger","ledger/owner.md"),
        ("missing anchor hash","anchors/materializer-default.json"),
        ("missing optional collision source",next(p.relative_to(o.bundle).as_posix() for p in o.bundle.rglob("mat-contract-v3.json"))),
    ):
        q=copy/path
        b=q.read_bytes()
        q.unlink()
        cli(o,chosen,bundle=copy,expected=1)
        q.write_bytes(b)
        negatives.append(label)
    q=copy/"sources"/"unknown-input.json"
    q.write_bytes(b'{"unverified":"not a source"}')
    cli(o,chosen,bundle=copy,expected=1)
    negatives.append("extra unregistered bundle input")
    return negatives


def _copy_replace(x,path,val):
    z=deepcopy(x)
    p=z
    for k in path[:-1]:
        p=p[k]
    if val is Ellipsis:
        del p[path[-1]]
    else:
        p[path[-1]]=val
    return z


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("planner","bundle","scratch"):
        p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args()
    for k in ("planner","bundle","scratch"):
        setattr(a,k,getattr(a,k).resolve(strict=True))
    need(not any(a.scratch.is_relative_to(f) or f.is_relative_to(a.scratch) for f in (a.planner,a.bundle)) and
         stat.S_IMODE(a.scratch.stat().st_mode)==0o700,"isolated private peer scratch required")
    need({p.name:sha(p.read_bytes()) for p in a.planner.iterdir() if p.is_file()}==EXPECTED,
         "not exact planner release")
    before=(snapshot(a.planner),snapshot(a.bundle))
    lock=json.loads((a.planner/"overlay.lock.json").read_bytes())
    n=provenance(a,lock)
    official=json.loads((a.planner/"replay.json").read_bytes())["positive_receipts"]
    replay={}
    for name,r in official.items():
        ids=r["selected_ids"]
        full=cli(a,ids)
        need(sha(full)==r["sha256"] and full==cli(a,list(reversed(ids)),expected=2,options=("--integration",)),
             "nondeterministic plan or missing integration refusal")
        proof(full,ids)
        replay[name]=sha(full)
    def case(bits):
        selection=[k for k,i in zip(IDS,bits) if i]
        permitted=valid(selection)
        x=cli(a,selection,expected=0 if permitted else 1)
        if permitted:
            proof(x,selection)
        return permitted
    with ThreadPoolExecutor(max_workers=4) as pool:
        states=list(pool.map(case,product((False,True),repeat=len(IDS))))
    need(len(states)==256 and sum(states)==112,"bad full CLI lattice")
    for q in ((IDS[0],IDS[0]),("unknown",),("",)):
        cli(a,q,expected=1)
    with tempfile.TemporaryDirectory(dir=a.scratch,prefix="planner-peer-") as dir:
        full=cli(a,official["du_mat_local"]["selected_ids"])
        extra=compare_mutations(a,Path(dir),full,json.loads(full))
    need(before==(snapshot(a.planner),snapshot(a.bundle)),"planner or bundle mutated")
    result={"scope":"standalone read-only planner only; not the consumer or native acceptance",
            "upstream_git_subtrees":RELEASES,"verified_files":109,"verified_bytes":n,
            "source_inventory_unchanged":True,"dependency_inventory_sha256":REMOTE_COMPANION_DIGEST,
            "exact_replays":replay,"independent_cli_selection_lattice":{"allowed":112,"refused":144,"total":256},
            "additional_graph_and_source_refusals":extra+["duplicate ID","unknown ID","empty ID"],
            "all_nine_holds_preserved":True}
    sys.stdout.buffer.write(canonical(result))


if __name__=="__main__":
    main()
