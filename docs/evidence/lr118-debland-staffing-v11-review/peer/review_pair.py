"""Independent fixture epoch/terminal/canonical-data replay. No attendance."""
from copy import deepcopy
from hashlib import sha256
from itertools import product
import importlib.util
from pathlib import Path
import json,sys
src,old=map(Path,sys.argv[1:3])
exact_manifest="91013e529da8fc6b70530231bc0e507076f240490d6cacf27d01a4d808743547"
def check(ok,label):
    if not ok: raise RuntimeError(label)
def load(p,name):
    d=importlib.util.spec_from_file_location(name,p)
    o=importlib.util.module_from_spec(d);sys.modules[name]=o
    d.loader.exec_module(o);return o
b=(src/"freeze-manifest.json").read_bytes()
check(sha256(b).hexdigest()==exact_manifest,"manifest")
for k,v in json.loads(b)["source_files"].items():
    q=src/k
    check(not q.is_symlink() and sha256(q.read_bytes()).hexdigest()==v["sha256"],k)
v=load(src/"verify_school_v11.py","source_school11")
o=load(old/"verify_school_pilot.py","old_school_recipe")
s=v.A.fixture_stamp(7,98,11)
model=v.A.SchoolPilot(o.ROSTER.read_bytes())
n=late=positives=0
for when,blocked,who in product((479,480,719,720,779,780,929,930),(False,True),(o.AM,o.PM,o.GUL)):
    p=v.bridge(o.packet(o.STAMP,minute=when,reports=[o.report(who)]))
    p["access"]["path_boundary"]="blocked" if blocked else "fixture_clear"
    good=v.serialize(p)
    nominal=model.read(*v.pair(good,s))
    expected="outside_authored_board_window" if when<480 or when>=930 else ("hold_unverified_school_access" if blocked else "reference_window_but_no_assigned_staff_or_enrollees")
    check(v.safe(nominal) and nominal["status"]==expected,"exact nominal reference or hold; no effect")
    positives+=1
    for key, updater in (
        ("minute",lambda q:q.update(minute=(when+1439)%1440)),
        ("visibility",lambda q:q["access"].update(path_boundary="fixture_clear" if blocked else "blocked")),
        ("identity",lambda q:q["reports"][0].update(family="not_the_household")),
        ("weather",lambda q:q["weather"].update(rain=.7)),
    ):
        detached=deepcopy(p);updater(detached)
        got=model.read(*v.pair(good,s,v.serialize(detached)))
        check(v.blank(got) and got["status"]=="fixture_payload_changed_at_terminal",key)
        late+=1
    for encoding in (good.replace(b'"minute":',b'"minute":0,"minute":',1), b" "+good):
        check(v.blank(model.read(*v.pair(encoding,s))),"noncanonical")
        n+=1
print(json.dumps(dict(manifest=exact_manifest,nominal_effects_false=positives,terminal_rejections=late,
                      invalid_canonical_refusals=n,live=False),sort_keys=True,indent=2))
