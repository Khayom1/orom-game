"""Independent triangle-depth, contact-event, retirement and integrity checks."""
from __future__ import annotations

import copy
import json
import math
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent
DOCS = HERE.parents[2] / "docs" / "evidence" / "jarvis3" / HERE.name
TTL = [210,94,26]


def require(ok, why):
    if not ok:
        raise ValueError(why)


def unpack(a):
    return [x/1e6 for x in a]


def analytic(x,z):
    line = 1.1+.58*math.sin(.47*x)+.18*math.sin(1.12*x)+.82*math.sin(.091*x)
    d = z-line
    raw = max(-3.6,min(.82,d*.119 + min(d+2.5,0)*.074))
    return raw+.017*math.sin(1.7*x+.8*z)+.012*math.sin(.67*x-1.65*z)


def triangle_height(x,z):
    i, j = math.floor(4*x), math.floor(4*z)
    fx,fz = 4*x-i,4*z-j
    a,b,c,d = [analytic((i+u)/4,(j+v)/4) for u,v in ((0,0),(1,0),(1,1),(0,1))]
    return ((1-fx)*a + (fx-fz)*b + fz*c) if fx >= fz else ((1-fz)*a + fx*c + (fz-fx)*d)


def classify(d):
    return "water" if d >= .065 else "guard" if d > -.065 else "wet" if d >= -.245 else "dry"


def verify_contacts(case):
    level, = unpack([case["water_level"]])
    counts = {k:0 for k in ("dry","wet","water","guard")}
    require(len(case["walking"]) == 12,"missing foot probe")
    for j, e in enumerate(case["walking"]):
        x,y,z = unpack(e["p"])
        b = triangle_height(x,z)
        require(abs(y-b) < 50e-6 and abs(level-y-e["depth"]/1e6)<2e-6,"foot mesh depth")
        require(e["tick"] == 26+12*j and e["side"] == (-1 if not j%2 else 1),"foot sequence")
        require(e["kind"] == classify(level-b),"classification")
        counts[e["kind"]] += 1
    require(case["by_material"] == counts,"class report")
    require(len(case["stone"]) == 4,"missing rock contact")
    last = 0
    for i,e in enumerate(case["stone"]):
        x,y,z = unpack(e["p"])
        require(e["tick"] > last,"rock time")
        last = e["tick"]
        require(abs(y-level) < 1e-6 and abs(level-triangle_height(x,z)-e["depth"]/1e6)<30e-6,"stone mesh depth")
        require(0 < e["segment_fraction"] <= 1_000_000 and e["depth"] >= 65_000,"invalid water contact")
        if i < 2:
            require(e["kind"] == "skip" and e["skip_count"] == i+1 and e["depth"] >= 140_000
                    and e["planar_speed"] >= 2_800_000 and 180_000 <= e["fall_speed"] <= .33*e["planar_speed"],
                    "implausible skip")
        else:
            require(e["kind"] == "sink" and e["skip_count"] == (2 if i==2 else 0),"sink gate")


def verify_pool(case):
    events = [[],[],[]]
    level = case["water_level"]
    for e in case["walking"]:
        if e["kind"] == "water":
            p = [e["p"][0],level,e["p"][2]]
            events[1].append((e["tick"],"wade",p))
            events[2].append((e["tick"],"wade",p))
        elif e["kind"] != "guard":
            events[0].append((e["tick"],e["kind"],e["p"]))
    for e in case["stone"]:
        events[1].append((e["tick"],e["kind"],e["p"]))
        if e["kind"] == "sink" or e["fall_speed"]*0.42 >= 480_000:
            events[2].append((e["tick"],e["kind"],e["p"]))
    for k in range(3):
        events[k].sort()
    for snap in case["gallery"]:
        k = snap["tick"]
        for lane,inferred in enumerate(events):
            s = [(r["birth"],r["variant"],r["p"]) for r in snap["lanes"][lane]]
            valid = [(birth,kind,p) for birth,kind,p in inferred if 0 <= k-birth < TTL[lane]]
            require(sorted(s) == valid,"unexpected birth or expiry")
            for r in snap["lanes"][lane]:
                require(abs((k-r["birth"])/TTL[lane]-r["age"]/1e6)<1e-6,"wrong visual age")
    for k,a,b,c in case["history"]:
        require([a,b,c] == [sum(0 <= k-v[0] < TTL[i] for v in events[i]) for i in range(3)],"counter drift")
    budget = case["budgets"]
    inferred_peak = [max(sum(0 <= k-v[0] < TTL[i] for v in events[i]) for k in range(385)) for i in range(3)]
    require(budget["accepted"] == budget["retired"] == [len(s) for s in events] and budget["peak"] == inferred_peak,
            "budget or retirement")
    require(budget["pool_capacity"] == [20,10,8] and budget["cue_triangles_upper_bound"] == 1408
            and budget["max_queries_per_tick"] <= 3 and budget["draw_nodes"] == 6,"resource budget")


class Evidence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.raw = (DOCS/"fixture.json").read_bytes()
        cls.data = json.loads(cls.raw)
        cls.receipt = json.loads((DOCS/"receipt.json").read_bytes())

    def test_native_binding(self):
        import hashlib
        self.assertEqual(hashlib.sha256(self.raw).hexdigest(),self.receipt["trace_sha256"])
        self.assertEqual(self.data["checks"],3191)
        self.assertEqual(self.data["sim_hz"],60)
        self.assertEqual(self.data["renderer"],"") # dummy, not an acceptance test for GPU pixels

    def test_independent_raycast_triangles_and_categories(self):
        for name in ("calm","raised"):
            with self.subTest(name=name):
                verify_contacts(self.data[name])

    def test_waterline_profile_reclassifies_independent_of_inputs(self):
        calm,raised = (self.data[k] for k in ("calm","raised"))
        for a,b in zip(calm["walking"],raised["walking"]):
            self.assertEqual((a["p"],a["tick"],a["side"]),(b["p"],b["tick"],b["side"]))
            self.assertEqual(b["depth"]-a["depth"],120_000)
        self.assertGreater(calm["by_material"]["dry"],raised["by_material"]["dry"])
        self.assertLess(calm["by_material"]["water"],raised["by_material"]["water"])

    def test_independent_birth_retirement_oracle(self):
        for name in ("calm","raised"):
            with self.subTest(name=name):
                verify_pool(self.data[name])

    def test_capacity_controls(self):
        controls = self.data["controls"]
        self.assertEqual(controls["accepted"],[20,10,8])
        self.assertEqual(controls["peak"],controls["accepted"])
        self.assertEqual(controls["dropped"],[153]*3)
        self.assertEqual(controls["retired_before_reuse"],controls["accepted"])
        self.assertEqual(controls["recycled"],3)

    def test_faults_are_observable(self):
        functions = [
            (verify_contacts,lambda d:d["walking"][3].update(kind="water")),
            (verify_contacts,lambda d:d["walking"][3]["p"].__setitem__(1,900_000)),
            (verify_contacts,lambda d:d["stone"][1].update(tick=d["stone"][0]["tick"])),
            (verify_contacts,lambda d:d["stone"][1].update(segment_fraction=1_000_001)),
            (verify_pool,lambda d:d["gallery"][0]["lanes"][0].pop()),
            (verify_pool,lambda d:d["gallery"][3]["lanes"][0].append(copy.deepcopy(d["gallery"][0]["lanes"][0][0]))),
            (verify_pool,lambda d:d["budgets"].update(peak=[50,0,99])),
        ]
        for index,(fn,mutate) in enumerate(functions):
            d = copy.deepcopy(self.data["calm"])
            mutate(d)
            with self.subTest(idx=index), self.assertRaises(ValueError):
                fn(d)


if __name__ == "__main__":
    unittest.main(verbosity=2)
