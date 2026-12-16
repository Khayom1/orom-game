"""Actual Mesa GLES compilation/raster capture of the pinned J2 ripple guard.

This is a detached fragment-domain fixture, not Godot's raster/lighting
pipeline, an Android native run, a stock patch, or timing evidence.
"""
from __future__ import annotations
import argparse
import ctypes as C
from hashlib import sha256
import importlib
import io
import json
import math
import os
from pathlib import Path
import struct
import sys
import tempfile

from PIL import Image

import input_pins as ip
import shader_adapter as adapter

ROOT=Path(__file__).resolve().parent
UINT,INT,PTR,FLOAT=C.c_uint,C.c_int,C.c_void_p,C.c_float
W,H=adapter.WIDTH,adapter.HEIGHT
ATTACHMENT0=0x8CE0


def helpers(root,payload):
    p=root/"helpers";p.mkdir()
    for key in ("egl_reference.py","reference.py"):
        (p/key).write_bytes(payload[ip.WIND+key])
    if "reference" in sys.modules or "egl_reference" in sys.modules:
        raise RuntimeError("unexpected already loaded EGL helpers")
    sys.path.insert(0,str(p))
    try:
        result=importlib.import_module("egl_reference")
        if Path(result.__file__).parent!=p:
            raise RuntimeError("foreign EGL helper")
        return result
    finally:
        sys.path.remove(str(p))


class Raster:
    def __init__(self,hel,bed):
        self.h=hel
        self.g=hel.Context()
        functions={
            "glGenTextures":(None,INT,C.POINTER(UINT)),
            "glBindTexture":(None,UINT,UINT),"glTexParameteri":(None,UINT,UINT,INT),
            "glTexImage2D":(None,UINT,INT,INT,INT,INT,INT,UINT,UINT,PTR),
            "glGenerateMipmap":(None,UINT),"glActiveTexture":(None,UINT),
            "glPixelStorei":(None,UINT,INT),
            "glGenFramebuffers":(None,INT,C.POINTER(UINT)),"glBindFramebuffer":(None,UINT,UINT),
            "glFramebufferTexture2D":(None,UINT,UINT,UINT,UINT,INT),"glCheckFramebufferStatus":(UINT,UINT),
            "glDrawBuffers":(None,INT,C.POINTER(UINT)),"glReadBuffer":(None,UINT),
            "glUniform4f":(None,INT,FLOAT,FLOAT,FLOAT,FLOAT),"glUniform2f":(None,INT,FLOAT,FLOAT),
            "glUniform1i":(None,INT,INT),
        }
        for name,(result,*args) in functions.items():
            setattr(self,name,hel.bind(self.g.gles,name,result,*args))
        self.fbo=UINT()
        self.glGenFramebuffers(1,C.byref(self.fbo))
        self.glBindFramebuffer(0x8D40,self.fbo)
        self.outputs=(UINT*4)()
        self.glGenTextures(4,self.outputs)
        for i,texture in enumerate(self.outputs):
            self.glBindTexture(0x0DE1,texture)
            self.glTexParameteri(0x0DE1,0x2801,0x2600)
            self.glTexParameteri(0x0DE1,0x2800,0x2600)
            self.glTexImage2D(0x0DE1,0,0x8814,W,H,0,0x1908,0x1406,None)  # RGBA32F
            self.glFramebufferTexture2D(0x8D40,ATTACHMENT0+i,0x0DE1,texture,0)
        self.glDrawBuffers(4,(UINT*4)(*(ATTACHMENT0+i for i in range(4))))
        if self.glCheckFramebufferStatus(0x8D40)!=0x8CD5 or self.g.glGetError():
            raise RuntimeError("four floating-point GLES draw attachments unavailable; no silent downgrade")
        self.bed=UINT()
        self.glGenTextures(1,C.byref(self.bed))
        self.glActiveTexture(0x84C0)
        self.glBindTexture(0x0DE1,self.bed)
        self.glPixelStorei(0x0CF5,1)
        with Image.open(io.BytesIO(bed)) as tex:
            if tex.format!="JPEG":
                raise ValueError("pinned bed bitmap is not JPEG")
            decoded=tex.convert("RGBA")
            self.tex_size=decoded.size
            data=decoded.tobytes()
        self.texture_sha256=sha256(data).hexdigest()
        raw=(C.c_ubyte*len(data)).from_buffer_copy(data)
        self.glTexImage2D(0x0DE1,0,0x8C43,*self.tex_size,0,0x1908,0x1401,raw)  # SRGB8_ALPHA8
        self.glTexParameteri(0x0DE1,0x2801,0x2703)  # linear mipmap linear
        self.glTexParameteri(0x0DE1,0x2800,0x2601)
        self.glTexParameteri(0x0DE1,0x2802,0x2901)
        self.glTexParameteri(0x0DE1,0x2803,0x2901)
        self.glGenerateMipmap(0x0DE1)
        array=UINT();self.g.glGenVertexArrays(1,C.byref(array));self.g.glBindVertexArray(array)
        self.g.glViewport(0,0,W,H)
        self.g.glDisable(0x0B71)
        self.g.glDisable(0x0BE2)
        self.g.glDisable(0x0B44)
        self.g.glDisable(0x0BD0)
        self.sample=(C.c_float*(W*H*4))()
        self.glPixelStorei(0x0D05,1)
        if self.g.glGetError():
            raise RuntimeError("software material texture or draw setup returned GLES error")

    def close(self):
        self.g.close()

    def program(self,ring,body):
        v,f=adapter.program_sources(ring,body)
        prog=self.g.glCreateProgram()
        for k,src in ((0x8B31,v),(0x8B30,f)):
            s=self.g.glCreateShader(k)
            self.g.glShaderSource(s,1,(C.c_char_p*1)(src),None)
            self.g.glCompileShader(s)
            self.g.verify(s,"shader","comparison shader compile failed")
            self.g.glAttachShader(prog,s)
            self.g.glDeleteShader(s)
        self.g.glLinkProgram(prog)
        self.g.verify(prog,"program","comparison shader link failed")
        names=["bed_albedo","world_center","world_span","clock_seconds"]+[f"impulse_{i}" for i in range(6)]
        loc={name:self.g.glGetUniformLocation(prog,name.encode()) for name in names}
        if not all(k>=0 for k in loc.values()):
            raise RuntimeError("uniform binding was filtered/absent")
        return prog,loc

    def draw(self,source,scene):
        program,p=source
        centre,span,tick,slots=scene
        self.g.glUseProgram(program)
        self.glUniform1i(p["bed_albedo"],0)
        self.glUniform2f(p["world_center"],*centre)
        self.glUniform2f(p["world_span"],*span)
        self.g.glUniform1f(p["clock_seconds"],tick)
        for i,impulse in enumerate(slots):
            self.glUniform4f(p[f"impulse_{i}"],*impulse)
        self.g.glDrawArrays(4,0,3)
        self.g.glFinish()
        out=[]
        for j in range(4):
            self.glReadBuffer(ATTACHMENT0+j)
            self.g.glReadPixels(0,0,W,H,0x1908,0x1406,self.sample)
            out.append(bytes(self.sample))
        if self.g.glGetError():
            raise RuntimeError("GLES float capture error")
        return out

    def renderer(self):
        return {k:self.g.glGetString(g).decode() for k,g in (("vendor",0x1F00),("renderer",0x1F01),("version",0x1F02))}|{"egl":self.g.version}


def compare(a,b):
    if len(a)!=len(b) or len(a)%4:
        raise ValueError("invalid float capture")
    bits=values=zero_sign=max_ulp=0
    error=0.0
    def ordered(v):
        # Monotonic raw binary32 ordering; signs have no numeric difference at zero.
        return (~v)&0xFFFFFFFF if v&0x80000000 else v|0x80000000
    for p,q,pb,qb in zip(struct.iter_unpack("<f",a),struct.iter_unpack("<f",b),
                          struct.iter_unpack("<I",a),struct.iter_unpack("<I",b),strict=True):
        x,y=p[0],q[0]
        if not math.isfinite(x) or not math.isfinite(y):
            raise ValueError("nonfinite shader output")
        different=pb[0]!=qb[0]
        bits+=different
        if x!=y:
            values+=1
            error=max(error,abs(x-y))
            max_ulp=max(max_ulp,abs(ordered(pb[0])-ordered(qb[0])))
        elif x==0. and different:
            zero_sign+=1
    return {"component_count":len(a)//4,"different_bits":bits,"different_real_values":values,
            "opposite_signed_zero_components":zero_sign,"maximum_abs_difference":error,
            "maximum_binary32_ulp_difference_excluding_zero_sign":max_ulp}


def rgb8_metrics(a,b,albedo):
    differ=0
    maximum=0
    def byte(value):
        clipped=min(max(value,0.0),1.0)
        return round((clipped**(1.0/2.2) if albedo else clipped)*255.0)
    for x,y in zip(struct.iter_unpack("<ffff",a),struct.iter_unpack("<ffff",b),strict=True):
        by=[abs(byte(c)-byte(d)) for c,d in zip(x[:3],y[:3])]
        differ+=any(by)
        maximum=max(maximum,max(by))
    return {"converted_rgb8_pixels_differing":differ,"maximum_rgb8_code_difference":maximum}


def admit_material_or_explain(primary,raw):
    # Deliberately small acceptance envelope: max two ULPs in captured
    # 0..1 material values, absolute <= (2 * binary32 epsilon).
    # Raw ring terms must be mathematically exact (signed zero separately).
    if (any(m["maximum_binary32_ulp_difference_excluding_zero_sign"]>2 or
            m["maximum_abs_difference"]>2**-22 for m in primary) or
            any(m["different_real_values"] for m in raw)):
        raise RuntimeError("finite graphics parity exceeds material or exact raw envelope")


def channel_difference(material,normal):
    metrics=[compare(x,y) for x,y in zip(material[:2],normal[:2],strict=True)]
    return {"changed_color_and_normal_components":sum(x["different_real_values"] for x in metrics),
            "abs_max":max(x["maximum_abs_difference"] for x in metrics)}


def alpha_data(r):
    # Every pixel actually written: roughness, specular, constant last channel.
    expected=(0.4,0.28,1.0)
    for k,v in zip((0,1,3),expected):
        raw=r[k]
        for q in range(12,len(raw),16):
            if abs(struct.unpack_from("<f",raw,q)[0]-v)>0.000001:
                raise RuntimeError("unwritten pixel or wrong constant capture channel")


def draw_png(destination,captures):
    # Encoded as a material-channel atlas, not a native world screenshot.
    result=Image.new("RGB",(2*W,2*H))
    for tile,(y,x,linear) in enumerate(((0,0,True),(0,1,True),(1,0,False),(1,1,False))):
        source=captures[x][y]
        px=bytearray()
        for r,g,b,_ in struct.iter_unpack("<ffff",source):
            for v in (r,g,b):
                value=min(max(v,0.0),1.0)
                px.append(round((value**(1/2.2) if linear else value)*255.0))
        im=Image.frombytes("RGB",(W,H),bytes(px)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        result.paste(im,(x*W,y*H))
    result.save(destination,format="PNG",compress_level=9)


def replay(args):
    payload,pins=ip.source_set(args.git_dir.resolve())
    provenance=ip.custody(payload,pins)
    base=payload["base"]
    shader=base["shaders/rural_stream.gdshader"].decode()
    original,detached,body=adapter.parse(shader,payload["ripple"][ip.RIPPLE+"author/candidate/rural_stream_ring.fragment.txt"].decode())
    centres=adapter.scene_centres(base["game/rural_layout.gd"].decode())
    cases=adapter.cases(centres)
    with tempfile.TemporaryDirectory(prefix="ripple-fragment-peer-") as td:
        root=Path(td)
        runtime=root/"runtime";runtime.mkdir(mode=0o700)
        os.environ.update(XDG_CACHE_HOME=str(runtime),XDG_RUNTIME_DIR=str(runtime),LIBGL_ALWAYS_SOFTWARE="1")
        os.environ.setdefault("LP_NUM_THREADS","2")
        src=helpers(root,payload["wind"])
        gpu=Raster(src,base["assets/surfaces/coast_sand_02.jpg"])
        try:
            old=gpu.program(original,body)
            new=gpu.program(detached,body)
            expired=gpu.program(detached.replace(adapter.GUARD, " if (impulse.z >= 6.0 || impulse.w == 0.0) { return 0.0; }\n"),body)
            reports={}
            screenshots={}
            pcount=0
            for label,case in cases.items():
                a=gpu.draw(old,case);b=gpu.draw(new,case)
                alpha_data(a);alpha_data(b)
                one=[compare(x,y) for x,y in zip(a,b,strict=True)]
                try:
                    admit_material_or_explain(one[:2],one[2:])
                except RuntimeError as reason:
                    raise RuntimeError(f"{reason} at {label}: {one}") from reason
                reports[label]={"phase_seconds":case[2],"probe_center_xz":case[0],"probe_span_xz":case[1],
                    "packed_impulses":case[3],"material_color":one[0],"material_normals":one[1],
                    "raw_ring_slots_0_to_3":one[2],"raw_ring_slots_4_and_5":one[3],
                    "atlas_albedo_conversion":rgb8_metrics(a[0],b[0],True),
                    "atlas_normal_conversion":rgb8_metrics(a[1],b[1],False),
                    "old_albedo_bits_sha256":sha256(a[0]).hexdigest(),"candidate_albedo_bits_sha256":sha256(b[0]).hexdigest(),
                    "old_normal_bits_sha256":sha256(a[1]).hexdigest(),"candidate_normal_bits_sha256":sha256(b[1]).hexdigest()}
                pcount+=W*H
                if label in ("mixed_live_near_bogiston","age_rounds_to_six_live_power"):
                    screenshots[label]=(a,b)
            slot_case=cases["mixed_live_near_bogiston"]
            silence=(*slot_case[:3],[adapter.DEFAULT]*6)
            actual=gpu.draw(new,slot_case);null=gpu.draw(new,silence)
            zero_negative=channel_difference(actual,null)
            late=cases["age_rounds_to_six_live_power"]
            if late[3][0][2]!=6.0 or late[3][0][3]<=0.0:
                raise RuntimeError("packed positive-strength age rounded to six witness absent")
            expiry_negative=channel_difference(gpu.draw(new,late),gpu.draw(expired,late))
            if zero_negative["changed_color_and_normal_components"]<100 or expiry_negative["changed_color_and_normal_components"]<100:
                raise RuntimeError("negative control too weak to prove active ripple behavior")
            if args.image is not None:
                if args.image.exists():
                    raise ValueError("refusing to overwrite existing capture")
                draw_png(args.image,screenshots["mixed_live_near_bogiston"])
            output={"source_receipts":provenance,"software_renderer":gpu.renderer(),
                    "backend_scope":"exact fragment bodies adapted into surfaceless desktop GLES float MRT; not Godot compiler, Android GPU, stock stream raster, or performance",
                    "paired_samples_per_variant":pcount,"material_linear_attachments":["RGBA32F Albedo+roughness","RGBA32F NormalMap+specular"],
                    "extra_debug_attachments":["RGBA32F raw 0–3","RGBA32F raw 4–5+metallic+sentinel"],
                    "sample_grid":[W,H],"raw_bed_jpeg_sha256":sha256(base["assets/surfaces/coast_sand_02.jpg"]).hexdigest(),
                    "decoded_exact_bed_rgba8_sha256":gpu.texture_sha256,"bed_source_resolution":gpu.tex_size,
                    "bed_decode_engine_equivalence":False,
                     "case_results":reports,"verified_guard_result":"raw finite values equal except signed-zero bits; material channels within two binary32 ULP and 2^-22 absolute on tested Mesa renderer",
                    "known_author_math_caveat":"signed-zero intermediate bits can differ; this fixture reports raw ring signed-bit parity separately",
                    "controls":{"forbidden_zero_all_positive_impulses":zero_negative,"forbidden_drop_packed_age_6_alive":expiry_negative},
                    "excluded":["no material wet or fog control in original stream fragment; upstream weather applied outside this closure",
                                "same literal fragment with reference world_xz and UV, not coverage/interpolation/lighting/shadows",
                                "neither raw exponent overflow beyond finite bounded controls nor Android FMA/denormal is inferred",
                                "debug MRT changes compiler context; no native resource occupancy, draw time, or FPS is inferred"]}
            if args.image is not None:output["reference_channel_atlas_sha256"]=sha256(args.image.read_bytes()).hexdigest()
            return output
        finally:
            gpu.close()


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-dir",type=Path,required=True)
    parser.add_argument("--image",type=Path,help="new optional diagnostic channel PNG")
    opt=parser.parse_args()
    sys.dont_write_bytecode=True
    try:
        print(json.dumps(replay(opt),indent=2,sort_keys=True,allow_nan=False))
    except (ValueError,RuntimeError,OSError,KeyError) as e:
        print("REFUSED: "+str(e),file=sys.stderr)
        sys.exit(1)
