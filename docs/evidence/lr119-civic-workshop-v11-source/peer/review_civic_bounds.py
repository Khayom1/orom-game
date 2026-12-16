"""Independent source-only matrix against the exact workshop v1.1 static walker."""
from argparse import ArgumentParser
from copy import deepcopy
from hashlib import sha256
import importlib.util
from itertools import product
import json
from pathlib import Path

def require(x, what):
    if not x:
        raise RuntimeError(what)
p=ArgumentParser()
for k in ("candidate","author","peer","stock-git","parser-dir"):
    p.add_argument("--"+k,type=Path,required=True)
args=p.parse_args()
file=args.candidate/"verify_v1_1.py"
pin="1db6a3e6bb148c60961f4754c7ef42a80befe38681b7bddff08c81ee16f02753"
b=(args.candidate/"freeze-manifest.json").read_bytes()
require(sha256(b).hexdigest()==pin,"manifest changed")
files=json.loads(b)["files"]
for path,row in files.items():
    q=args.candidate/path
    require(not q.is_symlink() and len(q.read_bytes())==row["bytes"] and sha256(q.read_bytes()).hexdigest()==row["sha256"],path)
spec=importlib.util.spec_from_file_location("exact_workshop_verifier",file)
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
p,w,*_=mod.verify(args,lambda label,ok:require(ok,label))
V=p.Vec
head={"schema":"orom.lr119.workshop-fixture-binding/2","mode":"synthetic_local_offline_owner_pair","source":mod.BASE,
      "site":"chashmasor","capture_id":"a"*32,"world_generation":90,"site_generation":97,"life_generation":98,"frame":111}
def worker(id,role,station,pos,tag):
    return dict(id=id,site="chashmasor",job=role,goal=station,position=pos,fixture_body=tag*32,
                mode="physical",active_body=True,startup_pending=False,activity="work",arrived=True,route_points=0,trip_active=False)
def before(origin,dy,shift):
    x,y,z=origin.x,origin.y,origin.z
    foot=V(x+shift,92.+dy,z)
    a=dict(observer_position=origin,observer_body="b"*32,standing=True,on_floor=True,
           ground="clear",public_foot_path="clear",counter_los="clear",
           support=dict(binding=dict(head),surface="symbolic_original_shell_slab",at=foot,normal=V(0,1,0),layer=1),
           volume=dict(binding=dict(head),shape="symbolic_empty_aabb",minimum=V(x-.40,foot.y,z-.40),maximum=V(x+.40,94,z+.40)),
           los=dict(binding=dict(head),start=V(x,y+1.2,z),finish=V(311.8,92.02+1.2,1557.8),mask=17,offset=1.2))
    return dict(schema="orom.lr119.workshop-fixture-observation/2",binding=dict(head),phase="before",day=6,hour=10.7,
                weather=dict(rain=.002,wind=.10,fog=.10),site_built=True,near_life=True,access=a,
                staff={mod.M:worker(mod.M,"mechanic","chashmasor_staff",V(313.55,92.02,1558),"c"),
                       mod.N:worker(mod.N,"tea_host","chashmasor_assistant",V(311.8,92.02,1556.4),"d")})
count={"support_cross_product":0,"late_position_or_role_rejections":0,"nominal_only_symbolic":0}
flags=0
def test(x,y):
    global flags
    sig=deepcopy((head,x,y))
    r=w.invoke("inspect_fixture",head,x,y)
    require((head,x,y)==sig,"mutation")
    require(all(r[k] is False for k in p.AUTH_FLAGS),"live flag")
    require(all(r[k]==v for k,v in mod.HELD.items()),"authority or readiness")
    flags+=1
    return r
z=1557.8
for dy,shift,gap in product((-.019,.019,.021),(0.,.039,.041),(-.003,.027,.061)):
    a=before(V(312.55,92+dy+gap,z),dy,shift); b=deepcopy(a); b["phase"]="after"
    r=test(a,b)
    valid=abs(dy)<.020 and (0<=gap<.060) and shift<.040
    require((r["status"]=="symbolic_inquiry_geometry_only")==valid,"symbolic support bound")
    count["support_cross_product"]+=1
a=before(V(312.55,92.025,z),0.,0.)
b=deepcopy(a); b["phase"]="after"
require(test(a,b)["status"]=="symbolic_inquiry_geometry_only","nominal")
count["nominal_only_symbolic"]+=1
for who, activity in product((mod.M,mod.N),("yield","shelter","night_rest","conversation","meal")):
    b=deepcopy(a); b["phase"]="after"; b["staff"][who]["activity"]=activity
    require(test(a,b)["status"]=="held","late role")
    count["late_position_or_role_rejections"]+=1
print(json.dumps(dict(count=count,authority_and_immutability_checks=flags,native=False,frozen_author=pin),sort_keys=True,indent=2))
