"""One reviewed LR127/J2 offline scenario. Never an actual J3 acceptance provider."""
from dataclasses import dataclass,field
from hashlib import sha256
import json
import sys
from threading import RLock
from types import ModuleType

OFFLINE='offline_fixture'
PUBLIC='public'
ACTUAL='actual_j3'
SCENARIO='lr127:j2:offline-reviewed-fixture-v1'
READY='offline_fixture_reference_only'
AUTHOR_MANIFEST='07d5ec4a5d1fe962847f26940ca4d41c48cbc834fe4e23c6be86bbc188c5abb0'
AUTHOR_REPLAY='fd183537a77a37908ec092886d42198edc1d3a30645d5f020d562d543439f596'
PEER_MANIFEST='9f1a3ffe20e3807c70425dce8550ff814d7b8e1c28f2f21c3b414e041d21a1c2'
PEER_REPLAY='81d4f26cc1156f710f728f44caad1d0319037506b1927232accb1d9dca2a0ff5'
CONSUMER='706e0a11cf554888ceba42518f7e73e4452bea478558063efba3a4380dba794f'
PINS_DOC='50e1192fb5fdaea827a98cdd94c0dfd3c71c75536d75726c8c93540591668cea'
MANIFEST='df2fc60ef857fa15fe105d2bacb6a3adace64e263d1b700188e89e6793c3f6b5'
ARTIFACT='5a4c6797adf6bab861543cba7f5ba002e9f3fc54833f1654442e3afbbe06fc0e'
COMPATIBILITY='2164def3b038552ca642a042544f10fe6672ffc5792d95a0f82bdfb3f2531848'
J2_WITNESS='50197b2a3be800db4d0bc0946d4283b724d0d54687b36461e8da0e00a3dfd4fe'
BASELINE='d9e3aacacd983a6501a13bc269be78f6335285943bb247880c634722321221ff'
LR117='842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44'
IDENTITY='f1bd6b1f6d1a54cf1139a37d2aa6ae955a8408953ed9f0240e5396f179c35a99'
CATALOG='98632bfae9d98a17652be022840f46fae5aead1c91402185c1237ad495b0e546'
CUSTODY='bc0c97affb270dde44e9a782ac3ed693c34c341991a016d4ee992abdb0f8e483'
HIRE='eb57daef37e61fbc4fc59cb5e3576daaa67df20d69a750cb959530b1d5205bdf'
HIRE_FIXTURE='76860d9f2a55e243e2163b3c002e452a585fc2a5baf3d8621682eb65f302ae80'
PEER_RESULT='PASS_INERT_SYNTHETIC_CONSUMER__CALLER_PIN_ORIGIN_AND_ALL_ACTUAL_USE_HELD'
SOURCE_RESULT='DETACHED_J2_FIXTURE_REFERENCES_ONLY__ACTUAL_J3_SCHEMA_MIGRATION_AND_ACCESS_HELD'
SOURCE_INFO='detached_fixture_reference_only'
REQUIRED_FOR_ACTUAL=(
    'separate_owner_approval_and_reviewed_actual_J3_schema_version',
    'exact_immutable_J3_repository_commit_tree_blob_and_artifact_binding',
    'verified_J3_producer_binding_and_per_instance_lifecycle',
    'independently_reviewed_one_to_one_migration_and_explicit_J2_mapping',
    'independently_verified_J2_same_cut_witness_and_versioned_owner_key_history',
    'separate_J3_and_J2_integration_and_host_permission',
)
_LIMIT=32_768
_LOCAL_MODULE='_lr127_acceptance_capsule_pinned_consumer'
# Serializes this wrapper's temporary imports, not a security or process boundary.
_LOAD_LOCK=RLock()
_EFFECTS=(
    'live_manifest_admission','may_access_unlock_start_or_drive',
    'may_change_owner_key_or_custody','may_use_hardware_or_seat',
    'may_dispatch_or_assign_service','may_run_vehicle_or_persist','may_publish_or_charge',
)


@dataclass(frozen=True,slots=True)
class Request:
    mode:str
    scenario:str|None=None
    opt_in:bool=False


@dataclass(frozen=True,slots=True)
class ReviewerProof:
    peer_manifest:bytes
    peer_receipt:bytes


@dataclass(frozen=True,slots=True)
class FixturePack:
    author_manifest:bytes
    author_replay:bytes
    consumer_code:bytes
    reviewed_pins_doc:bytes
    producer_artifact:bytes
    producer_manifest:bytes
    compatibility:bytes
    witness:bytes
    baseline:bytes
    lr117_code:bytes
    identity_code:bytes
    catalog:bytes
    custody_code:bytes
    hire_code:bytes
    hire_fixture:bytes


@dataclass(frozen=True,slots=True)
class Reference:
    stable_fixture_vehicle:str
    fixture_kind:str
    owner_key_fixture_state:str
    eligibility_fixture_state:str
    service_schedule_fixture_state:str


@dataclass(frozen=True,slots=True)
class Decision:
    status:str
    references:tuple[Reference,...]=()
    required_for_actual:tuple[str,...]=REQUIRED_FOR_ACTUAL
    is_actual_or_current_observation:bool=field(default=False,init=False)
    live_manifest_admission:bool=field(default=False,init=False)
    may_access_unlock_start_or_drive:bool=field(default=False,init=False)
    may_change_owner_key_or_custody:bool=field(default=False,init=False)
    may_use_hardware_or_seat:bool=field(default=False,init=False)
    may_dispatch_or_assign_service:bool=field(default=False,init=False)
    may_run_vehicle_or_persist:bool=field(default=False,init=False)
    may_publish_or_charge:bool=field(default=False,init=False)


def _matches(raw,digest):
    return type(raw) is bytes and 0<len(raw)<=_LIMIT and sha256(raw).hexdigest()==digest


def _pinned_preimages(raw,hashes):
    return len(raw)==len(hashes) and all(_matches(blob,digest) for blob,digest in zip(raw,hashes))


def _review_agrees(peer_manifest,peer_receipt,author_manifest,author_replay):
    # Parse only exact, static pinned evidence; these are not external creds or attestations.
    pm,pr,am,ar=map(json.loads,(peer_manifest,peer_receipt,author_manifest,author_replay))
    expected={'manifest':AUTHOR_MANIFEST,'code':CONSUMER,'replay':AUTHOR_REPLAY}
    return (
        pm['status']==pr['source_only_result']==PEER_RESULT and
        pm['files']['independent-result.json']['sha256']==PEER_REPLAY and
        all(pm['author_exact'][k]==pr['author'][k]==v for k,v in expected.items()) and
        pm['independent_cases_per_mode']==pr['independent_cases_per_mode']==133 and
        pm['scope']['actual_J3_schema_or_adapter_inferred'] is False and
        pr['scope']['fixture_pins_are_a_harness_precondition_not_credential'] is True and
        pr['scope']['real_fleet_or_21_concurrent_instances_inspected_or_verified'] is False and
        am['status']==ar['status']==SOURCE_RESULT and
        am['files']['consumer_negotiation.py']['sha256']==CONSUMER and
        am['files']['source-replay.json']['sha256']==AUTHOR_REPLAY and
        am['actual_J3_implementation_or_authority'] is False
    )


def _verified_reference_projection(approved,baseline):
    source_owners=('unknown','independent_personal_owner_key_fixture_match')
    source_eligibility=('unknown','fictional_explicit_negative','fictional_explicit_positive')
    source_hire=('unknown','independent_dedicated_hire_schedule_fixture_match')
    expected={v['vehicle']:v['kind'] for v in json.loads(baseline)['instances']}
    if (approved.status!=SOURCE_INFO or type(approved.rows) is not tuple
        or len(approved.rows)!=5 or len(expected)!=5
        or any(getattr(approved,k) is not False for k in _EFFECTS)):
        return None
    out=[]
    for row in approved.rows:
        v,k,o,e,h=(row.stable_vehicle_reference,row.intended_consumer_kind,
                   row.owner_key_reference_state,row.eligibility_reference_state,
                   row.hire_assignment_reference_state)
        if not all(type(x) is str for x in (v,k,o,e,h)) or expected.get(v)!=k:
            return None
        if k=='personal':
            if not (o in source_owners and e in source_eligibility and h=='unknown'
                    and (e=='unknown' or o==source_owners[1])):
                return None
        elif k=='dedicated_hire':
            if not (o==e=='unknown' and h in source_hire):
                return None
        else:
            return None
        out.append(Reference(v,k,o,e,h))
    return tuple(out) if tuple(x.stable_fixture_vehicle for x in out)==tuple(sorted(expected)) else None


def _read_only_model(code,lr117,identity,catalog,custody,hire,hire_fixture,baseline,
                     artifact,manifest,mapping,witness):
    with _LOAD_LOCK:
        mdl=ModuleType(_LOCAL_MODULE)
        existed=_LOCAL_MODULE in sys.modules
        before=sys.modules.get(_LOCAL_MODULE)
        sys.modules[_LOCAL_MODULE]=mdl
        try:
            exec(compile(code,'<exact reviewed fixture consumer>','exec'),mdl.__dict__)
            review=mdl.bind_local_reviews(lr117,identity,catalog,custody,hire,hire_fixture,baseline)
            # No public API input for any digest. All four are fixed source constants.
            fixture_pins=mdl.FixturePins(MANIFEST,ARTIFACT,COMPATIBILITY,J2_WITNESS)
            result=mdl.negotiate_fixture(review,fixture_pins,artifact,manifest,mapping,witness)
            return _verified_reference_projection(result,baseline)
        finally:
            if existed:sys.modules[_LOCAL_MODULE]=before
            else:del sys.modules[_LOCAL_MODULE]


def review_offline(request=None,reviewer=None,fixture=None):
    """This is an inert local/test opt-in, not an authenticated access decision."""
    if type(request) is not Request:
        return Decision('hold_explicit_offline_fixture_opt_in_required')
    try:
        mode=request.mode
    except AttributeError:
        return Decision('hold_explicit_offline_fixture_opt_in_required')
    if type(mode) is not str:
        return Decision('hold_explicit_offline_fixture_opt_in_required')
    if mode==PUBLIC:
        return Decision('hold_public_intake_not_supported')
    if mode==ACTUAL:
        return Decision('hold_actual_J3_no_reviewed_acceptance')
    try:
        scenario,opt_in=request.scenario,request.opt_in
    except AttributeError:
        return Decision('hold_explicit_offline_fixture_opt_in_required')
    if mode!=OFFLINE or opt_in is not True:
        return Decision('hold_explicit_offline_fixture_opt_in_required')
    if type(scenario) is not str or scenario!=SCENARIO:
        return Decision('hold_scenario_not_predeclared')
    if type(reviewer) is not ReviewerProof:
        return Decision('hold_independent_review_missing')
    try:
        peer_manifest,peer_receipt=reviewer.peer_manifest,reviewer.peer_receipt
    except AttributeError:
        return Decision('hold_independent_review_missing')
    if peer_manifest is None or peer_receipt is None:
        return Decision('hold_independent_review_missing')
    if not _pinned_preimages((peer_manifest,peer_receipt),(PEER_MANIFEST,PEER_REPLAY)):
        return Decision('hold_independent_review_not_exact')
    if type(fixture) is not FixturePack:
        return Decision('hold_predeclared_fixture_missing')
    try:
        am,ar,code,pp=(fixture.author_manifest,fixture.author_replay,fixture.consumer_code,
                       fixture.reviewed_pins_doc)
        a,b,c,d,e=(fixture.producer_artifact,fixture.producer_manifest,fixture.compatibility,
                   fixture.witness,fixture.baseline)
        lr117,identity,catalog,custody,hire,hire_fixture=(
            fixture.lr117_code,fixture.identity_code,fixture.catalog,fixture.custody_code,
            fixture.hire_code,fixture.hire_fixture)
    except AttributeError:
        return Decision('hold_predeclared_fixture_missing')
    # Capture once; subsequently check/use only those captured immutable bytes.
    if not _pinned_preimages((am,ar,code,pp),(AUTHOR_MANIFEST,AUTHOR_REPLAY,CONSUMER,PINS_DOC)):
        return Decision('hold_author_freeze_or_pin_document_not_exact')
    if not _pinned_preimages((a,b,c,d,e),(ARTIFACT,MANIFEST,COMPATIBILITY,J2_WITNESS,BASELINE)):
        # This intentionally does not parse or guess an unknown producer schema or origin.
        return Decision('hold_producer_or_mapping_outside_predeclared_fixture')
    if not _pinned_preimages((lr117,identity,catalog,custody,hire,hire_fixture),
                             (LR117,IDENTITY,CATALOG,CUSTODY,HIRE,HIRE_FIXTURE)):
        return Decision('hold_reviewed_J2_sources_not_exact')
    if not _review_agrees(peer_manifest,peer_receipt,am,ar):
        return Decision('hold_independent_review_does_not_bind_exact_author')
    out=_read_only_model(code,lr117,identity,catalog,custody,hire,hire_fixture,e,a,b,c,d)
    if out is None:
        return Decision('hold_exact_fixture_did_not_project_neutral_rows')
    return Decision(READY,out)
