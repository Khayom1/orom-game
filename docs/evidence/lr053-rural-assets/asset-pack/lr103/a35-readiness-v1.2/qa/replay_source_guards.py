#!/usr/bin/env python3
"""Execute a restricted translation of sibling GDScript policy fragments, not the Godot ABI."""
import ast
import hashlib
import io
import json
import math
from pathlib import Path
import re
import tokenize
from copy import deepcopy

HERE=Path(__file__).resolve().parent.parent

def need(ok,why):
    if not ok:
        raise ValueError(why)

class D(dict):
    def has(self,k):return k in self
    def size(self):return len(self)
    def is_empty(self):return not self
    def duplicate(self,deep=False):return wrap(deepcopy(self)) if deep else D(self)


class A(list):
    def size(self):return len(self)
    def is_empty(self):return not self
    def duplicate(self):return A(self)


class S(str):
    def length(self):return len(self)
    def is_empty(self):return not self
    def left(self,n):return S(self[:n])


class Vec:
    def __init__(self,x,y):self.x=x;self.y=y
    def __eq__(self,other):return type(other) is Vec and (self.x,self.y)==(other.x,other.y)
Vec.ZERO=Vec(0,0)


class Sig:
    def __init__(self):self.calls=[]
    def emit(self,*args):self.calls.append(args)


def wrap(x):
    if type(x) is dict:return D((k,wrap(v)) for k,v in x.items())
    if type(x) is list:return A(map(wrap,x))
    if type(x) is str:return S(x)
    return x


def is_gd(x,t):
    return type(x) is t


def translate(gd,kind,names):
    # Bounded parser for approved pure decision/timing fragments, not general GDScript.
    gs=re.sub(r"\\\s*\n[ \t]*"," ",gd)
    lines=[]
    pending="";depth=0
    for line in gs.splitlines():
        if not pending:pending=line
        else:pending+=" "+line.strip()
        base=re.sub(r'"[^"]*"',"",line.split("#",1)[0])
        depth+=sum(base.count(ch) for ch in "([{")-sum(base.count(ch) for ch in ")]}")
        if depth==0:
            lines.append(pending)
            pending=""
    need(not pending and depth==0,"uncharted continuation")
    fields={};constants={};blocks={};active=None
    for ln in lines:
        if not ln.strip() or ln.lstrip().startswith("#") or ln.startswith(("extends ","signal ")):continue
        if ln.startswith("const "):
            m=re.fullmatch(r"const (\w+) := (.*?)\s*(?:#.*)?",ln);need(m is not None,ln);constants[m[1]]=m[2] if m[1] != "STOCK_METER" else "null"
        elif ln.startswith("var "):
            m=re.fullmatch(r"var (\w+)(?:\s*:\s*[\w\[\]]+)?(?:\s*:?=\s*(.*))?",ln);need(m is not None,ln);fields[m[1]]=m[2] or "null"
        elif m:=re.fullmatch(r"(static )?func (\w+)\((.*)\) -> \w+:",ln):
            active=m[2]
            if active not in names:continue
            params=[]
            for q in m[3].split(",") if m[3] else []:
                z=re.fullmatch(r"\s*(\w+):\s*[\w.]+(?:\s*=\s*(.*))?\s*",q)
                need(z is not None,q);params.append([z[1],z[2]])
            blocks[active]=[m[1],params,[]]
        elif active in names:
            i=len(ln)-len(ln.lstrip("\t"));need(i>0,ln); body=ln[i:]
            m=re.fullmatch(r"var (\w+)(?:\s*:\s*[\w\[\]]+)?\s*:?=\s*(.*)",body)
            if m:body=m[1]+" = "+m[2]
            body=re.sub(r"^for (\w+): \w+ in ",r"for \1 in ",body)
            blocks[active][2].append((i,body))
    scope=set(constants)|set(fields)|set(names)|{"window_interrupted","window_ready"}
    def cv(line,ctx):
        line=re.sub(r'(\w+(?:\[[^\]]+\])*) is (int|bool|Dictionary|String|Vector2i)\b',r'is_gd(\1,\2)',line)
        tokens=[];pre=""
        for t in tokenize.generate_tokens(io.StringIO(line).readline):
            k=t.string
            if t.type==tokenize.NAME and pre!=".":
                if k in ctx:k="self."+k
                else:k={"true":"True","false":"False","null":"None","String":"S","Vector2i":"Vec",
                        "Dictionary":"D","PackedInt64Array":"A","mini":"min","maxi":"max",
                        "float":"float","floori":"floor","ceili":"ceil","absi":"abs","absf":"abs"}.get(k,k)
            tokens.append((t.type,k));pre=t.string
        return tokenize.untokenize(tokens).rstrip()
    code=["class Gov:"]+["    "+k+" = "+cv(v,set()) for k,v in constants.items()]+["    def __init__(self):"]
    for k,v in fields.items():code.append("        self."+k+" = "+cv(v,scope))
    if kind=="observer":code+=["        self.window_interrupted = Sig()","        self.window_ready = Sig()"]
    for k,(static,args,body) in blocks.items():
        if static:code.append("    @classmethod")
        code.append("    def "+k+"("+",".join(["self",*[a+("="+cv(b,set()) if b else "") for a,b in args]])+"):")
        locals_={a for a,b in args}
        locals_ |= {m[1] for _,l in body if (m:=re.match(r"(\w+)\s*=",l)) and m[1] not in scope}
        locals_ |= {m[1] for _,l in body if (m:=re.match(r"for (\w+) in ",l))}
        for i,v in body:code.append(" "*(4*(i+1))+cv(v,scope-locals_))
    need(set(blocks)==set(names),"missing bounded source method")
    tree=ast.parse("\n".join(code))
    # Methods are parsed only from the sibling authored files; no arbitrary script/path input.
    # Restrict the translated surfaces to pure locals, bounded arithmetic and explicit stubs.
    bad=(ast.Import,ast.ImportFrom,ast.With,ast.Try,ast.Lambda,ast.Global,ast.Nonlocal,ast.ClassDef,
         ast.Delete,ast.While,ast.Raise,ast.Await)
    allowed_calls=set(names)|{"wrap","Vec","D","A","S","Sig","is_gd","is_instance_valid","is_finite",
          "floor","ceil","min","max","abs","int","bool","float"}
    allowed_attrs=set(names)|{"get","has","size","is_empty","duplicate","clear","append","sort","emit","left"}
    for typed in (k for node in ast.walk(tree) if isinstance(node,ast.Call) for k in [node.func]):
        need((isinstance(typed,ast.Name) and typed.id in allowed_calls) or
             (isinstance(typed,ast.Attribute) and typed.attr in allowed_attrs),
             "unexpected translated call")
    need(not any(isinstance(n,bad) or isinstance(n,ast.Attribute) and n.attr.startswith("__")
                 for x in tree.body[0].body for n in ast.walk(x)),"unexpected independently translated operations")
    class W(ast.NodeTransformer):
        def w(self,n):
            return ast.copy_location(ast.Call(func=ast.Name(id="wrap",ctx=ast.Load()),args=[self.generic_visit(n)],keywords=[]),n)
        def visit_Dict(self,n):return self.w(n)
        def visit_List(self,n):return self.w(n)
        def visit_Constant(self,n):return self.w(n) if type(n.value) is str else n
    glob={"wrap":wrap,"D":D,"A":A,"S":S,"Vec":Vec,"Sig":Sig,"is_gd":is_gd,
          "is_instance_valid":lambda x:x is not None,"is_finite":math.isfinite,"floor":math.floor,"ceil":math.ceil,
          "__name__":"exact_source_fragment","__builtins__":{
              "__build_class__":__build_class__,"classmethod":classmethod,"min":min,"max":max,"abs":abs,
              "int":int,"bool":bool,"float":float}}
    exec(compile(ast.fix_missing_locations(W().visit(tree)),"<checked A35 source fragment>","exec"),glob)
    return glob["Gov"]



TRIAL = {"_shape","_bounded","balanced_budget","_profile_shape","_notice","_forget","arm","expect_window",
         "interrupt_window","cancel","_sample_shape","_blocked","observe","_no_worse_severe","_compare"}
WINDOW = {"request","invalidate","_stop","_foreground","_seen","_emit_window"}

def request(lease=17,epoch=6):
    return wrap({"lease":lease,"epoch":epoch,"route":"dense_fog","stock_scale":666,
        "context":{"cap_fps":120,"paced_goal_fps":60,"display_hz":120,"framebuffer":Vec(2340,1080),
                   "quality":1,"adaptive":True,"policy_token":64,"audio_enabled":True,
                   "npc_simulation":True,"streaming":True,"fog_original":True,"physics_ticks_per_second":60}})

def row(req,serial,scale,tail=(0,0,0),duration=2_500_000):
    a=scale==666
    return wrap({"lease":req["lease"],"epoch":req["epoch"],"route":req["route"],"context":deepcopy(req["context"]),
       "window":serial,"begin":300_000_000+serial*5_000_000,"end":300_000_000+serial*5_000_000+duration,
       "scale":scale,"complete":True,"foreground":True,"panel":False,"pace_confirmed":True,
       "stats":{"count":130,"duration_us":duration,"p95_us":24_100 if a else 20_600,
                "p99_us":34_100 if a else 24_400,"over_50ms":tail[0],"over_100ms":tail[1],
                "over_250ms":tail[2],"over_150pct_goal_budget":4},
       "draw_index_gaps":0,"observed_goal_fps":req["context"]["paced_goal_fps"],
       "timing_source":"monotonic_rendering_server_frame_post_draw","presentation_timing":False,
       "gpu_completion_timing":False,"thermal":{"status":0,"headroom_milli":401,
                   "sample_us":300_000_000+serial*5_000_000+duration-1_000_000},
       "physics_us":6200,"pss_peak":711_000_000,"rss_peak":865_000_000})

def main():
    controls=[]
    def check(result,tag):
        need(result,tag)
        controls.append(tag)
    src={fname:(HERE/"game/lr103_perf"/fname).read_bytes() for fname in
         ("a35_frame_windows.gd","a35_render_trial.gd")}
    O=translate(src["a35_frame_windows.gd"].decode(),"observer",WINDOW)
    T=translate(src["a35_render_trial.gd"].decode(),"trial",TRIAL)
    base=request()
    t=T()
    check(t.arm(base)["action"]=="hold","advice_opt_in_default_off")
    for key,val in (("quality",0),("quality",2),("adaptive",False)):
        bad=deepcopy(base);bad["context"][key]=val
        check(t.arm(bad,True)["reason"]=="balanced_adaptive_opt_in_only","bounded_quality_"+str(val))
    for key,val in (("fog_original",False),("audio_enabled",False),("streaming",False),
                    ("npc_simulation",False),("physics_ticks_per_second",30)):
        bad=deepcopy(base);bad["context"][key]=val
        check(t.arm(bad,True)["reason"]=="protected_render_or_simulation_profile_changed","protected_"+key)

    def begin(trial,req,serial,tail=(0,0,0)):
        k=req["lease"]; e=req["epoch"]
        need(trial.arm(req,True)["action"]=="await","fixture arm")
        need(trial.expect_window(k,e,serial,True)["window"]==serial,"fixture reserve")
        a=trial.observe(row(req,serial,666,tail),True)
        need(a["action"]=="trial_hint" and a["requested_scale_milli"]==606,"fixture baseline")

    check(t.arm(base,True)["action"]=="await","plan_explicit_opt_in")
    check(t.observe(row(base,1,666),True)["action"]=="hold","unreserved_packet_does_not_start")
    check(t.expect_window(17,6,1)["action"]=="hold","reservation_is_opt_in")
    check(t.expect_window(17,6,1,True)["window"]==1,"reserve_exact_serial")
    for key,val in (("window",2),("lease",18),("epoch",7),("epoch",5),("route",S("dense_clear")),
                    ("observed_goal_fps",30),("presentation_timing",True),("gpu_completion_timing",True),
                    ("draw_index_gaps",1),("timing_source",S("perfetto"))):
        bad=row(base,1,666);bad[key]=val
        check(t.observe(bad,True)["action"]=="hold","wrong_phase_source_"+key+"_"+str(val))
    broken=row(base,1,666);del broken["stats"]["over_250ms"]
    check(t.observe(broken,True)["action"]=="hold","missing_severe_counter_holds")
    broken=row(base,1,666);broken["stats"]["over_100ms"]=1
    check(t.observe(broken,True)["action"]=="hold","inconsistent_nested_tail_holds")
    check(t.interrupt_window(S("late"),17,6,2)["action"]=="hold","wrong_serial_interrupt_inert")
    got=t.observe(row(base,1,666),True)
    check((got["action"],got["window"],got["requested_scale_milli"])==("trial_hint",1,606),"exact_a0_after_rejected_rows")
    check(t.expect_window(17,6,1,True)["action"]=="hold","same_serial_not_reusable")
    check(t.expect_window(17,6,2,True)["window"]==2,"reserve_b")
    overlap=row(base,2,606);overlap["begin"]=304_000_000;overlap["end"]=306_500_000
    overlap["thermal"]["sample_us"]=306_000_000
    check(t.observe(overlap,True)["action"]=="hold","overlapping_aba_clock_inert")
    check(t.observe(row(base,2,606),True)["requested_scale_milli"]==666,"exact_b")
    check(t.expect_window(17,6,3,True)["window"]==3,"reserve_a1")
    check(t.observe(row(base,3,666),True)["reason"]=="matched_tail_gain_repeat_before_acceptance","complete_exact_bracket")
    check(t.arm(base,True)["reason"]=="stale_lease_or_epoch","retired_lease_rejected")
    check(t.arm(request(18,5),True)["reason"]=="stale_lease_or_epoch","greater_lease_no_epoch_rewind")
    check(t.arm(request(18,7),True)["action"]=="await","explicit_fresh_epoch")
    check(t.expect_window(18,7,3,True)["action"]=="hold","serial_global_across_leases")
    check(t.expect_window(18,7,4,True)["window"]==4,"fresh_epoch_reservation")
    check(t.interrupt_window(S("late"),17,6,4)["action"]=="hold","stale_lease_interrupt_inert")
    out=t.interrupt_window(S("current"),18,7,4)
    check((out["action"],out["window"],out["requested_scale_milli"])==("release",4,0),"exact_cut_no_automatic_raise")

    for key,val in (("display_hz",60),("framebuffer",Vec(1080,2340)),("policy_token",65),
                    ("audio_enabled",False),("physics_ticks_per_second",30),("quality",2)):
        t=T()
        need(t.arm(base,True)["action"]=="await" and t.expect_window(17,6,1,True)["window"]==1,"context trial")
        changed=row(base,1,666);changed["context"][key]=val
        result=t.observe(changed,True)
        check((result["action"],result["reason"],result["requested_scale_milli"])==
              ("release","live_render_context_or_policy_changed",0),"exact_live_context_"+key)

    for stock,bad,code in (((2,0,0),(1,1,0),"over100"),((2,2,0),(1,1,1),"over250")):
        t=T();begin(t,base,1,stock)
        need(t.expect_window(17,6,2,True)["window"]==2,"expected B")
        out=t.observe(row(base,2,606,bad),True)
        check((out["action"],out["reason"],out["requested_scale_milli"])==
              ("release","intervention_severe_tail_no_automatic_raise",0),"severe_regression_inactive_at_p99_"+code)
    t=T();begin(t,base,1,(3,2,1))
    need(t.expect_window(17,6,2,True)["window"]==2,"expected B")
    check(t.observe(row(base,2,606,(1,1,1)),True)["action"]=="restore_hint","one_severe_matches_a0_rate")
    need(t.expect_window(17,6,3,True)["window"]==3,"expected A1")
    out=t.observe(row(base,3,666,(3,2,0)),True)
    check((out["reason"],out["requested_scale_milli"])==("returned_bracket_severe_tail_gain_refused",0),
          "a1_independent_severe_gate")
    check(T._no_worse_severe({"duration_us":4_000_000,"over_100ms":2,"over_250ms":2},
                            {"duration_us":2_000_000,"over_100ms":1,"over_250ms":1}),"equal_per_elapsed_severe_rate")
    check(not T._no_worse_severe({"duration_us":2_000_000,"over_100ms":1,"over_250ms":1},
                                {"duration_us":2_000_001,"over_100ms":1,"over_250ms":1}),"tiny_rate_increase_refused")

    o=O()
    check(not o.request(4,8,20,2_000_000,60,True),"observer_without_meter")
    # Surrogate for exact stock meter properties only; bind()/Godot signal API is not executed here.
    o._meter=D(foreground=True,enabled=False,capture_enabled=False)
    check(not o.request(4,8,20,2_000_000,60,True),"observer_does_not_enable_capture")
    o._meter["capture_enabled"]=True
    check(not o.request(4,8,20,2_000_000,60),"observer_default_off")
    check(o.request(4,8,20,2_000_000,60,True),"first_observer_scope")
    check(not o.invalidate(4,8,19,S("outside")),"observer_wrong_cancel_serial")
    check(o.invalidate(4,8,20,S("first")),"observer_exact_cancel_scope")
    check(o.window_interrupted.calls[-1]==("host_invalidated:first",4,8,20),"interruption_emits_retired_scope")
    check(not o.request(4,7,21,2_000_000,60,True),"same_lease_stale_epoch")
    check(o.request(4,9,21,2_000_000,60,True),"same_lease_authorized_newer_epoch")
    check(not o.invalidate(4,9,20,S("old")),"past_serial_ignored_with_new_epoch")
    o._meter["foreground"]=False;o._foreground(False)
    check(o.window_interrupted.calls[-1]==("foreground_lost_discard_entire_window",4,9,21),"lost_focus_exact_tuple")
    check(not o.request(5,10,22,2_000_000,60,True),"lost_focus_denies_capture")
    o._meter["foreground"]=True
    check(not o.request(5,8,22,2_000_000,60,True),"greater_lease_cannot_rewind_capture_epoch")
    check(o.request(5,10,22,2_000_000,60,True),"fresh_capture_scope")
    tick=4_000_000;draw=1
    o._seen(16,tick,draw)
    for i,delta in enumerate([50000,50001,100000,100001,250000,250001]+[16000]*85):
        tick+=delta;draw+=2 if i==9 else 1
        o._seen(delta/1000,tick,draw)
    packet=o.window_ready.calls[0][0]
    check(len(o.window_ready.calls)==1 and (packet["lease"],packet["epoch"],packet["window"],
          packet["observed_goal_fps"])==(5,10,22,60),"observer_ready_correlated_goal_and_scope")
    check(packet["stats"]["over_50ms"]==5 and packet["stats"]["over_100ms"]==3
          and packet["stats"]["over_250ms"]==1 and 250001 in packet["raw_interval_us"],"observer_preserves_severe_intervals")
    check(not packet["complete"] and packet["draw_index_gaps"]==1 and not packet["presentation_timing"]
          and not packet["gpu_completion_timing"],"gaps_not_presentation_or_gpu")
    need(len(controls)==len(set(controls)),"nonunique checks")
    print(json.dumps({"source_only":True,"native_engine_run":False,"method":"restricted_translated_source_fragments",
        "script_sha256":{k:hashlib.sha256(v).hexdigest() for k,v in src.items()},
        "methods_checked":{"observer":sorted(WINDOW),"advisory":sorted(TRIAL)},"passed":len(controls),
        "controls":controls},indent=2,sort_keys=True))

if __name__=="__main__":
    main()

