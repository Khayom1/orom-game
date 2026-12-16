from argparse import ArgumentParser
from dataclasses import replace
from hashlib import sha256
import importlib.util
from itertools import product
from pathlib import Path
import json
import sys
from collections import Counter

p=ArgumentParser()
p.add_argument("module",type=Path)
a=p.parse_args()
if sha256(a.module.read_bytes()).hexdigest()!="357b5f0636a9a1398a055f3794a8cdb7b7236d21c057093c8d68d4512d06e6a4":
    raise ValueError("wrong exact checker")
spec=importlib.util.spec_from_file_location("orom126_lineage_review",a.module)
m=importlib.util.module_from_spec(spec)
sys.modules[spec.name]=m
spec.loader.exec_module(m)
counts=Counter()
L=m.Ledger()
now=1008
k=1 # exercise the second owner and distinct key/bay
s=m.fleet(4)
s=replace(s,cars=(s.cars[0],replace(s.cars[k],latch_fixture="review_ready")),
    keys=(s.keys[0],replace(s.keys[k],slot="held")))
wire=m.snapshot(s)
forks=[m.restore(wire) for _ in range(6)]
if len({id(x.lineage) for x in forks})!=6 or len({m.snapshot(x) for x in forks})!=1:
    raise ValueError("restore branch separation or deterministic content")
vr=m.VEHICLES[k]
ac=m.OWNERS[k]
observ=[]
for f in forks:
    x=m.examine(f,now,(m.sight(f,k,now),),L,4)
    y=m.Custody(4,f.revision,now,ac,m.KEYS[k],"held",True,f.lineage)
    z=m.LatchWitness(f.lineage,4,f.revision,now,ac,vr,True)
    observ.append((x,y,z))
for operation in ("entry_review","start_review"):
    for target,look,hold,latch in product(range(6),repeat=4):
        f=forks[target]; b=m.snapshot(f)
        q=m.Intent(ac,operation,vr,observ[look][0],observ[hold][1],"preview_peer_check",observ[latch][2])
        r=m.preview(f,now,(q,),L,4)[0]
        expect=(target==look==hold and (operation=="entry_review" or target==latch))
        if (r.code=="owner_key_identity_preview_only")!=expect or r.effect or b!=m.snapshot(f):
            raise ValueError((operation,target,look,hold,latch,r))
        counts[operation+("_preview_only" if expect else "_held")]+=1
q=m.Intent(ac,"start_review",vr,*observ[0][:2],"preview_peer_stamp",observ[0][2])
for field in ("actor","operation","resource","choice_id"):
    for v in ([], {}, ("sim125",), {"bad"}, b"sim125", None, False, 17):
        r=m.preview(forks[0],now,(q,replace(q,**{field:v})),L,4)
        if len(r)!=2 or any(x.effect or x.code!="batch_untyped_duplicate_or_foreign" for x in r):
            raise ValueError((field,v,r))
        counts["malformed_batch_held"]+=1
alternatives=(wire+b"\r\n",b"\xef\xbb\xbf"+wire,wire.decode().encode("utf-16-be"),
              wire.replace(b'"fixture_only":true',b'"fixture_only":true,"fixture_only":true'),
              wire.replace(b'"revision":1',b'"revision":1.0'),
              wire.replace(b'"day":4',b'"day":4e0'),
              wire[:-1],b'['*1800+b']'*1800)
for data in alternatives:
    if data==wire:
        raise ValueError("fixture alteration missing")
    try:
        m.restore(data)
    except m.Refused:
        counts["alternate_wire_held"]+=1
    else:
        raise ValueError("made alternate wire an admitted candidate")
print(json.dumps({"schema":"orom.lr125.fixture-lineage-root-peer/1","counts":dict(sorted(counts.items())),
    "boundary":"typed in-process detached scenario with no actual save, listener, key or actuator authority"},sort_keys=True,indent=2))
