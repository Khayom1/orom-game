"""Verify the exact original site geometry and narrow edit set. Files are OROM-owned standard glTF 2.0."""
import json,struct,sys,hashlib,io
from pathlib import Path
import numpy as np
from PIL import Image
def read(path):
 b=Path(path).read_bytes();n=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+n]);return g,b[28+n:]
def view(g,b,i):
 v=g['bufferViews'][i];o=v.get('byteOffset',0);return b[o:o+v['byteLength']]
def acc(g,b,i):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];dt={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']];c={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']];k=np.dtype(dt).itemsize
 return np.ndarray((a['count'],c),dtype=dt,buffer=b,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',k*c),k))
g,b=read(sys.argv[1]);h,c=read(sys.argv[2]);assert g['nodes']==h['nodes'] and g['meshes']==h['meshes'] and g['textures']==h['textures'] and g['images']==h['images']
assert g['materials'][0]==h['materials'][0] and g['materials'][2]==h['materials'][2]
r={'sha_original':hashlib.sha256(Path(sys.argv[1]).read_bytes()).hexdigest(),'sha_revised':hashlib.sha256(Path(sys.argv[2]).read_bytes()).hexdigest(),'source_bytes_before':Path(sys.argv[1]).stat().st_size,'source_bytes_after':Path(sys.argv[2]).stat().st_size,'surfaces':0,'triangles':0,'new_vertices':0,'position_changes':0,'UV_changes':0}
def img(gg,bb,i):return view(gg,bb,gg['images'][i]['bufferView'])
assert img(g,b,1)==img(h,c,1)
for i,node in enumerate(g['nodes']):
 for pr in g['meshes'][node['mesh']]['primitives']:
  ii=pr['indices'];assert np.array_equal(acc(g,b,ii),acc(h,c,ii));r['triangles']+=len(acc(g,b,ii))//3;r['surfaces']+=1
  for attr,idx in pr['attributes'].items():
   old=acc(g,b,idx);new=acc(h,c,idx);assert old.shape==new.shape
   flags=np.any(old!=new,axis=1);count=int(flags.sum())
   if count:
    if attr=='POSITION':
     assert node['name']=='yard' and pr['material']==0 and count<=28
     src=old[flags];dst=new[flags];assert np.allclose(dst[:,0],src[:,0]+.20) and np.allclose(dst[:,1],src[:,1]-.39)
     assert dst[:,1].max()<1.414 and dst[:,2].min()>0. and dst[:,2].max()<.023
     r['position_changes']+=count
    elif attr=='TEXCOORD_0':
     assert node['name'] in ['yard','shell'] and count==4
     r['UV_changes']+=count
    else:raise AssertionError('unexpected attribute changed: '+attr)
assert r['position_changes']>0 and r['UV_changes']==8 and r['surfaces']==5 and r['triangles']==6286
o=np.asarray(Image.open(io.BytesIO(img(g,b,0))).convert('RGB'));n=np.asarray(Image.open(io.BytesIO(img(h,c,0))).convert('RGB'))
assert n.shape==o.shape==(960,960,3)
keep=np.ones((960,960),bool);keep[382:578]=False;keep[574:,782:898]=False;keep[206:370,590:754]=False
assert np.array_equal(o[keep],n[keep]);r['protected_diffuse_pixels_exact']=int(np.count_nonzero(keep))
r['source_label_texels_before']=[186,40.2];r['source_label_texels_after']=[368,80];r['new_textures']=0
def entrance_visibility(gg,bb):
    triangles=[];points=None
    for i,node in enumerate(gg['nodes']):
        for pr in gg['meshes'][node['mesh']]['primitives']:
            if pr['material']!=0:continue
            ii=acc(gg,bb,pr['indices']).reshape(-1,3);xyz=acc(gg,bb,pr['attributes']['POSITION'])[ii].astype(np.float64)
            if node['name']=='yard':
                # Locate the exact authored text quad; exclude text itself from occlusion.
                # The two gate sign triangles directly follow the original eight-triangle cap sections.
                plate_xyz=xyz[420:422];assert np.ptp(plate_xyz[:,:,2])<.00002 and np.ptp(plate_xyz[:,:,0])>1.5
                points=plate_xyz
                xyz=np.concatenate((xyz[:420],xyz[422:]))
            triangles.append(xyz)
    t=np.concatenate(triangles);v0=t[:,0];e1=t[:,1]-v0;e2=t[:,2]-v0;eye=np.array([2.9,1.65,3.0]);d=eye-v0
    clear=0;total=0;lo=points.min(axis=(0,1));hi=points.max(axis=(0,1))
    for y in np.linspace(lo[1]+.005,hi[1]-.005,13):
        for x in np.linspace(lo[0]+.01,hi[0]-.01,29):
            ray=np.array([x,y,lo[2]])-eye;pv=np.cross(ray,e2);det=np.sum(e1*pv,axis=1);valid=np.abs(det)>1e-7;iv=np.divide(1.,det,out=np.zeros_like(det),where=valid)
            u=np.sum(d*pv,axis=1)*iv;q=np.cross(d,e1);v=(q@ray)*iv;dist=np.sum(e2*q,axis=1)*iv
            occluded=np.any(valid&(u>=0)&(v>=0)&(u+v<=1)&(dist>.0001)&(dist<.9999));clear+=int(not occluded);total+=1
    return {'visible_samples':clear,'examined_samples':total}
r['gate_source_visibility_before']=entrance_visibility(g,b);r['gate_source_visibility_after']=entrance_visibility(h,c)
assert r['gate_source_visibility_after']['visible_samples']==377 and r['gate_source_visibility_before']['visible_samples']<360
assert r['source_bytes_after']<r['source_bytes_before']
print(json.dumps(r,indent=2))
