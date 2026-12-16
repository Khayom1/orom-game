#!/usr/bin/env python3
"""Pure fictional transport data checks. Never writes rights, requests, seats or world state."""
from collections import defaultdict
from dataclasses import dataclass
import argparse
import json
import math
import re
import sys

SCHEMA = "orom.lr117.inert-transport-plan/1.1"
SYNTHETIC_NAMESPACE = "sim117_"
SYNTHETIC_ID = re.compile(r"sim117_[a-z][a-z0-9_]{0,56}\Z")
BYTE_LIMIT = 1024 * 1024
MAX_TICK = 7 * 1440
MAX_TABLE = 1600
ID = re.compile(r"[a-z][a-z0-9_]{0,63}\Z")
TABLES = ("residents", "services", "pools", "vehicles", "bays", "routes", "trips", "grants", "routine",
          "reservations", "parking", "fallback")
SERVICE_TYPES = {"taxi", "minibus"}
KINDS = {"suv", "wagon", "utility_pickup", "sedan", "hatchback", "minibus", "light_truck"}


class Refusal(ValueError):
    pass


def require(ok, why):
    if not ok:
        raise Refusal(why)


def ident(value, label):
    require(type(value) is str and ID.fullmatch(value) is not None, f"{label}: invalid stable ID")
    return value


def synthetic_ident(value, label):
    # Source-only authorship checks still use ident(); candidate entities and
    # every reference are isolated by an obligatory, disjoint namespace.
    require(type(value) is str and SYNTHETIC_ID.fullmatch(value) is not None,
            f"{label}: use a distinct sim117_ synthetic ID")
    return value


def tristate(value, label):
    require(value is None or type(value) is bool, f"{label}: use true, false or null")
    return value


def enum(value, accepted, label):
    require(type(value) is str and value in accepted, f"{label}: unsupported value")
    return value


def fields(row, required, label):
    require(type(row) is dict and set(row) == set(required.split()), f"{label}: unexpected field set")
    return row


def rows(value, label):
    require(type(value) is list and len(value) <= MAX_TABLE, f"{label}: invalid or oversized table")
    return value


def exact_index(value, label):
    found = {}
    for row in rows(value, label):
        require(type(row) is dict, f"{label}: expected record")
        key = synthetic_ident(row.get("id"), label)
        require(key not in found, f"{label}: duplicate ID {key}")
        found[key] = row
    return found


def strict_json(raw):
    require(type(raw) is bytes and 0 < len(raw) <= BYTE_LIMIT, "JSON input size")
    text = raw.decode("utf-8")
    # Enforce a small nesting envelope before recursive decoding.
    depth, quoted, escaped = 0, False, False
    for ch in text:
        if quoted:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                quoted = False
        elif ch == '"':
            quoted = True
        elif ch in "{[":
            depth += 1
            require(depth <= 32, "JSON nesting exceeds envelope")
        elif ch in "}]":
            depth -= 1
            require(depth >= 0, "JSON unbalanced input")
    require(depth == 0 and not quoted, "JSON unbalanced input")

    def unique(pairs):
        out = {}
        for k, v in pairs:
            require(k not in out, "duplicate JSON key")
            out[k] = v
        return out

    def reject(_value):
        raise Refusal("nonfinite JSON number")

    def finite(text):
        x = float(text)
        require(math.isfinite(x), "nonfinite JSON number")
        return x

    return json.loads(text, object_pairs_hook=unique, parse_constant=reject, parse_float=finite)


def dump(value):
    return json.dumps(value, indent=2, sort_keys=True, ensure_ascii=False, allow_nan=False) + "\n"


@dataclass(frozen=True, order=True)
class Interval:
    """Half-open nonwrap interval on a hypothetical seven-day simulation clock."""
    start: int
    end: int

    @classmethod
    def parse(cls, value):
        require(type(value) is list and len(value) == 2 and all(type(v) is int for v in value),
                "window: two integer absolute simulated minutes required")
        start, end = value
        require(0 <= start < end <= MAX_TICK, "window: out of range, zero length or implicit rollover")
        return cls(start, end)

    def contains(self, other):
        return self.start <= other.start and other.end <= self.end

    def contains_tick(self, tick):
        return self.start <= tick < self.end

    def overlaps(self, other):
        return self.start < other.end and other.start < self.end


def eligibility(age, declared):
    """Minors are false in this fictional game. Adult unknown stays unknown."""
    require(type(age) is int and 0 <= age <= 120, "invalid resident age")
    tristate(declared, "explicit driving eligibility")
    require(age >= 18 or declared is not True, "minor cannot be assigned motor driving eligibility")
    return False if age < 18 else declared


def owner_tag(value):
    if value is None:
        return None
    fields(value, "kind id", "ownership")
    return (enum(value["kind"], {"individual", "household", "service", "pool"}, "ownership kind"),
            synthetic_ident(value["id"], "ownership holder"))


def group_by(items, key):
    out = defaultdict(list)
    for item in items:
        out[key(item)].append(item)
    return out


def overlap_ids(items, id_key):
    """Report each record involved in a collision, independent of input order."""
    ordered = sorted(items, key=lambda r: (r["iv"].start, r["iv"].end, r["id"]))
    collisions, active = set(), []
    for row in ordered:
        active = [seen for seen in active if seen["iv"].end > row["iv"].start]
        if active:
            collisions.add(id_key(row))
            collisions.update(id_key(seen) for seen in active)
        active.append(row)
    return collisions


class Candidate:
    """Closed shape for isolated design fixtures; parsed dictionaries stay private."""

    def __init__(self, doc):
        fields(doc, "schema audience " + " ".join(TABLES), "plan")
        require(doc["schema"] == SCHEMA and doc["audience"] == "synthetic_test_only",
                "not a synthetic LR-117 plan")
        raw = {key: exact_index(doc[key], key) for key in TABLES}
        self.people = {}
        self.households = {}
        for key, p in raw["residents"].items():
            fields(p, "id site household age occupation driving_eligibility", "resident")
            site, home = synthetic_ident(p["site"], "resident site"), synthetic_ident(p["household"], "household")
            ident(p["occupation"], "occupation")
            require(self.households.setdefault(home, site) == site, "household assigned to multiple sites")
            self.people[key] = dict(p, effective=eligibility(p["age"], p["driving_eligibility"]))

        self.services = {}
        for key, service in raw["services"].items():
            fields(service, "id type active origin_site destination_site window", "service")
            enum(service["type"], SERVICE_TYPES, "transport service type")
            tristate(service["active"], "synthetic service operator evidence")
            for field in ("origin_site", "destination_site"):
                synthetic_ident(service[field], "service site")
            self.services[key] = dict(service, iv=Interval.parse(service["window"]))

        self.pools = {}
        for key, pool in raw["pools"].items():
            fields(pool, "id site enabled", "synthetic pool")
            synthetic_ident(pool["site"], "pool site")
            tristate(pool["enabled"], "synthetic pool availability")
            self.pools[key] = dict(pool)

        self.vehicles = {}
        for key, vehicle in raw["vehicles"].items():
            fields(vehicle, "id site kind ownership available provenance initial_bay", "vehicle")
            site = synthetic_ident(vehicle["site"], "vehicle site")
            enum(vehicle["kind"], KINDS, "vehicle body kind")
            enum(vehicle["provenance"], {"synthetic_plan", "historical_review"}, "vehicle provenance")
            tristate(vehicle["available"], "vehicle available")
            own = owner_tag(vehicle["ownership"])
            if own is not None:
                k, oid = own
                if k == "individual":
                    require(oid in self.people and self.people[oid]["site"] == site, "unknown or wrong-site individual owner")
                elif k == "household":
                    require(self.households.get(oid) == site, "unknown or wrong-site household owner")
                elif k == "service":
                    require(oid in self.services and self.services[oid]["origin_site"] == site,
                            "unknown or wrong-site service ownership")
                else:
                    require(oid in self.pools and self.pools[oid]["site"] == site, "unknown or wrong-site pool ownership")
            if vehicle["initial_bay"] is not None:
                synthetic_ident(vehicle["initial_bay"], "initial bay")
            self.vehicles[key] = dict(vehicle, owner=own)

        self.bays = {}
        for key, bay in raw["bays"].items():
            fields(bay, "id site clear kinds", "bay")
            synthetic_ident(bay["site"], "bay site")
            tristate(bay["clear"], "synthetic bay clearance evidence")
            kinds = tuple(enum(v, KINDS, "bay body kind") for v in rows(bay["kinds"], "bay kinds"))
            require(kinds and len(set(kinds)) == len(kinds), "empty or repeated bay kinds")
            self.bays[key] = dict(bay, kinds=kinds)
        for v in self.vehicles.values():
            a = v["initial_bay"]
            require(a is None or (a in self.bays and self.bays[a]["site"] == v["site"]),
                    "dangling or wrong-site initial bay")

        self.routes = {}
        for key, route in raw["routes"].items():
            fields(route, "id purpose from_bay to_bay window reviewed", "synthetic route witness")
            for label in ("from_bay", "to_bay"):
                self._ref(self.bays, route[label], "synthetic route endpoint")
            enum(route["purpose"], {"private", "service"}, "synthetic route purpose")
            tristate(route["reviewed"], "synthetic route readiness")
            self.routes[key] = dict(route, iv=Interval.parse(route["window"]))

        self.trips = {}
        for key, trip in raw["trips"].items():
            fields(trip, "id resident vehicle purpose service route origin_bay destination_bay window", "trip")
            self._ref(self.people, trip["resident"], "trip resident")
            self._ref(self.vehicles, trip["vehicle"], "trip vehicle")
            for k in ("origin_bay", "destination_bay"):
                self._ref(self.bays, trip[k], "trip bay")
            if trip["route"] is not None:
                self._ref(self.routes, trip["route"], "trip synthetic route")
            enum(trip["purpose"], {"private", "service"}, "trip purpose")
            if trip["service"] is not None:
                self._ref(self.services, trip["service"], "trip service")
            require((trip["purpose"] == "service") == (trip["service"] is not None),
                    "private/service trip fields contradict")
            self.trips[key] = dict(trip, iv=Interval.parse(trip["window"]))

        self.grants = {}
        for key, grant in raw["grants"].items():
            fields(grant, "id resident vehicle issuer mode origin_bay destination_bay window active", "grant")
            self._ref(self.people, grant["resident"], "grant resident")
            self._ref(self.vehicles, grant["vehicle"], "grant vehicle")
            for k in ("origin_bay", "destination_bay"):
                self._ref(self.bays, grant[k], "grant bay")
            issuer = owner_tag(grant["issuer"])
            require(issuer is not None, "grant issuer unknown")
            enum(grant["mode"], {"owner", "household", "borrow", "pool", "service"}, "grant use scope")
            tristate(grant["active"], "authorization status")
            self.grants[key] = dict(grant, owner=issuer, iv=Interval.parse(grant["window"]))

        self.routine = {}
        for key, routine in raw["routine"].items():
            fields(routine, "id resident mode window confirmed", "routine interval")
            self._ref(self.people, routine["resident"], "routine resident")
            enum(routine["mode"], {"private_travel", "service_duty", "work", "family", "rest", "unassigned"},
                 "routine purpose")
            tristate(routine["confirmed"], "synthetic routine evidence")
            self.routine[key] = dict(routine, iv=Interval.parse(routine["window"]))

        self.reservations = {}
        for key, reservation in raw["reservations"].items():
            fields(reservation, "id resident vehicle trip window active", "reservation")
            self._ref(self.people, reservation["resident"], "reservation resident")
            self._ref(self.vehicles, reservation["vehicle"], "reservation vehicle")
            self._ref(self.trips, reservation["trip"], "reservation trip")
            tristate(reservation["active"], "reservation status")
            self.reservations[key] = dict(reservation, iv=Interval.parse(reservation["window"]))

        self.parking = {}
        for key, parking in raw["parking"].items():
            fields(parking, "id trip vehicle bay phase window active", "parking claim")
            self._ref(self.trips, parking["trip"], "parking trip")
            self._ref(self.vehicles, parking["vehicle"], "parking vehicle")
            self._ref(self.bays, parking["bay"], "parking bay")
            enum(parking["phase"], {"departure", "arrival"}, "parking phase")
            tristate(parking["active"], "parking status")
            self.parking[key] = dict(parking, iv=Interval.parse(parking["window"]))

        self.fallback = {}
        for key, fallback in raw["fallback"].items():
            fields(fallback, "id trip resident kind purpose from_bay to_bay window movement_window confirmed", "fallback witness")
            self._ref(self.trips, fallback["trip"], "fallback trip")
            self._ref(self.people, fallback["resident"], "fallback resident")
            self._ref(self.bays, fallback["from_bay"], "fallback origin")
            self._ref(self.bays, fallback["to_bay"], "fallback destination")
            enum(fallback["kind"], {"walk", "passenger"}, "fallback kind")
            tristate(fallback["confirmed"], "separate walk/seat evidence")
            enum(fallback["purpose"], {"private", "service"}, "fallback movement purpose")
            self.fallback[key] = dict(fallback, iv=Interval.parse(fallback["window"]),
                                      movement_iv=Interval.parse(fallback["movement_window"]))

    @staticmethod
    def _ref(table, key, label):
        require(synthetic_ident(key, label) in table, f"{label}: dangling reference")

    def _scoped_grant(self, t, person, vehicle, grant):
        owner = vehicle["owner"]
        if owner is None or grant["owner"] != owner:
            return False
        if any(grant[k] != t[k] for k in ("resident", "vehicle", "origin_bay", "destination_bay")):
            return False
        kind, holder = owner
        mode = grant["mode"]
        if t["purpose"] == "service":
            return kind == "service" and holder == t["service"] and mode == "service"
        if kind == "individual":
            return mode == ("owner" if holder == person["id"] else "borrow")
        if kind == "household":
            return mode == ("household" if holder == person["household"] else "borrow")
        return kind == "pool" and mode == "pool"

    def _local_reasons(self, t, grants, routines, res, parking):
        resident, vehicle = self.people[t["resident"]], self.vehicles[t["vehicle"]]
        start, finish = self.bays[t["origin_bay"]], self.bays[t["destination_bay"]]
        out = []
        state = resident["effective"]
        if state is None:
            out.append("DRIVING_ELIGIBILITY_UNKNOWN")
        elif state is False:
            out.append("MINOR_NOT_ELIGIBLE" if resident["age"] < 18 else "DRIVING_ELIGIBILITY_DENIED")
        if vehicle["owner"] is None:
            out.append("OWNERSHIP_UNKNOWN")
        if vehicle["provenance"] != "synthetic_plan":
            out.append("HISTORICAL_VEHICLE_NOT_AUTHORITY")
        if vehicle["owner"] is not None and vehicle["owner"][0] == "pool":
            if self.pools[vehicle["owner"][1]]["enabled"] is not True:
                out.append("POOL_USE_UNAVAILABLE_OR_UNKNOWN")
        if vehicle["available"] is not True:
            out.append("VEHICLE_AVAILABILITY_UNKNOWN" if vehicle["available"] is None else "VEHICLE_UNAVAILABLE")
        if t["purpose"] == "service":
            s = self.services[t["service"]]
            if (s["active"] is not True or not s["iv"].contains(t["iv"]) or
                    (s["origin_site"], s["destination_site"]) != (start["site"], finish["site"]) or
                    vehicle["owner"] != ("service", t["service"]) or
                    (s["type"] == "minibus" and vehicle["kind"] != "minibus") or
                    (s["type"] == "taxi" and vehicle["kind"] not in {"sedan", "wagon", "suv", "hatchback"})):
                out.append("SERVICE_ROUTE_OPERATOR_BODY_OR_WINDOW_UNVERIFIED")
        elif vehicle["owner"] is not None and vehicle["owner"][0] == "service":
            out.append("SERVICE_VEHICLE_NOT_PRIVATE")
        route = self.routes.get(t["route"])
        if (route is None or route["reviewed"] is not True or not route["iv"].contains(t["iv"]) or
                (route["from_bay"], route["to_bay"], route["purpose"]) != (start["id"], finish["id"], t["purpose"])):
            out.append("SYNTHETIC_ROUTE_SCOPE_UNVERIFIED")
        # Positive permission needs one entire-trip grant. A matching explicit
        # denial or an unresolved status is a veto at ANY overlapping minute.
        # A shorter record is not an effective allow, but cannot hide a veto.
        scoped = [g for g in grants if self._scoped_grant(t, resident, vehicle, g)]
        covered = [g for g in scoped if g["iv"].contains(t["iv"])]
        if len(covered) != 1:
            out.append("AUTHORIZATION_MISSING_OR_OUT_OF_SCOPE" if not covered else "AUTHORIZATION_AMBIGUOUS")
        elif covered[0]["active"] is not True:
            out.append("AUTHORIZATION_STATUS_UNKNOWN" if covered[0]["active"] is None else "AUTHORIZATION_DENIED")
        overlap = [g for g in scoped if g["iv"].overlaps(t["iv"])]
        if any(g["active"] is False for g in overlap):
            out.append("AUTHORIZATION_DENIAL_OVERLAP")
        if any(g["active"] is None for g in overlap):
            out.append("AUTHORIZATION_UNKNOWN_OVERLAP")
        reason = self._routine_reason(t["purpose"], t["iv"], routines)
        if reason:
            out.append(reason)
        valid_res = [r for r in res if r["active"] is True and r["iv"] == t["iv"] and
                     r["resident"] == t["resident"] and r["vehicle"] == t["vehicle"]]
        if len(res) != 1 or len(valid_res) != 1:
            out.append("EXACT_RESERVATION_REQUIRED")
        for phase, bay, tick in (("departure", start, t["iv"].start), ("arrival", finish, t["iv"].end)):
            if bay["clear"] is not True or vehicle["kind"] not in bay["kinds"]:
                out.append(phase.upper() + "_BAY_UNAVAILABLE_OR_UNVERIFIED")
            claims = [p for p in parking if p["phase"] == phase]
            if len(claims) != 1 or not any(p["active"] is True and p["vehicle"] == t["vehicle"] and
                                           p["bay"] == bay["id"] and p["iv"].contains_tick(tick) for p in claims):
                out.append(phase.upper() + "_PARKING_REQUIRED")
        return out

    @staticmethod
    def _routine_reason(purpose, motion, routines):
        required = "service_duty" if purpose == "service" else "private_travel"
        crossing = [w for w in routines if w["iv"].overlaps(motion)]
        if not crossing:
            return "ROUTINE_WINDOW_UNRESOLVED"
        if len(crossing) != 1 or crossing[0]["mode"] != required or not crossing[0]["iv"].contains(motion):
            return "ROUTINE_WINDOW_CONFLICT"
        if crossing[0]["confirmed"] is not True:
            return "ROUTINE_STATUS_UNKNOWN" if crossing[0]["confirmed"] is None else "ROUTINE_STATUS_DENIED"
        return None

    @classmethod
    def _fallback(cls, t, candidates, routines):
        eligible, holds = [], []
        for r in candidates:
            # A route or passenger-seat witness alone is not a time window
            # neither for the actor nor for the actual alternative movement.
            if (r["confirmed"] is not True or r["resident"] != t["resident"] or r["purpose"] != t["purpose"] or
                    (r["from_bay"], r["to_bay"]) != (t["origin_bay"], t["destination_bay"]) or
                    not r["iv"].contains(r["movement_iv"])):
                holds.append("FALLBACK_WITNESS_SCOPE_OR_TIME_UNVERIFIED")
                continue
            reason = cls._routine_reason(r["purpose"], r["movement_iv"], routines)
            if reason:
                holds.append("FALLBACK_" + reason)
                continue
            eligible.append(r)
        # Preserve the earlier deterministic preference, without forcing a
        # choice among multiple equally scoped walks or passenger fixtures.
        for kind in ("walk", "passenger"):
            found = [r for r in eligible if r["kind"] == kind]
            if len(found) == 1:
                return found[0], []
        if eligible:
            holds.append("FALLBACK_WITNESS_AMBIGUOUS")
        return None, holds

    def report(self):
        grants = group_by(self.grants.values(), lambda g: (g["vehicle"], g["resident"]))
        routines = group_by(self.routine.values(), lambda r: r["resident"])
        reserved = group_by(self.reservations.values(), lambda r: r["trip"])
        parks = group_by(self.parking.values(), lambda r: r["trip"])
        alternatives = group_by(self.fallback.values(), lambda r: r["trip"])
        reasons = {k: self._local_reasons(t, grants[(t["vehicle"], t["resident"])], routines[t["resident"]],
                                          reserved[k], parks[k]) for k, t in self.trips.items()}

        # Explicit active reservations/parking claims are exclusive, even when
        # the competing proposal was rejected for another reason.
        contenders = [r for r in self.reservations.values() if r["active"] is True]
        for type_key, msg in (("vehicle", "VEHICLE_RESERVATION_OVERLAP"), ("resident", "DRIVER_RESERVATION_OVERLAP")):
            for group in group_by(contenders, lambda x: x[type_key]).values():
                for tid in overlap_ids(group, lambda r: r["trip"]):
                    reasons[tid].append(msg)
        for group in group_by((p for p in self.parking.values() if p["active"] is True), lambda p: p["bay"]).values():
            unique = []
            # Same vehicle may leave a bay’s explicitly continuous hold after
            # arriving. A different vehicle may not claim a simultaneous slot.
            for p in sorted(group, key=lambda x: (x["iv"], x["id"])):
                for q in unique:
                    if p["vehicle"] != q["vehicle"] and p["iv"].overlaps(q["iv"]):
                        reasons[p["trip"]].append("PARKING_BOOKING_OVERLAP")
                        reasons[q["trip"]].append("PARKING_BOOKING_OVERLAP")
                unique.append(p)
        for group in group_by((p for p in self.parking.values() if p["active"] is True), lambda p: p["vehicle"]).values():
            checked = []
            for p in sorted(group, key=lambda x: (x["iv"], x["id"])):
                for q in checked:
                    if p["bay"] != q["bay"] and p["iv"].overlaps(q["iv"]):
                        reasons[p["trip"]].append("VEHICLE_PARKING_TIME_OR_LOCATION_CONFLICT")
                        reasons[q["trip"]].append("VEHICLE_PARKING_TIME_OR_LOCATION_CONFLICT")
                checked.append(p)
        # The outline never teleports a vehicle after a failed or omitted trip.
        for vid, group in group_by(self.trips.values(), lambda t: t["vehicle"]).items():
            bay = self.vehicles[vid]["initial_bay"]
            for t in sorted(group, key=lambda v: (v["iv"], v["id"])):
                if bay is None:
                    reasons[t["id"]].append("VEHICLE_INITIAL_BAY_UNKNOWN")
                elif t["origin_bay"] != bay:
                    reasons[t["id"]].append("VEHICLE_NOT_AT_CONFIRMED_ORIGIN")
                if not reasons[t["id"]]:
                    bay = t["destination_bay"]

        alternatives_chosen = {}
        movements = []
        for key, t in self.trips.items():
            if not reasons[key]:
                movements.append({"id": key, "resident": t["resident"], "iv": t["iv"]})
                continue
            choice, fallback_holds = self._fallback(t, alternatives[key], routines[t["resident"]])
            alternatives_chosen[key] = choice
            reasons[key].extend(fallback_holds)
            if choice is not None:
                movements.append({"id": key, "resident": t["resident"], "iv": choice["movement_iv"]})
        # Arbitration uses the exact supplied movement interval, not the
        # rejected drive's timestamp. No actual movement or booking is made.
        fallback_conflicts = set()
        for group in group_by(movements, lambda move: move["resident"]).values():
            for key in overlap_ids(group, lambda move: move["id"]):
                if key in alternatives_chosen:
                    fallback_conflicts.add(key)
        dispositions = {}
        for key, t in sorted(self.trips.items()):
            if key in fallback_conflicts:
                reasons[key].append("FALLBACK_RESIDENT_SCHEDULE_OVERLAP")
            choice = alternatives_chosen.get(key)
            if key in fallback_conflicts or choice is None:
                suggestion = "hold" if key in alternatives_chosen else "drive_candidate"
                fallback_id, movement, purpose = None, None, None
            else:
                suggestion, fallback_id = choice["kind"], choice["id"]
                movement = [choice["movement_iv"].start, choice["movement_iv"].end]
                purpose = choice["purpose"]
            dispositions[key] = {"resident": t["resident"], "vehicle": t["vehicle"], "suggestion": suggestion,
                                 "fallback_witness_id": fallback_id, "fallback_movement_window": movement,
                                 "fallback_purpose": purpose, "holds": sorted(set(reasons[key]))}
        return {"schema": "orom.lr117.inert-transport-plan-result/1.1",
                "callable_in_production": False, "dispatch_performed": False, "authority_granted": False,
                "reservation_created": False, "save_touched": False, "native_verified": False,
                "dispositions": dispositions}



def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--synthetic", action="store_true", required=True, help="read only inert fixture JSON from stdin")
    parser.parse_args()
    try:
        result = Candidate(strict_json(sys.stdin.buffer.read(BYTE_LIMIT + 1))).report()
    except (Refusal, ValueError, TypeError, KeyError, OSError, RecursionError) as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return 1
    sys.stdout.write(dump(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
