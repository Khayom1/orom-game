"""Independent callback-boundary replay from an exact portable GDScript projection."""
import json
from itertools import product
from hashlib import sha256
from pathlib import Path
import importlib.util
import sys

a=Path(sys.argv[1])
manifest="fe0bdfee30094e360b85f09235e7248a839dcd21124afbbe05e80daed753135e"
def ck(ok,label):
    if not ok: raise RuntimeError(label)
def pin(p,h):
    b=p.read_bytes()
    ck(not p.is_symlink() and sha256(b).hexdigest()==h,p.name)
    return b
pin(a/"freeze-manifest.json",manifest)
path=a/"tests/replay_v35.py"
pin(path,"5df690bd173c6f227ac2fb5802123ab2df311ec9a4d30cb2c790b57329f3778a")
s=importlib.util.spec_from_file_location("exact_v35_replay",path)
m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
new=pin(a/m.SRC,"703b7d5d4aa7d8b74618e945394b6996fec7ee17318aa4a6d611b8113955a12d").decode()
peer,v,_=m.input_and_build(new)
count={"prospective_success_late_frame_holds":0,"normal_same_fixture_passes":0,"ordinary_transit_no_gate_call":0}
for car,back in product((False,True),repeat=2):
    x=m.setup(peer,v,"chikal_north_enter",car,return_half=back)
    original=x.env["_observe_gate"]
    saves=[]
    def wrapped(*q):
        result=original(*q)
        ck(bool(result),"successful provisional record before late engine step")
        saves.append(result)
        x.o.frame=82
        return result
    x.env["_observe_gate"]=wrapped
    ck(x.run() is None and len(saves)==1 and x.snap()==x.before and not x.drafts and
       x.env["_entry_tainted_frame"]==81,"late frame mutated accepted observations")
    count["prospective_success_late_frame_holds"]+=1
    y=m.setup(peer,v,"chikal_north_enter",car,return_half=back)
    ck(y.run()=="accepted_with_gate" and y.snap()["gate_count"]==1 and y.env["_entry_tainted_frame"]==-1,"valid gate")
    count["normal_same_fixture_passes"]+=1
    z=m.setup(peer,v,"chikal_north_enter",car,return_half=back,transit=True)
    def unexpected(*q):
        raise RuntimeError("out of reach should not query the gate")
    z.env["_observe_gate"]=unexpected
    ck(z.run()=="accepted_without_gate" and z.snap()["gate_count"]==0 and z.env["_entry_tainted_frame"]==-1,"ordinary transit")
    count["ordinary_transit_no_gate_call"]+=1
print(json.dumps(dict(candidate_manifest=manifest,checks=count,actual_physics_or_device=False),sort_keys=True,indent=2))
