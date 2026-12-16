#!/usr/bin/env python3
"""Deterministic, dependency-free source for the two fictional OROM shops."""

# Original project-authored geometry, lettering and procedural palette.
import argparse
import base64
import hashlib
import json
import math
from pathlib import Path
import struct

PALETTE = {
    "plaster-g": "#d0b696", "plaster-m": "#aeb79c", "patch": "#c3ab8d",
    "masonry": "#9d8a76", "concrete": "#ada897", "floor": "#bfab8b",
    "shop-interior": "#d7c9ac", "ceil": "#d4c5a6", "wood": "#805a40",
    "lightwood": "#b68654", "metal-g": "#778887", "metal-m": "#986c60",
    "trim-g": "#486865", "trim-m": "#4f644e", "dark": "#34403c",
    "glass": "#555f56", "sign-g": "#335955", "sign-m": "#623f31",
    "paint": "#f4e6be", "crate": "#9b714d", "jute": "#af9168",
    "carrot": "#ca8f3d", "leaf": "#75854b", "red": "#a66043",
    "blue": "#62727d", "cream": "#e4d3a7", "iron": "#655c55"
}
GLYPH = {
    "А":"01110/10001/10001/11111/10001/10001/10001",
    "В":"11110/10001/10001/11110/10001/10001/11110",
    "Г":"11111/10000/10000/10000/10000/10000/10000",
    "Д":"01110/01010/01010/01010/10001/11111/10001",
    "З":"01110/10001/00001/00110/00001/10001/01110",
    "И":"10001/10001/10011/10101/11001/10001/10001",
    "К":"10001/10010/10100/11000/10100/10010/10001",
    "Л":"00111/00101/00101/01001/01001/10001/10001",
    "М":"10001/11011/10101/10101/10001/10001/10001",
    "О":"01110/10001/10001/10001/10001/10001/01110",
    "Р":"11110/10001/10001/11110/10000/10000/10000",
    "С":"01111/10000/10000/10000/10000/10000/01111",
    "У":"10001/10001/10001/01010/00100/01000/10000",
    "Х":"10001/10001/01010/00100/01010/10001/10001",
    "Ӣ":"10001/10001/10011/10101/11001/10001/10001",
    "Ӯ":"10001/10001/10001/01010/00100/01000/10000",
    "Ҳ":"10001/10001/10001/11111/10001/10001/10001",
}
GROCERY = "grocery"
GENERAL = "general"
SHOPS = {
    GROCERY: {"name":"ХӮРОКВОРӢ", "width":6.40, "depth":4.60, "wall":2.88,
              "door_x":-1.45, "door_w":1.08, "window_x":1.14, "window_w":2.10,
              "plaster":"plaster-g", "roof":"metal-g", "trim":"trim-g", "sign":"sign-g"},
    GENERAL: {"name":"МОЛҲОИ РӮЗГОР", "width":7.80, "depth":5.60, "wall":3.01,
              "door_x":1.69, "door_w":1.16, "window_x":-1.29, "window_w":2.70,
              "plaster":"plaster-m", "roof":"metal-m", "trim":"trim-m", "sign":"sign-m"},
}
FLOOR, DOOR_H = .12, 2.16
T = .18

def sub(a, b): return tuple(x - y for x, y in zip(a, b))
def mul(a, n): return tuple(x * n for x in a)
def dot(a, b): return sum(x * y for x, y in zip(a, b))
def norm(a):
    length = math.sqrt(dot(a,a))
    return mul(a, 1/length)
def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])

def stable_json(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2).encode() + b"\n"

def rgb(material):
    raw = PALETTE[material]
    return tuple(int(raw[i:i+2], 16) for i in (1,3,5))

def linear8(component):
    s = component / 255.0
    return round(255 * (s/12.92 if s <= .04045 else ((s+.055)/1.055)**2.4))

class Model:
    def __init__(self):
        self.faces, self.boxes = [], {}
        self.layer = "shell"
    def face(self, face, color):
        d1, d2 = sub(face[1],face[0]), sub(face[2],face[0])
        normal = norm(cross(d1,d2))
        self.faces.append((tuple(face), color, normal, self.layer))
    def solid(self, bot, top, color):
        for j in range(4):
            k=(j+1)%4
            self.face((bot[j],bot[k],top[k],top[j]),color)
        self.face(tuple(top), color)
        self.face(tuple(reversed(bot)),color)
    def box(self, x,l,y,r,z,h,c, proxy=None):
        assert x<r and z<h and l<y
        # Top and bottom contours both CCW seen from above, outward faces.
        contour=[(x,z),(x,h),(r,h),(r,z)]
        self.solid([(a,l,b) for a,b in contour],[(a,y,b) for a,b in contour],c)
        if proxy:
            assert proxy not in self.boxes
            self.boxes[proxy]=[[x,l,z],[r,y,h]]
    def roof(self,x0,x1,z0,z1,hfun,th,c):
        contour=[(x0,z0),(x0,z1),(x1,z1),(x1,z0)]
        self.solid([(a,hfun(a,b)-th,b) for a,b in contour],
                   [(a,hfun(a,b),b) for a,b in contour],c)
    def flat(self,x0,y0,x1,y1,z,c):
        self.face(((x0,y0,z),(x1,y0,z),(x1,y1,z),(x0,y1,z)),c)

def sign(model, wording, cx, cy, z, w, h, near):
    scale=min(w/(6*len(wording)+1), h/11)
    start=cx-scale*(6*len(wording)-1)/2
    v=cy+4.25*scale
    for i,c in enumerate(wording):
        if c==" ": continue
        x=start+i*6*scale
        for j,row in enumerate(GLYPH[c].split("/")):
            k=0
            while k<5:
                if row[k]=="0":
                    k+=1
                    continue
                n=k+1
                while n<5 and row[n]=="1": n+=1
                model.flat(x+k*scale,v-(j+1)*scale,x+n*scale,v-j*scale,z,"paint")
                k=n
        if c in "ӢӮ":
            model.flat(x+.65*scale,v+1.05*scale,x+4.35*scale,v+1.85*scale,z,"paint")
        if c=="Ҳ":
            model.flat(x+4*scale,v-8.35*scale,x+5*scale,v-7*scale,z,"paint")

def rack(m,x,z,w,d,height,near,style):
    m.layer="fixtures"
    m.box(x,FLOOR,height,x+w,z,z+d,"wood",proxy=style)
    if near:
        # Recessed solid background was placed by caller; shelves on open face.
        for y in (.43,.82,1.27,1.66):
            m.box(x-.035,y,y+.04,x+w+.035,z,z+d+.24,"lightwood")
        for n in range(8):
            col=("cream","leaf","red","blue")[n%4]
            level=.47+(.39 if n>=4 else 0)
            x0=x+.09+n%4*(w-.16)/4
            m.box(x0,level,level+.12+.017*(n%3),x0+.105,z+d+.11,z+d+.21,col)
    else:
        m.box(x,.53,.57,x+w,z+d,z+d+.19,"lightwood")
        m.box(x,1.19,1.23,x+w,z+d,z+d+.19,"lightwood")

def make(variant, near):
    d=SHOPS[variant]
    m=Model()
    X,Z=d["width"]/2,d["depth"]/2
    wall=d["wall"]; dx=d["door_x"]; dw=d["door_w"]
    dl,dr=dx-dw/2,dx+dw/2
    wx,ww=d["window_x"],d["window_w"]
    wl,wr=wx-ww/2,wx+ww/2
    wy0,wy1=(.96,2.04) if variant==GROCERY else (.93,2.17)
    pl,trim,roof=d["plaster"],d["trim"],d["roof"]
    box=m.box
    m.layer="ground"
    box(-X-.035,0,FLOOR-.004,X+.035,-Z-.035,Z+.19,"masonry","foundation")
    box(-X+T,FLOOR-.018,FLOOR,X-T,-Z+T,Z+.19,"floor")
    # 1.60 m clear level landing, 1.32 m wide approach at 1:13.3.
    box(dx-.83,0,FLOOR,dx+.83,Z+.19,Z+1.81,"concrete","approach_landing")
    m.roof(dx-.71,dx+.71,Z+1.81,Z+3.41,
           lambda x,z:FLOOR*(Z+3.41-z)/1.60,.025,"concrete")
    m.layer="shell"
    box(-X,FLOOR,wall,-X+T,-Z,Z,pl,"west")
    box(X-T,FLOOR,wall,X,-Z,Z,pl,"east")
    box(-X+T,FLOOR,wall,X-T,-Z,-Z+T,pl,"rear")
    left,right=sorted(((dl,dr,"door"),(wl,wr,"window")))
    cur=-X+T
    for x0,x1,label in (left,right):
        box(cur,FLOOR,wall,x0,Z-T,Z,pl,"front-"+label+"-left")
        ceiling=FLOOR+DOOR_H if label=="door" else wy1
        box(x0,ceiling,wall,x1,Z-T,Z,pl,label+"-header")
        if label=="window":
            box(x0,FLOOR,wy0,x1,Z-T,Z,pl,"window-spandrel")
        cur=x1
    box(cur,FLOOR,wall,X-T,Z-T,Z,pl,"front-right")
    # Preserve clear nominal doorway: trim stays outside gap.
    for x in (dl-.07,dr):
        box(x,FLOOR,FLOOR+DOOR_H+.06,x+.07,Z-.025,Z+.051,trim)
    box(dl-.07,FLOOR+DOOR_H,FLOOR+DOOR_H+.057,dr+.07,Z-.025,Z+.051,trim)
    box(wl,wy0,wy1,wr,Z-.142,Z-.097,"glass","window-infill")
    box(wl-.11,wy0-.097,wy0+.009,wr+.11,Z-.10,Z+.16,"wood")
    for y in (wy0,wy1-.058):
        box(wl-.032,y,y+.058,wr+.032,Z-.03,Z+.041,trim)
    muntins=([wl,wx,wr-.051] if variant==GROCERY else [wl,wl+ww/3,wl+2*ww/3,wr-.051])
    for x in muntins:
        box(x,wy0,wy1,x+.051,Z-.03,Z+.040,trim)
    if near:
        mid=(wy0+wy1)/2
        box(wl,mid,mid+.033,wr,Z-.03,Z+.039,trim)
        for side in (-1,1):
            for j in range(10):
                z=-Z+.16+.222*j
                x=side*X
                x0,x1=sorted((x,x+side*.021))
                box(x0,.18+.019*(j%3),.29+.019*(j%3),x1,z,z+.13,"patch")
        # Front base-splash band under the glass, not across approach.
        box(wl-.085,.16,.29,wr+.085,Z,Z+.025,"masonry")
    # Fictional, directly generated word marks. No font asset or logos.
    sx=.10 if variant==GROCERY else -.05
    sw=3.24 if variant==GROCERY else 4.19
    sy=wall+.140
    box(sx-sw/2,sy-.19,sy+.19,sx+sw/2,Z+.011,Z+.053,d["sign"])
    if near:
        box(sx-sw/2+.04,sy-.161,sy-.148,sx+sw/2-.04,Z+.053,Z+.057,"paint")
    sign(m,d["name"],sx,sy,Z+.059,sw-.20,.315,near)
    m.layer="fixtures"
    # Fixture backs have complete AABB extents; each visual shelf lip is still inset.
    if variant==GROCERY:
        rack(m,-.54,-Z+.28,2.55,.32,1.82,near,"rear-rack")
        box(1.76,.12,.99,2.70,-1.12,.69,"wood","service-counter")
        box(1.72,.99,1.045,2.73,-1.16,.73,"lightwood")
        box(-.25,.12,.76,1.03,.20,.75,"wood","island")
        box(-.28,.76,.80,1.06,.17,.78,"lightwood")
        if near:
            for j in range(4):
                x=-.20+j*.294
                box(x,.80,.896,x+.23,.27,.68,"crate")
                box(x+.02,.896,.93,x+.21,.29,.655,("leaf","carrot","red","cream")[j])
            box(2.26,1.045,1.17,2.52,.29,.56,"iron")
    else:
        rack(m,-2.65,-Z+.32,4.10,.40,1.86,near,"rear-rack")
        box(-2.96,.12,.91,-1.44,.08,1.05,"wood","service-counter")
        box(-3.00,.91,.96,-1.40,.04,1.09,"lightwood")
        box(-.95,.12,.76,.48,-.88,-.04,"wood","bolt-bin")
        box(-.99,.76,.805,.52,-.92,0,"lightwood")
        if near:
            for j in range(5):
                x=-.90+j*.267
                box(x,.805,.895,x+.21,-.80,-.16,("cream","blue","red","jute","leaf")[j])
            for j in range(3):
                z=.21+.24*j
                box(-2.79,.96,1.10,-2.46,z,z+.19,"iron")
        box(-2.90,FLOOR,.37,-2.39,-.69,-.05,"jute","stock")
    m.layer="roof"
    earth=wall+.045
    if variant==GROCERY:
        def crown(x,z): return earth+.73*(1-abs(x)/(X+.29))
        # Join solid roof halves on ridge and front and rear gable closures.
        for a,b in ((-X-.29,0),(0,X+.29)):
            m.roof(a,b,-Z-.33,Z+.36,crown,.073,roof)
        for z,v in ((Z-.005,1),(-Z+.005,-1)):
            pts=((-X,wall-.04,z),(X,wall-.04,z),(0,crown(0,z)-.04,z))
            m.face(pts if v>0 else tuple(reversed(pts)),pl)
        for j in range(16 if near else 1):
            x=-X-.23+j*(2*(X+.23)/15) if near else 0
            m.roof(x-.018,x+.018,-Z-.33,Z+.36,lambda a,b:crown(a,b)+.024,.025,roof)
    else:
        def crown(x,z): return earth+.27+.12*(z+Z)/max(1,2*Z)
        m.roof(-X-.31,X+.31,-Z-.40,Z+.31,crown,.077,roof)
        for a,b,z0,z1 in ((-X,-X+T,-Z,Z),(X-T,X,-Z,Z),
                           (-X+T,X-T,-Z,-Z+T),(-X+T,X-T,Z-T,Z)):
            cap=[(a,z0),(a,z1),(b,z1),(b,z0)]
            m.solid([(x,wall,z) for x,z in cap], [(x,crown(x,z)-.070,z) for x,z in cap],pl)
        if near:
            for j in range(19):
                x=-X-.25+j*(2*(X+.25)/18)
                m.roof(x-.015,x+.015,-Z-.40,Z+.31,
                       lambda a,b:crown(a,b)+.023,.024,roof)
    # Independent shade canopies with width and support adjusted per footprint.
    af,at=(-X-.18,.46) if variant==GROCERY else (-X-.17,X+.17)
    reach=1.19 if variant==GROCERY else 1.48
    def shade(x,z):return wall-.265-.20*(z-Z)/reach
    m.roof(af,at,Z+.037,Z+reach,shade,.062,roof)
    rib_count=9 if near else 3
    for j in range(rib_count):
        x=af+.075+j*(at-af-.15)/(rib_count-1)
        m.roof(x-.013,x+.013,Z+.04,Z+reach,
               lambda a,b:shade(a,b)+.018,.019,roof)
    for x in [af+.17, at-.17]:
        if abs(x-dx)<1.05: continue
        z=Z+reach-.11
        box(x-.045,FLOOR,shade(x,z)-.048,x+.045,z-.044,z+.044,trim,"canopy-post-"+str(x))
        box(x-.090,0,.235,x+.090,z-.089,z+.089,"concrete","canopy-foot-"+str(x))
    return m

def door(variant):
    w=SHOPS[variant]["door_w"]-.042
    m=Model(); t=SHOPS[variant]["trim"]
    m.box(0,.008,DOOR_H-.018,w,-.024,.024,t)
    m.box(.087,.93,1.89,w-.077,.025,.038,"lightwood")
    m.box(.102,.965,1.86,w-.102,.038,.043,"glass")
    m.box(.087,.31,.77,w-.080,.024,.039,"wood")
    m.box(w-.143,.98,1.015,w-.063,.043,.060,"iron")
    m.box(w-.143,.98,1.015,w-.063,-.060,-.024,"iron")
    return m

def glb(m,name):
    verts, faces, idx={},[],[]
    lo,hi=[math.inf]*3,[-math.inf]*3
    for pts,mat,n,_ in m.faces:
        col=tuple(linear8(v) for v in rgb(mat))
        poly=[]
        for v in pts:
            for i,a in enumerate(v):
                lo[i]=min(lo[i],a)
                hi[i]=max(hi[i],a)
            key=v+n+col
            if key not in verts:
                verts[key]=len(verts)
                faces.append(struct.pack("<6f4B", *(v+n+col+(255,))))
            poly.append(verts[key])
        for j in range(1,len(poly)-1): idx.extend([poly[0],poly[j],poly[j+1]])
    dat=b"".join(faces)
    binary=dat+struct.pack("<%dH"%len(idx),*idx)
    j={"asset":{"version":"2.0","generator":"OROM LR-087 original shops"},
       "scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0,"name":name}],
       "meshes":[{"name":name,"primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"COLOR_0":2},
             "indices":3,"material":0,"mode":4}]}],"materials":[{"name":"painted-matte-palette",
             "pbrMetallicRoughness":{"baseColorFactor":[1,1,1,1],"metallicFactor":0,"roughnessFactor":.90}}],
       "buffers":[{"byteLength":len(binary)}],
       "bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":len(dat),"byteStride":28,"target":34962},
                      {"buffer":0,"byteOffset":len(dat),"byteLength":2*len(idx),"target":34963}],
       "accessors":[{"bufferView":0,"byteOffset":0,"componentType":5126,"type":"VEC3","count":len(verts),"min":lo,"max":hi},
          {"bufferView":0,"byteOffset":12,"componentType":5126,"type":"VEC3","count":len(verts)},
          {"bufferView":0,"byteOffset":24,"componentType":5121,"normalized":True,"type":"VEC4","count":len(verts)},
          {"bufferView":1,"byteOffset":0,"componentType":5123,"type":"SCALAR","count":len(idx),"min":[min(idx)],"max":[max(idx)]}]}
    header=json.dumps(j,sort_keys=True,separators=(",",":")).encode()
    header+=b" "*((-len(header))%4)
    binary+=b"\0"*((-len(binary))%4)
    file=struct.pack("<4sII",b"glTF",2,28+len(header)+len(binary))+struct.pack("<I4s",len(header),b"JSON")+header+struct.pack("<I4s",len(binary),b"BIN\0")+binary
    return file,{"triangles":len(idx)//3,"vertices":len(verts),"draw_primitives":1,
                 "bounds_m":[[round(v,4) for v in lo],[round(v,4) for v in hi]],
                 "bytes":len(file),"sha256":hashlib.sha256(file).hexdigest()}

def trimnum(n):return f"{n:.2f}"

def panel(m,cx,cy,s,cut=False):
    eye=norm((.47,.29,1) if not cut else (.18,2,.42))
    right=norm(cross((0,1,0),eye)); up=norm(cross(eye,right))
    light=norm((-.39,.844,.60)); origin=(0,.99,.55)
    def pix(p): return (cx+dot(sub(p,origin),right)*s,cy-dot(sub(p,origin),up)*s)
    v=[]
    rec=[]
    for pts,mat,n,layer in m.faces:
        if cut and layer=="roof":
            continue
        if cut and layer=="shell" and min(p[2] for p in pts)>SHOPS[GENERAL]["depth"]/2-1.30:
            continue
        if dot(n,eye)<=1e-5: continue
        depth=sum(dot(p,eye) for p in pts)/len(pts)
        strength=.68+.32*max(0,dot(n,light))
        color="#"+''.join(f"{round(c*strength):02x}" for c in rgb(mat))
        coords=" ".join(",".join(map(trimnum,pix(p))) for p in pts)
        rec.append((depth, f'<polygon points="{coords}" fill="{color}" stroke="{color}" stroke-width=".23"/>'))
    for _,shape in sorted(rec):v.append(shape)
    return "\n".join(v)

def plate(near,far):
    lines=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1560 1190" width="1560" height="1190" role="img">',
           '<title>OROM · Ду дӯкони деҳот · near, far and cutaway evidence</title>',
           '<defs><linearGradient id="bg" x2="0" y2="1"><stop stop-color="#e7e7d5"/><stop offset="1" stop-color="#fbf4db"/></linearGradient></defs>',
           '<rect width="1560" height="1190" fill="#232d29"/>',
           '<g font-family="DejaVu Sans,sans-serif" fill="#f3e7c3"><text x="55" y="60" font-size="36" font-weight="bold">OROM · Ду дӯкони деҳот</text>',
           '<text x="55" y="95" font-size="17" letter-spacing="3">LR-087 · J2 ORIGINAL ASSET EVIDENCE · MATCHED CAMERA SCALE</text></g>']
    for i,v in enumerate(SHOPS):
        for j,(model,label) in enumerate(((near[v],"NEAR"),(far[v],"FAR"),(near[v],"ROOF-OFF"))):
            x=45+743*i; y=125+339*j
            lines.extend([f'<rect x="{x}" y="{y}" width="727" height="325" rx="15" fill="url(#bg)"/>',
                 f'<ellipse cx="{x+362}" cy="{y+180}" rx="255" ry="80" fill="#c5c1a4" opacity=".45"/>',
                 panel(model,x+368,y+163,37,cut=j==2),
                 f'<g fill="#243c36" font-family="DejaVu Sans,sans-serif" font-size="16"><text x="{x+20}" y="{y+304}" font-weight="bold">{SHOPS[v]["name"]} · {label}</text><path d="M{x+610} {y+293}h37m-37 -4v8m37 -8v8" stroke="#243c36"/><text x="{x+654}" y="{y+299}">1 m</text></g>'])
    return "\n".join(lines+['</svg>','']).encode()

def footprint(v,m):
    d=SHOPS[v];dx=d["door_x"]; Z=d["depth"]/2
    half=.75
    # A clear 1.5m square just inside, spatial witness; not a gameplay assertion.
    turn=[dx-half,max(-Z+.74,.36)-half,dx+half,max(-Z+.74,.36)+half]
    collision=[]
    for name,b in sorted(m.boxes.items()):
        if name=="rear-rack":
            # Actual shelf extends ~.24m beyond case, unlike backing box.
            b=[[b[0][0]-.035,*b[0][1:]],[b[1][0]+.035,b[1][1],b[1][2]+.24]]
        if name in {"service-counter","island","bolt-bin"}:
            height={"service-counter":1.17 if v==GROCERY else 1.10,
                    "island":.93,"bolt-bin":.90}[name]
            b=[[b[0][0]-.045,b[0][1],b[0][2]-.045],[b[1][0]+.045,height,b[1][2]+.045]]
        collision.append({"name":name,"min_m":b[0],"max_m":b[1]})
    # Walkable ramp is expressed as 3D quad, not an all-blocking slab.
    return {"coordinate_system":"+Y up, +Z frontage, local origin at grade under footprint center",
            "footprint_xz_m":[d["width"],d["depth"]],"sign_tg":d["name"],
            "door":{"opening_center_m":[dx,FLOOR,Z],"clear_w_h_m":[d["door_w"],DOOR_H],
                    "hinge_when_closed_m":[dx-d["door_w"]/2+.021,FLOOR,Z-.095],
                    "recommended_swing":"outward (+Z) subject to native clearance at landing",
                    "open_pose_degrees_y":-90.0,"max_leaf_depth_from_hinge_m":.060,
                    "leaf_local_x_positive":True},
            "ramp":{"width_m":1.42,"rise_m":FLOOR,"run_m":1.60,"grade":.075,
                    "walkable_quad_m":[[dx-.71,FLOOR,Z+1.81],[dx+.71,FLOOR,Z+1.81],
                    [dx+.71,0,Z+3.41],[dx-.71,0,Z+3.41]]},
            "landing":{"width_m":1.66,"depth_m":1.62},
            "approach":{"straight_path_xz_m":[[dx,Z+3.5],[dx,.36]],
                        "target_width_m":.90,"interior_turn_xz_m":turn},
            "installation":{"max_pad_grade_recommendation":.025,
                    "reserve_approach_from_front_wall_m":3.55,"reserve_side_m":.50,
                    "use_collision_for_near_and_far":"same split proxy set",
                    "place_visual_shell_and_leaf_separately":True,"dynamic_door":False},
            "collision_boxes":collision}

def assets():
    out={}; stats={}; maps={}; near={}; far={}
    for v in SHOPS:
        near[v],far[v]=make(v,True),make(v,False)
        for tag,m in (("near",near[v]),("far",far[v]),("door-leaf",door(v))):
            name=f"{v}-{tag}.glb"
            out[name],stats[name]=glb(m,name)
        maps[v]=footprint(v,near[v])
    out["shop-proxies.json"]=stable_json(maps)
    out["shop-plate.svg"]=plate(near,far)
    out["shop-inventory.json"]=stable_json({"outputs":stats,"materials_srgb_authoring":PALETTE,
                  "geometry":"one opaque matte glTF primitive per file; baked vertex colors, no textures",
                  "position_unit":"m","externals":[]})
    return out

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--stream",help="print one generated file base64 instead of writing")
    p.add_argument("--output-dir",type=Path)
    args=p.parse_args()
    out=assets()
    if args.stream:
        print(base64.b64encode(out[args.stream]).decode())
    elif args.output_dir:
        args.output_dir.mkdir(parents=True,exist_ok=True)
        for path,data in out.items():
            (args.output_dir/path).write_bytes(data)
    else:
        print(out["shop-inventory.json"].decode(),end="")

if __name__=="__main__":main()
