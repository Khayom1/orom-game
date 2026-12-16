#!/usr/bin/env python3
"""Optional Mesa software GLES allocator/readback of all clinic mip levels only."""
import argparse
import ctypes as C
from ctypes.util import find_library
import json
import os
from pathlib import Path
import sys

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from share_atlas import KIND, chain, checked_existing, create, load_source, need, sha, PNG

EGL_NONE=0x3038
RGBA8=0x8058
RGBA=0x1908
UBYTE=0x1401
T2D=0x0DE1
FBO=0x8D40
ATTACH=0x8CE0


def bind(lib,label,result,*args):
    fn=getattr(lib,label)
    fn.restype=result
    fn.argtypes=args
    return fn


def array(*values):
    return (C.c_int*len(values))(*values)


def egl():
    os.environ["EGL_PLATFORM"]="surfaceless"
    os.environ["LIBGL_ALWAYS_SOFTWARE"]="1"
    os.environ["MESA_SHADER_CACHE_DISABLE"]="1"
    lib=C.CDLL(find_library("EGL") or "libEGL.so.1")
    P,I,U,IP=C.c_void_p,C.c_int,C.c_uint,C.POINTER(C.c_int)
    display=bind(lib,"eglGetDisplay",P,P)(None)
    need(display,"EGL display")
    major,minor=I(),I()
    need(bind(lib,"eglInitialize",U,P,IP,IP)(display,C.byref(major),C.byref(minor)),"EGL initialization")
    need(bind(lib,"eglBindAPI",U,U)(0x30A0),"EGL GLES API")
    # Core GLES 3, RGBA8, pbuffer software context.
    attrs=array(0x3040,0x0040,0x3033,0x0001,0x3024,8,0x3023,8,0x3022,8,0x3021,8,EGL_NONE)
    cfg=P();n=I()
    need(bind(lib,"eglChooseConfig",U,P,IP,C.POINTER(P),I,IP)(display,attrs,C.byref(cfg),1,C.byref(n))
         and n.value==1,"EGL software framebuffer config")
    surf=bind(lib,"eglCreatePbufferSurface",P,P,P,IP)(display,cfg,array(0x3057,1,0x3056,1,EGL_NONE))
    ctx=bind(lib,"eglCreateContext",P,P,P,P,IP)(display,cfg,None,array(0x3098,3,EGL_NONE))
    need(surf and ctx,"GLES3 pbuffer creation")
    make=bind(lib,"eglMakeCurrent",U,P,P,P,P)
    need(make(display,surf,surf,ctx),"GLES pbuffer current")
    def close():
        make(display,None,None,None)
        bind(lib,"eglDestroyContext",U,P,P)(display,ctx)
        bind(lib,"eglDestroySurface",U,P,P)(display,surf)
        bind(lib,"eglTerminate",U,P)(display)
    return close


def allocate(levels_by_slot,identity):
    close=egl()
    try:
        gl=C.CDLL(find_library("GLESv2") or "libGLESv2.so.2")
        P,I,U,UP,IP=C.c_void_p,C.c_int,C.c_uint,C.POINTER(C.c_uint),C.POINTER(C.c_int)
        def fn(n,r,*a):
            return bind(gl,"gl"+n,r,*a)
        string=fn("GetString",C.c_char_p,U)
        renderer=string(0x1F01).decode()
        need("llvmpipe" in renderer.lower() or "softpipe" in renderer.lower(),"not a Mesa software renderer")
        version=string(0x1F02).decode()
        get_error=fn("GetError",U)
        def check(where):
            e=get_error()
            need(e==0,where+" OpenGL ES error "+hex(e))
        gen=fn("GenTextures",None,I,UP)
        bind_tex=fn("BindTexture",None,U,U)
        storage=fn("TexStorage2D",None,U,I,U,I,I)
        texparam=fn("TexParameteri",None,U,U,I)
        tex=fn("TexSubImage2D",None,U,I,I,I,I,I,U,U,P)
        get=fn("GetTexLevelParameteriv",None,U,I,U,IP)
        gen_fbo=fn("GenFramebuffers",None,I,UP)
        bind_fbo=fn("BindFramebuffer",None,U,U)
        attach=fn("FramebufferTexture2D",None,U,U,U,U,I)
        status=fn("CheckFramebufferStatus",U,U)
        read=fn("ReadPixels",None,I,I,I,I,U,U,P)
        delete=fn("DeleteTextures",None,I,UP)
        del_fbo=fn("DeleteFramebuffers",None,I,UP)
        fbo=U()
        gen_fbo(1,C.byref(fbo))
        bind_fbo(FBO,fbo)
        check("create framebuffer")
        ids={}; payload={}; resolved={}
        for t in KIND:
            key=identity[t]
            levels=levels_by_slot[t]
            if key in ids:
                need(levels==levels_by_slot["near"],"incorrect aliased slot content")
                resolved[t]=ids[key].value
                continue
            sprite=U()
            gen(1,C.byref(sprite))
            bind_tex(T2D,sprite)
            storage(T2D,len(levels),RGBA8,levels[0][0],levels[0][1])
            for k,v in ((0x2800,9728),(0x2801,9987),(0x2802,33071),(0x2803,33071)):
                texparam(T2D,k,v)
            check("allocate RGBA8")
            rows=[]
            for i,(w,h,px) in enumerate(levels):
                exact=(C.c_ubyte*len(px)).from_buffer_copy(px)
                tex(T2D,i,0,0,w,h,RGBA,UBYTE,exact)
                measures=[]
                for what in (0x1000,0x1001,0x1003):
                    v=I()
                    get(T2D,i,what,C.byref(v))
                    measures.append(v.value)
                need(measures==[w,h,RGBA8],"software allocated dimensions/format")
                attach(FBO,ATTACH,T2D,sprite,i)
                need(status(FBO)==0x8CD5,"software mip framebuffer incomplete")
                data=(C.c_ubyte*(w*h*4))()
                read(0,0,w,h,RGBA,UBYTE,data)
                check("read RGBA8 level")
                need(bytes(data)==px,"mip texel readback mismatch")
                rows.append({"width":w,"height":h,"bytes":len(data),"sha256":sha(bytes(data))})
            ids[key]=sprite;resolved[t]=sprite.value;payload[key]=rows
        stats={
            "renderer":renderer,"gles":version,"distinct_texture_objects":len(ids),
            "tier_slots_share_texture":resolved["near"]==resolved["far"],
            "allocated_full_mip_payload_bytes":sum(x["bytes"] for rows in payload.values() for x in rows),
            "per_texture_mips":[x for x in payload.values()]}
        bind_fbo(FBO,0)
        del_fbo(1,C.byref(fbo))
        for i in ids.values():
            delete(1,C.byref(i))
        check("clean software texture teardown")
        return stats
    finally:
        close()


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--source",type=Path,required=True)
    cli.add_argument("--candidate",type=Path,required=True)
    x=cli.parse_args()
    old=load_source(x.source)
    candidate=checked_existing(x.candidate,create(old))
    old_levels={t:chain(v.png) for t,v in old.items()}
    new_levels={t:chain(candidate[PNG]) for t in KIND}
    need(old_levels==new_levels,"atlas payload differs")
    old_slot={t:"embedded-"+t for t in KIND}
    new_slot={t:json.loads(candidate["suman_"+t+".gltf"])["images"][0]["uri"] for t in KIND}
    a=allocate(old_levels,old_slot)
    b=allocate(new_levels,new_slot)
    need(a["distinct_texture_objects"]==2 and b["distinct_texture_objects"]==1
         and a["allocated_full_mip_payload_bytes"]==2*b["allocated_full_mip_payload_bytes"]
         and a["per_texture_mips"]==b["per_texture_mips"]*2,"software allocation result")
    print(json.dumps({"source_separate":a,"candidate_shared":b,"scope":"Software Mesa instrument only. "
          "Texture object count under controlled allocation, not Godot importer, runtime residency, "
          "physical GPU, native memory profiler, frame time, APK, or mobile device evidence."},sort_keys=True,indent=2))


if __name__=="__main__":
    main()
