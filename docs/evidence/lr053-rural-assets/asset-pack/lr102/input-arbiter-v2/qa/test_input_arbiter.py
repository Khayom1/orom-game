#!/usr/bin/env python3
"""Executed restricted GDScript policy and exact writer fragments; no engine or saved user data."""
import argparse
import ast
import importlib.util
import io
from itertools import product
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import tokenize
from types import SimpleNamespace

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("pin",ROOT/"build_exact_patch.py")
builder=importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


def need(ok,label):
    if not ok:raise ValueError(label)


class GString(str):
    def length(self):return len(self)
    def is_empty(self):return not self
    def contains(self,x):return x in self
    def __getitem__(self,k):return GString(str.__getitem__(self,k))


def functions(raw):
    return {m[1]:m[0].split("\n@rpc",1)[0] for m in re.finditer(
        r"(?m)^(?:static )?func (\w+)\(.*?(?=^(?:static )?func |\Z)",raw,re.M|re.S)}


def translator(raw, kind, chosen=None, attrs=(), extra=None, snippets=None):
    require_safe=lambda tree:not any(isinstance(n,(ast.Import,ast.ImportFrom,ast.With,ast.Try,ast.Global,ast.Nonlocal,ast.Lambda))
                or isinstance(n,ast.Attribute) and n.attr.startswith("__")
                or isinstance(n,ast.Name) and n.id.startswith("__") for n in ast.walk(tree))
    if kind=="Gate":
        need(not re.search(r"FileAccess|SceneTree|UPNP|@rpc|OS\.|load\(",raw),"gate is not pure")
    snippets=snippets or {}
    allparts=functions(raw)
    if chosen is None:chosen=list(allparts)
    parts={k:snippets.get(k,allparts[k]) for k in chosen}
    constants=dict(re.findall(r'^const (\w+) := ("[^"]+"|\d+)$',raw,re.M)) if kind=="Gate" else {}
    fields=dict(re.findall(r'^var (\w+) := (.*)$',raw,re.M)) if kind=="Gate" else {}
    scope=set(chosen)|set(attrs)|set(constants)|set(fields)
    def convert(line,scope):
        line=re.sub(r'(\w+) is bool\b',r'gis_bool(\1)',line)
        line=re.sub(r'(\w+) is ManagedOfflineStatus\b',r'isinstance(\1,ManagedOfflineStatus)',line)
        line=re.sub(r"^for (\w+): \w+ in ",r"for \1 in ",line)
        tokens=[]
        left=""
        for token in tokenize.generate_tokens(io.StringIO(line).readline):
            a=token.string
            if token.type==tokenize.NAME and left!=".":
                if a in scope:a="self."+a
                else:a={"null":"None","true":"True","false":"False","str":"GString"}.get(a,a)
            tokens.append((token.type,a));left=token.string
        return tokenize.untokenize(tokens).rstrip()
    out=["class "+kind+":"]+["    "+k+" = "+v for k,v in constants.items()]
    if fields:
        out.append("    def __init__(self):")
        for k,v in fields.items():out.append("        self."+k+" = "+convert(v,scope))
    for name,source in parts.items():
        source=re.sub(r"\\\s*\n[ \t]*"," ",source)
        physical=source.splitlines()
        head=physical.pop(0)
        while ") -> " not in head:
            head+=" "+physical.pop(0).strip()
        m=re.fullmatch(r"(static )?func \w+\((.*)\) -> (\w+):",head)
        need(m is not None,"invalid header: "+head)
        static,param,_=m.groups()
        args=[]
        for item in param.split(",") if param else []:
            q=re.fullmatch(r"\s*(\w+):\s*\w+(?:\s*=\s*(.*))?\s*",item)
            need(q is not None,"unsupported argument: "+item)
            v=convert(q[2],set()) if q[2] else ""
            args.append(q[1]+("="+v if q[2] else ""))
        body=[]
        locals_={a.split("=",1)[0] for a in args}
        stack=""
        depth=0
        for line in physical:
            if line.lstrip().startswith("#") or not line.strip():continue
            if not stack:stack=line
            else:stack+=" "+line.strip()
            bare=re.sub(r'"[^"]*"','""',line)
            depth+=sum(bare.count(a) for a in "([{")-sum(bare.count(a) for a in ")]}")
            if depth:continue
            q=stack
            stack=""
            n=len(q)-len(q.lstrip("\t"))
            r=q[n:]
            if found:=re.fullmatch(r"var (\w+)(?:\s*:\s*\w+)?\s*:?=\s*(.*)",r):
                r=found[1]+" = "+found[2]
                locals_.add(found[1])
            if found:=re.match(r"for (\w+)(?:\s*:\s*\w+)? in ",r):locals_.add(found[1])
            body.append((n,r))
        need(not stack,"unclosed translated expression "+name)
        if static:out.append("    @classmethod")
        out.append("    def "+name+"("+",".join(["self",*args])+"):") 
        for n,r in body:
            out.append(" "*(4*(n+1))+convert(r,scope-locals_))
    t=ast.parse("\n".join(out))
    need(require_safe(t),"unexpected translated operation")
    class Wrap(ast.NodeTransformer):
        def visit_Constant(self,N):
            if type(N.value) is str:
                return ast.copy_location(ast.Call(func=ast.Name(id="GString",ctx=ast.Load()),args=[N],keywords=[]),N)
            return N
    globals_={"GString":GString,"gis_bool":lambda a:type(a) is bool,"Callable":lambda:None,
             "is_instance_valid":lambda a:a is not None and not getattr(a,"removed",False),
             "__name__":"reviewed_gd_fragment","__builtins__":{"__build_class__":__build_class__,
                       "classmethod":classmethod,"range":range,"bool":bool,"int":int,"len":len,"isinstance":isinstance},
             **(extra or {})}
    exec(compile(ast.fix_missing_locations(Wrap().visit(t)),"<checked exact GDScript fragment>","exec"),globals_)
    return globals_[kind]


def gate_matrix(Gate):
    p=GString("user://OROM-world-v2-slot-07.save")
    d=GString("a1"*32)
    init=lambda:Gate()
    observed=0
    for v in product(("new","continue","lan_guest","lan_host","unknown"),
                     (GString(""),p,Gate.DEFAULT_PATH,GString("user://OROM-world-v2-slot-09.save")),
                     (GString(""),d,GString("1"*63),GString("A1"*32)),(-3,9),(0,-7,9)):
        mode,path,digest,ticket,owner=v
        g=init()
        valid=ticket>0 and owner!=0 and ((mode.startswith("lan_") and not path and not digest)
              or (mode in ("new","continue") and digest==d and (path==p or mode=="continue" and path==Gate.DEFAULT_PATH)))
        need(g.arm(mode,ticket,path,digest,owner)==valid,("stage",v))
        need(g.managed() and not g.arm("new",9,p,d,9),("never fallback or rearm",v))
        observed+=1
    count=0
    for mode in ("new","continue","lan_host","lan_guest"):
        g=init(); solo=mode in ("new","continue")
        slot=p if solo else GString(""); proof=d if solo else GString("")
        need(g.arm(mode,81,slot,proof,-20),"fixture gate setup")
        passing=0
        for ticket,s,a,h,role,status,outcome,b,l,r in product((81,9),(slot,GString("other")),
                        (proof,GString("different")),(-20,41),("offline","hosting","connected","connecting","error"),
                        ("held","restored","admitted","blocked"),("place_once","checkpoint_restored","checkpoint_owned"),
                        (False,True),(False,True),(False,True)):
            expects=solo and (ticket,s,a,h,role,b,l,r)==(81,slot,proof,-20,"offline",True,True,True) and (
                mode=="new" and (status,outcome)==("held","place_once") or
                mode=="continue" and (status,outcome)==("restored","checkpoint_restored"))
            need(g.may_open(ticket,s,a,h,role,status,outcome,b,l,r)==expects,
                 ("admission mix",mode,ticket,s,a,h,role,status,outcome,b,l,r))
            count+=1
            passing+=expects
        need(passing==int(solo),"wrong number of open combinations")
    return observed,count


MAIN_FIELDS=("_startup_input","_startup_capability","_startup_checkpoint","_startup_resident_guard",
    "_startup_player_physics","_startup_touch_input","_startup_touch_process","_application_paused","_application_focused",
    "products","player","controls","life","village","world_save","initialized","settings_panel","is_inside_tree","is_node_ready",
    "get_parent","add_child")
PROD_FIELDS=("game","phone","lan","get_parent","seat","_ready_complete","_paused","transition","_phone_focus_pending",
    "_startup_phone_parked","_startup_phone_input","_clear_pending_hand","_update_remote_control_watchdog",
    "car_camera","vehicle")
XS=("prepare_startup_input","startup_input_is_managed","startup_input_status","_startup_detached_checkpoint_ok",
    "_startup_checkpoint_bound","_startup_read_only","_startup_lan_role","_startup_hold_nodes",
    "startup_hold_input_if_needed","_startup_resident_before_attach","_startup_attach_owned_checkpoint",
    "admit_startup_input","cancel_startup_input","_toggle_settings")
YS=("startup_park_phone_input","startup_restore_phone_input","_startup_managed_view","startup_auxiliary_services_deferred","_startup_blocks_input","_phone_state",
    "_update_input","_physics_process")


class Stub:
    def __init__(self,book,**attrs):
        self.book=book
        self.__dict__.update(attrs)
    def get(self,p):return getattr(self,p,None)
    def get_script(self):return self.get("script")
    def get_parent(self):return getattr(self,"parent",None)
    def is_inside_tree(self):return bool(self.get_parent())
    def is_node_ready(self):return bool(self.get_parent())
    def set_process_input(self,on):self.event=bool(on)
    def set_process(self,on):self.tick=bool(on)
    def set_physics_process(self,on):self.physics=bool(on)
    def is_processing_input(self):return self.event
    def is_processing(self):return self.tick
    def is_physics_processing(self):return self.physics
    def reset_motion(self):self.book.append("reset_motion")
    def reset_input(self):self.book.append("reset_touch")
    def reset_controls(self):self.book.append("reset_vehicle")
    def queue_redraw(self):return None
    def set_swimming_mode(self,on):return None
    def make_current(self):self.book.append("camera")
    def set_first_person(self,_):self.book.append("avatar")
    def is_connected_session(self):return self.state!="offline"
    def get_instance_id(self):return 202 if self.mark else 999
    def has_method(self,key):return hasattr(self,key) and not self.get("unpatched")
    def managed_startup_status(self):return self.status
    def holds_managed_solo_input(self):return not self.enabled
    def setup(self,owner):
        need(self.parent is owner and self.status=="armed","checkpoint ownership proof")
        self.status="held"
    def is_valid(self):return True
    def call(self,node,kind):
        need(not node.is_inside_tree(),"sidecar attached too early")
        self.book.append("resident:"+kind)
        node.save_enabled=False
        return not self.get("refusal")


def dry_run(Gate,patch,stock):
    a=patch["game/main.gd"]; b=patch["game/product_world.gd"]
    fake_script=object()
    class ManagedOfflineStatus(Stub):pass
    main=translator(a,"Main",XS,MAIN_FIELDS,{"InputGate":Gate,"WorldSave":fake_script})
    body=functions(b)["_physics_process"].split("\n\tvar player = game.player",1)[0]
    prod=translator(b,"Product",YS,PROD_FIELDS,{"ManagedOfflineStatus":ManagedOfflineStatus},
                    snippets={"_physics_process":body})
    a0=translator(stock["game/main.gd"],"LegacyMain",("_toggle_settings",),MAIN_FIELDS)
    b0=translator(stock["game/product_world.gd"],"LegacyProduct",("_update_input","_phone_state","_physics_process"),
                  PROD_FIELDS,snippets={"_physics_process":functions(stock["game/product_world.gd"])["_physics_process"].split("\n\tvar player = game.player",1)[0]})
    book=[]
    def fake(M,P,armed=None):
        m=M(); p=P()
        m._startup_input=Gate();m.tree=False;m.initialized=False;m._startup_capability=None
        m._startup_checkpoint=None;m._startup_resident_guard=None;m.world_save=None
        m._startup_player_physics=True;m._startup_touch_input=True;m._startup_touch_process=True
        m._application_paused=False;m._application_focused=True
        m.is_inside_tree=lambda:m.tree;m.get_parent=lambda:None;m.is_node_ready=lambda:m.initialized
        m.has_method=lambda key:hasattr(m,key)
        m.add_child=lambda node:setattr(node,"parent",m)
        m.player=Stub(book,enabled=True,physics=True,swimming=False,avatar=Stub(book),camera=Stub(book))
        m.controls=Stub(book,enabled=True,event=True,tick=True,phone_focus=False)
        m.settings_panel=Stub(book,visible=False)
        m.life=Stub(book,save_enabled=True);m.village=Stub(book,save_enabled=True)
        m.products=p;p.game=m;p.parent=m;p.get_parent=lambda:p.parent
        p.lan=Stub(book,state="offline",_enet=None)
        p.phone=Stub(book,event=True,focus_mode=False);p.car_camera=Stub(book);p.vehicle=Stub(book)
        p._startup_phone_parked=False;p._startup_phone_input=False;p._phone_focus_pending=False
        p._ready_complete=True;p._paused=False;p.transition=False;p.seat=-1
        p._clear_pending_hand=lambda:None;p._update_remote_control_watchdog=lambda:book.append("watchdog")
        mark=Stub(book,mark=True)
        cp=Stub(book,status="armed",enabled=False,path=GString("user://OROM-world-v2-slot-02.save"),script=fake_script)
        g=Stub(book)
        if armed is not None:
            p.lan=ManagedOfflineStatus(book,parent=p,state="offline",_enet=None)
            p.phone=None
            need(m.prepare_startup_input(armed,9,cp.path,GString("c"*64),mark,cp,g),"valid detached opt-in")
            need(m._startup_resident_before_attach(m.life,"living_world") and
                 m._startup_resident_before_attach(m.village,"village_residents"),"strict detached sidecar guards")
            m.tree=True
            need(m._startup_attach_owned_checkpoint(),"only pre-held checkpoint attached")
            m._startup_hold_nodes(True)
            m.initialized=True
        return m,p,cp,mark

    # Reproduce actual unguarded #90 frame, Phone's synchronous update, and Main settings fallback.
    s,p,_,_=fake(a0,b0)
    for route in (lambda:p._physics_process(.02),lambda:p._phone_state(False,False),s._toggle_settings):
        s.settings_panel.visible=(route==s._toggle_settings)
        s.player.enabled=False;s.controls.enabled=False
        route()
        need(s.player.enabled and s.controls.enabled,"stock re-enable not reproduced")
    count=0
    for mode,status,witness in (("new","held","place_once"),("continue","restored","checkpoint_restored")):
        m,p,cp,owner=fake(main,prod,mode)
        def frozen():
            return not (m.player.enabled or m.player.physics or m.controls.enabled or m.controls.event
                        or m.controls.tick or (p.phone is not None and p.phone.event))
        book.clear()
        cp.status=status
        for route in (lambda:p._physics_process(.02),lambda:p._phone_state(False,False),
                      lambda:p._phone_state(True,True),m._toggle_settings,p._update_input):
            m.player.enabled=True;m.controls.enabled=True # model accidental legacy assignment
            route()
            need(frozen(),"unsafe managed resume")
            count+=1
        need("watchdog" not in book and "camera" not in book and "avatar" not in book,"held callback had world effect")
        # A delayed/direct callback is not an admission, even with an earlier parked phone object.
        p.phone=Stub(book,event=True,focus_mode=False)
        p._startup_phone_input=True
        p._startup_phone_parked=True
        need(not p.startup_restore_phone_input() and not p.phone.event and p._startup_phone_parked,
             "direct held phone restore bypass")
        p.phone=None
        count+=1
        for changed,w,expected,ticket,proof in (
            (Stub(book,mark=False),witness,cp,9,"c"*64),(owner,"checkpoint_owned",cp,9,"c"*64),
            (owner,witness,Stub(book),9,"c"*64),(owner,witness,cp,8,"c"*64),(owner,witness,cp,9,"d"*64)):
            need(not m.admit_startup_input(changed,ticket,cp.path,GString(proof),expected,w) and frozen(),"mismatched release")
            count+=1
        for blocker in ("_application_paused","_application_focused"):
            original=getattr(m,blocker);setattr(m,blocker,not original)
            need(not m.admit_startup_input(owner,9,cp.path,GString("c"*64),cp,witness) and frozen(),"wrong OS state admitted")
            setattr(m,blocker,original);count+=1
        need(m.admit_startup_input(owner,9,cp.path,GString("c"*64),cp,witness),"verified read-only admission refused")
        need(m.player.enabled and m.player.physics and m.controls.enabled and m.controls.event and m.controls.tick and
             p.phone is None and not cp.enabled and not m.life.save_enabled and not m.village.save_enabled,"split permission went wrong")
        need(not m.admit_startup_input(owner,9,cp.path,GString("c"*64),cp,witness) and m.controls.event,
             "stale admission disrupted valid world")
        count+=2
        p.lan.state="connected";p._update_input()
        need(frozen() and m.startup_input_status()==Gate.REVOKED,"foreign session didn't cancel local input")
        p.lan.state="offline";p._update_input()
        need(frozen(),"offline fallback re-opened a consumed launch")
        p.phone=Stub(book,event=True,focus_mode=False)
        p._startup_phone_input=True
        p._startup_phone_parked=True
        need(not p.startup_restore_phone_input() and not p.phone.event,"revoked phone processing restored")
        count+=3
    m,p,cp,owner=fake(main,prod)
    need(not m.prepare_startup_input("new",3,Gate.DEFAULT_PATH,GString("c"*64),owner,cp,Stub(book))
         and m.startup_input_is_managed(),"bad New fallback")
    m,p,cp,owner=fake(main,prod)
    need(m.prepare_startup_input("lan_guest",2,GString(""),GString(""),owner)
         and not m._startup_attach_owned_checkpoint() and m.startup_hold_input_if_needed(),"LAN attached world")
    m,p,cp,owner=fake(main,prod)
    cp.script=object()
    need(not m.prepare_startup_input("new",3,cp.path,GString("c"*64),owner,cp,Stub(book))
         and m.startup_input_is_managed(),"structural checkpoint impostor accepted")
    count+=3
    return count


def source_checks(stock,out):
    a=functions(out["game/main.gd"]);b=functions(out["game/product_world.gd"])
    for f in ("_handle_action","_toggle_settings","_interaction_performed","_rural_service_requested"):
        need("startup_hold_input_if_needed()" in a[f],"missing Main event hold "+f)
    for f in ("_physics_process","_process","_phone_state","_update_input","handle_action","_try_phone_focus"):
        need("_startup_blocks_input()" in b[f],"missing Product path hold "+f)
    need("if startup_input_is_managed()" in a["_ready"] and "elif " not in a["_startup_attach_owned_checkpoint"],
         "unguarded legacy fallthrough")
    for fn,child in (("_create_player","player"),("_create_ui","controls")):
        s=a[fn]
        need(s.index(child+".enabled = false")<s.index("add_child("+child+")")<s.index("_startup_hold_nodes()"),fn)
    z=a["_ready"]
    for child,kind in (("life","living_world"),("village","village_residents")):
        need(z.index(f'_startup_resident_before_attach({child},"{kind}")')<z.index("add_child("+child+")"),child+" sidecar late")
    need(".admit_managed_solo(" not in a["admit_startup_input"] and "_startup_read_only()" in a["admit_startup_input"],
         "input release armed saves")
    need("startup_input_is_managed()" in a["_save_settings"] and "startup_input_is_managed()" in b["_can_start_session"],
         "legacy writes or transport may arm inside held route")
    for old,name in ((stock["game/main.gd"],"main"),(stock["game/product_world.gd"],"product")):
        need("startup_input_is_managed()" not in old,"non-exact already patched "+name)
    whole=out["game/product_world.gd"]
    offline=whole.split("class ManagedOfflineStatus extends Node:",1)[1].split("\nvar game\n",1)[0]
    need("signal status_changed" in offline and "signal peer_left" in offline and 'get: return "offline"' in offline
         and not re.search(r"FileAccess|DirAccess|ENet|load\(|_ready\(|Audio",offline),"offline projection has auxiliary effects")
    setup=b["setup"]; lane=b["_setup_legacy_handheld_and_lan"]
    need("lan = ManagedOfflineStatus.new()" in setup and "add_child(lan)" in setup and
         "_setup_legacy_handheld_and_lan()" in setup and "Lan.new()" not in setup and "phone.setup" not in setup,
         "managed setup still shares stock auxiliary attach")
    need("Lan.new()" in lane and "add_child(lan)" in lane and "phone.setup" in lane,"stock auxiliary setup changed")
    need('game.startup_input_status()!="admitted"' in b["startup_restore_phone_input"] and
         "game.startup_hold_input_if_needed()" in b["startup_restore_phone_input"],"source restore guard absent")
    need("get_script()==WorldSave" in a["_startup_detached_checkpoint_ok"] and
         "get_script()==WorldSave" in a["_startup_checkpoint_bound"],"receiver script not exact")
    return 23


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stock",type=Path,required=True)
    p.add_argument("--parser-dir",type=Path)
    a=p.parse_args()
    stock=builder.preimages(a.stock); patched=builder.transformed(stock)
    need(builder.diff(stock,patched)==(ROOT/"handoff/startup-input-held.patch").read_text(),"patch replay changed")
    gatepath=ROOT/"game/lr102_startup_input_gate.gd"
    Gate=translator(gatepath.read_text(),"Gate")
    staged,needs=gate_matrix(Gate)
    simulated=dry_run(Gate,patched,stock)
    source=source_checks(stock,patched)
    syntax=0
    if a.parser_dir:
        with tempfile.TemporaryDirectory(prefix="orom-arbiter-parser-") as tmp:
            paths=[str(gatepath),str(ROOT/"qa/lr102_input_gate_native_test.gd")]
            for name,text in patched.items():
                f=Path(tmp)/Path(name).name;f.write_text(text);paths.append(str(f))
            e=os.environ|{"PYTHONPATH":str(a.parser_dir),"PYTHONDONTWRITEBYTECODE":"1"}
            subprocess.run([sys.executable,"-B",str(a.parser_dir/"bin/gdparse"),*paths],env=e,check=True,
                           capture_output=True)
            syntax=len(paths)
    print(json.dumps({"exact_input_blobs":len(stock),"patch_paths":sorted(patched),"stock_early_enable_paths_reproduced":3,
                      "gate_setup_combinations":staged,"gate_release_combinations":needs,"extracted_callback_controls":simulated,
                      "static_contract_controls":source,"standalone_parsed":syntax,"world_save_modified":False,
                      "engine_executed":False,"integration_verified":False,"device_verified":False,
                      "source_only":True},sort_keys=True,indent=2))

if __name__=="__main__":main()
