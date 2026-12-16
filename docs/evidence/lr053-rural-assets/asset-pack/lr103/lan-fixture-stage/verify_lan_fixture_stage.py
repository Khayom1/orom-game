#!/usr/bin/env python3
"""Independent full-stage and scoped-launcher refusal checks; not a native run."""
import argparse, hashlib, io, json, os, runpy, stat, subprocess, tempfile
from types import SimpleNamespace
from pathlib import Path

D=Path(__file__).resolve().parent
EXPECTED_MANIFEST="2eb73a47fd5d6bdd783334b348abec77d86b323d148f5be424fa895fa119d46f"
EXPECTED_TREE="2f480c7eec4ff8a9703393e8fa7fda92741e0969"
EXPECTED_COMMIT="5cc25ae3aea04a16fddec53878b2c5537bad31b3"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
CASES=["two_unanimous_held","three_stale_revision_rejoin","four_fifth_refused","partial_ack_then_disconnect","partial_ack_route_aba_timeout"]

def check(a,b):
    if not a:raise AssertionError(b)
def sha(b):return hashlib.sha256(b).hexdigest()
def gitframe(kind,b):return hashlib.sha1(f"{kind} {len(b)}".encode()+b"\0"+b).hexdigest()
def exact_git_tree(leaf):
    # Independent bottom-up tree framing; original build's tree walker isn't used.
    directories={}
    def add(folder,name,mode,oid):
        directories.setdefault(folder,[]).append((name,mode,oid))
    for p,(m,o) in leaf.items():
        par,_,f=p.rpartition("/")
        add(par,f,m,o)
        while par:
            directories.setdefault(par,[])
            par=par.rpartition("/")[0]
    for folder in sorted(directories,key=lambda p:(bool(p),p.count("/"),p),reverse=True):
        rows=directories[folder]
        data=b"".join(m.encode()+b" "+n.encode()+b"\0"+bytes.fromhex(h) for n,m,h in
                      sorted(rows,key=lambda t:t[0].encode()+(b"/" if t[1]=="40000" else b"")))
        val=gitframe("tree",data)
        if not folder:return val
        parent,_,leafname=folder.rpartition("/")
        add(parent,leafname,"40000",val)
    raise ValueError("empty fixture")
def verify_stage(stage):
    pins=json.loads((D/"public-staging-pins.json").read_bytes())
    base=pins["before"]
    check(base["truncated"] is False and base["commit"]==BASE and len(base["files"])==812,"complete public stage comparator")
    old={r["p"]:r for r in base["files"]};adds={r["p"]:r for r in pins["overlays"]}
    check(len(adds)==4 and not (old.keys()&adds.keys()),"four absent paths only")
    allrows={**old,**adds}
    mf=(stage/"source-manifest.json").read_bytes()
    x=json.loads(mf)
    check(sha(mf)==EXPECTED_MANIFEST and len(x["tracked"])==816 and set(x["tracked"])==set(allrows),
          "exact bounded tracked source manifest")
    check(x["hydrated"]=={} and x["hydration_approval_sha256"] is None and
          x["tracked_tree"]==EXPECTED_TREE and x["commit"]==EXPECTED_COMMIT,"no hydration/native overlay")
    actual={}
    p=stage/"project"; sizes=0
    check(p.resolve()==p and p.is_dir() and {q.name for q in stage.iterdir()}==
          {"project","source-manifest.json","isolated-fixture.commit.raw","assembly-receipt.json"},"dedicated stage structure")
    for row in p.rglob("*"):
        m=row.lstat()
        check(not row.is_symlink() and (stat.S_ISDIR(m.st_mode) or (stat.S_ISREG(m.st_mode) and m.st_nlink==1)), "aliased staged entry")
        if stat.S_ISDIR(m.st_mode):continue
        name=row.relative_to(p).as_posix(); key=allrows[name]
        data=row.read_bytes(); sizes+=len(data)
        mode="100755" if m.st_mode&stat.S_IXUSR else "100644"
        z=gitframe("blob",data)
        check((mode,z,len(data))==(key["m"],key["o"],key["n"]) and key["t"]=="blob","independent public blob mismatch "+name)
        check(x["tracked"][name]=={"bytes":len(data),"mode":mode,"sha256":sha(data)},"receipt metadata differs")
        actual[name]=(mode,z)
    check(set(actual)==set(allrows),"whole physical source coverage")
    check(exact_git_tree({p:actual[p] for p in old})==base["tree"] and exact_git_tree(actual)==EXPECTED_TREE,
          "different independently framed Git root")
    c=(stage/"isolated-fixture.commit.raw").read_bytes()
    check(c.startswith((f"tree {EXPECTED_TREE}\nparent {BASE}\n").encode()) and gitframe("commit",c)==EXPECTED_COMMIT,
          "local-only raw Git commit mismatch")
    check((p/"project.godot").read_text().find('run/main_scene="res://game/main.tscn"')>=0 and
          not (p/"override.cfg").exists() and not (p/".git").exists() and not (p/".godot").exists(),"historical default and clean source")
    check(sum(n.startswith("assets/") for n in actual)==221 and sum(old[q]["n"] for q in old)==23566620,
          "no missing/implicit public tracked assets")
    return {"assets":221,"bytes":sizes,"entries":len(actual),"exact_additions":sorted(adds),
            "two_git_trees_verified":True,"local_raw_git_commit_verified":True}
def simulated_capture(L,scratch,payload,label):
    """Inject deterministic read notifications into real bounded loop, never spawn."""
    env=L["bounded_lan_child"].__globals__;old={k:env[k] for k in ("os","selectors","subprocess")}
    track={"pos":0,"status":None,"kills":0,"fake_popen_count":0}
    flag=333
    class FakeChild:
        pid=111111
        stdout=SimpleNamespace(fileno=lambda:flag)
        def __enter__(self):return self
        def __exit__(self,*_):return False
        def poll(self):return track["status"]
        def wait(self):return track["status"]
        @property
        def returncode(self):return track["status"]
    def make(*_,**kw):
        check(kw["stdout"]==1 and kw["stderr"]==2 and kw["start_new_session"] is True,"real capture specifies one isolated child")
        track["fake_popen_count"]+=1
        return FakeChild()
    class PipeOS:
        def __getattr__(self,k):return getattr(os,k)
        def set_blocking(self,fd,value):check(fd==flag and value is False,"fake pipe setup")
        def read(self,fd,n):
            check(fd==flag and n<=65536,"read cap")
            i=track["pos"];q=payload[i:i+n];track["pos"]+=len(q)
            if not q:track["status"]=0
            return q
        def killpg(self,pid,sig):
            check(pid==FakeChild.pid,"timeout would target only opened child group")
            track["kills"]+=1;track["status"]=-9
    class FakeSelect:
        def __enter__(self):self.f={};return self
        def __exit__(self,*_):return False
        def register(self,fd,typ):self.f[fd]=typ
        def unregister(self,fd):self.f.pop(fd)
        def get_map(self):return self.f
        def select(self,timeout):return [(SimpleNamespace(fd=fd),mode) for fd,mode in self.f.items()]
    out=scratch/label
    verdict=None;rc=None
    try:
        env.update(os=PipeOS(),selectors=SimpleNamespace(DefaultSelector=FakeSelect,EVENT_READ=1),
                   subprocess=SimpleNamespace(Popen=make,PIPE=1,STDOUT=2,DEVNULL=0))
        try:
            rc=L["bounded_lan_child"](["NO_REAL_BINARY"],out,{},scratch,2)
        except L["Hold"] as e:verdict=str(e)
    finally:env.update(old)
    return track,rc,verdict,out.read_bytes()

def verify_safety(scratch,stage,base_launcher,stock,lan,harness):
    L=runpy.run_path(str(D/"launch_exact_lan.py"))
    B=runpy.run_path(str(D/"build_exact_lan_project.py"))
    A=runpy.run_path(str(D/"build_lane_launcher.py"))
    expected=(D/"launch_exact_lan.py").read_text()
    raw=base_launcher.read_bytes()
    check(A["assemble"](raw)==expected,"launcher preimage re-derivation")
    pin=(stage/"source-manifest.json").read_bytes()
    accepted=L["load_manifest"](pin,EXPECTED_MANIFEST,"lan-single-process-full-v1")
    L["require_this_lan_stage"]({"fixture":"lan-single-process-full-v1","source_manifest_sha256":EXPECTED_MANIFEST})
    check(accepted["commit"]==EXPECTED_COMMIT,"frozen exact launcher sees stage manifest")
    count={}
    def yes(k,ok=True):
        check(ok,k);count[k]="PASS"
    def no(k,c,why):
        try:c()
        except (ValueError,OSError) as z:check(why in str(z),(k,str(z),why));count[k]="HOLD: "+why
        else:raise AssertionError("must refuse: "+k)
    no("modified_native_v1_preimage",lambda:A["assemble"](raw+b"\n"),"preimage changed")
    no("wrong_fixture_scope_with_correct_manifest",lambda:L["require_this_lan_stage"]({"fixture":"checkpoint-valid","source_manifest_sha256":EXPECTED_MANIFEST}),"LAN successor requires")
    no("right_case_wrong_source_manifest",lambda:L["require_this_lan_stage"]({"fixture":"lan-single-process-full-v1","source_manifest_sha256":"bf"*32}),"LAN successor requires")
    no("modified_exact_manifest",lambda:L["load_manifest"](pin+b"\n",EXPECTED_MANIFEST,"lan-single-process-full-v1"),"differs from trusted lease")
    project_case=json.loads((harness/"launcher-case.json").read_bytes())
    yes("exact_preserved_fixture_command_scope",L["native_argv"]("/not/godot","/not/project",project_case["fixture"])[1]==85)
    fmt=L["LAN_RESULT_PREFIX"]
    reported={"schema":"orom.lr103.lan-loopback-result/1","fixture":"lan-single-process-full-v1","base":BASE,
              "lobby_release":"8ed819de6afc63da540a7e416cab421b20fa8bd9","source_guarded":True,"scope":"single_process_real_loopback",
              "engine_processes":1,"device_count":0,"cases":[{"id":c,"ok":True} for c in CASES],"failures":[],
              "gameplay_verified":False,"physical_device_verified":False,"external_network":False}
    def tr(x):
        return (fmt+json.dumps(x,ensure_ascii=False,separators=(",",":"))+"\n").encode()
    synthetic=tr(reported)
    yes("synthetic_banner_only_not_native",L["inspect_lan_transcript"](synthetic)["device_or_gameplay_approval"] is False)
    exact=b"x"*(49_152-len(synthetic)-1)+b"\n"+synthetic
    yes("exact_49152_total_bytes_accepted",len(exact)==49_152 and L["inspect_lan_transcript"](exact)["transcript_bytes"]==49_152)
    no("49153_total_bytes_refused_even_with_valid_banner",lambda:L["inspect_lan_transcript"](b"x"+exact),"bounded LAN transcript")
    w=io.BytesIO()
    use=L["bounded_lan_chunk"](w,b"a"*4096,0)
    use=L["bounded_lan_chunk"](w,b"z"*(49152-4096),use)
    yes("storage_cannot_grow_beyond_exact_boundary",use==49152 and len(w.getvalue())==49152)
    no("one_byte_past_sealed_transcript",lambda:L["bounded_lan_chunk"](w,b"p",use),"exceeded exactly 49152")
    yes("rejected_extra_byte_not_retained",len(w.getvalue())==49152)
    w2=io.BytesIO()
    no("flood_single_read_retains_no_more_than_49152",lambda:L["bounded_lan_chunk"](w2,b"p"*123456,0),"exceeded exactly 49152")
    yes("flood_rejected_but_only_bounded_bytes_retained",len(w2.getvalue())==49152)
    for key,mut,why in [
        ("duplicate_banner",synthetic+synthetic,"exactly one"),
        ("banner_only_garbage",b"unrecognized\n","exactly one"),
        ("wrong_release",tr({**reported,"lobby_release":"ad"*20}),"semantic identity mismatch"),
        ("native_flag_overclaim",tr({**reported,"gameplay_verified":True}),"overclaim"),
        ("foreign_scope",tr({**reported,"scope":"physical_WiFi"}),"semantic identity mismatch"),
        ("extra_device",tr({**reported,"device_count":4}),"overclaim"),
        ("unbound_start",tr({**reported,"source_guarded":False}),"incomplete"),
        ("finite_failing_case",tr({**reported,"cases":[*reported["cases"][:-1],{"id":CASES[-1],"ok":False}]}),
         "ordered successful"),
        ("wrong_case_order",tr({**reported,"cases":reported["cases"][::-1]}),"ordered successful"),
        ("partial_cases",tr({**reported,"cases":reported["cases"][:-1]}),"incomplete"),
        ("failure_logged",tr({**reported,"failures":["test_failed"]}),"incomplete"),
        ("duplicate_json_key",synthetic.replace(b'"fixture":',b'"fixture":"spoof","fixture":',1),"duplicate LAN result"),
        ("nan_json",synthetic.replace(b'"device_count":0',b'"device_count":NaN',1),"nonfinite LAN result"),
    ]:
        no(key,lambda mut=mut:L["inspect_lan_transcript"](mut),why)
    got,records=B["base_inputs"](stock)
    added,con=B["published_additions"](lan,harness)
    source={**got,**added}
    mf,c,receipt=B["assemble_metadata"](source,records,con)
    yes("builder_full_replay_matches_independent_stage",B["verify_physical"](stage,mf,c,receipt)["source_tree"]==EXPECTED_TREE)
    no("existing_stage_not_reused",lambda:B["build_stage"](stage,source,mf,c,receipt),"stage already exists")
    drop={**source}; drop.pop("project.godot")
    no("old_main_project_missing",lambda:B["assemble_metadata"](drop,records,con),"overlay or base mutation")
    bad={**source,"game/main.tscn":("100644",source["game/main.tscn"][1]+b"\n")}
    no("otherwise_valid_git_blob_drift_in_main",lambda:B["assemble_metadata"](bad,records,con),"overlay or base mutation")
    list_alias={"game/A.gd":("100644","ab"*20),"Game/B.gd":("100644","bc"*20)}
    no("casefold_parent_alias",lambda:B["tree_oid"](list_alias),"case alias")
    no("injected_override_path",lambda:B["tree_oid"]({"override.cfg":("100644","fc"*20)}),"ambiguous or excluded")
    with tempfile.TemporaryDirectory(dir=scratch,prefix="orom-lan-stage-peer-") as tmp:
        own=Path(tmp)
        link=own/"alias-lan";link.symlink_to(lan)
        no("linked_lan_source_root",lambda:B["published_additions"](link,harness),"linked input")
        hm=own/"corrupt-harness"; (hm/"qa").mkdir(parents=True)
        (hm/"qa/lr103_lan_native_fixture.gd").write_bytes((harness/"qa/lr103_lan_native_fixture.gd").read_bytes()[:-1]+b"x")
        no("mutated_accepted_harness",lambda:B["published_additions"](lan,hm),"dependency mismatch")
        fake,rc,verdict,actual=simulated_capture(L,own,exact,"simulated-exact.log")
        yes("actual_bounded_pipe_logic_retains_full_exact_synthetic_banner",fake["fake_popen_count"]==1 and fake["kills"]==0 and
           rc==0 and verdict is None and actual==exact)
        fake,rc,verdict,actual=simulated_capture(L,own,b"X"+exact,"simulated-overrun.log")
        yes("actual_bounded_pipe_logic_rejects_overrun_and_targets_only_its_fake_group",fake["fake_popen_count"]==1 and
            fake["kills"]==1 and rc is None and "49152" in verdict and len(actual)==49152)
        bad_stage=own/"insufficient-readback"
        methods=B["build_stage"].__globals__;saved=methods["verify_physical"]
        def pretend_read_error(*args,**kwargs):
            raise B["Hold"]("synthetic post-write/pre-admission readback failure")
        try:
            methods["verify_physical"]=pretend_read_error
            no("failed_physical_readback_cannot_return_admission",lambda:B["build_stage"](bad_stage,source,mf,c,receipt),"pre-admission")
        finally:
            methods["verify_physical"]=saved
        yes("no_admission_record_exists_after_physical_readback_failure",
           not (bad_stage/"assembly-receipt.json").exists() and (bad_stage/"source-manifest.json").is_file())
        dm=own/"mutated-input";(dm/"game").mkdir(parents=True)
        (dm/"project.godot").write_bytes(b"[application]\n")
        (dm/"game/main.tscn").write_bytes(b"fixture\n")
        (dm/"extra_untracked.bin").write_bytes(b"unverified overlay")
        tiny={"tracked":{"project.godot":{"bytes":14,"sha256":"ad"*32,"mode":"100644"},
                         "game/main.tscn":{"bytes":8,"sha256":"ac"*32,"mode":"100644"}},"hydrated":{}}
        no("untracked_asset_overlay_refused",lambda:L["stage_source"](dm,own/"not-an-engine-root",tiny),"untracked overlay")
    closed=subprocess.run(["python3","-I","-B",str(D/"launch_exact_lan.py"),"run"],check=False,capture_output=True,timeout=5)
    yes("real_cli_missing_seat_fails_before_native",closed.returncode==2 and not closed.stdout and b"no process launched" in closed.stderr)
    return count
def main():
    p=argparse.ArgumentParser()
    for tag in ("stage","scratch","native-v1-launcher","baseline-bare","lan","harness"):p.add_argument("--"+tag,required=True,type=Path)
    a=p.parse_args()
    physical=verify_stage(a.stage)
    safety=verify_safety(a.scratch,a.stage,a.native_v1_launcher,a.baseline_bare,a.lan,a.harness)
    print(json.dumps({"state":"PASS_PHYSICALLY_ASSEMBLED_EXACT_LAN_SOURCE_NATIVE_HELD","independent_physical_readback":physical,
                      "guard_and_refusal_count":len(safety),"checks":safety,"engine_launched":False,"socket_opened":False,
                      "real_profile_read_or_written":False,"runtime_lease_issued":False,
                      "git_ref_created_or_pushed":False,"APK_CI_PR":False},sort_keys=True,indent=2))
if __name__=="__main__":main()
