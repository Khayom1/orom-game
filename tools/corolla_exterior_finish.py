#!/usr/bin/env python3
"""Reproducible local-space trim and glazing finish for the existing OROM Corolla S R3.
Usage: python3 corolla_exterior_finish.py stock.glb candidate.glb
Consumes one unpacked district GLB tier. Does not rewrite any original vertex buffers or cabin nodes.
The sampled upper seal coordinates below are from the approved R3 master, not a photo texture.
"""
import argparse, copy, json, math, struct
from pathlib import Path
import numpy as np
from math import sin,cos,pi
HEAD='EXT | '
GLASS=HEAD+'Laminated pale blue glass'
WEATHER=HEAD+'EPDM weatherstrip'
SMOKE=HEAD+'Smoked acrylic deflector'
PAINT=HEAD+'Magnetic gray metallic clearcoat'
POLY=HEAD+'Textured black bumper polymer'
TRACKS=[
[(-.916,.9097,.8183),(-.850,.9695,.8039),(-.784,1.0322,.7825),(-.718,1.0818,.7658),(-.652,1.1314,.7488),(-.586,1.1765,.7335),(-.520,1.2166,.7199),(-.454,1.2558,.7067),(-.370,1.2996,.6919),(-.300,1.3235,.6839),(-.234,1.3416,.6779),(-.168,1.3560,.6733),(-.102,1.3649,.6707),(-.036,1.3697,.6697),(.030,1.3730,.6692),(.096,1.3756,.6692)],
[(.190,1.3757,.6707),(.262,1.3745,.6724),(.334,1.3726,.6745),(.405,1.3701,.6769),(.477,1.3643,.6805),(.549,1.3566,.6848),(.620,1.3473,.6898),(.692,1.3360,.6954),(.788,1.3109,.7064),(.860,1.2839,.7174),(.931,1.2536,.7294),(1.003,1.2144,.7449),(1.075,1.1682,.7632),(1.147,1.1193,.7824),(1.218,1.0616,.8035),(1.290,.9791,.8248)]]
def unpack(data):
 mag,ver,total,n,k=struct.unpack_from('<4sIII4s',data)
 assert (mag,ver,total,k)==(b'glTF',2,len(data),b'JSON')
 assert data[24+n:28+n]==b'BIN\x00'
 return json.loads(data[20:20+n]),bytearray(data[28+n:])
def pack(g,b):
 b.extend(bytes((-len(b))%4));g['buffers']=[{'byteLength':len(b)}]
 j=json.dumps(g,separators=(',',':'),ensure_ascii=True).encode();j+=b' '*((-len(j))%4)
 return struct.pack('<4sIII4s',b'glTF',2,28+len(j)+len(b),len(j),b'JSON')+j+struct.pack('<I4s',len(b),b'BIN\x00')+b
def ar(g,b,i):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];w={'SCALAR':1,'VEC3':3,'VEC2':2,'VEC4':4}[a['type']];dtype={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']]
 assert not v.get('byteStride')
 return np.frombuffer(b,dtype,count=a['count']*w,offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,w)
def acc(g,b,a,kind):
 a=np.ascontiguousarray(a);b.extend(bytes((-len(b))%4));offset=len(b);b.extend(a.tobytes())
 g['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':a.nbytes,'target':34963 if kind=='SCALAR' else 34962})
 row={'bufferView':len(g['bufferViews'])-1,'componentType':5126 if a.dtype.kind=='f' else (5125 if a.itemsize==4 else 5123),'count':len(a),'type':kind}
 if kind=='VEC3':row.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
 g['accessors'].append(row);return len(g['accessors'])-1
class Geometry:
 def __init__(self):self.s={}
 def grid(self,key,avec,bvec,fn,out):
  n=len(avec);P=np.array([fn(a,c) for c in bvec for a in avec],dtype=float)
  I=np.array([[j*n+i,j*n+i+1,(j+1)*n+i+1] if k==0 else [j*n+i,(j+1)*n+i+1,(j+1)*n+i] for j in range(len(bvec)-1) for i in range(n-1) for k in (0,1)],int)
  cross=np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]]);ok=np.linalg.norm(cross,axis=1)>1e-10;I=I[ok];cross=cross[ok]
  if np.sum(cross,axis=0)@out<0:cross*=-1;I=I[:,::-1]
  N=np.zeros_like(P)
  for k in range(3):np.add.at(N,I[:,k],cross)
  L=np.linalg.norm(N,axis=1);N/=np.maximum(1e-10,L[:,None]);N[L<1e-10]=out/np.linalg.norm(out)
  ps,ns,ts=self.s.setdefault(key,([],[],[]));ts.extend(I+len(ps));ps.extend(P);ns.extend(N)
def model(near):
 S=Geometry()
 for sign in [-1,1]:
  # Upper smoke visors follow each opening individually; no beam or bar
  # bridges the B-pillar/door joint. Separate shadow underneath the rolled lip.
  for pane,(z0,z1) in enumerate([(-.826,.092),(.194,.934)]):
   table=np.array(TRACKS[pane])
   def visor(t,v):
    z=z0+(z1-z0)*t;cx=np.interp(z,table[:,0],table[:,2]);h=np.interp(z,table[:,0],table[:,1])
    edge=math.sin(pi*t)**.68
    drop=(.009+.030*edge)*v
    return [sign*(cx+.009+.004*(1-v)+.017*edge*sin(min(1,v)*pi*.68)+.36*drop),h+.012-drop,z]
   steps=np.linspace(0,1,31 if near else 12)
   S.grid(SMOKE,steps,[0,.18,.48,.78,1],visor,np.array([sign,.22,0]))
   if near:
    S.grid(WEATHER,steps,[0,1],lambda t,v:np.array(visor(t,1))+[-sign*.0038*v,.0017*v,0],[sign,-.7,0])
  # The fixed triangular rear glass is separated by a narrow vertical guide.
  # Sample the local R3 pane cross-section, tapering into the seals at both ends.
  def divider(t,u):
   z=.996-.035*t+.0052*u; y=.978+.245*t
   x=.820-.343*(y-.978)+.001*sin(pi*t)
   return [sign*(x+.004+.0016*(1-u*u)),y,z]
  S.grid(WEATHER,[-1,-.52,.52,1],np.linspace(0,1,12 if near else 5),lambda u,t:divider(t,u),[sign,.06,0])
  # S-grade rear wheel stone guards; tapered, thermoplastic, aft of both tyres.
  # Baseline's inner splash plate is entirely inboard and is preserved.
  def guard(t,u):
   height=.143+.164*t+.010*u*(1-t);span=(.140+.035*t)
   x=.855+.010*t-span*u-.014*(1-t)**2
   z=1.661+.051*(1-t)**1.18+.019*u+.014*u*(1-u)
   return [sign*x,height,z]
  hu=np.linspace(0,1,8 if near else 5)
  S.grid(POLY,hu,[0,.18,.52,.83,1],lambda u,t:guard(t,u),[0,0,1])
  S.grid(POLY,hu,[0,1],lambda u,v:np.array(guard(0,u))+[0,.002*v,-.008*v],[0,-1,0])
  S.grid(POLY,np.linspace(0,1,7),[0,1],lambda t,v:np.array(guard(t,0))+[-sign*.002*v,0,-.012*v],[sign,0,0])
 return S
def apply(g,b):
 nodes={n['name']:n for n in g['nodes']};mats={m['name']:j for j,m in enumerate(g['materials'])};near='Front glass L' in nodes
 assert 'CorollaBody' in nodes and all('Wheel'+k in nodes for k in ['FL','FR','RL','RR']) and GLASS in mats
 assert SMOKE not in mats,'refuse double application'
 def add_mat(name,pbr,ds=True):
  g['materials'].append({'name':name,'doubleSided':ds,'pbrMetallicRoughness':pbr})
  mats[name]=len(g['materials'])-1;return mats[name]
 # Slim upper rain strips visible in the supplied side views: a distinct
 # smoked molded part rather than coating the entire roof frame black.
 add_mat(SMOKE,{'baseColorFactor':[.022,.027,.034,1],'metallicFactor':.15,'roughnessFactor':.245})
 def glass(mat,rgb,a,metal,rough):
  q=mat['pbrMetallicRoughness'];q.update(baseColorFactor=rgb+[a],metallicFactor=metal,roughnessFactor=rough)
  mat['alphaMode']='BLEND' if a<1 else 'OPAQUE'
 if near:
  pane=copy.deepcopy(g['materials'][mats[GLASS]]);pane['name']=HEAD+'Graphite privacy side and rear';glass(pane,[.023,.033,.045],.885,.16,.16)
  pane['doubleSided']=False;g['materials'].append(pane)
  for name in ['Front glass L','Front glass R','Rear glass L','Rear glass R','Rear backlight']:
   for p in g['meshes'][nodes[name]['mesh']]['primitives']:
    assert p['material']==mats[GLASS];p['material']=len(g['materials'])-1
  # The stock exported side panes have coincident edge vertices whose normals
  # point straight up or back into the car. On glossy tint this draws a bright
  # slash across the rear door. Keep all original points and fit smooth normals
  # to the measured curved pane x(y,z), not normals from isolated tiny caps.
  for name in ['Front glass L','Front glass R','Rear glass L','Rear glass R']:
   side=-1 if name.endswith(' L') else 1;pm=g['meshes'][nodes[name]['mesh']]['primitives'][0]
   P=ar(g,b,pm['attributes']['POSITION']).copy().astype('float64')
   I=ar(g,b,pm['indices']).copy().reshape(-1,3)
   Y=P[:,1]-1.15;Z=P[:,2]-(0.74 if name.startswith('Rear') else -.40)
   def basis(y,z):return np.column_stack([1+y*0,y,z,y*y,y*z,z*z])
   D=basis(Y,Z);A=np.linalg.lstsq(D,np.abs(P[:,0]),rcond=None)[0]
   assert np.sqrt(np.mean((D@A-np.abs(P[:,0]))**2)) < .006
   N=np.column_stack([Y*0+side,-(A[1]+2*A[3]*Y+A[4]*Z),-(A[2]+A[4]*Y+2*A[5]*Z)])
   N/=np.linalg.norm(N,axis=1)[:,None]
   F=np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]])
   flip=F[:,0]*side<0;I[flip]=I[flip][:,[0,2,1]]
   pm['attributes']['NORMAL']=acc(g,b,N.astype('<f4'),'VEC3')
   if flip.any():pm['indices']=acc(g,b,I.reshape(-1,1),'SCALAR')
  wind=g['materials'][mats[GLASS]];glass(wind,[.115,.144,.153],.39,.12,.12);wind['doubleSided']=False
 else:
  glass(g['materials'][mats[GLASS]],[.027,.036,.045],1,.16,.17)
 # On BOTH tiers the stock right fog pane winding/normals were mirrored
 # inward, facing the opposite direction from the left fixture. Correct
 # winding and normals together while preserving node name and positions.
 fnd=nodes['Protected glass fog lens R'];pm=g['meshes'][fnd['mesh']]['primitives'][0]
 N=ar(g,b,pm['attributes']['NORMAL']).copy();I=ar(g,b,pm['indices']).copy().reshape(-1,3);flipped=False
 if N.mean(0)[2]>.2:
  pm['attributes']['NORMAL']=acc(g,b,(-N).astype('<f4'),'VEC3');pm['indices']=acc(g,b,I[:,[0,2,1]].copy().reshape(-1,1),'SCALAR');flipped=True
 finish=model(near);body=g['meshes'][nodes['CorollaBody']['mesh']]
 for material,(ps,ns,idx) in finish.s.items():
  P=np.asarray(ps,'<f4');N=np.asarray(ns,'<f4');I=np.asarray(idx,'<u2').reshape(-1,1)
  assert np.max(abs(np.linalg.norm(N,axis=1)-1))<1.e-5
  body['primitives'].append({'attributes':{'POSITION':acc(g,b,P,'VEC3'),'NORMAL':acc(g,b,N,'VEC3')},'indices':acc(g,b,I,'SCALAR'),'material':mats[material],'mode':4})
 return {'tier':1 if near else 2,'added_triangles':sum(len(x[2]) for x in finish.s.values()),'added_draw_surfaces':len(finish.s),'corrected_right_fog_orientation':flipped}
def run(inp,out):
 g,b=unpack(inp.read_bytes());r=apply(g,b);out.write_bytes(pack(g,b));return r
if __name__=='__main__':
 c=argparse.ArgumentParser();c.add_argument('input',type=Path);c.add_argument('output',type=Path);a=c.parse_args();print(json.dumps(run(a.input,a.output),sort_keys=True))
