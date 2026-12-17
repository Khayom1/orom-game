"""Portable adult game actor. Generated glTF 2.0 uses no runtime extensions."""
import argparse,io,json,struct
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix,csgraph
from PIL import Image,ImageDraw
from rig import *
class GLB:
    def __init__(self,r,lod=0):
        self.lod=lod
        self.data=bytearray()
        self.g=g=dict(asset=dict(version='2.0',generator='OROM family atelier: hm08 mesh fitting / mobile stream v1'),scene=0,scenes=[dict(nodes=[0,len(r.i)])],nodes=[],buffers=[{}],bufferViews=[],accessors=[],meshes=[dict(name='F01M01',primitives=[])],skins=[],images=[],textures=[],materials=[])
        for j,(name,parent) in enumerate(zip(r.bones.values(),r.parents)):
            tr=r.V[j] if parent is None else r.V[j]-r.V[parent]
            g['nodes'].append(dict(name=name,translation=tr.tolist()))
            if parent is not None:g['nodes'][parent].setdefault('children',[]).append(j)
        ib=np.tile(np.eye(4),(len(r.i),1,1))
        ib[:,3,:3]=-r.V
        g['nodes'].append(dict(name='F01M01',mesh=0,skin=0))
        g['skins'].append(dict(name='OROM_24',skeleton=0,joints=list(range(len(r.i))),inverseBindMatrices=self.acc(ib,'MAT4','<f4')))
    def add(self,k,value):
        i=len(self.g[k]);self.g[k].append(value);return i
    def view(self,payload,target=0):
        while len(self.data)%4:self.data.append(0)
        v=dict(buffer=0,byteOffset=len(self.data),byteLength=len(payload))
        if target:v['target']=target
        self.data+=payload
        return self.add('bufferViews',v)
    def acc(self,arr,kind,dtype,target=0,bounds=False,norm=False):
        a=np.ascontiguousarray(arr,dtype=dtype)
        x=dict(bufferView=self.view(a.tobytes(),target),componentType={'<f4':5126,'<u2':5123,'u1':5121}[dtype],count=len(a),type=kind)
        if bounds:x.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
        if norm:x['normalized']=True
        return self.add('accessors',x)
    def img(self,name,img,quality=90,alpha=False):
        b=io.BytesIO()
        if alpha:
            img.convert('RGBA').save(b,format='PNG',optimize=False,compress_level=7)
            mime='image/png'
        else:
            img.convert('RGB').save(b,format='JPEG',quality=quality,subsampling=0,optimize=True)
            mime='image/jpeg'
        print(name,img.size,len(b.getvalue()))
        idx=self.add('images',dict(name=name,mimeType=mime,bufferView=self.view(b.getvalue())))
        return dict(index=self.add('textures',dict(source=idx)))
    def material(self,name,roughness,tex,rgb=(1,1,1),normal=None,normal_scale=1.,cut=None,double=False):
        pbr=dict(metallicFactor=0.,roughnessFactor=roughness,baseColorFactor=[*rgb,1],baseColorTexture=tex)
        mat=dict(name=name,pbrMetallicRoughness=pbr,doubleSided=double)
        if name in ('Sclera Iris','Hairstyle'):
            self.g.setdefault('extensionsUsed',['KHR_materials_specular'])
            mat['extensions']={'KHR_materials_specular':{'specularFactor':.24 if name=='Sclera Iris' else .48}}
        if normal is not None:mat['normalTexture']={**normal,'scale':normal_scale}
        if cut is not None:mat.update(alphaMode='MASK',alphaCutoff=cut)
        return self.add('materials',mat)
    def mesh(self,stream,mat,colors=None):
        x,t,f,w=stream
        tri=f[:,:,0]; a,b,c=x[tri].transpose((1,0,2))
        cross=np.cross(b-a,c-a)
        good=np.linalg.norm(cross,axis=1)>1e-13
        tri=tri[good];f=f[good];cross=cross[good]
        n=np.zeros_like(x)
        for r in range(3):np.add.at(n,tri[:,r],cross)
        n/=np.maximum(np.linalg.norm(n,axis=1)[:,None],1.e-16)
        # Split only UV seams; preserve normals across them.
        pairs,indices=np.unique(f.reshape(-1,2),axis=0,return_inverse=True)
        vi,ti=pairs.T
        N=n[vi]
        if self.lod:
            from lod import reduce_mesh
            index=reduce_mesh(self.g['materials'][mat]['name'],vi,ti,x,N,t,w,indices,self.lod)
            rows,indices=np.unique(index,return_inverse=True)
            vi,ti,N=vi[rows],ti[rows],N[rows]
        if (np.linalg.norm(N,axis=1)<.98).any():raise ValueError('degenerate normals: '+str(mat))
        I=np.argsort(-w[vi],kind='stable')[:,:4]
        W=normalize(np.take_along_axis(w[vi],I,axis=1))
        W=np.rint(W*65535).astype(np.int64)
        W[:,0]+=65535-W.sum(1);assert W.min()>=0 and W.max()<=65535
        I[W==0]=0
        assert len(vi)<65535
        attrs=dict(POSITION=self.acc(x[vi],'VEC3','<f4',34962,True),NORMAL=self.acc(N,'VEC3','<f4',34962),TEXCOORD_0=self.acc(t[ti],'VEC2','<f4',34962),JOINTS_0=self.acc(I,'VEC4','u1',34962),WEIGHTS_0=self.acc(W,'VEC4','<u2',34962,norm=True))
        if colors is not None:
            colors=colors(x[vi],t[ti]) if callable(colors) else colors[vi]
            attrs['COLOR_0']=self.acc(np.column_stack((np.rint(np.clip(colors,0,1)*255),np.full(len(colors),255))),'VEC4','u1',34962,norm=True)
        if 'normalTexture' in self.g['materials'][mat]:
            tangent=tbn(x[vi],N,t[ti],indices.reshape(-1,3))
            attrs['TANGENT']=self.acc(tangent,'VEC4','<f4',34962)
        self.g['meshes'][0]['primitives'].append(dict(attributes=attrs,indices=self.acc(indices.reshape(-1),'SCALAR','<u2',34963),material=mat))
        print('mesh',self.g['materials'][mat]['name'],len(vi),len(indices)//3)
        return vi
    def write(self,path):
        g=self.g
        while len(self.data)%4:self.data.append(0)
        g['buffers'][0]=dict(byteLength=len(self.data))
        s=json.dumps(g,ensure_ascii=False,separators=(',',':'),allow_nan=False).encode('utf8')
        s+=b' ' * (-len(s)%4)
        path.write_bytes(struct.pack('<4s4I4s',b'glTF',2,28+len(s)+len(self.data),len(s),0x4e4f534a,s[:4])+s[4:]+struct.pack('<I4s',len(self.data),b'BIN\0')+self.data)
def tbn(x,n,t,tri):
    T=np.zeros_like(x);B=np.zeros_like(x)
    a,b,c=x[tri].transpose((1,0,2));u,v,w=t[tri].transpose((1,0,2))
    p,q=b-a,c-a;r,s=v-u,w-u
    area=np.linalg.norm(np.cross(p,q),axis=1)
    d=r[:,0]*s[:,1]-r[:,1]*s[:,0]
    wgt=np.where(abs(d)>1e-10,np.sign(d)*area/np.maximum(abs(d),1e-10),0)
    for i in range(3):
        np.add.at(T,tri[:,i],(s[:,1:2]*p-r[:,1:2]*q)*wgt[:,None])
        np.add.at(B,tri[:,i],(r[:,0:1]*q-s[:,0:1]*p)*wgt[:,None])
    T-=np.sum(T*n,axis=1)[:,None]*n
    bad=np.linalg.norm(T,axis=1)<1e-14
    T[bad]=np.cross(n[bad],np.eye(3)[np.argmin(abs(n[bad]),axis=1)])
    T/=np.linalg.norm(T,axis=1)[:,None]
    h=np.where(np.sum(np.cross(n,T)*B,axis=1)<0,-1,1)
    return np.column_stack((T,h))
def iris_tone(x,t):
    # Spatially shade iris and upper eyelid occlusion; no painted catchlights.
    center=np.where((x[:,0]>0)[:,None],[.292,.706],[.706,.296])
    d=np.linalg.norm(t-center,axis=1)
    iris=1-np.clip((d-.115)/.033,0,1)
    colors=(1-iris[:,None])*np.array([.57,.56,.52])+iris[:,None]*np.array([.185,.332,.144])
    height=np.clip((x[:,1]-1.630)/.008,0,1)
    return colors*(1-.67*height)[:,None]
def uv_components(t,f):
    u=f[:,:,1]
    pairs=(u.reshape(-1),np.roll(u,1,axis=1).reshape(-1))
    _,ids=csgraph.connected_components(coo_matrix((np.ones(u.size),pairs),shape=(len(t),len(t))),directed=False)
    return ids[u[:,0]]
def packskin(skin, maps):
    x,uv,f,w=skin
    ids=uv_components(uv,f)
    # Only retain the exposed face, neck and hands under the clothed costume.
    # Each box is padded by eight texels in its new independently packed strip.
    slots=[(0,0,752,1400),(752,0,272,272),(752,272,272,272),(752,544,272,204),(752,748,136,170),(888,748,136,170),(752,918,272,144),(752,1062,100,157),(860,1062,100,157)]
    lut=uv.copy()
    dst=[Image.new('RGB',(1024,1536),color) for color in [(136,91,70),(128,128,255)]]
    entries=[]
    for k in np.unique(ids):
        ti=np.unique(f[ids==k,:,1]); pts=uv[ti]*2048
        lo=np.floor(pts.min(0)-6).astype(int);hi=np.ceil(pts.max(0)+6).astype(int)
        entries.append((np.prod(hi-lo),k,ti,lo,hi))
    entries.sort(reverse=True,key=lambda e:e[0])
    assert len(entries)==9
    for n,(_,k,ti,lo,hi) in enumerate(entries):
        px,py,mx,my=slots[n]
        wi,he=hi-lo
        shrink=min(mx/wi,my/he,1)
        tw,th=round(wi*shrink),round(he*shrink)
        lut[ti]=((uv[ti]*2048-lo)*[tw/wi,th/he]+[px,py])/[1024,1536]
        for src,atlas in zip(maps,dst):
            patch=src.crop((*lo,*hi)).convert('RGB')
            if patch.size!=(tw,th):patch=patch.resize((tw,th),Image.Resampling.LANCZOS)
            atlas.paste(patch,(px,py))
    return [x,lut,f,w],dst
def load_tex(file,bound,alpha=False):
    im=Image.open(file).convert('RGBA' if alpha else 'RGB')
    im.thumbnail((bound,bound),Image.Resampling.LANCZOS)
    return im
def diffuse(dirname):
    f=next(Path(dirname).glob('*.mhmat'))
    return f.parent/next(y.split()[1] for y in f.read_text().splitlines() if y.startswith('diffuseTexture '))
def build(args):
    obj=parseobj(DATA/'3dobjs/base.obj','body')
    morphs=default_morphs()|json.loads(Path(args.face).read_text())
    groom={}
    r,p=streams(*obj,morphs,groom=groom,garment=args.clothes,footwear=args.shoes)
    from hand_relax import relax
    p['Face Neck Hands'][0]=relax(p['Face Neck Hands'][0],r)
    from shoe_opt import simplify
    p['Shoes']=simplify(p['Shoes'])
    glb=GLB(r,args.lod)
    for name,source,dim,rough,tint in [('Tailoring','sys/clothes/'+args.clothes,1024,.83,(.95,.97,1)),('Shoes','sys/clothes/'+args.shoes,512,.58,(1,1,1))]:
        tex=glb.img(name,load_tex(diffuse(source),dim>>args.lod),89 if not args.lod else 83)
        m=glb.material(name,rough,tex,rgb=tint,double=True)
        if name=='Tailoring' and not args.lod:
            base=Path(source)
            N=glb.img('Weave',load_tex(next(base.glob('*normal.png')),512),88)
            A=glb.img('Cloth AO',load_tex(next(base.glob('*_ao.png')),512),82)
            glb.g['materials'][m]['normalTexture']={**N,'scale':.8}
            glb.g['materials'][m]['occlusionTexture']={**A,'strength':.75}
        glb.mesh(p[name],m)
    # Remove the extra alpha-only corneal shell; keep actual opaque textured eyeballs.
    eyes=p['Sclera Iris']
    ids=uv_components(eyes[1],eyes[2])
    lens=next(k for k in np.unique(ids) if eyes[1][eyes[2][ids==k,:,1]].min()>.85)
    eyes[2]=eyes[2][ids!=lens]
    tex=glb.img('Iris',load_tex('sys/eyes/materials/brown_eye.png',512>>args.lod),93)
    glb.mesh(eyes,glb.material('Sclera Iris',.19,tex),colors=iris_tone)
    for key in ('Hairstyle','Brows','Lashes'):
        if key=='Hairstyle':
            from hair import hair
            p[key],tex=hair(p['Face Neck Hands'][0],p['Face Neck Hands'][2],r,far=args.lod>0)
            tint=(.70,.63,.57);cut=.38
            if args.lod:tex.thumbnail((1024>>args.lod,512>>args.lod),Image.Resampling.LANCZOS)
        else:
            if args.lod and key=='Lashes':continue
            tex=load_tex(groom[key],512>>args.lod,True);tint=(.73,.65,.62);cut=.48
        T=glb.img(key,tex,alpha=True)
        glb.mesh(p[key],glb.material(key,.91,T,rgb=tint,cut=cut,double=True))
    base=Path('refs/skins02/skins/mindfront_aksel_skin')
    tone=Path('sys/skins/'+args.tone) if args.tone.startswith(('middleage_','young_')) else Path('refs/skins02/skins/'+args.tone)
    skin,images=packskin(p['Face Neck Hands'],[Image.open(diffuse(tone)),Image.open(base/'Aksel_Skin_NRM.png')])
    from material import compile_face
    images[0]=compile_face(skin,images[0])
    if args.lod:
        images[0]=images[0].resize((1024>>args.lod,1536>>args.lod),Image.Resampling.LANCZOS)
    T=glb.img('Skin_Color',images[0],94 if not args.lod else 88)
    N=glb.img('Skin_Normal',images[1],91) if not args.lod else None
    from skin_detail import skin_detail
    from eyelids import sculpt
    skin[0],colors=sculpt(skin[0],skin_detail(*skin,adult_stubble=True,strength=1.045)(skin[0],skin[1]))
    used=glb.mesh(skin,glb.material('Face Neck Hands',.56,T,rgb=(.75,.69,.635),normal=N,normal_scale=.23),colors=colors)
    out=Path(args.output)
    glb.write(out)
    out.with_name(out.stem+'_source.json').write_text(json.dumps(used.tolist()))
    print('bytes',out.stat().st_size)
if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--output',default='f01m01.glb')
    ap.add_argument('--face',default='face01.json')
    ap.add_argument('--clothes',default='male_casualsuit05')
    ap.add_argument('--shoes',default='shoes01')
    ap.add_argument('--lod',type=int,choices=(0,1),default=0)
    ap.add_argument('--tone',default='toigo_light_skin_male_bronze')
    build(ap.parse_args())
