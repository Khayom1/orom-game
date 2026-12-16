#!/usr/bin/env python3
"""Strict supplemental guard for archived v2 packet bytes. No project access or execution."""
from decimal import Decimal, DecimalException
import json
import math
import sys

MAX = 16384
PINS = {
    "schema": "orom.lr106.routine-scalar-probe/2",
    "stock_commit": "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1",
    "owner_cut": "7b36ad06126304417e9453978838509971eb0a41",
    "source_snapshot_sha256": "01a4997ee639b08f62d296ec940905158df2ea5e842acfae886dc50ea46b67c9",
}
IDS = ("bog_rustam", "bog_mavluda", "bog_family_01_n01", "bog_family_01_n02")
STATES = ("walk", "home_rest", "night_rest", "family_time", "tea", "phone", "conversation",
          "shelter", "flee", "yield", "meal", "work", "garden", "shop")
WEATHER = {"rain": Decimal("0.08"), "wind": Decimal("0.73"), "fog": Decimal("0.55")}
KEYS = set(PINS) | set(WEATHER) | {"actor_id", "minute", "was_working", "ordinary_stock_priority"}


def require(ok):
    if not ok:
        raise ValueError("invalid or ambiguous routine probe")


def unique(items):
    obj = {}
    for k, v in items:
        require(k not in obj)
        obj[k] = v
    return obj


def reject(_):
    raise ValueError("nonfinite token")


def decimal_token(token):
    require(len(token) <= 128)
    return Decimal(token)


def int_token(token):
    require(len(token) <= 16)
    return int(token)


def relation(a, b):
    return (a > b) - (a < b)


def check_packet(raw):
    """Return a plain scalar dict, not authority. Consume THESE bytes once, not a reopened path."""
    require(type(raw) is bytes and 0 < len(raw) <= MAX)
    try:
        obj = json.loads(raw.decode("utf-8"), parse_constant=reject, parse_float=decimal_token,
                         parse_int=int_token, object_pairs_hook=unique)
        require(type(obj) is dict and set(obj) == KEYS)
        require(all(obj[k] == v for k, v in PINS.items()))
        require(type(obj["actor_id"]) is str and obj["actor_id"] in IDS)
        require(type(obj["ordinary_stock_priority"]) is str and obj["ordinary_stock_priority"] in STATES)
        require(type(obj["minute"]) is int and 0 <= obj["minute"] < 1440)
        require(type(obj["was_working"]) is bool)
        for key, boundary in WEATHER.items():
            val = obj[key]
            require(type(val) in (int, Decimal))
            dec = Decimal(val)
            require(dec.is_finite() and 0 <= dec <= 1)
            scalar = float(dec)
            require(math.isfinite(scalar))
            # No collapse to/from a dry/wet threshold or a normalized endpoint.
            for cut in (Decimal(0), boundary, Decimal(1)):
                require(relation(dec, cut) == relation(scalar, float(cut)))
            obj[key] = scalar
        return obj
    except (DecimalException, RecursionError, OverflowError) as exc:
        raise ValueError("unrepresentable routine probe") from exc


def main():
    try:
        check_packet(sys.stdin.buffer.read(MAX + 1))
    except (ValueError, OSError):
        print("INVALID_INERT_PROBE", file=sys.stderr)
        return 2
    print('{"advice_only":true,"may_mount":false,"may_write":false,"status":"HOLD_SCALARS_ONLY"}')
    return 3


if __name__ == "__main__":
    raise SystemExit(main())
