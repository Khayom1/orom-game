#!/usr/bin/env python3
"""Independent offline replay of one pinned toy capsule, no actual J3 or host use."""
from collections import Counter
from dataclasses import asdict, fields, replace
from hashlib import sha256
from itertools import product
import json
from pathlib import Path
import sys
from types import ModuleType, SimpleNamespace

HERE = Path(__file__).resolve().parent
S = HERE.parent
CAP = "orom-lr127-j2-acceptance-capsule"
SRC = "orom-lr127-j2-consumer-boundary"
PEER = "orom-lr127-j2-consumer-boundary-school-peer"
PINS = {
    CAP: ("13a0ef6f58a878c0bea2c4c9133decbbcb3c44c74aed4817de676976ae33493f",
          "9ec6ebbeab52fa160d1b6f8acc8a252ff2e7db8afa1c589e3767fc50f87cd7af",
          "source-replay.json", "cb028d86c58e012f9e6f18f8af081f55cb9ac54aa001675c052289c7ba87c638"),
    SRC: ("4a227052221602c2deeb491af08ddf4dd629abd72166a3933727fcca730ef398",
          "07d5ec4a5d1fe962847f26940ca4d41c48cbc834fe4e23c6be86bbc188c5abb0",
          "source-replay.json", "fd183537a77a37908ec092886d42198edc1d3a30645d5f020d562d543439f596"),
    PEER: ("78c7aa6112011331ad27cb6fed4aef9c295361a95d69869aa430df858bd4006d",
           "9f1a3ffe20e3807c70425dce8550ff814d7b8e1c28f2f21c3b414e041d21a1c2",
           "independent-result.json", "81d4f26cc1156f710f728f44caad1d0319037506b1927232accb1d9dca2a0ff5"),
}
CODE_SHA = "e6e759bc5b2f45a83a97500a35bc7c79658919cf5182f40aa81e1cabf1da17bf"
INPUTS = (
    "freeze-manifest.json", "source-replay.json", "consumer_negotiation.py", "pins.fixture.json",
    "producer_artifact.fixture.json", "manifest.fixture.json", "compatibility.fixture.json",
    "independent_j2_witness.fixture.json", "immutable_baseline.fixture.json",
)
DEPS = (
    ("orom-lr117-public-j2/author/driving_contract.py", "842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44"),
    ("orom-lr125-fictional-vehicle-identity/vehicle_identity.py", "f1bd6b1f6d1a54cf1139a37d2aa6ae955a8408953ed9f0240e5396f179c35a99"),
    ("orom-lr125-fictional-vehicle-identity/fictional_catalog.json", "98632bfae9d98a17652be022840f46fae5aead1c91402185c1237ad495b0e546"),
    ("orom-lr125-fictional-vehicle-key-custody/key_custody.py", "bc0c97affb270dde44e9a782ac3ed693c34c341991a016d4ee992abdb0f8e483"),
    ("orom-lr126-fictional-hire-transit/hire_transit.py", "eb57daef37e61fbc4fc59cb5e3576daaa67df20d69a750cb959530b1d5205bdf"),
    ("orom-lr126-fictional-hire-transit/fictional_service_fixture.json", "76860d9f2a55e243e2163b3c002e452a585fc2a5baf3d8621682eb65f302ae80"),
)
FLAGS = frozenset(("is_actual_or_current_observation", "live_manifest_admission",
    "may_access_unlock_start_or_drive", "may_change_owner_key_or_custody", "may_use_hardware_or_seat",
    "may_dispatch_or_assign_service", "may_run_vehicle_or_persist", "may_publish_or_charge"))
PREREQ = (
    "separate_owner_approval_and_reviewed_actual_J3_schema_version",
    "exact_immutable_J3_repository_commit_tree_blob_and_artifact_binding",
    "verified_J3_producer_binding_and_per_instance_lifecycle",
    "independently_reviewed_one_to_one_migration_and_explicit_J2_mapping",
    "independently_verified_J2_same_cut_witness_and_versioned_owner_key_history",
    "separate_J3_and_J2_integration_and_host_permission",
)
ROW_NAMES = ("stable_fixture_vehicle", "fixture_kind", "owner_key_fixture_state",
             "eligibility_fixture_state", "service_schedule_fixture_state")
EXPECTED = (
    ("lr125:vehicle:bogiston_01", "personal", "independent_personal_owner_key_fixture_match", "unknown", "unknown"),
    ("lr125:vehicle:bogiston_02", "personal", "independent_personal_owner_key_fixture_match", "fictional_explicit_negative", "unknown"),
    ("lr125:vehicle:chashmasor_01", "personal", "unknown", "unknown", "unknown"),
    ("lr125:vehicle:hire_minibus_01", "dedicated_hire", "unknown", "unknown", "unknown"),
    ("lr125:vehicle:hire_taxi_01", "dedicated_hire", "unknown", "unknown", "independent_dedicated_hire_schedule_fixture_match"),
)
READY = "offline_fixture_reference_only"
OPT = "hold_explicit_offline_fixture_opt_in_required"
REAL = "hold_actual_J3_no_reviewed_acceptance"
PUBLIC = "hold_public_intake_not_supported"
D_BAD = "hold_producer_or_mapping_outside_predeclared_fixture"
P_BAD = "hold_author_freeze_or_pin_document_not_exact"
R_BAD = "hold_independent_review_not_exact"
GROUPS = Counter()
CHECKS = Counter()


def ok(condition, label):
    if not condition:
        raise RuntimeError(label)
    CHECKS[label.split(":", 1)[0]] += 1


def digest(raw):
    return sha256(raw).hexdigest()


def read(path, want):
    ok(path.resolve() == path and path.is_file() and 0 < path.stat().st_size < 100_000,
       "static exact inputs: only bounded regular unaliased fixture files")
    raw = path.read_bytes()
    ok(digest(raw) == want, "static exact inputs: " + path.name)
    return raw


def closure(dir_name):
    base = S / dir_name
    s, manifest, receipt_name, receipt = PINS[dir_name]
    collected = {}
    for line in read(base / "SHA256SUMS", s).decode("ascii").splitlines():
        sha, name = line.split("  ")
        ok(Path(name).name == name and not name.startswith(".") and name not in collected,
           "static exact inputs: unique direct member")
        collected[name] = read(base / name, sha)
    ok(digest(collected["freeze-manifest.json"]) == manifest and digest(collected[receipt_name]) == receipt,
       "static exact inputs: parent-pinned manifest and receipt")
    entries = json.loads(collected["freeze-manifest.json"])["files"]
    ok(set(collected) == set(entries) | {"freeze-manifest.json"} and all(
        entries[n] == {"bytes": len(collected[n]), "sha256": digest(collected[n])} for n in entries
    ), "static exact inputs: complete documented preimages")
    return collected


def encode(data):
    return (json.dumps(data, ensure_ascii=True, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode()


def load(code, name):
    module = ModuleType(name)
    sys.modules[name] = module
    try:
        exec(compile(code, "<peer-loaded exact frozen Python>", "exec"), module.__dict__)
    finally:
        del sys.modules[name]
    return module


class Touch:
    def __getattribute__(self, name):
        raise RuntimeError("untrusted proof/pack/envelope examined: " + name)

    def __eq__(self, other):
        raise RuntimeError("untrusted proof/pack/envelope compared")

    def __bool__(self):
        raise RuntimeError("untrusted proof/pack/envelope coerced")


class Alias(str):
    def __eq__(self, other):
        raise RuntimeError("wrong string type compared")


def coupled(pack, *, toy_mutation="opaque", producer_schema=None, map_schema=None, witness_schema=None):
    man, cross, witness = (json.loads(getattr(pack, n))
                           for n in ("producer_manifest", "compatibility", "witness"))
    artifact = pack.producer_artifact
    if toy_mutation == "opaque":
        obj = json.loads(artifact)
        obj["description"] += " | independent peer alternate opaque fixture"
        artifact = encode(obj)
    elif toy_mutation == "old_witness_no_owner":
        witness["owners"] = [o for o in witness["owners"] if not o["vehicle"].endswith("bogiston_01")]
    if producer_schema:
        man["schema"] = producer_schema
    if map_schema:
        cross["schema"] = map_schema
    if witness_schema:
        witness["schema"] = witness_schema
    man["artifact_sha"] = digest(artifact)
    raw_man = encode(man)
    cross["producer_manifest_sha"] = digest(raw_man)
    raw_cross = encode(cross)
    witness["producer_manifest_sha"] = digest(raw_man)
    witness["compatibility_sha"] = digest(raw_cross)
    raw_witness = encode(witness)
    values = dict(artifact_sha=digest(artifact), manifest_sha=digest(raw_man),
                  mapping_sha=digest(raw_cross), witness_sha=digest(raw_witness))
    exact_original = json.loads(pack.producer_manifest)
    ok(all(man[f] == exact_original[f] for f in ("scope", "source", "epoch", "revision", "instances")),
       "alternate same-world cut: same scope/source/counters/identities retained")
    ok(man["artifact_sha"] == values["artifact_sha"] and cross["producer_manifest_sha"] == values["manifest_sha"]
       and witness["producer_manifest_sha"] == values["manifest_sha"]
       and witness["compatibility_sha"] == values["mapping_sha"],
       "alternate same-world cut: all self-digests coherent")
    return replace(pack, producer_artifact=artifact, producer_manifest=raw_man,
                   compatibility=raw_cross, witness=raw_witness), values


def main():
    ok(sys.flags.isolated and sys.dont_write_bytecode, "isolated execution: -IB or -IOB")
    cap, src, peer = tuple(closure(n) for n in (CAP, SRC, PEER))
    dep = tuple(read(S / p, sha) for p, sha in DEPS)
    ok(digest(cap["acceptance_capsule.py"]) == CODE_SHA, "static exact inputs: capsule source")
    m = load(cap["acceptance_capsule.py"], "_lr127_capsule_external_peer")
    pack = m.FixturePack(*(src[f] for f in INPUTS), *dep)
    proof = m.ReviewerProof(peer["freeze-manifest.json"], peer["independent-result.json"])
    q = m.Request("offline_fixture", "lr127:j2:offline-reviewed-fixture-v1", True)
    handed = json.loads(cap["handoff.NON_RUNNABLE.json"])
    ok(tuple(handed["future_prerequisites"]) == PREREQ and all(
        handed[k] is False for k in ("accepted_actual_J3_manifest_or_schema",
            "producer_pin_origin_or_currentness_authenticated", "publication_transport_permissions_native_or_payment_authority")
    ), "actual metadata held: exact non-runnable prerequisites")
    banned = {r["instance"] for r in json.loads(pack.baseline)["instances"]}
    witness = json.loads(pack.witness)
    banned.update(r["actor"] for group in ("owners", "eligibility") for r in witness[group])
    banned.update(r["key"] for r in witness["owners"])
    banned.update(row[k] for row in witness["hire"] for k in ("operator", "line", "duty"))
    banned.update((witness["scope"], witness["source"], "peer_opaque_metadata_DO_NOT_ECHO"))
    banned.update(getattr(m, key) for key in ("AUTHOR_MANIFEST", "AUTHOR_REPLAY", "PEER_MANIFEST", "PEER_REPLAY"))
    starts, trace = Counter(), Counter()

    def wrap(name, raw):
        def wrapped(*a, **k):
            starts[name] += 1
            return raw(*a, **k)
        return wrapped

    m.sha256 = wrap("digest", m.sha256)
    m.json = SimpleNamespace(loads=wrap("json", json.loads))
    m._pinned_preimages = wrap("pinned_groups", m._pinned_preimages)
    m._review_agrees = wrap("review_agreement", m._review_agrees)
    m._read_only_model = wrap("model", m._read_only_model)
    m._verified_reference_projection = wrap("projection", m._verified_reference_projection)

    def profiler(frame, event, _arg):
        if event == "call":
            name = frame.f_globals.get("__name__", "")
            if name in ("_lr127_pinned_j2_key", "_lr127_pinned_j2_hire") and not frame.f_code.co_name.startswith("<"):
                trace[(name, frame.f_code.co_name)] += 1

    watch = ("_lr127_acceptance_capsule_pinned_consumer", "_lr127_pinned_j2_identity",
             "_lr127_pinned_j2_key", "_lr127_pinned_j2_hire")
    def run(label, expected, r=q, p=proof, x=pack, *, no_evidence=False):
        previous, before = {k: (k in sys.modules, sys.modules.get(k)) for k in watch}, starts.copy()
        result = m.review_offline(r, p, x)
        step = starts - before
        ok(previous == {k: (k in sys.modules, sys.modules.get(k)) for k in watch},
           "temporary module registry integrity: " + label)
        ok(type(result) is m.Decision and result.status == expected, "statuses: " + label)
        d = asdict(result)
        ok(set(d) == FLAGS | {"status", "references", "required_for_actual"}
           and all(d[k] is False for k in FLAGS), "eight exact false projection flags: " + label)
        ok(result.required_for_actual == PREREQ, "actual prerequisites fixed: " + label)
        ok(all(token not in json.dumps(d, ensure_ascii=True) for token in banned),
           "private fixture symbols and provenance excluded: " + label)
        if expected == READY:
            ok(all(type(v) is m.Reference and tuple(asdict(v)) == ROW_NAMES for v in result.references)
               and tuple(tuple(asdict(v).values()) for v in result.references) == EXPECTED,
               "exact neutral row projection: " + label)
            ok(step == Counter(digest=17, json=5, pinned_groups=4, review_agreement=1, model=1, projection=1),
               "exact approved call path: " + label)
        else:
            ok(result.references == (), "all held rows blank: " + label)
            ok(not any(step[k] for k in ("json", "review_agreement", "model", "projection")),
               "negative never parses evidence or evaluates model: " + label)
        if no_evidence:
            ok(not step, "closed ingress performs zero downstream operation: " + label)
        GROUPS[label] += 1
        return result

    sys.setprofile(profiler)
    try:
        initial = run("one declared reviewed fixture", READY)
    finally:
        sys.setprofile(None)
    key_methods = {fn for (mod, fn) in trace if mod == "_lr127_pinned_j2_key"}
    hire_methods = {fn for (mod, fn) in trace if mod == "_lr127_pinned_j2_hire"}
    ok("_policy" in key_methods and not key_methods.intersection(
        {"inspect", "initial", "_effects", "display_cues", "project", "checkpoint", "readback", "_decode"}),
       "static key policy summaries only: no action or save code")
    ok("load_service_fixture" in hire_methods and not hire_methods.intersection({"inspect_hire", "obs", "cut_valid"}),
       "static hire schedule only: no observation or service eligibility runtime")
    poison = Touch()
    opaque_as_pack = replace(pack, producer_manifest=b'{"opaque":"peer_opaque_metadata_DO_NOT_ECHO"}')
    for (mode, status), (scenario, opt), p, x in product(
        (("actual_j3", REAL), ("public", PUBLIC), ("actual_j3/v2", OPT),
         ("offline_fixture/v2", OPT), ("peer_unknown_producer", OPT)),
        ((poison, poison), (q.scenario, True)), (poison, proof), (poison, pack, opaque_as_pack)
    ):
        run("public actual and unknown ingress", status, m.Request(mode, scenario, opt), p, x, no_evidence=True)
    for mode, status in (("actual_j3", REAL), ("public", PUBLIC), ("unknown", OPT)):
        partial = object.__new__(m.Request)
        object.__setattr__(partial, "mode", mode)
        run("partial request envelope", status, partial, poison, poison, no_evidence=True)
    for r in (
        poison, {"mode": "actual_j3", "scenario": q.scenario, "opt_in": True},
        m.Request(Alias("offline_fixture"), q.scenario, True), m.Request(b"offline_fixture", q.scenario, True),
        m.Request("offline_fixture", Alias(q.scenario), True), m.Request("offline_fixture", q.scenario + "\0", True),
        m.Request("offline_fixture", q.scenario.replace("-v1", "-v2"), True), m.Request("offline_fixture", q.scenario, poison),
    ):
        scenario_form = type(r) is m.Request and type(r.mode) is str and r.mode == "offline_fixture" and r.opt_in is True
        run("wrong typed mode scenario and consent", "hold_scenario_not_predeclared" if scenario_form else OPT,
            r, poison, poison, no_evidence=True)

    raw_copy = lambda x: memoryview(x).tobytes()
    copied = m.ReviewerProof(raw_copy(proof.peer_manifest), raw_copy(proof.peer_receipt))
    ok(copied.peer_manifest == proof.peer_manifest and copied.peer_receipt == proof.peer_receipt
       and copied.peer_manifest is not proof.peer_manifest and copied.peer_receipt is not proof.peer_receipt,
       "proof distinction: exact replay bytes are not a user or origin credential")
    run("literal clone exact local scenario only", READY, p=copied,
        x=m.FixturePack(*(raw_copy(getattr(pack, f.name)) for f in fields(pack))))
    alt, self_digests = coupled(pack)
    run("coherent same-world alternate and exact copied proof", D_BAD, p=copied, x=alt)
    run("coherent same-world alternate self-issued pin document", P_BAD, p=copied,
        x=replace(alt, reviewed_pins_doc=encode(self_digests)))
    alt_wit, wit_pins = coupled(pack, toy_mutation="old_witness_no_owner")
    run("coherent same-world changed witness and exact copied proof", D_BAD, p=copied, x=alt_wit)
    run("coherent same-world changed witness self-issued pin document", P_BAD,
        x=replace(alt_wit, reviewed_pins_doc=encode(wit_pins)))
    newer = (
        {"producer_schema": "orom.lr127.fixture-only-opaque-producer/2"},
        {"map_schema": "orom.lr127.fixture-only-compatibility/2"},
        {"witness_schema": "orom.lr127.fixture-only-independent-j2-witness/2"},
        {"producer_schema": "peer_opaque_metadata_DO_NOT_ECHO"},
    )
    for overrides in newer:
        wrong, fake = coupled(pack, toy_mutation=None, **overrides)
        run("new or unknown schema with exact copied proof", D_BAD, p=copied, x=wrong)
        run("new or unknown schema with own matching hashes", P_BAD, p=copied,
            x=replace(wrong, reviewed_pins_doc=encode(fake)))
        run("unknown schema declared actual never read", REAL, m.Request("actual_j3", q.scenario, True),
            copied, wrong, no_evidence=True)
    for alt_bytes in (proof.peer_manifest + b" ", proof.peer_receipt, enc_proof := encode(
            {"schema": "peer_opaque_metadata_DO_NOT_ECHO", "copies_exact": True,
             "claimed_manifest": self_digests["manifest_sha"]})):
        run("peer evidence neither duplicated nor reformulated", R_BAD,
            p=m.ReviewerProof(alt_bytes, copied.peer_receipt), x=alt)
    run("peer evidence neither duplicated nor reformulated", R_BAD,
        p=m.ReviewerProof(copied.peer_manifest, enc_proof), x=alt)
    run("bookended exact fixture no retained influence", READY)

    # Contrast only the exact earlier toy oracle's narrower caller-pin contract.
    # It can classify the alternate toy cut with synthetic supplied pins; that is not acceptance or car access.
    old = load(src["consumer_negotiation.py"], "_lr127_peer_earlier_toy_only")
    reviewed = old.bind_local_reviews(*dep, pack.baseline)
    old_cut = old.negotiate_fixture(reviewed, old.FixturePins(
        *(self_digests[k] for k in ("manifest_sha", "artifact_sha", "mapping_sha", "witness_sha"))),
        alt.producer_artifact, alt.producer_manifest, alt.compatibility, alt.witness)
    ok(old_cut.status == "detached_fixture_reference_only" and len(old_cut.rows) == 5,
       "earlier source contrast: caller-created toy pins can classify an alternate only on old internal model")
    ok(all(getattr(old_cut, f) is False for f in FLAGS - {"is_actual_or_current_observation"}),
       "earlier source contrast: no old source authority was granted")
    ok(initial == run("last bookend after earlier toy-only contrast", READY),
       "same reviewed fixture before after all negative probes")
    ok(tuple(closure(n) for n in (CAP, SRC, PEER)) == (cap, src, peer)
       and tuple(read(S / p, sha) for p, sha in DEPS) == dep, "all frozen inputs byte-identical after review")
    print(json.dumps({
        "schema": "orom.lr127.j2-offline-acceptance-capsule.independent-peer/1",
        "verdict": "ACCEPT_ONE_REVIEWED_SYNTHETIC_CUT_ONLY__PUBLIC_ACTUAL_AND_UNREVIEWED_HELD",
        "author": {"manifest": PINS[CAP][1], "receipt": PINS[CAP][3], "source": CODE_SHA, "sha256sums": PINS[CAP][0]},
        "earlier_exact": {name: {"manifest": PINS[name][1], "receipt": PINS[name][3]} for name in (SRC, PEER)},
        "vector_groups": dict(GROUPS), "independent_vectors_per_mode": sum(GROUPS.values()),
        "assertion_groups": dict(CHECKS), "independent_named_assertions_per_mode": sum(CHECKS.values()),
        "author_capsule_vectors_reproduced_per_mode": json.loads(cap["source-replay.json"])["cases_per_mode"],
        "exact_offline_rows": {"personal": 3, "dedicated_hire": 2, "all_toy": True},
        "downstream_probes_on_closed_ingress": 0, "false_projection_flags": len(FLAGS),
        "actual_metadata_parser_or_observer": False, "new_schema_derived": False, "native_actual_j3_key_or_save_executed": False,
        "existing_toy_pin_origin_authenticated": False, "exact_copied_evidence_authenticates_caller": False,
        "same_world_epoch_revision_self_rehash_old_toy_model_only": True,
        "same_world_epoch_revision_self_rehash_capsule": False,
        "prior_packages_immutable": True, "real_enablement_prerequisites": list(PREREQ),
    }, sort_keys=True, indent=2))


if __name__ == "__main__":
    main()

