"""Independent standing-body envelope matrix on an inert earlier fixture source."""
from decimal import Decimal
from hashlib import sha256
from itertools import product
from pathlib import Path
import importlib.util
import json
import sys

root, predecessor = map(Path,sys.argv[1:3])
manifest="5db416c6083e7db1182fbd48f962bcefcafb60edfb98544375c69b176f10aa7f"
source="9d4ee9b5825e9d0024998d62cf6f6b5166338379d22b5f5068639baf9b232161"
report="8411669ce8f07c369d5a597d32c7d2e4077f020b30630c4ea5c8e1a4500e985a"
def require(ok,label):
    if not ok: raise RuntimeError(label)
def pin(path,digest):
    require(sha256(path.read_bytes()).hexdigest()==digest,"pin "+path.name)
def load(path,name):
    spec=importlib.util.spec_from_file_location(name,path)
    obj=importlib.util.module_from_spec(spec)
    sys.modules[name]=obj
    spec.loader.exec_module(obj)
    return obj
pin(root/"freeze-manifest.json",manifest)
pin(root/"clinic_pilot.py",source)
pin(predecessor/"independent-clinic-v11-result.json",report)
m=load(root/"clinic_pilot.py","clinic_geometry_v12")
r=load(predecessor/"review_clinic_v11_independent.py","earlier_clinic_independent")
s=m.stamp_fixture(71,38,112)
n=holds=0
for dx,dz,dy,state in product(("0.11","0.42","0.59","0.61"),("0.00","0.42","0.59"),("0.08","1.67","1.74"),("claimed_present","away","unknown")):
    dx,dz,dy=map(Decimal,(dx,dz,dy))
    p=r.packet(m,s)
    for j,who in enumerate(r.STAFF):
        row=json.loads(p["presence"][who].wire)
        row["position"]=[-208.44,34.19,799.83] if j==0 else [float(Decimal("-208.44")+dx),float(Decimal("34.19")+dy),float(Decimal("799.83")+dz)]
        row["state"]="claimed_present" if j==0 else state
        p["presence"][who]=m.fixture_row(s,"presence",row)
    got=m.assess(s,p)
    expected=state=="claimed_present" and dx*dx+dz*dz<Decimal(".60")**2 and dy<Decimal("1.70")
    if expected:
        require(got["reason"]=="invalid_fixture" and got["field"]=="colliding hypothetical bodies","overlap result")
        holds+=1
    else:
        require("availability" in got and not got["availability"]["live_open"] and
                all(rec["assigned_clinic_role"] is None for rec in got["candidates"].values()),"symbolic or inactive shape only")
    require(all(got[key] is False for key in r.DENIED),"authority never")
    n+=1
print(json.dumps(dict(exact_author=manifest,decimal_overlap_oracle_checks=n,standing_claim_pairs_held=holds,
                      native=False,active_authorization=False),sort_keys=True,indent=2))
