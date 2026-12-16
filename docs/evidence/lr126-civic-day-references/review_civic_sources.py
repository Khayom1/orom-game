from argparse import ArgumentParser
from collections import Counter
from hashlib import sha256
from itertools import product
import importlib.util
import json
from pathlib import Path

p=ArgumentParser();p.add_argument("source",type=Path);a=p.parse_args()
if sha256(a.source.read_bytes()).hexdigest()!="5137422283530ee9d4b34f4d9cd90fc010e00183b01ff3f18a4f7e7535d91427":
    raise SystemExit("wrong exact source")
spec=importlib.util.spec_from_file_location("peer_checked_civic",a.source);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
counts=Counter()
pins=(m.OWNER,m.STOCK,m.ROSTER,m.LIVELIHOOD,m.SCHEMA)
def chk(ok,tag):
    if not ok:raise ValueError(tag)
    counts[tag]+=1
windows=((m.SCHOOL,480,930),(m.CLINIC,480,1020),(m.CIVIC,480,1080))
for (station,lo,hi), day, offset, closure, weather, access in product(
    windows,(0,42,99999),(-1,0,1,17),("fixture_pause","not_reported","no_fixture_pause"),
    ("blocked","unknown","matched_dry_fixture"),("blocked","unknown","matched_local_fixture")):
    for minute in (lo+offset,hi+offset):
        for req in station.requests[:2]:
            key=m.SliceKey(*pins,station.site,req,1,day,minute,3)
            proofs=tuple(m.Proof(key,station.site,station.commit,x,"matched_fixture_only")
                         for x in station.source_authority_missing)
            early=m.Capture(key,"initial",station.site,station.commit,closure,weather,access,proofs,None)
            late=early._replace(phase="terminal")
            v=m.evaluate(early,late)
            chk(v.within_reference_window==(lo<=minute<hi) and v.operating_availability=="not_available"
                and v.missing_live_evidence==station.source_authority_missing and not any(v.as_record()["effects"].values()),
                "boundary_all_effects_false_even_all_fixture_claims")
            ok=(lo<=minute<hi and closure=="no_fixture_pause" and weather=="matched_dry_fixture" and access=="matched_local_fixture")
            chk(v.status==("within_window_but_no_actual_authority" if ok else "maintain_closed_or_unknown"),
                "closure_weather_access_independent")
            copied=m.SliceKey(*tuple(key))
            # A terminal capture rebound to an equal-value new cut is invalid
            # even when its entire proof set is rebuilt for that other cut.
            q=late._replace(key=copied,proofs=tuple(x._replace(key=copied) for x in proofs))
            w=m.evaluate(early,q)
            chk(w.status=="terminal_civic_evidence_changed" and w.same_fixture_receipt is None and w.station is None,
                "rebuilt_equal_typed_late_cut_blank")
            wrong=proofs[0]._replace(key=copied)
            w=m.evaluate(early,late._replace(proofs=(wrong,*proofs[1:])))
            chk(w.status=="invalid_or_misbound_civic_observation" and w.station is None and not w.matched_fixture_only,
                "foreign_proof_blank")
k=m.SliceKey(*pins,m.CIVIC.site,"relief_evidence",1,2,550,3)
for primary_site,relief_site,away,independent in product(("at_counter","away","en_route","unknown"),
        ("at_counter","away","en_route","unknown"),("away","en_route",None),(True,False)):
    r=m.Relief(k,"break",primary_site,relief_site,away,independent)
    f=m.Capture(k,"initial",m.CIVIC.site,m.CIVIC.commit,"no_fixture_pause","matched_dry_fixture","matched_local_fixture",(),r)
    z=m.evaluate(f,f._replace(phase="terminal"))
    expect=primary_site in ("away","en_route") and primary_site==away and relief_site=="at_counter" and independent
    chk((z.relief_sample=="compatible_relief_fixture_only_no_staff_assignment")==expect and z.operating_availability=="not_available"
        and not any(z.as_record()["effects"].values()), "paired_civic_relief_does_not_assign_staff")
print(json.dumps({"schema":"orom.lr126.civic-source-j2-review/1","checks":dict(sorted(counts.items())),"boundary":"fictional references only; no actual appointment, staff, intervention, movement, treatment or persistence"},indent=2,sort_keys=True))
