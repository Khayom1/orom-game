"""Independent LR093 stock-only comparator. No optimizer or author verifier imports."""
import sys, json, struct, hashlib, math
from pathlib import Path
stock = {'du_hujra_far.glb': 'd7627b0153675d9b7e89ca2536be7cfd1c3c03305736409cb9f6b3ca12e384cf', 'du_hujra_near.glb': '16212994471d076b7000aab326a1b2e2e6f2fbb6d11244b91cbdfc9811446b07', 'gil_i_safed_far.glb': '5db1c1a0f278b0ec978405f19cdf88a9f44b21961f9f2560f6b7b598c99e8c4d', 'gil_i_safed_near.glb': '0c95a02231f0514e3db1dfc2f28e83c821f3c92788fb0610abfb7753c0d74a16', 'havlii_bogh_far.glb': '2626dc172003d70d4a19ff0635884d60dd2fad5fb0745b540d89136f44a6a7d0', 'havlii_bogh_near.glb': 'ede787c13309feeafe5359699122336d17bda313ba504b1333c31f16529492e6'}
def need(ok, msg):
    if not ok:
        raise ValueError(msg)
def unique(pairs):
    d=dict(pairs)
    need(len(d)==len(pairs),'duplicate key')
    return d
def canonical(value):
    return json.dumps(value, sort_keys=True, allow_nan=False, separators=(',', ':'))
def digest(b):
    return hashlib.sha256(b).hexdigest()
def unpack(data):
    need(struct.unpack_from('<4sII',data)==(b'glTF',2,len(data)), 'GLB header')
    n,tag=struct.unpack_from('<I4s',data,12)
    need(n%4==0 and tag==b'JSON', 'GLB JSON')
    doc=json.loads(data[20:20+n], object_pairs_hook=unique)
    nbin,tag=struct.unpack_from('<I4s',data,20+n)
    binary=data[28+n:]
    need(nbin%4==0 and nbin==len(binary) and tag==b'BIN\0', 'GLB BIN')
    need(canonical(doc['buffers'])==canonical([dict(byteLength=nbin)]), 'embedded buffer')
    return doc,binary
def expand(data,indexed):
    d,b=unpack(data)
    d.pop('buffers')
    acc,views=d.pop('accessors'),d.pop('bufferViews')
    cursor=used=vertices=corners=0
    streams=[]
    def stream(ref,typ,t,size,color=False,position=False):
        nonlocal used,cursor
        need(type(ref)==int and ref==used, 'missing or shared accessor')
        a=acc[used]; v=views[used]; count=a['count']
        need(type(count)==int and count>0, 'bad count')
        spec=dict(bufferView=used, componentType=typ, type=t, count=count)
        if color:
            spec['normalized']=True
        if position:
            spec.update(min=a['min'],max=a['max'])
        need(canonical(a)==canonical(spec),'accessor metadata')
        width=size*count
        need(canonical(v)==canonical(dict(buffer=0,byteOffset=cursor,byteLength=width,
            target=34963 if t=='SCALAR' else 34962)), 'view metadata')
        need(cursor%4==0 and cursor+width<=len(b),'alignment or overrun')
        out=[b[j:j+size] for j in range(cursor,cursor+width,size)]
        if typ==5126:
            xyz=list(struct.iter_unpack('<fff',b[cursor:cursor+width]))
            need(all(math.isfinite(q) for point in xyz for q in point),'nonfinite')
            if position:
                for key,fn in (('min',min),('max',max)):
                    actual=[fn(row) for row in zip(*xyz)]
                    need(tuple(actual)==struct.unpack('<fff',struct.pack('<fff',*a[key])), 'position bounds')
                    if indexed:
                        need(actual==a[key], 'indexed bounds rounded')
        cursor+=width;used+=1
        return out
    for mesh in d['meshes']:
        for p in mesh['primitives']:
            need(p.get('mode',4)==4,'triangle mode')
            attrs=p.pop('attributes')
            need(set(attrs)=={'POSITION','NORMAL','COLOR_0'},'attributes')
            pos=stream(attrs['POSITION'],5126,'VEC3',12,position=True)
            normal=stream(attrs['NORMAL'],5126,'VEC3',12)
            color=stream(attrs['COLOR_0'],5121,'VEC4',4,color=True)
            need(len(pos)==len(normal)==len(color), 'count mismatch')
            tuples=[b''.join(t) for t in zip(pos,normal,color)]
            if indexed:
                indices=[int.from_bytes(i,'little') for i in stream(p.pop('indices'),5123,'SCALAR',2)]
                need(max(indices)<min(65535,len(pos)), 'out-of-range index')
                need(set(indices)==set(range(len(pos))), 'dead vertex')
                need(len(set(tuples))==len(tuples), 'redundant vertex')
                tuples=[tuples[i] for i in indices]
            else:
                need('indices' not in p,'source must be triangle soup')
            need(len(tuples)%3==0, 'incomplete triangle')
            streams.append(b''.join(tuples))
            vertices+=len(pos);corners+=len(tuples)
    need(used==len(acc)==len(views) and cursor==len(b), 'unused or overlapping data')
    need(vertices*28+(2*corners if indexed else 0)==len(b),'storage arithmetic')
    return canonical(d),streams,vertices,corners,len(b)
def compare(src,dst):
    need(src[0]==dst[0], 'scene, material, node or primitive change')
    need(src[1]==dst[1], 'ordered vertex tuple bytes')
    need(src[2]==src[3]==dst[3], 'corner count')
def rejected(src,candidate):
    doc,b=unpack(candidate)
    off=len(candidate)-len(b)
    mutations={'truncated':candidate[:-4]}
    for key,i in [('position_bit',0),('normal_bit',1),('color_bit',2),('index_order',3),('index_range',3)]:
        x=bytearray(candidate)
        j=off+doc['bufferViews'][i]['byteOffset']
        if key=='index_order':
            x[j:j+4]=x[j+2:j+4]+x[j:j+2]
        elif key=='index_range':
            x[j:j+2]=b'\xff\xff'
        else:
            x[j]^=1
        mutations[key]=bytes(x)
    for key,edit in [('normalized',lambda d:d['accessors'][2].update(normalized=False)),
                     ('material',lambda d:d['meshes'][0]['primitives'][0].update(material=1)),
                     ('overlap',lambda d:d['bufferViews'][1].update(byteOffset=0)),
                     ('scene',lambda d:d['nodes'][0].update(name='replaced'))]:
        d,_=unpack(candidate);edit(d)
        a=canonical(d).encode();a+=b' '*((-len(a))%4)
        mutations[key]=struct.pack('<4sIII4s',b'glTF',2,28+len(a)+len(b),len(a),b'JSON')+a+struct.pack('<I4s',len(b),b'BIN\0')+b
    result={}
    for key,mutant in mutations.items():
        try:
            compare(src,expand(mutant,True))
        except ValueError as exc:
            result[key]=str(exc)
        else:
            raise ValueError('negative accepted: '+key)
    return result
def main(source,candidates):
    need({p.name for p in candidates.glob('*.glb')}=={name[:-4]+'_indexed.glb' for name in stock}, 'not exactly six GLBs')
    files={};totals={};controls={}
    for name,sha in stock.items():
        p=source/name;q=candidates/(name[:-4]+'_indexed.glb')
        need(not p.is_symlink() and not q.is_symlink(),'symlink')
        a,b=p.read_bytes(),q.read_bytes()
        need(digest(a)==sha, 'untrusted stock')
        left=expand(a,False);right=expand(b,True)
        compare(left,right)
        if name=='du_hujra_near.glb':
            controls=rejected(left,b)
        stats=dict(glb_before=len(a),glb_after=len(b),bin_before=left[4],bin_after=right[4],
            vertices_before=left[2],vertices_after=right[2],triangles=right[3]//3,primitives=len(right[1]),
            u16_index_bytes=right[3]*2,bin_if_u32_indices=right[4]+right[3]*2)
        need(stats['glb_before']>stats['glb_after'] and stats['bin_before']>stats['bin_after'],'no reduction')
        files[q.name]=dict(stats,source_sha256=sha,indexed_sha256=digest(b),per_primitive_expanded_sha256=[digest(v) for v in right[1]])
        for lod in (name[:-4].split('_')[-1],'all'):
            bucket=totals.setdefault(lod,{})
            for k,v in stats.items():
                bucket[k]=bucket.get(k,0)+v
    return dict(stock_commit='ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3',
        scope='Indexed vs stock GLB source equivalence only. House collision, placement, Godot and physical measurements not certified.',
        files=files,negative_controls=controls,totals=totals)
if __name__=='__main__':
    print(json.dumps(main(Path(sys.argv[1]),Path(sys.argv[2])),indent=2,sort_keys=True))

