"""Fail-closed LR129 source/market/condition and exact LR127 public geometry replay."""
from __future__ import annotations
from collections import Counter
from hashlib import sha256
from pathlib import Path
from urllib.parse import urlsplit
import argparse
import json
import math
import re
import sys
from evidence_data import OWNER, PIN, T, N, C, D, S, encode, report

CLASSES={"manufacturer_document","original_regulatory_document","regulatory_index","manufacturer_index",
 "secondary_reference","period_technical_reference","contemporary_press_quoted_manufacturer",
 "government_historical_reference","competition_homologation","unverified_reference"}
APPLICABILITY={"exact_trim_year","adjacent_same_model","unknown","same_year_approval_index","same_year_indexed",
 "conflicting_variant","family_secondary","related_wrong_trim","family_approval_index","same_year_secondary",
 "same_model_secondary","period_same_model_earlier_factory_data","same_model_year_uncertain","later_family_secondary"}
UNITS={"kg","mm","m","kW","Nm","rpm","km/h","s","L/100km","fuel","L","fitment","architecture","ratio","identity","model"}
FORMAT={"source","locator","applicability","value","unit","condition_kind","condition"}
KIND_LOCK={
 "static_laden_tire_radius":{"laden_static_tire_radius"},
 "effective_rolling_radius":{"effective_rolling_tire_radius"},
 "front_axle_cap":{"individual_axle_cap"},"rear_axle_cap":{"individual_axle_cap"},
 "exact_2019_front_axle_cap":{"individual_axle_cap"},"exact_2019_rear_axle_cap":{"individual_axle_cap"},
 "empty_axles":{"historical_empty_axle_distribution"},"gross_axles":{"historical_laden_axle_distribution"},
 "running_order_mass":{"approval_running_order_mass","manual_curb_convention_unstated"},
 "instantaneous_vehicle_speed":{"unavailable"},
 "fuel_combined":{"regulatory_lab_combined"},"fuel_steady_at_80":{"historic_steady_80"},
 "braking_service_limit":{"loaded_dry_service_braking_from_80","historical_loaded_braking_from_80"},
 "braking_reserve_limit":{"loaded_dry_reserve_braking_from_80"},
 "final_drive":{"axle_final_drive","available_final_drive_options"},
 "transfer_high":{"high_transfer_reduction"},"transfer_low":{"low_transfer_reduction"},
}
REQUIRED_GAPS={"coastdown_coefficients","manufacturing_cg","brake_torque_dry_wet","curb_clearance","effective_rolling_radius"}
EXACT={"manufacturer_document","original_regulatory_document"}

def require(condition,msg):
 if not condition: raise ValueError(msg)
def digest(b):
 return sha256(b).hexdigest()
def unique(pairs):
 d={}
 for k,v in pairs:
  require(k not in d,"duplicate JSON member "+k)
  d[k]=v
 return d
def decode(raw):
 return json.loads(raw,object_pairs_hook=unique,parse_constant=lambda c:(_ for _ in ()).throw(ValueError(c)))
def payload(v):
 if type(v) in (float,int):
  return math.isfinite(v) and v>0
 if isinstance(v,str):
  return bool(v.strip()) and len(v)<700
 if isinstance(v,(list,dict)):
  return bool(v) and all(payload(x) for x in (v if isinstance(v,list) else v.values()))
 return False
def checked(path,expected=None):
 require(path.is_file() and not path.is_symlink(),"regular source input "+path.name)
 b=path.read_bytes()
 require(0<len(b)<600000,"unexpected input size "+path.name)
 if expected is not None: require(digest(b)==expected,"release digest changed: "+path.name)
 return b

def verify_data(x):
 require(x["schema"]=="orom.lr129.east-trim-evidence/1" and x["request_commit"]==OWNER,"exact request custody")
 require(x["release_inputs_sha256"]==PIN and x["external_source_bytes_attested"] is False,"release custody / no raw source bytes")
 require(x["artifact_scope"]=="read_only_source_evidence_and_gaps" and x["not_stock_or_runtime_mutation"] is True,"read-only handoff")
 require(set(x["models"])==set(T),"exact four models")
 src=x["sources"]
 for k,rec in src.items():
  url=urlsplit(rec["url"])
  fixed_catalogue_query=(k=="classicengspec" and url.hostname=="www.ladaonline.ru" and url.query=="ELEMENT_ID=12587&SECTION_ID=358")
  require(url.scheme=="https" and url.hostname and (not url.query or fixed_catalogue_query) and not url.username and not url.password,"stable nonprivate source URL "+k)
  require(rec["class"] in CLASSES and set(rec["models"])<=set(T),"source authority "+k)
  require(rec["source_sha256"] is None,"no invented remote SHA "+k)
 counters=Counter()
 exact=Counter()
 for k,m in x["models"].items():
  trim,year,mkt,ident=T[k]
  require((m["model_key"],m["trim_id"],m["year"],m["market"] )==(k,trim,year,mkt),"exact released trim identity "+k)
  require(m["real_world_tuning_authorized"] is False and m["visual_change_authorized"] is False,"no simulation authority"+k)
  require(REQUIRED_GAPS <= set(m["claims"]),"must show core unavailable values "+k)
  for field,possibilities in m["claims"].items():
   require(0<len(possibilities)<=6,"observation count")
   for o in possibilities:
    code=f"{k}/{field}"
    require(set(o)==FORMAT and o["unit"] in UNITS and o["applicability"] in APPLICABILITY,"observation shape "+code)
    require(bool(o["condition"]) and bool(o["condition_kind"]),"condition mandatory "+code)
    if field in KIND_LOCK:
     require(o["condition_kind"] in KIND_LOCK[field],"measurement substitutions refused "+code)
    tag=o["applicability"];counters[tag]+=1
    if tag=="unknown":
     require(o["value"] is None and o["source"] is None and o["locator"] is None,"unknown must stay null "+code)
     continue
    require(o["source"] in src and bool(o["locator"]) and payload(o["value"]),"cited finite value "+code)
    s=src[o["source"]]
    require(k in s["models"],"source bound to model "+code)
    if tag=="exact_trim_year":
     require(s["class"] in EXACT and s["publication_year"]==year and s["market"]==mkt,"promoted secondary/year/market "+code)
     exact[k]+=1
    if field=="gear_ratios":
     require(len(o["value"])==(4 if k==S else 5),"different gearbox "+code)
 for k,m in x["models"].items():
  for gap in REQUIRED_GAPS:
   require(all(o["value"] is None for o in m["claims"][gap]),"core unverified value promoted "+k+"/"+gap)
 # Intentional non-equivalences retain their original catalogs and price-free receipts.
 H=lambda m,k,p=0:x["models"][m]["claims"][k][p]["value"]
 require(H(N,"static_laden_tire_radius")==315 and H(N,"laden_clearance")==200 and H(N,"empty_mass")==1210
         and H(N,"rated_gross_mass")==1610 and H(N,"running_order_mass")==1285,"Niva empty/laden/order conventions")
 require(H(C,"laden_clearance_points")["catalyst"]==90 and H(C,"zero_to_100") is None and
         H(C,"related_variant_zero_to_100")==16,"wrong -20 dynamic not substitute for -30")
 require(H(D,"track_nominal")==[1400,1370] and H(D,"track_nominal",1)==[1410,1380] and
         H(D,"exact_2004_track") is None,"retain source-year track disagreement separately")
 require(H(S,"empty_axles")==[560,485] and H(S,"gross_axles")==[662,783] and H(S,"front_axle_cap") is None
         and H(S,"final_drive")==4.1,"2106 distribution vs axle caps/early gearbox pairing")
 return {"observation_counts":dict(counters),"exact_document_observations":dict(exact),"source_count":len(src)}

def verify_release(root, evidence):
 raw={n:checked(root/n,s) for n,s in PIN.items()}
 stage=decode(raw["integration-manifest.json"]); art=decode(raw["generated/manifest.json"])
 p=decode(raw["runtime/powertrain/powertrain_specs.json"])
 chassis=raw["runtime/chassis/chassis_catalog.gd"].decode()
 require(art["geometry_revision"]=="orom.lr127.vehicle-art/2-swept-opening","exact approved art revision")
 require(art["axis"]=={"forward":"-Z","right":"+X","up":"+Y"} and
         art["origin"]=="axle_midpoint_at_contact_plane","approved visual axes")
 pinned_mounts={r["path"]:r["sha256"] for r in stage["files"]}
 require(stage["art_manifest_path"]=="generated/manifest.json" and
         all(pinned_mounts.get(k)==v for k,v in PIN.items() if k!="integration-manifest.json"),"public integration pins exact art/chassis/powertrain")
 # Read numeric literals, not a source import. An exact digest is verified first.
 blocks=dict(re.findall(r'^\t"([a-z0-9_]+)": \{(.*?)^\t\},',chassis,re.M|re.S))
 def vals(blob,key,n=1):
  pattern=r'"'+key+r'": '+(r"Vector"+str(n)+r"\(" if n>1 else "")
  pattern+=r", ".join([r"([0-9.]+)"]*n)
  f=re.search(pattern,blob)
  require(f is not None,"native literal missing "+key)
  xs=[float(v) for v in f.groups()]
  return xs[0] if len(xs)==1 else xs
 rows={}
 for k,(t,y,mkt,desc) in T.items():
  powr=p["models"][k]
  require(powr["trim_id"]==t and '"trim_id": "'+t+'"' in blocks[k],
          "same public stage/engine/chassis trim")
  require(len(powr["gear_ratios"])==(4 if k==S else 5),"public gearbox count")
  a=art["models"][k];dims=a["dimensions_m"]
  ch=blocks[k];tracks=[round(q*1000) for q in vals(ch,"track",2)]
  wb=round(vals(ch,"wb")*1000)
  wid,hey,lg=(round(q*1000) for q in vals(ch,"dims",3))
  require(wb==round(dims["wheelbase"]*1000) and tracks==[round(dims["track_front"]*1000),round(dims["track_rear"]*1000)],
          "approved art hubs differ from released native chassis")
  for i,key in enumerate(("front_left","front_right","rear_left","rear_right")):
   hub=a["wheels"][key]["position_m"]
   require(abs(hub[0]-(1 if i%2 else -1)*tracks[i//2]/2000)<1e-5 and
           abs(hub[2]-(1 if i>=2 else -1)*wb/2000)<1e-5,"stable actual socket "+key)
  rows[k]={"trim_id":t,"mass_kg":vals(ch,"mass"),"native_dimensions_lwh_mm":[lg,wid,hey],
     "visual_nominal_dimensions_lwh_mm":[round(dims[q]*1000) for q in("length","width_excluding_mirrors","height_nominal")],
     "native_and_art_track_mm":tracks,"native_and_art_wheelbase_mm":wb,
     "native_effective_radius_mm":round(vals(ch,"radius")*1000),"visual_outer_radius_mm":round(dims["tire_outer_radius"]*1000),
     "native_hull_clearance_model_mm":round(vals(ch,"clearance")*1000),
     "native_front_mass_fraction":vals(ch,"front_share"),"gear_ratios":powr["gear_ratios"],
     "reverse_ratio":powr["reverse_ratio"],"final_drive_ratio":powr["final_drive"],"transfer_high":powr["transfer_high"],
     "peak_engine_power_kw":powr["power_kw"],"power_rpm":powr["power_rpm"],
     "peak_engine_torque_nm":powr["peak_torque_nm"],"torque_rpm":powr["peak_torque_rpm"],
     "all_four_approved_hubs_exact_native_rest_planar":True,"runtime_calibration_modified":False,
     "not_manufacturer_parity_proof":True}
 return rows
def run(evidence,root):
 raw=checked(evidence)
 x=decode(raw)
 meta=verify_data(x)
 require(raw==encode(report()),"does not reproduce current source transcription")
 rows=verify_release(root,x)
 return {"schema":"orom.lr129.east-audit-receipt/1","evidence_sha256":digest(raw),"release_sha256":PIN,
         "data_controls":meta,"released_native_calibration_readonly":rows,"exact_trim_authenticity_overall":"HOLD",
         "runtime_mutations":False,"new_visuals":False,"network":False}

if __name__=="__main__":
 p=argparse.ArgumentParser(description=__doc__)
 p.add_argument("--evidence",type=Path,required=True)
 p.add_argument("--release",type=Path,required=True)
 a=p.parse_args()
 try: sys.stdout.buffer.write(encode(run(a.evidence,a.release)))
 except (OSError,ValueError,KeyError,TypeError) as e:
  print("HOLD:",e,file=sys.stderr);raise SystemExit(2) from e
