"""Independent synthetic identity/key namespace check, no mechanism or actual admission."""
from dataclasses import replace
from hashlib import sha256
from itertools import product
from pathlib import Path
import importlib.util
import json,runpy,sys

a,k=map(Path,sys.argv[1:3])
m="5b03c0fec6e983788cbb361c56179264a804a0b02b5e780628cf303d7208bafe"
km="bccefa2f073e5ce0452d4e50d7f304b5ed3fbb781942e56bb32f5441d3b5dfbf"
def ck(ok,name):
    if not ok: raise RuntimeError(name)
def bind(home,pin):
    b=(home/"freeze-manifest.json").read_bytes()
    ck(sha256(b).hexdigest()==pin,"manifest")
    for p,record in json.loads(b)["files"].items():
        f=home/p;ck(not f.is_symlink() and sha256(f.read_bytes()).hexdigest()==record["sha256"],"exact "+p)
bind(a,m);bind(k,km)
p=a/"verify_vehicle_identity.py"
s=importlib.util.spec_from_file_location("source_identity_oracle",p); t=importlib.util.module_from_spec(s);s.loader.exec_module(t)
v,source,raw,reg,_=t.load()
cases=t.Cases(v,source,raw,reg)
policy=runpy.run_path(str(k/"key_custody.py"))["FIXTURE_POLICY"]
ck({r.vehicle_id:r.owner_id for r in policy.registrations}=={i:x.owner for i,x in reg.vehicles.items()},
   "common namespaced reference only")
scope=cases.cut
mem=cases.memory()
facts={"with_proof_refs":0,"no_proof_inspect":0,"held":0}
for age,binding,shape in product((0,120,121),(False,True),("fixed","swapped","duplicate","dirty")):
    rows=list(cases.rows)
    if shape=="swapped":
        p0,p1=rows[0].seen_plate,rows[1].seen_plate
        rows[0]=replace(rows[0],seen_plate=p1)
        rows[1]=replace(rows[1],seen_plate=p0)
    if shape=="duplicate":
        rows[1]=replace(rows[1],seen_plate=rows[0].seen_plate)
    if shape=="dirty":
        rows[0]=replace(rows[0],plate_state="dirty",seen_plate=None)
    first=v.Capture(scope,"initial",tuple(rows))
    last=v.Capture(scope,"terminal",tuple(reversed(rows)))
    y=v.recognize(reg,scope,t.A0,cases.memory(age=age),first,last,cases.binding if binding else None)
    ck(all(getattr(y,f) is False for f in cases.flags),"any authority flag")
    expected=age<=120 and shape=="fixed" and binding
    ck((y.stable_vehicle_reference==t.V0)==expected,"recognition ambiguity or age")
    if expected: facts["with_proof_refs"]+=1
    elif y.state.startswith("inspect_"): facts["no_proof_inspect"]+=1
    else:facts["held"]+=1
print(json.dumps(dict(identity_manifest=m,independent_ambiguous_cases=sum(facts.values()),output=facts,
                      matched_only_synthetic_owner_vehicle_id_pairs=len(policy.registrations),
                      key_was_never_projected_or_actuated=True,actual_authority=False),sort_keys=True,indent=2))
