"""Scoped real GLES3 draw/submission benchmark on a Mesa software pbuffer."""
from __future__ import annotations
import argparse
import ctypes as C
import hashlib
import importlib
import json
import math
import os
from pathlib import Path
from random import Random
import re
import statistics
import sys
import tempfile
import time

import sources, village


def relink_helpers(stage:Path):
    # These are exact previous J3-authored, Git-and-content-verified source files.
    # Import using their published absolute module names, not working-directory files.
    helpers=str(stage/"j3-122-egl-helpers")
    if "reference" in sys.modules or "egl_reference" in sys.modules:
        raise RuntimeError("unverified EGL helper already loaded")
    sys.path.insert(0,helpers)
    try:
        r=importlib.import_module("reference")
        e=importlib.import_module("egl_reference")
        if Path(r.__file__).parent!=Path(helpers) or Path(e.__file__).parent!=Path(helpers):
            raise RuntimeError("EGL helper provenance")
        return e,r
    finally:
        sys.path.remove(helpers)


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))
def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(a):
    n=math.sqrt(dot(a,a))
    if not n: raise ValueError("degenerate camera")
    return tuple(x/n for x in a)


def projection(width,height):
    eye=village.EYE
    f=unit(tuple(x-y for x,y in zip(village.CENTRE,eye)))
    r=unit(cross(f,(0,1,0)))
    u=cross(r,f)
    v=(r+(-dot(r,eye),),u+(-dot(u,eye),),tuple(-x for x in f)+(dot(f,eye),),(0.,0.,0.,1.))
    a=1/math.tan(math.radians(46)/2)
    n,far=.10,180.
    pm=((a*height/width,0,0,0),(0,a,0,0),(0,0,-(far+n)/(far-n),-2*n*far/(far-n)),(0,0,-1,0))
    m=tuple(tuple(dot(row,col) for col in zip(*v)) for row in pm)
    return tuple(y for col in zip(*m) for y in col)


def shader_pair(wind:Path,fog:bool,check:bool=True):
    # Adapt only the reviewed old vertex/fragment bodies. The wrapper supplies
    # instance attributes, camera, ordinary reference light, and optional depth fog.
    code=re.sub(r"//[^\n]*","",wind.read_text())
    bodies=re.search(r"void vertex\(\) \{(.*?)\}\s*void fragment\(\) \{(.*?)\}\s*$",
                     code,re.S)
    if not bodies:
        raise ValueError("expected previous wind stage bodies")
    if check and ("ALPHA" in code or "texture(" in code):
        raise ValueError("only opaque texture-free reference shader supported")
    v=("#version 300 es\nprecision highp float;\n"+r"""
layout(location=0) in vec3 in_position;
layout(location=1) in vec3 in_normal;
layout(location=2) in vec4 in_rgba;
layout(location=3) in vec4 translation_scale;
uniform mat4 view_projection;
uniform float phase_cycles, species_offset_cycles, amplitude_m, inverse_height_m;
vec3 VERTEX;
vec3 NORMAL;
vec4 COLOR;
const float TAU=6.283185307179586;
out vec3 normal_v;
out vec4 color_v;
out float depth_v;
void vertex(){"""+bodies[1]+r"""}
void main() {
    VERTEX=in_position; NORMAL=in_normal; COLOR=in_rgba;
    if (amplitude_m>0.0) { vertex(); }
    normal_v=normalize(NORMAL); color_v=COLOR;
    gl_Position=view_projection*vec4(VERTEX*translation_scale.w+translation_scale.xyz,1.0);
    depth_v=gl_Position.w;
}""").encode()
    f=("#version 300 es\nprecision highp float;\n"+r"""
in vec3 normal_v;
in vec4 color_v;
in float depth_v;
layout(location=0) out vec4 pixel;
vec4 COLOR;
vec3 ALBEDO;
float ROUGHNESS;
void fragment(){"""+bodies[2]+r"""}
void main(){
    COLOR=color_v; fragment();
    float incident=0.56+0.44*max(dot(normalize(normal_v),vec3(0.18,0.872,0.454)),0.0);
    vec3 painted=pow(clamp(ALBEDO*incident,0.0,1.0),vec3(1.0/2.2));"""+
    (r"""float haze=smoothstep(28.0,100.0,depth_v)*0.74;
    painted=mix(painted,vec3(0.53,0.60,0.63),haze);""" if fog else "")+
    r"""pixel=vec4(painted,1.0);
}""").encode()
    return v,f


def gl_program(ctx,vs,fs):
    prog=ctx.glCreateProgram()
    for kind,text in ((0x8B31,vs),(0x8B30,fs)):
        shader=ctx.glCreateShader(kind)
        ctx.glShaderSource(shader,1,(C.c_char_p*1)(text),None)
        ctx.glCompileShader(shader);ctx.verify(shader,"shader","shader compile")
        ctx.glAttachShader(prog,shader);ctx.glDeleteShader(shader)
    ctx.glLinkProgram(prog);ctx.verify(prog,"program","shader link")
    return prog


class GLBench:
    def __init__(self,stage):
        self.helper,decoder=relink_helpers(stage)
        self.ctx=self.helper.Context()
        self.w,self.h=self.helper.W,self.helper.H
        self.glDraw= self.helper.bind(self.ctx.gles,"glDrawArraysInstanced",None,C.c_uint,C.c_int,C.c_int,C.c_int)
        self.glDiv= self.helper.bind(self.ctx.gles,"glVertexAttribDivisor",None,C.c_uint,C.c_uint)
        self.glUniformMatrix= self.helper.bind(self.ctx.gles,"glUniformMatrix4fv",None,C.c_int,C.c_int,C.c_ubyte,C.POINTER(C.c_float))
        self.ctx.glViewport(0,0,self.w,self.h)
        self.ctx.glEnable(0x0B71) # depth
        self.ctx.glEnable(0x0B44) # back-face cull
        models={"ground":village.ground_rows()}
        house=stage/"j3-008-tajik-house-exterior"
        models["courtyard_facade"]=decoder.decode(house/"courtyard_facade.gltf")
        for pack,kinds in (("j3-010-native-vegetation",village.PLANTS),("j3-011-mountain-erosion",("ridgeline",))):
            for k in kinds:
                for lod in ("near","far"):
                    name=k+"_"+lod
                    models[name]=decoder.decode(stage/pack/(name+".gltf"))
        self.mesh={name:(self.ctx.upload(rows),len(rows)) for name,rows in models.items()}
        self.tri={name:len(rows)//3 for name,rows in models.items()}
        self.mesh_bytes=sum(len(rows)*40 for rows in models.values())
        wind=stage/"j3-122-vegetation-wind-preview"/"sway.gdshader"
        self.program={}
        for fog in (False,True):
            program=gl_program(self.ctx,*shader_pair(wind,fog))
            self.ctx.glUseProgram(program)
            keys=["view_projection","phase_cycles","species_offset_cycles","amplitude_m","inverse_height_m"]
            handles={k:self.ctx.glGetUniformLocation(program,k.encode()) for k in keys}
            if not all(i>=0 for i in handles.values()):
                raise RuntimeError("shader missing bound uniforms")
            self.glUniformMatrix(handles["view_projection"],1,0,(C.c_float*16)(*projection(self.w,self.h)))
            self.program[fog]=(program,handles)
        self.readbuf=(C.c_ubyte*(4*self.w*self.h))()
        self.plans=[]


    def load(self,groups):
        indexed=[]
        offset=0
        instance=C.c_uint()
        self.ctx.glGenBuffers(1,C.byref(instance))
        self.ctx.glBindBuffer(0x8892,instance)
        for (name,_,_),rows in groups.items():
            vao,count=self.mesh[name]
            indexed.append((name,vao,count,offset,len(rows)))
            offset+=len(rows)
        data=(C.c_float*(offset*4))(*(x for rows in groups.values() for row in rows for x in row.transform()))
        self.ctx.glBufferData(0x8892,C.sizeof(data),data,0x88E4)
        self.plans.append(instance)
        return instance,indexed

    def frame(self,prepared,solo=False,fog=False,tick=0,capture=False):
        g=self.ctx
        instance,chunks=prepared
        prog,loc=self.program[fog]
        start=time.perf_counter_ns()
        g.glClearColor(.53,.60,.63,1.)
        g.glClear(0x4000|0x0100)
        g.glUseProgram(prog)
        g.glUniform1f(loc["phase_cycles"],(tick%240)/240)
        calls=0
        current=""
        for name,vao,count,offset,size in chunks:
            if current!=name:
                current=name
                g.glBindVertexArray(vao)
                g.glBindBuffer(0x8892,instance)
                g.glEnableVertexAttribArray(3)
                self.glDiv(3,1)
                amp,height,phase=village.WIND.get(name.rsplit("_",1)[0],(0.,1.,0.))
                g.glUniform1f(loc["amplitude_m"],amp)
                g.glUniform1f(loc["inverse_height_m"],1.0/height)
                g.glUniform1f(loc["species_offset_cycles"],phase)
            if solo:
                for i in range(size):
                    g.glVertexAttribPointer(3,4,0x1406,0,16,C.c_void_p((offset+i)*16))
                    self.glDraw(4,0,count,1); calls+=1
            else:
                g.glVertexAttribPointer(3,4,0x1406,0,16,C.c_void_p(offset*16))
                self.glDraw(4,0,count,size);calls+=1
        submitted=time.perf_counter_ns()
        g.glFinish()
        complete=time.perf_counter_ns()
        if g.glGetError():
            raise RuntimeError("GL execution error")
        img=None
        if capture:
            g.glReadPixels(0,0,self.w,self.h,0x1908,0x1401,self.readbuf)
            if g.glGetError(): raise RuntimeError("GL capture error")
            img=bytes(self.readbuf)
        return (submitted-start)/1e6,(complete-start)/1e6,calls,img

    def framebuffer_bits(self):
        read=self.helper.bind(self.ctx.gles,"glGetIntegerv",None,C.c_uint,C.POINTER(C.c_int))
        bits={}
        for k,enum in (("red",0x0D52),("green",0x0D53),("blue",0x0D54),("alpha",0x0D55),("depth",0x0D56),("stencil",0x0D57)):
            value=C.c_int()
            read(enum,C.byref(value))
            bits[k]=value.value
        if self.ctx.glGetError():
            raise RuntimeError("could not read default pbuffer bits")
        return bits

    def stats(self):
        return {"api":self.ctx.glGetString(0x1F02).decode(),
                "renderer":self.ctx.glGetString(0x1F01).decode(),
                "vendor":self.ctx.glGetString(0x1F00).decode(),"egl":self.ctx.version}

    def close(self):
        self.ctx.close()


def stats(samples):
    if not samples: raise ValueError("missing timing samples")
    series=sorted(samples)
    return {"n":len(series),"median_ms":round(statistics.median(series),4),
            "p90_ms":round(series[math.ceil(.90*len(series))-1],4),
            "min_ms":round(series[0],4),"max_ms":round(series[-1],4)}

def sha(x):
    return hashlib.sha256(x).hexdigest()


def diff(a,b):
    if len(a)!=len(b) or len(a)%4: raise ValueError("invalid framebuffer")
    n=len(a)//4
    changed=0; max_abs=0; sum_abs=0
    for i in range(0,len(a),4):
        x,y=a[i:i+4],b[i:i+4]
        if x!=y:
            changed+=1
            ap=[abs(int(p)-int(q)) for p,q in zip(x[:3],y[:3])]
            max_abs=max(max_abs,max(ap)); sum_abs+=sum(ap)
    return {"pixels_changed":changed,"changed_fraction":round(changed/n,9),
            "rgb_mae_normalized":round(sum_abs/(n*3*255),9), "max_channel_delta":max_abs}


def occupancy(a,b):
    if len(a)!=len(b) or len(a)%4: raise ValueError("invalid framebuffer")
    bg_a=a[:4]; bg_b=b[:4]
    if bg_a!=bg_b: raise ValueError("mask backgrounds differ")
    ca=cb=both=either=0
    for i in range(0,len(a),4):
        ag=a[i:i+4]!=bg_a; bg=b[i:i+4]!=bg_b
        ca+=ag; cb+=bg; both+=ag and bg; either+=ag or bg
    if not either: raise ValueError("empty foreground")
    return {"full_pixels":ca,"mixed_pixels":cb,"overlap_pixels":both,"union_pixels":either,
            "iou":round(both/either,9),"coverage_ratio":round(cb/ca,9)}


def finite_report(stage,report_folder,samples):
    if not 12<=samples<=120 or samples%2: raise ValueError("use an even 12–120 timed pairs")
    os.environ.setdefault("LIBGL_ALWAYS_SOFTWARE","1")
    os.environ.setdefault("LP_NUM_THREADS","2")
    ctx=GLBench(stage)
    try:
        placed=village.village()
        levels={k:village.plan(placed,detail) for k,detail in (("mixed",False),("full",True))}
        budgets={k:village.geometry_budget(v,ctx.tri) for k,v in levels.items()}
        prepared={k:ctx.load(v) for k,v in levels.items()}
        masks={k:ctx.load(village.plan(placed,detail,True)) for k,detail in (("mixed",False),("full",True))}
        scenarios={
            "batch":{"A":("mixed",True,False),"B":("mixed",False,False)},
            "lod":{"A":("full",False,False),"B":("mixed",False,False)},
            "fog":{"A":("mixed",False,False),"B":("mixed",False,True)},
        }
        parity=[]
        for tick in (0,60,120,180):
            a=ctx.frame(prepared["mixed"],True,False,tick,True)
            b=ctx.frame(prepared["mixed"],False,False,tick,True)
            if a[3]!=b[3] or a[2]!=budgets["mixed"]["submissions_solo"] or b[2]!=budgets["mixed"]["submissions_chunked"]:
                raise RuntimeError("equal-content batching lost exact pixel or submission parity")
            parity.append({"tick":tick,"sha256":sha(a[3]),"same_bytes":True})
        full=ctx.frame(prepared["full"],False,False,60,True)[3]
        mix=ctx.frame(prepared["mixed"],False,False,60,True)[3]
        fog=ctx.frame(prepared["mixed"],False,True,60,True)[3]
        ma=ctx.frame(masks["full"],False,False,60,True)[3]
        mb=ctx.frame(masks["mixed"],False,False,60,True)[3]
        coverage=occupancy(ma,mb)
        ld=diff(full,mix); fd=diff(mix,fog)
        if (coverage["full_pixels"]<900 or coverage["iou"]<.86 or
                not .89<=coverage["coverage_ratio"]<=1.11 or not 0<ld["rgb_mae_normalized"]<.035):
            raise RuntimeError("LOD visibility tolerance failed: "+repr((coverage,ld)))
        if not 0.005<fd["changed_fraction"]<.99:
            raise RuntimeError("fog alternative did not change bounded visible pixels")
        # Positive control: a real omitted house token has to fail byte parity.
        altered=ctx.load(village.plan((p for p in placed if p.token!=16),False))
        control=ctx.frame(altered,False,False,60,True)[3]
        removed=diff(mix,control)
        if removed["pixels_changed"]<=0:
            raise RuntimeError("parity negative not observable")
        warm=3
        timing={}
        rng=Random(201223)
        for label,versions in scenarios.items():
            recordings={k:{"submit":[],"complete":[],"calls":0} for k in versions}
            orders=[("A","B") if i%2==0 else ("B","A") for i in range(samples)]
            rng.shuffle(orders)
            for i in range(warm):
                for qual in versions.values():
                    level,solo,haze=qual
                    ctx.frame(prepared[level],solo,haze,29*i)
            for index,pair in enumerate(orders):
                tick=(index*23+7)%240
                for key in pair:
                    lev,solo,haze=versions[key]
                    first,last,calls,_=ctx.frame(prepared[lev],solo,haze,tick)
                    rec=recordings[key]
                    rec["submit"].append(first); rec["complete"].append(last);rec["calls"]=calls
            timing[label]={k:{"scenario":{"lod":versions[k][0],"one_draw_per_instance":versions[k][1],
                                           "depth_fog":versions[k][2]},
                              "calls":r["calls"],"submit":stats(r["submit"]),"finish":stats(r["complete"]),
                              "paired_order":"balanced seeded AB/BA"}
                           for k,r in recordings.items()}
            timing[label]["paired_finish_delta_B_minus_A"]=stats(
                [b-a for a,b in zip(recordings["A"]["complete"],recordings["B"]["complete"])])
        if report_folder:
            for key,img in (("full",full),("batch",mix),("fog",fog)):
                flip=b"".join(img[r*ctx.w*4:(r+1)*ctx.w*4] for r in range(ctx.h-1,-1,-1))
                ctx.helper.png(report_folder/(key+".png"),flip,ctx.w,ctx.h)
        return {"renderer":ctx.stats(),"resolution":[ctx.w,ctx.h],"seed":village.SEED,
                "retained_scope":"actual software desktop submissions, draw and wall clock; not GPU/device/A35 or stock village",
                "reproducibility":{"requested_llvmpipe_threads":os.environ.get("LP_NUM_THREADS"),"phase_ticks_for_parity":[0,60,120,180]},
                "warm_frames_per_variant":warm,"timing_samples_per_variant":samples,"timings":timing,"budgets":budgets,
                "texture_memory":{"material_textures":0,"material_texture_bytes":0,
                                  "geometry_vbo_bytes_all_loaded_lods":ctx.mesh_bytes,
                                  "instance_buffer_bytes_per_plan":len(placed)*16,
                                  "pbuffer_channel_bits":ctx.framebuffer_bits(),
                                  "rgba8_pbuffer_logical_bytes":ctx.w*ctx.h*4,
                                  "D24_minimum_logical_depth_bytes":ctx.w*ctx.h*3,
                                  "allocator_overhead_driver_compression_system_memory_excluded":True},
                "lighting":{"directional":1,"shadow_passes":0,"shadow_maps":0,"fog_visual_reference":"finite fixed cost smoothstep and one color mix; not Godot fog equivalence"},
                "batch_parity":parity,"lod_visibility":{"geometry_only_mask":coverage,**ld},
                "fog_difference":fd,"parity_negative_omitted_house":removed,
                "image_pixel_hashes":{"full":sha(full),"batch":sha(mix),"fog":sha(fog)}}
    finally:
        ctx.close()


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-dir",type=Path,required=True)
    parser.add_argument("--samples",type=int,default=36)
    parser.add_argument("--images",type=Path,help="existing scratch directory to write three PNGs")
    args=parser.parse_args()
    if args.images is not None and not args.images.is_dir(): parser.error("--images must be an existing scratch directory")
    sys.dont_write_bytecode=True
    with tempfile.TemporaryDirectory(prefix="village-ab-exact-") as d:
        tmp=Path(d)
        profile=tmp/"profile";profile.mkdir(mode=0o700)
        os.environ.update(XDG_CACHE_HOME=str(profile),XDG_RUNTIME_DIR=str(profile))
        stage=sources.stage(args.git_dir.resolve(),tmp/"inputs")
        print(json.dumps(finite_report(stage,args.images,args.samples),indent=2,sort_keys=True))
