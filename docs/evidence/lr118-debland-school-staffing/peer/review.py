import importlib.util
from pathlib import Path
from hashlib import sha256
import json
import sys

root=Path(sys.argv[1])
manifest="f26f9904d20fbc36b12b08a4a811964baa5a5015256d33b3d5c54ec6c84c1826"
raw=(root/"freeze-manifest.json").read_bytes()
if sha256(raw).hexdigest()!=manifest: raise RuntimeError("expected exact author packet")
for name,row in json.loads(raw)["files"].items():
    f=root/name
    if f.is_symlink() or sha256(f.read_bytes()).hexdigest()!=row["sha256"]: raise RuntimeError(name)
spec=importlib.util.spec_from_file_location("frozen_school_verifier",root/"verify_school_pilot.py")
v=importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)

def check(x,label):
    if not x: raise RuntimeError(label)
def run(kind):
    p=v.packet(reports=[v.report()])
    n=0
    s=v.STAMP
    model=v.A.SchoolPilot(v.ROSTER.read_bytes())
    def current():
        nonlocal n
        n+=1
        if n==3:
            if kind=="closure": p["closure"]="fixture_local_pause"
            if kind=="outside_time": p["minute"]=100
            if kind=="rain": p["weather"]["rain"]=.7
            if kind=="path": p["access"]["path_boundary"]="blocked"
            if kind=="identity": p["reports"][0]["family"]="false_family"
        return s
    old=model.read(s,current,lambda:p)
    new=model.evaluate(s,p)
    check(n==3 and v.safe(old) and v.safe(new),"fixture only")
    check(old["status"]!=new["status"],kind)
    return [kind,old["status"],new["status"]]
print(json.dumps(dict(author_manifest=manifest,synthetic_terminal_residues=[run(x) for x in ("closure","outside_time","rain","path","identity")],
                      real_staff_or_attendance=False),ensure_ascii=False,indent=2,sort_keys=True))
