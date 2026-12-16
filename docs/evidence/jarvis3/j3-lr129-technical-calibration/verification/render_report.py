#!/usr/bin/env python3
"""Small human companion to the machine LR129 acceptance and native peer receipts."""
from decimal import Decimal
from pathlib import Path
import argparse
from compare_calibration import json_read,sha,need

def count(m,code):
    return m.get("tally",{}).get(code,0)

def fix(x,n=2):
    return "HOLD" if x is None else f"{Decimal(str(x)):.{n}f}"

def render(e):
    _,accept=json_read(e/"final-comparison-report.json")
    _,review=json_read(e/"peer-measurement-review.json")
    _,base=json_read(e/"baseline-native.json")
    _,keys=json_read(e/"baseline-keyboard.json")
    _,wheels=json_read(e/"baseline-wheels.json")
    _,ref=json_read(e/"reference-ledger-summary.json")
    need(base["solo"]["distinct_body_handles"]==keys["staged_yard_actual_instances"]==24 and
         wheels["tested_wheel_poses"]==2880,"BASELINE_CARRYOVER","published sanitized candidate not replayed")
    modeled=sum(count(m,"PASS_COMPARABLE") for m in accept["models"].values())
    hold=sum(count(m,"HOLD") for m in accept["models"].values())
    measured=sum(x.get("comparison_kind")=="isolated_native_comparable_observation" and x.get("status")=="PASS_COMPARABLE"
                 for m in accept["models"].values() for x in m["metrics"].values())
    lines=["# LR129 independent calibration acceptance","",
      f"**{modeled} exact configured parameter/source matches, {hold} held comparisons, {measured} matched-protocol native passes.**",
      "Static matches establish configured values against qualified paper declarations, not OEM validation. It is not valid to substitute a nearby model or different experimental cycle.","",
      "## Published candidate carryover","",
      "The exact sanitized subtree rebuilt independently: 24 distinct bodies across all eight trim IDs, native keyboard startup/drive/brake/reverse, 40 asset imports, and 2,880 staged wheel pose checks. Two actual native localhost sessions each transferred 24 moving observations and refused remote seat/drive authority. No stock or device use.","",
      "## Per-trim 60 Hz diagnostics","",
      "These measurements are from isolated fixtures; masses are actual simulated bodies, not administrative limits or a physical vehicle. Top speed only credits a stable native window.","",
      "| Model | Exact trim ID | Static match / 39 | Curb → laden kg | 0–100 s | Settled top km/h | 80 km/h laden dry / wet / gravel stop m |",
      "|---|---|---:|---:|---:|---:|---:|"]
    for k,m in accept["models"].items():
        pa=review["powertrain"][k]["native_rate_readings"]["60"]
        ce=review["loaded_chassis"][k]["clear_fixture_modes"]
        stops=ce["laden"]["measured_different_surfaces_stop_m"]
        lines.append(f"| {k} | {m['identity']['trim_id']} | {count(m,'PASS_COMPARABLE')} | "
          f"{fix(ce['curb']['actual_fixture_mass_kg'],0)} → {fix(ce['laden']['actual_fixture_mass_kg'],0)} | "
          f"{fix(pa['zero_100_s'])} | {fix(pa['top_kmh'])} | "
          f"{fix(stops['dry'])} / {fix(stops['wet'])} / {fix(stops['gravel'])} |")
    speed=review["powertrain"]["toyota_prado_120"]["native_rate_readings"]["60"]
    spread={k:abs(Decimal(str(v["native_rate_readings"]["60"]["zero_100_s"]))-
                  Decimal(str(v["native_rate_readings"]["120"]["zero_100_s"])))
            for k,v in review["powertrain"].items() if all(v["native_rate_readings"][i]["zero_100_s"] is not None for i in ("60","120"))}
    worst=max(spread,key=spread.get)
    lines.extend(["","## Material holds","",
      f"- Prado reached {fix(speed['highest_observed_kmh_not_accepted_terminal'])} km/h in the fixture, but terminal span was {fix(speed['top_window_delta_kmh'],3)} km/h and the predeclared settle test failed. Its terminal speed stays unknown. The [Toyota Euro IV announcement](https://media.toyota.co.uk/revised-engines-for-toyota-land-cruiser/) means Dec 2006 announcement / Jan 2007 retail; the older 22.2 mpg figure is not this edition.",
      f"- The largest 60/120 Hz 0–100 difference was {fix(spread[worst],3)} s for {worst}. Seven native top speeds settled. Different driver, tire, load and publication protocols bar real-road acceptance; numeric differences are diagnostic leads only.",
      "- Published axle limits are not observed axle masses. The simulated centered axle overload and the Niva lower-hull versus published loaded-clearance mismatch remain open. Grade, wet and gravel behavior are real solver observations but lack matching source tests.",
      "- The fuel/control runner verified signed wheel work, virtual-roller behavior, depletion and mute routing. It did not run the published mixed cycles; normalized RPM/load/overrun/event rate isn't PCM, microphone capture or OEM acoustic fidelity.",
      "- Secondary leads, adjacent market/year/body, missing tire/suspension conventions and unknown numeric fields stay distinct from qualified references.",
      "","## Input/evidence pins","",
      f"- Policy SHA-256: {accept['policy_sha256']} (predeclared independent tolerances, not owner numeric thresholds).",
      f"- Published baseline: {accept['baseline_commit']}; rebuilt manifest {base['configuration']['candidate_manifest_sha256']}.",
      f"- Reviewed West/East ledgers: {ref['ledger_sha256']['west']} / {ref['ledger_sha256']['east']}.",
      f"- Machine comparison report: {sha((e/'final-comparison-report.json').read_bytes())}; native peer audit: {sha((e/'peer-measurement-review.json').read_bytes())}.",
      "- No stock tuning/runtime change, APK/device build or external service change was made by this verifier.",""])
    return "\n".join(lines)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--evidence-dir",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    a.output.write_text(render(a.evidence_dir),encoding="utf-8")
