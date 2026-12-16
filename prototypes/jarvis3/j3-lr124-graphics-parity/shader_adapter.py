"""Extract exact #90 finite fragment/ring; add only a disclosed GLES3 capture wrapper."""
from __future__ import annotations
import math
import re
import struct

GUARD=" if (impulse.w == 0.0) { return 0.0; }\n"
WIDTH=160
HEIGHT=104
DEFAULT=(0.,0.,100.,0.)


def f32(x):
    return struct.unpack("<f",struct.pack("<f",x))[0]


def stock_upload(x,z,raw_age,raw_strength):
    """Gate at CPU age, then pack the source Vector4 representation."""
    if any(type(v) not in (int,float) or not math.isfinite(v) for v in (x,z,raw_age,raw_strength)):
        raise ValueError("nonfinite or unsupported ripple input")
    if not -1000<=x<=1000 or not 5<z<=2300 or not 0<=raw_age<=100:
        raise ValueError("outside published finite comparison domain")
    power=min(max(raw_strength,0.),1.) if raw_age<6. else 0.
    return tuple(f32(v) for v in (x,z,raw_age,power))


def scene_centres(layout):
    start=layout.split("const STREAM :=",1)[1].split("const BASE_LANDMARKS",1)[0]
    rows=[tuple(map(float,m.split(","))) for m in re.findall(r"Vector3\(([^)]+)\)",start)]
    if len(rows)!=20:
        raise ValueError("expected exact inland source centreline")
    return tuple((x,z) for x,_y,z in rows)


def parse(shader: str, detached: str):
    stock=re.search(r"(?m)^float ring\(vec4 impulse\) \{\n[^{}]+\}\n",shader)
    fragment=re.search(r"(?ms)^void fragment\(\) \{\n([^{}]+)\}\s*$",shader)
    uniforms=re.findall(r"(?m)^uniform vec4 impulse_(\d+)=vec4\(([^)]+)\);$",shader)
    if stock is None or fragment is None:
        raise ValueError("not an exact simple stock ring and material fragment")
    original=stock[0]
    changed=detached.split("\n",1)[1]
    if changed!=original.replace("\n","\n"+GUARD,1):
        raise ValueError("detached fragment differs by more than guard")
    if [int(n) for n,_ in uniforms]!=list(range(6)) or any(tuple(map(float,v.split(",")))!=DEFAULT for _,v in uniforms):
        raise ValueError("stock defaults or six slot order drift")
    fragment=fragment[0]
    if re.findall(r"\bring\(impulse_(\d+)\)",fragment)!=list(map(str,range(6))):
        raise ValueError("stock slot call order drift")
    if any(v.lower() in fragment.lower() for v in ("rain_wetness","fog","ALPHA=","discard")):
        raise ValueError("stock fragment effects are outside approved closure")
    return original,changed,fragment


def program_sources(ring,body):
    header="#version 300 es\nprecision highp float;\n"
    vertex=header+"""void main(){
    vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
    gl_Position = vec4(p*2.0-1.0,0.0,1.0);
}"""
    slots="\n".join(f"uniform vec4 impulse_{i};" for i in range(6))
    fragment=header+f"const vec2 capture_size=vec2({float(WIDTH)},{float(HEIGHT)});\n"+slots+r"""
uniform vec2 world_center;
uniform vec2 world_span;
uniform float clock_seconds;
uniform highp sampler2D bed_albedo;
vec2 world_xz, UV;
vec3 ALBEDO, NORMAL_MAP;
float ROUGHNESS, SPECULAR, METALLIC;
layout(location=0) out vec4 material_color;
layout(location=1) out vec4 normal_inputs;
layout(location=2) out vec4 raw_slots_a;
layout(location=3) out vec4 raw_slots_b;
"""+ring+body+r"""
void main() {
    // A disclosed affine patch, not the real stream mesh, UV interpolation or camera.
    world_xz = world_center + (gl_FragCoord.xy / capture_size - 0.5) * world_span;
    UV = world_xz * 0.2;
    fragment();
    material_color = vec4(ALBEDO, ROUGHNESS);
    normal_inputs = vec4(NORMAL_MAP, SPECULAR);
    // Additional debug channels only; not claimed equivalent Godot generated code.
    raw_slots_a = vec4(ring(impulse_0), ring(impulse_1), ring(impulse_2), ring(impulse_3));
    raw_slots_b = vec4(ring(impulse_4), ring(impulse_5), METALLIC, 1.0);
}
"""
    return vertex.encode(),fragment.encode()


def cases(centers):
    a=centers[0]
    b=centers[9]
    c=centers[18]
    def upload(pos,age,power):
        return stock_upload(*pos,age,power)
    if (a,b,c)!=((510.,1790.),(-140.,735.),(240.,5.)):
        raise ValueError("pinned representative landmarks drift")
    return {
        "cold_default_source":(b,(2.2,1.9),0.,[DEFAULT]*6),
        "signed_zero_and_expired":(b,(2.2,1.9),83.2,
            [(*b,0.,-0.),upload(b,6.,.8),upload(b,17.,1.),DEFAULT,(*b,100.,-0.),DEFAULT]),
        "mixed_live_near_bogiston":(b,(2.2,1.9),83.2,
            [upload(b,.35,.85),upload((b[0]+.25,b[1]-.27),.14,.46),DEFAULT,(*b,0.,-0.),
             upload((b[0]-.11,b[1]+.22),.04,1.0),DEFAULT]),
        "all_six_live_upper":(a,(2.1,1.8),127.625,
            [upload((a[0]+.085*j,a[1]-.07*j),.13+.11*j,.22+.103*j) for j in range(6)]),
        "age_rounds_to_six_live_power":((b[0],b[1]+8.7),(2.2,1.9),35999.5,
            [upload(b,math.nextafter(6.,0.),.92),DEFAULT,DEFAULT,DEFAULT,DEFAULT,DEFAULT]),
        "seam_near_inland_clipped_sample":((c[0],c[1]+.44),(1.8,.76),10.25,
            [upload((c[0]+.25,c[1]+.26),.11,1.),upload((c[0],c[1]+.4),.11,.46),
             DEFAULT,DEFAULT,DEFAULT,DEFAULT]),
        "subnormal_and_small_finite_input":(a,(2.1,1.8),64.625,
            [upload(a,0.,2.**-149),upload(a,.08,2.**-126),upload(a,.12,.0005),DEFAULT,(*a,0.,-0.),DEFAULT]),
        "saturated_boundary_passed_cpu_gate":(b,(2.2,1.9),321.2,
            [upload(b,.2,1.2),upload(b,.4,-.3),upload((b[0]+.5,b[1]+.3),.08,1.0),
             upload(b,6.1,1.4),DEFAULT,DEFAULT]),
    }
