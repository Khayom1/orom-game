#!/usr/bin/env python3
"""Tiny offline evaluator for exactly one frozen GDScript read-only receiver predicate."""
import ast
import re
from types import SimpleNamespace

ALLOWED_NAMES={"BindingError","Base", "self","is_instance_valid","_boot_game","_checkpoint","_pin","_village",
               "expected_phase","products","lan","false","true","null",
               "held","started","status","mode","boot_scene","checkpoint_state",
               "_exact_mounted_binding","_scene_lost","_mounted_parent","_mounted_tree",
               "_read_only_scene_binding"}
ALLOWED_FIELDS={"is_inside_tree","get","get_parent","has_method","get_script","call","path","intent",
                "has_checkpoint_only_resident_storage","status","get_instance_id","is_queued_for_deletion",
                "startup_input_status","startup_input_is_managed","startup_hold_input_if_needed",
                "_startup_checkpoint_bound","_startup_read_only","holds_managed_solo_input",
                "get_tree","get_root","resource_path","get_ref"}
SAFE_AST=(ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.If,ast.Return,ast.Assign,ast.Name,
          ast.Load,ast.Store,ast.BoolOp,ast.Compare,ast.UnaryOp,ast.Or,ast.And,ast.Not,ast.NotEq,ast.Eq,
          ast.Call,ast.Attribute,ast.IfExp,ast.Constant,ast.IsNot,ast.Is,ast.Expr)


class Node:
    def __init__(self, parent=None, attached=True, tree=None, **fields):
        self.tree=attached
        self.parent=parent
        self.tree_identity=tree
        self.fields=fields
        self.script=SimpleNamespace(resource_path=fields.get("script_path",""))
    def get(self,key): return self.fields.get(key)
    def is_inside_tree(self): return self.tree
    def get_parent(self): return self.parent
    def get_tree(self): return self.tree_identity if self.tree else None
    def has_method(self,name): return name in self.fields
    def get_script(self): return self.script
    def call(self,name): return self.fields[name]()
    def startup_input_status(self): return self.fields["startup_input_status"]()
    def startup_input_is_managed(self): return self.fields["startup_input_is_managed"]()
    def startup_hold_input_if_needed(self): return self.fields["startup_hold_input_if_needed"]()
    def _startup_checkpoint_bound(self): return self.fields["_startup_checkpoint_bound"]()
    def _startup_read_only(self): return self.fields["_startup_read_only"]()
    def holds_managed_solo_input(self): return self.fields["holds_managed_solo_input"]()
    def is_queued_for_deletion(self): return self.fields.get("queued",False)


class Pin(SimpleNamespace):
    def get(self,key):
        return getattr(self,key,None)


def evaluate(fn, helper=None):
    functions = []
    for source, name in ((helper,"_exact_mounted_binding"),(fn,"_read_only_scene_binding")):
        if source is None: continue
        raw=source.rstrip()
        if not raw.startswith("func "+name+"() -> bool:"):
            raise ValueError("only the exact named no-argument read-only declarations may be evaluated")
        bodies=["def "+name+"():"]
        for line in raw.splitlines()[1:]:
            if not line.strip() or line.lstrip().startswith("#"): continue
            line=re.sub(r'^(\t+)var\s+([A-Za-z_][A-Za-z0-9_]*)(?:\s*:\s*[A-Za-z_][A-Za-z0-9_]*\s*=|\s*:=|\s*=)',r'\1\2 =',line)
            bodies.append(line)
        functions.append("\n".join(bodies))
    root=ast.parse("\n".join(functions)+"\n")
    for n in ast.walk(root):
        if not isinstance(n,SAFE_AST):
            raise ValueError("unsupported exact receiver predicate construct "+type(n).__name__)
        if isinstance(n,ast.Name) and n.id not in ALLOWED_NAMES:
            raise ValueError("unsupported receiver predicate name "+n.id)
        if isinstance(n,ast.Attribute) and n.attr not in ALLOWED_FIELDS:
            raise ValueError("unsupported receiver predicate field "+n.attr)
    return compile(root,"<exact solo receiver read-only predicate subset>","exec")


def exercise(fn, helper=None):
    closure=evaluate(fn,helper)
    cases={}
    for intent in ("new","continue"):
        for failure in ("none","detached_main","detached_checkpoint","wrong_checkpoint",
                        "wrong_path","enabled_writer","wrong_phase","unmanaged_main","revoked_main",
                        "not_offline","changed_sidecar","null_products","null_lan","parent_replaced",
                        "wrong_checkpoint_tree","departed_reattached"):
            path="user://OROM-world-v2-slot-02.save"
            required="held" if intent=="new" else "restored"
            parent, tree = object(), object()
            game=Node(parent=object() if failure=="parent_replaced" else parent,tree=tree,
                attached=failure!="detached_main",script_path="res://game/main.gd",
                startup_input_status=lambda:("revoked" if failure=="revoked_main" else
                    "legacy" if failure=="unmanaged_main" else "admitted"),
                startup_input_is_managed=lambda:failure!="unmanaged_main",
                startup_hold_input_if_needed=lambda:failure in ("revoked_main","unmanaged_main"),
                _startup_checkpoint_bound=lambda:failure not in ("detached_main","detached_checkpoint","wrong_checkpoint","wrong_path"),
                _startup_read_only=lambda:failure not in ("enabled_writer","changed_sidecar"),
                _startup_lan_role=lambda:"" if failure in ("null_products","null_lan") else
                    "hosting" if failure=="not_offline" else "offline")
            cp=Node(parent=game,tree=object() if failure=="wrong_checkpoint_tree" else tree,attached=failure not in ("detached_main","detached_checkpoint"),
                path=path if failure!="wrong_path" else "user://OROM-world-v2-slot-03.save",
                managed_startup_status=lambda:"admitted" if failure=="wrong_phase" else required,
                enabled=failure=="enabled_writer",holds_managed_solo_input=lambda:failure!="wrong_phase")
            game.fields["world_save"]=Node() if failure=="wrong_checkpoint" else cp
            game.fields["products"]=None if failure=="null_products" else Node(parent=game,
               lan=None if failure=="null_lan" else Node(state="hosting" if failure=="not_offline" else "offline"))
            m={"__builtins__":{},"null":None,"false":False,"true":True,
               "is_instance_valid":lambda node:node is not None,
               "_boot_game":game,"_checkpoint":cp,"_pin":Pin(intent=intent,path=path),
               "_scene_lost":failure=="departed_reattached","_mounted_parent":SimpleNamespace(get_ref=lambda:parent),
               "_mounted_tree":SimpleNamespace(get_ref=lambda:tree),
               "_village":SimpleNamespace(has_checkpoint_only_resident_storage=lambda g:g is game and failure!="changed_sidecar")}
            exec(closure,m,m)
            seen=m["_read_only_scene_binding"]()
            if not isinstance(seen,bool):
                raise ValueError("predicate did not return literal boolean")
            cases[intent+":"+failure]=seen
    return cases


def exercise_final_guard(text):
    """Evaluate the actual post-menu conditional, not a recreated policy."""
    tail=text.split('call("commit_solo_menu_once"',1)[1]
    line=next((r.strip() for r in tail.splitlines() if r.lstrip().startswith("if ")),None)
    if line is None or not line.endswith(":"):
        raise ValueError("no exact post-menu refusal predicate")
    expr=ast.parse(line[3:-1],mode="eval")
    names={"event","release_id","_expired","_exact_menu_approval","_entry_sink_is_held",
           "_owner_alive","_actual_movement_released","_read_only_scene_binding","_checkpoint","false"}
    for n in ast.walk(expr):
        if not isinstance(n,(*SAFE_AST,ast.Expression)):
            raise ValueError("unsupported post-menu predicate construct "+type(n).__name__)
        if isinstance(n,ast.Name) and n.id not in names:
            raise ValueError("unknown post-menu variable")
        if isinstance(n,ast.Attribute) and n.attr!="get":
            raise ValueError("unexpected post-menu access")
    compiled=compile(expr,"<exact post-menu receiver refusal condition>","eval")
    out={}
    for fault in ("none","wrong_menu_event","sink_retired","lost_reservation","lost_movement",
                  "changed_checkpoint_phase","writer_armed","synchronous_deadline_crossed"):
        env={"__builtins__":{},"event":object(),"release_id":"a"*32,"false":False,
             "_exact_menu_approval":lambda *_:fault!="wrong_menu_event",
             "_entry_sink_is_held":lambda:fault!="sink_retired",
             "_owner_alive":lambda:fault!="lost_reservation",
             "_actual_movement_released":lambda:fault not in ("lost_movement","changed_checkpoint_phase","writer_armed"),
             "_read_only_scene_binding":lambda:fault not in ("changed_checkpoint_phase","writer_armed"),
             "_expired":lambda:fault=="synchronous_deadline_crossed",
             "_checkpoint":Node(enabled=fault=="writer_armed")}
        out[fault]=eval(compiled,env,env)
    return out
