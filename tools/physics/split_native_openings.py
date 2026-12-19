"""Asset authoring utility: separate existing textured triangles, never synthesize a new door.
Input: the original H01/H02/H03 GLB from 203eeb8 or a previously split one. No dependencies."""
import copy, hashlib, json, pathlib, struct

ROOT = pathlib.Path(__file__).resolve().parents[2]
PARTS = {
    'H01': [('EntryLeaf', 0, (.505,.16,4.18), (.665,2.42,5.32)),
            ('WindowCasement', 1, (2.379,1.209,5.399), (3.181,2.471,5.401))],
    'H02': [('EntryLeaf', 0, (-.704,.009,-5.121), (-.556,2.171,-3.999))],
    'H03': [('EntryLeaf', 0, (-1.974,.149,4.129), (-1.859,2.551,5.031))]}
ORIGINAL_SHA256 = {
    'H01':'2fe3d2022161e5e317cedb3d2ab106f284fadd2db6c018fdccff8d16fb1804cf',
    'H02':'9b6a5f5a04d946a84961e31c8f2652220f6e57f983b5f31bf0f1e053b32f6312',
    'H03':'a22ac0e7f950720618a911cbee16cc34121f4231d774f3124fa5ac5bdab1e04b'}
EXPECTED = {('H01','EntryLeaf'):72,('H01','WindowCasement'):2,('H02','EntryLeaf'):104,('H03','EntryLeaf'):84}
FORMATS = {5121:'B',5123:'H',5125:'I',5126:'f'}
WIDTH = {'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}

def split(path, parts):
    data=path.read_bytes()
    jl=struct.unpack_from('<I',data,12)[0]
    model=json.loads(data[20:20+jl]); buf=bytearray(data[28+jl:])
    if any(n.get('name')=='EntryLeaf' for n in model['nodes']):return
    if hashlib.sha256(data).hexdigest()!=ORIGINAL_SHA256[path.parent.name]:
        raise ValueError('Re-survey changed house meshes before splitting')
    def read(index):
        a=model['accessors'][index];v=model['bufferViews'][a['bufferView']]
        fmt='<'+FORMATS[a['componentType']]*WIDTH[a['type']]
        start=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',struct.calcsize(fmt))
        return [struct.unpack_from(fmt,buf,start+i*stride) for i in range(a['count'])]
    def append(items, old_index, target):
        old=model['accessors'][old_index];a=copy.copy(old);a.pop('byteOffset',None)
        fmt='<'+FORMATS[old['componentType']]*WIDTH[old['type']]
        while len(buf)%4:buf.append(0)
        start=len(buf)
        for row in items:buf.extend(struct.pack(fmt,*row))
        a['bufferView']=len(model['bufferViews']);a['count']=len(items)
        for key,reduce in [('min',min),('max',max)]:
            if key in a:a[key]=[reduce(col) for col in zip(*items)]
        model['bufferViews'].append({'buffer':0,'byteOffset':start,'byteLength':len(buf)-start,'target':target})
        model['accessors'].append(a)
        return len(model['accessors'])-1
    for name,surf,lo,hi in parts:
        p=model['meshes'][0]['primitives'][surf];pos=read(p['attributes']['POSITION'])
        orig=[r[0] for r in read(p['indices'])];fixed=[];moving=[]
        for i in range(0,len(orig),3):
            tri=orig[i:i+3]
            group=moving if all(all(a<=v<=b for a,v,b in zip(lo,pos[n],hi)) for n in tri) else fixed
            group.extend(tri)
        assert len(moving)==3*EXPECTED[path.parent.name,name] and len(fixed)+len(moving)==len(orig)
        old_index=p['indices'];a=model['accessors'][old_index];view=model['bufferViews'][a['bufferView']]
        assert 'byteStride' not in view
        fmt='<'+FORMATS[a['componentType']]
        start=view.get('byteOffset',0)+a.get('byteOffset',0)
        for i,n in enumerate(fixed):struct.pack_into(fmt,buf,start+i*struct.calcsize(fmt),n)
        a['count']=len(fixed)
        if 'min' in a:a['min']=[min(fixed)];a['max']=[max(fixed)]
        ids=list(dict.fromkeys(moving)); lookup={n:i for i,n in enumerate(ids)}
        attrs={}
        for semantic,idx in p['attributes'].items():
            rows=read(idx);attrs[semantic]=append([rows[n] for n in ids],idx,34962)
        ip=append([(lookup[n],) for n in moving],old_index,34963)
        model['scenes'][model.get('scene',0)]['nodes'].append(len(model['nodes']))
        model['nodes'].append({'mesh':len(model['meshes']),'name':name})
        model['meshes'].append({'name':name,'primitives':[dict(p,attributes=attrs,indices=ip)]})
        print(path.parent.name,name,len(moving)//3,'native triangles')
    model['buffers'][0]['byteLength']=len(buf)
    while len(buf)%4:buf.append(0)
    text=json.dumps(model,separators=(',',':'),ensure_ascii=False).encode()
    text+=b' '*((-len(text))%4)
    path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(text)+len(buf))+struct.pack('<I4s',len(text),b'JSON')+text+struct.pack('<I4s',len(buf),b'BIN\x00')+buf)

if __name__=='__main__':
    for house,parts in PARTS.items():split(ROOT/'assets/panj_housing'/house/'house.glb',parts)
