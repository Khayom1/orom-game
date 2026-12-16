#!/usr/bin/env python3
"""Independent route/tariff matrix for LR126 fictional transit."""
from argparse import ArgumentParser
from collections import Counter
from dataclasses import asdict, replace
from hashlib import sha256
import importlib.util
from itertools import product
import json
from pathlib import Path
import sys

P = ArgumentParser()
P.add_argument("--candidate", type=Path, required=True)
P.add_argument("--lr117", type=Path, required=True)
P.add_argument("--lr125", type=Path, required=True)
A = P.parse_args()
S = A.candidate / "hire_transit.py"
if sha256(S.read_bytes()).hexdigest() != "eb57daef37e61fbc4fc59cb5e3576daaa67df20d69a750cb959530b1d5205bdf":
    raise SystemExit("wrong exact source")
spec = importlib.util.spec_from_file_location("lr126_hire_peer_target", S)
m = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = m
spec.loader.exec_module(m)
lr117, lr125 = A.lr117.read_bytes(), A.lr125.read_bytes()
deps = m.predeclare_sources(lr117, lr125)
raw = (A.candidate / "fictional_service_fixture.json").read_bytes()
if sha256(raw).hexdigest() != "76860d9f2a55e243e2163b3c002e452a585fc2a5baf3d8621682eb65f302ae80":
    raise SystemExit("wrong exact fixture")
plan = m.load_service_fixture(raw, deps)
rows = Counter()
scope = "lr126:scope:counterfactual_peer"
stock = (
    ("taxi", "taxi_a", "lr125:vehicle:hire_taxi_01", (0,10,23), tuple(range(475,906)), ((480,660),(720,900)), 5, 4),
    ("minibus", "minibus_b", "lr125:vehicle:hire_minibus_01", (0,8,19,28), tuple(x+d for x in (495,555,615,735,795,855) for d in (-1,0,1)), ((480,665),(720,900)), 6, 12),
)
ready="fare_and_timetable_reference_only"
for mode, driver, car, offsets, starts, shifts, tariff, seats in stock:
    line=f"lr126:line:symbolic_{mode}"
    for first, i, j, party in product(starts, range(len(offsets)), range(len(offsets)), (1,4,5,12,13)):
        cut_min = first if mode=="taxi" else first+offsets[i]
        dep=cut_min
        arr=first+offsets[j]-(offsets[i] if mode=="taxi" else 0)
        last = arr if mode=="taxi" else first+28
        exact_shift = next((k for k,(s,e) in enumerate(shifts) if s<=first<last<=e),None)
        cut=m.Cut(plan,scope,1,18,max(0,cut_min-5))
        stops=[f"lr126:stop:{'taxi' if mode=='taxi' else 'bus'}_{chr(97+k)}" for k in range(len(offsets))]
        task=m.Intent(line, stops[i], stops[j], dep, party)
        duty=f"lr126:duty:{mode}_{'afternoon' if exact_shift==1 else 'morning'}"
        ev=m.Evidence(cut,"initial",line,duty,"lr126:operator:"+driver,car,mode,"ready_fixture","clear","clear","clear",tariff,"pending_requests" if mode=="taxi" else "waiting_people",0,0)
        terminal=replace(ev,phase="terminal")
        allowed=(i<j and exact_shift is not None and party<=seats and
                 (mode=="taxi" or first in (495,555,615,735,795,855)))
        r=m.inspect_hire(plan,cut,task,ev,terminal)
        if (r.status==ready)!=allowed or any(v for k,v in asdict(r).items() if k.startswith("may_") or k=="actual_real_or_native_authority"):
            raise ValueError((mode, first,i,j,party,r,allowed))
        rows[mode+("_reference" if allowed else "_hold")]+=1
        if allowed:
            fare = (4+2*(j-i)) if mode=="taxi" else 3*party
            if (r.fare_units,r.departure_reference,r.limited_arrival_reference,r.anonymous_waiting_reference)!=(fare,dep,arr,0):
                raise ValueError((mode, first,i,j,party,r))
            clone=m.Cut(plan,scope,1,18,cut.minute)
            for altered in (replace(terminal,cut=clone), replace(terminal,fare_version=tariff+1)):
                issue=m.inspect_hire(plan,cut,task,ev,altered)
                if issue.status==ready or issue.fare_units is not None:
                    raise ValueError("foreign cut/changed terminal released")
                rows["disagreeing_bookends_held"]+=1

print(json.dumps({"schema":"orom.lr126.peer.route-matrix/1","checks":dict(sorted(rows.items())),"scope":"fictional timetable and fare references; no trusted sensor/adapter, actual operator, availability, fare collection, or native integration"}, indent=2, sort_keys=True))
