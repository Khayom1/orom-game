"""Compare the baked GLB materials and assure unchanged vertex/index streams."""
import json,struct,sys,hashlib
from pathlib import Path

def load(file):
    b=file.read_bytes()
    magic,version,length=struct.unpack_from('<4sII',b)
    assert magic==b'glTF' and version==2 and length==len(b)
    j,kind=struct.unpack_from('<I4s',b,12)
    assert kind==b'JSON'
    body=json.loads(b[20:20+j])
    k,kind=struct.unpack_from('<I4s',b,20+j)
    assert kind==b'BIN\0'
    return body,memoryview(b)[28+j:28+j+k]
def mesh_content(j,payload):
    mesh={}
    for m in j['meshes']:
        for i,p in enumerate(m['primitives']):
            parts=[]
            for attr in ('POSITION','NORMAL','TEXCOORD_0','indices'):
                a=p.get('indices') if attr=='indices' else p['attributes'].get(attr)
                if a is None:
                    parts.append(None);continue
                ac=j['accessors'][a];bv=j['bufferViews'][ac['bufferView']]
                d=bv.get('byteOffset',0)+ac.get('byteOffset',0)
                size={5123:2,5125:4,5126:4}[ac['componentType']]*{'SCALAR':1,'VEC2':2,'VEC3':3}[ac['type']]
                stride=bv.get('byteStride',size)
                data=b''.join(payload[d+k*stride:d+k*stride+size] for k in range(ac['count']))
                parts.append((ac['count'],hashlib.sha256(data).hexdigest()))
            mesh[m['name'],i]=parts
    return mesh

def main(old,new):
    for filename in ('Panj_Buildings.glb','Panj_Exteriors.glb'):
        before,bb=load(old/filename);after,ab=load(new/filename)
        orig,current=mesh_content(before,bb),mesh_content(after,ab)
        assert orig==current,(filename,len(orig),len(current))
        found=0
        for m in after['materials']:
            p=m.get('pbrMetallicRoughness',{})
            if 'shaded glazing' in m.get('name',''):
                assert m.get('alphaMode','OPAQUE')=='OPAQUE'
                assert p.get('metallicFactor',1)==0
                assert .10<=p['roughnessFactor']<=.24
                assert m.get('emissiveFactor',[0,0,0])==[0,0,0]
                assert 'KHR_materials_transmission' not in m.get('extensions',{})
                found+=1
            if m.get('name','') in ('Estimated clay plaster','Estimated light plaster'):
                assert all(k in p for k in ('baseColorTexture','metallicRoughnessTexture'))
                assert 'normalTexture' in m
        assert found==(4 if filename=='Panj_Exteriors.glb' else 0)
        print(filename,len(current),'unchanged mesh primitives; glazing variants',found)
if __name__=='__main__':main(*(Path(p) for p in sys.argv[1:]))
