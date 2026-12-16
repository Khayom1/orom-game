#!/usr/bin/env python3
"""Peer LR-113-D source/analytic proof. No engine, compiler, profile or device file."""
import argparse
from collections import Counter
import hashlib
import itertools
import json
import math
from pathlib import Path
import re
import struct
import subprocess
import sys

C = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
T = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER = "28580bf13c9eeb0cde495abd7f51ccd08a826682"
AUTHOR = "orom-lr113-mobile-render-budget-source"
MAN = "c6af4594a13e2a4bc362a722705f4277df0e92985f82a79f5a6ff2de823fd5c8"
REPLAY = "64b7e782636e2441f6a3c4ea6e1584ab7bff7e1adf1efe0fec0e77d85962f8e8"
SUMS = "343d283539ab5bbd58805f3d2563c6547c4135cb88a8d0a43bdaeb69a751afd5"
A35 = "5fe5ba6e41e54571879bd5501f7983176c02f233"
PREFIX = "docs/evidence/lr053-rural-assets/asset-pack/lr103/a35-readiness-v1.2/"
STREAM = "shaders/rural_stream.gdshader"
CANDIDATE = "candidate/rural_stream_ring.fragment.txt"
PEER = Path(__file__).resolve().parent
ENV = {"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
       "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":"",
       "GIT_TERMINAL_PROMPT":"0"}


def ck(val, msg):
    if not val:
        raise RuntimeError(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def obj(kind, data):
    return hashlib.sha1((kind+" "+str(len(data))).encode()+bytes([0])+data).hexdigest()


def stat(path, expected=None):
    ck(path.is_file() and path.resolve() == path.absolute(), "only concrete named source: "+str(path))
    data=path.read_bytes()
    ck(expected is None or sha(data)==expected, "bad seal: "+str(path))
    return data


def source_run(root, db, parser):
    folder=root/AUTHOR
    manifest=json.loads(stat(folder/"freeze-manifest.json",MAN))
    archived=stat(folder/"source-replay.json",REPLAY)
    manifest_sizes=0
    for k,v in sorted(manifest["files"].items()):
        data=stat(folder/k,v["sha256"])
        ck(len(data)==v["bytes"],"author exact sizes")
        manifest_sizes+=len(data)
    lines=stat(folder/"SHA256SUMS",SUMS).decode().splitlines()
    ck(len(lines)==len(manifest["files"])+1 and
       {k:v for v,k in (l.split("  ",1) for l in lines)}==
       ({"freeze-manifest.json":MAN}|{k:v["sha256"] for k,v in manifest["files"].items()}) and
       manifest_sizes==manifest["sum_file_bytes"] and manifest["approved_native_or_whole_world"] is None and
       manifest["measured_physical_device_frames"]==0 and manifest["stock_or_J3_or_J4_changed"] is False,
       "author closure")
    flag="-IOB" if sys.flags.optimize else "-IB"
    ran=subprocess.run([sys.executable,flag,str(folder/"verify_render_source.py"),
                        "--shared",str(root),"--stock-git",str(db),"--parser-dir",str(parser)],
                       cwd=folder,capture_output=True,check=True,timeout=45).stdout
    ck(ran==archived,"byte-exact author oracle replay")
    return folder,manifest,json.loads(archived)


def stock_inventory(db, author_inventory):
    def read(*arg):
        return subprocess.run(["/usr/bin/git","-c","protocol.allow=never","--git-dir="+str(db),*arg],env=ENV,
                              capture_output=True,check=True,timeout=12).stdout
    raw=read("cat-file","commit",C)
    tree=read("cat-file","tree",T)
    ck(obj("commit",raw)==C and raw.splitlines()[0]==b"tree "+T.encode() and obj("tree",tree)==T,"historical tree")
    all_entries=read("ls-tree","-rz",T).split(b"\0")[:-1]
    entries={}
    for row in all_entries:
        m,p=row.split(b"\t")
        mode,kind,gitid=m.decode().split()
        p=p.decode()
        if ((p.startswith(("game/","shaders/")) and Path(p).suffix in {".gd",".tscn",".gdshader",".gdshaderinc"})
             or p in {"project.godot","qa/render_budget_capture.gd","docs/RENDER_BUDGET_17.md","docs/RENDER_WORK_05.md"}):
            ck(mode=="100644" and kind=="blob","source object types")
            raw=read("cat-file","blob",gitid)
            ck(obj("blob",raw)==gitid,"content object id for "+p)
            entries[p]=(gitid,raw)
    index={p:{"git_blob":g,"sha256":sha(b),"bytes":len(b)} for p,(g,b) in entries.items()}
    canonical=json.dumps(index,sort_keys=True,separators=(",",":")).encode()
    ck(len(index)==102 and sum(p.startswith(("game/","shaders/")) for p in index)==98 and
       sha(canonical)==author_inventory["all_pins_digest"],"independently identical stock closure")
    return {p:b.decode() for p,(g,b) in entries.items()},index,read


def published(root, folder, git):
    archived=json.loads(stat(folder/"published-a35-provenance.json"))
    actual=json.loads(stat(PEER/"public-a35-readback.json"))
    ck(actual["public_ref"]==archived["ref"]==A35 and actual["all_paths_in_evidence_only"] and
       len(actual["paths"])==17 and {PREFIX+p for p in actual["paths"]}==set(archived["paths"]),"public exact changed file scope")
    a=root/"orom-lr103-a35-perf-corrected/a35-readiness-v1.2"
    peer=root/"orom-lr103-a35-v12-peer"
    h=actual["rows"]
    ck(len(h)==3 and {x["name"] for x in h}==set(archived["readbacks"]),"named raw comparisons")
    for row in h:
        name=row["name"]
        local=(peer/Path(name).name) if name.startswith("peer/") else (a/name)
        raw=stat(local,row["sha256"])
        lock=archived["readbacks"][name]
        ck(lock["git_blob"]==row["git_blob"]==obj("blob",raw) and lock["bytes"]==row["bytes"]==len(raw) and
           lock["url"]==row["url"],"public content Git id/SHA/bytes: "+name)
    m=json.loads(stat(a/"freeze-manifest.json"))
    p=json.loads(stat(peer/"independent-a35-v1.2.json"))
    lock=json.loads(stat(a/"stock.lock.json",m["stock_lock_sha256"]))
    ck(lock["commit"]==C and lock["tree"]==T and len(lock["sources"])==18,"archived exact baseline declaration")
    for k,v in lock["sources"].items():
        raw=git("cat-file","blob",C+":"+k)
        ref=stat(root/"orom-lr103-a35-perf/reference"/k,v["sha256"])
        ck(raw==ref and obj("blob",raw)==v["git_blob"] and len(raw)==v["bytes"],"archived exact source bytes "+k)
    ck(m["synthetic"]["raw_intervals"]==p["portable_comparisons"]["intervals"]==10521 and
       m["synthetic"]["independently_witnessed_device_frames"]==0 and
       m["advisory_default_off"] and p["status"]=="ACCEPT_SOURCE_ONLY" and
       not p["real_A35_metrics"] and not p["Godot_started"],"historical device evidence is absent")
    return {"commit":A35,"changed_evidence_only":17,"direct_readback_remote_bytes":h,"locked_prior_baseline_files":18,
            "historical_synthetic_intervals":10521,"historical_real_A35_frames":0}


def function(s,name):
    line=re.search(r"(?m)^(?:static )?func "+re.escape(name)+r"\(.*",s)
    ck(line,"missing function "+name)
    return re.split(r"(?m)^(?:static )?func ",s[line.end():],maxsplit=1)[0]


def ring_source(s,folder,author):
    shader=s[STREAM]
    stock=re.search(r"(?m)^float ring\(vec4 impulse\) \{\n[^{}]+\}\n",shader).group()
    detached=stat(folder/CANDIDATE).decode()
    guard=" if (impulse.w == 0.0) { return 0.0; }\n"
    ck(detached.split("\n",1)[1]==stock.replace("\n","\n"+guard,1) and
       len(re.findall(r"\breturn\b",stock))==1 and len(re.findall(r"\breturn\b",detached))==2 and
       not re.search(r"\b(?:texture\w*|dFdx|dFdy|fwidth|discard|barrier)\b",stock),"guard-only arithmetic")
    ck(re.findall(r"\b[a-zA-Z_]\w*\(",stock)==["ring(","distance(","sin(","exp(","abs(","exp("],
       "exact protected cost-domain operation sites")
    ck("float radius=impulse.z*1.45;" in stock and "float d=distance(world_xz,impulse.xy);" in stock and
       "return sin((d-radius)*16.0)*exp(-abs(d-radius)*5.0)*exp(-impulse.z*.9)*impulse.w;" in stock,"step model operators")
    raw_defaults=re.findall(r"(?m)^uniform vec4 impulse_(\d+)=vec4\(([^)]+)\);$",shader)
    defaults=[tuple(float(y) for y in x.split(",")) for _,x in raw_defaults]
    calls=re.findall(r"\bring\(impulse_(\d+)\)",shader)
    ck(calls==[str(j) for j in range(6)]==[j for j,_ in raw_defaults] and defaults==[(0.,0.,100.,0.)]*6,
       "exact six defaults and call order")
    uses=[x.strip() for x in shader.splitlines() if re.search(r"\bimpact\b",x)]
    ck(len(uses)==3 and uses[0].startswith("float impact=ring(impulse_0)+") and
       uses[1].startswith("ALBEDO=mix(") and uses[1].endswith("+vec3(.12,.15,.12)*abs(impact);") and
       uses[2]=="NORMAL_MAP=normalize(vec3(wave+impact*.13,.02*cos(UV.y*13.0-clock_seconds*4.0)+impact*.08,1.0))*.5+.5;",
       "all impact use sites are closed and named")
    ck("ROUGHNESS=.4;SPECULAR=.28;METALLIC=0.0;" in shader and "ALPHA" not in shader,"no impact-driven alpha/material constants")
    ripple=s["game/ripple.gd"]
    ck("const LIFETIME: float = 6.0" in ripple and "var position: Vector2" in ripple and
       "var age: float = 100.0" in ripple and "var strength: float = 0.0" in ripple and
       "strength = clampf(power, 0.0, 1.0)" in function(ripple,"start") and
       "age = minf(age + maxf(delta, 0.0), 100.0)" in function(ripple,"advance") and
       "Vector4(position.x, position.y, age, strength if age < LIFETIME else 0.0)" in function(ripple,"shader_data"),
       "source stores CPU age/strength before Vector4 gate")
    rural=s["game/rural_world.gd"]; layout=s["game/rural_layout.gd"]
    ck("Rural.water_height(at.x,at.y)" in function(rural,"add_stream_ripple") and "at.y<=5.0" in function(rural,"add_stream_ripple") and
       "not is_finite(x) or not is_finite(z)" in function(layout,"water_height") and
       "_stream_impulses[i].advance(delta)" in function(rural,"_advance_stream") and
       '"impulse_%d"%i,_stream_impulses[i].shader_data()' in function(rural,"_advance_stream") and
       "st.set_uv(Vector2(at.x*.2,at.z*.2))" in function(rural,"_stream_triangle") and
       "Geometry2D.intersect_polygons(polygon,inland)" in function(rural,"_build_stream") and
       '[Vector2(-1000,5),Vector2(1000,5),Vector2(1000,2300),Vector2(-1000,2300)]' in function(rural,"_build_stream") and
       'preload("res://shaders/rural_stream.gdshader")' in function(rural,"_build_stream") and
       "if at.y>5.0:" in function(s["game/main.gd"],"_add_ripple"),
       "separate inland mesh, bounds, valid ingress and raster not assumed")
    ck(sha(stock.encode())==author["stock_fragment_sha256"] and sha(detached.encode())==author["detached_fragment_sha256"],"kernel digests")
    source=s["game/rural_layout.gd"].split("const STREAM :=",1)[1].split("const BASE_LANDMARKS",1)[0]
    vertices=[(float(x),float(z)) for x,y,z in
              (row.split(",") for row in re.findall(r"Vector3\(([^)]+)\)",source))]
    ck(len(vertices)==20 and vertices[-2:]==[(240.,5.),(234.,-24.)],"source centerline")
    return defaults, vertices, {"stock_ring_sha256":sha(stock.encode()),"only_guard_changed":True,
                                "actual_affected_terms":["ALBEDO addend", "NORMAL_MAP first and second input and normalization"],
                                "no_stock_alpha_assignment_or_affected_roughness_specular_metallic":True,
                                "possible_equivalence_requires_finite_domain":True, "uniform_callsites":len(calls)}


class FP:
    def __init__(self, packed):
        self.packed=packed
        self.fmt=">f" if packed else ">d"

    def q(self,x):
        try:
            return struct.unpack(self.fmt,struct.pack(self.fmt,x))[0]
        except OverflowError:
            return math.copysign(math.inf,x)

    def raw(self,x):
        return struct.pack(self.fmt,x).hex()

    def add(self,a,b):
        return self.q(self.q(a)+self.q(b))

    def sub(self,a,b):
        return self.q(self.q(a)-self.q(b))

    def mul(self,a,b):
        return self.q(self.q(a)*self.q(b))

    def div(self,a,b):
        return self.q(self.q(a)/self.q(b))

    def pow(self,x):
        return self.q(math.exp(self.q(x)))

    def root(self,x):
        return self.q(math.sqrt(self.q(x)))

    def sine(self,x):
        try:
            return self.q(math.sin(self.q(x)))
        except ValueError:
            return math.nan


def f32(bits):
    return struct.unpack(">f",int(bits,16).to_bytes(4,"big"))[0]


def inlet(age, strength, fp):
    # Source LIFETIME test with CPU scalar age, then Vector4 conversion.
    # Keep -0 explicitly below in already-packed fixtures; clamp sign not assumed.
    return (fp.q(age),fp.q(min(max(strength,0.),1.) if age<6. else 0.))


def kernel(fp, p, raw, count, detach):
    ix,iz,age,w=map(fp.q,raw)
    if detach:
        count["zero_tests"]+=1
        if w==0.:
            return 0.
    count.update({"distance":1,"sine":1,"exp":2})
    px,pz=p
    dx,dz=fp.sub(px,ix),fp.sub(pz,iz)
    diff=fp.sub(fp.root(fp.add(fp.mul(dx,dx),fp.mul(dz,dz))),fp.mul(age,1.45))
    l=fp.sine(fp.mul(diff,16.))
    left=fp.pow(fp.mul(-abs(diff),5.))
    right=fp.pow(fp.mul(-age,.9))
    return fp.mul(fp.mul(fp.mul(l,left),right),w)


def terms(fp, base, wave, cross, imp):
    albedo=tuple(fp.add(x,fp.mul(w,abs(imp))) for x,w in zip(base,(.12,.15,.12),strict=True))
    ax=fp.add(wave,fp.mul(imp,.13))
    az=fp.add(cross,fp.mul(imp,.08))
    norm=fp.root(fp.add(fp.add(fp.mul(ax,ax),fp.mul(az,az)),1.))
    normals=tuple(fp.add(fp.mul(fp.div(v,norm),.5),.5) for v in (ax,az,1.))
    return tuple(fp.raw(x) for x in albedo+normals)


def controls():
    f=FP(True)
    out=[]
    age_near=[math.nextafter(6.,-math.inf),6.,math.nextafter(6.,math.inf), 5.9999995,5.999,100.]
    for age in age_near:
        pa,pw=inlet(age,.38,f)
        c=Counter()
        val=kernel(f,(3.,6.),(0.,6.,pa,pw),c,True)
        ck(c["distance"]==int(age<6.) and math.isfinite(val),"lifetime applies to preserialization age exactly")
        out.append([age,f.raw(pa),f.raw(pw),c["distance"]])
    ck(out[0][1]==out[1][1]=="40c00000" and out[0][3]==1 and out[1][3]==0,"active with packed rounded age 6")
    weights=[]
    for raw, expected in (
        (0.,False),(-0.,False),(math.nextafter(0.,1.),False),(math.nextafter(2.**-150,0.),False),
        (2.**-150,False),(math.nextafter(2.**-150,1.),True),(f32("00000001"),True),(f32("00000002"),True),
        (f32("007fffff"),True),(f32("00800000"),True),(f32("00800001"),True),(1.,True)):
        c=Counter();d=Counter()
        b=kernel(f,(2.,6.),(0.,6.,0.,raw),c,False)
        a=kernel(f,(2.,6.),(0.,6.,0.,raw),d,True)
        ck(c["distance"]==1 and d["distance"]==int(expected) and b==a and (not expected or f.raw(b)==f.raw(a)),
           "guard tests post-pack ±zero, subnormal and tie")
        weights.append([raw,f.raw(f.q(raw)),d["distance"],f.raw(b),f.raw(a)])
    ck(weights[0][1]=="00000000" and weights[1][1]=="80000000" and weights[5][1]=="00000001","bit lower edge packet")
    exception=[]
    for label, raw in (("nan_position_zero_weight",(math.nan,6.,0.,0.)),("inf_position_negative_zero_weight",(math.inf,6.,0.,-0.)),
                       ("unbounded_finite_f32_position_zero_weight",(f32("7f7fffff"),6.,0.,0.)),
                       ("finite_position_nan_weight",(0.,6.,0.,math.nan)),
                       ("finite_position_inf_age_zero_weight",(0.,6.,math.inf,0.))):
        b=kernel(f,(2.,6.),raw,Counter(),False);a=kernel(f,(2.,6.),raw,Counter(),True)
        ck(math.isnan(b) and (math.isnan(a) if "nan_weight" in label else a==0.),"exception outside claim")
        exception.append([label,"stock_nonfinite","detached_nonfinite" if math.isnan(a) else "detached_zero"])
    signed_zero_composition_cases=0
    for pack in (False,True):
        fp=FP(pack)
        components=(0.,-0.,2.**-149,-2.**-149,.025,-.025)
        for x,y,base in itertools.product(components,components,((0.,-0.,0.),(-0.,0.,-0.),(.1,.2,.3))):
            ck(terms(fp,base,x,y,0.)==terms(fp,base,x,y,-0.),"composed color/normalized terms remove signed-zero difference")
            signed_zero_composition_cases+=1
    return {"signed_zero_composed_adversarial_cases_both_precisions":signed_zero_composition_cases,
            "cpu_lifetime_power_serialization_controls":out,"f32_signed_zero_subnormal_and_tie_controls":weights,
            "exceptional_controls_are_numeric_not_web_gpu_or_engine":exception}


def numerical(defaults, vertices, author):
    span=[(a,b) for a,b in zip(vertices,vertices[1:]) if a[1]>=5 and b[1]>=5]
    centers=[a for a in vertices if a[1]>=5]
    points=centers+[(0.37*a[0]+.63*b[0],.37*a[1]+.63*b[1]) for a,b in span]+[(-1000.,5.),(1000.,2300.)]
    ck(len(points)==39 and len(centers)==19,"centerline/projected VS synthetic bound")
    out={}
    for pack in (False,True):
        fp=FP(pack)
        rows=0; channels=0; rings_changed=0; impact_changed=0
        totals=(Counter(),Counter());masks=Counter();exact_defaults=0; real_power_nonzero=0
        for index,(mask,point,clock) in enumerate(itertools.product(range(64),points,(0.,1.234375,math.nextafter(36000.,0.)))):
            for snapshot in range(3):
                raw=[None]*6
                for j in range(6):
                    x,z=centers[(index+j*3)%len(centers)]
                    if mask & (1<<j):
                        age=(0.,.024,math.nextafter(6.,0.),2.50)[(index+snapshot+j)%4]
                        power=(2.**-149,2.**-126,.03125,.5,1.)[(index+j*2+snapshot)%5]
                        age,power=inlet(age,power,fp)
                        raw[j]=(x,z,age,power)
                    elif snapshot==0:
                        raw[j]=defaults[j]
                    else:
                        age=(0.,6.,40.,100.)[(snapshot+j)%4]
                        raw[j]=(x,z,age,-0. if (j+index)%2==0 else 0.)
                if mask==0 and snapshot==0:
                    ck(raw==defaults,"all default upload fixture vs shader declaration")
                    exact_defaults+=1
                baseline=[]; candidate=[]
                for k,arg in enumerate(raw):
                    b=kernel(fp,point,arg,totals[0],False);a=kernel(fp,point,arg,totals[1],True)
                    ck(math.isfinite(b) and math.isfinite(a) and b==a,"valid finite kernel scalar")
                    if mask&(1<<k):
                        ck(fp.raw(a)==fp.raw(b) and fp.q(arg[3])>0.,"positive bits unchanged")
                        real_power_nonzero+=1
                    else:
                        ck(a==0. and b==0.,"zero weights retain mathematical zero")
                        rings_changed+=fp.raw(a)!=fp.raw(b)
                    baseline.append(b);candidate.append(a)
                bi,ai=baseline[0],candidate[0]
                for b,a in zip(baseline[1:],candidate[1:],strict=True):
                    bi,ai=fp.add(bi,b),fp.add(ai,a)
                ck(bi==ai,"impact sum equal as real signed-zero-insensitive term")
                impact_changed+=fp.raw(bi)!=fp.raw(ai)
                # Scalar wave and normal Y operand reconstructed with the exact UV/phase
                # constants. Base RGB is independently varied, not texture or pixel data.
                u,v=[fp.mul(dim,.2) for dim in point]
                t=fp.q(clock)
                wave=fp.add(fp.mul(fp.sine(fp.sub(fp.add(fp.mul(u,8.),fp.mul(v,4.)),fp.mul(t,3.4))),.035),
                            fp.mul(fp.sine(fp.sub(fp.mul(v,12.),fp.mul(t,5.))),.018))
                cross=fp.mul(.02,fp.q(math.cos(fp.sub(fp.mul(v,13.),fp.mul(t,4.)))))
                base=(.1,.2,.3) if snapshot==0 else ((.003,.9,.7) if snapshot==1 else (0.,-0.,0.))
                ck(terms(fp,base,wave,cross,bi)==terms(fp,base,wave,cross,ai),"all six independently modeled color and normal terms")
                rows+=1;channels+=6;masks[mask]+=1
        ck(rows==22464 and len(masks)==64 and len(set(masks.values()))==1 and
           totals[0]=={"distance":rows*6,"sine":rows*6,"exp":rows*12} and totals[1]==
           {"distance":rows*3,"sine":rows*3,"exp":rows*6,"zero_tests":rows*6} and
           exact_defaults==len(points)*3 and real_power_nonzero==rows*3 and rings_changed>0 and impact_changed>0,
           "complete independent grid and counts")
        out["binary32_steps" if pack else "binary64_steps"]={"rows":rows,"six_affected_terms_bits_equal":channels,
             "signed_zero_differences_ring":rings_changed,"signed_zero_differences_impact_sum":impact_changed,
             "all_six_initial_exact_defaults_rows":exact_defaults,"genuinely_nonzero_slot_comparisons":real_power_nonzero,
             "stock_operator_evals":dict(totals[0]),"detached_operator_evals":dict(totals[1])}
    no=author["deterministic_scalar_operation_comparison"]
    ck(no["rows_both_numeric_precisions"]==23040 and all(v["all_input_rows"]==11520 and v["bit_equal_downstream_terms"]==69120
                                                        for v in no["modes"].values()),"author independently re-executed explicit rows")
    return {"source_model_grid":out,"modeled_sample_points":len(points),"none_claim_actual_stream_covered_pixels":True,
            "total_independent_rows":sum(i["rows"] for i in out.values()),"author_rows_replayed_exact":23040,
            "all_inactive_distance_sine_exp_source_evaluations_before":[6,6,12],"all_inactive_after":[0,0,0],
            "uniform_early_checks_added":6,"all_active_original_work_retained":True,
            "no_gpu_compiler_instruction_branch_timing_image_or_native_result":True}


def mix_step(a,b,value):
    x=sorted((0.,(value-a)/(b-a),1.))[1]
    return (3.-2.*x)*x**2


def weather(s,author):
    main=s["game/main.gd"]; sky=s["game/atmosphere.gd"]; climate=s["game/climate.gd"]; capture=s["qa/render_budget_capture.gd"]
    apply=function(sky,"apply")
    setup=function(sky,"setup")
    run=function(capture,"run")
    scene=function(capture,"scenario")
    draw=function(capture,"measure")
    actual_gate="sunlight.shadow_enabled = quality > 0 and sunlight.light_energy > 0.18"
    confirm=(
        "environment.fog_enabled = true" in function(main,"_create_environment"),
        "env.fog_sky_affect = 0.0" in setup and "SHADOW_PARALLEL_2_SPLITS" in setup,
        'renderer/rendering_method="mobile"' in s["project.godot"],
        "env.fog_density = (0.00072 if eye.z>216.0 else 0.0018) + mist * 0.071 + strength * 0.012" in apply,
        "rain.visible = strength > 0.012 and not indoors" in apply,
        "rain.multimesh.visible_instance_count = int([900, 1600, 2500][quality] * sqrt(strength))" in apply,
        "batch.instance_count = 2500" in setup,
        ("(0.105 * (1.0 - day) + smoothstep(-0.05, 0.46, sun_dir.y) * 1.12) * (1.0 - clouds * 0.86)" in apply
         and actual_gate in apply),
        "sun.shadow_enabled=q>0" in function(main,"_apply_settings"),
        "sun.directional_shadow_max_distance=[22.0,42.0,64.0][q]" in function(main,"_apply_settings"),
        "maxf(0.0, mist * 0.071 + strength * 0.012)" in apply and "weather_extinction * WEATHER_HORIZON_PATH_M" in apply and
         "const WEATHER_HORIZON_PATH_M := 1200.0" in sky,
        'mat.set_shader_parameter("weather_haze", weather_haze)' in apply and 'earth.set_shader_parameter("rain_wetness", state.wetness)' in apply,
        "state: Dictionary" in sky and s["shaders/water.gdshader"].splitlines()[1].find("fog_disabled")>-1 and
         "fog_disabled" not in s[STREAM].splitlines()[1],
        'scenario("coast-day",8.5,Vector3(64,Shore.height(64,38)+3,38),Vector3(111,Shore.height(111,64),64))' in run,
        'scenario("village-fog",14.65,Vector3(-250,Rural.height(-250,760)+1.62,760),Vector3(-250,44,945))' in run,
        "if not await settle_scene():return false" in scene and "game.player.set_physics_process(false)" in scene and
         "game.atmosphere.apply(Climate.sample(hour),eye,0.0,false)" in scene and
         "game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0.0" in scene,
        scene.index("game.atmosphere.apply")<scene.index("await measure"),
        "game.settings.adaptive=automatic;game._apply_settings()" in draw and "for frame in 24:await draw()" in draw and "for sample in 60:" in draw and
         "i in [1,2]" in scene,
        "The cause of signal9 is not established." in s["docs/RENDER_BUDGET_17.md"],
        "if rain > 0.025: description" in climate and "elif fog > 0.43: description" in climate,
        "elif cloud > 0.65: description = " in climate,
    )
    ck(all(confirm),"scoped fog/rain/shadow/QA exact source checks: "+str([i for i,v in enumerate(confirm) if not v]))
    lines=[p for p in s if p.startswith(("game/","shaders/"))]+["project.godot"]
    fog_tokens=[p for p in lines if re.search(r"\bvolumetric_fog\w*",s[p])]
    ck(not fog_tokens,"volumetric token inventory only")
    fraw=climate.split("const FRONTS :=",1)[1].split("]",1)[0]
    fronts=[tuple(map(float,i.split(","))) for i in re.findall(r"Vector3\(([^)]*)\)",fraw)]
    ck(fronts==[(11.85,2.15,.92),(42.8,3.3,.74),(77.,2.7,1.)],"exact fronts")
    def pulse(a,b,c,d,x):
        return mix_step(a,b,x)*(1.-mix_step(c,d,x))
    def analytic(hour,z,indoor=False, q=1, force_fog=None, force_rain=None):
        angle=math.tau*(hour-6.)/24.
        rot=hour*math.tau/96.
        y=.86*math.sin(angle)+.09
        sd=y/math.sqrt(math.cos(angle)**2+y**2+(.48+.14*math.sin(angle))**2)
        day=mix_step(-.17,.18,y)
        cloudy=[];raining=[];wet=[];hazes=[]
        for start,span,power in fronts:
            x=(hour-start+12.)%96.-12.
            cloudy.append(pulse(-2.8,-.38,span-.2,span+2.35,x))
            raining.append(pulse(0.,.44,span-.6,span,x)*power*(.91+.09*math.sin(x*9.4)))
            wet.append(pulse(0.,.56,span,span+3.7,x)*power)
            hazes.append(pulse(span-.5,span+.4,span+.65,span+2.3,x)*.37)
        hazes.append(pulse(3.,5.1,6.,8.4,hour%24.)*(.64-.29*math.cos(rot)))
        fair=.22+.12*math.cos(rot*5.)+.09*math.sin(rot*8.)
        cloud=.97*max(cloudy)+fair*(1.-max(cloudy))
        fog=max(hazes) if force_fog is None else force_fog
        rain=max(raining) if force_rain is None else force_rain
        density=(.00072 if z>216. else .0018)+fog*.071+rain*.012
        energy=(.105*(1.-day)+mix_step(-.05,.46,sd)*1.12)*(1.-cloud*.86)
        visible=rain>.012 and not indoor
        active=int([900,1600,2500][q]*math.sqrt(rain)) if visible else 0
        return {"fog":fog,"rain":rain,"wet":max(wet),"cloud":cloud,"daylight":day,"sun_energy":energy,"shadow_by_atmosphere":q>0 and energy>.18,
                "shadow_after_frozen_settings_setter":q>0,"shadow_distance":[22,42,64][q],"fog_density":density,
                "rain_visibility_policy":visible,"scheduled_rain_quads":active,"allocated_rain_capacity":2500}
    v=analytic(14.65,760.)
    clear=analytic(14.65,760.,force_fog=0.)
    coast=analytic(8.5,38.)
    av=author["qa_render_cases"]["documented_village_14.65"]
    for ours,archived in (("fog","fog"),("rain","rain"),("wet","wetness"),("cloud","cloud")):
        ck(math.isclose(v[ours],av["climate"][archived],rel_tol=0.,abs_tol=8e-13),"village climate independent math")
    for ours,archived in (("fog_density","stock_analytic_fog_density"),("sun_energy","daylight_directional_energy_scalar")):
        ck(math.isclose(v[ours],av["settings"][archived],rel_tol=0.,abs_tol=8e-13),"village scalar independently paired")
    ck(round(clear["fog_density"],8)==.00072 and round(v["fog_density"],8)==.02699 and v["fog"]<.43 and
       v["wet"]>.84 and v["rain"]==0 and v["scheduled_rain_quads"]==0 and
       v["shadow_by_atmosphere"] and v["shadow_after_frozen_settings_setter"] and
       v["sun_energy"]==clear["sun_energy"] and v["cloud"]==clear["cloud"] and
       coast["sun_energy"]!=v["sun_energy"] and coast["wet"]!=v["wet"],"not a fog-only cost experiment")
    rain=[]
    for q,indoors,strength in itertools.product(range(3),(False,True),
            (0.,math.nextafter(.012,0.),.012,math.nextafter(.012,1.),.36,1.)):
        a=analytic(14.65,760.,indoors,q,force_rain=strength)
        ck(a["rain_visibility_policy"]==(strength>.012 and not indoors) and
           (a["scheduled_rain_quads"]>0)==a["rain_visibility_policy"],"rain strict threshold and indoors control")
        rain.append([q,indoors,strength,a["scheduled_rain_quads"]])
    eye=[]
    for z in (math.nextafter(216.,0.),216.,math.nextafter(216.,300.)):
        a=analytic(14.65,z,force_fog=0.,force_rain=0.)
        ck(a["fog_density"]==(.00072 if z>216. else .0018),"eye-zone density threshold is strict")
        eye.append([z,a["fog_density"]])
    shadows=[[q,e,q>0 and e>.18,q>0] for q,e in itertools.product(range(3),
              (math.nextafter(.18,0.),.18, math.nextafter(.18,1.)))]
    ck(sum(r[2] for r in shadows)==2 and sum(r[3] for r in shadows)==6,"exact source threshold policy contrast (not engine property precision)")
    rural=s["game/rural_world.gd"]; site=s["game/settlement.gd"]; rl=s["game/rural_layout.gd"]; phone=s["game/phone.gd"]
    lamp_create=function(site,"_lamp")
    lamp_tick=function(site,"_process")
    snap_create=function(site,"_root")
    home=function(site,"_build_home")
    tea=function(site,"_build_teahouse")
    ck("site.set_observer(player.global_position)" in function(rural,"_process") and
       "lamp.shadow_enabled = false" in lamp_create and "lamp.visible = false" in lamp_create and
       "15.0 if inside else 24.0" in lamp_tick and "distance_squared_to(_observer)<limit*limit and (inside or _light_level>0.34)" in lamp_tick and
       "if _light_clock<0.25: return" in lamp_tick and "node.rotation.y = -PI/2 if center.x<site_center.x else PI/2" in snap_create and
       "_lamp(node,art,Vector3(-4.82,2.02,-5.40),false)" in function(site,"_shell") and
       "for room in 2:" in home and "var x := -3.0 if room==0 else 3.0" in home and "_lamp(node,furniture,Vector3(x-1.25,1.24,4.1))" in home and
       'site_id=="sarband" and str(data.id)=="home_02"' in home and "_lamp(node,furniture,Vector3(-.6,2.55,-2.0))" in home and
       "for table in 3:" in tea and "var z := -3.1+table*3.0" in tea and "_lamp(node,furniture,Vector3(2.3,2.45,z))" in tea and
       "_lamp(" not in function(site,"_service_details"),"only analytic settlement lamps")
    village=rl.split('{"id":"bogiston"',1)[1].split('{"id":"chashmasor"',1)[0]
    buildings=[(tuple(map(float,vec.split(","))),False) for vec in
      re.findall(r'"center":Vector2\(([^)]+)\)',village)[1:]]
    community=re.search(r'"community":Vector2\(([^)]+)\)',village).group(1)
    locations=buildings+[(tuple(map(float,community.split(","))),True)]
    ck(len(buildings)==3 and locations[-1][0]==(-221.,824.),"only source-projected Bogiston site")
    lamps=[]
    for (x,z),communal in locations:
        locals=[(-4.82,-5.4,False)]
        if communal:
            locals += [(2.3,-3.1+j*3.,True) for j in range(3)]
        else:
            locals += [(-4.25,4.1,True),(1.75,4.1,True),(-.6,-2.,True)]
        angle=math.pi/2*(-1 if x<-250. else 1)
        co,si=math.cos(angle),math.sin(angle)
        for xx,zz,inside in locals:
            lamps.append((math.hypot(x+xx*co+zz*si+250.,z-xx*si+zz*co-760.),inside))
    nearest=round(min(a for a,_ in lamps),8)
    eligible=sum(a<(15. if i else 24.) for a,i in lamps)
    ck(len(lamps)==16 and sum(i for _,i in lamps)==12 and nearest==26.11421835 and eligible==0,"authored lamps at fixture observer XZ")
    ck("const SCREEN_SIZE := Vector2i(480,1000)" in phone and "const CAMERA_SIZE := Vector2i(360,640)" in phone and
       "screen_viewport.disable_3d=true" in phone and
       'is_open and screen_on and ui!=null and ui.current_app=="camera" and not _background' in function(phone,"_update_viewports") and
       'is_instance_valid(ui) and ui.current_app=="camera"' in function(phone,"_capture_allowed"),
       "phone viewport source masks, not runtime visibility")
    ordinary_camera_select=[int(a and b and c and d and not e) for a,b,c,d,e in itertools.product((False,True),repeat=5)]
    ck(sum(ordinary_camera_select)==1,"only closed/open/background source combinatorics")
    scale=s["game/render_budget.gd"]
    ck("const BASE_SCALES:=[0.68,0.85,1.0]" in scale and "const SHORT_EDGES:=[540.0,720.0]" in scale and
       "const LONG_EDGES:=[1200.0,1600.0]" in scale and "mini(framebuffer.x,framebuffer.y)" in scale and
       "maxi(framebuffer.x,framebuffer.y)" in scale and "int(framebuffer.x*scale_factor)" in scale and
       "var layer:=CanvasLayer.new()" in function(main,"_create_ui"),"pixel-count estimate source")
    px=(2340,1080)
    screens={"manual_3d_estimate":[int(x*.85) for x in px],
             "automatic_3d_estimate":[int(x*min(.85,720/min(px),1600/max(px))) for x in px],
             "separate_nominal_phone_screen":[480,1000],"separate_nominal_phone_camera":[360,640],
             "fixed_fixture_output_reference_only":list(px)}
    ck(screens["manual_3d_estimate"]==[1989,918] and screens["automatic_3d_estimate"]==[1560,720],"documented budgets, not device readback")
    cue=lambda a:{k:round(x,12) if type(x) is float else x for k,x in a.items()}
    return {"pinned_source_clauses":len(confirm),"ordinary_scene_fog_true":True,"volumetric_fog_token_count_within_pinned_runtime":len(fog_tokens),
            "village_14_65_at_minus250_760":cue(v),"same_synthetic_analytic_village_fog_only_zero":cue(clear),
            "different_coast_day_8_50_at_64_38":cue(coast),"fixture_name_not_climate_description_threshold":True,
            "historical_probe_strategy":"same-view per-case ABBA tested scale, not matched scene fog-cost attribution",
            "camera_target_and_origin_time_wetness_and_scale_not_all_matched_between_coast_and_village":True,
            "rain_controls":[len(rain),rain],"strict_eye_z_threshold_controls":eye,"shadow_gate_scalar_vs_later_preset_controls":shadows,
            "village_omnis":{"authored_when_completed":len(lamps),"indoors":12,"nearest_from_intended_QA_observer_XZ_m":nearest,
                             "distance_eligibility_upper_bound_at_that_observer_only":eligible,"shadowed":0,"not_draw_counts":True},
            "nominal_pixel_budgets_not_measured":screens,"phone_ordinary_selection_boolean_controls":len(ordinary_camera_select),
            "signal9_cause_unestablished":True,"render_latency_gpu_fill_fps_not_measured":True}


def main():
    p=argparse.ArgumentParser()
    p.add_argument("--shared",type=Path,required=True)
    p.add_argument("--stock-git",type=Path,required=True)
    p.add_argument("--parser-dir",type=Path,required=True)
    a=p.parse_args()
    ck(sys.flags.isolated and sys.dont_write_bytecode,"use isolated/binary-cache-off -IB or -IOB")
    root=a.shared.absolute()
    folder,m,author=source_run(root,a.stock_git.absolute(),a.parser_dir.absolute())
    s,index,git=stock_inventory(a.stock_git.absolute(),author["pinned_inventory"])
    ext=published(root,folder,git)
    defaults,vertices,spec=ring_source(s,folder,author["detached_zero_impulse_candidate"])
    numer=numerical(defaults,vertices,author)
    w=weather(s,author["actual_stock_engineering_source"])
    g=controls()
    imports=__import__("runpy").run_path(str(folder/"verify_render_source.py"),run_name="_review_exact_author_domain")
    try:
        imports["valid_impulse"](defaults[0],imports["f32"])
    except ValueError as e:
        why=str(e)
    else:
        raise RuntimeError("expected exact default-Vector4 author grid gap not present")
    ck(why=="outside finite authored stream test domain","exact author domain witness")
    g["exact_stock_initial_payload"]=list(defaults[0])
    g["author_valid_impulse_refuses_initial_payload_because_z_zero"]=why
    g["stock_default_gap_covered_by_independent_evaluation_not_candidate_mismatch"]=True
    admission=author["admission"]
    ck(author["status"]=="PASS_DETACHED_SOURCE_OPERATION_PROOF__HOLD_ACTUAL_RENDER_COMPOSITION_DEVICE" and
       admission["actual_gpu_or_android_frame_timing"] is None and admission["physical_galaxy_a35_frame_pacing_or_thermal"] is None and
       admission["render_release_authorized"] is False and
       not any(admission[k] for k in ["native_engine_started","scene_instantiated","stock_or_other_lane_modified","apk_device_or_profile_accessed"]),
       "source freeze is neither native permission nor observation")
    report={"schema":"orom.lr113.d.mobile-render-source-independent-peer/1",
            "status":"ACCEPT_EXACT_DETACHED_FINITE_SOURCE_ONLY__HOLD_COMPOSITION_NATIVE_AND_A35",
            "authority":{"stock_commit":C,"stock_tree":T,"owner_cut":OWNER,"owner_scope_in_author_packet":m["scope_owner_cut"],
                         "author_manifest":MAN,"author_sha256sums":SUMS,"author_replay":REPLAY,
                         "frozen_files":len(m["files"]),"exact_stock_files":len(index),"stream_blob":index[STREAM]},
            "published_a35_independent_readback":ext,"shader_exact_source_review":spec,"precision_and_exception_boundary":g,
            "portable_model_projection":numer,"independent_fog_rain_lighting_and_pinned_quality_probe":w,
            "independent_model_configuration":{"model":"GPT-6.3 Astra","effort":"Persistent",
               "source":"coordinator requested exact launch; no backend or usage attestation"},
            "native_or_engine_or_shader_compiler_or_apk_launched":False,
            "real_pixels_frames_hot_loop_backend_or_GPU_instructions_measured":None,
            "stock_other_packets_J3_J4_CI_or_github_mutations":False}
    print(json.dumps(report,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))


if __name__=="__main__":
    main()
