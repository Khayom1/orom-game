#!/usr/bin/env python3
"""Make portable glTF2 copies for Interchange. Leave original geometry, UVs, texels and source files intact."""
import argparse, hashlib, io, json, struct
from pathlib import Path
from PIL import Image

def read_glb(p):
    data=p.read_bytes()
    magic,v,n,j,kind=struct.unpack_from('<4sIIII',data)
    if (magic,v,n,kind)!=(b'glTF',2,len(data),0x4e4f534a): raise ValueError(p)
    doc=json.loads(data[20:20+j]); size,kind=struct.unpack_from('<II',data,20+j)
    if kind!=0x004e4942: raise ValueError('no BIN')
    return doc,data[28+j:28+j+size]

def glb(doc,binpart):
    def padded(a,fill): return a+fill*((-len(a))%4)
    doc['buffers']=[{'byteLength':len(binpart)}]
    j=padded(json.dumps(doc,separators=(',',':')).encode(),b' ')
    b=padded(bytes(binpart),b'\0')
    return (struct.pack('<4sIIII',b'glTF',2,28+len(j)+len(b),len(j),0x4e4f534a)+j+
            struct.pack('<II',len(b),0x004e4942)+b)

def portable(src,dest):
    doc,binpart=read_glb(src)
    images={im['bufferView']:im for im in doc.get('images',[])}
    buffer=bytearray();converted=0
    geom=hashlib.sha256()
    for i,view in enumerate(doc['bufferViews']):
        assert view['buffer']==0
        off=view.get('byteOffset',0);p=binpart[off:off+view['byteLength']]
        if i in images and images[i]['mimeType']=='image/webp':
            with Image.open(io.BytesIO(p)) as im:
                rgb=im.convert('RGBA' if 'A' in im.getbands() else 'RGB')
                f=io.BytesIO();rgb.save(f,'PNG');p=f.getvalue()
                assert Image.open(io.BytesIO(p)).tobytes()==rgb.tobytes()
            images[i]['mimeType']='image/png';converted+=1
        elif i not in images: geom.update(p)
        buffer.extend(b'\0'*((-len(buffer))%4))
        view['byteOffset']=len(buffer);view['byteLength']=len(p);buffer.extend(p)
    for tex in doc.get('textures',[]):
        ext=tex.get('extensions',{})
        if 'EXT_texture_webp' in ext:
            tex['source']=ext.pop('EXT_texture_webp')['source']
            if not ext:tex.pop('extensions')
    for key in ['extensionsUsed','extensionsRequired']:
        if 'EXT_texture_webp' in doc.get(key,[]):
            doc[key].remove('EXT_texture_webp')
            if not doc[key]:del doc[key]
    dest.write_bytes(glb(doc,buffer))
    d,b=read_glb(dest);after=hashlib.sha256()
    for i,view in enumerate(d['bufferViews']):
        if i not in images:
            off=view['byteOffset'];after.update(b[off:off+view['byteLength']])
    assert geom.digest()==after.digest() and d['meshes'] and len(d['meshes'])==1
    return {'file':dest.name,'sha256':hashlib.sha256(dest.read_bytes()).hexdigest(),
            'source_sha256':hashlib.sha256(src.read_bytes()).hexdigest(),'geometry_sha256':geom.hexdigest(),
            'lossless_texture_conversions':converted}

def axis_probe():
    # Distinct, asymmetric signed extents encode axis order, sign and metre/cm conversion.
    pos=[(-1,-2,-4),(3,-2,-4),(-1,6,-4),(-1,-2,12)]
    idx=(0,2,1,0,1,3,0,3,2,1,2,3)
    data=struct.pack('<12f',*(c for v in pos for c in v))+struct.pack('<12H',*idx)
    return glb({'asset':{'version':'2.0'},'scene':0,'scenes':[{'nodes':[0]}],
       'nodes':[{'mesh':0,'name':'AxisProbe'}],'meshes':[{'primitives':[{'attributes':{'POSITION':0},'indices':1}]}],
       'bufferViews':[{'buffer':0,'byteLength':48,'target':34962},{'buffer':0,'byteOffset':48,'byteLength':24,'target':34963}],
       'accessors':[{'bufferView':0,'componentType':5126,'count':4,'type':'VEC3','min':[-1,-2,-4],'max':[3,6,12]},
                    {'bufferView':1,'componentType':5123,'count':12,'type':'SCALAR'}]},data)

def run(stage):
    market=json.loads((stage/'panj_approach.json').read_text())
    civic=json.loads((stage/'panj_civic_art.json').read_text())
    dst=stage/'interchange';dst.mkdir(exist_ok=True)
    manifest=[]
    for item in market['assets']+civic:
        src=stage/item['file']
        if 'sha256' in item: assert hashlib.sha256(src.read_bytes()).hexdigest()==item['sha256']
        manifest.append(portable(src,dst/src.name))
    (dst/'orom_axis_probe.glb').write_bytes(axis_probe())
    (dst/'conversion.json').write_text(json.dumps(manifest,indent=2)+'\n')
    return manifest

if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__);cli.add_argument('staging_directory',type=Path)
    print(json.dumps(run(cli.parse_args().staging_directory),indent=2))
