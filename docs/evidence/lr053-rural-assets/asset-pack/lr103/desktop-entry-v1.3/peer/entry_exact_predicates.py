#!/usr/bin/env python3
"""Evaluate exact small router/lease source callbacks against local fake objects."""
import ast
import re
from types import SimpleNamespace

ALLOWED_NODES=(ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.If,ast.Return,ast.Assign,
    ast.AugAssign,ast.Name,ast.Load,ast.Store,ast.BoolOp,ast.Compare,ast.UnaryOp,ast.Or,ast.And,
    ast.Not,ast.NotEq,ast.Eq,ast.In,ast.NotIn,ast.Call,ast.Attribute,ast.IfExp,ast.Constant,
    ast.IsNot,ast.Is,ast.Expr,ast.List,ast.Dict,ast.Subscript,ast.BinOp,ast.Add,ast.Sub,ast.Gt,ast.Lt,
    ast.GtE,ast.LtE)
ALLOWED_FIELDS={"call_deferred","set_input_as_handled","guard_live_read_only_entry","echo","pressed","keycode",
    "push_input","schema","source_head","root_id","profile_scope","native_validated","retained_households",
    "relationship","slot","checkpoint_name","checkpoint_sha256","native_receipt","trim_prefix","get",
    "is_empty","has_focus","current_scene","is_inside_tree","is_queued_for_deletion","gui_disable_input","instantiate","get_script","resource_path","set_fixture_namespace","free","has_method","call","left","get_ref","record","get_parent",
    "handle_input_locally","cancel_startup_input","get_children","root","paused","size","alive"}

class Scope(SimpleNamespace):
    def get(self,name,default=None): return getattr(self,name,default)

class Key(Scope): pass
class Pointer(Scope): pass
class Array(list):
    def size(self): return len(self)

def method(src,name):
    m=re.search(r"(?ms)^func\s+"+re.escape(name)+r"\(.*?(?=^func |\Z)",src)
    if not m: raise ValueError("missing exact method "+name)
    return m[0]

def compile_method(source,name,environment):
    exact=method(source,name)
    head,body=exact.rstrip().split("\n",1)
    args=re.search(r"\(([^)]*)\)",head)[1]
    args=", ".join(x.split(":",1)[0].strip() for x in args.split(",") if x)
    lines=["def invoke("+args+"):"]
    assigned=set()
    for line in body.splitlines():
        if not line.strip() or line.lstrip().startswith("#"): continue
        line=re.sub(r'^(\t+)var\s+([A-Za-z_][A-Za-z0-9_]*)(?:\s*:\s*[A-Za-z_][A-Za-z0-9_]*(?:\[[A-Za-z_][A-Za-z0-9_]*\])?\s*=|\s*:=|\s*=)',r'\1\2 =',line)
        line=re.sub(r'([A-Za-z_][A-Za-z0-9_.]*) is (bool|String)\b',
                    lambda m: 'type('+m[1]+') is '+('bool' if m[2]=='bool' else 'str'),line)
        line=re.sub(r'(\w+) is (InputEvent\w+|Control|RefCounted|SceneTree)',r'type(\1) is \2',line)
        match=re.match(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*(?:=(?!=)|[+-]=)',line)
        if match and match[1] in environment: assigned.add(match[1])
        lines.append(line)
    tree=ast.parse("\n".join(lines)+"\n")
    for n in ast.walk(tree):
        if not isinstance(n,ALLOWED_NODES):
            raise ValueError("unsupported "+name+" source expression: "+type(n).__name__)
        if isinstance(n,ast.Attribute) and n.attr not in ALLOWED_FIELDS:
            raise ValueError("unexpected "+name+" field: "+n.attr)
        if isinstance(n,ast.Call):
            if isinstance(n.func,ast.Name) and n.func.id not in environment:
                raise ValueError("unapproved "+name+" callable: "+n.func.id)
            if not isinstance(n.func,(ast.Name,ast.Attribute)):
                raise ValueError("noncanonical call in "+name)
    if assigned:
        lines.insert(1,"\tglobal "+", ".join(sorted(assigned)))
    return compile("\n".join(lines)+"\n","<exact "+name+" GDScript predicate subset>","exec")

def run_method(source,name,args,env):
    env={"__builtins__":{},"type":type,"bool":bool,"str":str,"int":int,
         "true":True,"false":False,"null":None}|env
    exec(compile_method(source,name,env),env,env)
    return env["invoke"](*args)

def v1_cases(entry,lease):
    records={}
    for phase in ("closed","menu","requested","mounting","held","pairing","admitted","closing"):
        calls=[]
        e={"NOTIFICATION_APPLICATION_PAUSED":4,"NOTIFICATION_APPLICATION_FOCUS_OUT":5,"NOTIFICATION_WM_CLOSE_REQUEST":6,
           "_phase":phase,"_stop_now":lambda _msg,reopen:calls.append(("revoke",reopen)),
           "get_tree":lambda:Scope(call_deferred=lambda op:calls.append(("deferred",op)))}
        run_method(entry,"_notification",(5,),e)
        records[phase]=calls==[("revoke",False)]
    record={"root_id":"a"*32,"profile_scope":"b"*32,"lease_id":"c"*32,"epoch":"2",
            "candidate_commit":"d"*40,"candidate_manifest_sha256":"e"*64}
    proof=Scope(schema="orom.lr103.prevalidated-desktop-fixture/1",source_head="HEAD",
           root_id=record["root_id"],profile_scope=record["profile_scope"],slot="02",
           checkpoint_name="OROM-world-v2-slot-02.save",checkpoint_sha256="f"*64,native_receipt="0"*64,
           native_validated=True,retained_households=True,relationship="none_proven")
    def source_status():
        env={"CONTINUE_KEYS":list(vars(proof)),"BASE_HEAD":"HEAD","record":Scope(**record),
             "keys_match":lambda obj,names:set(vars(obj))==set(names),
             "slot_path":lambda x:Scope(is_empty=lambda:x!="02",trim_prefix=lambda _: "OROM-world-v2-slot-02.save"),
             "hex_value":lambda value,lo,hi:isinstance(value,str) and lo<=len(value)<=hi and not (set(value)-set("0123456789abcdef"))}
        return run_method(lease,"_compatible_continue",(proof,),env)
    a=source_status()
    record.update({"lease_id":"2"*32,"epoch":"3","candidate_commit":"1"*40,"candidate_manifest_sha256":"8"*64})
    b=source_status()
    if records["requested"] or not records["mounting"] or not records["held"] or not (a and b):
        raise ValueError("known exact v1 gaps do not reproduce")
    return {"focus_loss_revokes_by_phase":records,
       "syntactically_typed_unbacked_native_receipt_accepted":a,
       "same_proof_after_distinct_lease_epoch_and_candidate":b,
       "no_runtime_or_live_storage":True}

def input_cases(src, extras=None):
    outcomes={}
    for label,phase,forward,receiver,binding,world_guard,inside,event in (
        ("lobby_raw","menu",False,True,True,True,False,Pointer()),
        ("requested_raw","requested",False,True,True,True,False,Pointer()),
        ("mounting_raw","mounting",False,True,True,True,False,Pointer()),
        ("held_raw","held",False,True,True,True,False,Pointer()),
        ("pairing_tail","pairing",False,True,True,True,False,Pointer()),
        ("closing_tail","closing",False,True,True,True,False,Pointer()),
        ("admitted_barrier","admitted",False,True,True,True,False,Pointer()),
        ("reentrant","admitted",True,True,True,True,True,Pointer()),
        ("invalid_runtime","admitted",True,True,False,True,False,Pointer()),
        ("no_receiver","admitted",True,False,True,True,False,Pointer()),
        ("receiver_revoked","admitted",True,True,True,False,False,Pointer()),
        ("keyboard_echo","admitted",True,True,True,True,False,Key(echo=True,keycode=1,pressed=True)),
        ("back_edge","admitted",True,True,True,True,False,Key(echo=False,keycode=9,pressed=True)),
        ("fresh_key","admitted",True,True,True,True,False,Key(echo=False,keycode=1,pressed=True)),
        ("fresh_pointer","admitted",True,True,True,True,False,Pointer()),
    ):
        calls=[]
        context={"_phase":phase,"_forward":forward,"_inside_forward":inside,
             "_receiver":Scope(guard_live_read_only_entry=lambda:world_guard) if receiver else None,
             "_runtime_binding_valid":lambda:binding,"_stop_now":lambda _message,reopen:calls.append("park_and_reopen" if reopen else "park"),
             "get_viewport":lambda:Scope(set_input_as_handled=lambda:calls.append("root_handled")),
             "_underlying":Scope(push_input=lambda evt,b:calls.append("child_forward_local" if evt is event and b is True else "unexpected_child_forward")),
             "InputEventKey":Key,"KEY_ESCAPE":9,"_closing":phase=="closing"}
        if extras:
            context.update(extras(label,phase,forward))
        run_method(src,"_input",(event,),context)
        outcomes[label]=calls
    return outcomes

def v11_binding_cases(src):
    out={}
    shell=object()
    for kind in ("sole_current","detached","wrong_parent","pending_next","internal_sibling","app_paused",
                 "window_unfocused","app_unfocused","window_focus_false_live","tree_paused","lease_expired"):
        children=Array([shell,object()] if kind=="internal_sibling" else [shell])
        root=Scope(get_children=lambda internal:children if internal is True else [shell],
                   has_focus=lambda:kind!="window_focus_false_live")
        tree=Scope(root=root,current_scene=None if kind=="pending_next" else shell,paused=kind=="tree_paused")
        e={"is_inside_tree":lambda:kind!="detached","get_tree":lambda:None if kind=="detached" else tree,
           "get_parent":lambda:object() if kind=="wrong_parent" else root,"self":shell}
        sole=run_method(src,"_owns_entire_root",(),e)
        e.update({"_owns_entire_root":lambda:sole,"_window_focused":kind!="window_unfocused",
                  "_application_focused":kind!="app_unfocused","_application_paused":kind=="app_paused"})
        foreground=run_method(src,"_foreground_ready",(),e)
        e.update({"_foreground_ready":lambda:foreground,"_lease":Scope(alive=lambda:kind!="lease_expired")})
        origin=run_method(src,"_admitted_scope_live",(),e)
        out[kind]=[sole,foreground,origin]
    if out["sole_current"]!=[True,True,True] or any(r[2] for n,r in out.items() if n!="sole_current"):
        raise ValueError("Stage3 accepted false scene or foreground root")
    return out


def v11_pending(src):
    out={}
    for fault in ("none","old_boot","old_view","wrong_ticket","missing_ticket","focus_loss","authority_revoked",
                  "already_closing","different_phase"):
        q={"_closing":fault=="already_closing","_phase":"held" if fault=="different_phase" else "requested",
           "_boot_generation":13,"_view_generation":9,"_active_ticket":71,
           "_admitted_scope_live":lambda:fault not in ("focus_loss","authority_revoked")}
        args=(12 if fault=="old_boot" else 13,8 if fault=="old_view" else 9,
              0 if fault=="missing_ticket" else 70 if fault=="wrong_ticket" else 71,"requested")
        out[fault]=run_method(src,"_same_pending",args,q)
    if any(v!= (k=="none") for k,v in out.items()):
        raise ValueError("old deferred mount accepted")
    revokes={}
    for phase in ("awaiting_initial_foreground","closed","menu","requested","mounting","held","pairing","admitted","closing"):
        stopped=[]
        q={"_watch_installed":True,"_closing":phase=="closing","_phase":phase,
           "_stop_now":lambda msg,reopen:stopped.append(reopen)}
        run_method(src,"_revoke_on_foreground_loss",(),q)
        revokes[phase]=stopped==[False]
    if not all(revokes[x] for x in ("requested","mounting","held","pairing","admitted")):
        raise ValueError("loss event failed to retire a pending generation")
    return {"pending_token_and_foreground":out,"foreground_loss_revokes":revokes}

class Control(Scope): pass
class RefCounted(Scope): pass
class SceneTree(Scope): pass
class StrLike(str):
    def left(self,n): return self[:n]

def failed_menu_cases(source):
    # This prefix is the real callback before any Menu mounting, resource checks included.
    prefix=method(source,"_show_menu").split("\n\t_menu=view",1)[0]
    out={}
    for fault in ("none","late_lost_scope","null_menu","unrelated_script","invalid_namespace",
                  "store_missing","obsolete_nonmenu_call","already_closing"):
        calls=[]
        store=RefCounted(has_method=lambda method:method=="set_fixture_namespace",
               call=lambda method,ns:method=="set_fixture_namespace" and ns=="a"*16 and fault!="invalid_namespace")
        view=None if fault=="null_menu" else Control(
             get_script=lambda:Scope(resource_path="other" if fault=="unrelated_script" else "ExactMenu"),
             get_parent=lambda:None,is_inside_tree=lambda:False,
             get=lambda field:None if (field!="store" or fault=="store_missing") else store,
             free=lambda:calls.append("free_owned_valid_detached_view"))
        env={"_closing":fault=="already_closing","_phase":"held" if fault=="obsolete_nonmenu_call" else "menu",
             "_view_generation":1,"_admitted_scope_live":lambda:fault!="late_lost_scope",
             "_lease":Scope(record={"profile_scope":"a"*32}),"str":StrLike,"Control":Control,"RefCounted":RefCounted,
             "MenuScene":Scope(instantiate=lambda:view),"MENU_SCRIPT":"ExactMenu",
             "is_instance_valid":lambda n:n is not None, "_show":lambda msg:calls.append("show_only"),
             "_stop_now":lambda msg,reopen:calls.append("park_restore" if not reopen else "unexpected_reopen")}
        run_method(prefix,"_show_menu",(),env)
        out[fault]=calls
    return out

def captured_policy_cases(source):
    out={}
    for label in ("valid","no_lease","not_sole_current","destroyed_old","other_tree"):
        old=SceneTree()
        weak=None if label=="no_lease" else Scope(get_ref=lambda:None if label=="destroyed_old" else old)
        e={"_quit_policy_tree":weak,"_owns_entire_root":lambda:label!="not_sole_current",
           "is_instance_valid":lambda v:v is not None,"SceneTree":SceneTree,
           "get_tree":lambda:SceneTree(different_owner=True) if label=="other_tree" else old}
        returned=run_method(source,"_current_policy_tree",(),e)
        out[label]=returned is old
    if any(v!=(k=="valid") for k,v in out.items()):
        raise ValueError("old scope still owns a successor quit policy")
    return out
