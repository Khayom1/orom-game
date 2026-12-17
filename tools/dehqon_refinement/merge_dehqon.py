#!/usr/bin/env python3
"""Repack revised artwork while keeping exact shipped animation-critical arrays."""
from copy import deepcopy
from hashlib import sha256
import argparse, json, struct, math, io, random
from PIL import Image
import numpy as np
from pathlib import Path

KEEP={'WheelFL','WheelFR','WheelRL','WheelRR','WiperL','WiperR','Steering'}
BASE='22b1ca22498f8b70ef4d785b5a011b7399f3d28399d65165ecf4ed64988cb88f'
def sha(d):return sha256(d).hexdigest()
def read(path):
    d=path.read_bytes()
    magic, ver,size,n,typ=struct.unpack_from('<4s4I',d)
    assert (magic,ver,size,typ)==(b'glTF',2,len(d),0x4e4f534a)
    j=json.loads(d[20:20+n]); m,k=struct.unpack_from('<2I',d,20+n)
    assert (k,m)==(0x004e4942,len(d)-28-n)
    return j,d[28+n:]
def write(dst,j,b):
    dump=json.dumps(j,separators=(',',':')).encode()
    dump+=b' '*((-len(dump))%4)
    b+=b'\0'*((-len(b))%4)
    dst.write_bytes(struct.pack('<4s4I',b'glTF',2,28+len(dump)+len(b),len(dump),0x4e4f534a)+dump+struct.pack('<2I',len(b),0x004e4942)+b)

def merge(original, revised, dst, receipt):
    assert sha(original.read_bytes())==BASE
    src=[read(original),read(revised)]
    j=deepcopy(src[0][0])
    names=[n['name'] for n in j['nodes']]
    ids=[{n['name']:n for n in h['nodes']} for h,_ in src]
    assert set(ids[0])==set(ids[1]) and set(KEEP).issubset(ids[0])
    assert all({k:v for k,v in ids[0][n].items() if k!='mesh'}==
               {k:v for k,v in ids[1][n].items() if k!='mesh'} for n in ids[0]),'pivot or local node transform changed'
    for k in ['meshes','accessors','bufferViews','materials']:j[k]=[]
    b=bytearray(); caches=[{},{}]; vcache=[{},{}]; mats={}; by_bytes={}
    def buffer(side,old, stride):
        if old in vcache[side]:return vcache[side][old]
        doc,raw=src[side];v=deepcopy(doc['bufferViews'][old])
        at=v.pop('byteOffset',0); n=v['byteLength']
        if stride is not None:v.setdefault('byteStride',stride)
        key=(v.get('target'),v.get('byteStride'),raw[at:at+n])
        if key in by_bytes:result=by_bytes[key]
        else:
            b.extend(b'\0'*((-len(b))%4))
            v['byteOffset']=len(b);b.extend(key[-1]);result=len(j['bufferViews']);j['bufferViews'].append(v)
            by_bytes[key]=result
        vcache[side][old]=result
        return result
    def accessor(side,old):
        if old in caches[side]:return caches[side][old]
        doc=src[side][0]
        v=deepcopy(doc['accessors'][old])
        is_attribute=doc['bufferViews'][v['bufferView']].get('target')==34962
        width={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[v['type']]
        component={5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}[v['componentType']]
        v['bufferView']=buffer(side,v['bufferView'],width*component if is_attribute else None)
        assert 'sparse' not in v
        idx=len(j['accessors']);j['accessors'].append(v);caches[side][old]=idx
        return idx
    def material(side,old):
        val=src[side][0]['materials'][old]
        name=val['name'];v=deepcopy(val)
        if name not in mats:
            mats[name]=len(j['materials']);j['materials'].append(v)
        return mats[name]
    # Choose material defaults once from the new paint-compatible definitions.
    for i,_ in enumerate(src[1][0]['materials']):material(1,i)
    def paint_colors(d, raw, id0, pos):
        ac=d['accessors'][id0]; v=d['bufferViews'][ac['bufferView']]
        assert ac['componentType']==5126 and ac['type']=='VEC3'
        at=v.get('byteOffset',0)+ac.get('byteOffset',0)
        colors=bytearray()
        for k in range(ac['count']):
            x,y,z=struct.unpack_from('<3f',raw,at+k*v.get('byteStride',12))
            x+=pos[0]; y+=pos[1]; z+=pos[2]
            # After the panel hinges rotate, the light weather tint stays in its shell.
            chain=.5+.5*math.sin(31.7*x+11.9*z+3.6*math.sin(21*x+44*z))
            edge=min(1.,max(0.,(.46-y)*2.08))
            wash=.5+.5*math.sin(5.1*z+1.9*math.sin(x*7.3)+.48*math.cos(y*18.6))
            # Directional abrasion/water streaks attenuate in the upper paint,
            # keeps owner paint colour; this is not an added independent logo.
            lips=max(0.,1.-abs(y-.213)*8.8)*(.5+.5*math.sin(z*10.21))
            n=.997-edge*(.039+.079*chain+.045*wash)-lips*.021
            c=[n+edge*.016,n-edge*.003,n-edge*.026]
            colors.extend(bytes(round(255*max(0.,min(1.,i))) for i in c)+b'\xff')
        b.extend(b'\0'*((-len(b))%4)); offset=len(b)
        b.extend(colors); buf=len(j['bufferViews'])
        j['bufferViews'].append({'buffer':0,'byteLength':len(colors),'byteOffset':offset,'target':34962})
        idx=len(j['accessors']);j['accessors'].append({'bufferView':buf,'count':ac['count'],'type':'VEC4','componentType':5121,'normalized':True})
        return idx
    def packed_view(data, attr=False):
        b.extend(b'\0'*((-len(b))%4)); offset=len(b); b.extend(data)
        idx=len(j['bufferViews']);v={'buffer':0,'byteLength':len(data),'byteOffset':offset}
        if attr:v['target']=34962
        j['bufferViews'].append(v)
        return idx
    j['textures']=[];j['images']=[]
    j['samplers']=[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}]
    r=np.random.default_rng(1233)
    def surface_tx(label):
        size=112
        Y,X=np.mgrid[:size,:size].astype('f')
        jitter=r.normal(0.,1.,(size,size))
        if label=='fabric':
            step=8.
            wave0=.5+.5*np.sin(X*np.pi*2/step+.32*np.sin(Y*.321))
            wave1=.5+.5*np.sin(Y*np.pi*2/step+.31*np.sin(X*.228))
            inter=(np.floor(X/step).astype('int')+np.floor(Y/step).astype('int'))%2
            weave=np.where(inter==0,wave0,wave1)*2-1
            h=(weave*(13.0+np.sin(X*.095+Y*.042)*1.6)+2.5*jitter+
               2.1*np.sin((X+Y)*.195)+2.0*np.sin(Y*.48))
            tint=(238,231,219)
        else:
            h=4.3*np.sin(1.38*X+1.52*Y+.62*jitter)+4.4*np.cos(2.01*Y-1.32*X+1.09*jitter)+jitter*2.1
            tint=(238,233,227)
        rgb=np.uint8(np.clip(np.asarray(tint)[None,None,:]+h[:,:,None],0,255))
        kwargs=dict(format='JPEG',quality=71,subsampling=0,optimize=True)
        def add(im,desc):
            m=io.BytesIO();Image.fromarray(im).save(m,**kwargs)
            j['images'].append({'name':desc,'mimeType':'image/jpeg','bufferView':packed_view(m.getvalue())})
            id=len(j['textures']);j['textures'].append({'source':len(j['images'])-1,'sampler':0})
            return id
        return add(rgb,label+' original fibres')
    ids_by_label={}
    for label in ['fabric','charcoal']:
        ids_by_label[label]=surface_tx(label)
    special={}
    def interior_material(side, old,name):
        lbl='charcoal' if name=='Work graphite' else 'fabric'
        if name not in special:
            v=deepcopy(src[side][0]['materials'][old]);v['name']=name+' cabin tactile'
            tex=ids_by_label[lbl]
            fac=v['pbrMetallicRoughness']['baseColorFactor']
            # Restore fabric contrast after replacing the model-only default white.
            v['pbrMetallicRoughness']['baseColorFactor']=[min(1,f*1.12) for f in fac[:3]]+[fac[3]]
            v['pbrMetallicRoughness']['baseColorTexture']={'index':tex}
            special[name]=len(j['materials']);j['materials'].append(v)
        return special[name]
    def interior_uv(d,raw,id0,pos):
        ac=d['accessors'][id0]; old=d['bufferViews'][ac['bufferView']]
        at=old.get('byteOffset',0)+ac.get('byteOffset',0)
        uvs=bytearray()
        for i in range(ac['count']):
            x,y,z=struct.unpack_from('<3f',raw,at+i*old.get('byteStride',12))
            x+=pos[0];y+=pos[1];z+=pos[2]
            # Single oblique projection avoids discontinuous modulo seams.
            u=(1.+x+.34*y)*.369; v=(1.95+z+.82*y)*.237
            uvs+=struct.pack('<2H',round(min(1.,max(0.,u))*65535),round(min(1.,max(0.,v))*65535))
        view=packed_view(uvs,True)
        idx=len(j['accessors'])
        j['accessors'].append({'bufferView':view,'count':ac['count'],'type':'VEC2','componentType':5123,'normalized':True})
        return idx

    stats=[]; tr=su=0
    for n in j['nodes']:
        title=n['name']; side=0 if title in KEEP else 1
        d,x=src[side]
        model=deepcopy(d['meshes'][ids[side][title]['mesh']])
        h=sha256();triangles=0
        for p in model['primitives']:
            assert p.get('mode',4)==4
            historical={'indices':p['indices'],**p['attributes']}
            for k,id0 in sorted(historical.items()):
                a=d['accessors'][id0]
                v=d['bufferViews'][a['bufferView']]
                begin=v.get('byteOffset',0)
                h.update(k.encode()+b'\0'+x[begin:begin+v['byteLength']])
            triangles+=d['accessors'][p['indices']]['count']//3
            p['indices']=accessor(side,p['indices'])
            attr=p['attributes']
            p['attributes']={k:accessor(side,v) for k,v in attr.items()}
            if side and d['materials'][p['material']]['name']=='Utility enamel':
                p['attributes']['COLOR_0']=paint_colors(d,x,attr['POSITION'],n.get('translation',[0.,0.,0.]))
            name=d['materials'][p['material']]['name']
            use_v5=title=='Cabin' and name in ('Work graphite','Canvas seat','Woven fabric')
            if use_v5:
                p['attributes']['TEXCOORD_0']=interior_uv(d,x,attr['POSITION'],n.get('translation',[0.,0.,0.]))
            p['material']=interior_material(side,p['material'],name) if use_v5 else material(side,p['material'])
        n['mesh']=len(j['meshes']);j['meshes'].append(model)
        tr+=triangles;su+=len(model['primitives'])
        stats.append({'group':title,'protected_exact':not side,'arrays_sha256':h.hexdigest(),'triangles':triangles,'surfaces':len(model['primitives'])})
    assert not {'skins','animations','images','textures','extensionsUsed'}.intersection(src[0][0].keys()|src[1][0].keys())
    used=sorted({p['material'] for m in j['meshes'] for p in m['primitives']})
    remap={old:k for k,old in enumerate(used)}
    j['materials']=[j['materials'][i] for i in used]
    for model in j['meshes']:
        for primitive in model['primitives']:primitive['material']=remap[primitive['material']]
    b.extend(b'\0'*((-len(b))%4));j['buffers']=[{'byteLength':len(b)}]
    write(dst,j,b)
    stats={'baseline_sha256':BASE,'candidate_sha256':sha(dst.read_bytes()),'bytes':dst.stat().st_size,'triangles':tr,'material_surfaces':su,'groups':stats}
    receipt.write_text(json.dumps(stats,indent=2)+'\n')
    for k in ('bytes','triangles','material_surfaces','candidate_sha256'):print(k,stats[k])

if __name__=='__main__':
    p=argparse.ArgumentParser()
    for positional in ('original','revised','destination','receipt'):p.add_argument(positional,type=Path)
    a=p.parse_args()
    merge(a.original,a.revised,a.destination,a.receipt)
