#!/usr/bin/env python3
"""Consume West/East reviewed facts without promoting nearby values or missing protocol."""
from __future__ import annotations
from collections import Counter
from decimal import Decimal
from pathlib import Path
import argparse
import sys
from compare_calibration import BASE,FEED,MODELS,SCHEMA,expected_identity,json_read,sha,write_json,need,valid_url

WEST_MAP={"power":"peak_power","power_rpm":"peak_power_rpm","peak_torque":"peak_torque",
          "peak_torque_rpm":"peak_torque_rpm","wheelbase":"wheelbase","length":"length","width":"width","height":"height",
          "track_front":"front_track","track_rear":"rear_track","curb_mass":"curb_mass","max_authorized_mass":"maximum_authorized_mass",
          "speed_max":"top_speed","acceleration_0_100":"zero_to_100","forward_ratios":"gear_ratios","final_drive":"final_drive",
          "reverse_ratio_magnitude":"reverse_ratio","tank_capacity":"fuel_capacity","fuel_urban":"fuel_urban",
          "fuel_extra_urban":"fuel_extraurban","fuel_combined":"fuel_combined","full_engine_torque_map":"torque_curve"}
EAST_MAP={"engine_power":"peak_power","engine_power_rpm":"peak_power_rpm","engine_torque":"peak_torque",
          "engine_torque_rpm":"peak_torque_rpm","wheelbase":"wheelbase","empty_mass":"curb_mass","rated_gross_mass":"maximum_authorized_mass",
          "top_speed":"top_speed","zero_to_100":"zero_to_100","gear_ratios":"gear_ratios","reverse_ratio":"reverse_ratio",
          "final_drive":"final_drive","transfer_high":"transfer_high_ratio","fuel_tank":"fuel_capacity",
          "fuel_combined":"fuel_combined"}
CLASS={
 "oem_brochure":"primary_manufacturer","oem_press":"primary_manufacturer","oem_archive":"primary_manufacturer",
 "oem_manual":"primary_manufacturer","oem_service":"primary_service_manual",
 "manufacturer_document":"primary_manufacturer","original_regulatory_document":"primary_homologation","homologation":"primary_homologation",
 "period_technical_reference":"secondary_documented","contemporary_press_quoted_manufacturer":"secondary_documented",
 "secondary_reference":"secondary_documented","secondary":"secondary_documented",
 "government_historical_reference":"secondary_documented","manufacturer_index":"estimate",
 "regulatory_index":"estimate","supplier_catalog":"estimate","competition_homologation":"estimate",
}
ENGINE={"peak_power":"peak_power_kW","peak_power_rpm":"peak_power_rpm","peak_torque":"peak_torque_Nm",
        "peak_torque_rpm":"peak_torque_rpm"}
ENGINE_UNIT={"peak_power":"kW","peak_power_rpm":"rpm","peak_torque":"Nm","peak_torque_rpm":"rpm"}
NO_NUM=None

def west_extract(raw):
    out={}
    for i,r in enumerate(raw["rows"]):
        model=r["model_key"]
        need(model not in out and r["trim_id"]==MODELS[model][0],"REFERENCE_WEST_TRIM","West exact target identities")
        facts=[]
        for j,y in enumerate(r["claims"]):
            loc=y["locator"] or {}
            s=raw["sources"].get(y["source_id"]) or {}
            where=(f"PDF {loc['pdf_page']}" if loc.get("pdf_page") else f"printed {loc['printed_page']}" if loc.get("printed_page") else "HTML/structured record")
            facts.append({"claim":y["metric"],"metric":WEST_MAP.get(y["metric"]),"value":y["value"],"unit":y["unit"],
              "scope":y["status"],"exact_claim":y["status"]=="exact","publication_class":CLASS.get(s.get("source_class"),"unknown"),
              "url":s.get("url"),"document":s.get("title"),"document_sha256":s.get("sha256"),"page":where,
              "locator":" / ".join(str(x) for k,x in loc.items() if x is not None and k in ("section","field")),
              "conditions_note":y.get("protocol"),"pointer":f"/rows/{i}/claims/{j}","qualifiers":y.get("note")})
        out[model]=facts
    return out

def east_extract(raw):
    out={}
    for model,r in raw["models"].items():
        need(model not in out and r["trim_id"]==MODELS[model][0],"REFERENCE_EAST_TRIM","East exact target identities")
        facts=[]
        for k,a in r["claims"].items():
            for j,y in enumerate(a):
                s=raw["sources"].get(y["source"]) or {}
                facts.append({"claim":k,"metric":EAST_MAP.get(k),"value":y["value"],"unit":y["unit"],
                  "scope":y["applicability"],"exact_claim":y["applicability"]=="exact_trim_year",
                  "publication_class":CLASS.get(s.get("class"),"unknown"),"url":s.get("url"),"document":s.get("title"),
                  "document_sha256":s.get("source_sha256"),"page":y["locator"],"locator":y["condition_kind"],
                  "conditions_note":y["condition"],"pointer":f"/models/{model}/claims/{k}/{j}","qualifiers":s.get("access_note")})
        out[model]=facts
    return out

def profile_metric(model,metric,cfg,fact):
    engine=cfg["engine_calibration"]
    ch=cfg["chassis_calibration"]
    fuel=cfg["fuel_calibration"]
    if metric in ENGINE:
        return engine[ENGINE[metric]],ENGINE_UNIT[metric],"lanes/powertrain/powertrain_specs.json",{"engine_output_convention":"quoted_manufacturer_engine_crank_maximum"}
    if metric=="length":
        return ch["collision_dimension_width_height_length_m"][2],"m","lanes/chassis/chassis_catalog.gd",{"dimensions_convention":"body_overall_length_as_configured_not_measured"}
    if metric=="wheelbase":
        return ch["wheelbase_m"],"m","lanes/chassis/chassis_catalog.gd",{"wheelbase_convention":"axle_centers_longitudinal"}
    if metric=="curb_mass" and model=="lada_niva_4x4" and fact["locator"]=="driverless_empty_vehicle":
        # Baseline protocol omits a published fuel-fill convention for its exact driverless mass.
        return ch["configured_mass_kg"],"kg","lanes/chassis/chassis_catalog.gd",{"mass_convention":"driverless_empty_vehicle","driver_present":False}
    if metric=="fuel_capacity" and fact["locator"]=="nominal_fill_with_reserve":
        return fuel["tank_mL"],"mL","integration_public/src/profiles/trim_profiles.gd",{"fuel_capacity_convention":"nominal_total_including_reserve"}
    return None

def safe_row(model,metric,value,unit,role):
    return {"schema":FEED,"role":role,**expected_identity(model),"metric":metric,"value":value,"unit":unit}

def integral_data(parts,published,stage,root):
    out={}
    refs={}
    measured={}
    for model in MODELS:
        facts=parts[model]
        out[model]={"trim":expected_identity(model),"total_primary_reviewed_claims":len(facts),
                    "source_applicability_counts":dict(Counter(x["scope"] for x in facts)),
                    "declared_exact_rows":0,"qualified_nearby_or_conflicted":[], "all_rows":facts}
        usable={}
        for f in facts:
            metric=f["metric"]
            if (not f["exact_claim"] or f["value"] is None or f["publication_class"].split("_")[0]!="primary" or
                not valid_url(f["url"]) or not f["page"] or not f["locator"] or not metric):
                if metric and f["value"] is not None:
                    out[model]["qualified_nearby_or_conflicted"].append({"metric":metric,"scope":f["scope"],
                        "reason":"not_independently_admitted_as_exact_primary","pointer":f["pointer"]})
                continue
            usable.setdefault(metric,[]).append(f)
        for metric,l in usable.items():
            seen={(s["unit"],str(s["value"])) for s in l}
            if len(seen)>1:
                out[model]["qualified_nearby_or_conflicted"].append({"metric":metric,"scope":"conflict",
                          "reason":"multiple_exact_rows_not_normalized_or_adjudicated","pointers":[s["pointer"] for s in l]})
                continue
            fact=l[0]
            owner_cfg=published["models"][model]
            cfg=profile_metric(model,metric,owner_cfg,fact)
            conditions=cfg[3].copy() if cfg else {}
            if model=="lada_niva_4x4" and metric=="curb_mass":
                # Published point distinguishes driverless mass, not the fuel fraction.
                conditions.pop("fuel_fraction",None)
            ref=safe_row(model,metric,fact["value"],fact["unit"],"reference")
            ref.update({"evidence_class":fact["publication_class"],"conditions":conditions,
                     "publication":{"url":fact["url"],"document":fact["document"],"page":fact["page"],"locator":fact["locator"],
                                    "applicability":"exact_named_trim_without_cross_market_inference"},
                     "upstream_pointer":fact["pointer"],"upstream_ledger_sha256":stage[
                         "west" if model in ("opel_astra_g","mercedes_s_class_1999","toyota_prado_120","daewoo_nexia") else "east"]})
            refs.setdefault(model,{})[metric]=ref
            out[model]["declared_exact_rows"]+=1
            if cfg:
                v,u,producer,cond=cfg
                pin=published["producer_sha256"][producer]
                row=safe_row(model,metric,v,u,"measurement")
                row.update({"evidence_class":"pinned_parameter","conditions":cond,
                           "native":{"baseline_commit":BASE,"producer_sha256":pin,
                                     "scope":"released_profile_declaration","result_observed":False}})
                measured.setdefault(model,{})[metric]=row
    # The independently checked exact Toyota web source/unit is deliberately
    # preferred to nearby engineering tables and derived conversions.
    _,ind_refs=json_read(root/"independent-reference-spotchecks.json")
    _,ind_measures=json_read(root/"independent-config-spotchecks.json")
    for model,d in ind_refs["models"].items():
        refs.setdefault(model,{}).update(d)
    for model,d in ind_measures["models"].items():
        measured.setdefault(model,{}).update(d)
    return out,refs,measured

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--west",type=Path,required=True);p.add_argument("--west-sha256",required=True)
    p.add_argument("--east",type=Path,required=True);p.add_argument("--east-sha256",required=True)
    p.add_argument("--evidence-dir",type=Path,required=True)
    a=p.parse_args()
    try:
        wr,w=json_read(a.west); er,e=json_read(a.east)
        shape={"west":sha(wr),"east":sha(er)}
        need(shape=={"west":a.west_sha256,"east":a.east_sha256},"REFERENCE_HASH","reference ledgers differ from named inputs")
        west,east=west_extract(w),east_extract(e)
        need(not (west.keys() & east.keys()) and set(west.keys() | east.keys())==set(MODELS),"REFERENCE_COVERAGE","paired reviewer lanes must cover disjoint 4+4")
        _,cfg=json_read(a.evidence_dir/"published-profile-inventory.json")
        need(cfg["baseline_commit"]==BASE,"REFERENCE_PREDECESSOR","exact configuration inventory expected")
        review,refs,measurement=integral_data(west|east,cfg,shape,a.evidence_dir)
        write_json(a.evidence_dir/"reference-ledger-audit.json",{"schema":"orom.lr129.reference-ledger-audit/1",
          "scope":"reference evidence exactness audit; author-reported source review not universal physical match",
          "ledger_sha256":shape,"models":review})
        compact={k:{a:b for a,b in v.items() if a not in ["all_rows","qualified_nearby_or_conflicted"]} for k,v in review.items()}
        for k,v in review.items():
            compact[k]["nearby_unknown_or_conflicted_case_count"]=len(v["qualified_nearby_or_conflicted"])
        write_json(a.evidence_dir/"reference-ledger-summary.json",{"schema":"orom.lr129.reference-ledger-summary/1",
          "scope":"lossless source ledgers shipped separately; this smaller index contains counts and exact input digests only",
          "ledger_sha256":shape,"full_audit_regenerates_sha256":sha((a.evidence_dir/"reference-ledger-audit.json").read_bytes()),"models":compact})
        write_json(a.evidence_dir/"merged-reviewed-references.json",{"models":refs,"original_reference_ledgers_sha256":shape})
        write_json(a.evidence_dir/"configured-measurements.json",{"models":measurement,"scope":"named configured comparisons only; not a measured road outcome"})
        paths={"normalized_reference":"merged-reviewed-references.json","pinned_configuration":"configured-measurements.json"}
        bundle={"schema":SCHEMA,"baseline_commit":BASE,"policy_sha256":sha(Path(__file__).with_name("acceptance_policy.py").read_bytes()),
                "artifacts":{},"cases":[]}
        for name,f in paths.items():
            bundle["artifacts"][name]={"path":"verification/evidence/"+f,"sha256":sha((a.evidence_dir/f).read_bytes()),
                                      "role":"reference" if name=="normalized_reference" else "measurement"}
        for model,r in refs.items():
            for metric in r:
                pointer="/models/"+model+"/"+metric
                bundle["cases"].append({"model_key":model,"metric":metric,"reference":{"artifact_id":"normalized_reference","pointer":pointer},
                    "measurement":{"artifact_id":"pinned_configuration","pointer":pointer} if metric in measurement.get(model,{}) else None})
        write_json(a.evidence_dir/"reviewed-comparison-bundle.json",bundle)
        print("Eight exact profiles reviewed; source scope preserved. Comparable static settings and real dynamics remain separate.")
    except (ValueError,TypeError,KeyError,OSError) as e:
        print("HOLD:",getattr(e,"code","REFERENCE_REVIEW"),str(e),file=sys.stderr)
        raise SystemExit(2) from e

if __name__=="__main__":
    main()
