"""Evidence checker for OROM actor reviews. A complete record is NOT publication approval."""
import argparse, hashlib, json, re, struct
from pathlib import Path

def sha(b):
    return hashlib.sha256(b).hexdigest()

def measure(path):
    """Uncompressed, standalone GLB 2.0; bind-space metres, Y-up. Refuse unknown layouts."""
    raw=path.read_bytes()
    magic,version,size,n,kind=struct.unpack_from('<4sIII4s',raw)
    if (magic,version,size,kind)!=(b'glTF',2,len(raw),b'JSON'): raise ValueError('bad GLB')
    g=json.loads(raw[20:20+n])
    nbin,kind=struct.unpack_from('<I4s',raw,20+n)
    data=memoryview(raw)[28+n:]
    if kind!=b'BIN\0' or nbin!=len(data) or len(g['buffers'])!=1 or 'uri' in g['buffers'][0]:
        raise ValueError('expected embedded BIN')
    ps=[p for m in g['meshes'] for p in m['primitives']]
    sigs=[]; faces=[]; triangles=0; profile=None
    for p in ps:
        a=g['accessors'][p['attributes']['POSITION']]
        view=g['bufferViews'][a['bufferView']]
        if (a['componentType'],a['type'],view['buffer'],p.get('mode',4))!=(5126,'VEC3',0,4) or 'sparse' in a:
            raise ValueError('expected uncompressed indexed FLOAT VEC3 triangles')
        stride=view.get('byteStride',12); offset=a.get('byteOffset',0)
        if min(offset,a['count']-1,stride-12)<0 or offset+stride*(a['count']-1)+12>view['byteLength']:
            raise ValueError('invalid position range')
        start=view.get('byteOffset',0)+offset
        raw_points={struct.unpack_from('<3f',data,start+j*stride) for j in range(a['count'])}
        points={tuple(round(a*10000) for a in xyz) for xyz in raw_points}
        # Independent of file metadata, UV seam duplication, vertex order, texture encoding and translation.
        hi=max(y for x,y,z in points)
        crown=sorted((x,y-hi,z) for x,y,z in points if hi-y<=2250)
        x0,_,z0=crown[0]
        sig=sha(b''.join(struct.pack('<iii',x-x0,y,z-z0) for x,y,z in crown))
        sigs.append(sig)
        if re.search(r'(?i)\b(face|dermis|skin)\b',g['materials'][p['material']].get('name','')):
            faces.append(sig)
            # Catch rescaled copies (e.g. new shoe height). Compare normalized percentiles
            # as a secondary warning only; the reviewer still checks sculpt/kin resemblance.
            top=max(y for x,y,z in raw_points)
            xs=[x for x,y,z in raw_points if top-y<.17]
            width=max(xs)-min(xs)
            if width>1e-5:
                head=[(x,top-y,z) for x,y,z in raw_points if top-y<1.1*width]
                profile=[]
                for coords in zip(*head):
                    s=sorted(coords)
                    profile.extend((s[round((len(s)-1)*k/20)]-s[0])/width for k in range(1,21))
        triangles+=g['accessors'][p['indices']]['count']//3
    shape=sha(struct.pack('<60i',*(round(x*10000) for x in profile))) if profile else None
    return dict(normalized_signature=shape,sha256=sha(raw),bytes=len(raw),triangles=triangles,primitives=len(ps),
                head_sha256=faces[0] if len(faces)==1 else None,component_hashes=sigs)

R=json.loads(Path(__file__).with_name('rubric.json').read_text(encoding='utf-8'))

def template(actor,identity,folder=None,prefix='godot_'):
    views={}
    for key in R['views']:
        name=prefix+key+'.png'
        p=folder/name if folder else None
        views[key]={'file':name,'sha256':sha(p.read_bytes()) if p and p.is_file() else ''}
    return dict(schema=R['schema'],actor_id=actor,model_sha256=identity['sha256'],head_sha256=identity['head_sha256'],
                renderer='godot-runtime' if prefix=='godot_' else 'offline',reviewer='',views=views,checks={k:dict(state='HOLD',observation='') for k in R['checks']})

def check(m,record,images,roster,peers):
    issues=[]; ref=R['baseline']; actor=record.get('actor_id')
    if ref['asset_sha256']==m['sha256'] or ref['head_sha256'] in m['component_hashes'] or ref['normalized_signature']==m['normalized_signature']:
        issues.append('R7E review-only GLB or head')
    if not m['head_sha256'] or not m['normalized_signature']: issues.append('expected one named Face, Dermis or Skin primitive')
    if record.get('schema')!=R['schema'] or record.get('model_sha256')!=m['sha256'] or record.get('head_sha256')!=m['head_sha256']:
        issues.append('stale record or changed model')
    if not roster or actor not in {x['actor_id'] for x in roster['rows']}: issues.append('missing verified roster slot')
    if not peers: issues.append('no sibling/unrelated actor geometry comparison')
    for label,other in peers.items():
        if not other['head_sha256'] or not other['normalized_signature']: issues.append('unsupported peer '+label)
        if m['head_sha256'] in other['component_hashes'] or m['normalized_signature']==other['normalized_signature']:
            issues.append('same or scaled head as '+label)
    if not str(record.get('reviewer') or '').strip(): issues.append('missing reviewer')
    if record.get('renderer')!='godot-runtime': issues.append('missing Godot rendered evidence')
    def read_log(name):
        p=images/name
        if not p.resolve().is_relative_to(images.resolve()) or not p.is_file(): return {}
        return json.loads(p.read_text(encoding='utf-8'))
    log=read_log('result.json'); engine=log.get('godot',{})
    frames=log.get('frames',{}); captures={x['file'] for x in engine.get('captures',[])}
    if log.get('glb_sha256')!=m['sha256'] or engine.get('display','headless').lower()=='headless' or engine.get('walk_deforms_skin') is not True:
        issues.append('runtime receipt missing or not linked to rendered animated GLB')
    phone=read_log('device.json')
    if phone.get('glb_sha256')!=m['sha256'] or not all(str(phone.get(k) or '').strip() for k in ('phone','os','renderer','build')) or not all(
        type(phone.get(k)) in (float,int) and 0<phone[k]<float('inf') for k in ('resident_actors','seconds','p95_ms','peak_resident_bytes','package_bytes')):
        issues.append('missing linked physical phone profile')
    missing=[]; seen=set()
    for k in R['views']:
        item=record.get('views',{}).get(k,{})
        p=images/item.get('file','')
        if not p.resolve().is_relative_to(images.resolve()) or not p.is_file() or p.suffix.lower()!='.png':
            missing.append(k);continue
        raw=p.read_bytes(); h=sha(raw)
        if p.name!='godot_'+k+'.png' or p.name not in captures or frames.get(p.name)!=h or not raw.startswith(b'\x89PNG\r\n\x1a\n') or h!=item.get('sha256') or h in seen:
            missing.append(k)
        seen.add(h)
    if missing: issues.append('absent/changed/repeated views: '+', '.join(missing))
    pending=[]
    for key in R['checks']:
        row=record.get('checks',{}).get(key,{})
        if row.get('state')!='PASS' or not str(row.get('observation') or '').strip(): pending.append(key)
    if pending: issues.append('unverified: '+', '.join(pending))
    return dict(actor_id=actor,evidence='HOLD' if issues else 'PASS',issues=issues,
                claim='Review record integrity only. Not a visual, device or release certification.',
                measurement={k:v for k,v in m.items() if k not in ('component_hashes','profile')})

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('glb',type=Path)
    group=p.add_mutually_exclusive_group(required=True)
    group.add_argument('--template',metavar='ACTOR_ID')
    group.add_argument('--review',type=Path)
    p.add_argument('--images',type=Path,required=True)
    p.add_argument('--prefix',default='godot_')
    p.add_argument('--roster',type=Path)
    p.add_argument('--peer',type=Path,action='append',default=[])
    a=p.parse_args()
    try:
        if a.roster and sha(a.roster.read_bytes())!=R['roster_sha256']: raise ValueError('changed art roster')
        identity=measure(a.glb)
        if a.template:
            result=template(a.template,identity,a.images,a.prefix)
        else:
            result=check(identity,json.loads(a.review.read_text()),a.images,
                         json.loads(a.roster.read_text()) if a.roster else None,{str(i):measure(k) for i,k in enumerate(a.peer)})
    except (OSError,ValueError,TypeError,KeyError,IndexError,struct.error,OverflowError,AttributeError) as exc:
        result={'evidence':'HOLD','issues':[str(exc)]}
    print(json.dumps(result,indent=2))
    raise SystemExit(1 if result.get('evidence')=='HOLD' else 0)

