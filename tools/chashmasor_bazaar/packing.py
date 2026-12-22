"""Weld final vertex streams and write ordinary glTF with embedded WebP."""
import struct, json, hashlib, io
import numpy as np
from PIL import Image

def pack(self, jpg, tag, out, surface=None):
    # Weld only identical quantized attributes. Faces and per-corner UVs are
    # preserved, including trim seams and normal boundaries.
    a=np.asarray(self.v)
    # Remove signed-zero differences and position sub-noise below one micrometre.
    a[:,:3]=np.rint(a[:,:3]*1e6)*1e-6
    a[a==0.]=0.
    p=a[:,:3].astype('<f4')
    f=a[:,3:6].astype('<f4')
    uv=np.rint(a[:,6:8]*65535/2048).astype('<u2')
    c=a[:,8:].astype('u1')
    i=np.asarray(self.i,dtype='i4').reshape(-1,3)
    n=f
    columns=[p,n,uv,c]
    dtype=np.dtype([(str(j), v.dtype, (v.shape[1],)) for j,v in enumerate(columns)])
    allv=np.empty(len(p),dtype=dtype)
    for j,v in enumerate(columns):allv[str(j)]=v
    _,old,remap=np.unique(allv,return_index=True,return_inverse=True)
    new=remap[i]; v=p[old]
    f3=v[new]
    areas=np.linalg.norm(np.cross(f3[:,1]-f3[:,0],f3[:,2]-f3[:,0]),axis=1)
    if not np.all(areas>1e-10):
        # Sub-millimetre engraving flakes can collapse; never alter collision.
        keep=areas>1e-10
        dropped=int((~keep).sum())
        new=new[keep]
    else:dropped=0
    # Drop newly unused vertices, order by first index for coherent fetches.
    occ=np.full(len(old),new.size,dtype='i4')
    np.minimum.at(occ,new.ravel(),np.arange(new.size,dtype='i4'))
    order=np.argsort(occ,kind='stable')
    used=order[occ[order]<new.size]
    unmap=np.argsort(order)
    old=old[used]; v=v[used]
    ix=unmap[new].astype('<u2' if len(old)<65535 else '<u4').reshape(-1,1)
    p=p[old]; n=n[old];uv=uv[old];c=c[old]
    views=[];acc=[];buf=bytearray()
    def view(data,target=0,stride=0):
        buf.extend(b'\0'*(-len(buf)%4));d=dict(buffer=0,byteOffset=len(buf),byteLength=len(data));buf.extend(data)
        if target:d['target']=target
        if stride:d['byteStride']=stride
        views.append(d);return len(views)-1
    def add(A,typ,k,ind=False,norm=False,pos=False,stride=0):
        a=dict(bufferView=view(A.tobytes(),34963 if ind else 34962,stride),componentType=typ,count=len(A),type=k)
        if norm:a['normalized']=True
        if pos:
            a.update(min=A[:,:3].min(axis=0).tolist(),max=A[:,:3].max(axis=0).tolist())
        acc.append(a);return len(acc)-1
    attrs=dict(POSITION=add(p,5126,'VEC3',pos=True),
               NORMAL=add(n,5126,'VEC3'),
               TEXCOORD_0=add(uv,5123,'VEC2',norm=True),COLOR_0=add(c,5121,'VEC4',norm=True))
    prim=dict(attributes=attrs,indices=add(ix,5123 if ix.itemsize==2 else 5125,'SCALAR',True),material=0)
    imgs=[];textures=[]
    def image(bytes_,name,mime='image/jpeg'):
        im=view(bytes_)
        imgs.append(dict(name=name,mimeType=mime,bufferView=im))
        textures.append(dict(extensions={'EXT_texture_webp':{'source':len(imgs)-1}}) if mime=='image/webp' else dict(source=len(imgs)-1))
        return len(textures)-1
    material=dict(name='Chashmasor market | clay, ash and glazed enamel',
        pbrMetallicRoughness=dict(baseColorTexture=dict(index=image(jpg,'OROM_Bazaar_'+tag,'image/webp')),metallicFactor=0.,roughnessFactor=.78))
    if surface is not None:
        normal,rough=surface
        if normal is not None:
            material['normalTexture']=dict(index=image(normal,'Bazaar_surface_relief','image/webp'),scale=.63)
        material['pbrMetallicRoughness']['metallicRoughnessTexture']=dict(index=image(rough,'Bazaar_surface_roughness','image/webp'))
        material['pbrMetallicRoughness']['roughnessFactor']=1.0
    node=dict(mesh=0,name='Chashmasor_'+tag)
    j=dict(asset=dict(version='2.0',generator='OROM / Chashmasor artisan market 2'),scene=0,scenes=[dict(nodes=[0])],
       nodes=[node],meshes=[dict(primitives=[prim])],bufferViews=views,accessors=acc,buffers=[dict(byteLength=len(buf))],
       images=imgs,textures=textures,materials=[material])
    j['extensionsUsed']=['EXT_texture_webp']
    j['extensionsRequired']=['EXT_texture_webp']
    js=json.dumps(j,separators=(',',':'),ensure_ascii=False).encode()
    js+=b' '*(-len(js)%4);buf.extend(b'\0'*(-len(buf)%4))
    raw=struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(buf),len(js),b'JSON')+js+struct.pack('<I4s',len(buf),b'BIN\0')+buf
    path=out/f'bazaar_{tag}.glb';path.write_bytes(raw)
    return dict(level=tag,triangles=len(ix)//3,vertices=len(v),texture_bytes=len(jpg)+sum(len(v) for v in (surface or ()) if v is not None),
                discarded_subpixel=dropped,bytes=len(raw),sha256=hashlib.sha256(raw).hexdigest(),
                min_xyz=v.min(axis=0).tolist(),max_xyz=v.max(axis=0).tolist())


