"""Detached deterministic vehicle maintenance model for OROM LR-119.

State and telemetry are explicit inputs. No database, stock engine, random
failure, time-of-day timer, file writer, workshop or real-save dependency.
Authoritative vehicle telemetry and authorization belong at the game boundary.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass, fields
from pathlib import Path
from typing import Any

COMPONENTS = (
    "tires", "brakes", "suspension", "steering", "engine",
    "cooling", "transmission", "battery", "body",
)
PERMYRIAD = 10_000
WEAR_DEN = 10_000_000_000
FUEL_DEN = 90_000_000  # LCM(1000 m/km * permyriad, 3600 s/h).
SCHEMA_VERSION = 1
MAX_ODOMETER_M = 10_000_000_000
MAX_SAMPLE_ID = (1 << 53) - 1
MAX_TANK_ML = 200_000
MAX_PAYLOAD_BYTES = 32_768
DEFAULT_PROFILE = "rural_hatch"
ID_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._:-]{0,63}")
ZONES = frozenset({"none", "front", "side", "rear", "underbody"})


class ConditionError(ValueError):
    """Input is outside the prototype's public validation contract."""


@dataclass(frozen=True, slots=True)
class Profile:
    tank_ml: int
    nominal_ml_km: int
    idle_ml_hour: int
    rolling_factor_bp: int


PROFILES = {
    "rural_hatch": Profile(45_000, 75, 650, 10_000),
    "farm_pickup": Profile(70_000, 115, 850, 10_800),
    "district_minibus": Profile(80_000, 128, 950, 11_500),
}
# Micro-points of permyriad health lost per metre on a neutral journey.
# Approximate game calibration, not a forecast for a real vehicle.
NORMAL_MICRO_BY_M = {
    "tires": 160, "brakes": 95, "suspension": 65, "steering": 25,
    "engine": 28, "cooling": 24, "transmission": 32, "battery": 10, "body": 0,
}
COLLISION_SHARES = {
    "front": {"tires": 1800, "brakes": 2400, "suspension": 5800, "steering": 6800, "engine": 5500,
              "cooling": 9500, "transmission": 2700, "battery": 3500, "body": 9600},
    "side": {"tires": 5100, "brakes": 2400, "suspension": 7800, "steering": 3700, "engine": 700,
             "cooling": 1300, "transmission": 1000, "battery": 500, "body": 9500},
    "rear": {"tires": 2500, "brakes": 1900, "suspension": 4900, "steering": 800, "engine": 900,
             "cooling": 900, "transmission": 1000, "battery": 1000, "body": 8900},
    "underbody": {"tires": 3500, "brakes": 5400, "suspension": 7800, "steering": 4500, "engine": 2200,
                  "cooling": 1700, "transmission": 6800, "battery": 500, "body": 3300},
}
SEVERE_CRASH_MM_S = 12_000
# Above this impact, one independent structural dimension and a relevant
# localized component require attention. These are prototype thresholds.
SEVERE_IMPACT_CAPS = {
    "front": ("cooling", 2600),
    "side": ("suspension", 2700),
    "rear": ("suspension", 3200),
    "underbody": ("transmission", 2500),
}
TOW_THRESHOLDS = {
    "tires": 1000, "brakes": 1700, "suspension": 1400, "steering": 1700,
    "engine": 1300, "cooling": 1000, "transmission": 1500, "body": 2000,
}


def _bounded(name: str, value: Any, low: int, high: int) -> int:
    if type(value) is not int or value < low or value > high:
        raise ConditionError(f"{name} must be an integer in [{low}, {high}]")
    return value


def _expect_dict(name: str, value: Any) -> dict:
    if not isinstance(value, dict):
        raise ConditionError(f"{name} must be an object")
    return value


def _pairs(entries: list[tuple[str, Any]]) -> dict:
    result = {}
    for k, v in entries:
        if k in result:
            raise ConditionError(f"duplicate JSON key {k!r}")
        result[k] = v
    return result


def _reject_constant(value: str) -> None:
    raise ConditionError(f"non-finite value {value!r}")


def _copy_json(value: Any, depth: int = 0) -> Any:
    # Preserve portable extension keys without permitting non-JSON, very large
    # or deeply recursive objects. Use strict integers for exact engine exchange.
    if depth > 8:
        raise ConditionError("payload nesting exceeds limit")
    if value is None or type(value) is bool:
        return value
    if type(value) is int:
        return _bounded("JSON integer", value, -MAX_SAMPLE_ID, MAX_SAMPLE_ID)
    if type(value) is str:
        try:
            if len(value.encode("utf-8")) > 4096:
                raise ConditionError("string exceeds UTF-8 limit")
        except UnicodeEncodeError as exc:
            raise ConditionError("invalid UTF-8 string") from exc
        return value
    if type(value) is list and len(value) <= 128:
        return [_copy_json(item, depth + 1) for item in value]
    if type(value) is dict and len(value) <= 128:
        result = {}
        for k, v in value.items():
            if type(k) is not str or not k or len(k) > 128:
                raise ConditionError("invalid JSON object key")
            _copy_json(k, depth+1)
            result[k] = _copy_json(v, depth+1)
        return result
    raise ConditionError("invalid or oversized portable JSON value")


def _canonical(obj: dict) -> str:
    data = json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":"), allow_nan=False)
    if len(data.encode("utf-8")) > MAX_PAYLOAD_BYTES:
        raise ConditionError("portable JSON exceeds byte limit")
    return data


def decode_json(text: str | bytes) -> dict:
    if not isinstance(text, (str, bytes)):
        raise ConditionError("expected JSON bytes or string")
    # This cap precedes decoding. _copy_json enforces structural limits after.
    try:
        n = len(text if isinstance(text, bytes) else text.encode("utf-8"))
        if n > MAX_PAYLOAD_BYTES:
            raise ConditionError("portable JSON exceeds byte limit")
        if isinstance(text, bytes):
            text = text.decode("utf-8")
        parsed = json.loads(text, object_pairs_hook=_pairs, parse_constant=_reject_constant)
    except ConditionError:
        raise
    except (UnicodeError, ValueError, RecursionError) as exc:
        raise ConditionError("invalid JSON") from exc
    return _expect_dict("payload", _copy_json(parsed))


def _full_components(name: str, value: Any, maximum: int) -> dict[str, int]:
    obj = _expect_dict(name, value)
    if set(obj) != set(COMPONENTS):
        raise ConditionError(f"{name} must contain exactly the nine known components")
    return {k: _bounded(f"{name}.{k}", obj[k], 0, maximum) for k in COMPONENTS}


def validate_state(value: dict) -> dict:
    """Return a detached normalized state, accepting a minimal v1 handoff.

    Presence of known optional fields is distinct from invalid null/out-of-range
    content. Unrecognized additive top-level portable JSON is preserved.
    """
    obj = _expect_dict("state", _copy_json(value))
    _bounded("schema_version", obj.get("schema_version"), SCHEMA_VERSION, SCHEMA_VERSION)
    vehicle_id = obj.get("vehicle_id")
    if type(vehicle_id) is not str or not ID_RE.fullmatch(vehicle_id):
        raise ConditionError("vehicle_id must be 1-64 ASCII identifier characters")
    profile = obj.get("profile", DEFAULT_PROFILE)
    if type(profile) is not str or profile not in PROFILES:
        raise ConditionError("unknown vehicle condition profile")
    tank = _bounded("tank_ml", obj.get("tank_ml", PROFILES[profile].tank_ml), 1, MAX_TANK_ML)
    fuel = _bounded("fuel_ml", obj.get("fuel_ml", tank), 0, tank)
    fuel_carry = _bounded("fuel_remainder", obj.get("fuel_remainder", 0), 0, FUEL_DEN-1)
    if not fuel and fuel_carry:
        raise ConditionError("empty tank cannot carry unmet fuel consumption")
    result = {
        **obj,
        "profile": profile,
        "components": _full_components("components", obj.get("components"), PERMYRIAD),
        "odometer_m": _bounded("odometer_m", obj.get("odometer_m", 0), 0, MAX_ODOMETER_M),
        "fuel_ml": fuel,
        "tank_ml": tank,
        "last_sample_id": _bounded("last_sample_id", obj.get("last_sample_id", 0), 0, MAX_SAMPLE_ID),
        "wear_remainder": _full_components("wear_remainder", obj.get("wear_remainder", dict.fromkeys(COMPONENTS, 0)), WEAR_DEN-1),
        "fuel_remainder": fuel_carry,
    }
    _canonical(result)
    return result


def new_state(vehicle_id: str, profile: str = DEFAULT_PROFILE, *, fuel_ml: int | None = None) -> dict:
    state = dict(schema_version=SCHEMA_VERSION, vehicle_id=vehicle_id, profile=profile,
                 components=dict.fromkeys(COMPONENTS, PERMYRIAD))
    if fuel_ml is not None:
        state["fuel_ml"] = fuel_ml
    return validate_state(state)


def dump_state(state: dict) -> str:
    return _canonical(validate_state(state))


def load_state(text: str | bytes) -> dict:
    return validate_state(decode_json(text))


@dataclass(frozen=True, slots=True)
class Sample:
    """Bounded measured input; permyriad loads and contact are documented."""

    sample_id: int
    duration_s: int
    distance_m: int = 0
    powered_distance_m: int = 0
    engine_on_s: int = 0
    idle_s: int = 0
    load_bp: int = 0
    roughness_bp: int = 0
    coolant_deci_c: int = 900
    hard_brake_m: int = 0
    overrev_s: int = 0
    starts: int = 0
    impact_delta_v_mm_s: int = 0
    impact_zone: str = "none"
    towed: bool = False

    @classmethod
    def from_mapping(cls, value: dict) -> Sample:
        obj = _expect_dict("sample", _copy_json(value))
        permitted = {f.name for f in fields(cls)}
        if not set(obj) <= permitted or not {"sample_id", "duration_s"} <= set(obj):
            raise ConditionError("missing or unknown sample fields")
        return cls(**obj).checked()

    def checked(self) -> Sample:
        _bounded("sample_id", self.sample_id, 1, MAX_SAMPLE_ID)
        dt = _bounded("duration_s", self.duration_s, 1, 3600)
        distance = _bounded("distance_m", self.distance_m, 0, min(50_000, 75*dt))
        engine_on = _bounded("engine_on_s", self.engine_on_s, 0, dt)
        idle = _bounded("idle_s", self.idle_s, 0, engine_on)
        _bounded("powered_distance_m", self.powered_distance_m, 0, min(distance, 75*(engine_on-idle)))
        _bounded("load_bp", self.load_bp, 0, 20_000)
        _bounded("roughness_bp", self.roughness_bp, 0, PERMYRIAD)
        _bounded("coolant_deci_c", self.coolant_deci_c, -400, 1600)
        _bounded("hard_brake_m", self.hard_brake_m, 0, distance)
        _bounded("overrev_s", self.overrev_s, 0, engine_on-idle)
        _bounded("starts", self.starts, 0, min(engine_on, 12))
        dv = _bounded("impact_delta_v_mm_s", self.impact_delta_v_mm_s, 0, 50_000)
        if type(self.impact_zone) is not str or self.impact_zone not in ZONES:
            raise ConditionError("unknown impact zone")
        if bool(dv) == (self.impact_zone == "none"):
            raise ConditionError("impact speed and zone must be provided together")
        if type(self.towed) is not bool:
            raise ConditionError("towed must be a boolean")
        if self.towed and (engine_on or self.powered_distance_m or self.hard_brake_m):
            raise ConditionError("tow samples cannot report powered driving or service braking")
        return self


PHYSICS_KEYS = ("tires", "brakes", "suspension", "steering", "engine", "transmission")


def physics_factors(value: dict) -> dict[str, float]:
    """The detached physics prototype owns floors and uses these six raw factors.

    This is not an authorization to start driving. Gate separately on
    inspect_state and the world adapter. Hot coolant penalty is reflected
    through cumulative cooling condition, not by inventing active physics.
    """
    c = validate_state(value)["components"]
    result = {name: c[name]/PERMYRIAD for name in PHYSICS_KEYS}
    result["engine"] = min(c["engine"], c["cooling"])/PERMYRIAD
    return result


def refuel(value: dict, added_ml: int) -> dict:
    """Apply explicit measured refueling; no economy or service authority here."""
    s = validate_state(value)
    fuel = _bounded("added_ml", added_ml, 0, s["tank_ml"]-s["fuel_ml"])
    # Do not erase accrued fractional burn, service condition, or odometer.
    return validate_state({**s, "fuel_ml": s["fuel_ml"] + fuel})


def inspect_state(value: dict) -> dict:
    """Derive bounded simulation multipliers and non-authoritative recovery hints."""
    s = validate_state(value)
    c = s["components"]
    reasons = [k for k, threshold in TOW_THRESHOLDS.items() if c[k] <= threshold]
    if reasons:
        permission, hint = "tow_only", "recover_to_workshop"
    elif not s["fuel_ml"]:
        permission, hint = "stationary", "refuel"
        reasons = ["fuel"]
    elif c["battery"] <= 900:
        # A dead battery blocks starts, not the motion of an already running vehicle.
        permission, hint = "limp", "inspect_battery"
        reasons = ["battery"]
    else:
        driveline = ("tires", "brakes", "suspension", "steering", "engine", "cooling", "transmission")
        reasons = [k for k in driveline if c[k] <= 4000]
        permission, hint = ("limp", "inspect_condition") if reasons else ("drive", None)
    visible = ("severe" if c["body"] <= 3000 else "moderate" if c["body"] <= 6500 else
               "light" if c["body"] <= 9250 else "clean")
    return dict(
        vehicle_id=s["vehicle_id"], drive_permission=permission, recovery_hint=hint, reasons=reasons,
        can_start=s["fuel_ml"] > 0 and c["battery"] > 900 and not any(c[k] <= lim for k, lim in TOW_THRESHOLDS.items()),
        fuel_low=(s["fuel_ml"] * 100 <= s["tank_ml"] * 10),
        handling_bp={
            "tire_grip": 5700 + 4300*c["tires"]//PERMYRIAD,
            "brake_authority": 5200 + 4800*c["brakes"]//PERMYRIAD,
            "suspension_damping": 5500 + 4500*c["suspension"]//PERMYRIAD,
            "steering_precision": 6100 + 3900*c["steering"]//PERMYRIAD,
            "engine_power": 4800 + 5200*min(c["engine"], c["cooling"], c["transmission"])//PERMYRIAD,
            "start_reliability": 1500 + 8500*c["battery"]//PERMYRIAD,
            "mechanical_reliability": 4500 + 5500*min(c["engine"], c["cooling"], c["transmission"])//PERMYRIAD,
            "rolling_noise_added": ((PERMYRIAD-c["tires"])*12+(PERMYRIAD-c["suspension"])*7+
                                    (PERMYRIAD-c["body"])*4)//100,
            "body_damage": PERMYRIAD-c["body"],
        },
        visible_damage=visible,
    )


def _base_wear(s: Sample, profile: Profile) -> dict[str, int]:
    """Wear in integer sub-points; sum accumulation is partition-robust."""
    overload = max(0, s.load_bp - 7000)
    rough = s.roughness_bp
    drive = s.powered_distance_m
    rolling = s.distance_m
    tire_factor = 10_000 + rough * 7 // 10 + overload * 3 // 5
    brake_factor = 10_000 + overload * 3 // 5
    thermal_dose = max(0, s.coolant_deci_c - 1080) * s.engine_on_s
    point = 10_000  # conversion from a micro-point to the accumulator denominator
    # Apply profile rolling factor after building each normalized factor; this
    # keeps all denominator rounding independent of sample duration or distance.
    def rolling_factor(a: int) -> int:
        return a * profile.rolling_factor_bp // PERMYRIAD
    return {
        "tires": rolling*NORMAL_MICRO_BY_M["tires"]*rolling_factor(tire_factor)+
                  s.hard_brake_m*190*point,
        "brakes": (0 if s.towed else rolling*NORMAL_MICRO_BY_M["brakes"]*rolling_factor(brake_factor))+
                  s.hard_brake_m*750*brake_factor,
        "suspension": rolling*NORMAL_MICRO_BY_M["suspension"]*rolling_factor(10_000+rough*2+overload),
        "steering": rolling*NORMAL_MICRO_BY_M["steering"]*rolling_factor(10_000+rough*14//10+overload*3//10),
        "engine": drive*NORMAL_MICRO_BY_M["engine"]*(10_000+overload)+
                  (thermal_dose*640+s.overrev_s*330_000)*point,
        "cooling": drive*NORMAL_MICRO_BY_M["cooling"]*(10_000+overload*4//5)+thermal_dose*1600*point,
        "transmission": drive*NORMAL_MICRO_BY_M["transmission"]*(10_000+overload*13//10)+
                        s.overrev_s*125_000*point,
        "battery": drive*NORMAL_MICRO_BY_M["battery"]*point+s.starts*100_000*point,
        "body": rolling*15*(max(0, rough-7000)+max(0, overload-8000)),
    }


def _fuel_usage(s: Sample, profile: Profile) -> int:
    fuel_multiplier = 10_000 + s.load_bp*24//100 + s.roughness_bp*22//100
    return (s.powered_distance_m*profile.nominal_ml_km*fuel_multiplier*9 +
            s.idle_s*profile.idle_ml_hour*25_000)


def advance(value: dict, sample: Sample | dict) -> dict:
    """Consume exactly one sample and return state, deltas, flags and projection.

    Callers must commit the returned state only once. Reusing its sample ID is
    rejected. No wall-clock accumulation, side effects, or automatic repair.
    """
    prior = validate_state(value)
    s = sample.checked() if isinstance(sample, Sample) else Sample.from_mapping(sample)
    if s.sample_id != prior["last_sample_id"] + 1:
        raise ConditionError("sample_id must immediately follow last_sample_id")
    if prior["odometer_m"] + s.distance_m > MAX_ODOMETER_M:
        raise ConditionError("odometer overflow")
    before = inspect_state(prior)
    if before["drive_permission"] == "tow_only" and not s.towed and (s.distance_m or s.engine_on_s):
        raise ConditionError("immobilized vehicle requires tow telemetry")
    if not prior["fuel_ml"] and s.engine_on_s:
        raise ConditionError("empty tank cannot report powered operation")
    if s.starts and not before["can_start"]:
        raise ConditionError("vehicle condition blocks a supported start")
    result = dict(prior)
    profile = PROFILES[prior["profile"]]
    loss_subpoints = _base_wear(s, profile)
    carry: dict[str, int] = {}
    state_after_distance: dict[str, int] = {}
    for n in COMPONENTS:
        loss, r = divmod(loss_subpoints[n] + prior["wear_remainder"][n], WEAR_DEN)
        health = max(0, prior["components"][n] - loss)
        state_after_distance[n] = health
        carry[n] = r if health else 0
    condition = dict(state_after_distance)
    impact = s.impact_delta_v_mm_s
    severity = min(10_000, max(0, impact-1200)**2 * 10_000 // (19_000**2))
    if severity:
        for n, share in COLLISION_SHARES[s.impact_zone].items():
            condition[n] = max(0, condition[n]-severity*share//PERMYRIAD)
    severe = impact >= SEVERE_CRASH_MM_S
    if severe:
        condition["body"] = min(condition["body"], TOW_THRESHOLDS["body"])
        part, ceiling = SEVERE_IMPACT_CAPS[s.impact_zone]
        condition[part] = min(condition[part], ceiling)
    for n in COMPONENTS:
        if not condition[n]:
            carry[n] = 0
    burn, fuel_rem = divmod(_fuel_usage(s, profile)+prior["fuel_remainder"], FUEL_DEN)
    fuel = max(0, prior["fuel_ml"]-burn)
    result.update(components=condition, wear_remainder=carry, last_sample_id=s.sample_id,
                  odometer_m=prior["odometer_m"]+s.distance_m, fuel_ml=fuel,
                  fuel_remainder=fuel_rem if fuel else 0)
    typed = validate_state(result)
    return dict(
        state=typed,
        wear_loss={n: prior["components"][n]-state_after_distance[n] for n in COMPONENTS},
        impact_loss={n: state_after_distance[n]-condition[n] for n in COMPONENTS},
        fuel_burned_ml=prior["fuel_ml"]-fuel, severe_impact=severe,
        coolant_hot=s.engine_on_s > 0 and s.coolant_deci_c > 1080,
        projection=inspect_state(typed),
    )


def _read_text_arg(path: str) -> bytes:
    if path == "-":
        return sys.stdin.buffer.read(MAX_PAYLOAD_BYTES+1)
    with Path(path).open("rb") as fd:
        return fd.read(MAX_PAYLOAD_BYTES+1)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="op", required=True)
    p = sub.add_parser("new", help="generate a fictional portable condition record")
    p.add_argument("vehicle_id")
    p.add_argument("--profile", choices=sorted(PROFILES), default=DEFAULT_PROFILE)
    p.add_argument("--fuel-ml", type=int)
    p = sub.add_parser("inspect", help="read a detached condition fixture")
    p.add_argument("state")
    p = sub.add_parser("factors", help="project six normalized raw physics factors")
    p.add_argument("state")
    p = sub.add_parser("step", help="apply one measured telemetry fixture")
    p.add_argument("state")
    p.add_argument("sample")
    try:
        ns = parser.parse_args(argv)
        if ns.op == "new":
            out = new_state(ns.vehicle_id, ns.profile, fuel_ml=ns.fuel_ml)
        elif ns.op in {"inspect", "factors"}:
            operation = inspect_state if ns.op == "inspect" else physics_factors
            out = operation(load_state(_read_text_arg(ns.state)))
        else:
            if ns.state == ns.sample == "-":
                raise ConditionError("state and sample cannot both use stdin")
            out = advance(load_state(_read_text_arg(ns.state)), decode_json(_read_text_arg(ns.sample)))
        print(json.dumps(out, sort_keys=True, ensure_ascii=False, separators=(",", ":"), allow_nan=False))
    except (ConditionError, OSError) as exc:
        print(f"condition: {exc}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
