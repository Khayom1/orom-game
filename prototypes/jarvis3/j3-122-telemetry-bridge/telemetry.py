"""Bounded LR-122 detached pickup trace -> LR-119 condition sample.

Inputs describe one eight-second synthetic flat return run. No user save, wall
clock, game authentication, networking or implied collision inference. Command
distances are explicitly proxies, not measured tire force or delivered torque.
"""
from __future__ import annotations

import json
from math import isqrt

HZ = 60
TICKS = 480
MAX_BYTES = 80_000
HARD_BRAKE_BP = 8000
HEADER = {
    "schema": "orom.j3.pickup-trace.v1", "profile": "farm_pickup",
    "vehicle_id": "lr122:bridge-01", "sample_id": 1, "hz": HZ,
    "engine": "4.6.3-stable (official)", "actual_tire_load": "UNKNOWN",
}


class Rejected(ValueError):
    """Discard the whole capture. Do not pass partial telemetry to condition."""


def require(ok, why):
    if not ok:
        raise Rejected(why)


def _integer(value, low, high, name):
    require(type(value) is int and low <= value <= high, name)
    return value


def _vector(value, count, low, high, name):
    require(type(value) is list and len(value) == count, name)
    for item in value:
        _integer(item, low, high, name)
    return value


def _pairs(pairs):
    obj = {}
    for key, value in pairs:
        require(key not in obj, "duplicate JSON key")
        obj[key] = value
    return obj


def _no_float(_):
    raise Rejected("not integer telemetry")


def _parse_int(text):
    require(len(text) <= 11, "integer token too long")
    return int(text)


def _decode(raw):
    require(type(raw) is bytes and 0 < len(raw) <= MAX_BYTES, "bad capture size")
    try:
        doc = json.loads(raw.decode("utf-8"), object_pairs_hook=_pairs,
                         parse_int=_parse_int, parse_float=_no_float, parse_constant=_no_float)
    except Rejected:
        raise
    except (ValueError, RecursionError) as exc:
        raise Rejected("invalid capture JSON") from exc
    require(type(doc) is dict and set(doc) == set(HEADER) | {"case", "rows"}, "trace fields")
    for key, expected in HEADER.items():
        require(type(doc[key]) is type(expected) and doc[key] == expected, "trace " + key)
    require(doc["case"] in ("return", "wall"), "fixture")
    require(type(doc["rows"]) is list and len(doc["rows"]) == TICKS + 1, "frame count")
    return doc


def _norm2(v):
    return sum(x*x for x in v)


def _travel_um(delta_mm):
    # Flat road: remove Y suspension bob. Floor each segment to a micrometre,
    # not a metre; <0.48 mm total additional truncation across this window.
    return isqrt((delta_mm[0]**2 + delta_mm[2]**2) * 1_000_000)


def observe(raw: bytes) -> dict:
    """Validate all rows first. Wall observations are diagnostic, never samples."""
    doc = _decode(raw)
    rows = doc["rows"]
    first = None
    contacts = []
    model_loads = []
    for i, row in enumerate(rows):
        require(type(row) is list and len(row) == 10, "row shape")
        frame, elapsed, step, pos, vel, pedals, gear, wheels, hits, loads = row
        _integer(frame, 1, 2**31-1, "frame")
        if first is None:
            first = frame
        require(frame == first + i, "gap or nonmonotonic frame")
        _integer(elapsed, 0, 8_000_000, "elapsed")
        require(elapsed == (i*1_000_000 + HZ//2)//HZ, "clock discontinuity")
        _integer(step, 16_667, 16_667, "step discontinuity")
        _vector(pos, 3, -125_000, 125_000, "position")
        _vector(vel, 3, -75_000, 75_000, "velocity")
        require(_norm2(vel) <= 75_000**2, "overspeed")
        _vector(pedals, 3, -10_000, 10_000, "command")
        require(pedals[1] >= 0 and not (pedals[0] and pedals[1]), "contradictory input")
        _integer(gear, -1, 5, "gear")
        require(gear != 0 and gear*pedals[0] >= 0, "inconsistent gear")
        _integer(wheels, 0, 4, "wheel count")
        _integer(hits, 0, 6, "chassis contact count")
        _vector(loads, 4, 0, 13_100, "modeled wheel load")
        require(sum(n > 0 for n in loads) == wheels, "unsupported wheel data")
        if hits:
            contacts.append(frame)
        model_loads.extend(loads)
    return {"case": doc["case"], "rows": rows, "chassis_contact_frames": contacts,
            "model_normal_load_n_range": [min(model_loads), max(model_loads)]}


def adapt(raw: bytes) -> dict:
    """Pure, atomic projection; neither caller state nor an odometer is updated."""
    observed = observe(raw)
    rows = observed["rows"]
    require(not observed["chassis_contact_frames"], "collision: independent impact data required")
    require(observed["case"] == "return", "not a serviceable trace")
    require(all(r[7] == 4 for r in rows), "missing tire support")
    require(rows[-1][5] == [0, 0, 0], "missing terminal boundary")
    path = gas = braking = hard = reverse_command = 0
    max_error2 = 0
    for a, b in zip(rows, rows[1:]):
        delta = [end-start for start, end in zip(a[3], b[3])]
        # GodotPhysics3D steps x[n+1] = x[n] + v[n+1]/Hz. Quantized
        # endpoints allow <2 mm residual, including rounding of velocity.
        require(_norm2(delta) <= (75_000//HZ)**2, "teleport")
        residual2 = _norm2([d*HZ-v for d, v in zip(delta, b[4])])
        require(residual2 <= (2*HZ)**2, "velocity-position discontinuity")
        require(_norm2([v-u for u, v in zip(a[4], b[4])]) <= 350**2, "impulse discontinuity")
        max_error2 = max(max_error2, residual2)
        segment = _travel_um(delta)
        path += segment
        throttle_bp, brake_bp, _ = a[5]
        if throttle_bp:
            gas += segment
        if throttle_bp < 0:
            reverse_command += segment
        if brake_bp > 0:
            braking += segment
        if brake_bp >= HARD_BRAKE_BP:
            hard += segment
    net = _travel_um([b-a for a, b in zip(rows[0][3], rows[-1][3])])
    # Condition accepts only whole metres, floored ONCE per complete window.
    sample = {"sample_id": HEADER["sample_id"], "duration_s": TICKS//HZ,
              "distance_m": path//1_000_000, "powered_distance_m": gas//1_000_000,
              "hard_brake_m": hard//1_000_000, "engine_on_s": TICKS//HZ}
    return {
        "frame_span": [rows[0][0], rows[-1][0]], "intervals": TICKS,
        "sim_elapsed_us": rows[-1][1], "max_position_residual_um": isqrt(max_error2*10**6)//HZ,
        "path_um": path, "net_displacement_um": net, "brake_input_um": braking,
        "hard_brake_input_um": hard, "throttle_input_um": gas,
        "reverse_throttle_input_um": reverse_command,
        "model_normal_load_n_range": observed["model_normal_load_n_range"],
        "actual_tire_load": "UNKNOWN", "chassis_contact_frames": 0,
        "condition_sample": sample,
    }
