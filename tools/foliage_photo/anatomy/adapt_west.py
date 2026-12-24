"""Adapt the canonical model to the pre-existing West Orchard stem/crown envelope.
No placement changes, no new materials or collision. Deterministic vertex warp.
"""
import sys,struct,numpy as np,json
from pathlib import Path
D=Path(sys.argv[1]).resolve()/'assets/yozgand_real/anatomical_trees'
variants=[('poplar','west_shelter',10.1,10.30,.20,.12,.268,.15,1.60),
          ('fruit','west_orchard',4.5,6.32,.22,.17,.297,.185,3.35)]
stats=[]
for name,out,h,height,sr0,sr1,tr0,tr1,lim in variants:
 raw=(D/(name+'.bin')).read_bytes();nv,n0,n1=struct.unpack_from('<III',raw)
 arr=np.frombuffer(raw,'<f4',offset=12,count=nv*14).reshape(nv,14).copy()
 p=arr[:,:3].astype(np.float64);n=arr[:,3:6].astype(np.float64)
 upper_max=np.linalg.norm(p[:,[0,2]],axis=-1).max()
 ratio=(lim-.086)/upper_max
 sy=h*.32;ty=2.16
 def warp(p):
  y=p[:,1];t=np.clip((y+.02)/(sy+.02),0,1)
  src_c=np.column_stack([.07+.04*t,.08-.13*t])
  target_c=np.column_stack([.11*t,.13*t])
  r=(tr0+(tr1-tr0)*t)/(sr0+(sr1-sr0)*t)
  localbase=target_c+(p[:,[0,2]]-src_c)*r[:,None]
  fade=np.clip((y-sy)/.48,0,1);fade=fade*fade*(3-2*fade)
  radial=np.clip((np.linalg.norm(p[:,[0,2]]-src_c,axis=-1)-.39)/.31,0,1);radial=radial*radial*(3-2*radial)
  fade=np.maximum(fade,radial)
  crown=p[:,[0,2]]*ratio
  xz=localbase*(1-fade[:,None])+crown*fade[:,None]
  y2=np.where(y<=sy,-.19+((y+.02)/(sy+.02))*(ty+.19),ty+(y-sy)*(height-ty)/(h-sy))
  return np.column_stack([xz[:,0],y2,xz[:,1]])
 q=warp(p)
 eps=0.0001
 J=np.stack([(warp(p+axis*eps)-warp(p-axis*eps))/(2*eps) for axis in np.eye(3)],axis=-1)
 transformed=np.linalg.solve(J.transpose(0,2,1),n[...,None])[...,0]
 transformed/=np.maximum(1e-10,np.linalg.norm(transformed,axis=-1,keepdims=True))
 arr[:,:3]=q;arr[:,3:6]=transformed
 idx0=np.arange(n0,dtype='<i4');idx1=np.arange(n0,nv,dtype='<i4')
 with (D/(out+'.bin')).open('wb') as w:
  w.write(struct.pack('<III',nv,n0,n1));w.write(arr.astype('<f4').tobytes());w.write(idx0.tobytes());w.write(idx1.tobytes())
 record={'name':out,'source':name,'radius_limit':lim,'actual_radius':float(np.linalg.norm(q[:,[0,2]],axis=-1).max()),'source_xz_ratio':float(ratio),'target_height':height,'source_height':h,'high_triangles':n0//3,'medium_triangles':n1//3,'bounds_min':q.min(0).tolist(),'bounds_max':q.max(0).tolist()}
 stats.append(record);print(record)
(D/'west_manifest.json').write_text(json.dumps(stats,indent=2))
