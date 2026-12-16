"""Independent toy custody oracle: same owner and two cars is never one shared key."""
from collections import Counter
from dataclasses import replace
from hashlib import sha256
from itertools import product
from pathlib import Path
import json,runpy,sys
root=Path(sys.argv[1])
manifest="bccefa2f073e5ce0452d4e50d7f304b5ed3fbb781942e56bb32f5441d3b5dfbf"
def ck(ok,label):
    if not ok: raise RuntimeError(label)
blob=(root/"freeze-manifest.json").read_bytes()
ck(sha256(blob).hexdigest()==manifest,"author packet")
for name,row in json.loads(blob)["files"].items():
    p=root/name;ck(not p.is_symlink() and sha256(p.read_bytes()).hexdigest()==row["sha256"],name)
m=runpy.run_path(str(root/"key_custody.py"))
p=m["FIXTURE_POLICY"]; regs=p.registrations
# Deliberately unique distinct fixture world, same synthetic owner holds two keys.
pc=replace(p,world_id="lr125:world:dual_car_fixture",registrations=(regs[0],replace(regs[1],owner_id=regs[0].owner_id),regs[2]))
owner=regs[0].owner_id
v0,v1=(r.vehicle_id for r in regs[:2]); k0,k1=(r.key_id for r in regs[:2])
counts=Counter()
def request(s,cmd,v,k,a=owner):
    return m["Intent"](s,s.world_id,s.epoch,s.revision,a,v,k,cmd)
def step(s,cmd,v,k):
    o=m["project"](pc,s,(request(s,cmd,v,k),))
    ck(o.status=="candidate" and o.detached_only and o.state.revision==s.revision+1,cmd)
    ck(m["inspect"](pc,o.state) is not None,"invariants")
    counts["valid_detached_steps"]+=1
    return o.state
def held(s,*intents):
    result=m["project"](pc,s,intents)
    ck(result.status=="hold" and result.state is s and not result.cues and result.detached_only,"original state/zero cues")
    counts["atomic_or_mismatch_holds"]+=1
for car,key,other,other_key in ((v0,k0,v1,k1),(v1,k1,v0,k0)):
    s=m["initial"](pc)
    s=step(s,"take_out",car,key)
    for wrong_vehicle,wrong_key,cmd in product((car,other),(key,other_key),("unlock","start")):
        if (wrong_vehicle,wrong_key)!=(car,key):
            held(s,request(s,cmd,wrong_vehicle,wrong_key))
    held(s,request(s,"unlock",car,key,p.actor_ids[-1]))
    held(s,request(s,"unlock",car,key),request(s,"take_out",other,other_key))
    s=step(s,"unlock",car,key)
    s=step(s,"enter",car,key)
    held(s,request(s,"start",car,key)) # Becoming seated pockets the key.
    held(s,request(s,"take_out",other,other_key))
    s=step(s,"take_out",car,key)
    s=step(s,"start",car,key)
    held(s,request(s,"lock",car,key))
    ck([k.slot for k in s.keys if k.key_id==key]==["pocket"],"starter must retain and pocket same key")
    cp=m["checkpoint"](pc,s)
    rr=m["readback"](pc,cp.content,cp.expectation,active=s)
    ck(rr.status=="read_only" and rr.candidate is s and rr.installation_authorized is False,"active equal does not replace")
    counts["equal_no_replacement"]+=1
    s2=step(s,"exit",car,key)
    ck(m["readback"](pc,cp.content,cp.expectation,active=s2).status=="hold","older in-memory fixture")
    counts["stale_fixture_save_held"]+=1
print(json.dumps(dict(author_manifest=manifest,independent=dict(counts),actual_vehicle_control=False,
                      live_cas_or_Orom_save=False),sort_keys=True,indent=2))
