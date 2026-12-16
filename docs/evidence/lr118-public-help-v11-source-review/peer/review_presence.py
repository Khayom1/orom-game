"""Independent fictional relief and absence witness matrix, not a live responder."""
from hashlib import sha256
from itertools import product
from pathlib import Path
import importlib.util
import json
import sys

root=Path(sys.argv[1])
want="b01425ce0d31d797eb4d1a685712adca353a7109a62e94630e1c902a1ba31268"
def check(x,k):
    if not x: raise RuntimeError(k)
blob=(root/"freeze-manifest.json").read_bytes()
check(sha256(blob).hexdigest()==want,"manifest")
for path,rec in json.loads(blob)["source_files"].items():
    p=root/path
    check(not p.is_symlink() and sha256(p.read_bytes()).hexdigest()==rec["sha256"],path)
p=root/"help_desk_v11.py"
spec=importlib.util.spec_from_file_location("exact_help11",p)
h=importlib.util.module_from_spec(spec);spec.loader.exec_module(h)
s=h.Stamp(h.STOCK,h.SITE_PLAN,h.SITE,h.VILLAGE,h.FIXTURE,h.SAMPLE_SCENE,405,777)
a=h.Access(h.VISITOR,"clear",h.APPROACH,h.COUNTER,"centered","chest_and_eye_clear")
w=h.Weather(0,.1,.2,False,"dry")
q=h.Request("wayfinding","loop")
primary=h.Duty(h.PRIMARY,h.SITE,h.VILLAGE,405,"primary",44,(510,800),(650,670),"at_desk","local_walk_proved_in_fixture",None)
reserve=h.Duty(h.RESERVE,h.SITE,h.VILLAGE,405,"substitute",58,(610,960),None,"at_desk","local_walk_proved_in_fixture",h.PRIMARY)

case=held=ready=0
for minute,presence,claim,scope in product((660,815),("away","en_route","at_desk","unknown"),("away","en_route"),("valid","wrong_minute","wrong_stamp","wrong_pair","missing")):
    pp=primary._replace(presence=presence)
    ab=h.Absence(s,minute,h.PRIMARY,h.RESERVE,claim,"independent_presence_fixture","not_at_public_counter_in_fixture")
    if scope=="wrong_minute": ab=ab._replace(minute=minute+1)
    if scope=="wrong_stamp": ab=ab._replace(stamp=h.Stamp(*s))
    if scope=="wrong_pair": ab=ab._replace(relief=h.PRIMARY)
    if scope=="missing": ab=None
    c=h.Observation(s,minute,"none",w,a,(pp,reserve),ab)
    r=h.preview(q,c,c)
    good=scope=="valid" and presence==claim
    check(r.actual_effects==() and r.world_status==h.WORLD_HOLD,"side effect")
    check((r.duty_sample=="substitute" and bool(r.route_sample))==good,"unproven relief")
    z=h.preview(q,c,c._replace(closure="posted"))
    check(not z.route_sample and not z.duty_sample and z.actual_effects==(),"late closure leaked")
    ready+=int(good); held+=int(not good); case+=1
print(json.dumps(dict(source_manifest=want,pairs=case,valid_symbolic=ready,relief_held=held,late_closure_held=case,actual_authority=False),
                      indent=2,sort_keys=True))
