#!/usr/bin/env python3
"""Independent exact LR106 livestock v2.1 paper-motion audit; no Godot or native fixture."""
from dataclasses import dataclass
from fractions import Fraction as F
import argparse, copy, hashlib, itertools as it, json, math as m, os, pathlib, re, struct, subprocess, sys, types

H2="e83ed2b69162c9642dfd884429407bb2e4d97c72560be3f3064d52c899653d9f"
H21="e6593dbb357aca9cd6a8f8cc46b5906c104cafcd7dbca980efb5508b25470bba"
RP2="3c6d8a7f14038c15c3c45288bf94dbe4d2e52fb43e3b3a4efc22d963926b6253"
S2="6392fc84105ec7969f41f724a9534ca8b92a22b8633c01c11fc709c7d4555988"
SITE_LOCK="57f7f9ccb536b5fb56d93a37f808de9666cee27232aa4e4a4ec3a0f5f383ab5f"
MR="0c7d1d1303d8a9222a1afd027af366876aa32d6558e9a24e9f7c581513893b41"
TRAVEL="e0bef3d166534d3a65f11a1009449655ff955e4ae012b5ba356f061acdfa1fb0"
TRAVEL_M="403ad4256ef91be3d1242eceb72b1dcc1b7224aa76d9ccf77dcad3fa66175bf6"
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
P021="870bc3b11228538cc36c0acf0bd657d8b723c0ba"
P023="39d5387244ea1eea582305d71ae207cd79af45bb"
RICH="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
OWNER="7b36ad06126304417e9453978838509971eb0a41"
SCRIPTS=("corrected_geometry.gd","preview_needs.gd","preview_cohort.gd")
PRIMARY={"rect2_h":"2ba59fde3529a98fc98bcd3969e934a6048db897",
         "vector2_h":"98207474a3b02477a59508fc3d1406b26db1f8f0",
         "math_defs_h":"5a9be58c29a1c548115c192ae5c7f45a13d77251"}
N=r"([+-]?(?:\d+(?:\.\d*)?|\.\d+))"

class Reject(RuntimeError): pass
def need(v,r):
    if not v: raise Reject(r)
def sha(b): return hashlib.sha256(b).hexdigest()
def blob(b): return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
def raw(p,d):
    p=p.absolute()
    need(p==p.resolve() and p.is_file() and p.stat().st_size<2**25,"non-regular exact input "+str(p))
    b=p.read_bytes(); need((blob if len(d)==40 else sha)(b)==d,"exact byte drift: "+str(p))
    return b
def package(p,d,count,size):
    q=json.loads(raw(p/"freeze-manifest.json",d)); e=q["entries"]
    need(len(e)==count and sum(x["bytes"] for x in e.values())==q["candidate_total_bytes"]==size
         and q["native_mount_allowed"] is False and q.get("native_actually_placed",0 if count==10 else None)==0,"bad site freeze")
    found={k:raw(p/k,x["sha256"]) for k,x in e.items()}
    need(all(len(v)==e[k]["bytes"] for k,v in found.items()),"byte length in freeze")
    return q,found
def f32(x): return struct.unpack("<f",struct.pack("<f",x))[0]
def f64(x): return float(x)
def geom_types(real):
    @dataclass(frozen=True)
    class Vec:
        x:float
        y:float
        def __post_init__(self):
            object.__setattr__(self,"x",real(self.x)); object.__setattr__(self,"y",real(self.y))
        def __add__(self,b):return Vec(self.x+b.x,self.y+b.y)
        def __sub__(self,b):return Vec(self.x-b.x,self.y-b.y)
        def __mul__(self,k):
            k=real(k)
            return Vec(self.x*k,self.y*k)
        def is_finite(self):return m.isfinite(self.x) and m.isfinite(self.y)
        def distance_to(self,b):
            u,v=real(self.x-b.x),real(self.y-b.y)
            return real(m.sqrt(real(real(u*u)+real(v*v))))
        def lerp(self,b,t):return self+(b-self)*t
        def normalized(self):
            n=self.distance_to(Vec(0,0)); return Vec(self.x/n,self.y/n) if n else Vec(0,0)
        def move_toward(self,b,k):
            k=real(k); d=b-self; s=d.distance_to(Vec(0,0))
            return b if s<=k or s<1e-5 else self+Vec(d.x/s,d.y/s)*k
    @dataclass(frozen=True)
    class Rect:
        x:float; y:float; w:float; h:float
        def __post_init__(self):
            for k in ("x","y","w","h"):object.__setattr__(self,k,real(getattr(self,k)))
        @property
        def position(self):return Vec(self.x,self.y)
        @property
        def end(self):return Vec(self.x+self.w,self.y+self.h)
        def grow(self,d):
            d=real(d); return Rect(self.x-d,self.y-d,self.w+real(d*2),self.h+real(d*2))
        def has_point(self,v):
            return self.x<=v.x<self.end.x and self.y<=v.y<self.end.y
    return Vec,Rect
def compile_fragments(s,V,R,binding=None):
    # Exact immutable code only. Translate GDScript syntax and first-order
    # numeric constructors, not predicates, algorithms, data or assignments.
    active="\n".join(ln.split("#",1)[0] for ln in s.splitlines())
    need(active.startswith("extends RefCounted\n") and not re.search(
        r"\b(FileAccess|DirAccess|OS|ResourceLoader|Node|Node3D|SceneTree|Input|add_child|AudioStream|rpc)\b|user://",active),
        "source supplied non-paper action")
    declared=re.findall(r"(?m)^var (_\w+)",active)
    # The only authorized preloads are the same isolated package geometry.
    active=re.sub(r'(?m)^const (?:Geo|Geometry)=preload\("res://game/lr106_livestock_v(?:2|21)/corrected_geometry.gd"\)\s*$',"",active)
    need(not re.search(r"\bpreload\b",active),"unexpected preload")
    active=re.sub(r"_(axis_interval)\([^()\n]*,\n\s+(_axis_interval\()",lambda q:q[0].splitlines()[0]+q[2],active)
    rows=[]
    for ln in active.splitlines():
        v=ln.strip()
        if not v or v.startswith(("extends ","@warning_ignore")):continue
        i=len(ln)-len(ln.lstrip("\t"))
        if (m1:=re.fullmatch(r"(?:static )?func (\w+)\(([^)]*)\) -> [\w]+:",v)):
            params=[]
            for arg in filter(None,m1[2].split(",")):
                head,eq,d=arg.partition("="); params.append(head.split(":")[0].strip()+eq+d)
            rows.append("def "+m1[1]+"("+",".join(params)+"):")
            if declared:rows.append("    global "+",".join(declared))
            continue
        if (m1:=re.fullmatch(r"var (\w+)\s*:\s*RefCounted",v)):v=m1[1]+" = None"
        v=re.sub(r"^(?:const|var) (\w+)(?:\s*:\s*[\w\[\]]+)?\s*:?=\s*",r"\1 = ",v)
        v=v.replace("RefCounted.new()","mint()").replace("not verify_metadata.is_valid()","not callable(verify_metadata)")
        v=v.replace("verify_metadata.call(","verify_metadata(").replace("not ok is bool","type(ok) is not bool")
        v=v.replace("(_minute/1440)","(_minute//1440)")
        v=re.sub(r"\b(true|false|null)\b",lambda q:{"true":"True","false":"False","null":"None"}[q[0]],v)
        v=re.sub(r"(\w+(?:\.\w+)*)\.size\(\)",r"len(\1)",v); v=re.sub(r"(\w+)\.is_empty\(\)",r"empty(\1)",v)
        v=re.sub(r"(\w+(?:\.\w+)*)\.duplicate\((?:True)?\)",r"clone(\1)",v)
        v=re.sub(r"\b(r|_rows\[(?:i|j)\])\.(\w+)",r'\1["\2"]',v)
        if (m1:=re.fullmatch(r"for (\w+)(?::\s*\w+)? in (.*):(.*)",v)):
            v=f"for {m1[1]} in each({m1[2]}):{m1[3]}"
        rows.append("    "*i+v)
    safe={k:v for k,v in (("type",type),("bool",bool),("abs",abs),("int",int),("float",float),
          ("range",range),("len",len),("callable",callable))}
    env={"__builtins__":safe,"Vector2":V,"Rect2":R,"Geo":binding,"Geometry":binding,"mint":object,
         "maxi":max,"maxf":max,"mini":min,"minf":min,"ceili":m.ceil,"absf":abs,"is_finite":m.isfinite,
         "lerpf":lambda a,b,t:a+(b-a)*t,"clampf":lambda x,a,b:max(a,min(x,b)),
         "empty":lambda x:not x,"clone":copy.deepcopy,"each":lambda e:range(e) if type(e) is int else e}
    code="\n".join(rows)
    try: exec(compile(code,"<exact immutable Inert GDScript projection>","exec"),env)
    except SyntaxError as e: raise Reject("cannot project line: "+repr(code.splitlines()[e.lineno-1])) from e
    return env
def fit(g,V,axis_bits):
    # Each half-space is (axis, sign, bound, strict), read as sign*x <= bound.
    def box_limits(r):
        a=r.position; b=r.end
        return [(0,-1,-F(a.x),False),(0,1,F(b.x),True),
                (1,-1,-F(a.y),False),(1,1,F(b.y),True)]
    pen=box_limits(g.PEN.grow(-.34))
    a,b=g.PORTAL.x,g.PORTAL.y
    room=box_limits(g.BARN.grow(-.26))
    door=[(0,-1,-F(a-.30),False),(0,1,F(a),True),(1,-1,-F(b-.36),False),(1,1,F(b+.36),False)]
    ext=(0,1,F(a),True)
    troughs=(box_limits(g.IN_TROUGH.grow(.31)),box_limits(g.OUT_TROUGH.grow(.31)))
    def neg(z):return z[0],-z[1],-z[2],not z[3]
    # Every bad point is outside the convex pen, inside either closed-side
    # solid, or west of the portal and outside BOTH the room and doorway. The
    # last term is distributed into 16 exact conjunctions, no sample spacing.
    bads=[(neg(x),) for x in pen]+list(troughs)+[(ext,neg(u),neg(v)) for u,v in it.product(room,door)]
    return bads
def violates_oracle(a,b,regions):
    p=tuple(map(F,(a.x,a.y))); d=tuple(F(y)-x for x,y in zip(p,(b.x,b.y)))
    for region in regions:
        lower=(F(0),False); upper=(F(1),True)
        for i,direction,bound,strict in region:
            A=direction*d[i]; B=bound-direction*p[i]
            if A==0:
                if B<0 or (B==0 and strict):break
                continue
            q=B/A
            if A>0:upper=min(upper,(q,not strict),key=lambda z:(z[0],0 if z[1] else -1))
            else:lower=max(lower,(q,strict))
        else:
            # Upper tuple uses inclusive sign after min tie-break above.
            # Its default cap also belongs to the continuous segment.
            if lower[0]<upper[0] or (lower[0]==upper[0] and not lower[1] and upper[1]): return True
    return False
def capsule_oracle(a,b,p,t):
    u,v=(F(b.x)-F(a.x),F(b.y)-F(a.y))
    dx,dy=(F(a.x)-F(p.x),F(a.y)-F(p.y))
    A=u*u+v*v; B=2*(u*dx+v*dy); C=dx*dx+dy*dy-F(t)**2
    # A*t²+B*t+C < 0 somewhere on the closed interval iff an endpoint
    # is negative, or stationary point is interior and discriminant positive.
    return min(C,A+B+C)>=0 and not (0 < -B < 2*A and B*B>4*A*C)
def witness_both(old,new,eold,enew,V,exact):
    a,b=V(2.73,2.87),V(3.03,2.844); i=a.lerp(b,.1)
    need(old["segment_clear"](a,b) is True and not old["area_ok"](i)
         and new["area_ok"](a) and new["area_ok"](b) and not new["area_ok"](i)
         and not new["segment_clear"](a,b) and not new["segment_clear"](b,a),"old chord not restored/new chord not blocked")
    A,B,C=V(3.84,1.02),V(4.23,1.02),V(4.035,1.47)
    def run(e,starter=A):
        need(e["begin_paper"](),"replay old/new source did not initialize")
        for q,p in zip(e["_rows"],(starter,C,V(8.3,2.2))):q.update(at=p,hunger=100,thirst=30)
        e["_advance_one"](0,False)
        return e["_rows"][0]["at"]
    old_after=run(eold); new_after=run(enew)
    need(abs(old_after.x-B.x)<1e-6 and abs(old_after.y-B.y)<1e-6 and new_after==A
         and violates_oracle(a,b,exact) and not capsule_oracle(A,B,C,.46),"old near-neighbor crossing not blocked")
    return {"old_corner_accepted":True,"corrected_both_directions_refused":True,
      "forbidden_t":.1,"forbidden_uv":tuple(round(x,6) for x in (i.x,i.y)),"old_actor_step":(round(old_after.x,6),round(old_after.y,6)),
      "corrected_actor_kept_initial_center":(round(new_after.x,6),round(new_after.y,6)),"old_modeled_gap_m":.45,"adult_radii_sum_m":.46,"strict_guard_m":.49}

def next_representable(x,d,bits):
    if bits==64:return m.nextafter(x,-m.inf if d<0 else m.inf)
    need(x>0,"control adjacent F32 requires positive scalar")
    u=struct.unpack("<I",struct.pack("<f",x))[0]+d
    return struct.unpack("<f",struct.pack("<I",u))[0]
def corpus(g,V,bits):
    ctx=types.SimpleNamespace(**g); neg=fit(ctx,V,bits)
    strong={"wall_cases":0,"wall_passes":0,"wall_refusals":0,"neighbor_cases":0,"neighbor_passes":0,"neighbor_refusals":0}
    # Quasi-random permutations over exact rational n/32 and n/256, including
    # a near-bank portal mesh and trough intersections; independent of author RNG.
    walk=[]
    for i in range(1531):
        walk.append((V(((71*i+43)%345-7)/32,((127*i+7)%186-5)/32),
                     V(((197*i+53)%337-4)/32,((233*i+31)%186-9)/32)))
    for i in range(1023):
        walk.append((V(((31*i+27)%141+649)/256,((229*i+56)%235+519)/256),
                     V(((61*i+17)%129+751)/256,((193*i+92)%238+518)/256)))
    for i in range(401):
        walk.append((V(((49*i+4)%174+1305)/256,((63*i+8)%302+77)/256),
                     V(((71*i+62)%239+1991)/256,((131*i+70)%315+80)/256)))
    # Deliberately include horizontal, vertical, stationary and reversed seam
    # cases, meaningful shape-boundary singletons and interval gaps.
    for x in (ctx.BARN.grow(-.26).end.x,ctx.PORTAL.x,ctx.OUT_TROUGH.grow(.31).position.x,ctx.OUT_TROUGH.grow(.31).end.x):
        n0=V(x,1.).x
        for u in [next_representable(n0,-1,bits),n0,next_representable(n0,1,bits)]:
            walk.extend(((V(u,1.35),V(u,3.45)),(V(u,2.5),V(u,2.5)),(V(u,.34),V(u,1.25))))
    for y in (ctx.PORTAL.y+.36,ctx.PORTAL.y-.36,ctx.BARN.grow(-.26).position.y,ctx.OUT_TROUGH.grow(.31).end.y):
        n0=V(1.,y).y
        for v in [next_representable(n0,-1,bits),n0,next_representable(n0,1,bits)]:
            walk.extend(((V(2.48,v),V(3.62,v)),(V(5.21,v),V(9.1,v)),(V(3.0,v),V(3.,v))))
    # Graze the actual barn-exit / allowed doorway's upper corner, not a
    # nominal midpoint or the much later x=3 outside-run start. Work in the
    # representable input grid selected for this projection.
    x_wall=ctx.BARN.grow(-.26).end.x
    for x,z in ((2.625,3.125),(2.68,3.03125),(2.7265625,3.2734375),(2.7,3.25),(2.671875,3.4765625)):
        a=V(x,2.875); b=V(z,2.8); pinch=(x_wall-a.x)/(b.x-a.x)
        y0=V(z,a.y+(ctx.PORTAL.y+.36-a.y)/pinch).y
        for y in (next_representable(y0,-1,bits),y0,next_representable(y0,1,bits)):
            walk.append((a,V(z,y)))
    misses=[]
    for a,b in walk:
        w=not violates_oracle(a,b,neg)
        f=g["segment_clear"](a,b); r=g["segment_clear"](b,a)
        strong["wall_cases"]+=1
        strong["wall_passes" if w else "wall_refusals"]+=1
        if f is not w or r is not w:
            pinch=(F(x_wall)-F(a.x))/(F(b.x)-F(a.x)) if a.x!=b.x else F(0)
            sight=(F(ctx.PORTAL.y+.36)-F(a.y))/(F(b.y)-F(a.y)) if a.y!=b.y else F(0)
            misses.append({"a":[a.x,a.y],"b":[b.x,b.y],"exact_oracle":w,"source_forward":f,"source_reverse":r,
                "nominal_upper_corner_signed_param_difference":float(sight-pinch)})
    ns=[]
    for i in range(2147):
        a,b,p=(V((x%157)/16,(y%117)/16) for x,y in
                ((13*i+41,71*i+2),(87*i+73,131*i+42),(59*i+47,179*i+29)))
        ns.append((a,b,p,.49 if i&1 else .42))
    for t in (.42,.49):
        near=V(1.,t).y
        for xy in (0.,.25,.5,1.,10.):
            for d in (-1,0,1):
                y=next_representable(near,d,bits) if d else near
                ns.extend(((V(0,0),V(1,0),V(xy,y),t),(V(0,0),V(0,0),V(xy,y),t),
                           (V(0,0),V(1,1),V(xy-y,xy+y),t)))
    # Actual adult and kid guard values, interior quadratic minimum, a
    # genuine <=.39 m adult step, and immediate representable neighbors.
    a,b=V(3.75,2.),V(3.9375,2.25)
    for t,at in it.product((.42,.49),(.125,.25,.375,.5,.625,.75,.875)):
        y0=V(1.,a.y+(b.y-a.y)*at+t*.6).y
        x0=V(a.x+(b.x-a.x)*at-t*.8,1.).x
        for dx,dy in it.product((-1,0,1),repeat=2):
            x=next_representable(x0,dx,bits) if dx else x0
            y=next_representable(y0,dy,bits) if dy else y0
            ns.append((a,b,V(x,y),t))
    ns.extend(((V(0,0),V(3,4),V(1.4,.2),1.),(V(0,0),V(3,4),V(1.4,.2),.49)))
    near_miss=[]
    for a,b,p,t in ns:
        w=capsule_oracle(a,b,p,t); f=g["neighbor_clear"](a,b,p,t); r=g["neighbor_clear"](b,a,p,t)
        strong["neighbor_cases"]+=1
        strong["neighbor_passes" if w else "neighbor_refusals"]+=1
        if (f,r)!=(w,w):
            ux,uy=F(b.x)-F(a.x),F(b.y)-F(a.y); dx,dy=F(a.x)-F(p.x),F(a.y)-F(p.y)
            A=ux*ux+uy*uy; B=2*(ux*dx+uy*dy); C=dx*dx+dy*dy-F(t)**2
            margin=(C-B*B/(4*A)) if 0 < -B < 2*A else min(C,A+B+C)
            near_miss.append({"a":[a.x,a.y],"b":[b.x,b.y],"neighbor":[p.x,p.y],"floor_m":t,
                "min_exact_squared_margin_m2":float(margin),"exact_oracle":w,"source_forward":f,"source_reverse":r})

    strong["doorway_models_differ_from_exact_binary_rational"]=misses
    strong["closest_models_differ_from_exact_binary_rational"]=near_miss
    need(strong["wall_passes"]>500 and strong["wall_refusals"]>500 and strong["neighbor_refusals"]>100,
         "too few labeled independent rational conditions")
    # Correctness at a prefix/one-point gap is a separate algorithmic boundary,
    # and is tested for all permutations rather than relying on one order.
    unions=[([[0,.5,True,False],[.5,1,False,True]],False),
            ([[0,.5,True,False],[.5,1,False,True],[.5,.5,True,True]],True),
            ([[0,.5,True,True],[.5,1,False,True]],True),
            ([[0,1,False,True],[.7,.8,True,True]],False),
            ([[0,1,True,False],[1,1,True,True]],True),
            ([[0,.399,True,True],[.4,.8,True,True],[.8,1,True,True]],False),
            ([[0,0,True,True],[0,.6,False,False],[.6,1,True,True]],True)]
    union_count=0
    for spans,w in unions:
        for perm in it.permutations(spans):
            union_count+=1
            need(g["_unit_covered"](perm)==w,"full union order or endpoint inclusivity mismatch")
    strong["ordered_union_edge_controls"]=union_count
    need(not g["neighbor_clear"](V(0,0),V(1,1),V(1,1),m.nan) and
         not g["neighbor_clear"](V(-m.inf,0),V(1,1),V(1,1),.49) and
         not g["neighbor_clear"](V(0,0),V(1,1),V(1,1),0) and
         not g["segment_clear"](V(m.nan,0),V(1,1)),"nonfinite scalar/vector guard changed")
    return strong
def fsum(p):return sum(r["debited_drinks"] for r in p["rows"])
def water(actual,nsrc,geometry,V,bits):
    ctx=types.SimpleNamespace(**geometry); ne=compile_fragments(nsrc,V,actual,ctx)
    need(ne["begin_paper"]() and not ne["begin_paper"](),"paper first entry")
    initial=ne["preview_value"](); prev=initial
    credits=0; ticks=900; moves=0; tested=0; min_gap={.49:8.,.42:8.}
    areas=fit(ctx,V,bits)
    for i in range(1,ticks+1):
        minute=350+i; rain=.15 if i<200 else .0
        need(ne["advance_paper"](i,minute,rain,.2,False),"valid care input rejected")
        after=ne["preview_value"](); oldwet=prev["indoor"]+prev["outdoor"]; wet=after["indoor"]+after["outdoor"]
        spent=oldwet-wet
        need(0<=spent==fsum(after)-fsum(prev) and after["native_bodies"]==0,"nonconserving tick")
        need((after["outdoor"] if i<200 or minute<420 or minute>=1020 else after["indoor"])==
             (prev["outdoor"] if i<200 or minute<420 or minute>=1020 else prev["indoor"]),"wrong zone debited")
        for j,(a,b) in enumerate(zip(prev["rows"],after["rows"])):
            a,b=a["at"],b["at"]
            if a==b:continue
            moves+=1
            need(not violates_oracle(a,b,areas),"accepted state move crosses forbidden interior")
            for k in range(len(after["rows"])):
                if j==k:continue
                p=(after["rows"] if k<j else prev["rows"])[k]["at"]
                floor=.42 if 2 in (j,k) else .49
                need(capsule_oracle(a,b,p,floor),"accepted state move violated independent exact separation")
                u,v=b.x-a.x,b.y-a.y; d2=u*u+v*v; t=max(0.,min(1.,((p.x-a.x)*u+(p.y-a.y)*v)/d2))
                min_gap[floor]=min(min_gap[floor],m.hypot(p.x-(a.x+t*u),p.y-(a.y+t*v)))
                tested+=1
        day=minute%1440; window=next((j for j,(a,b) in enumerate(((360,395),(720,755),(1060,1095))) if a<=day<b),-1)
        epoch=(minute//1440)*3+window
        if window>=0 and ne["paper_refill"](epoch):
            nxt=ne["preview_value"]()
            credits+=nxt["indoor"]+nxt["outdoor"]-wet
            need(not ne["paper_refill"](epoch),"observed duplicate credit")
        prev=ne["preview_value"]()
    end=prev["indoor"]+prev["outdoor"]
    need(initial["indoor"]+initial["outdoor"]+credits-fsum(prev)==end,"independent full water debit ledger")
    need(not ne["advance_paper"](900,1250,0.,.1,False) and not ne["advance_paper"](901,1200,0.,.1,False)
         and not ne["advance_paper"](901,1250,m.nan,.1,False),"clock/NaN state guard")
    zeros={}
    for indoor in (True,False):
        q=compile_fragments(nsrc,V,actual,ctx); need(q["begin_paper"](),"short-stock boot")
        stands=(ctx.INSIDE_DRINK if indoor else ctx.OUTSIDE_DRINK)
        for row,a in zip(q["_rows"],stands): row.update(at=a,thirst=220)
        q["_water_in" if indoor else "_water_out"]=2
        for i in range(1,16):need(q["advance_paper"](i,370 if indoor else 600,0.,.1,indoor),"short-stock advance")
        v=q["preview_value"](); n="indoor" if indoor else "outdoor"
        need(fsum(v)==2 and v[n]==0 and v["outdoor" if indoor else "indoor"]==45 and sorted(x["thirst"] for x in v["rows"])==[228,228,250],
             "short-stock path gave free hydration or cross-zone debit")
        zeros[n]=fsum(v)
    return {"paper_ticks":ticks,"paper_nonzero_moves":moves,"stateful_crosschecked_neighbors":tested,
      "first_units":initial["indoor"]+initial["outdoor"],"refill_credits":credits,"debit_units":fsum(prev),"remaining":end,
      "zone_uses_at_short_stock":zeros,"nearest_exact_model_gap_m":{str(k):round(v,8) for k,v in min_gap.items()},
      "last_paper_animal_centers":{r["id"]:[round(r["at"].x,7),round(r["at"].y,7)] for r in prev["rows"]},"native_bodies":0}
def raw_git(db,*args):
    e=dict(os.environ,GIT_NO_LAZY_FETCH="1",GIT_NO_REPLACE_OBJECTS="1",GIT_CONFIG_GLOBAL="/dev/null",
        GIT_CONFIG_NOSYSTEM="1",GIT_OPTIONAL_LOCKS="0",GIT_TERMINAL_PROMPT="0")
    return subprocess.check_output(["git","--git-dir="+str(db),*args],env=e)
def bounds_current(a,s2,m21,prior,travel,checkin):
    need(raw_git(a.stock_git,"cat-file","commit",STOCK).startswith(("tree "+TREE+"\n").encode()),"exact publicly reconstructed stock tree")
    lr=raw_git(a.stock_git,"show",STOCK+":game/rural_layout.gd")
    need(blob(lr)=="9365c7a890a4db64a0b497e1300f4cdf64c15c48","public stock layout blob mismatch")
    rp=raw(a.v2/"reference/a627/rural_home_plots.gd",P021).decode(); raw(a.v2/"reference/a627/bogiston_p023_home.gd",P023)
    need('"id":"bog_infill_01","site":"bogiston","household":"household_p021","center":Vector2(-279,800)' in rp and
         "road.x<road.z+1.2" in rp and "if plot.center.x< -250.0 else PI/2.0" in rp,"p021 historical guard identity")
    need(all(x in travel for x in ("const BOG_HALF_WIDTH := 2.6","const BOG_SPUR := [Vector3(-294.0,34.0,800.0), Vector3(-250.0,34.0,800.0)]",
         "const BOG_BOUNDS := Rect2(-299.0,795.0,54.0,10.0)","static var _armed := false","static func arm_before_scene(")),
         "travel draft geometry or inert boot changed")
    def pseg(p,a,b):
        dx,dz=(b[0]-a[0],b[1]-a[1]); t=max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dz)/(dx*dx+dz*dz)))
        return m.hypot(p[0]-a[0]-t*dx,p[1]-a[1]-t*dz)
    r=lr.decode(); rr=r.split("const BASE_ROADS :=")[1].split("const RIDGE_ENTRY_Z")[0]
    d=[]
    for l in re.findall(r'"points":\[(.*?)\]',rr,re.S):
        pts=[(float(x),float(z)) for x,y,z in re.findall(r'Vector3\('+N+','+N+','+N+r'\)',l)]
        d.extend(pseg((-279,800),a,b) for a,b in zip(pts,pts[1:]))
    # The exact stock loop capsule's west bank is x=-262 at z=800;
    # no other first-tier loop or authored base road is closer.
    loop=abs(abs(-279-(-250))-12.)
    nearest=min(*d,loop); newer=round(pseg((-279,800),(-294,800),(-250,800)),12)
    overlap=(11.34*5.2)
    need(nearest==15. and newer==0. and newer<2.6+1.2 and checkin["blocked_cross_cut"]["holds_joint_mount"] is True
         and checkin["blocked_cross_cut"]["old_stock_road_nearest_m"]==nearest and checkin["blocked_cross_cut"]["overlay_road_nearest_m"]==newer,
         "computed p021/road compose conflict not preserved")
    need(m21["unchanged_external_site_sha256"]==S2 and m21["predecessor_v2_independent_peer_sha256"]==RP2
         and m21["stock"]==STOCK and m21["owner"]==OWNER and m21["travel_v2_p021_joint_hold_preserved"] is True
         and checkin["external_site_receipt_sha256"]==S2 and checkin["site_lock_sha256"]==SITE_LOCK
         and checkin["provisional_pen_xz"]==s2["transverse_parcel_xz"]
         and checkin["provisional_path_xz"]==s2["hypothesis_only_service_care_route"]
         and checkin["stock_public_90_commit"]==STOCK and checkin["may_mount"] is False
         and checkin["actual_any_save_write"] is False and checkin["actually_live_owned_animals"]==checkin["actually_mounted_enclosures"]==0
         and all(v is None for v in checkin["required_native_receipts"].values()),"site/native contract changed")
    g=prior["independent_reservation_geometry"]
    need(len(g["gaps"])==len(s2["known_reservations_and_clearances"])==40 and g["all_retained_rotated_historical_vehicle_count"]==17
         and g["v1_pad_m2"]==17.425 and g["v1_footway_m2"]==13.5 and g["v1_yard_link_cross_m"]==1.20
         and prior["actual_herd_or_enclosure_placed"]==0 and type(prior["actual_herd_or_enclosure_placed"]) is int,"40 reservations/old hard holds changed")
    return {"public90_layout_git_blob":blob(lr),"separate_a627_refs":{"commit":RICH,"p021_infill_blob":P021,"p023_blob":P023},
      "nearest_stock_road_at_p021_center_m":nearest,"proposed_feeder_at_same_center_m":newer,
      "proposed_cross_cut_overlap_m2":round(overlap,6),"cross_cut_composition_authorized":False,
      "original_site_exact_receipt":S2,"original_site_lock":SITE_LOCK,"prior_independent_exact_readback":RP2,
      "old_site_pad_footway_yard_link_refusals":[17.425,13.5,1.20],"preserved_reservation_count":40,"preserved_historical_rotated_bays":17}

def author_rehearsal(a,now):
    args=["tests/test_v21.py"]
    common=dict(os.environ,LR106_V21_STANDALONE_GDTOOLKIT=str(a.syntax_path),PYTHONDONTWRITEBYTECODE="1")
    loops={}
    for mode in ("-IB","-IOB"):
        receipt=subprocess.check_output([sys.executable,mode,*args,"--emit-receipt"],cwd=a.author,env=common)
        need(receipt==now["source-motion-receipt.json"] and sha(receipt)==MR,"author exact byte replay failed")
        suites=subprocess.run([sys.executable,mode,*args],cwd=a.author,env=common,stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True)
        msg=suites.stderr.decode(); need("Ran 8 tests" in msg and msg.rstrip().endswith("OK"),"author suite did not finish")
        loops[mode]=8
    args=[str(a.prior_peer/"independent_livestock.py"),"--author",str(a.v2),"--stock-git",str(a.stock_git),
      "--chekal",str(a.chekal),"--civic",str(a.civic)]
    old=raw(a.prior_peer/"independent-livestock-v2.json",RP2)
    for mode in ("-IB","-IOB"):
        need(subprocess.check_output([sys.executable,mode,*args],env=common)==old,"prior 40-cut independent evidence exact replay failed")
    return loops
def main():
    ap=argparse.ArgumentParser(description=__doc__)
    for arg in ("author","v2","prior-peer","stock-git","chekal","civic","travel","syntax-path","godot-math-source"):
        ap.add_argument("--"+arg,required=True,type=pathlib.Path)
    a=ap.parse_args()
    m2,old=package(a.v2,H2,10,61340)
    m21,now=package(a.author,H21,8,47476)
    need({p.relative_to(a.author).as_posix() for p in a.author.rglob("*") if p.is_file()}==
        (set(now)|{"freeze-manifest.json"}),"candidate contains unapproved extra content")
    motion=json.loads(raw(a.author/"source-motion-receipt.json",MR))
    src_site=json.loads(raw(a.v2/"site-source-receipt.json",S2))
    raw(a.v2/"site-source.lock.json",SITE_LOCK)
    handoff=json.loads(now["site-handoff.NON_RUNNABLE.json"])
    tman=json.loads(raw(a.travel/"freeze-manifest.json",TRAVEL_M))
    road=raw(a.travel/"game/lr106_travel/travel_spine.gd",TRAVEL).decode()
    need(tman["baseline_commit"]==STOCK and tman["source_only_default_off"] is True,"overbroad approved travel role")
    lead=raw(a.prior_peer/"independent-livestock-v2.json",RP2)
    raw(a.prior_peer/"independent_livestock.py","617e14d02ace0962e57ffda2fe81a7c4409b0ba142a794e0b59833f62f91793d")
    p021=bounds_current(a,src_site,m21,json.loads(lead),road,handoff)
    rect=raw(a.godot_math_source/"rect2.h",PRIMARY["rect2_h"]).decode()
    vec=raw(a.godot_math_source/"vector2.h",PRIMARY["vector2_h"]).decode()
    defs=raw(a.godot_math_source/"math_defs.h",PRIMARY["math_defs_h"]).decode()
    need(all(x in rect for x in ("inline bool has_point(const Point2 &p_point) const","p_point.x >= (position.x + size.x)",
       "size.width += p_amount * 2;","return position + size;")) and
       "Vector2 move_toward(const Vector2 &p_to, real_t p_delta) const;" in vec and "#ifdef REAL_T_IS_DOUBLE" in defs and
       "typedef double real_t;" in defs and "typedef float real_t;" in defs,"tagged standard-precision Rect2/Vector2 semantics")
    prev,prior_needs,prior_group=(old["game/lr106_livestock_v2/"+k].decode() for k in SCRIPTS)
    latest,needs,group=(now["game/lr106_livestock_v21/"+k].decode() for k in SCRIPTS)
    need(re.findall(r"(?m)^const .*",prev)==re.findall(r"(?m)^const .*",latest)
         and group.replace("lr106_livestock_v21/","lr106_livestock_v2/")==prior_group,
         "site constants or cohort lifecycle changed")
    fixed_hashes=[]
    for fn in ("begin_paper","_window","paper_refill","_local_goal","advance_paper","preview_value"):
        patt=rf"(?ms)^(?:static )?func {fn}\(.*?(?=^(?:static )?func |\Z)"
        s0,s1=re.search(patt,prior_needs)[0],re.search(patt,needs)[0]
        need(s0==s1,"outside scoped motion change: "+fn)
        fixed_hashes.append((fn,sha(s0.encode())))
    need(not re.search(r"\b(Engine|Input|Node|Node3D|SceneTree|DirAccess|FileAccess|ResourceLoader|create_tween|instantiate|add_child|AudioStream|push_error|rpc)\b|user://",
         "\n".join(l.split("#",1)[0] for l in (latest+needs+group).splitlines())),"noninert source effect leaked")
    modes={}
    for bits,real in ((64,f64),(32,f32)):
        V,R=geom_types(real)
        og=compile_fragments(prev,V,R); ng=compile_fragments(latest,V,R)
        pe=compile_fragments(prior_needs,V,R,types.SimpleNamespace(**og)); ne=compile_fragments(needs,V,R,types.SimpleNamespace(**ng))
        n=types.SimpleNamespace(**ng)
        # All capability-shaped claims are denied by the unchanged exact cohort.
        co=compile_fragments(group,V,R,n); status=co["admit_native"]({"native":True},"c"*64)
        need(status["admitted"] is False and status["attached_enclosures"]==0 and co["preview_status"]()["live_owned_animals"]==0
             and n.seed_intent()["native_admission"] is False and n.seed_intent()["verified_live_owner"] is False,"minted fake authority")
        b=witness_both(og,ng,pe,ne,V,fit(n,V,bits))
        c=corpus(ng,V,bits)
        w=water(R,needs,ng,V,bits)
        if bits==64:
            need((w["first_units"],w["refill_credits"],w["debit_units"],w["remaining"],w["paper_nonzero_moves"])==(90,152,197,45,126),
              "author approved water ledger and motion count changed")
            need(w["paper_nonzero_moves"]==motion["sequential_bookkeeping"]["committed_nonzero_paper_moves"],"receipt not exact model")
        modes[str(bits)]={"old_failures_and_real_source_corrections":b,"independent_rational_checks":c,"water_ledger":w}
    author=author_rehearsal(a,now)
    any_difference=any(c["independent_rational_checks"]["doorway_models_differ_from_exact_binary_rational"] or
                       c["independent_rational_checks"]["closest_models_differ_from_exact_binary_rational"] for c in modes.values())
    return {"schema":"orom.lr106.livestock-v2.1-independent-peer/1","candidate_manifest_sha256":H21,"candidate_motion_receipt_sha256":MR,
        "authority":"strictly isolated planar paper-model source; no placement, native role, gate latch, dynamic support, collision or actual animal lifecycle",
        "verdict":"EXACT_TWO_REPORTED_DRY_MOTION_DEFECTS_FIXED__NATIVE_AND_JOINT_TRAVEL_HOLD" if not any_difference else
        "TWO_REPORTED_DRY_MOTION_DEFECTS_FIXED__NUMERIC_BOUNDARY_QUALIFICATION_AND_NATIVE_HOLD",
        "no_engine_profile_world_or_author_changes":True,"native_herd_or_enclosure_count":0,
        "author_replay_tests_by_mode":author,"exact_candidate_leaf_files":m21["entries"],
        "site_provenance_and_p021_hold":p021,"immutable_needs_functions_sha256":dict(fixed_hashes),
        "tagged_godot_precision_source_not_native_execution":{"tag":"4.6.3-stable","files_git_sha":PRIMARY},
        "double_and_standard_vector_real_t_projections":modes}
if __name__=="__main__":
    try:
        result=main()
        print(json.dumps(result,ensure_ascii=False,indent=2,sort_keys=True,allow_nan=False))
    except (Reject,ValueError,TypeError,KeyError,AttributeError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr); raise SystemExit(2)
