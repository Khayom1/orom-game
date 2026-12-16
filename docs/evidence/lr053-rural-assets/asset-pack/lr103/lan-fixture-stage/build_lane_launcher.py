#!/usr/bin/env python3
"""Derive a LAN-only bounded launcher without mutating the accepted Native Seat v1."""
import argparse, difflib, hashlib, json, sys
from pathlib import Path

PREIMAGE="c719fe3375353e70403ff65d0fc3f676e6de717f6baf82dea83c3f5ab7740974"
MANIFEST="2eb73a47fd5d6bdd783334b348abec77d86b323d148f5be424fa895fa119d46f"
LOCAL_COMMIT="5cc25ae3aea04a16fddec53878b2c5537bad31b3"
TREE="2f480c7eec4ff8a9703393e8fa7fda92741e0969"
CASE="lan-single-process-full-v1"

GATE='''LAN_ASSEMBLY_MANIFEST_SHA = "@@MANIFEST@@"
LAN_ASSEMBLY_LOCAL_COMMIT = "@@COMMIT@@"
LAN_ASSEMBLY_TREE = "@@TREE@@"
LAN_ONLY_CASE = "lan-single-process-full-v1"
LAN_STDIO_MAX = 49152
LAN_RESULT_PREFIX = "OROM_LR103_LAN_NATIVE_RESULT_V1 "
LAN_RESULT_CASES = ("two_unanimous_held", "three_stale_revision_rejoin", "four_fifth_refused",
                    "partial_ack_then_disconnect", "partial_ack_route_aba_timeout")
'''.replace("@@MANIFEST@@",MANIFEST).replace("@@COMMIT@@",LOCAL_COMMIT).replace("@@TREE@@",TREE)

FUNCTIONS='''def require_this_lan_stage(o):
    need(o["fixture"] == LAN_ONLY_CASE and o["source_manifest_sha256"] == LAN_ASSEMBLY_MANIFEST_SHA,
         "LAN successor requires this one exact independent fixture project/manifest")


def bounded_lan_chunk(out,data,used):
    need(type(used) is int and 0 <= used <= LAN_STDIO_MAX, "LAN bounded capture state invalid")
    left = LAN_STDIO_MAX - used
    # The retained transcript can never exceed the classifier limit even if
    # the authorized child writes faster than the monitoring loop.
    out.write(data[:left])
    need(len(data) <= left, "LAN native transcript exceeded exactly 49152 bytes")
    return used + len(data)


def bounded_lan_child(argv,log,env,cwd,deadline):
    with regular_output(log) as out:
        with subprocess.Popen(argv,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                              env=env,cwd=cwd,start_new_session=True) as p:
            fd = p.stdout.fileno()
            os.set_blocking(fd,False)
            used = 0
            start = time.monotonic()
            try:
                with selectors.DefaultSelector() as waiting:
                    waiting.register(fd,selectors.EVENT_READ)
                    while waiting.get_map() or p.poll() is None:
                        left = deadline - (time.monotonic() - start)
                        need(left > 0, "only authorized LAN child reached its deadline")
                        if not waiting.get_map():
                            time.sleep(min(left,0.025))
                            continue
                        for key,_ in waiting.select(min(0.1,left)):
                            try:
                                chunk = os.read(key.fd,min(65536,LAN_STDIO_MAX-used+1))
                            except BlockingIOError:
                                continue
                            if not chunk:
                                waiting.unregister(key.fd)
                            else:
                                used = bounded_lan_chunk(out,chunk,used)
                out.flush()
                return p.returncode
            except BaseException:
                # Never signal an unrelated process: this is only the newly
                # launched, still-running session leader in the attested seat.
                if p.poll() is None:
                    os.killpg(p.pid,signal.SIGKILL)
                    p.wait()
                raise


def inspect_lan_transcript(raw):
    need(type(raw) is bytes and 0 < len(raw) <= LAN_STDIO_MAX, "bounded LAN transcript required")
    lines = raw.decode("utf-8",errors="strict").splitlines()
    matches = [line[len(LAN_RESULT_PREFIX):] for line in lines if line.startswith(LAN_RESULT_PREFIX)]
    need(len(matches) == 1, "exactly one LAN result banner")
    def pairs(items):
        result = {}
        for k,v in items:
            need(k not in result,"duplicate LAN result field")
            result[k]=v
        return result
    def bad(value):
        raise Hold("nonfinite LAN result")
    x=json.loads(matches[0],object_pairs_hook=pairs,parse_constant=bad)
    exact_shape(x,{"schema","fixture","base","lobby_release","source_guarded","scope","engine_processes",
                   "device_count","cases","failures","gameplay_verified","physical_device_verified","external_network"})
    need(x["schema"]=="orom.lr103.lan-loopback-result/1" and x["fixture"]==LAN_ONLY_CASE and
         x["base"]==CANDIDATE and x["lobby_release"]=="8ed819de6afc63da540a7e416cab421b20fa8bd9" and
         x["scope"]=="single_process_real_loopback","LAN result semantic identity mismatch")
    need(type(x["engine_processes"]) is int and x["engine_processes"]==1 and type(x["device_count"]) is int
         and x["device_count"]==0 and all(x[k] is False for k in
             ("gameplay_verified","physical_device_verified","external_network")),"LAN transcript overclaim")
    need(x["source_guarded"] is True and x["failures"]==[] and isinstance(x["cases"],list)
         and len(x["cases"])==len(LAN_RESULT_CASES),"bounded transcript is incomplete or reports failures")
    for case,wanted in zip(x["cases"],LAN_RESULT_CASES):
        exact_shape(case,{"id","ok"})
        need(case["id"]==wanted and case["ok"] is True,"ordered successful LAN cases required")
    return {"reported_cases":list(LAN_RESULT_CASES),"transcript_bytes":len(raw),"native_claim_scope":"one_process_private_loopback_only",
            "device_or_gameplay_approval":False}
'''

def assemble(raw):
    if hashlib.sha256(raw).hexdigest()!=PREIMAGE:raise ValueError("native launcher v1 preimage changed; reconcile separately")
    out=raw.decode("utf-8")
    def replace(a,b):
        nonlocal out
        if out.count(a)!=1:raise ValueError("one exact native-launcher patch context required: "+a[:140])
        out=out.replace(a,b,1)
    replace('import argparse, contextlib, datetime as dt, fcntl, hashlib, json, os, platform, re, secrets, shutil, signal,',
            'import argparse, contextlib, datetime as dt, fcntl, hashlib, json, os, platform, re, secrets, selectors, shutil, signal,')
    replace('HELD_DRAWS=("private_J1_state","physical_A35","LAN_multi_client","APK_CI_PR_release")\n',
            'HELD_DRAWS=("private_J1_state","physical_A35","real_Wi-Fi_and_devices","gameplay","APK_CI_PR_release")\n'+GATE)
    replace('def actual_run(root,lease_pin):\n',FUNCTIONS+'\n\ndef actual_run(root,lease_pin):\n')
    replace('    o=parse_lease(lease_raw,lease_pin,current_utc(),host,root,m,shared)\n    source=load_manifest(',
            '    o=parse_lease(lease_raw,lease_pin,current_utc(),host,root,m,shared)\n    require_this_lan_stage(o)\n    source=load_manifest(')
    replace('    required_space=4*1024**3\n','''    need(source["commit"]==LAN_ASSEMBLY_LOCAL_COMMIT and source["tracked_tree"]==LAN_ASSEMBLY_TREE
         and len(source["tracked"])==816 and not source["hydrated"] and source["hydration_approval_sha256"] is None,
         "LAN standalone stage tree or exact source-only asset inventory changed")
    required_space=4*1024**3
''')
    replace('            rc=child(argv,run/"fixture.log",env,work,min(seconds,remaining()))\n',
            '''            rc=bounded_lan_child(argv,run/"fixture.log",env,work,min(seconds,remaining()))
            raw_lan = (run/"fixture.log").read_bytes()
            need(len(raw_lan) <= LAN_STDIO_MAX, "captured LAN transcript exceeded hard bound")
            lan_report = inspect_lan_transcript(raw_lan) if rc == 0 else None
''')
    replace('                     "fixture_log_sha256":sha((run/"fixture.log").read_bytes()),\n',
            '''                     "fixture_log_sha256":sha(raw_lan),"lan_report":lan_report,
                     "source_admission":"exact_local_LAN_fixture_source_manifest_only",
''')
    return out

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--preflight",type=Path,required=True)
    p.add_argument("--emit",choices=("source","patch"),default="patch")
    a=p.parse_args()
    try:
        old=a.preflight.read_bytes()
        out=assemble(old)
        if a.emit=="source":sys.stdout.write(out)
        else:
            sys.stdout.write("".join(difflib.unified_diff(old.decode().splitlines(True),out.splitlines(True),
                      "a/launch_native.py","b/launch_exact_lan.py")))
        return 0
    except (OSError,ValueError) as exc:
        print("HOLD:",exc,file=sys.stderr);return 2
if __name__=="__main__":sys.exit(main())
