"""Offline reference silhouette and mesh invariants; numpy and zstd."""
import sys, json, math
import numpy as np
from pathlib import Path
r=Path(__file__).resolve().parents[1]
from astra_shell_refit import unpack,read,histories,OUTER,RESTORE
import argparse,subprocess,tempfile
parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--output',required=True,type=Path);parser.add_argument('--keep-glb-dir',type=Path);args=parser.parse_args()
from astra_tyre_bake import enhance
working=tempfile.TemporaryDirectory();scratch=args.keep_glb_dir or Path(working.name);scratch.mkdir(parents=True,exist_ok=True)
for level in (1,2):
    raw=subprocess.check_output(['zstd','-dc',str(r/'prototypes/astra_studio/viewer/models'/f'Astra_lod{level}.glb.zst')]);(scratch/f'base{level}.glb').write_bytes(enhance(raw) if level==1 else raw)
    raw=subprocess.check_output(['zstd','-dc',str(r/'assets/yozgand_fleet'/f'astra_lod{level}.orom')]);(scratch/f'new{level}.glb').write_bytes(raw)
# Calibrated actual side diagram's silhouette, excluding antenna, whose mast is not the height datum.
# Axle centres (139,496), ground 210, per-pixel 2606/357 mm.
stations=[(75,103),(103,96),(140,90),(169,84),(202,72),(230,52),(258,36),(286,25),(320,20),(355,19),(392,20),(425,21),(452,23),(479,31),(501,43),(522,54),(546,65),(563,68),(576,66)]
s=2.606/357.
ref=[(-1.266+(x-139)*s,(210-y)*s) for x,y in stations]
def data(path):
 g,b=unpack(Path(path).read_bytes())
 g0=histories(g);L=[]
 for label,(n,R,t) in g0.items():
  if 'mesh' not in n:continue
  for p in g['meshes'][n['mesh']]['primitives']:
   m=g['materials'][p['material']]['name'];P=np.array(read(g,b,p['attributes']['POSITION']));N=np.array(read(g,b,p['attributes']['NORMAL']));ids=np.array(read(g,b,p['indices'])).reshape(-1,3)
   L.append((label,m,P,N,ids,P@np.array(R).T+t))
 return g,g0,L
out={}
for level in (1,2):
 g0,h0,old=data(scratch/f"base{level}.glb");g1,h1,new=data(scratch/f"new{level}.glb")
 assert g0['nodes']==g1['nodes'] and g0['materials']==g1['materials']
 assert len(old)==len(new)
 tris0=sum(len(p[4]) for p in old);tris1=sum(len(p[4]) for p in new)
 fixed=0;norm_err=0.;degenerate_before=0;degenerate_after=0;edge_compression=1.;edge_expansion=1.;wheel_delta=0.;deltas=[]
 def exterior(L):
  return np.concatenate([P[ids] for n,m,_,_,ids,P in L if n in OUTER or n=='AstraDistance' if m in ('Enamel','Window','EPDM','Graphite','Shadow','Brightwork')])
 for (a,b,p0,n0,i0,w0),(_,__,p1,n1,i1,w1) in zip(old,new):
  if level==1 and a not in OUTER:
   assert np.array_equal(p0,p1) and np.array_equal(n0,n1) and np.array_equal(i0,i1);fixed+=len(p0)
  if level==2 or (b not in RESTORE and not (a in OUTER and b=="Enamel")):
   assert np.array_equal(i0,i1)
   d=np.linalg.norm(w1-w0,axis=1);deltas.extend(d.tolist())
   if level==2:
    near_wheel=((abs(w0[:,2]+1.266)<=.305)|(abs(w0[:,2]-1.340)<=.305)) & (w0[:,1]<=.606) & (abs(w0[:,0])>.63)
    wheel_delta=max(wheel_delta,d[near_wheel].max(initial=0))
   q0=w0[i0];q1=w1[i1];area=lambda p:np.linalg.norm(np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]),axis=1)
   b0=area(q0);b1=area(q1)
   degenerate_before+=sum(b0<1e-10);degenerate_after+=sum(b1<1e-10)
   for k in range(3):
    l0=np.linalg.norm(q0[:,k]-q0[:,(k+1)%3],axis=1)
    l1=np.linalg.norm(q1[:,k]-q1[:,(k+1)%3],axis=1)
    good=l0>1e-5
    if np.any(good):
     ratio=l1[good]/l0[good];edge_compression=min(edge_compression,ratio.min());edge_expansion=max(edge_expansion,ratio.max())
  norm_err=max(norm_err,float(np.max(abs(np.linalg.norm(n1,axis=1)-1))))
 def outline(tri,z):
  vals=[]
  for a,b in zip([0,1,2],[1,2,0]):
   x=tri[:,a];y=tri[:,b];d=y[:,2]-x[:,2];mask=(abs(d)>1e-7)&((x[:,2]-z)*(y[:,2]-z)<=0)
   t=(z-x[mask,2])/d[mask];heights=x[mask,1]+t*(y[mask,1]-x[mask,1]);vals.extend(heights[heights<1.48].tolist())
  return max(vals,default=float('nan'))
 ex0=exterior(old);ex1=exterior(new)
 profile=[]
 for z,y in ref:
  a=outline(ex0,z);b=outline(ex1,z);profile.append([round(x,4) for x in (z,y,a,b)])
 p=np.array(profile);rms=[float(np.sqrt(np.mean((p[:,i]-p[:,1])**2))) for i in (2,3)]
 def bbox(L):
  # actual body skin without mirrors, antenna and wheels
  P=np.concatenate([w for n,m,_,_,_,w in L if n in OUTER or n=='AstraDistance' if m=='Enamel'])
  P=P[(abs(P[:,0])<.89)&(P[:,1]<1.49)]
  return np.round(P.min(0),4).tolist(),np.round(P.max(0),4).tolist()
 metrics={'triangles':[tris0,tris1],'surfaces':len(old),'unchanged_near_vertices':fixed,'normal_unit_error':norm_err,'zero_area':[int(degenerate_before),int(degenerate_after)],'edge_scale':[float(edge_compression),float(edge_expansion)],'far_wheel_vertex_delta_m':float(wheel_delta),'body_extrema':[bbox(old),bbox(new)],'outline_target_rms_m':rms,'side_profile_z_target_before_after_m':profile,'max_deformation_m':max(deltas)}
 out[level]=metrics;print(json.dumps(metrics,indent=2))
args.output.write_text(json.dumps(out,indent=2))
