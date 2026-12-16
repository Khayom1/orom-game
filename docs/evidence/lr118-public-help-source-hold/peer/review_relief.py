"""Narrow independent help-desk duty-vs-presence witness. No actual staff or traveler."""
from hashlib import sha256
from pathlib import Path
import importlib.util
from itertools import product
import json
import sys

a=Path(sys.argv[1])
name="4bed3be13e8b3fb6bc94f85b11c207f60ebc88b77c419a4bb48cb4ba6e6040a8"
b=(a/"freeze-manifest.json").read_bytes()
if sha256(b).hexdigest()!=name: raise RuntimeError("manifest changed")
rows=json.loads(b)["source_files"]
for item,item_data in rows.items():
    p=a/item
    if p.is_symlink() or sha256(p.read_bytes()).hexdigest()!=item_data["sha256"]:
        raise RuntimeError("pinned file mismatch "+item)
sp=importlib.util.spec_from_file_location("official_help_desk_fixture",a/"help_desk.py"); H=importlib.util.module_from_spec(sp);sp.loader.exec_module(H)
s=H.Stamp(H.STOCK,H.SITE_PLAN,H.SITE,H.VILLAGE,H.FIXTURE,H.SAMPLE_SCENE,405,777)
a=H.Access(H.VISITOR,"clear",H.APPROACH,H.COUNTER,"centered","chest_and_eye_clear")
w=H.Weather(0,.1,.2,False,"dry")
query=H.Request("wayfinding","loop")
primary=H.Duty(H.PRIMARY,H.SITE,H.VILLAGE,405,"primary",44,(510,800),(650,670),"at_desk","local_walk_proved_in_fixture",None)
backup=H.Duty(H.RESERVE,H.SITE,H.VILLAGE,405,"substitute",58,(610,960),None,"at_desk","local_walk_proved_in_fixture",H.PRIMARY)

stale=total=unproven=0
residual=[]
for clock,presence,travel in product((640,660,815),("at_desk","away","en_route","unknown"),("local_walk_proved_in_fixture","blocked","unknown")):
    p=primary._replace(presence=presence,travel=travel)
    before=H.Observation(s,clock,"none",w,a,(p,backup))
    safe=H.preview(query,before,before._replace(closure="posted"))
    if safe.status!="fixture_capture_changed" or safe.route_sample or safe.actual_effects: raise RuntimeError("late snapshot")
    stale+=1
    out=H.preview(query,before,before)
    if out.actual_effects or out.world_status!=H.WORLD_HOLD: raise RuntimeError("fixture only!")
    if out.duty_sample=="substitute" and presence in ("at_desk","unknown"):
        unproven+=1
        residual.append(dict(clock=clock,primary_presence=presence,travel=travel,fixture_result=out.status))
    total+=1
if not unproven: raise RuntimeError("expected exact shift/prioritization witness")
print(json.dumps(dict(author_manifest=name,scoped_duty_cases=total,same_stamp_late_change_holds=stale,
                       substitute_with_no_explicit_primary_absence=unproven,residual=residual,
                       actual_authority=False),ensure_ascii=False,indent=2,sort_keys=True))
