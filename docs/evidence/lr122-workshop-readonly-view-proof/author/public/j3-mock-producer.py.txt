#!/usr/bin/env python3
"""Standalone fictional workshop: diagnostics, quote, timed work order, repair.

Inputs are snapshots. No world, engine, saves, game economy or storage is opened.
"""
from __future__ import annotations

import argparse
from copy import deepcopy
from dataclasses import dataclass
import hashlib
import json
import re
import sys

COMPONENTS = ("tires", "brakes", "suspension", "steering", "engine",
              "cooling", "transmission", "battery", "body")
KEY = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,63}")
VEHICLE_ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9._:-]{0,63}")
MAX_JSON_BYTES = 131_072
MAX = 9_007_199_254_740_991
QUOTE_MINUTES = 15
MAX_JOBS = 3

# Thresholds and bench targets are prototype tuning, not clinical inspection or
# OEM service guidance. Thresholds are permyriad; parts count is integral.
HOLD = {"tires": 2200, "brakes": 2500, "suspension": 1800, "steering": 2700,
        "engine": 1700, "cooling": 1600, "transmission": 1600, "battery": 1250,
        "body": 1600}
SERVICE = {k: 6500 if k != "body" else 5000 for k in COMPONENTS}


@dataclass(frozen=True)
class Work:
    component: str
    preventive: bool
    ceiling: int
    gain: int
    minutes: int
    parts: tuple[tuple[str, int], ...]


WORK = {
    "replace_tires": Work("tires", False, 9800, 10000, 38, (("tire", 4),)),
    "replace_brakes": Work("brakes", False, 9400, 10000, 55, (("pad_set", 2), ("brake_fluid", 1))),
    "repair_suspension": Work("suspension", False, 8900, 6400, 75, (("damper", 2), ("bushing_pair", 1))),
    "repair_steering": Work("steering", False, 9100, 6900, 65, (("steering_link", 1),)),
    "rebuild_engine": Work("engine", False, 8500, 6100, 150, (("engine_rebuild_kit", 1), ("engine_oil", 1))),
    "repair_cooling": Work("cooling", False, 9350, 8900, 52, (("coolant", 1), ("cooling_repair_kit", 1))),
    "repair_transmission": Work("transmission", False, 8750, 6400, 120, (("transmission_kit", 1), ("transmission_fluid", 1))),
    "replace_battery": Work("battery", False, 9850, 10000, 25, (("battery", 1),)),
    "repair_body": Work("body", False, 8500, 6400, 125, (("panel_kit", 1), ("panel_fasteners", 1))),
    "adjust_steering": Work("steering", True, 9400, 550, 28, ()),
    "service_engine_oil": Work("engine", True, 9450, 500, 24, (("engine_oil", 1),)),
    "service_coolant": Work("cooling", True, 9550, 640, 31, (("coolant", 1),)),
    "service_transmission_fluid": Work("transmission", True, 9300, 470, 31, (("transmission_fluid", 1),)),
}


class WorkshopError(ValueError):
    def __init__(self, code, **details):
        super().__init__(code)
        self.code = code
        self.details = details


def fail(code, **details):
    raise WorkshopError(code, **details)


def require(ok, code, **details):
    if not ok:
        fail(code, **details)


def key(value):
    return type(value) is str and KEY.fullmatch(value) is not None


def vehicle_id(value):
    return type(value) is str and VEHICLE_ID.fullmatch(value) is not None


def uint(value, limit=MAX):
    return type(value) is int and 0 <= value <= limit


def minute(value):
    require(uint(value, MAX-1000), "INVALID_TIME")
    return value


def encode(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("ascii")


def stamp(label, value):
    return hashlib.sha256(label.encode("ascii")+b"\x00"+encode(value)).hexdigest()


def vehicle_view(vehicle):
    require(type(vehicle) is dict and type(vehicle.get("schema_version")) is int and
            vehicle["schema_version"] == 1 and vehicle_id(vehicle.get("vehicle_id")), "INVALID_VEHICLE")
    values = vehicle.get("components")
    require(type(values) is dict and set(values) == set(COMPONENTS) and
            all(uint(v, 10000) for v in values.values()), "INVALID_COMPONENTS")
    return {"schema_version": 1, "vehicle_id": vehicle["vehicle_id"], "components": values.copy()}


def shop_view(shop):
    require(type(shop) is dict and type(shop.get("schema_version")) is int and
            shop["schema_version"] == 1 and key(shop.get("workshop_id")) and
            uint(shop.get("revision")), "INVALID_WORKSHOP")
    require(type(shop.get("open")) is bool and type(shop.get("staffed")) is bool,
            "INVALID_SERVICE_GATE")
    closure = shop.get("closure_reason")
    require(closure is None or (key(closure) and not shop["open"]), "INVALID_SERVICE_GATE")
    stock = shop.get("stock")
    require(type(stock) is dict and all(key(k) and uint(v) for k, v in stock.items()),
            "INVALID_STOCK")
    return {k: shop[k] for k in ("schema_version", "workshop_id", "revision", "open", "staffed")} | {
        "stock": stock.copy(), "closure_reason": closure}


def gate(shop):
    if not shop["open"]:
        return "CLOSED"
    if not shop["staffed"]:
        return "UNSTAFFED"
    return "AVAILABLE"


def missing_parts(stock, needed):
    return {k: count-stock.get(k, 0) for k, count in sorted(needed.items()) if stock.get(k, 0) < count}


def can_service(job, old):
    if job.preventive:
        # Fluids/adjustment cannot repair a damaged component, nor push it to as-new.
        return SERVICE[job.component] <= old < job.ceiling
    return old < SERVICE[job.component]


def option(name, job, old):
    after = min(job.ceiling, old+job.gain)
    # Disassembly effort rises with severity, not player idle time. Preventive
    # jobs are bounded by their fixed time; see the fixture/documentation.
    minutes = job.minutes + (0 if job.preventive else max(0, 5000-old)//500)
    return {"service_id": name, "component": job.component,
            "kind": "preventive" if job.preventive else "repair",
            "before": old, "after": after, "minutes": minutes,
            "parts": dict(job.parts)}


def diagnose(vehicle, workshop):
    v, w = vehicle_view(vehicle), shop_view(workshop)
    issues, choices = [], []
    for component in COMPONENTS:
        value = v["components"][component]
        status = ("unsafe_inspection" if value < HOLD[component] else
                  "due" if value < SERVICE[component] else "operable")
        issues.append({"component": component, "condition": value, "status": status})
        for name, job in sorted(WORK.items()):
            if job.component == component and can_service(job, value):
                row = option(name, job, value)
                choices.append(row | {"missing_parts": missing_parts(w["stock"], row["parts"])})
    return {"vehicle_id": v["vehicle_id"], "workshop_id": w["workshop_id"],
            "service_state": gate(w), "closure_reason": w["closure_reason"],
            "inspection": issues, "available_requests": choices,
            "driving_recommendation": ("inspect_and_recover" if any(x["status"] == "unsafe_inspection"
                                         for x in issues) else "no_fixture_recovery_flag")}


def plan(service_ids, values):
    require(type(service_ids) is list and 1 <= len(service_ids) <= MAX_JOBS and
            all(key(x) and x in WORK for x in service_ids), "INVALID_REQUEST")
    seen, parts, jobs = set(), {}, []
    for name in sorted(service_ids):
        job = WORK[name]
        require(job.component not in seen, "DUPLICATE_COMPONENT", component=job.component)
        seen.add(job.component)
        old = values[job.component]
        require(can_service(job, old), "SERVICE_NOT_INDICATED", service_id=name)
        row = option(name, job, old)
        jobs.append(row)
        for sku, n in row["parts"].items():
            parts[sku] = parts.get(sku, 0)+n
    return jobs, dict(sorted(parts.items()))


def quote_service(vehicle, workshop, service_ids, at_minute):
    v, w = vehicle_view(vehicle), shop_view(workshop)
    now = minute(at_minute)
    g = gate(w)
    require(g == "AVAILABLE", g, closure_reason=w["closure_reason"])
    require(w["revision"] < MAX, "REVISION_EXHAUSTED")
    jobs, parts = plan(service_ids, v["components"])
    missing = missing_parts(w["stock"], parts)
    require(not missing, "PARTS_UNAVAILABLE", missing=missing)
    q = {"schema_version": 1, "vehicle_id": v["vehicle_id"], "workshop_id": w["workshop_id"],
         "vehicle_condition_sha256": stamp("vehicle-condition-v1", v),
         "workshop_revision": w["revision"], "workshop_state_sha256": stamp("workshop-state-v1", w),
         "service_ids": sorted(service_ids), "jobs": jobs, "parts": parts,
         "quoted_minute": now, "start_before_minute": now+QUOTE_MINUTES,
         "labor_minutes": sum(x["minutes"] for x in jobs), "fee_minor_units": None,
         "economy": "not_connected"}
    return q | {"quote_id": stamp("workshop-quote-v1", q)}


def validate_quote(vehicle, workshop, quote):
    require(type(quote) is dict, "INVALID_QUOTE")
    v, w = vehicle_view(vehicle), shop_view(workshop)
    require(quote.get("vehicle_id") == v["vehicle_id"] and quote.get("workshop_id") == w["workshop_id"],
            "STALE_IDENTITY")
    require(quote.get("vehicle_condition_sha256") == stamp("vehicle-condition-v1", v), "STALE_CONDITION")
    require(type(quote.get("workshop_revision")) is int and quote["workshop_revision"] == w["revision"],
            "STALE_REVISION")
    g = gate(w)
    require(g == "AVAILABLE", g, closure_reason=w["closure_reason"])
    require(quote.get("workshop_state_sha256") == stamp("workshop-state-v1", w), "STALE_STOCK_OR_GATE")
    canonical = quote_service(v, w, quote.get("service_ids"), quote.get("quoted_minute"))
    require(encode(canonical) == encode(quote), "INVALID_QUOTE")
    return canonical


def start_service(vehicle, workshop, quote, at_minute):
    """Explicit acceptance of the quote. Pure ticket; no stock is reserved here."""
    now = minute(at_minute)
    q = validate_quote(vehicle, workshop, quote)
    require(q["quoted_minute"] <= now < q["start_before_minute"], "QUOTE_EXPIRED_OR_EARLY")
    ticket = {"schema_version": 1, "quote": q, "start_minute": now,
              "ready_minute": now+q["labor_minutes"]}
    return ticket | {"work_order_id": stamp("workshop-order-v1", ticket)}


def complete_service(vehicle, workshop, order, at_minute):
    """Preflight and return a single atomic candidate; caller must persist via CAS."""
    now = minute(at_minute)
    require(type(order) is dict and uint(order.get("start_minute")), "INVALID_WORK_ORDER")
    canonical = start_service(vehicle, workshop, order.get("quote"), order["start_minute"])
    require(encode(order) == encode(canonical), "INVALID_WORK_ORDER")
    require(now >= canonical["ready_minute"], "WORK_NOT_READY", ready_minute=canonical["ready_minute"])
    q = canonical["quote"]
    v, w = deepcopy(vehicle), deepcopy(workshop)
    for row in q["jobs"]:
        v["components"][row["component"]] = row["after"]
    for sku, quantity in q["parts"].items():
        w["stock"][sku] -= quantity
    w["revision"] += 1
    return {"vehicle": v, "workshop": w, "receipt": {
        "work_order_id": canonical["work_order_id"], "quote_id": q["quote_id"],
        "vehicle_id": v["vehicle_id"], "workshop_id": w["workshop_id"],
        "previous_workshop_revision": q["workshop_revision"], "workshop_revision": w["revision"],
        "vehicle_condition_before_sha256": q["vehicle_condition_sha256"],
        "vehicle_condition_after_sha256": stamp("vehicle-condition-v1", vehicle_view(v)),
        "completed_minute": now, "changes": q["jobs"], "parts_used": q["parts"], "fee_minor_units": None}}


def distinct_pairs(entries):
    d = {}
    for k, v in entries:
        require(k not in d, "DUPLICATE_JSON_KEY", key=k)
        d[k] = v
    return d


def operation(name, payload):
    require(type(payload) is dict, "INVALID_PAYLOAD")
    vehicle, shop = payload.get("vehicle"), payload.get("workshop")
    if name == "diagnose":
        return diagnose(vehicle, shop)
    now = payload.get("at_minute")
    if name == "quote":
        return quote_service(vehicle, shop, payload.get("service_ids"), now)
    if name == "start":
        return start_service(vehicle, shop, payload.get("quote"), now)
    if name == "complete":
        return complete_service(vehicle, shop, payload.get("order"), now)
    fail("INVALID_OPERATION")


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("operation", choices=("diagnose", "quote", "start", "complete"))
    args = cli.parse_args(argv)
    try:
        raw = sys.stdin.buffer.read(MAX_JSON_BYTES+1)
        require(len(raw) <= MAX_JSON_BYTES, "INPUT_TOO_LARGE")
        payload = json.loads(raw.decode("utf-8"), object_pairs_hook=distinct_pairs,
                             parse_constant=lambda _: fail("INVALID_JSON"))
        print(encode(operation(args.operation, payload)).decode("ascii"))
    except WorkshopError as err:
        print(encode({"error": err.code, "details": err.details}).decode("ascii"), file=sys.stderr)
        return 2
    except (ValueError, TypeError, OverflowError, RecursionError, KeyError):
        print('{"error":"INVALID_JSON_OR_STRUCTURE"}', file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
