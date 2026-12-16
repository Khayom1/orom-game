"""Optional no-display GLES3 equation check, not the Godot rendering pipeline.

Uses Mesa EGL's standard surfaceless pbuffer. Copies the exact Godot stage
bodies into minimal GLSL adapters; manually supplies Godot attributes and
uniforms. Tests transform-feedback math and framebuffer contrasts separately.
"""
from __future__ import annotations

import argparse
import ctypes as C
import hashlib
import json
import math
import os
from pathlib import Path
import re
import struct
import sys
import zlib

from reference import PROFILES, SHAPE_NAMES, decode, deformation

W, H = 784, 450
UINT, INT, SIZE, PTR, FLOAT = C.c_uint, C.c_int, C.c_ssize_t, C.c_void_p, C.c_float
STR = C.c_char_p


def bind(lib, name, returns, *args):
    f=getattr(lib,name)
    f.restype=returns
    f.argtypes=list(args)
    return f


def yes(x, detail):
    if not x:
        raise RuntimeError(detail)
    return x


def stages(path: Path) -> tuple[str,str,str]:
    code=re.sub(r"//[^\n]*", "", path.read_text(encoding="utf-8"))
    decls=re.findall(r"^\s*uniform\s+float\s+(\w+)\s*:\s*hint_range\([^;]+;",code,re.M)
    if decls!=["phase_cycles","species_offset_cycles","amplitude_m","inverse_height_m"]:
        raise ValueError("wind shader no longer uses the reviewed four floats")
    body=re.search(r"void vertex\(\) \{(.*?)\}\s*void fragment\(\) \{(.*?)\}\s*$",code,re.S)
    if not body:
        raise ValueError("only the reviewed two simple shader stages may be adapted")
    return "\n".join("uniform float "+n+";" for n in decls),body[1],body[2]


def adapted_sources(path: Path) -> tuple[bytes,bytes]:
    uniform,vertex,fragment=stages(path)
    header="#version 300 es\nprecision highp float;\n"
    v=header+uniform+r"""
uniform vec3 u_origin;
layout(location=0) in vec3 in_vertex;
layout(location=1) in vec3 in_normal;
layout(location=2) in vec4 in_color;
out vec3 tf_vertex;
out vec3 v_normal;
out vec4 v_color;
const float TAU=6.283185307179586;
vec3 VERTEX;
vec3 NORMAL;
vec4 COLOR;
void vertex() {"""+vertex+r"""}
void main() {
    VERTEX=in_vertex; NORMAL=in_normal; COLOR=in_color;
    vertex(); tf_vertex=VERTEX; v_normal=normalize(NORMAL); v_color=COLOR;
    vec3 p=VERTEX+u_origin;
    gl_Position=vec4((p.x+0.18*VERTEX.z)*0.164,(0.85*VERTEX.y-0.32*VERTEX.z-0.94*u_origin.z-0.65)*0.24,
                     clamp(-(p.z+0.55*p.y)*0.08,-0.99,0.99),1.0);
}"""
    f=header+r"""
in vec3 v_normal;
in vec4 v_color;
layout(location=0) out vec4 pixel;
vec4 COLOR; vec3 ALBEDO; float ROUGHNESS;
void fragment() {"""+fragment+r"""}
void main() {
    COLOR=v_color;
    fragment();
    float lit=0.52+0.48*max(dot(normalize(v_normal),normalize(vec3(0.22,0.77,0.64))),0.0);
    pixel=vec4(pow(clamp(ALBEDO*lit,0.0,1.0),vec3(1.0/2.2)),1.0);
}"""
    return v.encode(),f.encode()


class Context:
    sig={
        "glGetString":(STR,UINT),"glGetError":(UINT,),"glCreateShader":(UINT,UINT),
        "glShaderSource":(None,UINT,INT,C.POINTER(STR),C.POINTER(INT)),
        "glCompileShader":(None,UINT),"glGetShaderiv":(None,UINT,UINT,C.POINTER(INT)),
        "glGetShaderInfoLog":(None,UINT,INT,C.POINTER(INT),PTR),
        "glCreateProgram":(UINT,),"glAttachShader":(None,UINT,UINT),
        "glTransformFeedbackVaryings":(None,UINT,INT,C.POINTER(STR),UINT),
        "glLinkProgram":(None,UINT),"glGetProgramiv":(None,UINT,UINT,C.POINTER(INT)),
        "glGetProgramInfoLog":(None,UINT,INT,C.POINTER(INT),PTR),
        "glDeleteShader":(None,UINT),"glDeleteProgram":(None,UINT),"glUseProgram":(None,UINT),
        "glGenVertexArrays":(None,INT,C.POINTER(UINT)),"glBindVertexArray":(None,UINT),
        "glEnableVertexAttribArray":(None,UINT),"glGenBuffers":(None,INT,C.POINTER(UINT)),
        "glBindBuffer":(None,UINT,UINT),"glBufferData":(None,UINT,SIZE,PTR,UINT),
        "glBindBufferBase":(None,UINT,UINT,UINT),
        "glVertexAttribPointer":(None,UINT,INT,UINT,C.c_ubyte,INT,PTR),
        "glGetUniformLocation":(INT,UINT,STR),"glUniform1f":(None,INT,FLOAT),
        "glUniform3f":(None,INT,FLOAT,FLOAT,FLOAT),"glDrawArrays":(None,UINT,INT,INT),
        "glBeginTransformFeedback":(None,UINT),"glEndTransformFeedback":(None,),
        "glMapBufferRange":(PTR,UINT,SIZE,SIZE,UINT),"glUnmapBuffer":(C.c_ubyte,UINT),
        "glDisable":(None,UINT),"glEnable":(None,UINT),"glViewport":(None,INT,INT,INT,INT),
        "glClearColor":(None,FLOAT,FLOAT,FLOAT,FLOAT),"glClear":(None,UINT),
        "glReadPixels":(None,INT,INT,INT,INT,UINT,UINT,PTR),
        "glFinish":(None,)
    }

    def __init__(self):
        self.egl=C.CDLL("libEGL.so.1")
        self.gles=C.CDLL("libGLESv2.so.2")
        # EGL_PLATFORM_SURFACELESS_MESA accepts an in-process pbuffer, not X/Wayland.
        get=bind(self.egl,"eglGetPlatformDisplay",PTR,UINT,PTR,PTR)
        self.display=yes(get(0x31DD,None,None),"no surfaceless EGL display")
        init=bind(self.egl,"eglInitialize",UINT,PTR,C.POINTER(INT),C.POINTER(INT))
        out_major,out_minor=INT(),INT()
        yes(init(self.display,C.byref(out_major),C.byref(out_minor)),"EGL initialization failed")
        self.version=f"{out_major.value}.{out_minor.value}"
        api=bind(self.egl,"eglBindAPI",UINT,UINT)
        yes(api(0x30A0),"EGL OpenGL ES API unavailable")
        choose=bind(self.egl,"eglChooseConfig",UINT,PTR,C.POINTER(INT),C.POINTER(PTR),INT,C.POINTER(INT))
        serial=(INT*15)(0x3033,1,0x3040,0x0040,0x3024,8,0x3023,8,0x3022,8,0x3021,8,0x3025,24,0x3038)
        conf,count=PTR(),INT()
        yes(choose(self.display,serial,C.byref(conf),1,C.byref(count)) and count.value,"no GLES3 RGBA/depth pbuffer config")
        surface=bind(self.egl,"eglCreatePbufferSurface",PTR,PTR,PTR,C.POINTER(INT))
        self.surface=yes(surface(self.display,conf,(INT*5)(0x3057,W,0x3056,H,0x3038)),"pbuffer allocation failed")
        create=bind(self.egl,"eglCreateContext",PTR,PTR,PTR,PTR,C.POINTER(INT))
        self.context=yes(create(self.display,conf,None,(INT*3)(0x3098,3,0x3038)),"GLES3 context creation failed")
        self.current=bind(self.egl,"eglMakeCurrent",UINT,PTR,PTR,PTR,PTR)
        yes(self.current(self.display,self.surface,self.surface,self.context),"no current GLES3 context")
        for key,(ret,*args) in self.sig.items():
            setattr(self,key,bind(self.gles,key,ret,*args))

    def close(self):
        self.current(self.display,None,None,None)
        bind(self.egl,"eglDestroyContext",UINT,PTR,PTR)(self.display,self.context)
        bind(self.egl,"eglDestroySurface",UINT,PTR,PTR)(self.display,self.surface)
        bind(self.egl,"eglTerminate",UINT,PTR)(self.display)

    def verify(self,key,kind,operation):
        value=INT()
        if kind=="shader":
            self.glGetShaderiv(key,0x8B81,C.byref(value)); info=self.glGetShaderInfoLog
        else:
            self.glGetProgramiv(key,0x8B82,C.byref(value)); info=self.glGetProgramInfoLog
        if not value.value:
            log=C.create_string_buffer(4096)
            info(key,len(log),None,log)
            raise RuntimeError(operation+": "+log.value.decode("utf-8","replace"))

    def program(self,v:bytes,f:bytes):
        p=yes(self.glCreateProgram(),"program")
        for kind,s in ((0x8B31,v),(0x8B30,f)):
            key=yes(self.glCreateShader(kind),"shader")
            self.glShaderSource(key,1,(STR*1)(s),None)
            self.glCompileShader(key); self.verify(key,"shader","GLSL compile")
            self.glAttachShader(p,key); self.glDeleteShader(key)
        self.glTransformFeedbackVaryings(p,2,(STR*2)(b"tf_vertex",b"v_normal"),0x8C8C)
        self.glLinkProgram(p); self.verify(p,"program","GLSL link")
        self.glUseProgram(p)
        return p

    def upload(self,rows):
        vao=UINT(); vbo=UINT()
        self.glGenVertexArrays(1,C.byref(vao)); self.glBindVertexArray(vao)
        self.glGenBuffers(1,C.byref(vbo)); self.glBindBuffer(0x8892,vbo)
        data=(FLOAT*(len(rows)*10))(*(v for r in rows for v in r))
        self.glBufferData(0x8892,C.sizeof(data),data,0x88E4)
        for loc,width,offset in ((0,3,0),(1,3,12),(2,4,24)):
            self.glEnableVertexAttribArray(loc)
            self.glVertexAttribPointer(loc,width,0x1406,0,40,PTR(offset))
        return vao

    def capture(self,vao,count,loc,phase,profile,origin):
        self.glBindVertexArray(vao)
        self.glUniform1f(loc["phase_cycles"],(phase%240)/240)
        amp,height,offset=profile
        self.glUniform1f(loc["species_offset_cycles"],offset)
        self.glUniform1f(loc["amplitude_m"],amp)
        self.glUniform1f(loc["inverse_height_m"],1/height)
        self.glUniform3f(loc["u_origin"],*origin)
        self.glDrawArrays(4,0,count)

    def feedback(self,vao,count,loc,phase,profile,origin,output):
        nbytes=count*24
        self.glBindBuffer(0x8C8E,output)
        self.glBufferData(0x8C8E,nbytes,None,0x88E1)
        self.glBindBufferBase(0x8C8E,0,output)
        self.glEnable(0x8C89)
        self.glBeginTransformFeedback(4)
        self.capture(vao,count,loc,phase,profile,origin)
        self.glEndTransformFeedback()
        self.glDisable(0x8C89)
        self.glFinish()
        self.glBindBuffer(0x8C8E,output)
        ptr=yes(self.glMapBufferRange(0x8C8E,0,nbytes,1),"transform feedback map failed")
        row_bytes=C.string_at(ptr,nbytes)
        yes(self.glUnmapBuffer(0x8C8E),"transform feedback read failed")
        return list(struct.iter_unpack("<ffffff",row_bytes))


def png(path:Path,rows:bytes,width:int,height:int):
    def chunk(name,data):
        return struct.pack(">I",len(data))+name+data+struct.pack(">I",zlib.crc32(name+data))
    body=b"".join(b"\0"+rows[off:off+width*4] for off in range(0,len(rows),width*4))
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+
                     chunk(b"IHDR",struct.pack(">IIBBBBB",width,height,8,6,0,0,0))+
                     chunk(b"IDAT",zlib.compress(body,9))+chunk(b"IEND",b""))


def run(pack:Path, shader:Path, image_dir:Path|None=None):
    os.environ.setdefault("LIBGL_ALWAYS_SOFTWARE","1")
    ctx=Context()
    try:
        program=ctx.program(*adapted_sources(shader))
        loc={n:ctx.glGetUniformLocation(program,n.encode()) for n in
             ["phase_cycles","species_offset_cycles","amplitude_m","inverse_height_m","u_origin"]}
        yes(all(i>=0 for i in loc.values()),"uniform binding unavailable")
        out=UINT(); ctx.glGenBuffers(1,C.byref(out))
        measures=[]
        vaos=[]
        ticks=(0,60,90,120,180,210,240)
        for i,name in enumerate(SHAPE_NAMES):
            species=name.rsplit("_",1)[0]
            rows=decode(pack/(name+".gltf"))
            vao=ctx.upload(rows)
            origin=((i//2-1)*3.60,0,(-1.7 if i%2==0 else 1.7))
            vaos.append((vao,len(rows),origin,species))
            max_diff=0.
            normal_diff=0.
            root_checks=0
            for tick in ticks:
                feedback=ctx.feedback(vao,len(rows),loc,tick,PROFILES[species],origin,out)
                for point,actual in zip(rows,feedback,strict=True):
                    p,n=deformation(point,tick,species)
                    max_diff=max(max_diff,max(abs(a-b) for a,b in zip(actual[:3],p)))
                    normal_diff=max(normal_diff,max(abs(a-b) for a,b in zip(actual[3:],n)))
                    if not point[-1]:
                        yes(actual[:3]==point[:3],"captured root moved")
                        root_checks+=1
            yes(max_diff<0.000002 and normal_diff<0.000002,"GLES transform result differs from independent CPU oracle")
            measures.append({"asset":name,"vertex_samples":len(rows)*len(ticks),"root_checks":root_checks,
                             "worst_position_component_error_m":round(max_diff,10),
                             "worst_normal_component_error":round(normal_diff,10)})
        ctx.glViewport(0,0,W,H)
        ctx.glEnable(0x0B71)
        ctx.glEnable(0x0B44)
        pixels={}
        for tick in (0,60,180,240):
            ctx.glClearColor(0.24,0.31,0.35,1.0)
            ctx.glClear(0x4000|0x0100)
            for vao,count,origin,species in vaos:
                ctx.capture(vao,count,loc,tick,PROFILES[species],origin)
            image=(C.c_ubyte*(4*W*H))()
            ctx.glReadPixels(0,0,W,H,0x1908,0x1401,image)
            raw=bytes(image)
            bg=raw[:4]
            counts=sum(raw[i:i+4]!=bg for i in range(0,len(raw),4))
            yes(counts>2000,"blank/empty framebuffer")
            pixels[tick]=raw
            if image_dir is not None and tick in (0,60,180):
                png(image_dir/f"phase-{tick:03d}.png",b"".join(raw[i*W*4:(i+1)*W*4] for i in range(H-1,-1,-1)),W,H)
        yes(pixels[0]==pixels[240],"full-cycle framebuffer mismatch")
        diff=sum(pixels[60][i:i+4]!=pixels[180][i:i+4] for i in range(0,4*W*H,4))
        yes(diff>100,"no visibly changed pixels")
        yes(ctx.glGetError()==0,"GLES error")
        return {"evidence":"surfaceless EGL GLES3 translation using unchanged shader stage bodies; not Godot renderer/hardware/device performance",
                "egl":ctx.version,"vendor":ctx.glGetString(0x1F00).decode(),"renderer":ctx.glGetString(0x1F01).decode(),
                "gles":ctx.glGetString(0x1F02).decode(),"captures":{"size":[W,H],"pixels_changed_60_to_180":diff,
                  "frame_0_equals_240":True,"pixel_sha256":{k:hashlib.sha256(v).hexdigest() for k,v in pixels.items()}},
                "vertex_metrics":measures}
    finally:
        ctx.close()


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--pack",type=Path,required=True)
    ap.add_argument("--shader",type=Path,required=True)
    ap.add_argument("--image-dir",type=Path)
    opts=ap.parse_args()
    try:
        print(json.dumps(run(**vars(opts)),sort_keys=True,indent=2))
    except (OSError,RuntimeError,ValueError,KeyError) as exc:
        print("EGL_REFERENCE_NOT_PASSED: "+str(exc),file=sys.stderr)
        sys.exit(1)
