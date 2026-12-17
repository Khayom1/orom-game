"""Build fitted garment, facial and skeletal streams from the CC0 hm08 data.
Normal MakeHuman coordinates map directly into glTF after translation and scale.
"""
from pathlib import Path
from collections import OrderedDict
import json, re
import numpy as np
DATA=Path("makehuman/data")
def parseobj(path, only=None):
    points, tex, faces, group = [],[],[],None
    for line in path.read_text().splitlines():
        if line.startswith("v "): points.append(line.split()[1:4])
        elif line.startswith("vt "): tex.append(line.split()[1:3])
        elif line.startswith("g "): group=line.split()[1]
        elif line.startswith("f ") and (only is None or only==group):
            a=[tuple(int(j)-1 for j in i.split("/")[:2]) for i in line.split()[1:]]
            for i in range(1,len(a)-1):faces.append((a[0],a[i],a[i+1]))
    vtx=np.asarray(points,dtype=np.float64); uv=np.asarray(tex,dtype=np.float64)
    if uv.size:uv[:,1]=1-uv[:,1]
    return vtx,uv,np.asarray(faces,np.int32)
def default_morphs():
    d={}
    for a,wa in {'young':.78,'old':.22}.items():
        for n,wn in {'asian':.3,'caucasian':.7}.items():
            d[f"macrodetails/{n}-male-{a}"]=wa*wn
        # Average mass/average muscle is neutral in this edition of hm08.
        d[f"macrodetails/universal-male-{a}-maxmuscle-averageweight"]=wa*.2
    return d
def morph(v, coefficients):
    V=v.copy()
    for t,s in coefficients.items():
        path=DATA/'targets'/f'{t}.target'
        raw=np.loadtxt(path,comments='#',ndmin=2)
        if not raw.size:continue
        if not (np.isfinite(raw).all() and raw.shape[1]==4 and abs(s)<=1): raise ValueError(t)
        V[raw[:,0].astype(int)]+=s*raw[:,1:]
    return V
class Rig:
    def __init__(self,v):
        self.data=d=json.loads((DATA/'rigs/default.mhskel').read_text())
        self.bones=m=OrderedDict([('origin','Bip01'),('root','Bip01 Pelvis'),('spine05','Bip01 Spine'),('spine03','Bip01 Spine1'),('spine01','Bip01 Spine2'),('neck01','Bip01 Neck'),('head','Bip01 Head'),('jaw','Bip01 Jaw')])
        for side in "LR":
            for k,n in [('eye','Eye'),('clavicle','Clavicle'),('upperarm01','UpperArm'),('lowerarm01','Forearm'),('wrist','Hand'),('upperleg01','Thigh'),('lowerleg01','Calf'),('foot','Foot')]:
                m[k+'.'+side]=f'Bip01 {side} {n}'
        self.i={k:i for i,k in enumerate(m)}
        self.V=np.zeros((len(m),3))
        self.parents=[None]
        for k in list(m)[1:]:
            b=d['bones'][k]
            self.V[self.i[k]]=v[d['joints'][b['head']]].mean(axis=0)
            self.parents.append(self.joint(b['parent']))
        self.bodyweights=self.weightfile(DATA/'rigs/default_weights.mhw',len(v))
    def joint(self,k):
        while k is not None and k not in self.bones:
            k=self.data['bones'][k]['parent']
        return self.i[k or 'origin']
    def weightfile(self,path,n):
        d=json.loads(path.read_text()); assert d['license']=='CC0'
        w=np.zeros((n,len(self.i)))
        for k,a in d['weights'].items():
            if not a:continue
            b=np.asarray(a)
            w[b[:,0].astype(int),self.joint(k)]+=b[:,1]
        return normalize(w)
def normalize(w):
    w=np.maximum(w,0)
    if not (w.sum(axis=1)>0).all():raise ValueError("unweighted vertex")
    return w/w.sum(axis=1)[:,None]
def fit(dirname, v, rig):
    f=next(Path(dirname).glob('*.mhclo'))
    lines=f.read_text().splitlines(); axis_scale=np.ones(3);verts=[];deleted=set();active=False;delmode=False
    weightfile=None
    for row in lines:
        fields=row.split()
        if not fields or fields[0].startswith('#'):continue
        k=fields[0]
        if k.endswith('_scale'):
            a,b=int(fields[1]),int(fields[2]);idx='xyz'.index(k[0]);axis_scale[idx]=abs(v[a,idx]-v[b,idx])/float(fields[3])
        elif k=='obj_file': obj=f.parent/fields[1]
        elif k=='vertexboneweights_file':weightfile=f.parent/fields[1]
        elif k=='verts':active=True
        elif k=='material':continue
        elif k=='delete_verts':active=False;delmode=True
        elif active:
            if len(fields)==1:verts.append([int(k),0,0,1,0,0,0,0,0])
            else:verts.append([float(x) for x in fields[:9]])
        elif delmode:
            for match in re.finditer(r"(\d+)(?:\s*-\s*(\d+))?",row):
                start=int(match.group(1));end=int(match.group(2) or start)
                deleted.update(range(start,end+1))
    base,uv,faces=parseobj(obj)
    coeff=np.array(verts);assert len(base)==len(coeff),(obj,len(base),len(coeff))
    vids=coeff[:,:3].astype(int)
    bary=coeff[:,3:6]
    assert np.max(np.abs(bary.sum(axis=1)-1))<.001
    bary/=bary.sum(axis=1)[:,None]
    points=np.einsum('ab,abc->ac',bary,v[vids])+axis_scale*coeff[:,6:9]
    w=rig.weightfile(weightfile,len(points)) if weightfile and weightfile.exists() else normalize(np.einsum('ab,abc->ac',bary,rig.bodyweights[vids]))
    return points,uv,faces,w,deleted
def streams(Vbase,uv,faces,morphs,garment='male_casualsuit05',footwear='shoes01',groom=None):
    v=morph(Vbase,morphs)
    rig=Rig(v); delete=set(); parts=OrderedDict()
    for role,path in [('Tailoring','sys/clothes/'+garment),('Shoes','sys/clothes/'+footwear),('Sclera Iris','sys/eyes/high-poly')]:
        x,t,f,w,removed=fit(path,v,rig)
        if role in ('Tailoring','Shoes'):delete.update(removed)
        if role=='Sclera Iris':
            w[:]=0;w[x[:,0]>0,rig.i['eye.L']]=1;w[x[:,0]<=0,rig.i['eye.R']]=1
        parts[role]=[x,t,f,w]
    if groom is not None:
        from browfit_v2 import replacement
        for part,item in replacement(v,rig,brow=12).items():
            groom[part]=item.pop()
            parts[part]=item
    # Delete fully hidden body surfaces. Never export a separate unclothed body.
    dropped=np.zeros(len(v),bool);dropped[list(delete)]=True
    keep=~np.all(dropped[faces[:,:,0]],axis=1)
    xyz=v[faces[:,:,0]].mean(axis=1)
    keep&=(xyz[:,1]>rig.V[rig.i['neck01'],1]-1.80)|(np.abs(xyz[:,0])>rig.V[rig.i['wrist.L'],0]-.45)
    parts['Face Neck Hands']=[v,uv,faces[keep],rig.bodyweights]
    floor=parts['Shoes'][0][:,1].min()
    h=(v[np.unique(parts['Face Neck Hands'][2][:,:,0]),1].max()-floor)
    off=np.array([0,floor,0])
    scale=1.74/h
    for stream in parts.values():stream[0]=(stream[0]-off)*scale
    rig.V=(rig.V-off)*scale;rig.V[0]=0
    return rig,parts
