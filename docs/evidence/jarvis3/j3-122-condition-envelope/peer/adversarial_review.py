#!/usr/bin/env python3
"""Independent, disposable synthetic storage review. Never open an actual save."""
from __future__ import annotations
import argparse
import copy
import hashlib
from contextlib import redirect_stderr
import importlib.util
import io
import json
from pathlib import Path
import subprocess
import sys
import stat
from types import SimpleNamespace
from unittest.mock import patch

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
PRODUCER="d1b37f195c881225d904aa9166df660dc6d450f8"
WORLD="game/world_save.gd"


def check(ok,error):
    if not ok:
        raise RuntimeError(error)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def review(repo,source):
    def git(*args):
        return subprocess.run(("git","--no-replace-objects","--git-dir",str(repo),*args),
                              check=True,capture_output=True).stdout
    reviewed=source.read_bytes()
    spec=importlib.util.spec_from_file_location("j3_peer_envelope",source)
    e=importlib.util.module_from_spec(spec); sys.modules[spec.name]=e
    spec.loader.exec_module(e)
    record=git("cat-file","blob",PRODUCER+":"+e.PRODUCER["path"])
    check(git("rev-parse",PRODUCER+"^").decode().strip()==BASE,"wrong producer parent")
    check(git("rev-parse",PRODUCER+"^{tree}").decode().strip()==e.PRODUCER["tree"],"wrong producer tree")
    check(git("rev-parse",PRODUCER+":"+e.PRODUCER["path"]).decode().strip()==e.PRODUCER["git_blob"],
          "wrong producer blob")
    codec=e.load_codec(record)
    source_model=codec.module

    ids=["fixture:z9","fixture:A1","fixture:a1"]
    rows=[source_model.new_state(vid,"farm_pickup",fuel_ml=34_000+i) for i,vid in enumerate(ids)]
    fixture={"schema":e.FIXTURE_SCHEMA,"origin":e.ORIGIN,"dataset_id":"fixture:review",
             "fixture_revision":7,"vehicle_order":ids,"records":rows}
    env=e.migrate_fixture(fixture,codec,expected_fixture_revision=7,expected_fixture_sha256=e.digest(fixture))
    fp=e.wire(fixture); ep=e.wire(env)

    def make_edit(i,metres):
        old=rows[i]
        advanced=source_model.advance(old,{"sample_id":1,"duration_s":30,"distance_m":metres,
           "powered_distance_m":metres,"load_bp":3400,"engine_on_s":30,"roughness_bp":1100})["state"]
        return {"vehicle_id":old["vehicle_id"],"expected_record_sha256":e.digest(old),"replacement":advanced}

    a,b=make_edit(0,220),make_edit(2,180)
    base={"schema":e.BATCH_SCHEMA,"origin":e.ORIGIN,"dataset_id":fixture["dataset_id"],
          "expected_storage_revision":0,"expected_payload_sha256":env["payload_sha256"],
          "edit_order":[ids[0],ids[2]],"edits":[a,b]}
    bp=e.wire(base)
    first=e.apply_batch(env,base,codec)
    changed, untouched, changed2=first["payload"]["records"]
    check([changed["vehicle_id"],untouched["vehicle_id"],changed2["vehicle_id"]]==ids,"changed order")
    check(e.wire(untouched)==e.wire(rows[1]),"changed untouched record")
    check(e.wire(e.apply_batch(env,e.decode(bp),codec))==e.wire(first),"nondeterministic pure replay")
    check(first["payload"]["parent_payload_sha256"]==env["payload_sha256"],"parent not bound")

    holds={}
    def hold(name,want,func):
        try:
            func()
        except e.Hold as err:
            code=str(err); holds[name]=code
            check(code==want,f"{name} expected {want}; got {code}")
        else: raise RuntimeError("accepted forbidden candidate: "+name)
        check(e.wire(env)==ep and e.wire(fixture)==fp and e.wire(base)==bp,"partial input mutation: "+name)

    clipped=copy.deepcopy(base)
    clipped["edits"][1]["replacement"].pop("fuel_remainder")
    hold("valid_first_partial_second","PARTIAL_CONDITION_RECORD_NO_DEFAULTS",lambda:e.apply_batch(env,clipped,codec))

    same_id=copy.deepcopy(base)
    same_id["edits"][1]=same_id["edits"][0]
    hold("same_id_second_position","EDIT_ORDER_OR_ID_CONFLICT",lambda:e.apply_batch(env,same_id,codec))

    wrong_replacement=copy.deepcopy(base)
    wrong_replacement["edits"][1]["replacement"]["vehicle_id"]=ids[1]
    hold("case_lookalike_replacement","REPLACEMENT_ID_CONFLICT",lambda:e.apply_batch(env,wrong_replacement,codec))

    reversed_batch=copy.deepcopy(base)
    reversed_batch["edit_order"].reverse()
    reversed_batch["edits"].reverse()
    hold("reverse_declared_order","TRANSACTION_ORDER_OR_ID_CONFLICT",lambda:e.apply_batch(env,reversed_batch,codec))

    retag=copy.deepcopy(base)
    retag["expected_storage_revision"]=1; retag["expected_payload_sha256"]=first["payload_sha256"]
    hold("retag_old_edit_to_fresh_store","STALE_OR_CONFLICTING_RECORD_PIN",lambda:e.apply_batch(first,retag,codec))

    wrong_dataset=copy.deepcopy(base)
    wrong_dataset["dataset_id"]="fixture:review2"
    hold("same_ids_other_dataset","DATASET_CONFLICT",lambda:e.apply_batch(env,wrong_dataset,codec))

    clone=copy.deepcopy(env)
    clone["payload"]["schema"]="orom.synthetic-condition-envelope/2"
    clone=e.seal(clone["payload"])
    hold("future_resealed_store","UNKNOWN_SCHEMA",lambda:e.open_envelope(clone,codec))

    unknown=copy.deepcopy(base)
    unknown["edits"][1]["replacement"]["schema_version"]=2
    hold("unrecognized_replacement_schema","UNKNOWN_CONDITION_SCHEMA",lambda:e.apply_batch(env,unknown,codec))

    duplicate=copy.deepcopy(fixture)
    duplicate["vehicle_order"][2]=ids[1]
    duplicate["records"][2]=copy.deepcopy(rows[1])
    hold("duplicate_accurate_source_pin","DUPLICATE_VEHICLE_ID",lambda:e.migrate_fixture(
        duplicate,codec,expected_fixture_revision=7,expected_fixture_sha256=e.digest(duplicate)))

    native_source=git("cat-file","blob",BASE+":"+WORLD)
    check(b'const MAGIC:="OROMWORLD2"' in native_source and
          b"get_buffer(32);var payload:=file.get_buffer(length)" in native_source,
          "stock header proof changed, no assumption allowed")
    # Make a fake byte layout with a sentinel immediately after the actual
    # 10 magic + 4 size + 32 digest fields. No real payload is known or opened.
    body=b"FAKE-PAYLOAD-NOT-A-SAVE"
    fake=b"OROMWORLD2"+len(body).to_bytes(4,"little")+bytes(32)+body+bytes(2048)
    class Reader(io.BytesIO):
        def __init__(self,v,limit=None,pad=0):
            super().__init__(v); self.operations=[]; self.limit=limit; self.pad=pad
        def fileno(self):
            return 123
        def read(self,n=-1):
            offset=self.tell()
            take=n if self.limit is None else min(n if n>=0 else self.limit,self.limit)
            b=super().read(take)
            self.operations.append({"offset":offset,"requested_bytes":n,"read_bytes":len(b),
                                    "fake_payload_read":offset+len(b)>46+self.pad
                                        and offset<46+self.pad+len(body)})
            return b
    def sniff(phase,limit=None,prefix=b"",mode_role=None):
        captured=Reader(prefix+fake,limit,len(prefix))
        report={}
        with (patch.object(e.os,"open",return_value=123) as opening,
              patch.object(e.os,"fdopen",return_value=captured) as descriptor,
              patch.object(e.os,"fstat",return_value=SimpleNamespace(st_mode=stat.S_IFREG))):
            try:
                if mode_role:
                    err=io.StringIO()
                    with redirect_stderr(err):
                        rc=e.main(["--condition-module","synthetic-header-spy","verify-synthetic",
                                   "not-a-file","--expected-revision","0","--expected-sha256","0"*64])
                    report["exit_code"]=rc
                    report["hold"]=json.loads(err.getvalue())["reason"]
                else:
                    e.load("synthetic-header-spy")
                    report["hold"]=None
            except e.Hold as h:
                report["hold"]=str(h)
        report["reads"]=captured.operations
        report["unbuffered_path_open_requested"]=descriptor.call_args.kwargs.get("buffering")==0
        report["no_follow_requested"]=bool(opening.call_args.args[1]&e.os.O_NOFOLLOW)
        report["phase"]=phase
        return report
    native=sniff("protected fixture path")
    short=sniff("protected regular file simulated short reads",limit=3)
    padded=sniff("protected whitespace and BOM",prefix=bytes((32,32,239,187,191,32)))
    producer_path=sniff("condition module public CLI argument",mode_role=True)
    check(producer_path["exit_code"]==2,"native input producer path not rejected by CLI")
    check(digest(source.read_bytes())==digest(reviewed),"producer edited mid-review")
    return {"source_sha256":digest(reviewed),"actual_condition_source_sha256":digest(record),
            "controls":holds,"order":ids,"detached_repeat_and_current_pin_conflict":True,
            "untouched_record_sha256":e.digest(untouched),"native_header_source_sha256":digest(native_source),
                        "native_format_fixture_probe":native,"short_input_path_probe":short,
            "padding_path_probe":padded,"separate_producer_path_probe":producer_path,
            "verdict":("PASS_SYNTHETIC_HEADER_ONLY" if all(
                       x["hold"]=="REAL_OROMWORLD_FORMAT_UNSUPPORTED"
                       and x["unbuffered_path_open_requested"] and x["no_follow_requested"]
                       and not any(y["fake_payload_read"] for y in x["reads"])
                       for x in (native,short,padded,producer_path))
                       and [y["requested_bytes"] for y in native["reads"]]==[10]
                       else "HOLD_NATIVE_BODY_READ_OR_MISSING_GUARD"), "real_saves_opened":0}


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--git-dir",type=Path,required=True)
    cli.add_argument("--envelope-source",type=Path,required=True)
    ns=cli.parse_args()
    print(json.dumps(review(ns.git_dir.resolve(),ns.envelope_source.resolve()),sort_keys=True,indent=2))
