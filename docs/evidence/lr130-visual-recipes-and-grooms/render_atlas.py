#!/usr/bin/env python3
"""CPU neutral-rest comparison board from exact GLB bytes; not an engine screenshot."""
from array import array
from hashlib import sha256
import importlib.util
import json
import math
from pathlib import Path
import struct
import sys
import zlib

HERE=Path(__file__).resolve().parent
W,H=1112,620
BOARD=(224,231,226)
PANEL=(243,242,234)
INK=(40,61,56)
FONT={
 'A':('01110','10001','10001','11111','10001','10001','10001'),
 'B':('11110','10001','10001','11110','10001','10001','11110'),
 'C':('01111','10000','10000','10000','10000','10000','01111'),
 'D':('11110','10001','10001','10001','10001','10001','11110'),
 'E':('11111','10000','10000','11110','10000','10000','11111'),
 'F':('11111','10000','10000','11110','10000','10000','10000'),
 'G':('01111','10000','10000','10111','10001','10001','01111'),
 'H':('10001','10001','10001','11111','10001','10001','10001'),
 'I':('111','010','010','010','010','010','111'),
 'J':('00111','00010','00010','00010','00010','10010','01100'),
 'K':('10001','10010','10100','11000','10100','10010','10001'),
 'L':('10000','10000','10000','10000','10000','10000','11111'),
 'M':('10001','11011','10101','10101','10001','10001','10001'),
 'N':('10001','11001','11001','10101','10011','10011','10001'),
 'O':('01110','10001','10001','10001','10001','10001','01110'),
 'P':('11110','10001','10001','11110','10000','10000','10000'),
 'Q':('01110','10001','10001','10001','10101','10010','01101'),
 'R':('11110','10001','10001','11110','10100','10010','10001'),
 'S':('01111','10000','10000','01110','00001','00001','11110'),
 'T':('11111','00100','00100','00100','00100','00100','00100'),
 'U':('10001','10001','10001','10001','10001','10001','01110'),
 'V':('10001','10001','10001','10001','10001','01010','00100'),
 'W':('10001','10001','10001','10001','10101','11011','10001'),
 'X':('10001','10001','01010','00100','01010','10001','10001'),
 'Y':('10001','10001','01010','00100','00100','00100','00100'),
 'Z':('11111','00001','00010','00100','01000','10000','11111'),
 '0':('01110','10011','10011','10101','11001','11001','01110'),
 '1':('010','110','010','010','010','010','111'),
 '3':('11110','00001','00001','01110','00001','00001','11110'),
 '-':('000','000','000','111','000','000','000'),
 '/':('00001','00010','00010','00100','01000','01000','10000'),
 '·':('000','000','000','010','000','000','000'),
 ' ':('000',)*7,
}


def load():
    path=HERE/'base_fit.py'
    spec=importlib.util.spec_from_file_location('lr130_preview_exact_mesh_io',path)
    m=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def check(x,why):
    if not x:raise RuntimeError(why)


def h(b):
    return sha256(b).hexdigest()


def chunk(k,b):
    return struct.pack('>I',len(b))+k+b+struct.pack('>I',zlib.crc32(k+b)&0xffffffff)


def rgb(c):
    return (min(255,max(0,int(x*255+.5))) for x in c)


def srgb(x):
    return 12.92*x if x<=.0031308 else 1.055*x**(1/2.4)-.055


class Canvas:
    def __init__(self):
        self.raw=bytearray(bytes(BOARD)*W*H)
        self.depth=array('f',[-100.])*(W*H)

    def box(self,x0,y0,x1,y1,color):
        fill=bytes(color)*(x1-x0)
        for y in range(y0,y1):
            k=3*(y*W+x0)
            self.raw[k:k+len(fill)]=fill

    def text(self,text,x,y,size,color=INK):
        for c in text:
            pat=FONT[c]
            for j,row in enumerate(pat):
                for i,b in enumerate(row):
                    if b=='1':self.box(x+size*i,y+size*j,x+size*(i+1),y+size*(j+1),color)
            x+=size*(len(pat[0])+1)

    def triangle(self,p,q,r,col,region):
        x,y,z=p
        a,b,c=q
        d,e,f=r
        det=(b-e)*(x-d)+(d-a)*(y-e)
        if abs(det)<1e-8:return
        x0,y0,x1,y1=region
        lo_x=max(x0,math.floor(min(x,a,d)))
        hi_x=min(x1-1,math.ceil(max(x,a,d)))
        lo_y=max(y0,math.floor(min(y,b,e)))
        hi_y=min(y1-1,math.ceil(max(y,b,e)))
        if lo_x>hi_x or lo_y>hi_y:return
        a0=(b-e)/det
        a1=(d-a)/det
        b0=(e-y)/det
        b1=(x-d)/det
        rgb=bytes(col)
        for j in range(lo_y,hi_y+1):
            s=(j+.5-e)
            offset=j*W
            wa=a0*(lo_x+.5-d)+a1*s
            wb=b0*(lo_x+.5-d)+b1*s
            for i in range(lo_x,hi_x+1):
                wc=1.-wa-wb
                if min(wa,wb,wc)>=-.00001:
                    dk=wa*z+wb*c+wc*f
                    k=offset+i
                    if dk>self.depth[k]:
                        self.depth[k]=dk
                        self.raw[3*k:3*k+3]=rgb
                wa+=a0
                wb+=b0

    def png(self):
        raw=b''.join(b'\0'+self.raw[W*3*y:W*3*(y+1)] for y in range(H))
        return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',W,H,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(raw,9))+chunk(b'IEND',b'')


def artists(m,body_bytes):
    check(h(body_bytes)==m.BASE_SHA,'only exact v1 base')
    g,raw=m.glb(body_bytes)
    by=g['meshes'][0]['primitives']
    mats=g['materials']
    out=[]
    for p in by:
        mat=mats[p['material']]
        if mat['name']=='Hair_Base':
            continue # Deliberate replacement for a detached projection; never show a stacked groom.
        verts,faces=m.read_prim(g,raw,p)
        tint=mat['pbrMetallicRoughness']['baseColorFactor'][:3]
        out.append((verts,[i for i in faces if max(verts[j][1] for j in i)>1.43],tint,None))
    return out


def hair(m,b,expected,anc):
    check(h(b)==expected,'exact original own module preimage')
    g,p=m.glb(b)
    prim=g['meshes'][0]['primitives'][0]
    verts,tris=m.read_prim(g,p,prim)
    ca=g['accessors'][prim['attributes']['COLOR_0']]
    cb=g['bufferViews'][ca['bufferView']]
    t=p[cb['byteOffset']:cb['byteOffset']+cb['byteLength']]
    check(ca['normalized'] is True and ca['componentType']==5121 and len(t)==4*len(verts),'GLB grayscale surface data')
    # Same base tone on all four: material modulation comes from the actual module.
    return ([m.add(v,anc) for v in verts],tris,(.125,.078,.062),[x/255 for x in t[::4]])


def view(can,m,data,yaw,box):
    x0,y0,x1,y1=box
    sx=(x0+x1)*.5
    sy=y0+143
    c,s=math.cos(yaw),math.sin(yaw)
    look=(s,0,c)
    lamp=(-.40,.64,.65)
    for vv,tris,col,tint in data:
        pp=[(sx+(c*x-s*z)*816,sy-(y-1.647)*816,s*x+c*z) for x,y,z in vv]
        for a,b,k in tris:
            n=m.cross(m.sub(vv[b],vv[a]),m.sub(vv[k],vv[a]))
            length=m.norm(n)
            if length==0 or m.dot(n,look)<=0:continue
            shade=(.48+.52*max(0.,m.dot(n,lamp)/length))*(1. if tint is None else (tint[a]+tint[b]+tint[k])/3)
            c3=tuple(rgb(srgb(shade*v) for v in col))
            can.triangle(pp[a],pp[b],pp[k],c3,box)


def main():
    check(sys.flags.isolated and sys.dont_write_bytecode,'run -IB/-IOB')
    m=load()
    registry_raw=(HERE/'hair-registry.json').read_bytes()
    check(h(registry_raw)=='8c6d65f1e631ba3f65fc8610fd4695b2faaff91393d50cb0385b0e4326c218ea','frozen modular registry')
    registry=json.loads(registry_raw)
    b=m.checked_base(HERE.parent)
    base=artists(m,b)
    can=Canvas()
    can.text('OROM / LR-130 ORIGINAL HAIR MODULES',24,16,3)
    can.text('ADULT V1 NEUTRAL REST / SAME BASE TONE / BASE HAIR EXCLUDED',26,43,2)
    keys=(('crop_soft','SOFT CROP'),('side_part','SIDE PART'),
          ('short_curl','SHORT CURL'),('brushed_back','BRUSHED BACK'))
    for i,(key,label) in enumerate(keys):
        x0=24+i*270
        x1=x0+254
        rec=registry['module_assets'][key]
        asset=hair(m,(HERE/'hair'/rec['asset']).read_bytes(),rec['sha256'],registry['adult_anchor_m'])
        for j,yaw in enumerate((-.35,1.326)):
            y0=77+j*251
            y1=y0+241
            can.box(x0,y0,x1,y1,PANEL)
            view(can,m,[*base,asset],yaw,(x0,y0+8,x1,y1-27))
            can.text(label,x0+14,y0+13,2)
            can.text('THREE QUARTER' if j==0 else 'SIDE',x0+14,y1-18,1)
    can.text('PORTABLE PROJECTION ONLY / NOT GODOT OR A PLAYABLE CHARACTER',26,595,2)
    sys.stdout.buffer.write(can.png())


if __name__=='__main__':
    main()
