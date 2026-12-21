"""Give the two existing street panels a low mineral plinth without altering any image or any other face."""
import hashlib,json,pathlib,struct,sys
import numpy as np
PIN='45ed0f56544c396bdfef20f23f2807e81db0aa0a060e6c442010a561b7f503a1'
def run(source,target):
    raw=source.read_bytes();assert hashlib.sha256(raw).hexdigest()==PIN,'requires accepted clinic entrance 562947b'
    l=struct.unpack_from('<I',raw,12)[0];g=json.loads(raw[20:20+l]);data=raw[28+l:];views=[data[b.get('byteOffset',0):b.get('byteOffset',0)+b['byteLength']] for b in g['bufferViews']]
    yard=[n for n in g['nodes'] if n['name']=='yard'][0];p=g['meshes'][yard['mesh']]['primitives'][0];assert p['material']==0
    idmap=p['attributes']|{'INDICES':p['indices']};arrays={}
    for name,i in idmap.items():
        a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];assert not a.get('byteOffset',0) and not v.get('byteStride',0)
        dt={5121:'u1',5123:'<u2',5126:'<f4'}[a['componentType']];w={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']]
        arrays[name]=np.frombuffer(views[a['bufferView']],dt).reshape(-1,w).copy()
    orig={k:v.copy() for k,v in arrays.items()};tri=orig['INDICES'].reshape(-1,3);P=orig['POSITION'][tri]
    for left,right in [(-14.,-1.68),(1.68,9.)]:
        ispanel=np.isclose(P[:,:,2],0.).all(axis=1)&np.isclose(P[:,:,0].min(1),left)&np.isclose(P[:,:,0].max(1),right)&np.isclose(P[:,:,1].min(1),0.)&np.isclose(P[:,:,1].max(1),1.43)
        ids=np.unique(tri[ispanel]);assert len(ids)==4 and ispanel.sum()==2 and not set(ids).intersection(tri[~ispanel].ravel())
        assert np.allclose(orig['POSITION'][ids],[[left,0,0],[right,0,0],[right,1.43,0],[left,1.43,0]])
        root=len(arrays['POSITION']);bottom=ids[:2]
        # Move just the bottom edge of the original rendered face up to the
        # finish joint. Original plaster albedo is still properly registered.
        arrays['POSITION'][bottom,1]=.24
        up=ids[[3,2]]
        arrays['TEXCOORD_0'][bottom]=np.rint(orig['TEXCOORD_0'][bottom].astype(float)+(.24/1.43)*(orig['TEXCOORD_0'][up].astype(float)-orig['TEXCOORD_0'][bottom].astype(float))).astype('<u2')
        arrays['COLOR_0'][bottom]=[204,211,195,255]
        for name in ['POSITION','NORMAL','TEXCOORD_0','COLOR_0']:
            extra=orig[name][ids].copy()
            if name=='POSITION':extra[2:,1]=.24
            elif name=='TEXCOORD_0':
                # Original neutral mortar finish: no new image, no roughness
                # or metallic change. Keep away from atlas edges at coarse mips.
                uu=np.array([[394,320],[565,320],[565,284],[394,284]],dtype=float)
                extra=np.rint(uu/960*65535).astype('<u2')
            elif name=='COLOR_0':
                # Slight road-side splash at the base; no baked light direction.
                extra[:2]=[194,197,181,255];extra[2:]=[227,228,212,255]
            arrays[name]=np.concatenate([arrays[name],extra])
        faces=np.array([root,root+1,root+2,root,root+2,root+3],dtype='<u2').reshape(-1,1)
        arrays['INDICES']=np.concatenate([arrays['INDICES'],faces])
    for name,i in idmap.items():
        a=g['accessors'][i];v=arrays[name];a['count']=len(v)
        if 'min' in a:a['min']=v.min(0).tolist()
        if 'max' in a:a['max']=v.max(0).tolist()
        views[a['bufferView']]=v.tobytes()
    merged=bytearray()
    for bv,data in zip(g['bufferViews'],views):
        merged.extend(b'\0'*((-len(merged))%4));bv['byteOffset']=len(merged);bv['byteLength']=len(data);merged.extend(data)
    g['buffers'][0]['byteLength']=len(merged);merged.extend(b'\0'*((-len(merged))%4))
    js=json.dumps(g,separators=(',',':'),ensure_ascii=False).encode();js+=b' '*((-len(js))%4)
    target.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(js)+len(merged))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(merged),b'BIN\0')+merged)
    print(len(raw),target.stat().st_size,hashlib.sha256(target.read_bytes()).hexdigest())
if __name__=='__main__':run(pathlib.Path(sys.argv[1]),pathlib.Path(sys.argv[2]))
