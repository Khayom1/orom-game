"""Fit the US S inner high-beam satin wing under each R3 clear cover.
Shape is an interpretation of the 2012 Toyota US brochure, p.3, not OEM CAD.
The baked surface shares the existing reflector metal, never a live emitter.
"""
from pathlib import Path
import numpy as np
from corolla_exterior_finish import unpack, pack, acc, ar, Geometry

# (height, grille-side outside edge X, high-beam-side cut-out X, axial inset).
# This tracks the wedge between the top/bottom of the existing lens and the
# unlit high-beam cup. Preserve the black seal round the unit and a visible
# dark tip rather than extending bright silver to the panel's very edge.
STATIONS=[
 (.571,.524,.530),(.584,.530,.559),(.599,.536,.584),
 (.617,.542,.588),(.640,.552,.577),(.658,.563,.575),
 (.673,.571,.578),(.687,.578,.583),(.700,.586,.593),
 (.711,.600,.603),(.717,.611,.629)]
def apply(path):
 g,b=unpack(path.read_bytes());nodes={n['name']:n for n in g['nodes']}
 mats={m['name']:i for i,m in enumerate(g['materials'])};key='EXT | Faceted halogen reflector aluminum'
 body=g['meshes'][nodes['CorollaBody']['mesh']]
 # Tag a standard glTF mesh extras flag for explicit single application.
 assert not body.get('extras',{}).get('corollaSInnerLampWing')
 S=Geometry()
 for side,sgn in [('L',-1),('R',1)]:
  mesh=g['meshes'][nodes['One molded wraparound clear headlamp lens '+side]['mesh']];p,=mesh['primitives']
  T=ar(g,b,p['attributes']['POSITION'])[ar(g,b,p['indices']).ravel()].astype('float64').reshape(-1,3,3)
  a=T[:,1]-T[:,0];c=T[:,2]-T[:,0];den=a[:,0]*c[:,1]-a[:,1]*c[:,0];ok=np.abs(den)>1.e-13;den[~ok]=1
  def curve(k,u):
   h,l,r=STATIONS[int(k)];x=sgn*(l+(r-l)*u)
   dx=x-T[:,0,0];dy=h-T[:,0,1]
   q=(dx*c[:,1]-dy*c[:,0])/den;t=(a[:,0]*dy-a[:,1]*dx)/den
   valid=ok&(q>=-1e-5)&(t>=-1e-5)&(q+t<=1.00001)
   assert valid.any(),('wing outside source cover',side,k,u)
   z=np.min((T[:,0,2]+q*a[:,2]+t*c[:,2])[valid])
   inset=(.0025,.0062,.0093)[round(u*2)]
   return [x,h,z+inset]
  # A folded leading flange with a broader, recessed reflector face; separate
  # normals across the crease retain the edge even on the distant detail tier.
  for lo,hi in [(0,.5),(.5,1)]:
   S.grid(key,range(len(STATIONS)),[lo,hi],curve,[sgn*.34,.04,-1.])
 for mat,(ps,ns,idx) in S.s.items():
  body['primitives'].append({'attributes':{'POSITION':acc(g,b,np.asarray(ps,'<f4'),'VEC3'),'NORMAL':acc(g,b,np.asarray(ns,'<f4'),'VEC3')},'indices':acc(g,b,np.asarray(idx,'<u2').reshape(-1,1),'SCALAR'),'material':mats[mat],'mode':4})
 body.setdefault('extras',{})['corollaSInnerLampWing']=True
 path.write_bytes(pack(g,b))
if __name__=='__main__':
 import sys
 apply(Path(sys.argv[1]))
