"""Standalone independent occupied-home/duty cross-check, never a live role."""
from hashlib import sha256
from itertools import product
import importlib.util
import json
from pathlib import Path
import argparse

f=argparse.ArgumentParser()
for name in ("author","shared","stock-git","stock-dir","roster-dir"):
    f.add_argument("--"+name,type=Path,required=True)
a=f.parse_args()
src=a.author
want="798d823bd80d9d573ff1d434129ad9a2dae524b45bdbcbeba145f3bce2cedca1"
def check(x,why):
    if not x: raise RuntimeError(why)
def pin(p,h):
    check(not p.is_symlink() and sha256(p.read_bytes()).hexdigest()==h,p.name)
blob=(src/"freeze-manifest.json").read_bytes()
check(sha256(blob).hexdigest()==want,"manifest")
manifest=json.loads(blob)
for path,row in manifest["files"].items(): pin(src/path,row["sha256"])
v=src/"replay_presence.py"
spec=importlib.util.spec_from_file_location("frozen_author_presence",v)
r=importlib.util.module_from_spec(spec);spec.loader.exec_module(r)
A,P,c,_,_=r.deps(a)
cases=current=stale=dupes=0
for actor,stock in sorted(c.stock_homes.items()):
    now=P.Moment("fixture_peer_role_floor",88,321,stock.site)
    f=P.Frame(now)
    i=A.Intent(now,actor,f,True,False,False)
    private=A.Presence(now,actor,"own_bed",stock.bed,stock.room_index)
    for kind,delta in product(("work","school"),(-1,0,1,3)):
        member=A.Presence(now,actor,kind,None,None,A.RoleWindow(317,now.second+delta))
        one=A.resolve(c,now,A.Snapshot(now,False,(member,),(i,)),trace_focus=actor)
        check(all(v is False for v in one.as_record()["effects"].values()),"no actions")
        if delta<=0:
            check(one.status=="hold_snapshot" and not one.decisions and one.trace is None,"expired duty")
            stale+=1
        else:
            check(one.status=="reviewed_fixture" and one.decisions[0].pattern=="none" and
                  one.trace.before_presence_class==one.trace.after_presence_class==kind,"duty does not qualify presence at home")
            current+=1
        for pair in ((private,member),(member,private)):
            overlap=A.resolve(c,now,A.Snapshot(now,False,pair,(i,)),trace_focus=actor)
            check(overlap.status=="hold_snapshot" and not overlap.decisions and overlap.trace is None,"double occupancy, regardless of stable order")
            dupes+=1
        cases+=1
print(json.dumps(dict(author_manifest=want,duty_cases=cases,compatible_absences=current,stale_absences_held=stale,
                      duplicate_or_stale_occupancy_order_cases_held=dupes,native=False),sort_keys=True,indent=2))
