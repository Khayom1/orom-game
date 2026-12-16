#!/usr/bin/env python3
"""Frozen LR125 L4/L5 vehicle lookup and a separately held observation review.

A registry pair is fictional static data, not an actor grant or an observation.
No supported L4 output carries source-issued current-observation provenance.
"""
from dataclasses import dataclass, field
from hashlib import sha256
import json
from pathlib import Path
import sys
from types import ModuleType

OWNER = "9108b5c0b56a49be9161e50a3b7c43d59baf3a71"
IDENTITY = ("orom-lr125-fictional-vehicle-identity",
            "5b03c0fec6e983788cbb361c56179264a804a0b02b5e780628cf303d7208bafe")
CUSTODY = ("orom-lr125-fictional-vehicle-key-custody",
           "bccefa2f073e5ce0452d4e50d7f304b5ed3fbb781942e56bb32f5441d3b5dfbf")
ELIGIBILITY = ("orom-lr117-public-j2/author/driving_contract.py",
               "842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44")
PAIRS = (("lr125:vehicle:bogiston_01", "lr125:actor:fixture_owner_a"),
         ("lr125:vehicle:bogiston_02", "lr125:actor:fixture_owner_b"),
         ("lr125:vehicle:chashmasor_01", "lr125:actor:fixture_owner_c"))
LOOKUP = "MATCH_CANONICAL_FICTIONAL_REGISTRY_PAIR_LOOKUP_ONLY"
LOOKUP_BAD_REF = "HOLD_MALFORMED_REGISTRY_LOOKUP_REFERENCE"
LOOKUP_MISMATCH = "HOLD_REGISTRY_PAIR_NOT_EXACT"
OBS_PAIR = "HOLD_NO_EXACT_ACTOR_VEHICLE_PAIR_FOR_OBSERVATION"
OBS_CUT = "HOLD_NO_IDENTICAL_PINNED_FIXTURE_CUT"
OBS_SHAPE = "HOLD_INPUT_IS_NOT_A_COMPLETE_INERT_L4_DIAGNOSTIC"
OBS_DIAGNOSTIC = "HOLD_L4_DIAGNOSTIC_DOES_NOT_MATCH_REQUESTED_REFERENCE"
OBS_UNISSUED = "HOLD_SOURCE_ISSUED_CURRENT_OBSERVATION_UNAVAILABLE"


class Hold(ValueError):
    pass


def need(ok, why):
    if not ok:
        raise Hold(why)


def digest(raw):
    return sha256(raw).hexdigest()


def checked_bytes(path, expected):
    path = Path(path).absolute()
    need(path.is_file() and path == path.resolve(strict=True) and 0 < path.stat().st_size < 500000,
         "missing, redirected or oversized frozen input: " + path.name)
    raw = path.read_bytes()
    need(digest(raw) == expected, "frozen input hash drift: " + path.name)
    return raw


def strict(raw):
    def one_key(rows):
        data = {}
        for k, v in rows:
            need(k not in data, "duplicate frozen JSON key")
            data[k] = v
        return data
    def unacceptable(_):
        raise Hold("nonfinite frozen JSON field")
    return json.loads(raw, object_pairs_hook=one_key, parse_constant=unacceptable)


def frozen_files(shared, p, names):
    directory, manifest = p
    root = shared / directory
    spec = strict(checked_bytes(root / "freeze-manifest.json", manifest))
    selected = {}
    for name in names:
        row = spec["files"][name]
        path = root / name  # caller supplies only exact hard-coded relative names
        raw = checked_bytes(path, row["sha256"])
        need(len(raw) == row["bytes"], "frozen source byte count: " + name)
        selected[name] = (path, raw, row["sha256"])
    return spec, selected


def pure_source(name, data):
    path, raw, pinned_sha = data
    need(digest(raw) == pinned_sha, "only exact pinned pure source is loaded")
    module = ModuleType(name)
    module.__file__ = str(path)
    sys.modules[name] = module
    exec(compile(raw, str(path), "exec"), module.__dict__)
    return module


@dataclass(frozen=True, slots=True)
class RegistryOnlyPair:
    """Literal names copied from the three reconciled immutable registries."""
    vehicle_reference: str
    registered_fixture_owner_reference: str


@dataclass(frozen=True, slots=True)
class RegistryLookup:
    status: str
    static_pair: RegistryOnlyPair | None = None
    domain: str = field(default="CANONICAL_FICTIONAL_REGISTRY_LOOKUP_ONLY", init=False)
    is_current_observation: bool = field(default=False, init=False)
    actual_authority: bool = field(default=False, init=False)


@dataclass(frozen=True, slots=True)
class ObservationHold:
    """No observed subject/pointer, origin claim, or authority is emitted."""
    status: str
    domain: str = field(default="CURRENT_OBSERVATION_REVIEW", init=False)
    admitted_current_observation: bool = field(default=False, init=False)
    actual_authority: bool = field(default=False, init=False)


@dataclass(frozen=True, slots=True, eq=False)
class _FrozenVehicleSeam:
    _V: ModuleType
    _registry: object
    _pinned_fixture_cut: object

    def lookup_registry_pair(self, *, actor_reference, vehicle_reference):
        """Pure exact registry lookup. A diagnostic is not an accepted parameter."""
        if not (self._V.stable_id(actor_reference, "actor") and self._V.stable_id(vehicle_reference, "vehicle")):
            return RegistryLookup(LOOKUP_BAD_REF)
        if (vehicle_reference, actor_reference) not in PAIRS:
            return RegistryLookup(LOOKUP_MISMATCH)
        return RegistryLookup(LOOKUP, RegistryOnlyPair(vehicle_reference, actor_reference))

    def review_current_fixture_observation(self, *, actor_reference, vehicle_reference, current_cut, diagnostic):
        """Fail closed; matching data never substitutes for independent source issuance.

        The pinned instance below proves which *fixture input object* is in use,
        not that it is a current project time sample. L4's Result cannot carry
        actor/cut/source lineage and the pinned witness covers the identity map,
        not who observed it. This function never creates or replays a witness.
        """
        found = self.lookup_registry_pair(actor_reference=actor_reference, vehicle_reference=vehicle_reference)
        if found.static_pair is None:
            return ObservationHold(OBS_PAIR)
        if current_cut is not self._pinned_fixture_cut or not self._V.exact_cut(current_cut, self._registry):
            return ObservationHold(OBS_CUT)
        v = self._V
        if not v.complete(diagnostic, v.Result) or not all(
                getattr(diagnostic, flag) is False for flag in v.Result.__slots__
                if flag.startswith("may_") or flag == "actual_authority"):
            return ObservationHold(OBS_SHAPE)
        if not (type(diagnostic.state) is str and diagnostic.state == "reference_match_after_predeclared_inspection" and
                type(diagnostic.stable_vehicle_reference) is str and diagnostic.stable_vehicle_reference == vehicle_reference and
                type(diagnostic.relation_reference) is str and diagnostic.relation_reference == "registered_owner_reference_only"):
            return ObservationHold(OBS_DIAGNOSTIC)
        return ObservationHold(OBS_UNISSUED)


@dataclass(frozen=True, slots=True, eq=False)
class _ReplayInputs:
    V: ModuleType
    K: ModuleType
    registry: object
    contract_raw: bytes
    inspection_raw: bytes
    cut: object
    inspection: object
    seam: _FrozenVehicleSeam
    pins: tuple[str, ...]


def _open_frozen_replay_inputs(shared):
    shared = Path(shared).absolute()
    a, af = frozen_files(shared, IDENTITY, ("vehicle_identity.py", "identity-lane-contract.json", "fictional_catalog.json",
                                           "inspection_fixture.json"))
    k, kf = frozen_files(shared, CUSTODY, ("key_custody.py",))
    need(a["owner_LR125"] == k["owner_commit"] == OWNER, "exact LR125 owner scope")
    V = pure_source("_lr125_v11_pinned_vehicle_identity", af["vehicle_identity.py"])
    K = pure_source("_lr125_v11_pinned_key_custody", kf["key_custody.py"])
    ep, eh = ELIGIBILITY
    registry = V.parse_catalog(af["fictional_catalog.json"][1], V.bind_lr117(checked_bytes(shared / ep, eh)))
    contract = strict(af["identity-lane-contract.json"][1])
    need(contract["externally_crossable_identity_field"] == "stable_vehicle_reference" and
         contract["only_detached_non_authoritative"] is True and
         contract["permit_custody_or_key_or_enter_or_start"] is False and
         contract["no_plate_appearance_eligibility_or_place_lookup_for_lane5"] is True, "inert explicit registry contract")
    identity_rows = tuple((car.identity, car.owner) for car in registry.vehicles.values())
    custody_rows = tuple(sorted((r.vehicle_id, r.owner_id) for r in K.FIXTURE_POLICY.registrations))
    need(identity_rows == custody_rows == PAIRS == tuple(sorted(contract["stable_seed_refs"].items())),
         "exact literal alignment across independent registries and written contract")
    raw = af["inspection_fixture.json"][1]
    m = strict(raw)
    cut = V.Cut(registry, m["scenario"], m["epoch"], m["frame"], m["minute"], digest(raw))
    inspection = V.bind_predeclared_inspection(registry, cut, raw)
    seam = _FrozenVehicleSeam(V, registry, cut)
    pins = (IDENTITY[1], af["vehicle_identity.py"][2], af["fictional_catalog.json"][2],
            af["identity-lane-contract.json"][2], af["inspection_fixture.json"][2],
            CUSTODY[1], kf["key_custody.py"][2], ELIGIBILITY[1])
    return _ReplayInputs(V, K, registry, af["identity-lane-contract.json"][1], raw, cut, inspection, seam, pins)


def open_frozen_vehicle_seam(shared):
    """Supported entry point: only an exact pinned pair lookup and review holds."""
    return _open_frozen_replay_inputs(shared).seam
