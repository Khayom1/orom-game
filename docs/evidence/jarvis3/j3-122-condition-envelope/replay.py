"""Verify exact LR-119 bytes and recreate the LR-122 synthetic envelope receipt."""
from __future__ import annotations

import argparse
import copy
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys

SCOPE="j3-122-condition-envelope"
ROOT=Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT/"prototypes"/"jarvis3"/SCOPE))
import condition_envelope as e

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"


def source_object(git_dir):
    env={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1",
         "GIT_CONFIG_GLOBAL":os.devnull,"GIT_TERMINAL_PROMPT":"0"}
    def git(*args):
        return subprocess.check_output(["git",f"--git-dir={git_dir.resolve()}",*args],env=env,timeout=10)
    c,p=e.PRODUCER["commit"],e.PRODUCER["path"]
    if git("show","-s","--format=%P %T",c).decode().strip()!=f"{BASE} {e.PRODUCER['tree']}":
        raise ValueError("unexpected condition producer commit/tree/parent")
    if git("rev-parse",f"{c}:{p}").decode().strip()!=e.PRODUCER["git_blob"]:
        raise ValueError("unexpected producer blob")
    return git("show",f"{c}:{p}")


def expect(test, message):
    if not test:
        raise ValueError(message)


def blocked(expected, call):
    try:
        call()
    except e.Hold as exc:
        expect(str(exc)==expected,f"wrong refusal {exc}; wanted {expected}")
        return str(exc)
    raise ValueError(f"missed refusal {expected}")


class PrefixSpy(io.BytesIO):
    def __init__(self, raw):
        super().__init__(raw)
        self.request_sizes=[]
    def read(self,n=-1):
        self.request_sizes.append(n)
        return super().read(n)


def native_prefix_evidence():
    magic=b"OROMWORLD2"
    synthetic_body=b"simulated 46-byte binary marker never sampled in this control"
    pref={"plain":b"", "space":b" "*25, "bom":b"\xef\xbb\xbf", "mixed":b" \xef\xbb\xbf\n"}
    observations={}
    for name,leading in pref.items():
        data=PrefixSpy(leading+magic+b"x"*36+synthetic_body)
        why=blocked("REAL_OROMWORLD_FORMAT_UNSUPPORTED",lambda:e._bounded_reader(data,e.MAX_BYTES))
        need_max=len(leading)+len(magic)
        expect(data.tell()<=need_max and data.request_sizes[0]==10 and all(n==1 for n in data.request_sizes[1:]),
               "native payload read during magic preflight")
        observations[name]=dict(reason=why,read_bytes=data.tell(),native_body_bytes_read=0,
                                first_read_limit=data.request_sizes[0])
    return observations


def run(repo):
    exact=source_object(repo)
    codec=e.load_codec(exact)
    rows=[codec.module.new_state("fixture:zar","farm_pickup",fuel_ml=30_000),
          codec.module.new_state("fixture:a2","district_minibus",fuel_ml=27_000),
          codec.module.new_state("fixture:kat","rural_hatch")]
    rows[1]["extensions"]={"labels":["lab.no-integration","disjoint"],"comment":"Нусхаи озмоишӣ"}
    ids=[r["vehicle_id"] for r in rows]
    fixture=dict(schema=e.FIXTURE_SCHEMA,origin=e.ORIGIN,dataset_id="fixture:lr122-roundtrip",
                 fixture_revision=3,vehicle_order=ids,records=rows)
    origin=e.digest(fixture)
    def upgrade(f, rev=3, pin=origin):
        return e.migrate_fixture(f,codec,expected_fixture_revision=rev,expected_fixture_sha256=pin)
    first=upgrade(fixture)
    canonical=e.wire(first)
    opened=e.open_envelope(e.decode(canonical),codec,
                           expected_payload_sha256=first["payload_sha256"],expected_storage_revision=0)
    expect(e.wire(opened)==canonical and opened["payload"]["records"]==rows,"genesis not exact")
    a=codec.module.advance(rows[0],
                          dict(sample_id=1,duration_s=600,distance_m=8000,powered_distance_m=8000,
                               engine_on_s=600,load_bp=5500,roughness_bp=2100))["state"]
    b=copy.deepcopy(rows[2]); b["components"]["brakes"]=8050
    edits=[dict(vehicle_id=ids[0],expected_record_sha256=e.digest(rows[0]),replacement=a),
           dict(vehicle_id=ids[2],expected_record_sha256=e.digest(rows[2]),replacement=b)]
    batch=dict(schema=e.BATCH_SCHEMA,origin=e.ORIGIN,dataset_id=fixture["dataset_id"],
               expected_storage_revision=0,expected_payload_sha256=first["payload_sha256"],
               edit_order=[ids[0],ids[2]],edits=edits)
    next_=e.apply_batch(first,batch,codec)
    p1=next_["payload"]
    expect(p1["vehicle_order"]==ids and p1["records"]==[a,rows[1],b] and e.wire(first)==canonical and
           p1["parent_payload_sha256"]==first["payload_sha256"],"transaction was not detached/stable")
    expect(e.wire(e.open_envelope(e.decode(e.wire(next_)),codec))==e.wire(next_),"successor not exact")
    miss=copy.deepcopy(batch)
    del miss["edits"][1]["replacement"]["fuel_ml"]
    conflict=copy.deepcopy(batch)
    conflict["edits"][1]["expected_record_sha256"]="0"*64
    authority=copy.deepcopy(fixture); authority["drivingRights"]=True
    unknown_device=copy.deepcopy(fixture); unknown_device["records"][1]["extensions"]["deviceId"]="A35"
    wrong_schema={**fixture,"schema":"future.unknown"}
    refused={
        "stale_source_fixture_revision":blocked("STALE_OR_WRONG_FIXTURE_REVISION",lambda:upgrade(fixture,rev=4)),
        "unknown_fixture_schema":blocked("UNKNOWN_SCHEMA",lambda:upgrade(wrong_schema)),
        "real_legacy_format_marker":blocked("REAL_OROMWORLD_FORMAT_UNSUPPORTED",lambda:e.decode(b"OROMWORLD2\nfiction only")),
        "invalid_second_edit_releases_no_partial_candidate":blocked("PARTIAL_CONDITION_RECORD_NO_DEFAULTS",
                                                                lambda:e.apply_batch(first,miss,codec)),
        "conflicting_second_edit_digest":blocked("STALE_OR_CONFLICTING_RECORD_PIN",
                                                 lambda:e.apply_batch(first,conflict,codec)),
        "replayed_stale_batch":blocked("STALE_OR_WRONG_ENVELOPE_REVISION",lambda:e.apply_batch(next_,batch,codec)),
        "cannot_retag_stale_hash_only":blocked("STALE_OR_CONFLICTING_PAYLOAD_PIN",
                                              lambda:e.apply_batch(next_,{**batch,"expected_storage_revision":1},codec)),
        "no_driving_rights_inference":blocked("RIGHTS_DEVICE_OR_ACTUAL_SAVE_FIELD_UNSUPPORTED",lambda:upgrade(authority)),
        "no_unknown_device_authority":blocked("RIGHTS_DEVICE_OR_ACTUAL_SAVE_FIELD_UNSUPPORTED",lambda:upgrade(unknown_device)),
    }
    expect(e.wire(first)==canonical,"failed edit changed prior candidate")
    return dict(scope=SCOPE,evidence="synthetic condition storage candidates only",producer=dict(e.PRODUCER),
                producer_parent=BASE,fixture_sha256=origin,vehicle_order=ids,
                initial_revision=0, initial_payload_sha256=first["payload_sha256"],
                revised_revision=1,revised_payload_sha256=next_["payload_sha256"],
                revised_parent_payload_sha256=p1["parent_payload_sha256"],
                initial_canonical_round_trip=True,revised_canonical_round_trip=True,
                unrelated_record_sha256=e.digest(p1["records"][1]),
                unrelated_record_byte_equal=e.wire(p1["records"][1])==e.wire(rows[1]),
                measured_fixture_odometer_m=a["odometer_m"],fuel_before_ml=rows[0]["fuel_ml"],fuel_after_ml=a["fuel_ml"],
                selected_brakes_before=rows[2]["components"]["brakes"],selected_brakes_after=b["components"]["brakes"],
                no_partial_candidate_on_refusal=True,negative_controls=refused,
                protected_native_prefix_probe=native_prefix_evidence(),
                implementation_sha256=hashlib.sha256((ROOT/"prototypes"/"jarvis3"/SCOPE/"condition_envelope.py").read_bytes()).hexdigest(),
                test_sha256=hashlib.sha256((ROOT/"tests"/"jarvis3"/SCOPE/"test_condition_envelope.py").read_bytes()).hexdigest(),
                test_saves_written=0,live_saves_opened=0,stock_runtime_or_native_device_verified=False,driving_rights_inferred=False)


if __name__=="__main__":
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("--producer-git",type=Path,required=True,help="exact read-only object database")
    opts=args.parse_args()
    print(json.dumps(run(opts.producer_git),sort_keys=True,indent=2))
