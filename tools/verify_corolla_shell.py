#!/usr/bin/env python3
"""Read-only render payload checks and true outside nearest-surface test of headlining.
Usage: python verify_corolla_shell.py base.glb upgraded.glb [--require-lined]
Near glass need not be baked into other primitives; a mirrored lens still has to face outward.
"""
import json,struct,sys,hashlib
from pathlib import Path
import numpy as np
from corolla_exterior_finish import unpack,ar,GLASS,SMOKE
def label(s):return s.split(' | ')[-1]
def roof_hits(g,b):
 nd={n['name']:n for n in g['nodes']};tri=[];id=[]
 for n in g['nodes']:
  if 'mesh' not in n or n['name'].startswith('Rolling'):continue
  for p in g['meshes'][n['mesh']]['primitives']:
   name=g['materials'][p['material']]['name']
   # Ignore panes, optional exterior smoke trim, and newly-added mesh primitives:
   # attachment positions must not mask a headliner penetrating the original metal shell.
   if name==SMOKE or 'glass' in name.lower() or 'privacy side and rear' in name or (n['name']=='CorollaBody' and len(tri)>12): continue
   T=ar(g,b,p['attributes']['POSITION'])[ar(g,b,p['indices']).ravel()].reshape(-1,3,3)
   tri.append(T);id.extend([name]*len(T))
 T=np.vstack(tri).astype('float64');yz=T[:,:,1:];a=yz[:,1]-yz[:,0];c=yz[:,2]-yz[:,0];den=a[:,0]*c[:,1]-a[:,1]*c[:,0];den[abs(den)<1e-14]=1e23
 count=0;hits=[];total=0
 def cast(z,h,sign):
  d=[h,z]-yz[:,0];u=(d[:,0]*c[:,1]-d[:,1]*c[:,0])/den;v=(a[:,0]*d[:,1]-a[:,1]*d[:,0])/den
  ok=(u>=0)&(v>=0)&(u+v<=1)&(abs(den)<10.0)
  if not ok.any():return ''
  xs=sign*(T[:,0,0]*(1-u-v)+T[:,1,0]*u+T[:,2,0]*v);xs[~ok]=-9;return id[np.argmax(xs)]
 for z,h0 in [(-.59,1.184),(-.22,1.344),(.02,1.373),(.72,1.329),(.95,1.238),(1.08,1.167)]:
  for h in np.arange(h0+.011,h0+.061,.007):
   for sign in [-1,1]:
    name=cast(z,h,sign);total+=1
    if 'Cabin · headliner'==name:count+=1;hits.append([sign,round(float(h),4),z])
 return {'targeted_rays':total,'struck_headliner':count,'witnesses':hits[:7]}
def analyze(old,new):
 G,B=unpack(Path(old).read_bytes());g,b=unpack(Path(new).read_bytes());nodes=lambda j:{n['name']:n for n in j['nodes']};nd=nodes(g);orig=nodes(G);assert set(nd)>=set(orig)
 def geo(j,b,prim):
  return [(k,hashlib.sha256(ar(j,b,a).tobytes()).hexdigest()) for k,a in sorted(prim['attributes'].items())]+[('indices',hashlib.sha256(ar(j,b,prim['indices']).tobytes()).hexdigest())]
 def prim(g,n):return g['meshes'][n['mesh']]['primitives']
 for code in ['FL','FR','RL','RR']:
  name='Wheel'+code;assert np.array_equal(orig[name]['translation'],nd[name]['translation'])
  name='Rolling'+code;assert [geo(G,B,p) for p in prim(G,orig[name])]==[geo(g,b,p) for p in prim(g,nd[name])]
 faces={}
 for side,sign in [('L',-1),('R',1)]:
  for key in ['Protected glass fog lens ','One molded wraparound clear headlamp lens ']:
   n=nd[key+side];p=prim(g,n)[0];P=ar(g,b,p['attributes']['POSITION']);N=ar(g,b,p['attributes']['NORMAL']);I=ar(g,b,p['indices']).ravel().reshape(-1,3)
   avg=np.mean(N,axis=0);f=np.sum(np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]]),axis=0);assert avg[0]*sign>.18 and avg[2]<-.35 and f[0]*sign>0 and f[2]<0,(key,side,avg,f)
   faces[key+side]=np.round(avg,3).tolist()
 near='Front glass L'in nd
 for p in prim(g,nd['CorollaBody']):
  P=ar(g,b,p['attributes']['POSITION']);assert np.isfinite(P).all()
 assert not any('engine' in n.lower() for n in nd)
 if near:
  for name in ['Front glass L','Front glass R','Rear glass L','Rear glass R','Rear backlight']:
   p=prim(g,nd[name])[0];q=g['materials'][p['material']];assert not q['doubleSided'] and q['pbrMetallicRoughness']['baseColorFactor'][3]>=.85
  for name in ['Front glass L','Front glass R','Rear glass L','Rear glass R']:
   side=-1 if name.endswith(' L') else 1;p=prim(g,nd[name])[0]
   P=ar(g,b,p['attributes']['POSITION']);N=ar(g,b,p['attributes']['NORMAL']);I=ar(g,b,p['indices']).ravel().reshape(-1,3);F=np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]])
   assert (F[:,0]*side>=0).all() and (N[:,0]*side>.85).all() and np.max(abs(np.linalg.norm(N,axis=1)-1))<1.e-5
  q=g['materials'][prim(g,nd['Windscreen'])[0]['material']];assert not q['doubleSided'] and q['pbrMetallicRoughness']['baseColorFactor'][3]<.50
 count=lambda j:sum(j['accessors'][p['indices']]['count']//3 for n in j['nodes'] if 'mesh'in n for p in prim(j,n))
 surfaces=lambda j:sum(len(prim(j,n)) for n in j['nodes'] if 'mesh'in n)
 return {'near':near,'triangles_before':count(G),'triangles_after':count(g),'surfaces_before':surfaces(G),'surfaces_after':surfaces(g),'nominal_wheel_pivots_and_rolling_meshes_unchanged':True,'lens_normal_means':faces,'headlining':roof_hits(g,b) if near else None}
if __name__=='__main__':
 report=analyze(*sys.argv[1:3]);print(json.dumps(report,indent=2))
 if '--require-lined' in sys.argv[3:] and report['headlining']:assert report['headlining']['struck_headliner']==0
