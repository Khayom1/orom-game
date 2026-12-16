#!/usr/bin/env python3
"""Executable constrained-source verification; no game code/engine, file payload or network."""
import argparse, ast, hashlib, itertools as it, json, re, runpy, sys
from pathlib import Path

HERE=Path(__file__).resolve().parent
STATES=("legacy","rejected","armed","held","decoding","applying","restored","admitted","blocked","bad")
INTENTS=("new","continue","lan_guest","lan_host","","bad")
ROLES=("offline","hosting","connecting","connected","error","","unknown")
B=(False,True)
def require(a,why):
    if not a: raise AssertionError(why)
def sha(b):return hashlib.sha256(b).hexdigest()
def fblock(src,name):
    m=re.search(r"(?m)^(?:static )?func "+name+r"\([^\n]+\n((?:(?:[ \t][^\n]*|)\n)*)",src)
    if not m:raise ValueError(name)
    return m[1]
def ordering(src,*pieces):
    at=-1
    for p in pieces:
        at=src.find(p,at+1)
        require(at>=0,"missing/out-of-order: "+p)
def gd_compile(src,name,args,fields=(),methods=(),host=None):
    body=fblock(src,name)
    body=body.expandtabs(4)
    body=re.sub(r"(?m)^([ ]*)var (\w+)(?:: [A-Za-z0-9_]+)?\s*:?=\s*",r"\1\2 = ",body)
    body=re.sub(r"\b(null|false|true)\b",lambda m:{"null":"None","false":"False","true":"True"}[m[1]],body)
    body=re.sub(r'\bgame\.products\.lan\.status_changed\.connect\(_session_changed\)',r'game.products.lan.status_changed.connect(self._session_changed)',body)
    body=re.sub(r"(?m)^([ ]*)(if|elif|else)([^\n]*?):\s*([A-Za-z_][^\n]*\S)\n",
                lambda m: m[0] if "\n" in m[3] else m[1]+m[2]+m[3]+":\n"+m[1]+"    "+m[4]+"\n",body)
    # GDScript strings are ordinary Python strings in this restricted branch syntax.
    py=ast.parse("def "+name+"("+args+"):\n"+body)
    allow=(ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.Assign,ast.AugAssign,ast.For,
           ast.If,ast.IfExp,ast.Return,ast.Expr,ast.Name,ast.Load,ast.Store,ast.Constant,ast.Attribute,
           ast.List,ast.Dict,ast.BoolOp,ast.UnaryOp,ast.Compare,ast.BinOp,ast.Add,ast.Mod,ast.Not,ast.And,ast.Or,
           ast.Eq,ast.NotEq,ast.In,ast.Is,ast.IsNot,ast.Sub,ast.Gt,ast.Call)
    require(all(isinstance(x,allow) for x in ast.walk(py)),f"non-scalar test code {name}")
    allowed_hosts={"get","is_inside_tree","is_empty","is_node_ready","connect","state","products","lan","status_changed",
                   "player","controls","enabled","inspection","smoke_test","android_test","reset_input","call_deferred",
                   "clear","append","_session_changed"}
    for n in ast.walk(py):
        if isinstance(n,ast.Attribute):
            require(n.attr in allowed_hosts or isinstance(n.value,ast.Name) and n.value.id in {"Boot","self"},"unsafe fixture field "+n.attr)
        if isinstance(n,ast.Call) and isinstance(n.func,ast.Name):
            require(n.func.id in set(methods)|{"range","str","canonical","memory_role","is_instance_valid"},"unsafe fixture call "+n.func.id)
    class Rewrite(ast.NodeTransformer):
        def visit_Name(self,n):
            if n.id in fields or n.id in methods:
                return ast.copy_location(ast.Attribute(ast.Name("self",ast.Load()),n.id,n.ctx),n)
            return n
        def visit_Call(self,n):
            n=self.generic_visit(n)
            if isinstance(n.func,ast.Attribute) and n.func.attr=="is_empty":
                return ast.copy_location(ast.UnaryOp(ast.Not(),n.func.value),n)
            return n
    if not all(n.id not in fields or n.id != "state" for n in ast.walk(py) if isinstance(n,ast.Name)): raise ValueError("field parse")
    scope = host if host is not None else {}
    exec(compile(ast.fix_missing_locations(Rewrite().visit(py)),f"source-scalar-{name}","exec"),
         scope)
    return scope[name]

def decision_grid(policy):
    env={"__builtins__":{},"range":range}
    env.update(re.findall(r'(?m)^const (\w+) := "([^"]+)"$',policy))
    signatures={
        "canonical":"path","intent_path_valid":"intent,path","may_start_continue":"phase,intent,role,locked,path_matches,slot_status",
        "may_read_disk":"phase,intent,role,locked,path_matches",
        "memory_role":"role","may_queue_or_apply":"phase,intent,role,locked,path_matches,queue",
        "may_admit":"phase,intent,role,locked,path_matches,pending,witness",
        "may_save_disk":"phase,role,path_matches","may_resume_player":"phase,role","role_revokes_startup":"phase,intent,role",
    }
    for k,v in signatures.items():gd_compile(policy,k,v,host=env)
    counts={}
    def grid(fn,args,oracle):
        num=0
        for a in it.product(*args):
            has=env[fn](*a); want=oracle(*a)
            require(type(has) is bool and has == want,f"{fn}: {a}: {has}/{want}")
            num+=1
        counts[fn]=num
    canon={"user://OROM-world-v2.save",*[f"user://OROM-world-v2-slot-{i:02}.save" for i in range(1,9)]}
    paths=["", "user://OROM-world-v2-slot-09.save","user://OROM-world-v2-slot-00.save","user://OROM-world-v2-slot-1.save",
           "user://orom-world-v2.save","/tmp/fixture.save","user://../OROM-world-v2.save","res://OROM-world-v2.save",
           *sorted(canon),*[p+".bak" for p in canon]]
    active={"admitted"}; legacy={"legacy"}
    local={"offline","hosting","error"}
    grid("canonical",(paths,),lambda x:x in canon)
    grid("intent_path_valid",(INTENTS,paths),lambda i,p:(i in {"new","continue"} and p in canon) or (i in {"lan_guest","lan_host"} and p==""))
    grid("may_start_continue",(STATES,INTENTS,ROLES,B,B,("checkpoint","empty","preserve","unknown")),
         lambda p,i,r,l,m,s: (p,i,r,l,m,s)==("held","continue","offline",True,True,"checkpoint"))
    grid("may_read_disk",(STATES,INTENTS,ROLES,B,B),
         lambda p,i,r,l,m: p in legacy or (p,i,r,l,m)==("decoding","continue","offline",True,True))
    grid("memory_role",(ROLES,),lambda r:r in local)
    grid("may_queue_or_apply",(STATES,INTENTS,ROLES,B,B,B),
         lambda p,i,r,l,m,q: p in legacy or (p in active and m and r in local)
         or (p==("decoding" if q else "applying") and (i,r,l,m)==("continue","offline",True,True)))
    grid("may_admit",(STATES,INTENTS,ROLES,B,B,B,("place_once","checkpoint_restored","checkpoint","", "placement_pending")),
         lambda p,i,r,l,m,k,w: (r,l,m,k)==("offline",True,True,False)
         and (p,i,w) in {("held","new","place_once"),("restored","continue","checkpoint_restored")})
    grid("may_save_disk",(STATES,ROLES,B),lambda p,r,m:p in legacy or (p in active and m and r in {"offline","hosting"}))
    grid("may_resume_player",(STATES,ROLES),lambda p,r:p in legacy or (p in active and r in local))
    grid("role_revokes_startup",(STATES,INTENTS,ROLES),
         lambda p,i,r:p in {"held","decoding","applying","restored"} and i in {"new","continue"} and r!="offline")
    return env,counts

class Fake:
    def __init__(self,**data):self.__dict__.update(data)
    def get(self,k):return getattr(self,k,None)
    def is_inside_tree(self):return True
    def reset_input(self):self.resets+=1
    def call_deferred(self,*_):self.deferred+=1
class Signal:
    def __init__(self):self.slots=[]
    def connect(self,key):
        require(not self.slots,"duplicate startup signal")
        self.slots.append(key)

def prove_flow(source,env):
    class Receiver:
        def __init__(self):
            self.game=None
            self.path="user://OROM-world-v2.save"
            self.enabled=True
            self._boot_phase="legacy"; self._boot_intent=""; self._boot_path=""
            self._remote=False; self._restore_blocked=False; self._disk_error=""
            self._pending={}; self._pending_stops={}; self._offline={}; self._loading_backup=False
            self._elapsed=123; self.last_error=""
            self.parent=None; self.saves=0; self._preserve_primary=False
            self.decoded=0; self.written=0; self.captured=0; self.replayed=0
            self.decoder="valid"
        def get_parent(self):return self.parent
        def is_inside_tree(self):return self.parent is not None
        def is_node_ready(self):return self.is_inside_tree()
        def capture_state(self):
            self.captured+=1
            return {"synthetic":True}
        def _valid(self,data):return bool(data)
        def write_file(self,*_):
            self.written+=1
            return 0
        def read_fake(self):
            self.decoded+=1
            if self.decoder=="valid": self._pending={"prechecked_synthetic":True}
            elif self.decoder=="quarantine":
                self._pending={"prechecked_synthetic":True}; self._disk_error="world_quarantine_occupied"
            elif self.decoder=="corrupt": self._disk_error="no_valid_world_checkpoint"
        def _load_checkpoint(self):
            if self._boot_phase=="legacy" or env["may_read_disk"](self._boot_phase,self._boot_intent,
                    self._managed_role(),self._managed_start_locked(),self._managed_path_matches()):self.read_fake()
        def restore_state(self,value):
            if env["may_queue_or_apply"](self._boot_phase,self._boot_intent,self._managed_role(),
                    self._managed_start_locked(),self._managed_path_matches(),True):
                self.replayed+=1;self._pending=value
    fields={"game","enabled","path","_boot_phase","_boot_intent","_boot_path","_pending","last_error","_loading_backup",
            "_restore_blocked","_pending_stops","_disk_error","_elapsed","_remote","_offline","saves","_preserve_primary"}
    args={"prepare_managed_start":"intent,selected_path","_managed_bound":"","_managed_role":"","_managed_path_matches":"",
          "_managed_start_locked":"","_lock_managed_start_movement":"","_setup_managed":"owner_game","setup":"owner_game",
          "_discard_revoked_restore":"reason","_block_managed_start":"reason","start_managed_continue":"verified_path,slot_status",
          "admit_managed_solo":"verified_path,witness","managed_startup_status":"","holds_managed_solo_input":"",
          "save_now":"","_notification":"what","_session_changed":"state,_detail","_abort_restore":"reason"}
    methods=set(args)|{"get_parent","is_inside_tree","is_node_ready","_load_checkpoint","capture_state","_valid","write_file","restore_state"}
    host={"__builtins__":{},"str":str,"is_instance_valid":lambda o:o is not None,
          "Boot":Fake(**{k:v for k,v in env.items() if k[0:2]!="__"}),
          "OK":0,"ERR_UNAVAILABLE":-1,"ERR_INVALID_DATA":-2,
          "NOTIFICATION_APPLICATION_PAUSED":19,"NOTIFICATION_WM_CLOSE_REQUEST":20}
    for k,v in args.items():
        setattr(Receiver,k,gd_compile(source,k,"self"+(","+v if v else ""),fields,methods,host))
    # Cover the actual guarded epilogue after abstracting the preceding native
    # apply/stream transaction. The fixture never assigns an internal phase.
    tail=fblock(source,"_finish_restore").split("\t_loading_backup=false\n",1)[1]
    setattr(Receiver,"simulated_native_apply_epilogue",
            gd_compile("func simulated_native_apply_epilogue() -> void:\n"+tail,"simulated_native_apply_epilogue","self",fields,methods,host))
    def attach(r,role="offline",inspect=False):
        lan=Fake(state=role,status_changed=Signal())
        game=Fake(world_save=r,products=Fake(lan=lan),player=Fake(enabled=True),controls=Fake(enabled=True,resets=0),
                  inspection=inspect,smoke_test=False,android_test=False,deferred=0)
        r.parent=game; r.setup(game)
        return game
    slot="user://OROM-world-v2-slot-03.save"
    other="user://OROM-world-v2-slot-02.save"
    trace={}
    r=Receiver()
    require(not r.prepare_managed_start("continue","user://../bad.save"),"unsafe path rejected")
    attach(r)
    require(r.managed_startup_status()=="rejected" and r.holds_managed_solo_input() and not r.enabled and not r.decoded,"invalid cannot fall back")
    trace["invalid_preparation_consumes_legacy_retry"]=True
    r=Receiver(); r.parent=Fake()
    require(not r.prepare_managed_start("continue",slot),"misordered opt-in returns false")
    attach(r)
    require(r.managed_startup_status()=="rejected" and r.holds_managed_solo_input() and not r.enabled and not r.decoded,
            "attached-before-setup opt-in cannot fall back to historical auto-load")
    trace["attached_before_setup_opt_in_still_consumes_legacy_retry"]=True
    r=Receiver();attach(r)
    require(r.managed_startup_status()=="legacy" and r.enabled and r.decoded==1 and
            not r.prepare_managed_start("continue",slot) and r.path=="user://OROM-world-v2.save" and r.enabled,
            "late opt-in on already active stock doesn't change stock authority")
    trace["already_initialized_legacy_is_not_retrofitted"]=True
    for role,intent in it.product(("offline","connecting","connected","hosting"),("lan_guest","lan_host")):
        r=Receiver();require(r.prepare_managed_start(intent,""),"dedicated LAN")
        g=attach(r,role)
        require(not r.holds_managed_solo_input() and not g.player.enabled and not g.controls.enabled and not r.enabled,"dedicated LAN input separate")
        r.enabled=True # accidentally stale legacy field is insufficient to write.
        r._load_checkpoint(); r._notification(19)
        require(not r.start_managed_continue(slot,"checkpoint") and not r.admit_managed_solo(slot,"place_once") and r.save_now()==-1,
                "dedicated LAN can't take solo branches")
        require(not r.decoded and not r.written and not r.captured,"no dedicated LAN disk or local capture")
    trace["dedicated_lan_role_intent_pairs"]=8
    for mode in ("valid","quarantine","corrupt","missing"):
        r=Receiver();r.decoder=mode;require(r.prepare_managed_start("continue",slot),"continue armed")
        g=attach(r)
        require(r.managed_startup_status()=="held" and not r.enabled and not g.player.enabled and not g.controls.enabled,
                "setup holds writer/player/controls")
        r._notification(19);r._notification(20)
        require(r.written==r.decoded==r.captured==0 and r.save_now()==-1,"pause/close before decode no effects")
        require(not r.start_managed_continue(other,"checkpoint") and not r.start_managed_continue(slot,"preserve")
                and not r.admit_managed_solo(slot,"checkpoint_restored"),"unvalidated continue can't start")
        got=r.start_managed_continue(slot,"checkpoint")
        require(r.decoded==1 and got==(mode in ("valid","quarantine")),"only authorized read")
        if got:
            require(not r.admit_managed_solo(slot,"checkpoint_restored") and not r.start_managed_continue(slot,"checkpoint"),
                    "wait for actual native restore; no second read")
            # Abstract native application and run the actual guard epilogue, not a native invocation.
            r._pending.clear();r.simulated_native_apply_epilogue()
            require(r.managed_startup_status()=="restored","actual source epilogue marks success")
            require(not r.admit_managed_solo(slot,"place_once") and not r.admit_managed_solo(other,"checkpoint_restored"),"wrong proof")
            require(r.admit_managed_solo(slot,"checkpoint_restored") and not g.player.enabled and not g.controls.enabled,
                    "only composer enables movement")
            require(r.enabled==(mode=="valid"),"quarantine remains read-only")
            require(r.save_now()==(0 if mode=="valid" else -1),"admitted write policy respects original disk block")
        else:
            require(r.managed_startup_status()=="blocked" and not g.player.enabled and not g.controls.enabled and r.save_now()==-1,
                    "invalid/absent checkpoint leaves all held")
    trace["continue_decoded_valid_quarantine_corrupt_missing"]=4
    r=Receiver(); require(r.prepare_managed_start("continue",slot),"continue simulated abort")
    g=attach(r); require(r.start_managed_continue(slot,"checkpoint"),"start")
    r._abort_restore("ground_restore_timeout")
    require(r.managed_startup_status()=="blocked" and r._restore_blocked and not g.player.enabled and not g.controls.enabled
            and not r.enabled and not r._pending,"managed timeout no beach unlock")
    r._notification(19);r._notification(20);require(r.written==0,"no overwrite after timeout")
    trace["managed_timeout_abort_preserves_writer_and_motion_hold"]=True
    r=Receiver();r.prepare_managed_start("continue",slot);g=attach(r);r.start_managed_continue(slot,"checkpoint")
    g.products.lan.state="connecting";r._session_changed("connecting","")
    require(r.managed_startup_status()=="blocked" and r._remote and not r._offline and not g.player.enabled and not g.controls.enabled
            and not r._pending and not r.admit_managed_solo(slot,"checkpoint_restored"),"role revocation cancels held restore without guest capture")
    trace["mid_restore_lan_revocation"]=True
    r=Receiver();r.prepare_managed_start("new",slot);g=attach(r);r._load_checkpoint()
    require(not r.admit_managed_solo(slot,"checkpoint_restored") and not r.admit_managed_solo(other,"place_once")
            and r.decoded==0,"new doesn't decode or admit wrong-slot/witness")
    g.controls.enabled=True;require(not r.admit_managed_solo(slot,"place_once"),"unlocked controls prevent admission")
    g.controls.enabled=False;require(r.admit_managed_solo(slot,"place_once"),"external new evidence opens writer")
    g.products.lan.state="connecting";r._session_changed("connecting","")
    r._notification(19);r._notification(20)
    require(r.save_now()==-1 and r.written==0 and r._remote and r._offline,"admitted solo holds guest data and captures memory only")
    g.products.lan.state="error";r._session_changed("error","")
    require(r.replayed==1 and not r._offline and r.written==r.decoded==0 and r.save_now()==-1,"drop replays memory only")
    r._pending={};g.products.lan.state="offline";r._session_changed("offline","")
    r.path=other;require(r.save_now()==-1,"admitted writer can't be retargeted")
    r.path=slot;require(r.save_now()==0 and r.written==1,"correct selected writer")
    trace["new_and_post_admission_guest_then_error_slot_drift"]=True
    r=Receiver();r.prepare_managed_start("continue",slot);g=attach(r,inspect=True)
    require(r.managed_startup_status()=="rejected" and not r.enabled and not r.decoded and not g.player.enabled and not g.controls.enabled,
            "inspection mode retains suppression")
    trace["inspection_cannot_enable_managed_io"]=True
    return trace

def check_exact(stock):
    g=runpy.run_path(str(HERE/"build_exact_patch.py"))
    raw=g["source"](stock); out=g["transform"](raw)
    manifest=json.loads((HERE/"handoff/source-pins.json").read_text())
    require(manifest["public_historical_head"]=="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1" and
            manifest["public_historical_tree"]=="c22088d6472efbd1a9651ac522fd330dc6aa524b" and
            manifest["is_current_or_private_receipt"] is False,"wrong context source pins")
    require(len(manifest["files"])==9,"incomplete context lock")
    for entry in manifest["files"]:
        p=entry["path"]; data=(stock/p).read_bytes()
        verified=hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest()
        require((verified,len(data),entry["mode"])==(entry["blob"],entry["bytes"],"100644"),"wrong exact context blob "+p)
    patch=(HERE/"handoff/world-save-held.patch").read_bytes()
    require(g["unified"](raw,out).encode()==patch,"frozen patch recreation")
    protected=["_unsupported","capture_state","_valid","_vertex_change","_ridge_change","_queue_ridge_stops",
               "_stop_footprints","_buffer_at","_migrate_ridge","write_file","read_file"]
    for f in protected:require(fblock(raw,f)==fblock(out,f),"stock implementation changed: "+f)
    require(fblock(out,"setup").split("\tgame=owner_game",1)[1]==fblock(raw,"setup").split("\tgame=owner_game",1)[1],
            "legacy setup exact")
    old=fblock(raw,"_load_checkpoint"); require(fblock(out,"_load_checkpoint").endswith(old),"exact stock backup/decode order preserved")
    ordering(fblock(out,"start_managed_continue"),"Boot.may_start_continue","Boot.DECODING","_load_checkpoint()","Boot.APPLYING")
    ordering(fblock(out,"_process"),"Boot.role_revokes_startup","_managed_start_locked()","_managed_path_matches()","_finish_restore()","_abort_restore")
    ordering(fblock(out,"_finish_restore"),"Boot.may_queue_or_apply","_migrate_ridge(value)",
             "game.player.global_position","Boot.may_resume_player","game.rural_world.receive_state",
             "game._update_climate(0)","restores+=1","_lock_managed_start_movement()","_boot_phase = Boot.RESTORED")
    require("Path" not in fblock(out,"_setup_managed") and "_load_checkpoint" not in fblock(out,"_setup_managed"),
            "managed setup only binds")
    ordering(fblock(out,"_notification"),"Boot.may_save_disk","save_now")
    ordering(fblock(out,"save_now"),"Boot.may_save_disk","_disk_error","capture_state","write_file")
    require("decode_var(0,false)" in fblock(out,"read_file") and "has_encoded_var(0,false)" in fblock(out,"read_file"),
            "stock Variant decode never allows Object")
    require("func prepare_world_restore()" in (stock/"game/product_world.gd").read_text(),"exact context member")
    return raw,out,protected,patch

def main():
    p=argparse.ArgumentParser();p.add_argument("--stock",type=Path,required=True);a=p.parse_args()
    raw,out,guarded,patch=check_exact(a.stock)
    policy=(HERE/"game/managed_checkpoint_policy.gd").read_text()
    env,matrix=decision_grid(policy)
    flow=prove_flow(out,env)
    print(json.dumps({"state":"PASS_EXACT_OFFLINE_SOURCE_NATIVE_HELD","public_base":"b4b69a392ca76e466fcdce5cdce02d6bed38a5a1",
                      "original_sha256":sha(raw.encode()),"derivative_sha256":sha(out.encode()),"patch_sha256":sha(patch),
                      "public_exact_context_blob_count":9,"unmodified_exact_stock_functions":guarded,"policy_branches":matrix,"policy_count":sum(matrix.values()),
                      "executed_scalar_flows":flow,"native_executed":False,"no_live_files_or_sessions":True,
                      "requires_product_input_arbiter_and_slot_reservation":True,"no_fixture_phase_override":True,"apk_ci_pr":False},sort_keys=True,indent=2))
if __name__=="__main__":main()
