"""Verify standalone package and run negative controls and exact replay."""
import argparse, hashlib, json, math, re, struct, tempfile, zlib
from pathlib import Path
from generate import BASE, TRI, assets, sub, cross, dot

def check(ok,msg):
    if not ok: raise ValueError(msg)

def raster(b):
    check(b.startswith(b'\x89PNG\r\n\x1a\n'),'PNG header')
    o=8; chunks={}
    while o<len(b):
        n,t=struct.unpack_from('>I4s',b,o); d=b[o+8:o+8+n]
        check(zlib.crc32(t+d)==struct.unpack_from('>I',b,o+n+8)[0],'PNG CRC')
        chunks[t]=chunks.get(t,b'')+d; o+=12+n
    check(o==len(b) and list(chunks)==[b'IHDR',b'IDAT',b'IEND'],'PNG chunks')
    w,h,d,c,co,fi,inter=struct.unpack('>IIBBBBB',chunks[b'IHDR'])
    check(2<=w<=256 and 2<=h<=256 and d==8 and c in (2,6) and (co,fi,inter)==(0,0,0),'PNG layout')
    c=3 if c==2 else 4; p=w*c+1; raw=zlib.decompress(chunks[b'IDAT'])
    check(len(raw)==p*h and all(raw[k]==0 for k in range(0,len(raw),p)),'PNG scanlines')
    return c,[raw[k+1:k+p] for k in range(0,len(raw),p)]

def inspect_glb(i,b):
    check(struct.unpack_from('<4sII',b)==(b'glTF',2,len(b)),'GLB header')
    n,t=struct.unpack_from('<I4s',b,12); check(t==b'JSON' and n%4==0,'GLB JSON chunk')
    j=json.loads(b[20:20+n]); lng,typ=struct.unpack_from('<I4s',b,20+n); raw=b[28+n:]
    check(typ==b'BIN\0' and lng==len(raw) and lng%4==0,'GLB binary chunk')
    def forbidden(v):
        if isinstance(v,dict):return any(k.lower() in ('uri','extensions','script','collision') or forbidden(x) for k,x in v.items())
        return isinstance(v,list) and any(forbidden(x) for x in v)
    check(not forbidden(j),'GLB external or executable extras')
    check(len(j['images'])==len(j['textures'])==len(j['materials'])==1,'single atlas/material')
    def view(k):
        v=j['bufferViews'][k];o=v['byteOffset'];n=v['byteLength']
        check(v['buffer']==0 and o%4==0 and 0<=o<lng and 0<n<=lng-o,'buffer bounds')
        return raw[o:o+n]
    c,rows=raster(view(j['images'][0]['bufferView'])); mat=j['materials'][0]; cut=i in (3,6)
    check(mat['alphaMode']==('MASK' if cut else 'OPAQUE') and bool(mat.get('doubleSided'))==cut,'material flags')
    check(len(set(rows))>16 and c==(4 if cut else 3),'atlas variation/format')
    if cut:
        alpha=b''.join(r[3::4] for r in rows)
        check(min(alpha)==0 and max(alpha)==255 and .12<sum(x>=123 for x in alpha)/len(alpha)<.85,'atlas silhouette coverage')
    def read(k,n):
        a=j['accessors'][k]; blob=view(a['bufferView'])
        check(a['componentType']==5126 and a['type']=='VEC'+str(n) and len(blob)==4*n*a['count'],'accessor layout')
        r=list(struct.iter_unpack('<'+'f'*n,blob));check(all(math.isfinite(x) for row in r for x in row),'finite attributes');return r
    count=2 if i==1 else 6
    check(len(j['meshes'])==len(j['nodes'])==count and j['scenes'][0]['nodes']==list(range(count)),'all LOD meshes exposed')
    sizes=[]; boxes=[]
    for m in j['meshes']:
        p,=m['primitives']; a=p['attributes'];v=read(a['POSITION'],3);n=read(a['NORMAL'],3);u=read(a['TEXCOORD_0'],2)
        check(p['mode']==4 and p['material']==0 and len(v)==len(n)==len(u) and len(v)%3==0,'primitive topology/material')
        s=len(v)//3;check(0<s<=TRI[i][m['name'].endswith('_far')],'triangle limit')
        check(all(-1e-6<=x<=1.000001 for row in u for x in row),'UV bounds')
        check(all(.999<dot(row,row)<1.001 for row in n),'unit normals')
        check(all(dot(cross(sub(v[q+1],v[q]),sub(v[q+2],v[q])),n[q])>1e-7 for q in range(0,len(v),3)),'face winding or degenerate area')
        e=[max(row[k] for row in v)-min(row[k] for row in v) for k in range(3)]
        check(all(.06<a<3 for a in e) and abs(min(row[1] for row in v))<1e-6,'ground/orientation/meters')
        sizes.append(s);boxes.append(e)
    for k in range(0,count,2):
        check(sizes[k]>sizes[k+1] and all(.40<b/a<1.50 for a,b in zip(boxes[k],boxes[k+1])),'far vs near silhouette extents')
    return sizes

def verify(p):
    m=json.loads((p/'MANIFEST.json').read_bytes()); i=m['scope']; fs=m['files']
    check(i in range(1,7) and m['baseline']==BASE,'scope and baseline')
    check(set(fs)=={x.name for x in p.iterdir()}-{'MANIFEST.json'} and all(re.fullmatch(r'[a-z0-9][a-z0-9_.]*',f) for f in fs),'file set')
    sized=sum((p/f).stat().st_size for f in fs); check(sized<=(256 if i==1 else 512)*1024,'byte budget')
    for f,meta in fs.items():
        b=(p/f).read_bytes();check(meta=={'size':len(b),'sha256':hashlib.sha256(b).hexdigest()},'manifest integrity')
    if i in TRI:
        check(set(fs)=={'visual_samples.glb'},'mesh file set'); return sized,inspect_glb(i,(p/'visual_samples.glb').read_bytes())
    images=0
    for name in fs:
        if not name.endswith('.png'):continue
        images+=1; c,rows=raster((p/name).read_bytes())
        check(all(row[:c]==row[-c:] for row in rows),'horizontal texture seam')
        if i==4:
            check(c==3 and rows[0]==rows[-1],'vertical tile or channels'); vals=list(zip(*[iter(b''.join(rows))]*3))
            if name.startswith('ripple'):
                check(all(.98<sum((q/255*2-1)**2 for q in v)<1.02 and v[2]>145 for v in vals),'normal length or direction')
            else:
                check(all(r==g==b for r,g,b in vals) and min(x[0] for x in vals)==0 and max(x[0] for x in vals)>180,'foam scalar channels')
        elif name.startswith('cloud'):
            check(c==4 and min(q for row in rows for q in row[3::4])==0 and max(q for row in rows for q in row[3::4])>48,'cloud alpha range')
        else:
            check(c==3 and rows[0][:3]!=rows[-1][:3] and len(set(rows))>50,'sky gradient')
    check(images==(4 if i==4 else 6),'texture count')
    s=(p/'preview.gdshader').read_text()
    check('unshaded' in s and ('source_color' in s)==(i==5) and not any(x in s for x in ['SCREEN_TEXTURE','DEPTH_TEXTURE','discard']),'preview color-space and cost flags')
    return sized,[]

def test(p):
    m=json.loads((p/'MANIFEST.json').read_bytes()); i=m['scope']
    exp=assets(i);check(all((p/f).read_bytes()==b for f,b in exp.items()),'byte-for-byte replay')
    def reject(fn):
        try:fn()
        except (ValueError,struct.error,zlib.error,KeyError):return
        raise ValueError('negative case accepted')
    with tempfile.TemporaryDirectory() as t:
        q=Path(t)
        for f in p.iterdir(): (q/f.name).write_bytes(f.read_bytes())
        f=next(f for f in q.iterdir() if f.suffix in ('.png','.glb'));b=f.read_bytes()
        f.write_bytes(b[:-1]+bytes([b[-1]^1]));reject(lambda:verify(q))
        if f.suffix=='.glb':reject(lambda:inspect_glb(i,b[:-4]))
        else:reject(lambda:raster(b[:-4]))
        f.write_bytes(b);(q/'middleman.txt').write_text('outside manifest');reject(lambda:verify(q))
    print('PASS deterministic replay and 3 negative cases')
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('directory',type=Path); a=p.parse_args()
    size,counts=verify(a.directory);test(a.directory)
    print(f'PASS {a.directory.name}: {size} bytes; triangle counts {counts}')
