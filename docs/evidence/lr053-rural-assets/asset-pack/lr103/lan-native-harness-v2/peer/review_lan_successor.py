#!/usr/bin/env python3
"""Compare exact LAN fixture v2 with reviewed v1. No engine, sockets or lease."""
import argparse, ast, hashlib, itertools, json, re
from pathlib import Path
HERE=Path(__file__).resolve().parent
S="qa/lr103_lan_native_fixture.gd"

def need(a,b):
    if not a:raise AssertionError(b)
def sha(b):return hashlib.sha256(b).hexdigest()
def digest(root):
    return {p.relative_to(root).as_posix():sha(p.read_bytes()) for p in root.rglob("*") if p.is_file()}
def functions(text):
    names=list(re.finditer(r"(?m)^func (\w+)\(",text))
    return {m[1]:text[m.start():(names[i+1].start() if i+1<len(names) else len(text))]
            for i,m in enumerate(names)}
def order(src,*needles):
    point=-1
    for q in needles:
        point=src.find(q,point+1);need(point>=0,"missing or out of order: "+q)
def replay_exit_guard(text):
    raw=text.split("\n",1)[1].expandtabs(4)
    raw=re.sub(r"(?m)^([ ]*for \w+): Dictionary",r"\1",raw)
    raw=raw.replace("_cases.size()","len(_cases)").replace("_failures.is_empty()","not _failures").replace("or not not _failures","or _failures")
    raw=re.sub(r"\b(true|false)\b",lambda m:{"true":"True","false":"False"}[m[1]],raw)
    tree=ast.parse("def same_native_exit_guard(_cases,_failures):\n"+raw)
    allow=(ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.If,ast.For,ast.Name,ast.Load,ast.Store,ast.BoolOp,
           ast.Or,ast.Compare,ast.NotEq,ast.Constant,ast.Call,ast.Attribute,ast.Return)
    need(all(isinstance(x,allow) for x in ast.walk(tree)),"unexpected non-scalar exit logic")
    for x in ast.walk(tree):
        if isinstance(x,ast.Attribute):need(x.attr=="get","unexpected case data method")
        if isinstance(x,ast.Call) and isinstance(x.func,ast.Name):need(x.func.id=="len","unexpected method")
    env={"len":len,"__builtins__":{}}
    exec(compile(tree,"exact-successor-exit-scalar","exec"),env)
    n=0
    for size in range(7):
        for bits,fail in itertools.product(itertools.product((False,True),repeat=size),(False,True)):
            case=[{"ok":b} for b in bits]
            need(env["same_native_exit_guard"](case,["diagnostic"] if fail else [])==(size==5 and not fail and all(bits)),
                 "exit predicate no longer exact or defensive")
            n+=1
    return n

def main():
    p=argparse.ArgumentParser();p.add_argument("--old",type=Path,required=True);p.add_argument("--new",type=Path,required=True);a=p.parse_args()
    o=digest(a.old);n=digest(a.new)
    prev=json.loads((HERE/"independent-lan-review.json").read_text())
    need(o==prev["reviewed_files_sha256"] and len(n)==6 and n.keys()==o.keys(),"source freeze allowlist")
    for k,v in {S:"4e1386e661244404d7d279daafa7820f9ffa13b2ce1ac32bc104048640cc92c9",
                "launcher-case.json":"b424068e03bd2777af5fb72fb9c7a92b86bf73070a7db81a7b41f21ea8c3baf8",
                "source-receipt.json":"280522dd66e51dc854dd70a58988ef785f5ef8c86eff7d7b30d7d2ed32d3ab96"}.items():
        need(n[k]==v,"successor freeze hash drift "+k)
    old=json.loads((a.old/"launcher-case.json").read_text())
    new=json.loads((a.new/"launcher-case.json").read_text())
    old["source"]["sealed_files"][S]=new["source"]["sealed_files"][S]
    need(old==new and new["stdout_result_prefix"]=="OROM_LR103_LAN_NATIVE_RESULT_V1" and
         new["outer_timeout_seconds"]==85 and new["inner_budget_ms"]==65000 and new["max_transcript_bytes"]==49152,
         "launcher contract change beyond fixture bytes")
    before=(a.old/S).read_text();after=(a.new/S).read_text()
    need(before.split("\nfunc ",1)[0]==after.split("\nfunc ",1)[0],"prelude/API or pins drift")
    ob,nb=functions(before),functions(after)
    need(set(nb)-set(ob)=={"_all_cases_passed"} and all(name in nb for name in ob),"unexpected source method delta")
    need({name for name in ob if ob[name].rstrip()!=nb[name].rstrip()}=={"_case_ack_interrupt","_run"},"unrelated fixture method changes")
    order(nb["_step"],"await process_frame","for e: Participant in _entries","e.api.poll()")
    order(nb["_new_peer"],"_entries.append(e)","return e")
    order(nb["_case_ack_interrupt"],"var first := group[1]","var delayed := group[2]","original_route_revision",
          "original_transport","delayed.poll_paused = true","start_votes.size()==1","delayed.pending_seen==0",
          "delayed.poll_paused = false","delayed.pending_seen==1","not delayed.lobby._client_ack_sent",
          "host.lobby._lobby.start_votes.size()==1","host.lobby._lobby.start_votes.has(peer_id)",
          "delayed.lobby._enet==null","_phase(delayed,\"offline\")","_ui_route_token==consumed_route",
          "_route_revision==original_route_revision+2","_enet==original_transport","_phase(delayed,\"start_pending\")",
          "var reason :=","await _wait(_phase.bind(host,\"error\")")
    span=nb["_case_ack_interrupt"].split('"second_peer_received_real_prepare"):',1)[1].split("var reason :=",1)[0]
    need("await" not in span and ".poll(" not in span,"extra owner poll could erase causality")
    order(nb["_run"],"_case_end(name,before,result)","_finish(0 if _all_cases_passed() else 1)")
    count=replay_exit_guard(nb["_all_cases_passed"])
    proof=json.loads((a.new/"source-receipt.json").read_text())
    need(proof["candidate_source_sha256"]==n[S] and proof["native_scenarios_observed"]==0
         and not proof["godot_executed"] and not proof["native_launch_requested"],"claimed native without evidence")
    need(digest(a.new)==n and digest(a.old)==o,"mutable freeze")
    print(json.dumps({"verdict":"ACCEPT_EXACT_V2_SOURCE_HARNESS_NATIVE_HELD","reviewed_files_sha256":n,
                      "prior_review_sha256":sha((HERE/"independent-lan-review.json").read_bytes()),
                      "exact_exit_scalar_cases":count,"ack_proof_before_owner_poll":True,
                      "full_fixture_native_source_manifest_ready":False,"native_Godot_ran":False,
                      "network_sockets_opened":False,"native_lease_attested":False,
                      "pending":["complete separately reviewed fixture-manifest tree exact against preimages",
                                 "independent live seat/lease and official executable provenance",
                                 "actual scoped loopback tests and report <=49152 bytes",
                                 "separate real Wi-Fi/gameplay/phone evidence"]},sort_keys=True,indent=2))
if __name__=="__main__":main()
