"""Structural, budget and straight approach checks for the frozen pair.
Not a glTF conformance tool, navmesh builder, physics or gameplay test.
"""
from pathlib import Path
from hashlib import sha256
import math, struct, json, sys

if not __debug__: raise RuntimeError('Run with assertions enabled')
root=Path(sys.argv[1])
meta=json.loads((root/'clinic.json').read_text())
def clipped(lo,hi):
    # Conservative box for 1.5 m wide x 2 m tall straight swept path.
    return (lo[0]<.75 and hi[0]>-.75 and lo[1]<2.221 and hi[1]>.2211
            and lo[2]<8.7 and hi[2]>-1.22)
for proxy in meta['proxies']:
    assert all(a<b for a,b in zip(proxy['min'],proxy['max']))
    assert not clipped(proxy['min'],proxy['max']), proxy
assert len(meta['proxies'])==19
assert meta['near']['bounds_m']==meta['far']['bounds_m']
assert meta['entrance']['x']==[-.88,.88] and meta['entrance']['y']==[.22,2.49]
assert meta['walkable']['ramp_cross_section_zy']==[[5.4,0],[5.4,.22],[8.7,0]]
assert meta['signs']==['МАРКАЗИ САЛОМАТӢ','ҚАБУЛ']
pair=[]
for tier,budget,maximum in [('near',8000,400000),('far',1800,96000)]:
    raw=(root/f'suman_{tier}.glb').read_bytes()
    assert len(raw)<=maximum and len(raw)==meta[tier]['bytes']
    assert sha256(raw).hexdigest()==meta[tier]['sha256']
    magic,ver,size,n,t=struct.unpack_from('<4sIII4s',raw)
    assert (magic,ver,size,t)==(b'glTF',2,len(raw),b'JSON') and n%4==0
    g=json.loads(raw[20:20+n])
    binlen,typ=struct.unpack_from('<I4s',raw,20+n)
    data=raw[28+n:]
    assert typ==b'BIN\0' and binlen==len(data)==g['buffers'][0]['byteLength']
    assert len(g['nodes'])==1 and len(g['materials'])==2
    assert g['nodes'][0]==dict(name='Suman_'+tier,mesh=0)
    def view(i):
        v=g['bufferViews'][i]; o=v['byteOffset']; l=v['byteLength']
        assert o%4==0 and 0<=o<o+l<=len(data)
        return data[o:o+l]
    def acc(i,fmt):
        a=g['accessors'][i]
        arr=list(struct.iter_unpack('<'+fmt,view(a['bufferView'])))
        assert len(arr)==a['count']
        return arr
    png=view(g['images'][0]['bufferView'])
    assert png[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack_from('>II',png,16)==(512,128)
    pair.append(sha256(png).hexdigest())
    primitives=g['meshes'][0]['primitives']
    assert len(primitives)==2
    total=vertices=0
    ramp=0; stop=0; door=set()
    for k,prim in enumerate(primitives):
        attr=prim['attributes']; p=acc(attr['POSITION'],'3f'); normals=acc(attr['NORMAL'],'3f')
        ix=[a for (a,) in acc(prim['indices'],'H')]
        assert len(ix)%3==0 and min(ix)>=0 and max(ix)<len(p)==len(normals)
        assert all(all(math.isfinite(x) for x in v) for v in p)
        assert all(abs(math.hypot(*n)-1)<1e-5 for n in normals)
        assert all(min(v)==a for v,a in zip(zip(*p),g['accessors'][attr['POSITION']]['min']))
        assert all(max(v)==a for v,a in zip(zip(*p),g['accessors'][attr['POSITION']]['max']))
        if k: assert len(acc(attr['TEXCOORD_0'],'2f'))==len(p)
        else: assert len(acc(attr['COLOR_0'],'4B'))==len(p)
        total+=len(ix)//3
        vertices+=len(p)
        for j in range(0,len(ix),3):
            a,b,c=(p[i] for i in ix[j:j+3])
            axes=list(zip(a,b,c))
            lo=[min(v) for v in axes]; hi=[max(v) for v in axes]
            assert not clipped(lo,hi)
            u,v,w=[y-x for x,y in zip(a,b)]
            x,y,z=[y-x for x,y in zip(a,c)]
            normal=(v*z-w*y,w*x-u*z,u*y-v*x)
            assert math.hypot(*normal)>1e-8
            assert sum(s*t for s,t in zip(normal,normals[ix[j]]))>0
            if lo[0]<-.75 and hi[0]>.75 and hi[2]>8.65 and lo[2]<5.41 and hi[1]>.21:
                assert normal[1]>0 and all(abs(py-(8.7-pz)/15)<1e-6 for _,py,pz in (a,b,c))
                ramp+=1
            if lo[0]<-.85 and hi[0]>.85 and abs(lo[1]-2.49)<1e-6 and hi[1]<2.491:
                stop+=1
            for X,Y,Z in (a,b,c):
                if abs(abs(X)-.88)<1e-6 and abs(Y-.22)<1e-6 and 2.98<Z<3.25:
                    door.add(round(X,2))
    assert total<=budget and total==meta[tier]['triangles'] and vertices==meta[tier]['vertices']
    assert ramp==2 and stop==2 and door=={-.88,.88}
    print(tier, total,'triangles, AABB walk strip, door and slope: PASS')
assert pair[0]==pair[1]
assert meta['far']['triangles'] <= .25*meta['near']['triangles']
print('Shared embedded 512x128 atlas; 19 solid proxies; geometry budgets: PASS')
