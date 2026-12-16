#!/usr/bin/env python3
"""Peer acceptance for the sealed LR-097 local source handoff (Linux; Python audit + actual no-replace boundary)."""
import argparse
from collections import Counter
import errno
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import runpy
import stat
import subprocess
import sys
import tempfile

CATALOG_COMMIT = "87ceda1d0357d6167d7c74414710edcebabc0fbc"
MAT_COMMIT = "d67bc39369146c246ac293c4ca9152c96cf86fb7"
BASE_COMMIT = "bb500a5ffd037e75d6883c19f6e38558999f7bb0"
COMPILED = "88d1c004665140eb3b83123af35b7f825b796edd6463a7bbf7c1ff97919b6f45"
CATALOG_SUBTREE = "8f75a0520a48c1aaa15b818eeff4dda9cb274387"
MAT_SUBTREE = "84cde8dfa2d072ad26368599df2e357d647602f0"
BASE_SUBTREE = "ac9343593a5fd6ac7890b8e1da96b589939626db"
A = "assets/rural/reference_pack_lr053/"
P = "docs/evidence/lr053-rural-assets/asset-pack/"
MAT = P+"lr087/houses-entry-mat-v3/"
REQUIRED = {"du_hujra","gil_i_safed","havlii_bogh","general","grocery","visitor-office","clinic","school"}
HOLDS = {"legacy_siting","mobile","native","packaging","release","school_forecourt"}
EXPECTED = {
    "default": (225,8575134,"a2f83f73e2c1be7aa909f43d581210314f4bc21b977dcd677f01fbceb8d6c9f9"),
    "mat": (227,8594594,"0e9c00a87ef2d556202093d0dd350db528f777731deb474150c114e1b2d2762b"),
}


def need(ok,msg):
    if not ok:
        raise ValueError(msg)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def blob(b):
    return hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()


def tree(p):
    ents=[]
    for f in p.iterdir():
        s=f.lstat().st_mode
        name=f.name.encode()
        if stat.S_ISDIR(s):
            ents.append((name+b"/",b"40000 "+name+b"\0"+bytes.fromhex(tree(f))))
        else:
            need(stat.S_ISREG(s) and not s&0o111,"unexpected upstream file type")
            ents.append((name,b"100644 "+name+b"\0"+bytes.fromhex(blob(f.read_bytes()))))
    b=b"".join(e[1] for e in sorted(ents))
    return hashlib.sha1(f"tree {len(b)}\0".encode()+b).hexdigest()


def signatures(p,with_inode=False):
    # A byte + mode census independently detects collateral changes or alias paths.
    out={}
    for f in (p,*p.rglob("*")):
        s=f.lstat()
        name=f.relative_to(p).as_posix()
        sig=[stat.S_IMODE(s.st_mode)]
        if stat.S_ISDIR(s.st_mode):
            sig.append("dir")
        elif stat.S_ISREG(s.st_mode):
            sig.extend((s.st_size,s.st_nlink,sha(f.read_bytes())))
        elif stat.S_ISLNK(s.st_mode):
            sig.append(os.readlink(f))
        else:
            raise ValueError("unsupported input: "+name)
        if with_inode:
            sig.extend((s.st_ino,s.st_mtime_ns,s.st_ctime_ns))
        out[name]=sig
    return out


def posix_path(text):
    p=PurePosixPath(text)
    need(not p.is_absolute() and p.as_posix()==text and not set(p.parts)&{"..",".git",".github",".godot"},
         "unexpected deliverable path")
    return p


def selected_paths(receipt):
    wanted=set()
    def rec(doc):
        if isinstance(doc,dict):
            if set(doc) in ({"file"},{"file","json_pointer"}):
                wanted.add(doc["file"])
            else:
                for k in doc.values():
                    rec(k)
        elif isinstance(doc,list):
            for k in doc:
                rec(k)
    rec(receipt["buildings"])
    rec(receipt["foundation"])
    return wanted


def payload_source(option,reason):
    if reason.startswith(MAT):
        return option.mat / Path(reason).name
    return option.bundle/reason


def receipt_check(opts,profile,raw):
    n,total,want=EXPECTED[profile]
    need(sha(raw)==want,"different acceptance receipt")
    d=json.loads(raw)
    entries=d["payload_files"]
    need(n==d["payload_file_count"]==len(entries) and total==d["payload_bytes"]==sum(v["bytes"] for v in entries.values())
         and places_tree(d) and set(entries)==selected_paths(d),"partial role mapping")
    need(set(d["buildings"])==REQUIRED and d["foundation"]["pair_count"]==69 and
         len(d["foundation"]["near_far_pairs"])==69 and len(d["foundation"]["base_material_triplets"])==8,
         "profile lost required asset roles")
    need(d["catalog_commit"]==CATALOG_COMMIT and d["compiled_catalog_sha256"]==COMPILED
         and d["verified_catalog_source_files"]==497 and d["verified_catalog_source_bytes"]==22253972
         and not (set(HOLDS)^set(d["remaining_acceptance_holds"])) and len(d["legacy_restrictions"])==5,
         "source or safety boundary altered")
    optional=d["optional_du_mat"]
    need(optional["selected"] is (profile=="mat") and optional["commit"]==(MAT_COMMIT if profile=="mat" else None)
         and d["verified_optional_input_files"]==(9 if profile=="mat" else 0),"implicit mat opt-in")
    for path,item in entries.items():
        posix_path(path)
        s=item["source_path"]
        need(path=="payload/"+s and s.startswith((A,P)) and Path(path).suffix in (".glb",".json",".png",".md",".txt"),
             "nonasset staged")
        b=payload_source(opts,s).read_bytes()
        need(sha(b)==item["sha256"] and blob(b)==item["git_blob"] and len(b)==item["bytes"],"wrong staged bytes")
    defer=d["foundation"]["deferred_assets_by_source_path"]
    held={A+stem+lod+".glb" for stem in ("apricot","lr061/orchard/bank_willow") for lod in ("_near","_far")}
    need(all(defer[p]=="SITING_HOLD_DEFERRED" and ("payload/"+p) not in entries for p in held),
         "legacy siting bypass")
    return d


def places_tree(r):
    return (r["native_acceptance"]==r["device_acceptance"]=="UNVERIFIED" and r["game_integration"]=="HOLD"
            and r["source_acceptance"]=="EXACT_STATIC_SOURCE_ONLY" and
            r["placement_authorized"] is r["release_authorized"] is r["apk_authorized"] is False)


def comparing_profiles(a,b):
    need(a["foundation"]==b["foundation"] and a["remaining_acceptance_holds"]==b["remaining_acceptance_holds"]
         and a["legacy_restrictions"]==b["legacy_restrictions"],"optional arts reset holds")
    need({k for k in REQUIRED if a["buildings"][k]!=b["buildings"][k]}=={"du_hujra"},
         "optional arts leaked into another building")
    p,q=(r["buildings"]["du_hujra"]["roles"] for r in (a,b))
    changed={k for k in set(p)|set(q) if p.get(k)!=q.get(k)}
    need(changed=={"near","matched_selector","overhead_contract","local_visual_evidence"},
         "partial or over-broad optional recipe")
    for k in ("near","matched_selector","overhead_contract"):
        need(not p[k]["file"].startswith("payload/"+MAT) and q[k]["file"].startswith("payload/"+MAT),
             "stale selector mixed with corrected art")
    payload_a,payload_b=a["payload_files"],b["payload_files"]
    only_a=set(payload_a)-set(payload_b)
    only_b=set(payload_b)-set(payload_a)
    need(only_a=={p["near"]["file"]} and only_b=={q[k]["file"] for k in changed}
         and all(payload_a[k]==payload_b[k] for k in set(payload_a)&set(payload_b)),
         "unexpected files switched in opt-in")
    return sorted(only_a),sorted(only_b)

CONSUMER_SHA = {
    "README.md": "949ee66886bcfc2d98c450a995e0976aa20a49b93330f0d90ddc00032a0709e2",
    "materialize.py": "fcdb2a868ba293cd492f019eeb9f0efe6557cd21391d8945d20473a28aa128ac",
    "replay.json": "aedfee3a7bb3b00c997ce7f2dc33ece3b8f03f213345e2a896fbfe835ff4bc88",
    "test_materialize.py": "b6d3f009165b41fa88c7cb059f2705f58f34e9aad8d2a380560faffabc746bf8",
    "upstream.lock.json": "86396584763089fe33ed856d147114f501879981ffaf6ba3bf0a6db6b4c31341"
}


def audit_worker(entry,work,args):
    # Audit Python filesystem effects before they happen and observe the actual
    # pinned function call that commits the Linux no-replace rename. No ptrace.
    work=Path(work)
    audited=Counter()
    moves=[]
    writes=[]
    executable=[]
    mutating={"os.mkdir","os.rmdir","os.remove","os.chmod","os.chown","os.truncate",
              "os.rename","os.symlink","os.link","os.utime","os.mknod","os.mkfifo"}
    def allow(path,event,dir_fd=None):
        if isinstance(path,int):
            path=os.readlink("/proc/self/fd/"+str(path))
            if event=="open" and path.startswith("pipe:[") and path.endswith("]"):
                return   # anonymous CLI/subprocess stdout/stdin, not a filesystem write
        p=Path(os.fsdecode(path))
        if not p.is_absolute() and dir_fd is not None and dir_fd>=0:
            p=Path(os.readlink("/proc/self/fd/"+str(dir_fd)))/p
        q=p.resolve()
        need(q.is_relative_to(work) and q!=work, f"{event} outside isolated scratch: {q}")
        audited[event]+=1
        writes.append(q)
    def enforce(event,args):
        if event=="open":
            flags=args[2]
            if flags&(os.O_WRONLY|os.O_RDWR|os.O_CREAT|os.O_TRUNC|os.O_APPEND):
                allow(args[0],event)
        elif event in {"os.rename","os.link","os.symlink"}:
            for i in (0,1):
                allow(args[i],event,args[2+i] if len(args)>3 else None)
        elif event in mutating:
            allow(args[0],event,args[-1] if len(args)>1 and isinstance(args[-1],int) and args[-1]>=0 else None)
        elif event=="subprocess.Popen":
            need(Path(args[0]).name=="git" and args[1][-2:]==["cat-file","--batch"],
                 "unexpected subprocess")
            executable.append("git cat-file --batch")
        elif event.startswith("socket."):
            raise ValueError("standalone source mode attempted network operation")
    sys.addaudithook(enforce)
    api=runpy.run_path(entry)
    context=api["cli"].__globals__
    native=context["rename_once"]
    def transaction(src,dst):
        allow(src,"observed.rename.source")
        allow(dst,"observed.rename.destination")
        final=work/"source-handoff"
        a,b=src.name,dst.name
        stage=b=="source-handoff" and a.startswith(".orom-stage-")
        retire=a=="source-handoff" and b.startswith(".orom-retired-")
        need(stage or retire,"wrong rename boundary")
        expected=EXPECTED["mat" if "--opt-in-du-mat" in args else "default"][0]+1
        st=signatures(src)
        need(len([v for v in st.values() if v[1]!="dir"])==expected,
             "partial snapshot at rename boundary")
        need(not dst.exists() and (not final.exists() if stage else final.exists()),
             "unsafe destination or live symlink")
        native(src,dst)
        need(not src.exists() and dst.is_dir() and signatures(dst)==st,"rename did not move one exact snapshot")
        moves.append("stage" if stage else "rollback")
    context["rename_once"]=transaction
    phase=args[0]
    status=api["cli"](args)
    if status==0:
        need(moves==([phase] if phase in ("stage","rollback") else []),"unexpected atomic boundary")
        if phase in ("dry-run","verify"):
            need(not writes,"read-only operation wrote files")
        if phase=="stage":
            need(not any(p.is_relative_to(work/"source-handoff") for p in writes[:-2]),
                 "direct write to live handoff")
        r={"observed_atomic_boundaries":len(moves),"python_fs_mutations":dict(sorted(audited.items())),
           "read_only_subprocess_count":len(executable)}
        print(json.dumps(r,sort_keys=True),file=sys.stderr)
    return status


def cli(opts, operation, root, profile, mode, *, code=0, audit_results=None, extra=()):
    a=[operation,"--scratch",str(root),"--catalog",str(opts.catalog),"--base",str(opts.base)]
    a += ["--bundle",str(opts.bundle)] if mode=="bundle" else ["--git",str(opts.git)]
    if profile=="mat":
        a.append("--opt-in-du-mat")
        if mode=="bundle":
            a.extend(("--mat-source",str(opts.mat)))
    a.extend(map(str,extra))
    f=str(opts.consumer/"materialize.py")
    command=[sys.executable,"-IOB"]
    if audit_results is not None:
        command.extend([str(Path(__file__).resolve()),"--audit-worker",f,str(root)])
    else:
        command.append(f)
    p=subprocess.run([*command,*a],check=False,capture_output=True,timeout=40)
    need(p.returncode==code,f"{operation}, {profile}, {mode}: {p.returncode} != {code}: {p.stderr[:850]!r}")
    if code==1:
        need(p.stderr.startswith(b"HANDOFF_REFUSED:") and not p.stdout, "not an explicit refusal")
        return p.stderr.decode()
    if audit_results is not None:
        audit_results[operation]=json.loads(p.stderr)
    return p.stdout


def staged_check(root,raw,d):
    final=root/"source-handoff"
    need(sorted(x.name for x in root.iterdir())==["source-handoff"] and (final/"receipt.json").read_bytes()==raw,
         "wrong final tree")
    sig=signatures(final)
    wanted=set(d["payload_files"])|{"receipt.json"}
    need({k for k,s in sig.items() if s[1]!="dir"}==wanted, "extra staged entries")
    for key,s in sig.items():
        if s[1]=="dir":
            need(s==[0o700,"dir"],"unsealed directory")
        else:
            need(s[0]==0o600 and s[2]==1,"unsealed file, permissions or link")
            need(s[3]==(sha(raw) if key=="receipt.json" else d["payload_files"][key]["sha256"]),
                 "wrong sealed asset")


def empty(root):
    need(root.is_dir() and not list(root.iterdir()), "reserved scratch not restored empty")


def replay(opts,work,tmp,mode,profile):
    result={}
    captures={}
    for operation in ("dry-run","stage","verify","rollback"):
        b=cli(opts,operation,work,profile,mode,audit_results=captures)
        if operation=="dry-run":
            empty(work)
            result=receipt_check(opts,profile,b)
            canonical=b
        elif operation in ("stage","verify"):
            need(b==canonical,"dry-run/stage/verify byte mismatch")
            staged_check(work,b,result)
        else:
            rb=json.loads(b)
            need(rb["result"]=="BYTE_EXACT_HANDOFF_REMOVED" and rb["exact_receipt_sha256"]==sha(canonical)
                 and rb["restored_pre_stage_tree"]==[] and rb["optional_du_mat"] is (profile=="mat"),
                 "rollback not bound to exact plan")
            empty(work)
    return result, captures

def bad_runs(opts,tmp):
    from fcntl import flock, LOCK_EX, LOCK_NB, LOCK_UN
    sandbox=tmp/"negative"
    scratch=sandbox/"scratch"
    scratch.mkdir(mode=0o700,parents=True)
    checks=[]
    def refuse(action,root=scratch,profile="default",extra=()):
        snapshot=signatures(sandbox)
        msg=cli(opts,action,root,profile,"bundle",code=1,extra=extra)
        need(snapshot==signatures(sandbox),"refusal modified test tree")
        checks.append(msg)
    root=sandbox/"real-private-root"
    root.mkdir(mode=0o700)
    wrong=sandbox/"alias"
    wrong.symlink_to(root)
    refuse("stage",wrong)
    empty(root)
    project=sandbox/"empty-live-project"
    project.mkdir(mode=0o700)
    (project/"project.godot").write_text("standalone test marker\n")
    work=project/"out"
    work.mkdir(mode=0o700)
    refuse("stage",work)
    chmod=0o750
    scratch.chmod(chmod)
    refuse("stage")
    scratch.chmod(0o700)
    fd=os.open(scratch,os.O_DIRECTORY)
    try:
        flock(fd,LOCK_EX|LOCK_NB)
        refuse("stage")
        refuse("dry-run")
    finally:
        flock(fd,LOCK_UN)
        os.close(fd)
    # Alternate plan requires an explicit opt-in in bundle mode; no implicit switching.
    refuse("dry-run",extra=("--mat-source",opts.mat))
    refuse("dry-run",extra=("--opt-in-du-mat",))
    cli(opts,"stage",scratch,"mat","bundle")
    refuse("stage")
    refuse("verify")
    refuse("rollback")
    final=scratch/"source-handoff"
    r=json.loads((final/"receipt.json").read_bytes())
    f=final/r["buildings"]["du_hujra"]["roles"]["near"]["file"]
    stock=opts.bundle/P/"lr087/houses-entry-index-v2/du_hujra_entry_near_indexed.glb"
    old=f.read_bytes()
    alt=stock.read_bytes()
    need(len(old)==len(alt) and old!=alt,"not equal-length wrong near")
    f.write_bytes(alt)
    refuse("verify",profile="mat")
    refuse("rollback",profile="mat")
    f.write_bytes(old)
    sentinel=sandbox/"outside-scratch.bin"
    sentinel.write_bytes(old)
    f.unlink()
    f.hardlink_to(sentinel)
    refuse("rollback",profile="mat")
    need(sentinel.read_bytes()==old and sentinel.stat().st_nlink==2,"alias deletion")
    f.unlink()
    f.write_bytes(old)
    f.chmod(0o600)
    extra=final/"unregistered-empty-folder"
    extra.mkdir(mode=0o700)
    refuse("rollback",profile="mat")
    extra.rmdir()
    cli(opts,"rollback",scratch,"mat","bundle")
    empty(scratch)
    unchanged=cli(opts,"dry-run",scratch,"default","bundle")
    need(sha(unchanged)==EXPECTED["default"][2],"optional profile persisted")
    # Disposable fault injection checks cleanup just before the rename. No changes to
    # author code, built-in rename, source store, or any input outside this scratch tree.
    v=runpy.run_path(str(opts.consumer/"materialize.py"))
    class LocalSource:
        def foreign_roots(self):
            return [opts.consumer,opts.catalog,opts.base,opts.bundle,opts.mat,opts.git]
    class MinimalPlan:
        source=LocalSource()
        records={"payload/unit.txt":b"sealed unit", "receipt.json": b"sealed unit receipt"}
        receipt_bytes=records["receipt.json"]
    actual=v["operate"].__globals__["rename_once"]
    def block_transaction(a,b):
        raise OSError(errno.EIO,"synthetic refusal before rename")
    v["operate"].__globals__["rename_once"]=block_transaction
    try:
        try:
            v["operate"]("stage",scratch,MinimalPlan())
        except OSError as e:
            need(e.errno==errno.EIO,"wrong simulated failure")
        else:
            raise ValueError("simulated stage returned success")
        empty(scratch)
    finally:
        v["operate"].__globals__["rename_once"]=actual
    checks.append("private staged objects cleaned after injected atomic-rename failure")
    return len(checks)


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    for name in ("consumer","base","catalog","bundle","git","mat","scratch"):
        ap.add_argument("--"+name,type=Path,required=True)
    opts=ap.parse_args()
    for k,v in vars(opts).items():
        if isinstance(v,Path):
            need(v.resolve(strict=True).is_dir(),"missing directory")
            setattr(opts,k,v.resolve())
    verify_set={p.name:sha(p.read_bytes()) for p in opts.consumer.iterdir() if p.is_file() and not p.is_symlink()}
    need(verify_set==CONSUMER_SHA and len(list(opts.consumer.iterdir()))==5,"consumer freeze drift")
    cp,bp,mp=(tree(f) for f in (opts.catalog,opts.base,opts.mat))
    need((cp,bp,mp)==(CATALOG_SUBTREE,BASE_SUBTREE,MAT_SUBTREE),"not exact published input Git trees")
    guards=(opts.consumer,opts.base,opts.catalog,opts.bundle,opts.git,opts.mat)
    need(not any(opts.scratch==p or opts.scratch.is_relative_to(p) or p.is_relative_to(opts.scratch) for p in guards),
         "review root overlaps an immutable input")
    before=[signatures(p,True) for p in guards]
    runs = {}
    outs = {}
    with tempfile.TemporaryDirectory(dir=opts.scratch,prefix="handoff-peer-") as t:
        tmp=Path(t)
        (tmp/"work").mkdir(mode=0o700)
        for mode,profile in ((m,p) for m in ("bundle","git") for p in EXPECTED):
            value, footprint=replay(opts,tmp/"work",tmp,mode,profile)
            need(profile not in outs or outs[profile]==value,"modes disagree")
            outs[profile]=value
            runs[mode+"_"+profile]=footprint
        a,b=comparing_profiles(outs["default"],outs["mat"])
        stops=bad_runs(opts,tmp)
    after=[signatures(p,True) for p in guards]
    need(before==after,"source tree or pinned release changed")
    print(json.dumps({"scope":"sealed source-only lifecycle; trusted stationary private scratch; not crash-recovery or gameplay",
                      "catalog_tree":cp,"base_tree":bp,"mat_tree":mp,"verified_catalog_commit":CATALOG_COMMIT,
                      "pinned_input_modes_inodes_and_bytes_unchanged":True,
                      "same_compiled_plan_sha256":COMPILED,"raw_receipts":EXPECTED,"legacy_pairs":69,
                      "materials":8,"four_variant_mode_lifecycles":runs,"independent_refusals":stops,
                      "unique_default_only":a,"unique_opt_in_only":b,"remaining_holds":sorted(HOLDS)},
                     sort_keys=True,indent=2))


if __name__=="__main__":
    if len(sys.argv)>1 and sys.argv[1]=="--audit-worker":
        raise SystemExit(audit_worker(sys.argv[2],sys.argv[3],sys.argv[4:]))
    main()
