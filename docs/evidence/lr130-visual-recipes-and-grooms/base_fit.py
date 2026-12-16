"""Read the exact detached Fleet GLB; no renderer, mutation, import, or animation."""
from collections import Counter
from hashlib import sha256
import json
import math
from pathlib import Path
import struct

BASE_REL='orom-lr130-shared-character-rig/asset/original_adult_neutral_a.glb'
BASE_SHA='9fa71560e5b3c37593b2dcf2b9e6443b97cf40f174ce32b683177d4e2e146230'
ORIGIN=(0.,1.668,-.010)
RINGS=(1.550,1.570,1.596,1.622,1.646,1.670,1.697,1.720,1.743,1.763,1.775,1.781)
PROTECTED=frozenset((
    'Skin_Shaded','Skin_Lip','Nostril','Eye_Ivory','Eye_Iris','Eye_Pupil','Eye_Glint','Face_Brow',
))


def need(b,s):
    if not b:
        raise ValueError(s)


def add(a,b):
    return tuple(x+y for x,y in zip(a,b))


def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))


def mul(a,x):
    return tuple(z*x for z in a)


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])


def norm(a):
    return math.sqrt(dot(a,a))


def near(a,b,eps=1e-6):
    return all(abs(x-y)<=eps for x,y in zip(a,b))


def checked_base(shared):
    p=shared/BASE_REL
    need(p.is_file() and p.resolve()==p and 1<=p.stat().st_size<=450000,'exact detached Fleet GLB path')
    return p.read_bytes()


def glb(raw):
    need(type(raw) is bytes and len(raw)>=36,'bounded GLB bytes')
    magic,version,total=struct.unpack_from('<4sII',raw,0)
    n,tag=struct.unpack_from('<I4s',raw,12)
    need(magic==b'glTF' and version==2 and total==len(raw) and tag==b'JSON' and n%4==0 and
         20+n+8<=len(raw),'exact GLB binary header')
    meta=json.loads(raw[20:20+n].decode('ascii'))
    c,tag=struct.unpack_from('<I4s',raw,20+n)
    payload=raw[28+n:]
    need(tag==b'BIN\0' and c==len(payload)==meta['buffers'][0]['byteLength'],'closed GLB body and no other chunk')
    return meta,payload


def accessor(g,raw,i,component,kind):
    schema={(5126,'VEC3'):'fff',(5123,'SCALAR'):'H'}
    a=g['accessors'][i]
    v=g['bufferViews'][a['bufferView']]
    need(a['componentType']==component and a['type']==kind and
         not any(k in a for k in ('sparse','byteOffset','normalized')) and
         set(v).issubset({'buffer','byteLength','byteOffset','target'}) and v['buffer']==0,'packed accessor only')
    s=struct.Struct('<'+schema[component,kind])
    start,count=v['byteOffset'],a['count']
    end=start+s.size*count
    need(0<=start<end<=len(raw) and end-start==v['byteLength'],'bounded packed accessor')
    out=list(s.iter_unpack(raw[start:end]))
    if kind=='VEC3':
        need(all(all(math.isfinite(k) for k in r) for r in out),'finite geometry')
    return out


def read_prim(g,b,p):
    pos=accessor(g,b,p['attributes']['POSITION'],5126,'VEC3')
    ix=[x[0] for x in accessor(g,b,p['indices'],5123,'SCALAR')]
    need(len(ix)%3==0 and max(ix)<len(pos) and p['mode']==4,'triangle positions and indices')
    faces=list(zip(ix[::3],ix[1::3],ix[2::3]))
    return pos,faces


def aabb(tri):
    xs=list(zip(*tri))
    return tuple(map(min,xs)),tuple(map(max,xs))


def exact_base(raw):
    need(type(raw) is bytes and sha256(raw).hexdigest()==BASE_SHA,'only reviewed detached adult base bytes')
    g,b=glb(raw)
    nodes={n['name']:i for i,n in enumerate(g['nodes'])}
    rigs=g['nodes']
    need(g['scene']==0 and len(g['meshes'])==len(g['skins'])==1 and 'Head' in nodes and 'Anchor_Hair' in nodes and
         rigs[nodes['VillagerMesh']].get('skin')==0,'exact neutral skin and slot')
    parent={i:j for j,n in enumerate(rigs) for i in n.get('children',())}
    current=nodes['Anchor_Hair']
    head=nodes['Head']
    need(parent[current]==head and all(k not in rigs[current] for k in ('rotation','scale','matrix')),'exact local anchor parent and axes')
    r=(0.,0.,0.)
    while True:
        n=rigs[current]
        need(all(k not in n for k in ('rotation','scale','matrix')),'neutral Rig chain only')
        r=add(r,n.get('translation',(0.,0.,0.)))
        if current not in parent:break
        current=parent[current]
    need(near(r,(0.,1.752,-.010)),'absolute slot does not match coordinate pin')
    by_mat={g['materials'][p['material']]['name']:p for p in g['meshes'][0]['primitives']}
    need(len(by_mat)==23 and set(by_mat)>=PROTECTED|{'Skin_Warm','Hair_Base'},'unique actual base materials')
    skin,faces=read_prim(g,b,by_mat['Skin_Warm'])
    need(len(skin)==1520 and len(faces)==2680,'closed exact head primitive inventory')
    starts=[j for j in range(len(skin)-384) if near(skin[j],(.044,RINGS[0],.018)) and
            all(abs(skin[j+32*i][1]-k)<1e-6 for i,k in enumerate(RINGS))]
    need(starts==[480],'independently locate exact visible head surface by ring')
    begin,end=starts[0],starts[0]+450
    scalp=[tuple(skin[j] for j in t) for t in faces if all(begin<=j<end for j in t)]
    need(len(scalp)==768 and sum(all(begin<=j<begin+384 for j in t) for t in faces)==704,'exact 12 rings and both cap fans')
    protected=[tuple(skin[j] for j in t) for t in faces if min(t)>=end]
    counts={'Skin_Warm_ears_and_nose':len(protected)}
    for mat in sorted(PROTECTED):
        vs,ff=read_prim(g,b,by_mat[mat])
        rows=[tuple(vs[j] for j in t) for t in ff if min(vs[j][1] for j in t)>1.58]
        protected.extend(rows)
        counts[mat]=len(rows)
    old_hair,of=read_prim(g,b,by_mat['Hair_Base'])
    need(len(old_hair)==385 and len(of)==736 and all(v>0 for v in counts.values()),
         'separate exact base hair and facial meshes')
    return {'rig_world_anchor':r,'scalp':scalp,'protected':protected,'types':counts,
            'base_body_hair_triangles_to_exclude':len(of)}


def rays(head):
    """Precompute exact radial intersections from a fixed point within the detached scalp."""
    # Moller-Trumbore algebra, with source triangles and a fixed ray origin.
    out=[]
    for a,b,c in head['scalp']:
        e0,e1=sub(b,a),sub(c,a)
        n=cross(e0,e1)
        tv=sub(ORIGIN,a)
        q=cross(tv,e0)
        # The fixed origin is inside this locally closed head surface.
        out.append((e0,e1,tv,q,dot(e1,q),n))
    return tuple(out)


def cast(tris,d):
    best=2.
    chosen=None
    for e0,e1,tv,q,t,n in tris:
        # det = -dot(normal, direction).  Only outward exits matter; the normal
        # orientation of the base mesh is verified by the selected skin topology.
        det=-dot(n,d)
        if abs(det)<1e-9:continue
        dist=t/det
        if not (0.<dist<best):continue
        p=cross(d,e1)
        u=dot(tv,p)/det
        if not -1e-6<=u<=1.000001:continue
        v=dot(d,q)/det
        if v< -1e-6 or u+v>1.000001:continue
        best=dist
        chosen=n
    need(chosen is not None,'no intersection with exact detached scalp')
    return best


def safe_envelope(head,verts,outer_faces):
    """Conservative disjoint AABBs for *all* exterior and protected triangles."""
    counts=Counter()
    p=[aabb(v) for v in head['protected']]
    for ix in outer_faces:
        a,b=aabb(tuple(verts[i] for i in ix))
        for lo,hi in p:
            if not any(b[i]<lo[i]-.00005 or a[i]>hi[i]+.00005 for i in range(3)):
                counts['possible_overlap']+=1
    return {'protected_feature_triangles':len(p),'sampled_module_outer_triangles':len(outer_faces),
            'checked_AABB_pairs':len(p)*len(outer_faces),'possible_protected_AABB_overlap_pairs':counts['possible_overlap']}
