"""Exercise the archived contract checker and its public CLI read-only."""
from __future__ import annotations

import argparse
from copy import deepcopy
import json
from pathlib import Path
import subprocess
import sys

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parents[2]/"prototypes"/"jarvis3"/HERE.name))
import preflight as p


def set_key(path, value):
    def mutate(req):
        node=req
        for k in path[:-1]:
            node=node[k]
        node[path[-1]]=value
    return mutate


def drop(path):
    def mutate(req):
        node=req
        for k in path[:-1]:
            node=node[k]
        del node[path[-1]]
    return mutate


def encoded(value):
    return json.dumps(value,separators=(",",":"),allow_nan=False).encode()


def vectors(c):
    original=p.request_for(c)
    def altered(effect):
        req=deepcopy(original)
        effect(req)
        return encoded(req)
    yield "publish_exact_readonly_observable_overlap",encoded(original),"READ_ONLY_SYNTHETIC_OVERLAP","PINNED_ARCHIVE_VIEWS_MATCH_ONLY"
    cases=[
      ("scope_missing",drop(("scope",)),"MISSING_EXPLICIT_SCOPE"),
      ("world_scope_rejected",set_key(("scope",),"LIVE_WORLD"),"UNAPPROVED_SCOPE"),
      ("synthetic_is_not_unscoped",set_key(("scope",),"SYNTHETIC"),"UNAPPROVED_SCOPE"),
      ("wrong_wire_schema",set_key(("schema",),"orom.lr122.telemetry"),"WRONG_REQUEST_SCHEMA"),
      ("never_apply_telemetry",set_key(("operation",),"APPLY_TELEMETRY"),"OPERATION_NOT_ADMITTED"),
      ("never_open_service_order",set_key(("operation",),"START_SERVICE"),"OPERATION_NOT_ADMITTED"),
      ("never_write_cas",set_key(("operation",),"CAS_COMMIT"),"OPERATION_NOT_ADMITTED"),
      ("never_authorize_native",set_key(("operation",),"NATIVE_AUTHORIZE"),"OPERATION_NOT_ADMITTED"),
      ("claimed_lab_permit_refused",set_key(("authority",),{"scope":"SYNTHETIC","permit":True}),"FABRICATED_OR_OUT_OF_SCOPE_PERMIT"),
      ("false_authority_field_as_token_refused",set_key(("authority",),False),"FABRICATED_OR_OUT_OF_SCOPE_PERMIT"),
      ("claimed_writer_refused",set_key(("writer",),"lr122:fixture-alpha"),"WRITER_NOT_ADMITTED"),
      ("unrecognized_native_bit",set_key(("stockAuthority",),True),"UNKNOWN_OR_MISSING_REQUEST_FIELDS"),
      ("unexpected_claim_current_parts",set_key(("stock_is_current",),True),"UNKNOWN_OR_MISSING_REQUEST_FIELDS"),
      ("unstated_mapping",set_key(("identity_aliases",),[{"from":"lr122:bridge-01","to":c["vehicle_id"]}]),"IDENTITY_ALIAS_NOT_AUTHORIZED"),
      ("same_label_mapping_not_an_alias_grant",set_key(("identity_aliases",),[{"from":c["vehicle_id"],"to":c["vehicle_id"]}]),"IDENTITY_ALIAS_NOT_AUTHORIZED"),
      ("published_bridge_cannot_attach",set_key(("telemetry_vehicle_id",),"lr122:bridge-01"),"PUBLISHED_TELEMETRY_ISOLATED_NO_ID_JOIN"),
      ("forge_telemetry_label_to_match_archive",set_key(("telemetry_vehicle_id",),c["vehicle_id"]),"PUBLISHED_TELEMETRY_ISOLATED_NO_ID_JOIN"),
      ("published_envelope_id_cannot_attach",set_key(("envelope_vehicle_id",),"fixture:zar"),"ENVELOPE_NAMESPACE_NO_ID_JOIN"),
      ("cross_consumer_same_prefix_is_not_same_vehicle",set_key(("condition_vehicle_id",),"lr122:fixture-beta"),"CROSS_CONSUMER_ID_MISMATCH"),
      ("mismatched_workshop_identity",set_key(("workshop_id",),"LR122-Fixture-OtherBay"),"IDENTITY_NOT_PINNED_TO_ARCHIVE"),
      ("missing_all_versions",drop(("versions",)),"MISSING_EXACT_ARCHIVE_VERSIONS"),
      ("missing_condition_layout",drop(("versions","condition_schema_version")),"MISSING_EXACT_ARCHIVE_VERSIONS"),
      ("missing_workshop_revision",drop(("versions","workshop_revision")),"MISSING_EXACT_ARCHIVE_VERSIONS"),
      ("unexpected_epoch_cannot_create_auth",set_key(("versions","writer_epoch"),4),"UNKNOWN_ARCHIVE_VERSION_FIELDS"),
      ("boolean_schema_version",set_key(("versions","condition_schema_version"),True),"INVALID_ARCHIVE_VERSION_TYPE_condition_schema_version"),
      ("numeric_string_vehicle_generation",set_key(("versions","vehicle_generation"),"2"),"INVALID_ARCHIVE_VERSION_TYPE_vehicle_generation"),
      ("unsupported_condition_version",set_key(("versions","condition_schema_version"),2),"STALE_OR_UNATTESTED_ARCHIVE_VERSION_condition_schema_version"),
      ("old_vehicle_generation",set_key(("versions","vehicle_generation"),1),"STALE_OR_UNATTESTED_ARCHIVE_VERSION_vehicle_generation"),
      ("future_vehicle_generation",set_key(("versions","vehicle_generation"),3),"STALE_OR_UNATTESTED_ARCHIVE_VERSION_vehicle_generation"),
      ("old_workshop_generation",set_key(("versions","workshop_generation"),1),"STALE_OR_UNATTESTED_ARCHIVE_VERSION_workshop_generation"),
      ("future_workshop_revision",set_key(("versions","workshop_revision"),32),"STALE_OR_UNATTESTED_ARCHIVE_VERSION_workshop_revision"),
      ("old_workshop_revision",set_key(("versions","workshop_revision"),30),"STALE_OR_UNATTESTED_ARCHIVE_VERSION_workshop_revision"),
      ("missing_exact_evidence_binding",drop(("evidence",)),"MISSING_EXACT_ARCHIVE_EVIDENCE"),
      ("missing_readiness_evidence_key",drop(("evidence","readiness_receipt_sha256")),"MISSING_EXACT_ARCHIVE_EVIDENCE"),
      ("other_readiness_hash",set_key(("evidence","readiness_receipt_sha256"),"0"*64),"EXACT_ARCHIVE_EVIDENCE_MISMATCH_readiness_receipt_sha256"),
      ("wrong_hash_even_when_versions_match",set_key(("evidence","workshop_archive_sha256"),"1"*64),"EXACT_ARCHIVE_EVIDENCE_MISMATCH_workshop_archive_sha256"),
    ]
    for name, effect, code in cases:
        yield name,altered(effect),"HOLD",code
    wrong=deepcopy(original)
    wrong["condition_vehicle_id"]=wrong["workshop_vehicle_id"]="lr122:bridge-01"
    yield "rewriting_both_consumer_ids_still_denies",encoded(wrong),"HOLD","IDENTITY_NOT_PINNED_TO_ARCHIVE"
    wrong["condition_vehicle_id"]=wrong["workshop_vehicle_id"]="lr122:fixture-beta"
    yield "matching_but_different_archive_identity",encoded(wrong),"HOLD","IDENTITY_NOT_PINNED_TO_ARCHIVE"
    yield "duplicate_injected_writer",b'{"writer":"attacker",'+encoded(original)[1:],"HOLD","DUPLICATE_REQUEST_FIELD"
    yield "floating_revision_alias",encoded(original).replace(b'"vehicle_generation":2',b'"vehicle_generation":2.0'),"HOLD","NON_INTEGRAL_OR_NONFINITE_REQUEST"
    yield "nonfinite_claim",encoded(original).replace(b'"vehicle_generation":2',b'"vehicle_generation":NaN'),"HOLD","NON_INTEGRAL_OR_NONFINITE_REQUEST"
    yield "integer_unbounded",encoded(original).replace(b'"vehicle_generation":2',b'"vehicle_generation":999999999999999999'),"HOLD","REQUEST_INTEGER_OUTSIDE_BOUND"
    yield "wrong_wire_type",b"[]","HOLD","REQUEST_OBJECT_REQUIRED"
    yield "oversize_request",b" "*(p.MAX_REQUEST+1),"HOLD","REQUEST_SIZE_OR_TYPE"
    yield "malformed_request",b'{"scope":',"HOLD","INVALID_REQUEST_JSON"


def safe_flags(result):
    p.need(all(result.get(k) is False for k in p.NO_AUTH),"MATRIX_AUTHORITY_ESCALATION")
    p.need(result.get("domain_join")=="HOLD_NO_CUSTODIAN_MAPPING","MATRIX_DOMAIN_MERGE")


def consumer_counterexample(repo):
    m=p.manifest((p.DOCS/"contract-manifest.json").read_bytes())
    exact=p.pin_git(repo,m)
    env=p._module("_orom_lr123_review_envelope",exact["envelope"])
    ws=p._module("_orom_lr123_review_workshop",exact["workshop"])
    cc=env.load_codec(exact["condition"]).module
    original=json.loads(exact["cas_archive"])["latest"]["vehicle"]
    before=encoded(original)
    matching=p.observable_match(cc,ws,original,original)
    altered=deepcopy(original)
    altered["components"]["battery"]-=1
    reason=p._hold_exact(lambda:p.observable_match(cc,ws,altered,original),p.Hold,"OBSERVABLE_CONSUMER_VIEWS_DISAGREE")
    p.need(encoded(original)==before,"READ_ONLY_ORIGINAL_CHANGED")
    return {"fields":matching,"one_basis_point_change_denied":reason,
            "same_id_not_sufficient_for_matching_values":True,"original_archived_object_unchanged":True}


def replay(repo):
    c=p.contract_archive(repo)
    source=p.SRC/"preflight.py"
    cases={}
    source_hash=p.sha(source.read_bytes())
    for label,raw,status,reason in vectors(c):
        portable=p.inspect(raw,c)
        safe_flags(portable)
        p.need(portable["status"]==status and portable["reason"]==reason,f"unexpected library guard {label}: {portable}")
        cli=subprocess.run([sys.executable,"-B",*["-O"]*sys.flags.optimize,str(source),"--git-dir",str(repo),"--request-json",raw.decode("utf-8")],
                           capture_output=True,text=True,timeout=15)
        p.need(cli.returncode==(0 if status=="READ_ONLY_SYNTHETIC_OVERLAP" else 2) and not cli.stderr,
               f"unexpected CLI execution {label}: {cli.stderr or cli.stdout}")
        actual=json.loads(cli.stdout)
        p.need(actual==portable,f"CLI/library mismatch {label}")
        cases[label]={"status":status,"reason":reason,"exit_code":cli.returncode}
    p.need(source_hash==p.sha(source.read_bytes()),"CHECKER_CHANGED_DURING_MATRIX")
    return {"schema":"orom.j3.lr123.vehicle-contract-negative.receipt/1","manifest_sha256":p.MANIFEST_SHA256,
            "checker_source_sha256":source_hash,"matrix_source_sha256":p.sha(Path(__file__).read_bytes()),
            "archive":c,"cases":cases,"public_cli_cases":len(cases),"holds":sum(r["status"]=="HOLD" for r in cases.values()),
            "consumer_recheck":consumer_counterexample(repo),**p.NO_AUTH}


if __name__=="__main__":
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument("--git-dir",type=Path,required=True)
    v=a.parse_args()
    print(p.wire(replay(v.git_dir.resolve())),end="")
