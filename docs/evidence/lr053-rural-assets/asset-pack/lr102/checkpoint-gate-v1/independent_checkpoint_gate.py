#!/usr/bin/env python3
"""Independent LR-102 source-only check. No author code, engine, or real saves."""
from __future__ import annotations

import argparse
import ast
import hashlib
import itertools
import json
import re
import sys
import textwrap
from collections import Counter
from pathlib import Path
from types import SimpleNamespace

HEAD="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
STOCK_BLOB="18066e9479863defd7d6a8700a25ba9ec8f45153"
STOCK_SHA="4bccf272b1a3bea2b40e0cee00a00019d6815b88b7610f69716a004f2aafabeb"
POLICY_NAMES=(
    "canonical","intent_path_valid","may_start_continue","may_read_disk","memory_role",
    "may_queue_or_apply","may_admit","may_save_disk","may_resume_player","role_revokes_startup",
)


def require(seen, why):
    if not seen:
        raise ValueError(why)


def sha(payload):
    return hashlib.sha256(payload).hexdigest()


def git_blob(payload):
    return hashlib.sha1(f"blob {len(payload)}\0".encode()+payload).hexdigest()


def patch_stock(before, patch):
    """Exact line-number, bytes and range replay; no subprocess or Git mutation."""
    rows=patch.splitlines(keepends=True)
    require(rows[:2]==["--- a/game/world_save.gd\n","+++ b/game/world_save.gd\n"],"unexpected path or publication surface")
    before=before.splitlines(keepends=True)
    out=[]
    source=0
    idx=2
    hunks=0
    while idx<len(rows):
        match=re.fullmatch(r"@@ -(\d+),(\d+) \+(\d+),(\d+) @@(?: [^\n]*)?\n",rows[idx])
        require(match is not None,"unexpected hunk header")
        old,old_n,new,new_n=map(int,match.groups())
        idx+=1;hunks+=1
        start=old-1
        require(source<=start<=len(before) and old_n>0 and new_n>0,"hunk overlaps or drops source")
        out.extend(before[source:start])
        require(len(out)==new-1,"wrong target line range")
        old_used=new_used=0
        while idx<len(rows) and rows[idx][0] in " +-":
            row=rows[idx]
            idx+=1
            marker,content=row[0],row[1:]
            if marker!="+":
                require(start+old_used<len(before) and content==before[start+old_used],"bad preimage/context")
                old_used+=1
            if marker!="-":
                out.append(content);new_used+=1
        require((old_used,new_used)==(old_n,new_n),"hunk body/count mismatch")
        source=start+old_used
    require(hunks==9,"truncated patch")
    return "".join(out+before[source:])


def functions(code):
    headers=list(re.finditer(r"^(?:static )?func (\w+)\(([^)\n]*)\)[^\n]*:\n",code,re.M))
    result={}
    for i,m in enumerate(headers):
        end=headers[i+1].start() if i+1<len(headers) else len(code)
        body=code[m.end():end]
        lines=[]
        for row in body.splitlines():
            if row and not row.startswith("\t"):
                if row.startswith("#"):
                    continue
                break
            if row.strip() and not row.lstrip().startswith("#"):
                lines.append(row[1:])
        require(m.group(1) not in result,"duplicate GDScript function")
        result[m.group(1)]=(m.group(2),"\n".join(lines))
    return result


def semantic(input_text,names,*,env=None):
    """Narrow Python AST for actual pure GDScript branches, not copied policy."""
    fun=functions(input_text)
    constants=dict(re.findall(r'^const ([A-Z_]+) := "([^"]*)"$',input_text,re.M))
    scope={"__builtins__":{},"range":range,**constants,**(env or {})}
    base_ast={
        ast.Module, ast.FunctionDef, ast.arguments, ast.arg, ast.If, ast.For, ast.Call, ast.Compare,ast.Eq, ast.NotEq,
        ast.Is,ast.Return,ast.Name,ast.Constant,ast.Load,ast.Store,ast.BoolOp,ast.And,ast.Or,ast.UnaryOp,ast.Not,
        ast.BinOp,ast.Mod,ast.Assign,ast.Attribute
    }
    for name in names:
        params,body=fun[name]
        body=body.replace("null","None").replace("true","True").replace("false","False")
        if " = " in body and name=="prepare_managed_start":
            for field in ("_boot_phase","game","enabled","_boot_intent","_boot_path","path"):
                body=re.sub(r"(?<![\w.])"+field+r"(?![\w.])","state."+field,body) if field!="path" else "\n".join(
                    row if not row.startswith("path =") else "state."+row for row in body.splitlines())
        args=", ".join(p.split(":")[0].strip() for p in params.split(",") if p.strip())
        ascii_code="def "+name+"("+args+"):\n"+textwrap.indent(body.expandtabs(4),"    ")
        tree=ast.parse(ascii_code)
        allowed_names=set(scope)|set(args.split(", "))|{"index"}
        allowed_attributes={"LEGACY","REJECTED","ARMED","HELD","ADMITTED","_boot_phase","_boot_intent",
                            "_boot_path","path","game","enabled","intent_path_valid"}
        require(all(type(n) in base_ast and (not isinstance(n,ast.Name) or n.id in allowed_names) and
            (not isinstance(n,ast.Attribute) or n.attr in allowed_attributes) for n in ast.walk(tree)),"unreviewed source operation in "+name)
        exec(compile(tree,"source-"+name,"exec"),scope)
    return scope


def independent_policy(src,world):
    funcs=semantic(src,POLICY_NAMES)
    phases=("legacy","rejected","armed","held","decoding","applying","restored","admitted","blocked","unknown","")
    intents=("new","continue","lan_guest","lan_host","other","")
    roles=("offline","hosting","connecting","connected","error","failed","", "other")
    canonical_paths={"user://OROM-world-v2.save",*(f"user://OROM-world-v2-slot-{i:02d}.save" for i in range(1,9))}
    candidates=sorted(canonical_paths)+["","OROM-world-v2.save","user://../OROM-world-v2.save","USER://OROM-world-v2.save",
            "user:///OROM-world-v2.save","user://OROM-world-v2-slot-00.save","user://OROM-world-v2-slot-09.save",
            "user://orom-world-v2.save","user://OROM-world-v2.save.bak","user://OROM-world-v2-slot-9.save"]
    counts=Counter()
    def outcome(name,expected,*values):
        got=funcs[name](*values)
        require(type(got) is bool and got==expected,"policy decision mismatch "+name+" "+str(values))
        counts[name]+=1
    for candidate in candidates:
        outcome("canonical",candidate in canonical_paths,candidate)
        for intent in intents:
            outcome("intent_path_valid",
                    (candidate in canonical_paths if intent in ("new","continue") else
                     candidate=="" if intent in ("lan_guest","lan_host") else False),intent,candidate)
    for role in roles:
        outcome("memory_role",role in {"offline","error","hosting"},role)
    for phase, intent, role, locked, matches in itertools.product(phases,intents,roles,(True,False),(True,False)):
        matched_boot=(intent=="continue" and role=="offline" and locked and matches)
        memory=matches and role in {"offline","error","hosting"}
        outcome("may_read_disk",phase=="legacy" or (phase=="decoding" and matched_boot),phase,intent,role,locked,matches)
        outcome("may_save_disk",phase=="legacy" or (phase=="admitted" and matches and role in {"offline","hosting"}),phase,role,matches)
        outcome("may_resume_player",phase=="legacy" or (phase=="admitted" and role in {"offline","error","hosting"}),phase,role)
        outcome("role_revokes_startup",phase in {"held","decoding","applying","restored"} and intent in {"new","continue"} and role!="offline",phase,intent,role)
        for slot in ("checkpoint","preserve","unreadable","empty","CHECKPOINT",""):
            outcome("may_start_continue",phase=="held" and matched_boot and slot=="checkpoint",phase,intent,role,locked,matches,slot)
        for queue in (False,True):
            outcome("may_queue_or_apply",phase=="legacy" or (phase=="admitted" and memory)
                    or (matched_boot and (phase,queue) in {("decoding",True),("applying",False)}),
                    phase,intent,role,locked,matches,queue)
        for pending in (False,True):
            for witness in ("place_once","checkpoint_restored","", "fixture", "PLACED"):
                allowed=role=="offline" and locked and matches and not pending and (phase,intent,witness) in {
                    ("held","new","place_once"),("restored","continue","checkpoint_restored")}
                outcome("may_admit",allowed,phase,intent,role,locked,matches,pending,witness)
    prep=[]
    def run_prepare(kind, where, initial, gm, parent, inside, ready, expected):
        state=SimpleNamespace(_boot_phase=initial,game=gm,enabled=True,_boot_intent="",_boot_path="",path="stock")
        env={"state":state,"Boot":SimpleNamespace(LEGACY="legacy",REJECTED="rejected",ARMED="armed",
            intent_path_valid=funcs["intent_path_valid"]),"get_parent":lambda:parent,
             "is_inside_tree":lambda:inside,"is_node_ready":lambda:ready}
        own=semantic(world,["prepare_managed_start"],env=env)
        verdict=own["prepare_managed_start"](kind,where)
        actual=(verdict,state._boot_phase,state.enabled,state.path)
        require(actual==expected,"opt-in preparation leaked authority: "+str(actual)+" vs "+str(expected))
        prep.append({"input":[kind,where,initial,gm is not None,parent is not None,inside,ready],"result":list(actual)})
    path=next(iter(sorted(canonical_paths)))
    run_prepare("continue",path,"legacy",None,None,False,False,(True,"armed",False,path))
    run_prepare("new",path,"legacy",None,None,False,False,(True,"armed",False,path))
    run_prepare("lan_guest","","legacy",None,None,False,False,(True,"armed",False,""))
    run_prepare("new","../unbound","legacy",None,None,False,False,(False,"rejected",False,"stock"))
    run_prepare("continue",path,"legacy",None,object(),False,False,(False,"rejected",False,"stock"))
    run_prepare("continue",path,"legacy",None,None,True,False,(False,"rejected",False,"stock"))
    run_prepare("continue",path,"legacy",None,None,False,True,(False,"rejected",False,"stock"))
    run_prepare("continue",path,"legacy",object(),object(),True,True,(False,"legacy",True,"stock"))
    run_prepare("continue",path,"armed",None,None,False,False,(False,"armed",True,"stock"))
    return counts,prep


def first_in_order(body, anchors):
    cursor=-1
    for term in anchors:
        cursor=body.find(term,cursor+1)
        require(cursor!=-1,"missing/reordered checkpoint guard: "+term)


def structural_independence(before,after):
    base=functions(before); world=functions(after)
    unchanged=[item for item in base if base[item]==world.get(item)]
    stock_exact={"_unsupported","capture_state","_valid","_vertex_change","_ridge_change","_queue_ridge_stops","_stop_footprints",
                 "_clear_of","_migrate_pose","_buffer_at","_migrate_ridge","write_file","read_file","diagnostics"}
    require(stock_exact <= set(unchanged),"stock v2 payload/restore/capture functions modified")
    trimmed={
        "setup":"game=owner_game", "_load_checkpoint":"var primary:=FileAccess.file_exists(path)",
        "_notification":"if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST] and enabled:save_now()",
        "save_now":"if not _disk_error.is_empty():last_error=_disk_error;return ERR_UNAVAILABLE",
        "_process":"if not _pending.is_empty():\n\tvar locations:Array[Vector3]=[_pending.player.position]",
    }
    for fn,start in trimmed.items():
        require(world[fn][1][world[fn][1].index(start):]==base[fn][1], "stock function's default tail changed: "+fn)
    owned="_session_changed"
    old_head=base[owned][1].split("\n",1)[0]
    old_tail="if remote and not _remote:"
    require(world[owned][1].split("\n",1)[0]==old_head and world[owned][1][world[owned][1].index(old_tail):]==base[owned][1].split("\n",1)[1],
            "legacy offline/guest behavior changed")
    for tag,before_cut,after_cut in [
        ("restore_state","if not _valid(value):last_error=","_pending=value.duplicate(true)"),
    ]:
        v=world[tag][1]
        require(v[v.index(before_cut):].split("\n",2)[:2]==base[tag][1].split("\n",2)[:2]
                and v[v.index(after_cut):]==base[tag][1][base[tag][1].index(after_cut):],
                "hold protection changed underlying v2 logic")
    abort=world["_abort_restore"][1]
    require(abort.split("\nif _boot_phase",1)[0]+"\ngame.player.enabled=true"==base["_abort_restore"][1],"legacy abort path changed")
    finish=world["_finish_restore"][1]
    legacy=finish[finish.index("var value:=_pending"):].split("\nif _boot_phase == Boot.APPLYING",1)[0]
    replaced='game.player.reset_motion()\nif _boot_phase == Boot.LEGACY or Boot.may_resume_player(_boot_phase, _managed_role()):\n\tgame.player.enabled=true'
    require(legacy.count(replaced)==1 and legacy.replace(replaced,"game.player.reset_motion();game.player.enabled=true")==base["_finish_restore"][1],
            "legacy restore changed beyond conditional movement release")
    checks={
        "setup":("if _boot_phase != Boot.LEGACY","_setup_managed(owner_game)","\treturn","_load_checkpoint()"),
        "_setup_managed":("_boot_phase != Boot.ARMED","enabled = false","_boot_phase = Boot.REJECTED","_lock_managed_start_movement()",
                          "if game.inspection or game.smoke_test or game.android_test:","status_changed.connect","_boot_phase = Boot.HELD"),
        "start_managed_continue":("Boot.may_start_continue","_boot_phase = Boot.DECODING","_load_checkpoint()",
                                  "if _boot_phase != Boot.DECODING:","if _pending.is_empty():","_block_managed_start","_boot_phase = Boot.APPLYING"),
        "_load_checkpoint":("Boot.may_read_disk","\treturn","FileAccess.file_exists","read_file"),
        "restore_state":("Boot.may_queue_or_apply","_valid(value)","game.products.prepare_world_restore()","_lock_managed_start_movement()",
                         "Boot.may_queue_or_apply","_pending=value.duplicate(true)"),
        "_process":("Boot.role_revokes_startup","_block_managed_start","_boot_phase == Boot.APPLYING","_managed_start_locked()",
                    "elif _boot_phase != Boot.ADMITTED:","Boot.memory_role", "if not _pending.is_empty():","game.world_stream.is_area_ready",
                    "_finish_restore()","_abort_restore("),
        "_finish_restore":("Boot.may_queue_or_apply","_migrate_ridge(value)","_abort_restore","game.player.global_position",
                           "Boot.may_resume_player","game.player.enabled=true","game.rural_world.receive_state","game.life.dialogue.restore",
                           "_lock_managed_start_movement","_boot_phase = Boot.RESTORED"),
        "_block_managed_start":("_boot_phase = Boot.BLOCKED","enabled = false","_discard_revoked_restore","_lock_managed_start_movement"),
        "_abort_restore":("_restore_blocked=true","_pending={}","_block_managed_start(reason)","Boot.may_resume_player","game.player.enabled=true"),
        "admit_managed_solo":("Boot.may_admit","_boot_phase = Boot.ADMITTED","enabled = _disk_error.is_empty() and not _restore_blocked"),
        "_session_changed":("if _boot_phase != Boot.ADMITTED","Boot.role_revokes_startup","_block_managed_start","return",
                            "if remote and not _pending.is_empty():","_discard_revoked_restore","_offline={}","restore_state(_offline)"),
        "save_now":("Boot.may_save_disk","ERR_UNAVAILABLE","not enabled or _remote or _restore_blocked","capture_state()","write_file(path"),
        "_notification":("Boot.may_save_disk","return","NOTIFICATION_APPLICATION_PAUSED","save_now()"),
    }
    for fn,anchors in checks.items():
        first_in_order(world[fn][1],anchors)
    require("game.player.enabled=true" not in world["admit_managed_solo"][1] and
            not any(x in world["_setup_managed"][1] for x in ("FileAccess","_load_checkpoint","read_file","write_file")),
            "startup setup opens input or disk")
    require(world["read_file"][1].count('decode_var(0,false)')==1 and
            world["write_file"][1].count('read_file(destination+".tmp")')==1,
            "serialization bypass")
    require('\"world_quarantine_occupied\"' in world["_load_checkpoint"][1] and
            'enabled = _disk_error.is_empty() and not _restore_blocked' in world["admit_managed_solo"][1],
            "read-only occupied quarantine was lost")
    return {"unchanged_stock_functions":sorted(unchanged),"projected_unchanged_legacy_bodies":sorted(set(trimmed)|{owned,"_abort_restore","_finish_restore","restore_state"}),
            "dependent_guards":list(checks)}



def actual_flow(policy,world):
    """Transpile the precise frozen gate methods; stock native effects mocked."""
    funcs=functions(world)
    scope=semantic(policy,POLICY_NAMES)
    Boot=SimpleNamespace(**{k:v for k,v in scope.items() if k!="__builtins__" and k!="range"})
    scenarios={}
    fields=("enabled","game","_boot_phase","_boot_intent","_boot_path","path","_disk_error","_pending","_restore_blocked",
            "_elapsed","_remote","_offline","_loading_backup","last_error","_pending_stops")
    methods=("_setup_managed","setup","start_managed_continue","admit_managed_solo","_notification",
              "_session_changed","_block_managed_start","_discard_revoked_restore")
    class Box(dict):
        def is_empty(self):return not self
    class Text(str):
        def is_empty(self):return not self
    allowed_ast={ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.Assign,ast.If,ast.Return,ast.Call,ast.Name,ast.Constant,
                 ast.Load,ast.Store,ast.Attribute,ast.Compare,ast.Eq,ast.NotEq,ast.Is,ast.In,ast.UnaryOp,ast.Not,
                 ast.And,ast.Or,ast.BoolOp,ast.Expr,ast.List,ast.Dict,ast.IfExp}
    def build(intent="continue", role="offline", mode="valid", phase=None):
        observed=Counter()
        cur=SimpleNamespace(_boot_phase=phase or "armed",_boot_intent=intent,
            _boot_path="" if intent.startswith("lan_") else "user://OROM-world-v2-slot-01.save",
            enabled=False, game=None, _disk_error=Text(),_pending=Box(),_restore_blocked=False,
            _elapsed=0.0,_remote=False,_offline=Box(),_loading_backup=False,last_error="",_pending_stops=Box())
        cur.path=cur._boot_path
        own=SimpleNamespace(inspection=False,smoke_test=False,android_test=False,call_deferred=lambda *a:observed.update(["subtitle"]),
            player=SimpleNamespace(enabled=True),controls=SimpleNamespace(enabled=True),
            products=SimpleNamespace(lan=SimpleNamespace(state=role,status_changed=SimpleNamespace(connect=lambda _fn:observed.update(["signal"])))))
        def load_mock():
            observed.update(["load"])
            if mode in ("valid","quarantine"):
                cur._pending=Box({"player":"synthetic"})
            elif mode=="corrupt":
                cur._disk_error=Text("no_valid_world_checkpoint")
            if mode=="quarantine":
                cur._disk_error=Text("world_quarantine_occupied")
        def lock_mock():
            observed.update(["lock"])
            own.player.enabled=False;own.controls.enabled=False
        def capture_mock():
            observed.update(["capture"]);return Box({"player":"legacy_offline_fixture"})
        def apply_mock(memory):
            require(memory=={"player":"legacy_offline_fixture"},"wrong captured fixture")
            observed.update(["memory_restore"])
            return True
        env={"__builtins__":{},"cx":cur,"Boot":Boot,"get_parent":lambda:own,"is_instance_valid":lambda x:x is not None,
             "_managed_bound":lambda:cur.game is own,"_managed_role":lambda:own.products.lan.state,
             "_managed_path_matches":lambda:cur.path==cur._boot_path and Boot.canonical(cur._boot_path),
             "_managed_start_locked":lambda:not cur.enabled and not own.player.enabled and not own.controls.enabled,
             "_load_checkpoint":load_mock,"_lock_managed_start_movement":lock_mock,
             "capture_state":capture_mock,"restore_state":apply_mock,"save_now":lambda:observed.update(["save"]),
             "NOTIFICATION_APPLICATION_PAUSED":1,"NOTIFICATION_WM_CLOSE_REQUEST":2}
        for fn in methods:
            params,body=funcs[fn]
            body=re.sub(r"\bvar (\w+)\s*:?=",r"\1 =",body)
            body=re.sub(r"\b(true|false|null)\b",lambda m:{"true":"True","false":"False","null":"None"}[m.group()],body)
            for field in fields:
                body=re.sub(r"(?<![\w.])"+re.escape(field)+r"(?!\w)","cx."+field,body)
            body=body.replace("is_instance_valid(cx.game.products)","is_instance_valid(cx.game.products)")
            args=", ".join(v.split(":")[0].strip() for v in params.split(",") if v.strip())
            tree=ast.parse("def "+fn+"("+args+"):\n"+textwrap.indent(body.expandtabs(4),"    "))
            names=set(env)|set(methods)|set(args.split(", "))|{"remote","role","message"}
            attrs=set(fields)|{"ARMED","REJECTED","HELD","BLOCKED","LEGACY","ADMITTED","APPLYING","DECODING","RESTORED",
                   "products","lan","status_changed","connect","inspection","smoke_test","android_test","is_empty","call_deferred",
                   "role_revokes_startup","may_start_continue","may_admit","may_save_disk","clear"}
            bad=[ast.dump(n) for n in ast.walk(tree) if not (type(n) in allowed_ast and
                (not isinstance(n,ast.Name) or n.id in names) and (not isinstance(n,ast.Attribute) or n.attr in attrs))]
            require(not bad,"unsupported flow scalar operation "+fn+" "+str(bad))
            exec(compile(tree,"mock-flow-"+fn,"exec"),env)
        return cur,own,observed,env
    for tag in ("valid","corrupt","missing","quarantine","revoked","guest","host","rejected_late","stock_opt_out"):
        intent={"guest":"lan_guest","host":"lan_host"}.get(tag,"continue")
        state,owner,calls,flow=build(intent=intent,mode=tag,
               phase={"rejected_late":"rejected","stock_opt_out":"legacy"}.get(tag))
        flow["setup"](owner)
        if tag=="stock_opt_out":
            require(state.enabled and calls["load"]==1 and owner.player.enabled,"stock opt-out not preserved")
        elif tag=="rejected_late":
            require(not state.enabled and calls["load"]==0 and state._boot_phase=="rejected","late attach setup leaked disk")
        else:
            require(state._boot_phase=="held" and not state.enabled and not owner.player.enabled and not owner.controls.enabled
                    and calls["load"]==0,"managed setup opens disk/movement")
            flow["_notification"](1);flow["_notification"](2)
            require(calls["save"]==0,"held notifications wrote")
            require(not flow["start_managed_continue"]("not-selected","checkpoint"),"wrong selected slot accepted")
            require(calls["load"]==0,"wrong scope read disk")
            started=flow["start_managed_continue"](state.path,"checkpoint")
            if tag in ("guest","host"):
                require(not started and state._boot_phase=="held" and calls["load"]==0,"slotless LAN entered disk reader")
            elif tag in ("missing","corrupt","revoked"):
                require(not started and state._boot_phase=="blocked" and not owner.player.enabled and not state.enabled
                        and calls["load"]==1,"missing/corrupt checkpoint did not hold")
            else:
                require(started and state._boot_phase=="applying" and calls["load"]==1,"valid explicit Continue not queued")
                require(not flow["admit_managed_solo"](state.path,"checkpoint_restored"),"applying unready admitted")
                # This is a synthetic ordinary-restore completion witness; the
                # original native world/terrain phase was not run.
                state._boot_phase="restored";state._pending=Box()
                require(flow["admit_managed_solo"](state.path,"checkpoint_restored"),"explicit post-restore admission denied")
                require(state.enabled==(tag=="valid") and not owner.player.enabled and not owner.controls.enabled,
                        "admission leaked input or enabled quarantined writes")
                flow["_notification"](1)
                require(calls["save"]==(tag=="valid"),"only ordinary writer was authorized")
                owner.products.lan.state="connecting"
                flow["_session_changed"]("connecting","")
                flow["_notification"](1)
                require(calls["save"]==(tag=="valid") and calls["capture"]==1,"guest notification wrote or lost offline capture")
                owner.products.lan.state="error"
                flow["_session_changed"]("error","")
                flow["_notification"](2)
                require(calls["memory_restore"]==1 and calls["save"]==(tag=="valid"),"lost guest state did not use memory-only restore")
        scenarios[tag]={"phase":state._boot_phase,"writer_enabled":state.enabled,"modeled_calls":dict(calls)}
    state,owner,calls,flow=build()
    flow["setup"](owner)
    require(flow["start_managed_continue"](state.path,"checkpoint"),"role-change precondition")
    owner.products.lan.state="connected"
    flow["_session_changed"]("connected","")
    require(state._boot_phase=="blocked" and not state.enabled and not state._pending and not owner.player.enabled
            and not owner.controls.enabled,"guest role during pending restore did not revoke")
    scenarios["guest_during_apply"]={"phase":state._boot_phase,"writer_enabled":state.enabled,"modeled_calls":dict(calls)}
    return scenarios

def exact_adjacent(candidate,stock):
    pins={
        "game/world_save.gd":"18066e9479863defd7d6a8700a25ba9ec8f45153",
        "game/main.gd":"19cb08a8cc8efce90be8ea46e725f059da5745bc",
        "game/product_world.gd":"49a3e0b3a8fb4f23fc14817459cea8d159ff931c",
        "game/player.gd":"2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
        "game/touch_controls.gd":"5c6ca5d191e9beb952beb38660edcbf90ff2a78e",
        "game/lan_session.gd":"dbe83464b08577d99fc98d26fded8a4f2b3e10b2",
        "qa/world_save_test.gd":"de3940d4d14543ff39c28009b36bd951dd1136fc",
        "qa/world_save_session_test.gd":"ccbdefef283f7db3cedd07fc2a79f3bd79434f72",
        "qa/ridge_save_test.gd":"655ae19c7a764bcb28033e7b12092dfa03e50296",
    }
    claimed=json.loads((candidate/"handoff/source-pins.json").read_bytes())
    require(claimed["public_historical_head"]==HEAD and claimed["public_historical_tree"]==TREE
            and claimed["is_current_or_private_receipt"] is False and
            set(pins)=={n["path"] for n in claimed["files"]},"wrong source inventory")
    allowed={}
    for row in claimed["files"]:
        path=row["path"]
        data=(stock/path).read_bytes()
        require(row["blob"]==pins[path]==git_blob(data) and row["bytes"]==len(data) and row["mode"]=="100644",
                "wrong exact source at "+path)
        allowed[path]=data.decode("utf-8")
    require("world_save=WorldSave.new();world_save.name=\"WorldCheckpoint\";add_child(world_save);world_save.setup(self)" in allowed["game/main.gd"]
            and "controls.enabled=not settings_panel.visible" in allowed["game/main.gd"]
            and "player.enabled=not settings_panel.visible" in allowed["game/main.gd"]
            and "game.player.enabled = available and seat<0 and not focus" in allowed["game/product_world.gd"]
            and "game.controls.enabled = available" in allowed["game/product_world.gd"]
            and "var enabled := true" in allowed["game/touch_controls.gd"],"actual outer input writer no longer pinned")
    contract=json.loads((candidate/"handoff/contract.json").read_bytes())
    require(contract["phase"]=="isolated_source_native_hold" and contract["native"] is False
            and contract["ci_pr_apk"] is False and contract["scene_or_live_write"] is False and
            contract["native_fixture"]["executed"] is False,"source evidence claims unobserved integration")
    return pins


def run(candidate,stock):
    adj=exact_adjacent(candidate,stock)
    blob=(stock/"game/world_save.gd").read_bytes()
    require(git_blob(blob)==STOCK_BLOB and sha(blob)==STOCK_SHA,"stock checkpoint preimage differs")
    patch=(candidate/"handoff/world-save-held.patch").read_bytes()
    require(sha(patch)=="ed1fa7c4d7521af1e5f2fabdaa4e2f7441b72754c1b464d3e435e2e7eb5996c7","different frozen checkpoint patch")
    world=patch_stock(blob.decode("utf-8"),patch.decode("utf-8"))
    policy=(candidate/"game/managed_checkpoint_policy.gd").read_text()
    structure=structural_independence(blob.decode("utf-8"),world)
    decisions,prepare=independent_policy(policy,world)
    flows=actual_flow(policy,world)
    negatives={}
    for key,callback in [
        ("wrong_patch_file",lambda:patch_stock(blob.decode("utf-8"),patch.decode("utf-8").replace("b/game/world_save.gd","b/game/main.gd",1))),
        ("same_path_different_stock",lambda:patch_stock(blob.decode("utf-8").replace("const MAGIC", "const SHIFT"),patch.decode("utf-8"))),
        ("rewind_legacy_decode_object",lambda:structural_independence(blob.decode("utf-8"),world.replace("decode_var(0,false)","decode_var(0,true)"))),
        ("ungated_checkpoint_read",lambda:structural_independence(blob.decode("utf-8"),world.replace("not Boot.may_read_disk","Boot.may_continue_without_guard",1))),
        ("post_abort_input_enabled",lambda:structural_independence(blob.decode("utf-8"),world.replace("\t\t_block_managed_start(reason)\n\telif _boot_phase", "\t\tgame.player.enabled=true\n\telif _boot_phase",1))),
        ("bad_pending_authority",lambda:structural_independence(blob.decode("utf-8"),world.replace("not Boot.memory_role(_managed_role())","false",1))),
        ("admitted_to_write_as_guest",lambda:independent_policy(policy.replace('role == "offline" or role == "hosting"))','role == "offline" or role == "connected"))'),world)),
        ("early_attach_leaks_legacy",lambda:independent_policy(policy,world.replace(
           'if get_parent() != null or is_inside_tree() or is_node_ready():\n\t\treturn false', 'if get_parent() != null or is_inside_tree() or is_node_ready():\n\t\t_boot_phase = Boot.LEGACY\n\t\tenabled = true\n\t\treturn false',1))),
    ]:
        try:
            callback()
        except ValueError as ex: negatives[key]=str(ex)
        else: raise ValueError("negative accepted: "+key)
    return {"status":"PASS_INDEPENDENT_ISOLATED_CHECKPOINT_GATE_NATIVE_HOLD","historical_source":{"head":HEAD,"tree":TREE,
      "stock_git_blob":STOCK_BLOB,"stock_sha256":STOCK_SHA},"candidate":{"patch_sha256":sha(patch),
      "generated_world_save_sha256":sha(world.encode("utf-8")),"policy_sha256":sha(policy.encode("utf-8"))},
      "exact_related_stock_blobs":adj,
      "source":structure,"policy_cases":dict(decisions),"total_policy_cases":sum(decisions.values()),"actual_prepare_cases":prepare,"actual_scalar_flow_with_native_effect_shims":flows,
      "negative_controls":negatives,"native":"HOLD all native compile/mount/test, roles, genuine checkpoint I/O and integration",
      "residual_owner_gates":["current J1 code and writer/engine lease unknown","externally authorized same-ticket selected metadata and living/household sidecars locked",
      "Main and ProductWorld need their own input arbiter","native ground remains validated by ordinary restore loop only",
      "no direct static IO outside owned checkpoint route admitted","legacy host/guest recovery actual INTEGRATION hold"]}


if __name__=="__main__":
    ap=argparse.ArgumentParser()
    ap.add_argument("--candidate",type=Path,required=True)
    ap.add_argument("--stock",type=Path,required=True)
    ns=ap.parse_args()
    try:
        print(json.dumps(run(ns.candidate,ns.stock),sort_keys=True,indent=2))
    except (OSError,ValueError,SyntaxError) as ex:
        sys.exit("HOLD: "+str(ex))
