#!/usr/bin/env python3
"""Both-mode isolated exact replay of the LR125 v1.1 static/observation boundary."""
import argparse
from collections import Counter
from dataclasses import asdict, fields, replace
import copy
from hashlib import sha256
from itertools import permutations
import json
from pathlib import Path
import sys
from types import ModuleType

HERE = Path(__file__).resolve().parent
OLD_DIR = "orom-lr125-six-producer-compatibility"
OLD = {"freeze-manifest.json": "da9dc4582e2a3f3923f52e8dfaa675e2414ebc75cf59c48e87a1125d03e6f359",
       "check_compatibility.py": "03b3c0b287f14f980a72722242369261099988dc9f838103de6961070a6def45",
       "join-replay.json": "c3bd8834a9e3b01312ab81d134eeecab89ae286aadb22404ef58ccd3496caeb8",
       "join-results.tsv": "34a1419ad44227f3e04f804b893a9be497500da272c84c0bc968af6a65feba8e"}
ROAD_DIR = OLD_DIR + "-peer"
ROAD_MANIFEST = "67254b10b45c28bfb049a941459654a0bc52dfbd2818746e808c8c7b308a7a3b"
ROAD_REPLAY = "33942580349a7ccccd7a14ccbb62b09c9a82a404d5989e1208a8be94345ff102"
FOCUS = ("static_lookup", "source_or_copy", "road_regression_3", "road_regression_6", "current_identity", "no_effects")
FLAG_NAMES = ("key", "actor_authorization", "custody", "lock", "enter", "start", "movement", "save", "runtime", "integration",
              "native", "device", "stock", "CI", "APK", "public_branch", "LR126", "LR127_J3")
NO_EFFECTS = {flag: False for flag in FLAG_NAMES}


def digest(raw):
    return sha256(raw).hexdigest()


def canonical(obj):
    return json.dumps(obj, ensure_ascii=True, sort_keys=True, allow_nan=False, separators=(",", ":")).encode("ascii")


def load_adapter():
    # This exact sibling is independently covered by the outer freeze manifest/checksums.
    p = HERE / "vehicle_reference_seam.py"
    if p.is_symlink() or not p.is_file() or not 0 < p.stat().st_size < 50000:
        raise ValueError("invalid direct sibling adapter")
    m = ModuleType("lr125_v11_vehicle_reference_seam")
    m.__file__ = str(p)
    sys.modules[m.__name__] = m
    exec(compile(p.read_bytes(), str(p), "exec"), m.__dict__)
    return m


class Trace:
    def __init__(self, S):
        self.S, self.rows, self.seen, self.count = S, [], set(), Counter()

    def check(self, channel, case, seen, wanted):
        self.S.need(channel in FOCUS and (channel, case) not in self.seen, "unique case " + case)
        self.S.need(seen == wanted, case + ": " + repr(seen) + " != " + repr(wanted))
        self.seen.add((channel, case))
        self.count[channel] += 1
        self.rows.append({"scope": channel, "case": case, "expected": wanted, "observed": seen, "effects": False})

    def hold(self, channel, case, result, reason):
        self.check(channel, case, asdict(result) if type(result) is self.S.ObservationHold else None,
                   {"status": reason, "domain": "CURRENT_OBSERVATION_REVIEW",
                    "admitted_current_observation": False, "actual_authority": False})


def old_evidence(S, shared):
    folder = shared / OLD_DIR
    originals = {name: S.checked_bytes(folder / name, h) for name, h in OLD.items()}
    mf = S.strict(originals["freeze-manifest.json"])
    for name in list(OLD)[1:]:
        S.need(mf["files"][name] == {"sha256": OLD[name], "bytes": len(originals[name])}, "exact v1 path and receipt bytes")
    replay = S.strict(originals["join-replay.json"])
    S.need(len(replay["rows"]) == replay["assertion_count"] == mf["assertions"] == 476 and
           all(flag is False for flag in replay["all_effects"].values()), "retain historical v1 literal matrix")
    pm = S.checked_bytes(shared / ROAD_DIR / "peer-manifest.json", ROAD_MANIFEST)
    pr = S.strict(S.checked_bytes(shared / ROAD_DIR / "peer-replay.json", ROAD_REPLAY))
    road = pr["details"]["vehicle"]
    S.need(S.strict(pm)["exact_author_manifest"] == OLD["freeze-manifest.json"] and pr["author_manifest"] == OLD["freeze-manifest.json"] and
           pr["assertions"] == 1114 and pr["check_counts"]["residual_exact_typed_report_without_any_observation_cites_static_ref"] == 3 and
           pr["check_counts"]["residual_owner_pointer_posthoc_rekeyed_to_other_valid_static_pair_but_no_custody"] == 6 and
           road["source_result_bound_to_inspection_cut"] is False and
           road["pointer_or_recreated_diagnostic_can_project_custody"] is False and pr["all_real_effects"] is False,
           "exact Road scope and false effects")
    path = folder / "check_compatibility.py"
    legacy = S.pure_source("_lr125_v1_historical_citation_comparison",
                           (path, originals[path.name], OLD[path.name]))
    hist = {"files": OLD, "road_manifest": ROAD_MANIFEST, "road_receipt": ROAD_REPLAY, "road_named_assertions": pr["assertions"],
            "literal_prior_assertions_only": replay["assertion_count"], "literal_prior_join_counts": replay["by_seam"],
            "historical_checks_replayed_as_new": 0, "other_five_lane_contracts_reinterpreted": False}
    return legacy, hist


def fixtures(S, b):
    V, reg, cut = b.V, b.registry, b.cut
    here = "lr125:place:yard_00"
    objects = S.strict(b.inspection_raw)["objects"]
    rows = tuple(V.Sighting(cut, it["object"], here, reg.vehicles[it["vehicle"]].model,
                            reg.vehicles[it["vehicle"]].paint, reg.vehicles[it["vehicle"]].marker_refs,
                            "readable", reg.vehicles[it["vehicle"]].plate) for it in objects)
    memories = {v.identity: V.Memory(reg.digest, v.owner, v.identity, v.plate, v.model, v.paint, here, v.marker_refs,
                                    cut.epoch, cut.frame - 1, cut.minute - 1) for v in reg.vehicles.values()}
    return rows, memories


def run(S, shared):
    J, hist = old_evidence(S, shared)
    b = S._open_frozen_replay_inputs(shared)
    V, K, reg, inspection, cut, seam = b.V, b.K, b.registry, b.inspection, b.cut, b.seam
    foreign = S._open_frozen_replay_inputs(shared)
    c, q = S.strict(b.contract_raw), Trace(S)
    looks, memories = fixtures(S, b)
    def rec(car, *, owner=None, memory=None, proof=inspection, alpha=looks, last=None, active_cut=cut):
        m = memories[car] if memory is None else memory
        actor = reg.vehicles[car].owner if owner is None else owner
        z = V.recognize(reg, active_cut, actor, m, V.Capture(active_cut, "initial", alpha),
                        V.Capture(active_cut, "terminal", tuple(reversed(alpha)) if last is None else last), proof)
        S.need(type(z) is V.Result and all(v is False for k, v in asdict(z).items() if k.startswith("may_") or k == "actual_authority"),
               "exact recognizer diagnostics never have effects")
        return z
    def lookup(a, v):
        return seam.lookup_registry_pair(actor_reference=a, vehicle_reference=v)
    def observe(a, v, z, t=cut):
        return seam.review_current_fixture_observation(actor_reference=a, vehicle_reference=v, current_cut=t, diagnostic=z)
    def legacy(a, v, z):
        return J.cite_vehicle_reference(K, V, c, reg, z, a, v)
    def status(ch, case, value, expected):
        q.check(ch, case, value.status, expected)
    def inert(ch, case, a, v, z, why, t=cut):
        q.hold(ch, case, observe(a, v, z, t), why)
    def shape_control(ch, case, got):
        q.check(ch, case, type(got) is S.RegistryLookup and got.static_pair is None and
                not got.is_current_observation and not got.actual_authority, True)

    q.check("source_or_copy", "source_result_schema_has_no_actor_cut_or_source_issuance",
            sorted(f.name for f in fields(V.Result) if not f.name.startswith("may_")),
            ["actual_authority", "eligibility_reference", "relation_reference", "stable_vehicle_reference", "state"])
    q.check("current_identity", "same_frozen_fixture_bytes_do_not_share_object_lineage",
            [foreign.inspection_raw == b.inspection_raw, foreign.cut is cut, foreign.registry is reg], [True, False, False])
    q.check("current_identity", "pinned_identity_map_does_not_include_sighting_or_actor_time_observer_witness",
            sorted(S.strict(b.inspection_raw)), ["epoch", "frame", "minute", "objects", "registry", "scenario", "schema"])
    p = K.FIXTURE_POLICY
    initial = K.initial(p)
    safe_ck = K.checkpoint(p, initial)
    safe = K.readback(p, safe_ck.content, safe_ck.expectation)
    q.check("no_effects", "independent_detached_checkpoint_positive_does_not_install",
            [safe.status, safe.installation_authorized, safe.candidate == initial], ["read_only", False, True])
    keys = {r.vehicle_id: r.key_id for r in p.registrations}
    cars = dict(S.PAIRS)
    accepted, forged, oldptr = {}, {}, {}
    for car, owner in S.PAIRS:
        candidate = reg.vehicles[car]
        label = car.rsplit(":", 1)[1]
        good = rec(car)
        end = rec(car, proof=None)
        copied = copy.copy(good)
        typed_forgery = V.Result("reference_match_after_predeclared_inspection", car, "registered_owner_reference_only", True)
        stale_mem = replace(memories[car], observed_minute=cut.minute - 121)
        stable = lookup(owner, car)
        q.check("static_lookup", label + "_positive_exact_pair_only", asdict(stable), {
            "status": S.LOOKUP, "domain": "CANONICAL_FICTIONAL_REGISTRY_LOOKUP_ONLY", "is_current_observation": False,
            "actual_authority": False, "static_pair": {"vehicle_reference": car, "registered_fixture_owner_reference": owner}})
        s, old_pointer = legacy(owner, car, good)
        q.check("static_lookup", label + "_historical_literals_not_claims",
                [s, list(sorted(old_pointer)), old_pointer["custody_or_ignition_admitted"]],
                ["MATCH_OPAQUE_REGISTRY_REFERENCE_ONLY",
                 ["custody_or_ignition_admitted", "registered_fixture_owner_reference", "stable_vehicle_reference"], False])
        q.check("static_lookup", label + "_does_not_accept_diagnostic_parameter",
                rejects(lambda: seam.lookup_registry_pair(actor_reference=owner, vehicle_reference=car, diagnostic=good), TypeError), True)
        q.check("source_or_copy", label + "_honest_fixture_replay_diagnostic", good.state, "reference_match_after_predeclared_inspection")
        q.check("source_or_copy", label + "_structurally_equal_source_result_is_a_distinct_object", [copied == good, copied is good], [True, False])
        inert("source_or_copy", label + "_even_direct_exact_producer_call_has_no_origin", owner, car, good, S.OBS_UNISSUED)
        inert("source_or_copy", label + "_equal_copy_is_not_an_observation", owner, car, copied, S.OBS_UNISSUED)
        inert("source_or_copy", label + "_identity_map_is_not_observation", owner, car, inspection, S.OBS_SHAPE)
        inert("source_or_copy", label + "_lookup_result_is_not_observation", owner, car, stable, S.OBS_SHAPE)
        inert("source_or_copy", label + "_lookup_payload_is_not_observation", owner, car, stable.static_pair, S.OBS_SHAPE)
        inert("source_or_copy", label + "_legacy_dict_is_not_observation", owner, car, old_pointer, S.OBS_SHAPE)
        inert("source_or_copy", label + "_no_inspection_has_no_matching_diagnostic", owner, car, end, S.OBS_DIAGNOSTIC)
        inert("source_or_copy", label + "_stale_memory_has_no_matching_diagnostic", owner, car,
              rec(car, memory=stale_mem), S.OBS_DIAGNOSTIC)
        i = next(j for j, sight in enumerate(looks) if inspection.mounted_identity[sight.object_ref] == car)
        dirty = looks[:i] + (replace(looks[i], plate_state="dirty", seen_plate=None),) + looks[i + 1:]
        inert("source_or_copy", label + "_dirty_mismatched_bookends_cannot_imply_observation", owner, car,
              rec(car, last=dirty), S.OBS_DIAGNOSTIC)
        inert("source_or_copy", label + "_same_capture_token_cannot_replace_bookend", owner, car,
              rec(car, last=tuple(replace(sight, cut=replace(cut)) for sight in looks)), S.OBS_DIAGNOSTIC)
        report_with_caller_provenance = {"diagnostic": asdict(good), "actor": owner, "vehicle": car,
                                        "fixture_cut": b.pins[4], "source": b.pins[1]}
        inert("source_or_copy", label + "_self_labelled_exact_source_hash_is_not_issuance", owner, car,
              report_with_caller_provenance, S.OBS_SHAPE)
        for cname, other_cut in (("absent_cut", None), ("equal_value_other_object", replace(cut)),
                                 ("separately_loaded_exact_cut", foreign.cut), ("different_frame", replace(cut, frame=cut.frame + 1)),
                                 ("different_epoch", replace(cut, epoch=cut.epoch + 1)),
                                 ("fixture_digest_string", b.pins[4]), ("custody_cut", initial)):
            inert("current_identity", label + "_" + cname, owner, car, good, S.OBS_CUT, other_cut)
        bad_actor = "lr125:actor:fixture_visitor"
        bad_owner = next(a for v, a in S.PAIRS if v != car)
        for aname, actor in (("visitor", bad_actor), ("different_registered_owner", bad_owner),
                             ("paper_only", "p023"), ("mock_owner", "sim125_owner_a"), ("list_actor", [])):
            shape_control("static_lookup", label + "_" + aname + "_no_static_pair", lookup(actor, car))
            inert("current_identity", label + "_" + aname + "_no_observer_binding", actor, car, good, S.OBS_PAIR)
        if candidate.driver_claim is not None:
            driver = candidate.driver_claim
            driver_note = rec(car, owner=driver, memory=replace(memories[car], actor=driver))
            q.check("source_or_copy", label + "_independent_optional_driver_literal",
                    driver_note.relation_reference, "optional_driver_claim_reference_only")
            inert("current_identity", label + "_driver_is_not_cross_lane_owner", driver, car, driver_note, S.OBS_PAIR)
            inert("current_identity", label + "_driver_diagnostic_not_owner_observation", owner, car, driver_note, S.OBS_DIAGNOSTIC)
        for alias_name, alias in (("plate", candidate.plate), ("paint", candidate.paint), ("model", candidate.model),
                                  ("mock_L6_ID", "sim125_car_a"), ("unknown_fictional_ID", "lr125:vehicle:unregistered"),
                                  ("case_changed", car.upper()), ("unhashable", [car]), ("string_subclass", str_alias(car)),
                                  ("bool_ID", False), ("dict_ID", {"vehicle": car})):
            shape_control("static_lookup", label + "_" + alias_name + "_not_a_crosswalk", lookup(owner, alias))
            inert("current_identity", label + "_" + alias_name + "_fails_subject", owner, alias, good, S.OBS_PAIR)
        previous, restored_pointer = legacy(owner, car, typed_forgery)
        oldptr[car] = restored_pointer
        q.check("road_regression_3", label + "_prior_adapter_reproduces_unproved_static_citation",
                [previous, restored_pointer == old_pointer, typed_forgery is not good],
                ["MATCH_OPAQUE_REGISTRY_REFERENCE_ONLY", True, True])
        inert("road_regression_3", label + "_without_inspection_exact_shape_cannot_be_promoted", owner, car,
              typed_forgery, S.OBS_UNISSUED)
        inert("road_regression_3", label + "_constructed_shape_and_no_pinned_cut", owner, car,
              typed_forgery, S.OBS_CUT, None)
        accepted[car] = good
        forged[car] = typed_forgery

    for source, target in permutations(cars, 2):
        name = source.rsplit(":", 1)[1] + "__" + target.rsplit(":", 1)[1]
        actor = cars[target]
        transplanted = replace(forged[source], stable_vehicle_reference=target)
        was, historical = legacy(actor, target, transplanted)
        q.check("road_regression_6", name + "_prior_adapter_reproduces_rekeyed_static_copy",
                [was, historical["stable_vehicle_reference"], historical["custody_or_ignition_admitted"]],
                ["MATCH_OPAQUE_REGISTRY_REFERENCE_ONLY", target, False])
        inert("road_regression_6", name + "_copied_and_relabelled_diagnostic_is_never_an_observation",
              actor, target, transplanted, S.OBS_UNISSUED)
        inert("road_regression_6", name + "_copied_legacy_pointer_is_never_an_observation",
              actor, target, historical, S.OBS_SHAPE)
        inert("road_regression_6", name + "_actual_unmodified_other_subject_diagnostic",
              actor, target, accepted[source], S.OBS_DIAGNOSTIC)
        inert("road_regression_6", name + "_relabelled_claim_wrong_actor",
              cars[source], target, transplanted, S.OBS_PAIR)
        q.check("road_regression_6", name + "_direct_registry_lookup_still_returns_only_predeclared_pair",
                asdict(lookup(actor, target).static_pair), {"vehicle_reference": target, "registered_fixture_owner_reference": actor})
        for label, obj in (("retargeted_diagnostic", transplanted), ("retargeted_legacy_payload", historical)):
            z = K.project(p, initial, (obj,))
            q.check("no_effects", name + "_" + label + "_not_custody_intent",
                    [z.reason, z.state is initial, z.cues == (), z.detached_only], ["invalid_typed_intent_batch", True, True, True])

    x, y = tuple(cars)[:2]
    q.check("source_or_copy", "same_color_model_different_stable_ids",
            [reg.vehicles[x].model == reg.vehicles[y].model, reg.vehicles[x].paint == reg.vehicles[y].paint, x != y], [True, True, True])
    swapped = (replace(looks[0], seen_plate=looks[1].seen_plate), replace(looks[1], seen_plate=looks[0].seen_plate), *looks[2:])
    swapped_diag = rec(x, alpha=swapped)
    q.check("source_or_copy", "same_style_swapped_plate_diagnostic_holds",
            swapped_diag.state, "hold_swapped_or_detached_plate")
    inert("source_or_copy", "same_style_swapped_plate_cannot_be_observed", cars[x], x, swapped_diag, S.OBS_DIAGNOSTIC)
    status("static_lookup", "same_style_swap_never_rewrites_literal_registry", lookup(cars[x], x), S.LOOKUP)

    for vehicle, actor in S.PAIRS:
        name = vehicle.rsplit(":", 1)[1]
        l = lookup(actor, vehicle)
        h = observe(actor, vehicle, accepted[vehicle])
        for label, obj in (("static_lookup", l), ("static_pair", l.static_pair), ("observation_hold", h),
                           ("legacy_dict", oldptr[vehicle]), ("source_diagnostic", accepted[vehicle]), ("forged_report", forged[vehicle])):
            z = K.project(p, initial, (obj,))
            q.check("no_effects", name + "_" + label + "_cannot_project_key_or_actor_ownership",
                    [z.reason, z.state is initial, z.cues == (), z.detached_only], ["invalid_typed_intent_batch", True, True, True])
            raw = canonical(obj if type(obj) is dict else asdict(obj))
            matched = replace(safe_ck.expectation, expected_content_sha256=digest(raw))
            r = K.readback(p, raw, matched)
            q.check("no_effects", name + "_" + label + "_known_digest_not_save",
                    [r.reason, r.candidate is None, r.installation_authorized],
                    ["invalid_snapshot_structure_or_provenance", True, False])
        kpart = K.Intent(initial, initial.world_id, initial.epoch, initial.revision, actor, vehicle, keys[vehicle], "take_out")
        auth = K.project(p, initial, (kpart,))
        q.check("no_effects", name + "_own_typed_toy_intent_positive_only_local",
                [auth.status, auth.detached_only, all(z.presentation_only for z in K.display_cues(p, auth))],
                ["candidate", True, True])
        rejects_by_custody = (("another_actor", replace(kpart, actor_id=next(a for v, a in S.PAIRS if v != vehicle)),
                               "actor_not_registered_owner_and_custodian"),
                              ("different_key", replace(kpart, key_id=next(k for v, k in keys.items() if v != vehicle)),
                               "wrong_or_unregistered_key_for_vehicle"),
                              ("visual_cut", replace(kpart, expected_state=cut), "stale_or_foreign_current_cut"),
                              ("lookup_pair_as_cut", replace(kpart, expected_state=l.static_pair), "stale_or_foreign_current_cut"))
        for label, bad, reason in rejects_by_custody:
            z = K.project(p, initial, (bad,))
            q.check("no_effects", name + "_" + label + "_held_despite_static_pair",
                    [z.reason, z.state is initial, z.cues == (), z.detached_only], [reason, True, True, True])
        z = K.project(p, initial, (kpart, kpart))
        q.check("no_effects", name + "_duplicate_custody_intent_not_chosen",
                [z.reason, z.state is initial, z.cues == ()], ["competing_or_duplicate_intents", True, True])

    return {"schema": "orom.lr125.six-producer-compatibility-vehicle-seam-successor/1.1",
            "scope": "LOOKUP_ONLY_AND_SOURCE_ISSUANCE_HOLD__NOT_CURRENT_OBSERVATION_CUSTODY_OR_RUNTIME",
            "owner_LR125": S.OWNER, "prior_evidence_retained": hist,
            "pinned_exact_input_sha256": dict(zip(("L4_manifest", "L4_source", "L4_catalog", "L4_written_contract",
                                                   "L4_fixture_identity_map", "L5_manifest", "L5_source", "LR117_eligibility"), b.pins)),
            "literal_static_pairs": [{"vehicle": v, "fictional_registered_owner": a} for v, a in S.PAIRS],
            "source_issued_current_observations": 0, "current_native_or_L4_L5_shared_cut_established": False,
            "road_forged_shapes_denied_current_observation": len(forged), "road_relabelled_copies_denied_current_observation": len(cars)*(len(cars)-1),
            "direct_exact_L4_diagnostic_still_not_source_issued_observation": len(accepted),
            "new_assertion_count": len(q.rows), "by_scope": dict(q.count), "effects": NO_EFFECTS, "rows": q.rows}


def rejects(fn, expected):
    try:
        fn()
    except expected:
        return True
    return False


class str_alias(str):
    pass


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--shared", type=Path, required=True)
    ap.add_argument("--table", action="store_true")
    args = ap.parse_args()
    if not (sys.flags.isolated and sys.dont_write_bytecode):
        raise ValueError("use python3 -IB or -IOB")
    result = run(load_adapter(), args.shared.absolute())
    if args.table:
        names = ("scope", "case", "expected", "observed", "effects")
        print("\t".join(names))
        for r in result["rows"]:
            print("\t".join(r[k] if type(r[k]) is str else canonical(r[k]).decode("ascii") for k in names))
    else:
        print(json.dumps(result, sort_keys=True, indent=2, allow_nan=False))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, TypeError, AttributeError, IndexError, KeyError, OSError) as e:
        print("HOLD:", e, file=sys.stderr)
        raise SystemExit(2)
