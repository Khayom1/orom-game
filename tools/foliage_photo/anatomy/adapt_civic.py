"""Same graphic tree source adapted inside old civic AABBs and curved lower stem."""
import struct,numpy as np,json,sys
from pathlib import Path
D=Path(sys.argv[1]).resolve()/'assets/yozgand_real/anatomical_trees'
raw=(D/'fruit.bin').read_bytes();nv,n0,n1=struct.unpack_from('<III',raw)
arr=np.frombuffer(raw,'<f4',offset=12,count=nv*14).reshape(nv,14).copy()
p=arr[:,:3].astype(float);n=arr[:,3:6].astype(float)
sy=4.5*.32;ty=5.32*.338;h=6.22
def warp(p):
 y=p[:,1];t=np.clip((y+.02)/(sy+.02),0,1)
 y2=np.where(y<=sy,-.062+(y+.02)/(sy+.02)*(ty+.062),ty+(y-sy)*(h-ty)/(4.5-sy))
 rt=np.clip(y2/5.32,0,1)
 center=np.column_stack([.15*np.sin(4.5*rt)+.14*rt*rt,.05*np.cos(5.2*rt)-.24*rt*rt])
 source=np.column_stack([.07+.04*t,.08-.13*t])
 ratio=(.25+(.174-.25)*t)/(.22+(.17-.22)*t)
 low=center+(p[:,[0,2]]-source)*ratio[:,None]
 outer=p[:,[0,2]]*[.91,.77]
 fade=np.clip((y-sy)/.43,0,1);fade=fade*fade*(3-2*fade)
 radial=np.clip((np.linalg.norm(p[:,[0,2]]-source,axis=-1)-.38)/.32,0,1);radial=radial*radial*(3-2*radial)
 fade=np.maximum(fade,radial)
 q=low*(1-fade[:,None])+outer*fade[:,None]
 return np.column_stack([q[:,0],y2,q[:,1]])
q=warp(p);eps=.0001
J=np.stack([(warp(p+d*eps)-warp(p-d*eps))/(2*eps) for d in np.eye(3)],axis=-1)
new_n=np.linalg.solve(J.transpose(0,2,1),n[...,None])[...,0]
new_n/=np.maximum(1e-10,np.linalg.norm(new_n,axis=-1,keepdims=True))
arr[:,:3]=q;arr[:,3:6]=new_n
with (D/'civic.bin').open('wb') as w:
 w.write(struct.pack('<III',nv,n0,n1));w.write(arr.astype('<f4').tobytes());w.write(np.arange(n0,dtype='<i4').tobytes());w.write(np.arange(n0,nv,dtype='<i4').tobytes())
print("civic bounds",q.min(0),q.max(0),n0//3,n1//3)
