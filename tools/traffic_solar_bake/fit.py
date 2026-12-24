import numpy as np, json
from pathlib import Path
import os
from scipy.spatial import ConvexHull
d=Path(os.environ['OROM_BAKE_DIR']);out={}
for f in sorted(d.glob('*.tri')):
 tri=np.fromfile(f,dtype='<f4').reshape(-1,3,3); ws=json.loads(f.with_suffix('.json').read_text())
 zlo,zhi=tri[:,:,2].min(),tri[:,:,2].max()
 A=14; F=[]; V=[]; rings=[]
 def band(vs,rings,axis):
  N=len(rings[0]);base=len(V)
  for row in rings:V.extend(row)
  for k in range(len(rings)-1):
   for i in range(N):
    j=(i+1)%N;a=base+k*N+i;b=base+k*N+j;c=b+N;e=a+N
    F.extend(([a,b,c],[a,c,e]))
  for k in [0,len(rings)-1]:
   for i in range(1,N-1):F.append([base+k*N,base+k*N+i,base+k*N+i+1])
 for frac in [.003,.03,.08,.15,.22,.28,.35,.43,.51,.61,.69,.77,.84,.90,.96,.997]:
  z=zlo+(zhi-zlo)*frac;segments=[]
  for edge in [(0,1),(1,2),(2,0)]:
   p,q=tri[:,edge[0]],tri[:,edge[1]]; mask=(p[:,2]<=z)!=(q[:,2]<=z)
   p,q=p[mask],q[mask];t=(z-p[:,2])/(q[:,2]-p[:,2]);segments.append(p[:,:2]+(q[:,:2]-p[:,:2])*t[:,None])
  xy=np.concatenate(segments);H=ConvexHull(xy);cen=(xy[H.vertices].min(axis=0)+xy[H.vertices].max(axis=0))/2
  eq=H.equations; ring=[]
  for ang in np.linspace(0,2*np.pi,A,endpoint=False):
   u=np.array([np.cos(ang),np.sin(ang)]);den=eq[:,:2]@u;mask=den>1e-7
   picks=xy[H.vertices]; score=(picks-cen)@u; hit=picks[score.argmax()]; pt=cen+(hit-cen)*.974
   ring.append([*pt,z])
  rings.append(ring)
 band(None,rings,2)
 for w in ws:
  x,y,z,X,Y,Z=w;ring=[]
  for face in [0,1]:
   pts=[]
   for ang in np.linspace(0,2*np.pi,10,endpoint=False):
    pts.append([x+X*(.11 if face==0 else .89),y+Y*.5*(1+.99*np.sin(ang)),z+Z*.5*(1+.99*np.cos(ang))])
   ring.append(pts)
  band(None,ring,0)
 # Wind each triangle clockwise as Godot expects. Use numerical centre per
 # body/wheel component; for body rings with taper, orient by radial position.
 vs=np.asarray(V); fs=np.asarray(F)
 counts=[len(rings)*A]+[20]*len(ws);p0=0
 for count in counts:
  fi=np.where((fs[:,0]>=p0)&(fs[:,0]<p0+count))[0];ts=vs[fs[fi]]
  normals=np.cross(ts[:,1]-ts[:,0],ts[:,2]-ts[:,0]);mid=ts.mean(axis=1)
  centre=vs[p0:p0+count].mean(axis=0)
  idx=fi[(normals*(mid-centre)).sum(axis=1)>0]
  fs[idx]=fs[idx][:,[0,2,1]];p0+=count
 sig=np.linalg.norm(np.cross(vs[fs[:,1]]-vs[fs[:,0]],vs[fs[:,2]]-vs[fs[:,0]]),axis=1); fs=fs[sig>.000001]
 out[f.stem]=[np.rint(vs*1000.).astype(int).tolist(),fs.flatten().tolist()]
 print(f.stem,len(tri),len(vs),len(fs))
(d/'hulls.json').write_text(json.dumps(out,separators=(',',':')))
