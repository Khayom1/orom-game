#!/usr/bin/env python3
"""Independent bounded peer checks on the exact v1.1 swim policy; no engine."""
import argparse, json, math, runpy, struct, subprocess
from copy import deepcopy
from hashlib import sha1,sha256
from pathlib import Path

NEW="c42017117ae571f50ea2c4bdeb1d9a1ab0e2e274bc8b2828ee15ab88424602b9"
RECEIPT="4e472ad039a7c98f394c2997684b756fba647f9d19ef064ef839f53a2af18732"
PRE="e656fc8e97e47600270248153cff592f90dad2745738ac580bbeacb8fb156891"
PRE_REC="6b406f4264d3fb21af4817ce06ad3cecfb677067650941359fd2f5cce0c5bb0a"
PEER="4d6418356ff297580f98e31a305527cffb7fd1522de49263ddd81af960c78626"
PEER_REC="42161fc83577a78361906fb7344228b9ccbe61ec2e9da3c240ffe109a38bc61c"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
NO_EFFECT=("native_observed","may_apply_motion","may_emit_contact","may_write_position_or_save","may_claim_live_authority")
CHECKS=[]

def mark(label,ok):
    if not ok:raise ValueError(label)
    CHECKS.append(label)

def h(x):
    return sha256(x).hexdigest()

def gid(t,b):
    return sha1(("%s %d\0"%(t,len(b))).encode()+b).hexdigest()

def git(d,*args):
    env={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
         "GIT_ALLOW_PROTOCOL":"","GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    return subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir="+str(d),*args],env=env,
                          capture_output=True,check=True,timeout=10).stdout

def seal(d,expected,receipt,rec_name,checksum):
    f=d/"freeze-manifest.json"; raw=f.read_bytes()
    if h(raw)!=expected:raise ValueError("manifest "+str(d))
    items=json.loads(raw)["files"]; extras={"freeze-manifest.json"}
    if checksum:
        extras.add("SHA256SUMS")
        ledger={b.lstrip("*"):a for a,b in (x.split() for x in (d/"SHA256SUMS").read_text().splitlines())}
        if ledger!={k:v["sha256"] for k,v in items.items()}|{"freeze-manifest.json":expected}:raise ValueError("checksum set")
    if {p.name for p in d.iterdir()}!=set(items)|extras:raise ValueError("sealed file set")
    for k,entry in items.items():
        p=d/k;b=p.read_bytes()
        if p.is_symlink() or (len(b),h(b))!=(entry["bytes"],entry["sha256"]):raise ValueError("sealed bytes "+k)
    if items[rec_name]["sha256"]!=receipt:raise ValueError("receipt seal")
    return json.loads((d/rec_name).read_bytes())

def stock(repo,manifest):
    c=git(repo,"cat-file","commit",BASE);t=git(repo,"cat-file","tree",TREE)
    mark("exact underlying stock commit/tree rehashed",gid("commit",c)==BASE and gid("tree",t)==TREE and
         c.startswith(("tree "+TREE+"\n").encode()))
    values={}
    for key,(n,hash_,blob) in manifest.items():
        b=git(repo,"cat-file","blob",BASE+":"+key)
        mark("independently rehashed exact stock "+key,(len(b),h(b),gid("blob",b))==(n,hash_,blob))
        values[key]=b.decode()
    return values

def audit(env,b,old_code,new_code,prior):
    p,n=b["game/player.gd"],b["game/npc.gd"]
    mark("stock 48/.29 Player capsule and 45/.30 NPC references verified separately",
         "floor_max_angle = deg_to_rad(48.0)" in p and "capsule.radius = 0.29" in p and
         "floor_max_angle = deg_to_rad(45.0)" in n and "shape.radius = 0.30" in n)
    mark("historical Player raw floor and specific NPC blend guard exactly retained",
         "if is_on_floor(): ground_y=global_position.y" in p and
         "if is_on_floor() and swim_motion.weight<.01:ground_y=global_position.y" in n)
    mark("authored membership code literal match with original author",
         env["body"](old_code,"authored_membership")==env["body"](new_code,"authored_membership"))
    prior_out=prior["controls"]
    mark("prior independent water/bridge evidence separately remains exact",
         [v["name"] for v in prior_out["authored_bridges"]]==["valley","lower","shore"] and
         prior_out["upper_creek"]["water"]==84.5 and prior_out["upper_creek"]["terrain"]==84.08 and
         prior_out["upper_creek"]["authored_deck"] is False and all(not v["inferred_floor_observation"] for v in prior_out["authored_bridges"]))
    t=env["assemble"](new_code,b,old_code); V=env["Vec3"]; e=t.env
    shore=env["shore_branch"](b["game/shore.gd"]); bed=shore(0,-9)
    def f(role,tick=0,at=V(0,-.13,-9),bottom=bed,**opts):
        return env["fixture"](e,at,bottom,tick=tick,role=role,**opts)
    def g(label,q,old=None,start=None):
        old={} if old is None else old; start={} if start is None else start
        previously=deepcopy((q,old,start))
        a=e["classify"](q,old,start)
        mark(label+": unchanged and no native/contact/write authority",
             previously==(q,old,start) and all(a[k] is False for k in NO_EFFECT))
        return a
    def held(label,q,why,old=None,start=None):
        a=g(label,q,old,start)
        mark(label+": exact no-state hold",a["reason"]==why and a["status"]=="hold" and not a["state"]
             and not a["foot_contact_reference"] and not a["dry_footing_reference"])
    def sole(q,**fields):
        return q|{"sole":q["sole"]|fields}
    report=[]; packed=[]
    def f32(x):
        return struct.unpack("!f",struct.pack("!f",x))[0]
    for role,other,lim in (("local_player","local_npc",48.),("local_npc","local_player",45.)):
        q=f(role,sole="terrain")
        cosine=math.cos(math.radians(lim))
        has_transitive=e["PLAYER_FLOOR_NORMAL_MIN" if lim==48 else "NPC_FLOOR_NORMAL_MIN"]
        mark("pinned double role floor limit "+role,cosine==has_transitive)
        for theta in (lim-.00002,lim,lim+.00002,46):
            ny=math.cos(math.radians(theta)); across=math.sqrt(1-ny*ny)
            # Exact equality is presented as a canonical unit-vector case;
            # far side and raw-Y traps below use independent signed diagonal cuts.
            norm=V(-across,ny,0.)
            a=g("exact role cutoff "+str((role,theta)),sole(q,normal=norm))
            expectation=theta<=lim
            mark("inclusive cosine cutoff and corresponding pure-mode consequence "+str((role,theta)),
                 a["sole_used"]==expectation and
                 a["decision_bed_reference"]==(-.13 if expectation else bed) and
                 a["mode"]==("wade" if expectation else "in_water_unproved_standing"))
            report.append((role,theta,a["sole_used"]))
            tight=f32(norm.x),f32(norm.y),f32(norm.z)
            q32=g("component-quantized, not native "+str((role,theta)),sole(q,normal=V(*tight)))
            packed.append((role,theta,a["sole_used"],q32["sole_used"],tight))
        for theta,scale,sign,expected in ((lim+.013,1.0007,-1,False),
               (lim-.013,.9993,1,True),(lim-.013,1.002,-1,False)):
            r=math.radians(theta)
            norm=V(sign*.8*math.sin(r)*scale,math.cos(r)*scale,-sign*.6*math.sin(r)*scale)
            a=g("off-axis scaled normalized proof "+str((role,theta,scale)),sole(q,normal=norm))
            if scale in (.9993,1.0007):
                mark("raw Y comparison is intentionally misleading "+str((role,theta,scale)),(norm.y>=cosine)!=expected)
            mark("norm-based pure decision or excess-length guard "+str((role,theta,scale)),a["sole_used"]==expected)
        for n in (V(0,-1,0),V(0,0,0),V(-1,0,0)):
            a=g("down/zero/wall "+str((role,n)),sole(q,normal=n))
            mark("direction doesn't count as feet "+str((role,n)),not a["sole_used"] and a["decision_bed_reference"]==bed)
        for dx,dz,expected in ((-.29,0,True),(.29,0,True),(.29,1e-7,False),(-.177,-.236,False),(-.30,0,False)):
            a=g("signed sole envelope "+str((role,dx,dz)),sole(q,position=V(dx,-.13,-9+dz)))
            mark("common .29 fixture evidence not NPC clearance "+str((role,dx,dz)),a["sole_used"]==expected)

        q0=f(role,at=V(0,-1.23,-9))
        init=g("implicit zero-tick fixture "+role,q0)["state"]
        q1=f(role,tick=1,at=q0["origin"],sole="terrain"); q_other=f(other,tick=1,at=q0["origin"],sole="terrain")
        mark("history now carries explicit owner-role "+role,init["role"]==role and init["entries"]==1)
        same=g("same-role follow-on "+role,q1,init)
        mark("same role advances without a detached start "+role,same["state"]["tick"]==1 and same["state"]["role"]==role)
        held("whole-frame role rewrite "+role,q_other,"stale_or_foreign_history",init)
        foreign=q1|{"water":q1["water"]|{"role":other}}
        held("foreign water tagged role "+role,foreign,"authored_membership_or_bed_unproved",init)
        wrong_sole=g("foreign sole tagged role "+role,sole(q1,role=other),init)
        mark("foreign sole can't replace valid bed for same receiver "+role,
             not wrong_sole["sole_used"] and wrong_sole["decision_bed_reference"]==bed and wrong_sole["state"]["role"]==role)
        late=f(role,tick=203,at=q0["origin"])
        marker=env["start"](e,late)
        held("implicit late reset "+role,late,"late_frame_requires_typed_fixture_start")
        held("marker borrowed from another role "+role,late,"foreign_or_invalid_fixture_start",start=marker|{"role":other})
        held("marker tick coerced to float "+role,late,"foreign_or_invalid_fixture_start",start=marker|{"tick":203.0})
        held("native-looking marker discriminator "+role,late,"foreign_or_invalid_fixture_start",start=marker|{"kind":"native_solver"})
        held("adding spoofed grant to marker "+role,late,"foreign_or_invalid_fixture_start",start=marker|{"authenticated":True})
        held("marker and existing history "+role,q1,"fixture_start_conflicts_with_history",old=init,start=env["start"](e,q1))
        late_result=g("matching detached marker "+role,late,start=marker)
        repeat=g("intentionally reproducible synthetic marker without history "+role,late,start=deepcopy(marker))
        mark("explicit deterministic bootstrap is not replay protection "+role,late_result==repeat and
             late_result["state"]["role"]==role and late_result["state"]["tick"]==203 and late_result["state"]["entries"]==1)
        held("returned history prevents same-tick continuation "+role,late,"stale_or_foreign_history",late_result["state"])
    q=V(0,-.82,-9)
    init=g("deep true-bed fixture",f("local_player",at=V(0,-1.23,-9)))["state"]
    pitched=g("illustrative pitched sole ignored",f("local_player",tick=1,at=q,sole="static_rock",upright=False),init)
    old_p=env["legacy_sample"](t.legacy,0,bed,q.y,active=True,on_floor=True,weight=.9,player=True)
    old_n=env["legacy_sample"](t.legacy,0,bed,q.y,active=True,on_floor=True,weight=.9,player=False)
    mark("historic Player false exit, NPC guard keeps swim, v1.1 rejects pitched support",
         old_p["depth"]==.82 and old_p["exits"]==1 and not old_p["active"] and old_n["active"] and
         pitched["state"]["active"] and not pitched["sole_used"] and pitched["decision_bed_reference"]==bed)
    route=[];hist={}
    cases=((6,True,"terrain",None),(-1,True,"terrain",None),(-7,True,"terrain",None),
           (-9,False,"static_rock",-.82),(-10,False,None,-1.),(-4,False,None,-.79),
           (-2,True,"terrain",None),(6,True,"terrain",None))
    for tick,(z,u,s,y) in enumerate(cases):
        b0=shore(0,z);at=V(0,b0 if y is None else y,z)
        a=g("shifted exact shoreline route "+str(z),f("local_player",tick=tick,at=at,bottom=b0,upright=u,sole=s),hist)
        hist=a["state"];route.append([a["mode"],hist["entries"],hist["exits"]])
    mark("one entry/exit and exact prior independent route per-step modes",
         route==[x[1:] for x in prior_out["route"]] and route[-1][1:]==[1,1])
    water=e["authored_membership"](V(420,84.08,1472.5))
    mark("independently retained nominal stream membership and deliberately synthetic deck",
         water=={"kind":"stream","level":84.5} and t.stock["bridge_deck"](420,1472.5)==-math.inf)
    mark("dataset's f32 projection is recorded, not asserted as simulation",
         len(packed)==8 and all(len(r[-1])==3 for r in packed))
    return dict(role_limits=report,component_quantization_only=packed,
                component_quantization_changes=sum(a!=b for _,_,a,b,_ in packed),
                pitched_depth_player=old_p["depth"],pitched_source_bed=bed,route=route,
                scope="normalized portable evidence only; no actual contact, physics timing, native f32 or runtime custody")

def main():
    cli=argparse.ArgumentParser()
    for k in ("author","prior-author","prior-peer","stock-git"):cli.add_argument("--"+k,type=Path,required=True)
    o=cli.parse_args()
    a=seal(o.author,NEW,RECEIPT,"source-replay.json",True)
    p=seal(o.prior_author,PRE,PRE_REC,"source-replay.json",True)
    prior=seal(o.prior_peer,PEER,PEER_REC,"independent-replay.json",False)
    mark("prior author and independent peer receipt counts",p["total"]==4019 and prior["independently_named_checks"]==279)
    mark("exact v1.1 author totals and unchanged membership count",a["total"]==8728 and a["source_membership_reference_points"]==488)
    env=runpy.run_path(str(o.author/"verify_swim_ownership.py"),run_name="portable_source_fragments")
    b=stock(o.stock_git,env["LOCKS"])
    r=audit(env,b,(o.prior_author/"swim_ownership_policy.gd").read_text(),(o.author/"swim_ownership_policy.gd").read_text(),prior)
    for d,m,pin,name,check in ((o.author,NEW,RECEIPT,"source-replay.json",True),
       (o.prior_author,PRE,PRE_REC,"source-replay.json",True),(o.prior_peer,PEER,PEER_REC,"independent-replay.json",False)):
        seal(d,m,pin,name,check)
    mark("all candidate and original file inventories reverified after peer",True)
    print(json.dumps(dict(schema="orom.lr113.a.swim-ownership-v1.1-independent-review/1",
      finding="ROLE_AND_DETACHED_START_PORTABLE_CORRECTION_CONFIRMED__NATIVE_AND_GRAFT_HOLD",
      author=NEW,source_receipt=RECEIPT,prior_author=PRE,prior_peer=PEER,stock=BASE,
      new_checks=len(CHECKS),checks=CHECKS,witness=r,native_started=False,stock_or_author_edited=False,
      current_actor_support_observed=False,real_freshness_or_scene_mount_verified=False),indent=2,sort_keys=True,allow_nan=False))
if __name__=="__main__":main()

