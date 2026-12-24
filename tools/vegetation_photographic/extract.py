"""Extract the directly licensed glTF geometry after checking pinned sources."""
from pathlib import Path
import argparse, json, hashlib
import numpy as np

ROOT=Path(__file__).resolve().parents[2]
META=json.load(open(ROOT/'assets/vegetation_photographic/sources.json'))
ASSET='grass_medium_01'

def extract(p:Path):
    files={'geometry_gltf':p/(ASSET+'.gltf'),'geometry_bin':p/(ASSET+'.bin'),
           'diffuse':p/'textures'/(ASSET+'_diff_2k.jpg'),'alpha':p/'alpha.png'}
    for k, file in files.items():
        if hashlib.sha256(file.read_bytes()).hexdigest()!=META['source_files'][k]['sha256']:
            raise ValueError(f'Invalid source {k}')
    doc=json.load(open(files['geometry_gltf'])); buf=files['geometry_bin'].read_bytes()
    def read(i):
        a=doc['accessors'][i]; v=doc['bufferViews'][a['bufferView']]
        cnt={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
        dtype={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']]
        item=np.dtype(dtype).itemsize; stride=v.get('byteStride',item*cnt)
        return np.ndarray((a['count'],cnt),dtype=dtype,buffer=buf,
            offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(stride,item)).copy()
    out={}
    for n in doc['nodes']:
        if n['name'] not in META['geometry_sources']: continue
        z=doc['meshes'][n['mesh']]['primitives'][0]
        out[n['name']]={'v':read(z['attributes']['POSITION']).tolist(),
                       'n':read(z['attributes']['NORMAL']).tolist(),
                       'uv':read(z['attributes']['TEXCOORD_0']).tolist(),
                       'i':read(z['indices']).reshape(-1,3)[:,[0,2,1]].reshape(-1).tolist()}
    return out

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('source_dir',type=Path)
    parser.add_argument('output',type=Path)
    args=parser.parse_args();args.output.write_text(json.dumps(extract(args.source_dir),separators=(',',':')))
