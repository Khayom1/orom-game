#!/usr/bin/env python3
"""Build or check the exact isolated LR-103 LAN source tree without running the engine."""
import argparse, hashlib, json, os, re, stat, subprocess, sys, unicodedata
from pathlib import Path, PurePosixPath

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
BASE_PARENT="1b0cf1f72ecc85d584c7ae139f794431363768fb"
BASE_TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
LAN="8ed819de6afc63da540a7e416cab421b20fa8bd9"
LAN_TREE="829f5415b416c34a9a2f9b8ed1e8e868cadfe4c8"
HARNESS="2a4186119f045fd797907b59ae5c0ef4f212a2fe"
HARNESS_TREE="b09f51feebc548b1e3ca7ab876f231feac6e2edb"
CASE="lan-single-process-full-v1"
QA="qa/lr103_lan_native_fixture.gd"
ASSETS=221
BASE_FILES=812
BASE_BYTES=23_566_620
ADDITIONS={
 "game/lr099/lan_beacon.gd":("lan",5647,"ce7ecb965967d4a7d5b9c5f9c5337caceb30b463","9110a82c3ce82ac3b874d45d5e7ccf358f67f59d297d2d0e39fd3b66b22fda32"),
 "game/lr099/lan_group_session.gd":("lan",22642,"4d484ee88ebb160256625dde44cc3e9b4db800da","2ed9bea347e782d2489d6d66cb9dd627f957f2bc290fa1b0ec66267242192a27"),
 "game/lr099/lan_lobby_policy.gd":("lan",7562,"61016a867ceecfedef190f944a4a1f78c403a4be","284d61d6e85075838ab82825f9e486eff3cc55b3d14ac09073da20f4842e17fa"),
 QA:("harness",19013,"5844138fe4d130e10b02327c83c4184ea1b3c14c","4e1386e661244404d7d279daafa7820f9ffa13b2ce1ac32bc104048640cc92c9"),
}
CONTRACT_PIN=(3726,"16db5a17fa505d3796d1dbdb4f24cb648abe6139","b424068e03bd2777af5fb72fb9c7a92b86bf73070a7db81a7b41f21ea8c3baf8")
AUTHORED_RECEIPT_PIN=(1750,"f8e9be183865cf5c4cb705fe7234a3778ecf438a","280522dd66e51dc854dd70a58988ef785f5ef8c86eff7d7b30d7d2ed32d3ab96")
BASE_REPRESENTATIVES={
 "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338",
 "game/main.tscn":"4676d2643b5b667f8dfc82d6882ecb3563c3f86c",
 "game/lan_session.gd":"dbe83464b08577d99fc98d26fded8a4f2b3e10b2",
 "game/rural_layout.gd":"9365c7a890a4db64a0b497e1300f4cdf64c15c48",
 "game/shore.gd":"a3f31b3894e33cc4dcda07df1443c02481444b8b",
 "game/village_layout.gd":"51d23fb132b98c6f70a0fb399bcb321d4ed03a45",
}
META={"source-manifest.json","isolated-fixture.commit.raw","assembly-receipt.json"}
PINNED_REPLAY_TAG="OROM_LR103_LAN_NATIVE_RESULT_V1"

class Hold(ValueError):pass
def require(ok,why):
    if not ok:raise Hold(why)
def sha(b):return hashlib.sha256(b).hexdigest()
def oid_for(kind,b):return hashlib.sha1(kind.encode()+b" "+str(len(b)).encode()+b"\0"+b).hexdigest()
def canon(obj):return (json.dumps(obj,sort_keys=True,indent=2,ensure_ascii=True,allow_nan=False)+"\n").encode("ascii")
def strict_json(data):
    def unique(items):
        o={}
        for k,v in items:
            require(k not in o,"duplicate JSON field")
            o[k]=v
        return o
    def reject(x):raise Hold("nonfinite JSON")
    return json.loads(data,object_pairs_hook=unique,parse_constant=reject)
def hexwidth(v,n):return isinstance(v,str) and re.fullmatch(r"[a-f0-9]{%d}"%n,v) is not None and v!="0"*n
def path_safe(name):
    p=PurePosixPath(name)
    require(p.as_posix()==name and p.parts and not p.is_absolute() and len(p.parts)<=18 and len(name)<=260,"noncanonical relative path")
    for k in p.parts:
        require(k not in (".","..") and k.casefold() not in (".git",".godot","override.cfg") and not k.endswith(("."," ")) and
                "\\" not in k and unicodedata.normalize("NFC",k)==k and all(32<=ord(c)!=127 for c in k),"ambiguous or excluded source path")
    return p
def require_distinct_paths(paths):
    folded={}
    for name in paths:
        p=path_safe(name)
        for i in range(1,len(p.parts)+1):
            k="/".join(p.parts[:i])
            require(folded.setdefault(k.casefold(),k)==k,"case alias in source namespace")
def existing_exact(path):
    p=Path(path)
    require(p.is_absolute() and p.resolve(strict=True)==p,"relative, noncanonical or linked input")
    return p
def read_exact(root,name,limit):
    path=existing_exact(root/path_safe(name))
    require(path.is_relative_to(root),"escaped input root")
    fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC|os.O_NONBLOCK)
    with os.fdopen(fd,"rb") as f:
        a=os.fstat(f.fileno())
        require(stat.S_ISREG(a.st_mode) and a.st_nlink==1 and a.st_size<=limit,"not an isolated regular exact input")
        b=f.read(limit+1); z=os.fstat(f.fileno())
        require(len(b)==a.st_size and (a.st_ino,a.st_mtime_ns,a.st_ctime_ns)==(z.st_ino,z.st_mtime_ns,z.st_ctime_ns),
                "redirection or input changed")
    return b,a
def pin(b,expected,label):
    require((len(b),oid_for("blob",b),sha(b))==expected,"pinned dependency mismatch: "+label)
def one_git(db,*args,data=None,month=90):
    cmd=["git","--no-replace-objects","--git-dir="+str(db),"-c","protocol.allow=never","-c","core.fsmonitor=false",*args]
    env={"PATH":os.defpath,"LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,"GIT_NO_REPLACE_OBJECTS":"1",
         "GIT_NO_LAZY_FETCH":"1","GIT_TERMINAL_PROMPT":"0","GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":""}
    p=subprocess.run(cmd,input=data,env=env,capture_output=True,check=False,timeout=month)
    require(p.returncode==0,"failed local Git object read; no network fallback")
    return p.stdout
def tree_oid(records):
    require_distinct_paths(records)
    root={}
    for name,(mode,oid) in records.items():
        p=path_safe(name);d=root
        for k in p.parts[:-1]:
            d=d.setdefault(k,{})
            require(isinstance(d,dict),"leaf masks directory")
        require(p.name not in d and mode in ("100644","100755") and hexwidth(oid,40),"duplicate or invalid tree entry")
        d[p.name]=(mode,oid)
    def walk(d):
        merged=[]
        for k,v in sorted(d.items(),key=lambda p:p[0].encode()+ (b"/" if isinstance(p[1],dict) else b"")):
            mode,oid=("40000",walk(v)) if isinstance(v,dict) else v
            merged.append(mode.encode()+b" "+k.encode()+b"\0"+bytes.fromhex(oid))
        return oid_for("tree",b"".join(merged))
    return walk(root)
def base_inputs(db):
    r=existing_exact(db)
    require(r.is_dir() and one_git(r,"rev-parse","--is-bare-repository").strip()==b"true" and
            one_git(r,"rev-parse","--show-object-format").strip()==b"sha1","exact preloaded public SHA-1 bare input required")
    head=one_git(r,"cat-file","commit",BASE)
    require(oid_for("commit",head)==BASE and head.startswith(("tree "+BASE_TREE+"\nparent "+BASE_PARENT+"\n").encode()),
            "historical public commit framing differs")
    z=one_git(r,"ls-tree","-r","-z",BASE_TREE)
    require(z.endswith(b"\0"),"noncanonical Git tree listing")
    records={}
    for row in z[:-1].split(b"\0"):
        h,k=row.split(b"\t",1); mode,kind,oid=h.decode("ascii").split(" "); name=k.decode("utf-8")
        require(name not in records and kind=="blob","strict reviewed base has regular blobs only")
        records[name]=(mode,oid)
    require(len(records)==BASE_FILES and tree_oid(records)==BASE_TREE,"full 812-entry reconstructed historical tree mismatch")
    require(all(records[p][1]==v for p,v in BASE_REPRESENTATIVES.items()),"exact historical default/dependency mismatch")
    require(not (records.keys()&ADDITIONS.keys()),"no update to existing file allowed in this fixture")
    objs=sorted({pair[1] for pair in records.values()})
    raw=one_git(r,"cat-file","--batch",data=("\n".join(objs)+"\n").encode("ascii"))
    require(len(raw)<BASE_BYTES+2*1024**2,"unexpected raw source size")
    obj={};at=0
    for expected in objs:
        q=raw.index(b"\n",at); o,k,s=raw[at:q].decode("ascii").split()
        n=int(s);b=raw[q+1:q+1+n]
        require(o==expected and k=="blob" and 0<=n<=3*1024*1024 and len(b)==n and raw[q+1+n:q+2+n]==b"\n"
                and oid_for("blob",b)==o,"incomplete or altered base object")
        obj[o]=b;at=q+n+2
    require(at==len(raw),"trailing objects")
    data={name:(mode,obj[oid]) for name,(mode,oid) in records.items()}
    require(sum(len(x[1]) for x in data.values())==BASE_BYTES and sum(p.startswith("assets/") for p in data)==ASSETS,
            "exact base bytes/inventory unexpectedly differed")
    require('run/main_scene="res://game/main.tscn"' in data["project.godot"][1].decode(),"historical project default changed")
    return data,records
def published_additions(lan_root,harness_root):
    roots={k:existing_exact(v) for k,v in {"lan":lan_root,"harness":harness_root}.items()}
    require(roots["lan"].is_dir() and roots["harness"].is_dir() and roots["lan"]!=roots["harness"],"distinct authoritative source cut staging roots required")
    rs={}
    for p,x in ADDITIONS.items():
        raw,st=read_exact(roots[x[0]],p,x[1]);pin(raw,x[1:],p)
        require(not st.st_mode&0o111,"only known regular nonexecutable GDScript additive inputs")
        rs[p]=("100644",raw)
    manifest_raw,_=read_exact(roots["harness"],"launcher-case.json",CONTRACT_PIN[0]);pin(manifest_raw,CONTRACT_PIN,"published harness launcher contract")
    evidence_raw,_=read_exact(roots["harness"],"source-receipt.json",AUTHORED_RECEIPT_PIN[0]);pin(evidence_raw,AUTHORED_RECEIPT_PIN,"published harness source receipt")
    asp=strict_json(manifest_raw);ev=strict_json(evidence_raw)
    require(asp["fixture"]==CASE and asp["source"]["base_commit"]==BASE and asp["source"]["base_tree"]==BASE_TREE
            and asp["source"]["accepted_lan_commit"]==LAN and asp["argv_script"]==QA and asp["user_arguments"]==["full-v1"]
            and asp["max_transcript_bytes"]==49152 and asp["inner_budget_ms"]==65000 and asp["outer_timeout_seconds"]==85,
            "accepted fixture contract incompatible")
    require(ev["native_scenarios_observed"]==0 and not ev["godot_executed"],"source receipt cannot silently promote native")
    return rs,asp
def fresh_commit(tree):
    # This is a verifiable standard Git *object*, never a remote/ref claim.
    # Its signed-looking fields are deliberately fictional role labels, not an authentication statement.
    return (f"tree {tree}\nparent {BASE}\nauthor OROM lane fixture <fixture@orom.invalid> 1797379200 +0000\n"
            f"committer OROM lane fixture <fixture@orom.invalid> 1797379200 +0000\n\n"
            "LR-103 isolated LAN fixture source, local object only; no gameplay integration\n\n"
            f"Add exact local destinations from accepted LAN v2 {LAN}.\n"
            f"Add the exact scoped fixture from published source cut {HARNESS}.\n").encode("ascii")
def assemble_metadata(data,base_records,contract):
    tracked={};oids={}
    for p,(mode,b) in sorted(data.items()):
        tracked[p]={"bytes":len(b),"mode":mode,"sha256":sha(b)}
        oids[p]=(mode,oid_for("blob",b))
    require(len(tracked)==BASE_FILES+4 and set(oids)-set(base_records)==set(ADDITIONS)
            and all(oids[p]==rec for p,rec in base_records.items()),"unexpected overlay or base mutation")
    for p,x in contract["source"]["sealed_files"].items():
        rec=tracked[p]; require((rec["bytes"],oids[p][1],rec["sha256"])==(x["bytes"],x["git_blob"],x["sha256"]),"runtime sealed source does not match staged project")
    t=tree_oid(oids); c=fresh_commit(t);cid=oid_for("commit",c)
    mf={"schema":"orom.lr103.native-source-manifest/1","source_kind":"reviewed_reconciled_candidate",
        "commit":cid,"tracked_tree":t,"hydration_approval_sha256":None,"tracked":tracked,"hydrated":{}}
    rec={"state":"EXACT_ISOLATED_LAN_FIXTURE_SOURCE_ADMITTED_NATIVE_HELD",
         "fixture":CASE,"arguments":["full-v1"],"max_fixture_transcript_bytes":49152,"outer_timeout_seconds":85,
         "public_baseline":{"commit":BASE,"tree":BASE_TREE,"parent":BASE_PARENT,"entries":BASE_FILES,
                             "bytes":BASE_BYTES,"asset_entries":ASSETS,"all_base_files_byte_exact":True},
         "exact_overlay_cuts":{"lan_commit":LAN,"lan_tree":LAN_TREE,"harness_commit":HARNESS,"harness_tree":HARNESS_TREE},
         "local_fixture_object":{"commit":cid,"tree":t,"parent":BASE,"commit_raw_sha256":sha(c),"remote_or_ref_written":False},
         "source_manifest_sha256":sha(canon(mf)),"launch_contract_sha256":CONTRACT_PIN[2],
         "added_exact_paths":{p:{"mode":oids[p][0],"git_blob":oids[p][1],**tracked[p]} for p in sorted(ADDITIONS)},
         "staged_paths":len(tracked),"staged_bytes":sum(a["bytes"] for a in tracked.values()),
         "tracked_asset_paths":ASSETS,"hydrated_assets":0,"project_godot_default_unchanged":True,"main_scene_unchanged":True,
         "fixture_specific_scratch_override_created":False,"full_project_tree_physically_read_back":True,
         "native_authority_granted":False,"Godot_or_socket_executed":False,"APK_CI_PR":False,
         "required_external_native_holds":["independent live native seat/lease","official executable provenance/version",
            "fresh LAN only working loopback and app roots","actual one-process scoped LAN receipt"]}
    return mf,c,rec
def write_exact(path,raw,mode=0o600):
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,mode)
    with os.fdopen(fd,"wb") as f:f.write(raw)
def layout_paths(root):
    names={}
    dirs=[]
    for directory,ds,fs in os.walk(root,followlinks=False):
        for name in ds+fs:
            p=Path(directory)/name; n=p.relative_to(root).as_posix();path_safe(n);g=p.lstat()
            require(g.st_uid==os.getuid() and not g.st_mode&0o022,"unowned/shared stage path")
            if name in ds:
                require(stat.S_ISDIR(g.st_mode),"linked stage directory")
                dirs.append(n)
            else:
                require(stat.S_ISREG(g.st_mode) and g.st_nlink==1,"nonregular or shared stage file")
                names[n]=p
    prefixes={str(PurePosixPath(name).parent) for name in names}
    require(all(d in prefixes or any(e.startswith(d+"/") for e in dirs) for d in dirs),"extra empty source directory")
    return names
def verify_physical(output,mf,c,rec,receipt_ready=True):
    output=existing_exact(output)
    require(output.is_dir() and output.stat().st_uid==os.getuid() and output.stat().st_mode&0o777==0o700,
            "expected exact private stage directory")
    allow={"project",*META} if receipt_ready else {"project","source-manifest.json","isolated-fixture.commit.raw"}
    require({p.name for p in output.iterdir()}==allow,"stage contains unexpected root files or profiles")
    source=existing_exact(output/"project")
    names=layout_paths(source); expected=mf["tracked"]
    require(set(names)==set(expected) and mf["hydrated"]=={} and mf["hydration_approval_sha256"] is None,
            "exact staged source inventory mismatch (no extra assets/cache/fallback)")
    oids={}
    for p,x in expected.items():
        raw,st=read_exact(source,p,x["bytes"])
        mode="100755" if st.st_mode&0o100 else "100644"
        require((len(raw),sha(raw),mode)==(x["bytes"],x["sha256"],x["mode"]),"staged source byte or chmod changed: "+p)
        oids[p]=(mode,oid_for("blob",raw))
    require(tree_oid(oids)==mf["tracked_tree"] and fresh_commit(mf["tracked_tree"])==c and
            oid_for("commit",c)==mf["commit"],"staged Git tree or real local commit framing changed")
    meta=[("source-manifest.json",canon(mf)),("isolated-fixture.commit.raw",c)]
    if receipt_ready:meta.append(("assembly-receipt.json",canon(rec)))
    for name,data in meta:
        read,st=read_exact(output,name,len(data));require(read==data,"staged metadata drift: "+name)
    return {"verified_again":True,"source_tree":mf["tracked_tree"],"local_commit":mf["commit"],
            "entries":len(expected),"no_native_scope":True,"manifest_sha256":sha(canon(mf))}
def build_stage(output,data,mf,c,rec):
    out=Path(output)
    require(out.is_absolute() and existing_exact(out.parent)==out.parent and out.name not in (".","..") and
            out.parent.stat().st_uid==os.getuid(),"owner-controlled dedicated staging parent required")
    try:out.mkdir(mode=0o700)
    except FileExistsError as exc:raise Hold("stage already exists; never reuse source or user directory") from exc
    p=out/"project";p.mkdir(mode=0o700)
    for name,(mode,b) in data.items():
        f=p/path_safe(name);f.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
        write_exact(f,b,0o755 if mode=="100755" else 0o644)
    write_exact(out/"source-manifest.json",canon(mf))
    write_exact(out/"isolated-fixture.commit.raw",c)
    # No true readback receipt exists even in a partial stage until all actual
    # project bytes and both the manifest and raw commit object were re-read.
    verify_physical(out,mf,c,rec,receipt_ready=False)
    write_exact(out/"assembly-receipt.json",canon(rec))
    return verify_physical(out,mf,c,rec)
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("mode",choices=("stage","verify"))
    p.add_argument("--baseline-bare",required=True,type=Path);p.add_argument("--lan",required=True,type=Path)
    p.add_argument("--harness",required=True,type=Path);p.add_argument("--output",required=True,type=Path)
    a=p.parse_args()
    try:
        base,old=base_inputs(a.baseline_bare)
        added,contract=published_additions(a.lan,a.harness)
        data={**base,**added}
        mf,c,receipt=assemble_metadata(data,old,contract)
        result=build_stage(a.output,data,mf,c,receipt) if a.mode=="stage" else verify_physical(a.output,mf,c,receipt)
        sys.stdout.buffer.write(canon(result));return 0
    except (OSError,Hold,TypeError,KeyError,ValueError,subprocess.TimeoutExpired) as exc:
        print("HOLD:",exc,file=sys.stderr);return 2
if __name__=="__main__":sys.exit(main())
