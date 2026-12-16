#!/usr/bin/env python3
"""Independent read-only review driver; writes only disposable synthetic bare objects."""
import argparse, hashlib, json, os, re, struct, subprocess, sys, tempfile
from fractions import Fraction as F
from pathlib import Path, PurePosixPath

PUB="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
ROOT="c22088d6472efbd1a9651ac522fd330dc6aa524b"
PARENT="1b0cf1f72ecc85d584c7ae139f794431363768fb"
PRIVATE="2e6aa94fff9b4564c575fc302b00125c340fbe25" # ledger label only; never a Git object lookup
CHALLENGE="b71f"*16
ENGINE="4.6.3.stable.official.7d41c59c4"
TEST_PATH="docs/evidence/lr101-independent-synthetic-only.txt"

def check(ok,msg):
    if not ok: raise RuntimeError(msg)
def sha(x): return hashlib.sha256(x).hexdigest()
def enc(x): return (json.dumps(x,ensure_ascii=True,allow_nan=False,sort_keys=True,indent=2)+"\n").encode("ascii")
def proc(argv,path=None,data=None,env=None):
    return subprocess.run(list(map(str,argv)),cwd=path,input=data,stdout=subprocess.PIPE,stderr=subprocess.PIPE,
                          timeout=60,check=False,env=env)
def git(repo,*argv,data=None,plus=None,rc=0):
    base = {"PATH": os.defpath, "LC_ALL": "C", "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_CONFIG_GLOBAL": os.devnull, "GIT_NO_LAZY_FETCH": "1", "GIT_NO_REPLACE_OBJECTS": "1",
            "GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":"",
            "GIT_AUTHOR_NAME":"Independent synthetic control","GIT_AUTHOR_EMAIL":"fixture@example.invalid",
            "GIT_COMMITTER_NAME":"Independent synthetic control","GIT_COMMITTER_EMAIL":"fixture@example.invalid",
            "GIT_AUTHOR_DATE":"2001-01-01T00:00:00+00:00","GIT_COMMITTER_DATE":"2001-01-01T00:00:00+00:00"}
    r=proc(["git","--no-replace-objects",f"--git-dir={repo}",*argv],data=data,env={**base,**(plus or {})})
    check(r.returncode==rc,f"Git {argv[0]} unexpected exit {r.returncode}: {r.stderr!r}")
    return r.stdout
def raw_commit(repo,oid):
    b=git(repo,"cat-file","commit",oid)
    check(hashlib.sha1(f"commit {len(b)}\0".encode()+b).hexdigest()==oid,"raw commit SHA-1")
    t=re.findall(rb"^tree ([0-9a-f]{40})$",b,re.M)
    pa=re.findall(rb"^parent ([0-9a-f]{40})$",b,re.M)
    check(len(t)==1,"tree heading")
    return t[0].decode(),tuple(p.decode() for p in pa)
def extract_tree(repo,tree):
    b=git(repo,"ls-tree","-r","-z",tree)
    out={}
    for line in b[:-1].split(b"\0"):
        header,p=line.split(b"\t"); mode,kind,oid=header.split(b" ")
        check(kind in (b"blob",b"commit"),"unexpected kind")
        key=p.decode(); check(key not in out,"duplicate exact path")
        out[key]=(mode.decode(),oid.decode())
    return out
def rec(repo,row):
    mode,oid=row
    raw=git(repo,"cat-file","blob",oid)
    check(hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()==oid,"raw blob SHA-1")
    return dict(mode=mode,git_blob=oid,bytes=len(raw),sha256=sha(raw))
def independent_motion(repo,index):
    config=git(repo,"cat-file","blob",index["project.godot"][1]).decode()
    player=git(repo,"cat-file","blob",index["game/player.gd"][1]).decode()
    swim=git(repo,"cat-file","blob",index["game/swim_motion.gd"][1]).decode()
    y=lambda pat: F(re.search(pat,player,re.M)[1])
    h=y(r"^var _standing_height := ([.\d]+)$")
    r=y(r"capsule\.radius = ([.\d]+)$")
    v=y(r"^const JUMP_SPEED := ([.\d]+)$")
    g=y(r"^const GRAVITY := ([.\d]+)$")
    prep=y(r"^const JUMP_PREPARATION := ([.\d]+)$")
    hz=int(re.search(r"common/physics_ticks_per_second=(\d+)",config)[1])
    # Actual jump branch assigns velocity first, falling branch applies gravity on later ticks.
    check(player.index("velocity.y = JUMP_SPEED") < player.index("elif not is_on_floor():")
          < player.index("velocity.y -= GRAVITY") < player.index("move_and_slide()")
          and "config/features=PackedStringArray(\"4.6\", \"Mobile\")" in config
          and "Transform3D(Basis.IDENTITY,Vector3(0,height*.5,0))" in swim,"independent source chronology")
    free=[i*v/hz-g*i*(i-1)/(2*hz*hz) for i in range(60)]
    apex=max(free)
    m=re.search(r"collision_mask = (\d+) \| (\d+) \| (\d+)",player)
    bits=[int(x) for x in m.groups()]; mask=bits[0] | bits[1] | bits[2]
    value=lambda key: re.search(rf'(?m)^{re.escape(key)}="([^"]+)"$',config)[1]
    return {"height_mm":int(1000*h),"radius_mm":int(1000*r),"upright_center_mm":int(500*h),
            "jump_mm_s":int(1000*v),"gravity_mm_s2":int(1000*g),"prepare_ms":int(1000*prep),"physics_hz":hz,
            "physics_backend":value("3d/physics_engine"),"authored_main":value("run/main_scene"),
            "device_render_profile":value("renderer/rendering_method.mobile"),"layer":int(re.search(r"(?m)^\tcollision_layer = (\d+)$",player)[1]),
            "mask":mask,"apex_ticks_after_takeoff":[i for i,y0 in enumerate(free) if y0==apex],
            "first_return_tick_at_or_below_launch_y":next(i for i,y0 in enumerate(free) if i>0 and y0<=0),
            "dry_delta_apex_um":int(1000000*apex),"dry_capsule_apex_above_launch_y_um":int(1000000*(h+apex)),
            "continuous_capsule_apex_above_launch_y_um":int(1000000*(h+v*v/(2*g))),
            "scope":"static_dry_unobstructed_no_native_player_test"}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--package",type=Path,required=True); p.add_argument("--j1",type=Path,required=True)
    p.add_argument("--j2",type=Path,required=True); p.add_argument("--partial-j1",type=Path)
    p.add_argument("--scratch",type=Path,required=True)
    a=p.parse_args()
    fingerprints={f.name:sha(f.read_bytes()) for f in a.package.iterdir() if f.is_file()}
    check(len(fingerprints)==5,"candidate allowlist")
    def cli(j1,*argv):
        return proc([sys.executable,"-I","-B",a.package/"check_compat.py","--j2-git-dir",a.j2,
                     *([] if j1 is None else ["--j1-git-dir",j1]),*argv])
    def success(r, state):
        check(r.returncode==0 and not r.stderr,"unexpected CLI output "+str((r.returncode,r.stderr)))
        out=json.loads(r.stdout); check(out["state"]==state,str(out.get("state")));return out
    def hold(r, fragment):
        err=r.stderr.decode().strip()
        check(r.returncode==2 and not r.stdout and err.startswith("HOLD: ") and fragment in err,
              f"expected refusal {fragment}: {r.returncode} {err} {r.stdout[:160]}")
        return err
    inv=success(cli(None,"inventory"),"HOLD_NO_EXACT_CURRENT_J1_RECEIPT")
    pub=success(cli(a.j1,"historical"),"HOLD_HISTORICAL_PUBLIC_COMPARISON_ONLY")
    historic=pub["public_historical_snapshot"]
    check(raw_commit(a.j1,PUB)==(ROOT,(PARENT,)),"real exact #90 commit")
    public_index=extract_tree(a.j1,ROOT)
    check(len(public_index)==812 and historic["tracked_paths"]==812 and
          sha(enc(public_index))==historic["path_inventory_sha256"],"real complete path index")
    check(all(rec(a.j1,public_index[path])==record for group in historic["source_groups"].values()
              for path,record in group.items()),"candidate's reported scoped source groups")
    motion=independent_motion(a.j1,public_index)
    check(motion==historic["motion"] and motion["dry_delta_apex_um"]==950000 and
          motion["apex_ticks_after_takeoff"]==[19,20],"independent closed-form dry motion")
    for o in [pub,inv]:
        check(o["current_native_runtime_certificate"] is False and o["private_ledger_tree_read_or_reused"] is False and
              o["historical_private_ledger_tree"]==PRIVATE and len(o["native_device_and_save_holds"])==6,"baseline safety")
    lock=json.loads((a.package/"source-lock.json").read_text())
    check(lock==inv["source_lock"] and sha(enc(lock["packages"]))==lock["packages_inventory_sha256"],"lock inventory ID")
    lane_counts={}
    for key,lane in lock["packages"].items():
        t,parents=raw_commit(a.j2,lane["commit"]); check(t==lane["tree"] and parents==(lane["parent"],),"J2 exact commit")
        base=extract_tree(a.j2,raw_commit(a.j2,parents[0])[0]); containing=extract_tree(a.j2,t)
        additions=set(containing)-set(base)
        check(set(base)<=set(containing) and all(containing[k]==row for k,row in base.items())
              and additions==set(lane["files"]),"J2 additions-only")
        for path,record in lane["files"].items():
            check(path.startswith(lane["directory"]+"/") and rec(a.j2,containing[path])==record,"J2 exact data")
        lane_counts[key]=len(additions)
    check(sum(lane_counts.values())==46 and sum(f["bytes"] for lane in lock["packages"].values()
          for f in lane["files"].values())==575822,"J2 file/byte count")
    clinic=lock["packages"]["clinic_porch"]
    shop=lock["packages"]["shop_edges"]
    def j2_json(lane,name):
        name=lane["directory"]+"/"+name
        return json.loads(git(a.j2,"cat-file","blob",lane["files"][name]["git_blob"]))
    ce=j2_json(clinic,"clinic-route-evidence.json")
    se=j2_json(shop,"shop-edge-contract.json")
    check(all(public_index[p][1]==ce["input_git_blobs"][p] for p in ("game/player.gd","project.godot"))
          and se["historical_capsule_input"]["oid"]!=public_index["game/player.gd"][1],"separate clinic/shop epochs")
    checks={"public_inventory_exact":len(public_index),"j2_lane_additions":lane_counts,
            "j2_bytes":575822,"modeled_motion":motion,"separate_shop_historical_blob":se["historical_capsule_input"]["oid"]}
    neg={"no_current_j1":hold(cli(None,"check"),"no local exact J1")}
    if a.partial_j1 is not None:
        neg["partial_public_objects_hold_no_lazy_fetch"]=hold(cli(a.partial_j1,"historical"),"missing or unreadable exact Git object")
    pos={}
    with tempfile.TemporaryDirectory(dir=a.scratch,prefix="SYNTHETIC-peer-") as name:
        tmp=Path(name); sy=tmp/"synthetic.bare"; git(sy,"init","--bare")
        (sy/"objects/info/alternates").write_text("\n".join(str(k.resolve()/"objects") for k in [a.j1,a.j2])+"\n")
        blob=lambda b: git(sy,"hash-object","-w","--stdin",data=b).decode().strip()
        marker=blob(b"Independent synthetic control only. Not any current J1 source or native authorization.\n")
        indexpath=tmp/"test-index"; env={"GIT_INDEX_FILE":str(indexpath)}
        def make(rows=(), parents=(PUB,), tree=None, label="source-only review fixture"):
            if tree is None:
                git(sy,"read-tree",ROOT,plus=env)
                updates=[(TEST_PATH,"100644",marker),*rows]
                b=b"".join(f"{mode} {oid}\t{path}\0".encode() for path,mode,oid in updates)
                git(sy,"update-index","-z","--index-info",data=b,plus=env)
                tree=git(sy,"write-tree",plus=env).decode().strip()
            return git(sy,"commit-tree",tree,*[arg for h in parents for arg in ["-p",h]],data=(label+"\n").encode()).decode().strip(),tree
        def raw_candidate(pair,package_presences=()):
            commit,tree=pair; idx=extract_tree(sy,tree)
            target_groups={g:{p:rec(sy,idx[p]) for p in group} for g,group in historic["source_groups"].items()}
            return {"commit":commit,"tree":tree,"tracked_paths":len(idx),"path_inventory_sha256":sha(enc(idx)),
                    "source_groups":target_groups,"motion":motion,
                    "lr097_source_packages":{k:("exact_source_present" if k in package_presences else "absent") for k in lock["packages"]}}
        sentinel=tmp/"not-a-godot-engine"
        header=b"\x7fELF\x02\x01\x01"+b"\0"*9+struct.pack("<HHI",3,62,1)
        sentinel_data=(header+b" INDEPENDENT CONTROL ONLY; NEVER EXECUTED. NOT GODOT.").ljust(128,b"\0")
        sentinel.write_bytes(sentinel_data)
        def receipt(pair,engine=ENGINE,package_presences=(), challenge=CHALLENGE):
            return {"schema":"orom.j2.lr101.j1-source-check-receipt/1","repository":"Khayom1/orom-game",
                    "challenge": challenge,"scope":"exact_source_check_not_native",
                    "apply_policy":"later_opt_in_source_use_only_never_auto_apply",
                    "j2_inventory_sha256":lock["packages_inventory_sha256"],"candidate":raw_candidate(pair,package_presences),
                    "engine_report":{"reported_version":engine,"platform":"linux.x86_64",
                                     "binary_bytes":len(sentinel_data),"binary_sha256":sha(sentinel_data),
                                     "authority":"external_j1_check_receipt_version_not_executed"},
                    "native_device_and_save_holds":pub["native_device_and_save_holds"]}
        receiptfile=tmp/"synthetic-receipt.json"
        def flags(pair,challenge=CHALLENGE,engine_file=sentinel):
            return ["--commit",pair[0],"--tree",pair[1],"--challenge",challenge,"--engine-file",engine_file]
        def invoke(pair, receipt_record=None, challenge=CHALLENGE, engine_file=sentinel, pin=None, raw=None):
            raw=enc(receipt_record or receipt(pair)) if raw is None else raw
            receiptfile.write_bytes(raw)
            return cli(sy,*flags(pair,challenge,engine_file),"--receipt",receiptfile,
                       "--trusted-receipt-sha256",pin or sha(raw),"check")
        good=make()
        proper=receipt(good)
        draft=success(cli(sy,*flags(good),"draft-receipt"),"DRAFT_ONLY_NOT_EXTERNAL_APPROVAL")
        check(draft["unsigned_receipt_candidate"]==proper,"independent synthetic envelope")
        ok=success(invoke(good,proper),"EXACT_SOURCE_BOUND_NATIVE_HOLD")
        check(ok["current_native_runtime_certificate"] is False and ok["private_ledger_tree_read_or_reused"] is False
              and ok["engine_reported_version_not_executed"]==ENGINE and
              ok["first_parent_steps_to_public_90"]==1 and ok["engine_byte_identity"]["binary_sha256"]==sha(sentinel_data),
              "positive control carries all scopes and pinned byte identity")
        pos["independently_constructed_receipt_and_nonengine_sentinel"]="DRAFT_ONLY / NATIVE_HOLD"
        added=[(path,r["mode"],r["git_blob"]) for path,r in clinic["files"].items()]
        full=make(added,label="complete exact optional clinic source")
        out=success(invoke(full,receipt(full,package_presences=["clinic_porch"])),"EXACT_SOURCE_BOUND_NATIVE_HOLD")
        check(out["candidate"]["lr097_source_packages"]["clinic_porch"]=="exact_source_present","optional package")
        pos["complete_exact_optional_package"]="SOURCE_PRESENT / NATIVE_HOLD"
        lpath="game/orchard_lod.gd"
        edited=git(a.j1,"cat-file","blob",public_index[lpath][1])+b"\n# deliberate synthetic LOD source drift\n"
        lod=make([(lpath,"100644",blob(edited))])
        out=success(invoke(lod),"EXACT_SOURCE_BOUND_CONTEXT_REVIEW_REQUIRED")
        check(out["changed_source_groups_vs_historical_90"]==["lod"] and out["current_native_runtime_certificate"] is False,
              "changed LOD is flagged context needing independent review")
        pos["changed_lod_source_with_exact_receipt"]="CONTEXT_REVIEW_REQUIRED / NATIVE_HOLD"
        cases=[
            ("historical_public_reused_as_current","historical J1 comparator",lambda:invoke((PUB,ROOT),proper)),
            ("private_label_reused_as_current_no_fetch","historical J1 comparator",lambda:invoke((good[0],PRIVATE),proper)),
            ("historical_tree_with_new_commit","historical J1 comparator",lambda:invoke(make(tree=ROOT),proper)),
            ("wrong_engine_version_4_5_1_has_valid_receipt_digest","receipt fields differ",lambda:invoke(good,receipt(good,"4.5.1.stable.official"))),
            ("wrong_4_6_3_build_has_valid_receipt_digest","receipt fields differ",lambda:invoke(good,receipt(good,"4.6.3.stable.official.012345678"))),
            ("external_pin_mismatch","differs from external trusted pin",lambda:invoke(good,proper,pin="a9"*32)),
            ("stale_current_challenge","wrong current challenge",lambda:invoke(good,proper,"8a"*32)),
            ("different_current_commit_same_tree","externally selected current commit/tree",lambda:invoke(make(tree=good[1],label="same tree different candidate"),proper)),
            ("overscoped_native_certificate","receipt fields differ",lambda:invoke(good,{**proper,"current_native_runtime_certificate":True})),
            ("asymmetric_partial_package","partial/alias/unexpected",lambda:invoke(make(added[:1]))),
            ("case_alias_same_package_bytes","alias",lambda:
               invoke(make([(path.replace("/clinic-porch-v2/","/Clinic-porch-v2/"),mode,oid) for path,mode,oid in added]))),
            ("positive_motion_fragment_unchanged_but_hash_drifts","changed engine/player input",lambda:
               invoke(make([("game/player.gd","100644",blob(git(a.j1,"cat-file","blob",public_index["game/player.gd"][1])+b"\n# independent drift\n"))]))),
            ("non_first_parent_public_90_refused","not a descendant",lambda:invoke(make(parents=(make(parents=(),label="unrelated root")[0],PUB)))),
            ("duplicate_receipt_key_is_not_canonical","duplicate JSON field",lambda:invoke(good,raw=b'{"schema":"a","schema":"a"}')),
        ]
        changed=tmp/"not-a-godot-engine-drift"; changed.write_bytes(sentinel_data[:-1]+b"\x01")
        cases.append(("same_elf_format_changed_bytes","receipt fields differ",lambda:invoke(good,proper,engine_file=changed)))
        for key,why,do in cases: neg[key]=hold(do(),why)
        # An ancestor placeholder can be introduced without altering any of the six semantic source groups.
        # It is deliberately *not followed*; whether that may count as package-absent is a separate scoped review check.
        prefix="/".join(clinic["directory"].split("/")[:-1])
        create_below=prefix+"/unrelated-dummy/marker.txt"
        scenarios={
            "tracked_symlink_parent":(prefix,"120000",blob(b"not-a-real-directory")),
            "tracked_plain_file_parent":(prefix,"100644",marker),
            "tracked_symlink_one_level_higher":(str(PurePosixPath(prefix).parent),"120000",blob(b"not-a-real-directory")),
            "case_variant_ancestor_then_unrelated_sibling":(create_below.replace("/lr087/","/LR087/"),"100644",marker),
        }
        for key,row in scenarios.items():
            shadow=make([row],label="synthetic ancestor check: "+key)
            verdict=invoke(shadow)
            if verdict.returncode==0:
                data=success(verdict,"EXACT_SOURCE_BOUND_NATIVE_HOLD")
                checks[key]={"state":data["state"],"package_status":data["candidate"]["lr097_source_packages"],
                             "fixture_tracked_path":row[0],"verifier_follows_link":False}
            else:
                err=verdict.stderr.decode().strip()
                check("directory shadow" in err or "directory alias" in err,"unexpected ancestor failure "+err)
                neg[key]=hold(verdict,"directory")
                checks[key]={"reason":neg[key]}
        # A canonical ancestor with an unrelated sibling is normal and must not be blocked.
        sibling=make([(create_below,"100644",marker)],label="ordinary canonical slot ancestor")
        got=success(invoke(sibling),"EXACT_SOURCE_BOUND_NATIVE_HOLD")
        check(all(v=="absent" for v in got["candidate"]["lr097_source_packages"].values()),"canonical ancestor")
        pos["canonical_ancestor_with_an_unrelated_sibling"]="NATIVE_HOLD"
    check(fingerprints=={f.name:sha(f.read_bytes()) for f in a.package.iterdir() if f.is_file()},
          "candidate changed during replay; no verdict")
    current_ok=all(key in neg for key in scenarios)
    out={"verdict":("PASS_INDEPENDENT_EXACT_SOURCE_ONLY" if current_ok else "HOLD_ANCESTOR_ALIAS_OR_SHADOW_UNDETECTED"),
         "reviewed_files_sha256":fingerprints,"baseline_source_facts":checks,
         "all_positive_fixtures_are_synthetic_not_a_current_receipt":True,"synthetic_positives":pos,
         "negative_controls":neg,"negative_count":len(neg),"positive_count":len(pos),
         "private_tree_not_accessed_or_reconstructed":True,
         "trust_authority":"Independent delegated challenge plus externally sourced checksum; no signature validation or key verification",
         "source_scope_only":True,"native":False,"godot_executed":False,
         "external_git_writes":False,"apk_ci_pr":False}
    sys.stdout.buffer.write(enc(out))
if __name__=="__main__": main()
