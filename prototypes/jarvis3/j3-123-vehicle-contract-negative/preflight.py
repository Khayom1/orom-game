"""Read-only detached archive inspection. This checker cannot authorize a writer."""
from __future__ import annotations

import argparse
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import types

SLUG="j3-123-vehicle-contract-negative"
SRC=Path(__file__).resolve().parent
DOCS=SRC.parents[2]/"docs"/"evidence"/"jarvis3"/SLUG
MANIFEST_SHA256="9dae44fa4603d1f13028419a03d4eb9acea31cf99042dccce08e921673786dc0"
SCHEMA="orom.j3.lr123.vehicle-contract-preflight/1"
SCOPE="SYNTHETIC_ARCHIVE_READ_ONLY"
OP="COMPARE_ARCHIVED_CONSUMER_VIEWS"
MAX_REQUEST=4096
REQUEST_FIELDS=frozenset(("schema","scope","operation","authority","writer","condition_vehicle_id",
    "workshop_vehicle_id","workshop_id","telemetry_vehicle_id","envelope_vehicle_id","identity_aliases","versions","evidence"))
VERSION_FIELDS=frozenset(("condition_schema_version","vehicle_generation","workshop_generation","workshop_revision"))
EVIDENCE_FIELDS=frozenset(("readiness_receipt_sha256","workshop_archive_sha256"))
MATCH_FIELDS=("schema_version","vehicle_id","components")
NO_AUTH={
    "native_authority":False,"stock_authority":False,"live_identity_mapping":False,
    "writer_admitted":False,"mutating_action_admitted":False,
    "condition_sample_emitted":False,"service_started_or_completed":False,
    "stock_or_current_parts_proved":False,"current_storage_or_ownership_proved":False,
}


class Hold(ValueError):
    """This shape of evidence cannot support the requested claim or operation."""


def need(ok,code):
    if not ok:
        raise Hold(code)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def wire(obj):
    return json.dumps(obj,sort_keys=True,indent=2,allow_nan=False)+"\n"


def pairs(entries):
    result={}
    for k,v in entries:
        need(k not in result,"DUPLICATE_REQUEST_FIELD")
        result[k]=v
    return result


def no_numbers(_):
    raise Hold("NON_INTEGRAL_OR_NONFINITE_REQUEST")


def safe_int(token):
    need(len(token)<=12,"REQUEST_INTEGER_OUTSIDE_BOUND")
    return int(token)


def decode_request(raw):
    need(type(raw) is bytes and 0<len(raw)<=MAX_REQUEST,"REQUEST_SIZE_OR_TYPE")
    try:
        return json.loads(raw.decode("utf-8"),object_pairs_hook=pairs,
                          parse_int=safe_int,parse_float=no_numbers,parse_constant=no_numbers)
    except Hold:
        raise
    except (ValueError,RecursionError) as exc:
        raise Hold("INVALID_REQUEST_JSON") from exc


def _file(path,limit=220_000):
    need(path.is_file() and not path.is_symlink(),"MISSING_STANDALONE_MANIFEST")
    with path.open("rb") as f:
        raw=f.read(limit+1)
    need(0<len(raw)<=limit,"SOURCE_SIZE")
    return raw


def manifest(raw):
    need(sha(raw)==MANIFEST_SHA256,"MANIFEST_NOT_EXACT")
    m=json.loads(raw)
    need(m["scope"]==SCOPE and m["admitted_operation"]==OP and m["permissions"]==NO_AUTH,"MANIFEST_SCOPE")
    return m


def pin_git(repo,m):
    if not repo.is_dir():
        raise Hold("READ_ONLY_GIT_OBJECT_STORE_REQUIRED")
    env={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,
         "GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    def git(*args):
        try:
            proc=subprocess.run(["git","--no-replace-objects","--git-dir",str(repo),*args],
                                env=env,capture_output=True,timeout=12,check=False)
        except (subprocess.SubprocessError,OSError) as exc:
            raise Hold("LOCAL_GIT_READ_FAILED") from exc
        need(proc.returncode==0,"LOCAL_GIT_READ_FAILED")
        return proc.stdout
    exact={}
    for item in m["sources"]:
        name=item["role"]
        commit,path=item["commit"],item["path"]
        expr=commit+":"+path
        need(git("rev-parse",commit+"^{tree}").decode().strip()==item["tree"],"PINNED_TREE_"+name)
        raw=git("cat-file","blob",expr)
        need(0<len(raw)<=220_000 and sha(raw)==item["sha256"] and git("rev-parse",expr).decode().strip()==item["blob"],
             "PINNED_BLOB_"+name)
        exact[name]=raw
    return exact


def _module(name,raw):
    """Callers are fixed contract_archive() paths loaded from exact Git pins."""
    need(name not in sys.modules,"LOCAL_MODULE_NAMESPACE_CONFLICT")
    module=types.ModuleType(name)
    sys.modules[name]=module
    try:
        exec(compile(raw,f"<exact:{name}>","exec",dont_inherit=True),module.__dict__)
    finally:
        del sys.modules[name]
    return module


def _hold_exact(fn,error,token):
    try:
        fn()
    except error as exc:
        need(str(exc)==token,"CONSUMER_HOLD_CHANGED_"+token)
        return token
    raise Hold("CONSUMER_MISSING_HOLD_"+token)


def observable_match(condition,workshop,claimed_condition,archive_vehicle):
    # Only intersection of the observable normalized views. Do not infer
    # profile/tank/cursor from condition's defaulted normalization, or assume
    # workshop validates fuel/odometer just because those were in its input.
    cv=condition.validate_state(claimed_condition)
    wv=workshop.vehicle_view(archive_vehicle)
    measured={k:cv[k] for k in MATCH_FIELDS}
    need(measured==wv,"OBSERVABLE_CONSUMER_VIEWS_DISAGREE")
    return list(MATCH_FIELDS)


def contract_archive(repo):
    m=manifest(_file(DOCS/"contract-manifest.json"))
    exact=pin_git(repo,m)
    readiness=json.loads(exact["readiness_receipt"])
    contracts=json.loads(exact["readiness_contract"])
    need(readiness["integration"]=="HOLD_NO_NATIVE_MOUNT_OR_SHARED_CUSTODY" and readiness["native"]["authority"] is False
        and readiness["consumers"]["joint_identity_admission"]=="HOLD_NO_CUSTODIAN_MAPPING"
        and contracts["approved_stock_runtime"] is False,"UPSTREAM_READINESS_HOLD_CHANGED")
    tel=_module("_orom_lr123_archive_telemetry",exact["telemetry"])
    env=_module("_orom_lr123_archive_envelope",exact["envelope"])
    cas=_module("_orom_lr123_archive_cas",exact["cas"])
    ws=_module("_orom_lr123_archive_workshop",exact["workshop"])
    condition=env.load_codec(exact["condition"]).module
    archived=json.loads(exact["cas_archive"])
    need(archived["schema"]==cas.SCHEMA and archived["scope"]=="disposable synthetic SQLite only; no real saves, game economy or network"
         and archived["idempotent_token_replay"] is True,"WORKSHOP_ARCHIVE_SCOPE_CHANGED")
    latest=archived["latest"]
    archive_vehicle,archive_shop=latest["vehicle"],latest["workshop"]
    witness=ws.vehicle_view(archive_vehicle)
    shop=ws.shop_view(archive_shop)
    v=witness["vehicle_id"]
    bridge=tel.HEADER["vehicle_id"]
    # Verified published receipt is historical lab evidence, not current stock.
    need(v=="lr122:fixture-alpha" and bridge=="lr122:bridge-01" and bridge!=v
         and cas.CAR.fullmatch(v) and not cas.CAR.fullmatch(bridge)
         and not env.LOCAL_ID.fullmatch(v) and not env.LOCAL_ID.fullmatch(bridge),"PUBLISHED_DOMAIN_DRIFT")
    match_fields=observable_match(condition,ws,archive_vehicle,archive_vehicle)
    old_projection=tel.adapt(exact["bridge_trace"])
    need(old_projection["actual_tire_load"]=="UNKNOWN" and old_projection["condition_sample"]["sample_id"]==1,
         "OLD_SYNTHETIC_TRACE_CONTRACT_CHANGED")
    f={"schema":env.FIXTURE_SCHEMA,"origin":env.ORIGIN,"dataset_id":"fixture:unmapped-archive-probe",
       "fixture_revision":1,"vehicle_order":[v],"records":[archive_vehicle]}
    rejection=_hold_exact(lambda:env.migrate_fixture(f,env.load_codec(exact["condition"]),
                              expected_fixture_revision=1,expected_fixture_sha256=env.digest(f)),
                          env.Hold,"NON_SYNTHETIC_VEHICLE_ID")
    old_receipt=json.loads(exact["envelope_receipt"])
    need(old_receipt["evidence"]=="synthetic condition storage candidates only"
         and old_receipt["driving_rights_inferred"] is False and old_receipt["live_saves_opened"]==0,
         "ENVELOPE_ARCHIVE_SCOPE_CHANGED")
    versions={"condition_schema_version":witness["schema_version"],"vehicle_generation":latest["vehicle_generation"],
              "workshop_generation":latest["workshop_generation"],"workshop_revision":shop["revision"]}
    need(all(type(x) is int and x>=1 for x in versions.values()),"BAD_ARCHIVED_VERSION")
    return {
        "domain_rules":{
            "telemetry_exact_isolated_id":bridge,
            "condition_pure_id_pattern":condition.ID_RE.pattern,
            "envelope_fixture_id_pattern":env.LOCAL_ID.pattern,
            "envelope_published_independent_ids":old_receipt["vehicle_order"],
            "envelope_independent_archive_revision":old_receipt["revised_revision"],
            "workshop_cas_fixture_vehicle_pattern":cas.CAR.pattern,
            "workshop_cas_fixture_shop_pattern":cas.SHOP.pattern,
        },
        "vehicle_id":v,"workshop_id":shop["workshop_id"],"versions":versions,
        "evidence":{"readiness_receipt_sha256":sha(exact["readiness_receipt"]),
                    "workshop_archive_sha256":sha(exact["cas_archive"])},
        "observed_consumer_interface_fields":match_fields,
        "original_archive_condition_battery_bp":witness["components"]["battery"],
        "untested_or_defaulted_by_pure_model":["profile","tank_ml","last_sample_id","wear_remainder","fuel_remainder"],
        "not_exposed_by_workshop_vehicle_view":["fuel_ml","odometer_m"],
        "envelope_rejects_archived_workshop_identity":rejection,
        "condition_telemetry_workshop_join":"HOLD_NO_CUSTODIAN_MAPPING",
        "manifest_sha256":MANIFEST_SHA256,
    }


def request_for(context):
    v=context["vehicle_id"]
    return {"schema":SCHEMA,"scope":SCOPE,"operation":OP,"authority":None,"writer":None,
            "condition_vehicle_id":v,"workshop_vehicle_id":v,"workshop_id":context["workshop_id"],
            "telemetry_vehicle_id":None,"envelope_vehicle_id":None,"identity_aliases":[],
            "versions":deepcopy(context["versions"]),"evidence":deepcopy(context["evidence"])}


def _check(req,context):
    need(type(req) is dict,"REQUEST_OBJECT_REQUIRED")
    need("scope" in req,"MISSING_EXPLICIT_SCOPE")
    need(req["scope"]==SCOPE,"UNAPPROVED_SCOPE")
    need(req.get("schema")==SCHEMA,"WRONG_REQUEST_SCHEMA")
    need(req.get("operation")==OP,"OPERATION_NOT_ADMITTED")
    need("authority" not in req or req["authority"] is None,"FABRICATED_OR_OUT_OF_SCOPE_PERMIT")
    need("writer" not in req or req["writer"] is None,"WRITER_NOT_ADMITTED")
    need("versions" in req,"MISSING_EXACT_ARCHIVE_VERSIONS")
    need("evidence" in req,"MISSING_EXACT_ARCHIVE_EVIDENCE")
    need(set(req)==REQUEST_FIELDS,"UNKNOWN_OR_MISSING_REQUEST_FIELDS")
    need(type(req["identity_aliases"]) is list and not req["identity_aliases"],"IDENTITY_ALIAS_NOT_AUTHORIZED")
    need(req["telemetry_vehicle_id"] is None,"PUBLISHED_TELEMETRY_ISOLATED_NO_ID_JOIN")
    need(req["envelope_vehicle_id"] is None,"ENVELOPE_NAMESPACE_NO_ID_JOIN")
    need(type(req["condition_vehicle_id"]) is str and type(req["workshop_vehicle_id"]) is str and
         req["condition_vehicle_id"]==req["workshop_vehicle_id"],"CROSS_CONSUMER_ID_MISMATCH")
    need(req["condition_vehicle_id"]==context["vehicle_id"] and req["workshop_id"]==context["workshop_id"],
         "IDENTITY_NOT_PINNED_TO_ARCHIVE")
    versions=req["versions"]
    need(type(versions) is dict and VERSION_FIELDS<=set(versions),"MISSING_EXACT_ARCHIVE_VERSIONS")
    need(set(versions)==VERSION_FIELDS,"UNKNOWN_ARCHIVE_VERSION_FIELDS")
    for field in sorted(VERSION_FIELDS):
        need(type(versions[field]) is int and 1<=versions[field]<2**53,"INVALID_ARCHIVE_VERSION_TYPE_"+field)
        need(versions[field]==context["versions"][field],"STALE_OR_UNATTESTED_ARCHIVE_VERSION_"+field)
    evidence=req["evidence"]
    need(type(evidence) is dict and set(evidence)==EVIDENCE_FIELDS,"MISSING_EXACT_ARCHIVE_EVIDENCE")
    for field in sorted(EVIDENCE_FIELDS):
        need(type(evidence[field]) is str and evidence[field]==context["evidence"][field],
             "EXACT_ARCHIVE_EVIDENCE_MISMATCH_"+field)


def inspect(raw,context):
    info={"schema":SCHEMA,"domain_join":"HOLD_NO_CUSTODIAN_MAPPING",**NO_AUTH}
    try:
        _check(decode_request(raw),context)
    except Hold as exc:
        return dict(info,status="HOLD",reason=str(exc))
    return dict(info,status="READ_ONLY_SYNTHETIC_OVERLAP",
        reason="PINNED_ARCHIVE_VIEWS_MATCH_ONLY",admitted_operation=OP,
        observed_fields=context["observed_consumer_interface_fields"],archive_vehicle_id=context["vehicle_id"])


def parse_args():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",type=Path,required=True)
    mode=p.add_mutually_exclusive_group(required=True)
    mode.add_argument("--describe",action="store_true")
    mode.add_argument("--request-json")
    return p.parse_args()


def main():
    args=parse_args()
    try:
        c=contract_archive(args.git_dir.resolve())
        if args.describe:
            output={"scope":SCOPE,"admitted_operation":OP,"example_archived_request":request_for(c),"archive":c,**NO_AUTH}
        else:
            try:
                raw=args.request_json.encode("utf-8")
            except UnicodeError as exc:
                raise Hold("INVALID_REQUEST_JSON") from exc
            output=inspect(raw,c)
    except Hold as exc:
        output={"status":"HOLD","reason":str(exc),**NO_AUTH}
    print(wire(output),end="")
    return 2 if output.get("status")=="HOLD" else 0


if __name__=="__main__":
    raise SystemExit(main())
