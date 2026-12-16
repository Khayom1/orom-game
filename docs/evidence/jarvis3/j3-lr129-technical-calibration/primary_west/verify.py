#!/usr/bin/env python3
"""Check the detached LR-129 provenance ledger; no network or simulator actions."""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import math
from pathlib import Path
import re
import sys
from urllib.parse import urlsplit

import build_ledger

HERE = Path(__file__).resolve().parent
TRIM_FILE_SEALED_SHA256 = "9369998b28a6bca2a8fb8d2a2fbb7035af93878aa5019e24db34ff866bfcb64f"
SCHEMA = "orom.lr129.primary-west-evidence/1"
MODELS = {
    "opel_astra_g": "astra_g_classic2_2007_pl_z16xep_mt5",
    "mercedes_s_class_1999": "s320_w220_065_1999_de_m112_at5",
    "toyota_prado_120": "prado120_lc5_2006_uk_1grfe_at5_h4",
    "daewoo_nexia": "nexia_n100_1996_eu_g15mf_mt5",
}
UNITS = {
    "s":"acceleration_0_100 independent_acceleration_0_100", "ISO8601-precision":"announcement_date generation_public_intro generation_uk_europe_sales_start grade_replacement_announced retail_effective_date",
    "text":"brake_construction chassis_system drive engine_code front_suspension fuel_type rear_suspension rim_nominal steering tire_homologation tire_nominal transmission_code",
    "g/km":"co2_combined older_co2_combined", "ratio":"compression_ratio final_drive forward_ratios reverse_ratio_magnitude steering_overall_ratio transfer_high transfer_low",
    "kg":"curb_mass curb_mass_range five_door_sheet_kerb_max front_at_published_gvw front_axle_limit front_axle_limit_range max_authorized_mass max_authorized_mass_range payload_stated rear_at_published_gvw rear_axle_limit rear_axle_limit_range running_order_mass running_order_mass_range unladen_mass",
    "count":"cylinders transmission_gears", "cm3":"displacement",
    "L/100km":"fuel_120 fuel_90 fuel_combined fuel_extra_urban fuel_urban",
    "mpg(UK)":"fuel_combined_uk_mpg fuel_extra_urban_uk_mpg fuel_urban_uk_mpg older_combined_mpg",
    "N*m@rpm":"full_engine_torque_map",
    "mm":"height height_range laden_ground_clearance length length_range running_clearance track_front track_front_range track_rear track_rear_range wheelbase wheelbase_range width",
    "N*m":"older_peak_torque peak_torque", "rpm":"peak_torque_rpm power_rpm",
    "kW":"power power_ncf", "PS":"power_din_ps", "bhp":"power_imperial_hp",
    "m":"rolling_radius_loaded stopping_distance_100_0 turning_radius", "km/h":"speed_max",
    "L":"tank_capacity tank_capacity_ski_bag",
}
EXPECTED_UNIT = {metric: unit for unit, metrics in UNITS.items() for metric in metrics.split()}
PRIMARY = {"oem_archive","oem_brochure","oem_manual","oem_press","oem_service","homologation","government_record","independent_test"}
STATUSES = {"exact","qualified","corroborated","derived","unknown"}
FULL_MAP_CAVEATS = {"full_engine_torque_map","rolling_radius_loaded","stopping_distance_100_0","laden_ground_clearance"}
TEXT_FIELDS = {"section","field","publisher","title","market"}


class Invalid(ValueError):
    pass


def require(ok, why):
    if not ok:
        raise Invalid(why)


def uniq(pairs):
    result = {}
    for k, v in pairs:
        require(k not in result, f"duplicate JSON key {k!r}")
        result[k] = v
    return result


def parse(raw):
    def no_constant(token):
        raise Invalid(f"non-finite literal {token}")
    require(0 < len(raw) <= 350_000, "bounded JSON document")
    return json.loads(raw.decode("utf-8"), object_pairs_hook=uniq, parse_constant=no_constant)


def read(path):
    with Path(path).open("rb") as f:
        return f.read(350_001)


def text(value):
    return type(value) is str and 0 < len(value) <= 700 and value.strip() == value and "\n" not in value


def finite(value):
    return type(value) in (int,float) and math.isfinite(value)


def exactly_date(s):
    if not text(s):
        return False
    if re.fullmatch(r"[0-9]{4}-[0-9]{2}", s):
        s += "-01"
    if not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", s):
        return False
    try:
        return dt.date.fromisoformat(s).isoformat() == s
    except ValueError:
        return False


def amounts(metric, unit, val):
    if metric.endswith("_range"):
        return type(val) is list and len(val)==2 and all(finite(v) and v > 0 for v in val) and val[0] <= val[1]
    if metric == "forward_ratios":
        return type(val) is list and len(val)==5 and all(finite(v) and v > 0 for v in val) and all(a>b for a,b in zip(val,val[1:]))
    if unit == "text":
        return text(val)
    if unit == "ISO8601-precision":
        return exactly_date(val)
    if unit in ("count","rpm"):
        return type(val) is int and val > 0
    if unit == "N*m@rpm":
        return False  # This ledger cannot attest whole factory torque curves.
    return finite(val) and val > 0


def find(r, key, source):
    a = [c for c in r["claims"] if c["metric"]==key and c["source_id"]==source]
    require(len(a)==1, f"ambiguous or missing critical claim {key}/{source}")
    return a[0]


def validate(packet, *, frozen_raw=None, byte_check=False):
    require(type(packet) is dict and set(packet)=={"schema","source_review_date","authority","sources","rows","dispositions"}
            and packet["schema"] == SCHEMA and exactly_date(packet["source_review_date"]) and text(packet["authority"]), "ledger schema")
    sources = packet["sources"]
    require(type(sources) is dict and 10<=len(sources)<=70, "source inventory")
    for sid, source in sources.items():
        require(re.fullmatch(r"[a-z][a-z0-9_]{1,40}",sid), "unsafe source ID")
        require(set(source)=={"source_class","publisher","title","url","document_date","market","format","sha256"},
                f"source structure {sid}")
        require(source["source_class"] in PRIMARY|{"secondary","supplier_catalog"} and source["format"] in {"html","pdf","json"},
                f"source class or format {sid}")
        require(all(text(source[k]) for k in TEXT_FIELDS & source.keys()), f"missing source description {sid}")
        require(source["document_date"] is None or text(source["document_date"]), f"bad document date {sid}")
        require(text(source["url"]), f"empty source URL {sid}")
        u=urlsplit(source["url"])
        require(u.scheme=="https" and u.hostname and u.username is None and u.password is None and u.port is None and u.path and not u.fragment,
                f"not a direct reviewable HTTPS document URL {sid}")
        require(source["sha256"] is None or bool(re.fullmatch(r"[a-f0-9]{64}",source["sha256"])),
                f"bad source hash {sid}")
    rows = packet["rows"]
    require(type(rows) is list and len(rows)==len(MODELS), "western model inventory")
    ids = [x["model_key"] for x in rows]
    require(set(ids)==set(MODELS) and len(set(ids))==len(ids), "missing, duplicate, or foreign model ID")
    found = {x["model_key"]:x for x in rows}
    for key, row in found.items():
        require(set(row)=={"model_key","trim_id","market","trim_year","engine","transmission","body","applicability_note","claims"}
                and row["trim_id"]==MODELS[key] and type(row["trim_year"]) is int and 1995<=row["trim_year"]<=2007
                and all(text(row[k]) for k in ("market","engine","transmission","body","applicability_note")), f"trim identity {key}")
        claims = row["claims"]
        require(type(claims) is list and len(claims)>25,"incomplete evidence inventory")
        triples=set()
        for c in claims:
            require(type(c) is dict and set(c)=={"metric","value","unit","status","source_id","locator","note","protocol"}, "claim structure")
            metric, val, unit, status, sid, loc, note, protocol = (c[k] for k in
                ("metric","value","unit","status","source_id","locator","note","protocol"))
            require(metric in EXPECTED_UNIT and EXPECTED_UNIT[metric]==unit, f"unit mismatch {key}/{metric}")
            require(status in STATUSES and (note is None or text(note)) and (protocol is None or text(protocol)), "claim status/note")
            k=(metric,status,sid)
            require(k not in triples, f"repeated claim {key}/{k}")
            triples.add(k)
            if status=="unknown":
                require(val is None and loc is None and sid is None and text(note), f"unknown must stay held {metric}")
                continue
            require(sid in sources and loc is not None and amounts(metric,unit,val), f"unusable cited claim {key}/{metric}")
            require(set(loc)=={"section","field","pdf_page","printed_page"} and all(text(loc[x]) for x in ("section","field")),
                    f"insufficient cited locator {sid}/{metric}")
            f=sources[sid]["format"]
            require((type(loc["pdf_page"]) is int and loc["pdf_page"]>0) if f=="pdf" else loc["pdf_page"] is None,
                    f"wrong PDF page for source locator {sid}/{metric}")
            require(loc["printed_page"] is None or (type(loc["printed_page"]) is int and loc["printed_page"]>0),
                    f"invalid printed page {sid}/{metric}")
            require(status not in {"exact","qualified","derived"} or sources[sid]["source_class"] in PRIMARY,
                    f"secondary was promoted {sid}/{metric}")
            require(sources[sid]["source_class"]!="independent_test" or status!="exact", "test cannot become a factory specification")
            if unit in {"L/100km","mpg(UK)","g/km"} and not metric.startswith("older_"):
                require(protocol is not None, f"missing fuel/CO2 test context {sid}/{metric}")
        require(all((m,"unknown",None) in triples for m in FULL_MAP_CAVEATS), f"factory caveats were dropped {key}")
    require(len(packet["dispositions"])==4 and {x["model_key"] for x in packet["dispositions"]}==set(MODELS)
            and all(set(x)=={"model_key","question","resolution"} and text(x["question"]) and text(x["resolution"])
                    for x in packet["dispositions"]), "conflict dispositions")
    op, mb, toy, dae = map(found.get,MODELS)
    prove = lambda row, field, src: find(row,field,src)["value"]
    require(prove(op,"running_order_mass","opel_pl_2007")+prove(op,"payload_stated","opel_pl_2007") ==
            prove(op,"max_authorized_mass","opel_pl_2007") == 1610, "Opel driver-inclusive mass/payload join")
    require(prove(mb,"speed_max","mb_fedro_1mc638")==240 and prove(mb,"final_drive","mb_fedro_1mc638")==3.07
            and prove(mb,"max_authorized_mass_range","mb_fedro_1mc638")==[2300,2330], "Mercedes common type approval facts")
    require(prove(toy,"speed_max","toyota_ncf_ratio")==180 and len([c for c in toy["claims"] if c["metric"]=="speed_max" and c["value"]!=180])==0,
            "Prado 193 km/h, or another unmatched speed, must not enter OEM benchmark")
    require(prove(toy,"final_drive","toyota_ncf_ratio")==3.727 and prove(toy,"transfer_high","toyota_ncf_ratio")==1
            and prove(toy,"transfer_low","toyota_ncf_ratio")==2.566,
            "wrong Prado petrol differential or corrupted transfer ratios")
    require(prove(toy,"announcement_date","toyota_euro_iv")=="2006-12-22" and
            prove(toy,"retail_effective_date","toyota_euro_iv")=="2007-01-01", "Toyota publication and retail must be distinct dates")
    for mode in ("urban","extra_urban","combined"):
        a=f"fuel_{mode}"
        native=prove(toy,a+"_uk_mpg","toyota_euro_iv")
        metric=prove(toy,a,"toyota_euro_iv")
        require(metric==round(100 * 4.54609 /(1.609344*native),2), "bad imperial MPG conversion")
    require(prove(toy,"power","toyota_euro_iv")==
            round(prove(toy,"power_din_ps","toyota_euro_iv")*.73549875)==
            round(prove(toy,"power_imperial_hp","toyota_euro_iv")*.7456998716), "PS/bhp/kW tokens not exchangeable")
    require(prove(dae,"acceleration_0_100","daewoo_nl_brochure")==12.5 and prove(dae,"peak_torque","daewoo_nl_brochure")==123
            and all(c["status"]=="unknown" for c in dae["claims"] if c["metric"]=="fuel_combined"), "Nexia wrong SOHC row or combined fuel fabricated")
    if frozen_raw is not None:
        require(hashlib.sha256(frozen_raw).hexdigest()==TRIM_FILE_SEALED_SHA256, "frozen LR-127 trim bytes failed pin")
        frozen = parse(frozen_raw)["models"]
        require(all(frozen[k]["trim_id"]==v for k,v in MODELS.items()), "frozen LR-127 trim IDs drifted")
    if byte_check:
        expected={"schema":SCHEMA,"source_review_date":"2026-12-16",
                  "authority":"Evidence only; no production or real-world fit authorization.",
                  "sources":build_ledger.SOURCES,"rows":build_ledger.ROWS,"dispositions":build_ledger.DISPOSITIONS}
        require(packet==expected, "reviewed transcription changed; no unattended promotion")
    return {"claims":sum(len(r["claims"]) for r in rows),"statuses":{s:sum(c["status"]==s for r in rows for c in r["claims"]) for s in sorted(STATUSES)},
            "models":len(rows),"sources":len(sources),"pin_checked":frozen_raw is not None}


def verify_source_file(packet, assignment):
    sid, delimiter, path=assignment.partition("=")
    require(delimiter=="=" and bool(path) and sid in packet["sources"], "source file must use existing-source-id=path")
    inventory=packet["sources"][sid]
    require(inventory["sha256"] is not None, f"source {sid} has no reviewed byte digest")
    h=hashlib.sha256()
    size=0
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(65536),b""):
            size += len(chunk)
            require(size <= 64*1024*1024,"source file too large")
            h.update(chunk)
    require(size>0 and h.hexdigest()==inventory["sha256"], f"reviewed source bytes failed digest: {sid}")
    return sid


def main(argv=None):
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--ledger",type=Path,default=HERE/"ledger.json")
    ap.add_argument("--frozen-trims",type=Path,help="Original LR127 public powertrain_specs.json, exact byte pin.")
    ap.add_argument("--structural-only",action="store_true",help="Do not require checked-in reviewed transcription to match.")
    ap.add_argument("--source-file",action="append",default=[],help="Optional local reviewed bytes as source_id=path, repeatable.")
    a=ap.parse_args(argv)
    try:
        raw=read(a.ledger)
        packet=parse(raw)
        check=validate(packet,frozen_raw=read(a.frozen_trims) if a.frozen_trims else None,byte_check=not a.structural_only)
        validated_sources=[verify_source_file(packet,f) for f in a.source_file]
        require(len(set(validated_sources))==len(validated_sources),"duplicate source files")
        check["source_files_verified"]=sorted(validated_sources)
        check["sha256"]=hashlib.sha256(raw).hexdigest()
        print(json.dumps(check,sort_keys=True))
        return 0
    except (ValueError,KeyError,TypeError,OSError,OverflowError,UnicodeError) as e:
        print(f"LR129 western evidence refused: {e}",file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
