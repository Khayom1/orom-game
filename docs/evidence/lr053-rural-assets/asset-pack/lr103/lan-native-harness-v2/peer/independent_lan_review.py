#!/usr/bin/env python3
"""LR-103 independent source/policy/API review. No network/Godot execution."""
import argparse, ast, copy, hashlib, itertools, json, re, runpy
from pathlib import Path
HERE=Path(__file__).resolve().parent
SCRIPT="qa/lr103_lan_native_fixture.gd"
GROUP="game/lr099/lan_group_session.gd"
POLICY="game/lr099/lan_lobby_policy.gd"
ID="lan-single-process-full-v1"

def need(a,b):
    if not a:raise AssertionError(b)
def sha(b):return hashlib.sha256(b).hexdigest()
def trid(b):return hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def block(src,name):
    match=re.search(r"(?m)^(?:static )?func "+name+r"\([^\n]*\n((?:(?:[ \t][^\n]+|)\n)+)",src)
    need(match is not None,name);return match[1]
def ahead(s,*a):
    k=-1
    for item in a:
        k=s.find(item,k+1);need(k>=0,item)
def scalar(src):
    env={"__builtins__":{},"int":int,"bool":bool,"str":str,"len":len,"list":list,"mini":min,
         "MAX_REVISION":2147483647,"HOST_PEER_ID":1,"MAX_PLAYERS":4,"MIN_PLAYERS":2,
         "id_valid":lambda n:1<=n<=2147483647,"text_valid":lambda n:n.strip()==n and 0<len(n)<=24}
    names={
      "can_admit":"id","admit":"id,display_name","remove":"id","roster_changed":"","ready":"actor,value,token,membership_epoch",
      "ready_to_start":"","start":"actor,token,membership_epoch,sequence","snapshot":"","ack_start":"actor,token,party,sequence",
      "all_start_acked":"","emission_live":"expected,current","source_start_matches":"snap,token,party,sequence"}
    static={"emission_live","source_start_matches"};fields={"room_id","epoch","revision","phase","members","start_votes","party_changed_after_start"}
    permitted=(ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.Return,ast.Assign,ast.AugAssign,ast.If,ast.For,
                 ast.Expr,ast.Name,ast.Attribute,ast.BoolOp,ast.And,ast.Or,ast.UnaryOp,ast.Not,ast.Constant,ast.Load,
                 ast.Store,ast.Call,ast.Compare,ast.Eq,ast.NotEq,ast.Lt,ast.LtE,ast.Gt,ast.GtE,ast.BinOp,ast.Add,
                 ast.Sub,ast.Subscript,ast.Dict,ast.List)
    class T(ast.NodeTransformer):
        def visit_Name(self,n):
            if n.id in fields or n.id in names.keys()-static:
                return ast.copy_location(ast.Attribute(ast.Name("self",ast.Load()),n.id,n.ctx),n)
            return n
        def visit_Call(self,n):
            n=self.generic_visit(n)
            if isinstance(n.func,ast.Attribute):
                m=n.func.attr;v=n.func.value
                if m=="is_empty":return ast.copy_location(ast.UnaryOp(ast.Not(),v),n)
                if m=="size":return ast.copy_location(ast.Call(ast.Name("len",ast.Load()),[v],[]),n)
                if m=="has":return ast.copy_location(ast.Compare(n.args[0],[ast.In()],[v]),n)
                if m=="keys":return ast.copy_location(ast.Call(ast.Name("list",ast.Load()),[n],[]),n)
                if m=="erase":n.func.attr="pop"
            return n
    class TestRoom:
        def __init__(self):
            self.room_id="ab"*8;self.phase="lobby";self.epoch=1;self.revision=1
            self.members={1:{"name":"Мизбон","ready":False}};self.start_votes={};self.party_changed_after_start=False
    for k,args in names.items():
        text=block(src,k).expandtabs(4)
        text=re.sub(r"(?m)^([ ]*)var (\w+)(?:: \w+)?\s*:?=\s*",r"\1\2 = ",text)
        text=re.sub(r"\b(true|false)\b",lambda m:{"true":"True","false":"False"}[m[1]],text)
        tree=ast.parse("def "+k+"("+ (args if k in static else "self"+(","+args if args else "")) +"):\n"+text)
        need(all(isinstance(x,permitted) for x in ast.walk(tree)),"broad GDScript syntax not authorized")
        for n in ast.walk(tree):
            if isinstance(n,ast.Attribute):
                need(n.attr in {"has","is_empty","sort","keys","get","size","values","clear","append","erase"},"unknown method")
            if isinstance(n,ast.Call) and isinstance(n.func,ast.Name):
                need(n.func.id in set(names)|{"int","bool","str","mini","id_valid","text_valid"},"unsafe expression")
        exec(compile(ast.fix_missing_locations(T().visit(tree)),k,"exec"),env)
        if k not in static:setattr(TestRoom,k,env[k])
    results={}
    for n in (2,3,4):
        w=TestRoom()
        for actor in range(2,n+1):
            need(w.admit(actor,"Меҳмон"),"source positive admit")
        token,epoch=w.room_id,w.epoch
        witness=w.snapshot()
        rows=0
        for actor,party,sign,t in itertools.product(range(1,n+2),(epoch-1,epoch+1),(True,False),(token,"xx"*8)):
            need(not w.ready(actor,sign,t,party) and w.snapshot()==witness,"stale readiness changed cohort")
            rows+=1
        need(all(w.ready(a,True,token,epoch) for a in range(1,n+1)) and w.ready_to_start(),"current readiness")
        seq=w.revision
        need(not w.start(2,token,epoch,seq) and not w.start(1,token,epoch,seq-1),"start fence")
        need(w.start(1,token,epoch,seq) and not w.all_start_acked(),"start without enough ACK")
        for actor,party,rev in itertools.product(range(2,n+2),(epoch-1,epoch+1),(seq,seq+2)):
            need(not w.ack_start(actor,token,party,rev) and not w.start_votes,"bad vote")
            rows+=1
        for i in range(2,n+1):
            need(w.ack_start(i,token,epoch,seq+1) and not w.ack_start(i,token,epoch,seq+1),"one ACK per registered member")
            need(w.all_start_acked()==(i==n),"exact unanimity only")
        need(w.remove(n) and not w.all_start_acked() and not w.ack_start(n,token,epoch,seq+1),"party loss invalidates consent")
        # Rejoin is accepted only in lobby and wipes old epoch's readiness.
        w=TestRoom();w.admit(2,"Меҳмон")
        prior=w.snapshot();w.ready(2,True,prior["room_id"],prior["epoch"])
        need(w.remove(2) and w.admit(2,"Меҳмон"),"same logical member may rejoin prior to play")
        need(w.epoch>prior["epoch"] and not any(r["ready"] for r in w.snapshot()["peers"]) and
             not w.ready(2,True,prior["room_id"],prior["epoch"]),"no old consent after rejoin")
        results[str(n)]={"stale_or_invalid_intent_and_vote_rows":rows,"exact_unanimity_and_rejoin":True}
    expected={"active":True,"transport":10,"generation":1,"route":100,"route_revision":1,"room":"a"*16,"owner":False}
    other={"active":False,"transport":11,"generation":2,"route":101,"route_revision":3,"room":"b"*16,"owner":True}
    masks=0
    for bits in itertools.product((False,True),repeat=len(expected)):
        current={k:(other[k] if m else v) for (k,v),m in zip(expected.items(),bits)}
        need(env["emission_live"](expected,current)==(not any(bits)),"stale emission wrongly live")
        masks+=1
    aba={**expected,"route_revision":3}
    need(not env["emission_live"](expected,aba),"ABA suspended mark accepted")
    return results,masks

def main():
    p=argparse.ArgumentParser()
    for k in ("package","stock","lan","launcher","village_evidence"):
        p.add_argument("--"+k.replace("_","-"),type=Path,required=True)
    a=p.parse_args()
    def snap():return {f.relative_to(a.package).as_posix():sha(f.read_bytes()) for f in sorted(a.package.rglob("*")) if f.is_file()}
    original=snap()
    need(original[SCRIPT]=="d07d1638588b40394e64a6d7c0a8d340da5b123ec0b064e43432e5220367b50d","only exact v1")
    con=json.loads((a.package/"launcher-case.json").read_text())
    public=json.loads((HERE/"public-pins.json").read_text())
    need(con["fixture"]==ID and con["source"]["base_commit"]==public["public_head"] and con["source"]["base_tree"]==public["public_tree"]
         and con["source"]["accepted_lan_commit"]==public["lan_public_head"],"exact published scope")
    fixed={}
    for row in public["files"]:
        path=row["path"];root=a.lan if path.startswith("game/lr099") else a.stock
        val=(root/path).read_bytes()
        sealed=con["source"]["sealed_files"][path]
        need(sha(val)==sealed["sha256"] and len(val)==row["size"]==sealed["bytes"]
             and trid(val)==row["sha"]==sealed["git_blob"] and row["mode"]=="100644","exact pinned dependency drift "+path)
        fixed[path]=val.decode()
    source=(a.package/SCRIPT).read_text()
    fixture_pins=dict(re.findall(r'(?m)^\t"(game/[^"]+)": "([0-9a-f]{64})",$',source))
    need(fixture_pins=={k:sha(v.encode()) for k,v in fixed.items()},"bad boot-time scoped files")
    edges=set()
    for path,body in fixed.items():
        edges.update((path,part) for part in re.findall(r'preload\("res://([^"]+)"\)',body))
        edges.update((path,part) for part in re.findall(r'^extends "res://([^"]+)"',body,re.M))
    need(all(dst in fixed for src,dst in edges),"unsealed dependency")
    lan=fixed[GROUP];engine=a.launcher/"launch_native.py"
    execspace=runpy.run_path(str(engine))
    argv,sec=execspace["native_argv"]("/synthetic-no-binary","/synthetic-no-project",ID)
    need(argv==["/synthetic-no-binary","--headless","--path","/synthetic-no-project","--script","res://"+SCRIPT,"--","full-v1"]
         and sec==con["outer_timeout_seconds"]==85,"fixed launcher protocol")
    need(execspace["ARTIFICIAL_MARKER"]==con["fresh_user_root_marker"] and con["engine_processes"]==1
         and con["interfaces"]==["lo"] and con["allow_egress"] is False,"launcher app/profile bounds")
    needs=json.loads((a.village_evidence).read_text())["presentation_output_blobs"]
    for k in ("game/rural_layout.gd","game/village_layout.gd"):
        need(con["source"]["sealed_files"][k]["git_blob"] not in str(needs[k]),
             "distinct village-rename preimage invalidates the fixture source guard")
    ahead(block(source,"_new_peer"),"root.add_child(e.branch)","SceneMultiplayer.new()","set_multiplayer",
          "e.lobby.storage_path","e.branch.add_child(e.lobby)","e.lobby.multiplayer==e.api","==\"LAN\"")
    ahead(block(source,"_run"),"_guard_source()","load(GROUP_SCRIPT)","multiplayer_poll = false","_case_two()")
    ahead(block(source,"_step"),"await process_frame","if not e.poll_paused","e.api.poll()")
    ahead(block(source,"_case_stale_rejoin"),"old_rate","new_member_resets_old_consent",
          "_group_ready_rpc.rpc_id","stale_ready_observed_on_wire","new_epoch_ready_is_delivered",
          "group_leave()","group_reconnect()","rejoin_keeps_profile")
    ahead(block(lan,"_group_ready_rpc"),"multiplayer.get_remote_sender_id()","_allow(sender, \"lobby_ready\", 100)","_lobby.ready(sender")
    ahead(block(lan,"_group_snapshot_rpc"),"accept_snapshot","_last_manual_room = _session_id",
          "_start_context = mark","_emit_group(\"waiting_for_source_start_votes\")","not _group_live(mark)","_group_start_ack.rpc_id")
    ahead(block(lan,"_group_join"),"_group_generation += 1","_expected_room = expected_room","_last_manual_room = expected_room","multiplayer.multiplayer_peer = _enet")
    need("_last_manual_room" not in block(lan,"leave") and "_group_join(_last_manual_host, _last_manual_port, local_name, _last_manual_room)" in block(lan,"group_reconnect"),"same-room persistence")
    ahead(block(lan,"set_lobby_route_token"),"_ui_route_token = next","_route_revision += 1")
    ahead(block(lan,"group_host"),"set_bind_ip(interface_ip)","create_server(port, MAX_PLAYERS - 1, TRANSPORT_CHANNELS)","if announce")
    ahead(block(lan,"_group_start_ack"),"multiplayer.get_remote_sender_id()","ack_start","all_start_acked()","lobby_start_held.emit")
    ahead(block(lan,"_peer_disconnected"),"\"started\"","source_start_party_lost")
    ahead(block(lan,"_process"),"_start_wait_since > START_VOTE_TIMEOUT_MS","source_start_vote_timeout")
    ahead(block(source,"_case_ack_interrupt"),"delayed.poll_paused = true","start_votes.size()==1","delayed.pending_seen==0",
          "delayed.poll_paused = false","delayed.pending_seen==1","exact_abort_reason_after_partial_ack")
    ack_body=block(source,"_case_ack_interrupt")
    need("_client_ack_sent" not in ack_body and "_route_revision" not in ack_body,"v1 cause not directly guarded")
    need('_finish(0 if _cases.size()==5 and _failures.is_empty() else 1)' in source,"expected v1 exit rule")
    model,masks=scalar(fixed[POLICY])
    need(original==snap(),"author source changed during peer review")
    receipt={"verdict":"HOLD_V1_SOURCE_ONLY_PENDING_SMALL_SUCCESSOR_AND_EXACT_FIXTURE_STAGE",
              "reviewed_files_sha256":original,"public_dependency_count":len(fixed),
              "independent_public_api_sources":len(public["primary_api"]),"sealed_dependency_edges":sorted(edges),
              "actual_source_policy_synthetic_cohort_rows":model,"actual_source_emission_context_truth_table":masks,
              "native_Godot_ran":False,"network_sockets_opened":False,"native_lease_attested":False,
              "fixture_compatible_full_source_tree_staged":False,"not_actual_wire_observation":True,
              "required_v1_1":{
                  "exact_exit0_contract":"Check all five case.ok values as well as size and failure list before returning 0. Shape counterexample: prior four pass, fifth false, no diagnostic strings; existing exit predicate returns 0, despite incomplete transcript. Not claimed reachable in the exact successful current controlled flow.",
                  "immediate_ACK_causality":"After selected peer's actual prepare observer but before next host poll: require exactly one prepare, no ACK marker, same live transport + route token restored + monotonically advanced route_revision by 2 for ABA, or no ENet for leave. Keep real expected host timeout vs party-lost, no held signal/playable authority in both.",
                  "full_manifest_and_admission":"Use a fixture-specific reviewed source tree matching exact public #90 stock and accepted LAN v2; never use the altered village-rename files. Match launcher profile/argv/script and enforce <=49152 bytes at final LAN banner classification (generic launcher stdio cap is larger). Exact source freeze, independently attested lease/official binary, engine run and scoped receipt all remain separate."
              }}
    print(json.dumps(receipt,ensure_ascii=False,sort_keys=True,indent=2))
if __name__=="__main__":main()
