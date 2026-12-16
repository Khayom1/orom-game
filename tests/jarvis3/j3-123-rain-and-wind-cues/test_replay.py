"""Independent integer weather, spatial landing and pool accounting oracle."""
from __future__ import annotations

import copy
import hashlib
import json
import math
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent
DOCS = HERE.parents[2] / "docs" / "evidence" / "jarvis3" / HERE.name


def ensure(ok, label):
    if not ok:
        raise ValueError(label)


def tiles(x,z):
    return math.floor(x/0.44), math.floor(z/0.44)


def gust(current, wanted):
    gap = wanted-current
    if not gap:
        return current
    step = (21*abs(gap)+199)//200
    if gap > 0:
        return current + min(560,step)
    return current - min(720,step)


def verify_envelope(case):
    wind = wet = remaining = serial = 0
    for i,row in enumerate(case["ticks"],1):
        tick,enabled,rain,wanted,got_wind,got_wet,n_drops,n_pulses,queries,issued,sequence,phases = row
        ensure(i == tick and enabled in (0,1) and 0 <= rain <= 10000 and 0 <= wanted <= 10000,"frame/schema")
        if enabled:
            wind = gust(wind,wanted)
            wet = min(wet+62,rain) if rain > wet else max(wet-76,rain)
            now,remaining = divmod(remaining+54*rain,600_000)
            serial += now
        else:
            wind = wet = remaining = now = 0
            ensure(rain == wanted == n_drops == n_pulses == queries == 0,"off leakage")
        ensure([wind,wet,now,serial] == [got_wind,got_wet,issued,sequence],"illegal state, rate or toggle")
        ensure(0 <= n_drops <= 24 and 0 <= n_pulses <= 12 and 0 <= queries <= 4,"capacity")
        ensure(phases and len(phases)==3 and min(phases)>=0 and sum(phases)==n_pulses,"flipbook phases")
    for snapshot in case["snapshots"]:
        row = case["ticks"][snapshot["tick"]-1]
        ensure(snapshot["wind_bp"] == row[4] and snapshot["wet_bp"] == row[5],"snapshot continuity")
        ensure(abs(snapshot["shader_sway_um"] - row[4]*4.5) <= 1,"shader input not coupled")
        ensure(len(snapshot["raindrops"]) == row[6] and len(snapshot["pulses"]) == row[7],"visible slots")
        for _,p,age,phase in snapshot["pulses"]:
            ensure(0 <= age < 24 and phase == age//8 and p[1] == 12_000, "flipbook location or age")


def verify_landings(case):
    observed_ids = set()
    cells = {}
    published = {}
    expected_by_tick = {}
    for tick,drop,kind,p,cue,flying,side_um_s in case["landings"]:
        enabled, speed = case["ticks"][tick-1][1:5:3]
        ensure(enabled and drop not in observed_ids and 0 < flying <= 45,"off, late or duplicate landing")
        ensure(0 <= side_um_s <= 1_550_000 and abs(side_um_s - speed*155) <= 3,"non-coupled drift")
        observed_ids.add(drop)
        x,y,z = (a/1_000_000 for a in p)
        ensure(abs(x)<=3.45 and abs(z)<=2.48,"out of pad")
        metric = ((x+.23)/1.68)**2 + ((z-.16)/1.02)**2
        if kind == "clay":
            ensure(abs(y)<2e-6 and cue == "none","phantom ring on dry hit")
        else:
            ensure(kind=="puddle" and abs(y-.012)<2e-6 and metric<=1.00001,"outside puddle")
            cell = tiles(x,z)
            if metric > .780001:
                ensure(cue=="edge","unclipped edge admission")
            elif cue in ("ring","cell"):
                # Reset on disabled tick; stale cell occupation cannot survive.
                prev = cells.get(cell, -10000)
                active = tick-prev < 24 and all(r[1] for r in case["ticks"][max(0,prev-1):tick])
                ensure(active == (cue=="cell"),"unexpected cell coalescing")
                if cue == "ring":
                    cells[cell] = tick
                    published[drop] = (tick,p)
            else:
                ensure(cue == "full","unrecognized puddle resolution")
        expected_by_tick[tick] = expected_by_tick.get(tick,0)+1
    for row in case["ticks"]:
        tick, enabled = row[:2]
        ensure(row[8] >= expected_by_tick.get(tick,0),"invisible ray landing")
        active = 0
        for birth,_ in published.values():
            if 0 <= tick-birth < 24 and enabled and all(r[1] for r in case["ticks"][birth-1:tick]):
                active += 1
        ensure(active == row[7],"unmeasured ring or inconsistent retirement")
    for snap in case["snapshots"]:
        for ident,p,age,phase in snap["pulses"]:
            ensure(published[ident] == (snap["tick"]-age,p) and phase==age//8,"unknown pulse")
    stats = case["stats"]
    ensure(len(observed_ids) == stats["puddle_hits"]+stats["clay_hits"],"wrong landing counts")
    ensure(stats["pulses_emitted"] == len(published)
           == stats["pulses_expired"]+stats["off_retired_pulses"],"ring leak")
    ensure(stats["spawned"] == len(observed_ids)+stats["off_retired_drops"]+
           stats["out_or_expired"]+stats["impact_query_skips"],"drop leak")


class Evidence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        raw = (DOCS/"fixture.json").read_bytes()
        cls.sha = hashlib.sha256(raw).hexdigest()
        cls.data = json.loads(raw)
        cls.cases = cls.data["results"]
        cls.receipt = json.loads((DOCS/"receipt.json").read_bytes())

    def test_trace_identity_and_native_scope(self):
        self.assertEqual(self.sha,self.receipt["trace_sha256"])
        self.assertEqual(self.data["renderer"],"")
        self.assertEqual(self.data["hz"],60)
        self.assertGreater(self.data["checks"],7000)

    def test_tick_and_integer_smoothing(self):
        for name in ("wind","rain","off","storm"):
            with self.subTest(case=name):
                verify_envelope(self.cases[name])

    def test_spatial_and_slot_oracle(self):
        for name in ("wind","rain","off","storm"):
            with self.subTest(case=name):
                verify_landings(self.cases[name])

    def test_coupling_changes_trajectory_not_emission_count(self):
        rain = self.cases["rain"]
        storm = self.cases["storm"]
        self.assertEqual(rain["ticks"][-1][10],storm["ticks"][-1][10])
        pairs = {row[1]:row for row in rain["landings"]}
        displaced = []
        for e in storm["landings"]:
            if e[1] in pairs:
                x1, _, z1 = pairs[e[1]][3]
                x2, _, z2 = e[3]
                displaced.append(math.hypot(x1-x2,z1-z2))
        self.assertGreater(max(displaced),220_000)
        self.assertEqual(self.cases["wind"]["stats"]["spawned"],0)
        self.assertTrue(all(e[-1]==0 for e in rain["landings"]))
        self.assertGreater(storm["stats"]["pulses_emitted"],20)

    def test_overload_caps_and_reenable(self):
        f = self.cases["controls"]
        self.assertEqual(f["overload"]["impact_query_skips"],20)
        self.assertEqual(f["overload"]["drop_capacity_skips"],16)
        self.assertEqual(f["overload"]["ray_queries"],4)
        self.assertEqual(f["overload"]["peak_drops"],24)
        self.assertEqual(f["overload"]["peak_pulses"],12)
        self.assertEqual(f["off_cleared_pulses"],12)
        self.assertEqual(f["second_resume_tick_spawned"],1)
        self.assertGreater(f["ring_admission_counts"][1],0)

    def test_negative_mutations(self):
        controls = [
            (verify_envelope,lambda c:c["ticks"][89].__setitem__(4,9999)),
            (verify_envelope,lambda c:c["ticks"][97].__setitem__(9,3)),
            (verify_envelope,lambda c:c["ticks"][123].__setitem__(6,5)),
            (verify_landings,lambda c:c["landings"][15].__setitem__(1,c["landings"][14][1])),
            (verify_landings,lambda c:c["landings"][25][3].__setitem__(1,-14_000)),
            (verify_landings,lambda c:c["landings"][23].__setitem__(4,"phantom")),
            (verify_landings,lambda c:c["stats"].update(pulses_expired=0)),
        ]
        for i,(fn,mutate) in enumerate(controls):
            c = copy.deepcopy(self.cases["off"])
            mutate(c)
            with self.subTest(i=i), self.assertRaises(ValueError):
                fn(c)


if __name__ == "__main__":
    unittest.main(verbosity=2)
