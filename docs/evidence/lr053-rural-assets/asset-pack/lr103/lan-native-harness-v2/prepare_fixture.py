#!/usr/bin/env python3
"""Verify or stage fixed LR103 fixture inputs. Does not invoke Godot, use sockets, or grant a lease."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import sys

ROOT=Path(__file__).resolve().parent
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
BASE_TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
RELEASE="8ed819de6afc63da540a7e416cab421b20fa8bd9"
PREFIX="docs/evidence/lr053-rural-assets/asset-pack/lr102/lan-lobby-v2/"
SCRIPT="qa/lr103_lan_native_fixture.gd"
FIXTURE="lan-single-process-full-v1"
RESULT="OROM_LR103_LAN_NATIVE_RESULT_V1 "
CASES=("two_unanimous_held","three_stale_revision_rejoin","four_fifth_refused",
       "partial_ack_then_disconnect","partial_ack_route_aba_timeout")
METHODS={
    "game/lan_session.gd":("from_public_90",47267,"dbe83464b08577d99fc98d26fded8a4f2b3e10b2",
        "acdc80e81e65ab1c29f8165fd4f6d51b57650984b707b241a540a5c8b522a0d1"),
    "game/rural_layout.gd":("from_public_90",21327,"9365c7a890a4db64a0b497e1300f4cdf64c15c48",
        "f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9"),
    "game/shore.gd":("from_public_90",6154,"a3f31b3894e33cc4dcda07df1443c02481444b8b",
        "56ba88eaa2a106af18b1810e0207807dc58512fa4ebf579ca6c022f8f117b1bb"),
    "game/village_layout.gd":("from_public_90",1747,"51d23fb132b98c6f70a0fb399bcb321d4ed03a45",
        "6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce"),
    "game/lr099/lan_beacon.gd":("from_lan_acceptance",5647,"ce7ecb965967d4a7d5b9c5f9c5337caceb30b463",
        "9110a82c3ce82ac3b874d45d5e7ccf358f67f59d297d2d0e39fd3b66b22fda32"),
    "game/lr099/lan_group_session.gd":("from_lan_acceptance",22642,"4d484ee88ebb160256625dde44cc3e9b4db800da",
        "2ed9bea347e782d2489d6d66cb9dd627f957f2bc290fa1b0ec66267242192a27"),
    "game/lr099/lan_lobby_policy.gd":("from_lan_acceptance",7562,"61016a867ceecfedef190f944a4a1f78c403a4be",
        "284d61d6e85075838ab82825f9e486eff3cc55b3d14ac09073da20f4842e17fa"),
}
PROJECT_REQUIREMENTS={
    "application/run/main_scene":"",
    "debug/file_logging/enable_file_logging":False,
    "debug/file_logging/enable_file_logging.pc":False,
}


def need(ok,why):
    if not ok:
        raise ValueError(why)


def fp(raw):
    return [len(raw),hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest(),
            hashlib.sha256(raw).hexdigest()]


def quiet_json(raw):
    def unique(rows):
        parsed={}
        for k,v in rows:
            need(k not in parsed,"duplicate evidence field")
            parsed[k]=v
        return parsed
    return json.loads(raw,object_pairs_hook=unique,
                      parse_constant=lambda x: (_ for _ in ()).throw(ValueError("nonfinite evidence number")))


def canon(data):
    return (json.dumps(data,ensure_ascii=False,sort_keys=True,indent=2)+"\n").encode()


def safe_file(root,name,limit):
    file=root/name
    need(file.resolve(strict=True)==file and file.is_file() and file.stat().st_size<=limit,
         "wrong or substituted file: "+name)
    return file.read_bytes()


def dependencies(stock,lan):
    roots={"from_public_90":stock.resolve(strict=True),"from_lan_acceptance":lan.resolve(strict=True)}
    need(roots["from_public_90"]!=roots["from_lan_acceptance"],"stock and published cuts cannot mix")
    out={}
    for name,(origin,n,git,sha) in METHODS.items():
        buf=safe_file(roots[origin],name,n)
        need(fp(buf)==[n,git,sha],"exact input refused: "+name)
        out[name]=buf
    return out


def fixture_receipt(inputs,source):
    return {
        "base_commit":BASE,"base_tree":BASE_TREE,"accepted_lan_commit":RELEASE,"accepted_lan_prefix":PREFIX,
        "sealed_files":{r:{"bytes":v[0],"git_blob":v[1],"sha256":v[2]}
                        for r,v in sorted((k,fp(b)) for k,b in {**inputs,SCRIPT:source}.items())},
    }


def delegated_manifest(receipt):
    return {
        "schema":"orom.lr103.shared-native-launcher-case/1","fixture":FIXTURE,
        "authority":"existing LR103 checkpoint-native exclusive launcher only",
        "readiness":"SOURCE_ONLY_NATIVE_NOT_RUN",
        "source":receipt,"engine_processes":1,"scenario_max_loopback_contexts":5,
        "argv_script":SCRIPT,"user_arguments":["full-v1"],"outer_timeout_seconds":85,"inner_budget_ms":65000,
        "interfaces":["lo"],"allow_egress":False,"allow_external_targets":False,"allow_wifi_or_broadcast":False,
        "allow_existing_user_data":False,"allow_engine_download":False,"allow_main_scene":False,
        "return_codes":{"0":"complete engine fixture report, still requires corroborating matched launcher receipt",
                        "1":"fixture failure","2":"launcher/source guard refusal"},
        "runtime_environment":{"OROM_LR103_NATIVE_FIXTURE":FIXTURE,
            "OROM_CHECKPOINT_NATIVE_FIXTURE_HOME":"launcher-private exact Godot app user data directory",
            "OROM_CHECKPOINT_NATIVE_FIXTURE_NONCE":"launcher-owned marker; never log"},
        "fresh_user_root_marker":".orom-checkpoint-native-exclusive-fixture",
        "project_overrides":PROJECT_REQUIREMENTS,
        "case_order":list(CASES),"stdout_result_prefix":RESULT.strip(),"max_transcript_bytes":49152,
    }


def private_child(path):
    dest=Path(os.path.abspath(path))
    root=dest.parent
    need(root.is_dir() and root.resolve(strict=True)==root and root.is_relative_to(Path("/tmp"))
         and root.stat().st_uid==os.geteuid() and root.stat().st_mode&0o777==0o700
         and not any(root.iterdir()) and not dest.exists(),"fresh child of private empty /tmp root required")
    need(not any((p/".git").exists() or (p/"project.godot").exists() for p in (root,*root.parents)),
         "no source or live project staging")
    return dest


def stage(dest,inputs,source,receipt,manifest):
    out=private_child(dest)
    for name,buf in {**inputs,SCRIPT:source,"SOURCE-ONLY-INPUTS.json":canon(receipt),
                     "DELEGATED-LAUNCHER-CONTRACT.json":canon(manifest)}.items():
        f=out/name
        f.parent.mkdir(parents=True,mode=0o700,exist_ok=True)
        with f.open("xb") as h:
            h.write(buf)
    # No project.godot, executable or app user root is created.
    return out


def unauthenticated_report(raw):
    need(type(raw) is bytes and 0<len(raw)<=49152,"bounded transcript required")
    lines=raw.decode("utf-8",errors="strict").splitlines()
    row=[line[len(RESULT):] for line in lines if line.startswith(RESULT)]
    need(len(row)==1,"exactly one result banner")
    x=quiet_json(row[0])
    keys={"schema","fixture","base","lobby_release","source_guarded","scope","engine_processes","device_count",
          "cases","failures","gameplay_verified","physical_device_verified","external_network"}
    need(type(x) is dict and set(x)==keys,"result shape")
    need(x["schema"]=="orom.lr103.lan-loopback-result/1" and x["fixture"]==FIXTURE and x["base"]==BASE
         and x["lobby_release"]==RELEASE and x["scope"]=="single_process_real_loopback","result release identity")
    need(type(x["engine_processes"]) is int and x["engine_processes"]==1 and type(x["device_count"]) is int
         and x["device_count"]==0 and all(x[k] is False for k in ("gameplay_verified","physical_device_verified","external_network")),
         "result scope overclaim")
    need(type(x["source_guarded"]) is bool and type(x["failures"]) is list and len(x["failures"])<=120
         and all(type(e) is str and 1<=len(e)<=96 for e in x["failures"]),"invalid failure classification")
    cases=x["cases"]
    need(type(cases) is list and len(cases)<=len(CASES),"case extent")
    for i,v in enumerate(cases):
        need(type(v) is dict and set(v)=={"id","ok"} and v["id"]==CASES[i] and type(v["ok"]) is bool
             and (i==len(cases)-1 or v["ok"] is True),"invalid case progression")
    if not x["source_guarded"]:
        need(not cases and x["failures"]==["launcher_or_source_guard_refused"],"unguarded result cannot report cases")
    complete=x["source_guarded"] and not x["failures"] and len(cases)==len(CASES) and all(v["ok"] for v in cases)
    need(complete or bool(x["failures"]) or bool(cases and cases[-1]["ok"] is False),"empty unexplained fixture result")
    return {"reported_complete":complete,
            "observed_cases":len(cases),"native_acceptance":False,"launcher_receipt_required":True}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest="command",required=True)
    for mode in ("audit","stage"):
        v=sub.add_parser(mode)
        v.add_argument("--stock",type=Path,required=True)
        v.add_argument("--lan",type=Path,required=True)
        if mode=="stage":
            v.add_argument("--output",type=Path,required=True)
    v=sub.add_parser("classify-untrusted-report")
    v.add_argument("transcript",type=Path)
    a=p.parse_args()
    if a.command=="classify-untrusted-report":
        t=Path(os.path.abspath(a.transcript))
        sys.stdout.buffer.write(canon(unauthenticated_report(safe_file(t.parent,t.name,49152))))
        return
    src=safe_file(ROOT,SCRIPT,32768)
    inputs=dependencies(a.stock,a.lan)
    r=fixture_receipt(inputs,src)
    d=delegated_manifest(r)
    need(d==quiet_json((ROOT/"launcher-case.json").read_bytes()),"frozen launcher manifest drift")
    if a.command=="stage":
        stage(a.output,inputs,src,r,d)
    sys.stdout.buffer.write(canon({"fixture":FIXTURE,"validated_input_blobs":len(inputs),
        "staged_source_only":a.command=="stage","engine_started":False,"native_acceptance":False}))


if __name__=="__main__":
    main()
