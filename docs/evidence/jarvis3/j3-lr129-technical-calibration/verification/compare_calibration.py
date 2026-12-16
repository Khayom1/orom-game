#!/usr/bin/env python3
"""Independent typed LR129 comparison. Missing or nonmatching evidence always HOLDs."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from copy import deepcopy
from decimal import Decimal, InvalidOperation
import hashlib
import json
from pathlib import Path
import re
import sys
from urllib.parse import urlsplit

from acceptance_policy import POLICY, MODELS, METRICS, REFERENCE_CLASSES, MEASUREMENT_CLASSES

SCHEMA="orom.lr129.acceptance-input/1"
BASE="b6a011458cda6d88faa7b4540b2dc9a8e040f846"
ENGINE="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
FEED="orom.lr129.acceptance-observation/1"
SHA=re.compile(r"[0-9a-f]{64}")
KEY=re.compile(r"[a-z0-9][a-z0-9_.-]{0,63}")
DECIMAL=re.compile(r"[+-]?(?:0|[1-9][0-9]{0,9})(?:\.[0-9]{1,10})?")
TIRE=re.compile(r"[12][0-9]{2}/[0-9]{2}R[0-9]{2}(?: [0-9]{2,3}[A-Z])?")
EXACT_KEYS=("model_key","trim_id","market","year","engine_code","transmission","edition_scope")
DYNAMIC=frozenset({"performance","braking","surface","audio"})
FUEL_CYCLES=frozenset({"fuel_urban","fuel_extraurban","fuel_combined"})
NUMERIC_CONDITIONS=frozenset({"fuel_fraction","payload_kg","road_grade_pct","start_kmh",
 "end_kmh","water_depth_mm","tire_pressure_kpa","vertical_tire_load_n","fuel_temp_c",
 "audio_sample_rate_hz","engine_rpm","audio_load","direction_count"})
BOOL_CONDITIONS=frozenset({"driver_present","mirrors_included"})
UNIT_SCALE={
 "kg":{"kg":"1","g":".001"},
 "mm":{"mm":"1","cm":"10","m":"1000"},
 "kW":{"kW":"1","W":".001","PS":".73549875"},
 "Nm":{"Nm":"1","N*m":"1"},
 "rpm":{"rpm":"1","rev/min":"1"},
 "ratio":{"ratio":"1","1":"1"},
 "km/h":{"km/h":"1","m/s":"3.6","mph":"1.609344"},
 "s":{"s":"1","ms":".001"},
 "m":{"m":"1","cm":".01","mm":".001"},
 "mu":{"mu":"1","1":"1"},
 "L":{"L":"1","mL":".001","cL":".01"},
 "L/100km":{"L/100km":"1","L/100 km":"1","cL/100km":".01","mL/km":".1"},
 "Hz":{"Hz":"1"},
 "dBA":{"dBA":"1"},
}

class Hold(ValueError):
    def __init__(self,code,detail):
        super().__init__(detail)
        self.code=code

def need(ok,code,detail):
    if not ok:
        raise Hold(code,detail)

def no_duplicates(pairs):
    value={}
    for k,v in pairs:
        need(k not in value,"DUPLICATE_JSON_KEY","source JSON has duplicate key "+k)
        value[k]=v
    return value

def json_read(p):
    q=p.read_bytes()
    need(0<len(q)<=4_000_000,"ARTIFACT_SIZE","bounded ordinary schema artifact")
    def illegal(s):
        raise Hold("INVALID_NUMBER","invalid JSON number "+s)
    return q,json.loads(q,object_pairs_hook=no_duplicates,parse_constant=illegal,parse_float=Decimal)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def freeze(value):
    if type(value) is Decimal:
        return str(value)
    raise TypeError(f"non-JSON {type(value).__name__}")

def write_json(path,data):
    path.write_text(json.dumps(data,sort_keys=True,indent=2,allow_nan=False,default=freeze)+"\n",encoding="utf-8")

def decimal(value):
    need(type(value) in [str,int,float,Decimal],"HOLD_INVALID_VALUE","explicit finite decimal magnitude required")
    text=str(value)
    need(DECIMAL.fullmatch(text) is not None,"HOLD_INVALID_VALUE","numeric precision/format out of bounded scope")
    try:
        d=Decimal(text)
    except InvalidOperation as e:
        raise Hold("HOLD_INVALID_VALUE","not a finite decimal magnitude") from e
    need(d.is_finite(),"HOLD_INVALID_VALUE","nonfinite magnitude")
    return d

def valid_url(value):
    if type(value) is not str or len(value)>1200 or not value.startswith("https://"):
        return False
    u=urlsplit(value)
    return bool(u.hostname and "." in u.hostname and not u.username and not u.password and
                not u.hostname.endswith((".internal",".local",".localhost")) and
                not u.hostname.replace(".","").isdigit() and u.path not in ("","/"))

def normalized(record,rule):
    u=record.get("unit")
    v=record.get("value")
    expected=rule["unit"]
    if expected in ["layout","tire_code"]:
        need(u==expected,"HOLD_UNIT_MISMATCH",f"expected {expected}, received {u}")
        need(type(v) is str and ((v in ["FWD","RWD","AWD"] if expected=="layout" else TIRE.fullmatch(v))),
             "HOLD_INVALID_VALUE","invalid typed layout or tire designation")
        return v
    if expected=="ratio_sequence":
        need(u in ["ratio_sequence","ratio"],"HOLD_UNIT_MISMATCH","ratio sequence unit required")
        need(type(v) is list and 4<=len(v)<=8,"HOLD_INVALID_VALUE","ordered complete driving gear ratio sequence required")
        n=[decimal(q) for q in v]
        need(all(Decimal(rule["minimum"])<=q<=Decimal(rule["maximum"]) for q in n),
             "HOLD_INVALID_VALUE","gear ratio outside bounded calibration domain")
        return n
    if expected=="Nm@rpm":
        need(u=="Nm@rpm","HOLD_UNIT_MISMATCH","full curve must carry explicit crank torque and RPM units")
        need(type(v) is list and 4<=len(v)<=40,"HOLD_INVALID_VALUE","at least four exact published crank curve knots")
        cur=[]
        for q in v:
            need(type(q) is dict and set(q)=={"rpm","Nm"},"HOLD_INVALID_VALUE","curve knot must state rpm and Nm")
            rpm,torque=decimal(q["rpm"]),decimal(q["Nm"])
            need(500<=rpm<=9000 and Decimal(rule["minimum"])<=torque<=Decimal(rule["maximum"]) and (not cur or rpm>cur[-1][0]),
                 "HOLD_INVALID_VALUE","curve is unordered, nonphysical or outside domain")
            cur.append([rpm,torque])
        return cur
    units=UNIT_SCALE.get(expected,{})
    # Reciprocal UK mpg is explicit, never apply to US or unlabeled mpg.
    if expected=="L/100km" and u=="mpg_UK":
        den=decimal(v)
        need(den>0,"HOLD_INVALID_VALUE","positive UK imperial fuel economy required")
        val=Decimal("282.4809363")/den
    else:
        need(type(u) is str and u in units,"HOLD_UNIT_MISMATCH",f"expected an admitted unit convertible to {expected}, received {u}")
        val=decimal(v)*Decimal(units[u])
    need(Decimal(rule["minimum"])<=val<=Decimal(rule["maximum"]),"HOLD_INVALID_VALUE","value outside declared metric domain")
    return val

def condition_skel(record):
    return {k:record.get(k) for k in EXACT_KEYS}

def expected_identity(key):
    trim,year,market,engine,trans=MODELS[key]
    return {"model_key":key,"trim_id":trim,"market":market,"year":year,
            "engine_code":engine,"transmission":trans,
            "edition_scope":"dec_2006_euro_iv_announced_sale_jan_2007" if key=="toyota_prado_120" else "release_named_market_trim"}

def precision_equal(expected,actual):
    return type(expected) is type(actual) and expected==actual

def protocol(record,keys):
    qc=record.get("conditions")
    need(type(qc) is dict,"HOLD_CONDITIONS_MISSING","exact contextual test conditions required")
    values={}
    for k in keys:
        value=qc.get(k)
        need(value is not None and value not in ["unknown","unspecified","not_reported","", "not_comparable"],
             "HOLD_CONDITIONS_MISSING","missing required condition "+k)
        if k in NUMERIC_CONDITIONS:
            value=decimal(value)
            need(-1000<=value<=1000000,"HOLD_CONDITIONS_INVALID","condition outside bounded domain")
            if k in ["fuel_fraction","audio_load"]:
                need(0<=value<=1,"HOLD_CONDITIONS_INVALID","normalized condition outside 0..1")
        elif k in BOOL_CONDITIONS:
            need(type(value) is bool,"HOLD_CONDITIONS_INVALID","expected genuine boolean "+k)
        else:
            need(type(value) is str and len(value)<=180,"HOLD_CONDITIONS_INVALID","condition label is not a string")
        values[k]=value
    return values

def evidence_source(row,metric,rule):
    klass=row.get("evidence_class")
    need(klass in REFERENCE_CLASSES and REFERENCE_CLASSES[klass],"HOLD_REFERENCE_SOURCE_CLASS",
         f"no qualified real reference: {klass}")
    src=row.get("publication")
    need(type(src) is dict and set(src)=={"url","document","page","locator","applicability"},
         "HOLD_REFERENCE_LOCATOR","document, page, exact row locator and applicability required")
    need(valid_url(src["url"]) and all(type(src[k]) is str and 0<len(src[k])<=400 for k in ["document","page","locator"]) and
         all(src[k].casefold() not in ("unknown","unspecified","n/a","not_reported") for k in ["document","page","locator"]),
         "HOLD_REFERENCE_LOCATOR","explicit verifiable URL/document/page/locator required")
    need(src["applicability"]=="exact_named_trim_without_cross_market_inference","HOLD_REFERENCE_NOT_EXACT",
         "nearby market, year, gearbox or anonymous variant may not qualify")
    if rule["group"] in ("braking","surface","audio") and klass=="secondary_documented":
        raise Hold("HOLD_REFERENCE_METHOD","performance claim lacks OEM method or independent instrumented protocol")
    return src

def native_scope(row,metric,rule):
    k=row.get("evidence_class")
    need(k in MEASUREMENT_CLASSES and MEASUREMENT_CLASSES[k],"HOLD_MEASUREMENT_SOURCE_CLASS",
         f"no qualified exact staged measurement: {k}")
    native=row.get("native")
    need(type(native) is dict and native.get("baseline_commit")==BASE and
         type(native.get("producer_sha256")) is str and SHA.fullmatch(native["producer_sha256"]),
         "HOLD_NATIVE_REVISION","native inputs must pin exact published release and producer bytes")
    if rule["group"] in DYNAMIC or metric in FUEL_CYCLES:
        need(k=="native_measurement" and native.get("engine_sha256")==ENGINE and
             type(native.get("physics_hz")) is int and native["physics_hz"] in [60,120] and
             native.get("scope")=="isolated_synthetic_vehicle" and native.get("result_observed") is True,
             "HOLD_NOT_NATIVE_OBSERVATION","configuration/estimate or unusable native runtime provenance")
    if metric=="top_speed":
        need(native.get("stable_terminal_window_observed") is True,"HOLD_NO_SETTLED_TERMINAL_SPEED",
             "highest recorded probe sample is not established Vmax")
    if metric=="zero_to_100":
        need(native.get("threshold_physically_crossed") is True,"HOLD_SPEED_THRESHOLD_NOT_REACHED","0–100 was not observed")
    if metric in FUEL_CYCLES:
        need(native.get("specified_cycle_replayed_in_full") is True,"HOLD_REAL_CYCLE_NOT_REPLAYED","synthetic cruise is not the published fuel cycle")
    if metric.startswith("audio_"):
        need(native.get("pcm_measured") is True,"HOLD_PCM_NOT_MEASURED","normalized RPM/load/overrun controls are not sound samples")
        if metric.endswith("level"):
            need(native.get("physical_level_calibrated") is True,"HOLD_SOUND_PRESSURE_NOT_CALIBRATED",
                 "rendered waveform does not establish physical dBA")
    return native

def checked_row(record,role,key,metric,rule):
    need(type(record) is dict and record.get("schema")==FEED and record.get("role")==role,
         "HOLD_EVIDENCE_SCHEMA",role+" must be a typed observation")
    need(record.get("fixture_kind")!="format_selftest","HOLD_FORMAT_ONLY","format-control outputs cannot accept a calibration")
    want=expected_identity(key)
    need(all(precision_equal(want[k],record.get(k)) for k in want),"HOLD_EXACT_TRIM_MISMATCH",
         f"{role} is not the exact model, year, market, engine and transmission")
    need(record.get("metric")==metric,"HOLD_METRIC_MISMATCH",f"{role} measurement domain does not match")
    if role=="reference":
        evidence_source(record,metric,rule)
    else:
        native_scope(record,metric,rule)
    return normalized(record,rule),protocol(record,rule["condition_keys"])

def distances(a,b,rule):
    if type(a) is str:
        return [{"reference":a,"measured":b,"within":a==b}]
    if rule["unit"]=="Nm@rpm":
        need([p[0] for p in a]==[p[0] for p in b],"HOLD_CURVE_KNOT_MISMATCH",
             "native output did not sample the same published RPM knots")
        return [dict(rpm=p[0],**delta(p[1],q[1],rule)) for p,q in zip(a,b)]
    if rule["unit"]=="ratio_sequence":
        if len(a)!=len(b):
            return [{"factory_gear_count":len(a),"resolved_gear_count":len(b),"within":False}]
        return [dict(gear=i,**delta(p,q,rule)) for i,(p,q) in enumerate(zip(a,b),1)]
    return [delta(a,b,rule)]

def delta(a,b,rule):
    limit=max(Decimal(rule["absolute"]),abs(a)*Decimal(rule["relative"]))
    difference=b-a
    return {"reference":a,"measured":b,"signed_deviation":difference,"absolute_limit":limit,"within":abs(difference)<=limit}

def evaluate(key,metric,reference,measurement,rules=METRICS):
    try:
        need(key in MODELS,"HOLD_MODEL_UNKNOWN","unknown published model")
        rule=rules.get(metric)
        need(type(rule) is dict and all(k in rule for k in ["absolute","relative","condition_keys","reason","unit"]),
             "HOLD_TOLERANCE_MISSING","no independently predeclared metric tolerance")
        need(reference is not None,"HOLD_NO_QUALIFIED_REFERENCE","reference missing; retain as unknown, not zero")
        need(measurement is not None,"HOLD_NO_QUALIFIED_MEASUREMENT","measurement missing; do not accept on source alone")
        a,ca=checked_row(reference,"reference",key,metric,rule)
        b,cb=checked_row(measurement,"measurement",key,metric,rule)
        if ca!=cb:
            changed=[k for k in ca if ca[k]!=cb[k]]
            raise Hold("HOLD_CONDITIONS_NOT_COMPARABLE","different conditions: "+", ".join(changed))
        checks=distances(a,b,rule)
        status="PASS_COMPARABLE" if all(x["within"] for x in checks) else "DEVIATION_COMPARABLE"
        return {"status":status,"code":status,"unit":rule["unit"],"conditions":ca,"tolerance_reason":rule["reason"],
                "checks":checks,"reference_source_class":reference["evidence_class"],"measurement_source_class":measurement["evidence_class"],
                "reference_location":reference["publication"],
                "comparison_kind":"pinned_configuration_consistency_not_native_outcome" if measurement["evidence_class"]=="pinned_parameter" else "isolated_native_comparable_observation"}
    except Hold as ex:
        return {"status":"HOLD","code":ex.code,"detail":str(ex)}

def pointed(payload,locator):
    need(type(locator) is str and (locator=="" or locator.startswith("/")),"INVALID_POINTER","explicit JSON pointer")
    for token in locator.split("/")[1:]:
        k=token.replace("~1","/").replace("~0","~")
        if type(payload) is dict:
            need(k in payload,"MISSING_POINTER","artifact JSON pointer not present")
            payload=payload[k]
        elif type(payload) is list:
            need(k.isdigit() and len(k)<7 and (k=="0" or not k.startswith("0")) and int(k)<len(payload),"MISSING_POINTER","artifact list pointer invalid")
            payload=payload[int(k)]
        else:
            raise Hold("MISSING_POINTER","artifact field is not nested")
    return payload

def enforced_path(root,loc):
    need(type(loc) is str and len(loc)<=220 and not loc.startswith(("/", ".")),"ARTIFACT_PATH","unsafe evidence path")
    segments=loc.split("/")
    need(all(re.fullmatch(r"[a-zA-Z0-9_.-]+",p) and p not in [".",".."] for p in segments) and loc.endswith(".json"),
         "ARTIFACT_PATH","expected relative JSON artifact paths")
    child=root
    for z in segments:
        child=child/z
        need(not child.is_symlink(),"ARTIFACT_PATH","symlink not accepted "+loc)
    need(child.is_file(),"ARTIFACT_PATH","ordinary staged artifact required")
    return child

def lookup_feed(payload,bundle,artifact_root):
    need(type(payload) is dict and payload.get("schema")==SCHEMA and payload.get("baseline_commit")==BASE,
         "INTAKE_SCHEMA","exact contract schema and release pin required")
    need(payload.get("policy_sha256")==sha(Path(__file__).with_name("acceptance_policy.py").read_bytes()),
         "INTAKE_POLICY_PIN","input must pin unedited predeclared calibration policy")
    links=payload.get("artifacts")
    cases=payload.get("cases")
    need(type(links) is dict and len(links)<=150 and type(cases) is list and len(cases)<=1000,
         "INTAKE_BOUND","bounded case and explicit artifact declarations")
    loaded={}
    def get(access,role):
        if access is None: return None
        need(type(access) is dict and set(access)=={"artifact_id","pointer"},"INTAKE_POINTER","explicit artifact and pointer")
        aid=access["artifact_id"]
        need(type(aid) is str and KEY.fullmatch(aid) and aid in links,"INTAKE_ARTIFACT_ID","unknown artifact ID")
        info=links[aid]
        need(type(info) is dict and set(info)=={"path","sha256","role"} and info.get("role")==role,
             "INTAKE_ARTIFACT_ROLE","artifact role must agree with row role")
        if aid not in loaded:
            f=enforced_path(artifact_root,info["path"])
            raw,value=json_read(f)
            need(type(info["sha256"]) is str and SHA.fullmatch(info["sha256"]) and sha(raw)==info["sha256"],
                 "INTAKE_ARTIFACT_HASH","input evidence bytes changed "+aid)
            loaded[aid]=value
        return pointed(loaded[aid],access["pointer"])
    checks={}
    for case in cases:
        need(type(case) is dict and set(case)=={"model_key","metric","reference","measurement"},
             "INTAKE_CASE_FIELDS","strict comparison case fields")
        key,metric=case["model_key"],case["metric"]
        need(key in MODELS and metric in METRICS and (key,metric) not in checks,
             "INTAKE_DUPLICATE_OR_UNKNOWN_CASE","duplicate or outside released metric scope")
        a,b=get(case["reference"],"reference"),get(case["measurement"],"measurement")
        result=evaluate(key,metric,a,b)
        result.update({"reference_pointer":case["reference"],"measurement_pointer":case["measurement"]})
        checks[key,metric]=result
    return checks

def report(payload,artifact_root):
    chosen=lookup_feed(payload,None,artifact_root)
    output={}
    for key in MODELS:
        rows={}
        for metric,r in METRICS.items():
            rows[metric]=dict(group=r["group"],**chosen.get((key,metric),evaluate(key,metric,None,None)))
        tallies=Counter(x["status"] for x in rows.values())
        output[key]={"identity":expected_identity(key),"metrics":rows,"tally":dict(tallies),
                     "all_required_calibration_metrics_comparable_and_in_range":tallies.get("PASS_COMPARABLE")==len(METRICS)}
    return {"schema":"orom.lr129.acceptance-report/1","policy_id":POLICY,
            "policy_sha256":sha(Path(__file__).with_name("acceptance_policy.py").read_bytes()),
            "baseline_commit":BASE,"exact_model_count":len(output),"required_metrics_per_model":len(METRICS),
            "models":output,"owner_supplied_numeric_tolerance":False,"oem_certified":False,"stock_or_device_validation":False}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--bundle",type=Path,required=True)
    p.add_argument("--artifact-root",type=Path,required=True)
    p.add_argument("--receipt",type=Path,required=True)
    a=p.parse_args()
    try:
        _,value=json_read(a.bundle)
        result=report(value,a.artifact_root.absolute())
        write_json(a.receipt,result)
        totals=Counter(x["status"] for m in result["models"].values() for x in m["metrics"].values())
        print(json.dumps({"input_verified":True,"exact_model_count":len(result["models"]),"totals":dict(totals)},sort_keys=True))
        return 0
    except (Hold,OSError,ValueError,KeyError,TypeError,OverflowError) as err:
        print("HOLD:",getattr(err,"code","INTAKE_INVALID"),str(err),file=sys.stderr)
        return 2

if __name__=="__main__":
    raise SystemExit(main())
