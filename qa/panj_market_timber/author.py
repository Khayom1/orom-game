"""OROM market: lift only the baked stain/shade of existing rear timber slats."""
import json, struct, pathlib, sys, hashlib
import numpy as np
src,dst=map(pathlib.Path,sys.argv[1:3])
b=src.read_bytes();e=bytearray(b)
jlen=struct.unpack_from('<I',b,12)[0];j=json.loads(b[20:20+jlen]);off=28+jlen
attrs=j['meshes'][0]['primitives'][0]['attributes']
def acc(name,typ,cols):
 a=j['accessors'][attrs[name]];v=j['bufferViews'][a['bufferView']]
 start=off+v.get('byteOffset',0)+a.get('byteOffset',0)
 return np.frombuffer(b,dtype=typ,count=a['count']*cols,offset=start).reshape(-1,cols),start
p,_=acc('POSITION','<f4',3)
n,_=acc('NORMAL','<f4',3)
t,_=acc('TEXCOORD_0','<u2',2)
c,start=acc('COLOR_0','u1',4)
u=t.astype(np.float64)*(2048./65535)
def smooth(x):
 x=np.clip(x,0,1);return x*x*(3-2*x)
def ramp(x,a,b): return smooth((x-a)/(b-a))
wood=(u[:,0]>=1032)&(u[:,0]<=2040)&(u[:,1]>=7)&(u[:,1]<=250)
# Slats and the contiguous backing only; exclude bread counters, woven faces,
# roof beams, freestanding poles, price labels and painted/current trim.
y=p[:,1]; dz=np.abs(np.abs(p[:,2])-4.0)
weight=(wood*(1-ramp(dz,.195,.218))*ramp(np.abs(p[:,0]),2.24,2.38)*
        (1-ramp(np.abs(p[:,0]),9.59,9.73))*ramp(np.abs(n[:,2]),.34,.70)*
        ramp(y,.81,.95)*(1-ramp(y,2.53,2.68)))
Y=c[:,:3]@np.array([.2126,.7152,.0722])
# Lift the darkest baked contact tint at the foot without removing the stronger
# shadow gradient or changing hue; brighter wood gets a smaller adjustment.
gain=1.+weight*(.42 + .23*(1-ramp(y,.99,2.50)) - .16*ramp(Y,57,112))
next_c=c.copy()
next_c[:,:3]=np.rint(c[:,:3]*gain[:,None]).clip(0,255).astype(np.uint8)
assert np.all(next_c[~wood]==c[~wood])
assert np.array_equal(next_c[:,3],c[:,3])
touched=np.any(next_c!=c,axis=1)
assert 300<touched.sum()<1500
e[start:start+c.nbytes]=next_c.tobytes()
assert len(e)==len(b) and e[:start]==b[:start] and e[start+c.nbytes:]==b[start+c.nbytes:]
dst.write_bytes(e)
print(json.dumps({"changed_vertex_tints":int(touched.sum()),"total_vertices":len(c),"source_bytes":len(b),"revised_bytes":len(e),"editable_buffer_only":"COLOR_0","position_limits":[p[touched].min(axis=0).tolist(),p[touched].max(axis=0).tolist()],"source_sha256":hashlib.sha256(b).hexdigest(),"revised_sha256":hashlib.sha256(e).hexdigest(),"max_tint_gain":float(gain.max()),"outside_wood_tints_changed":0,"texture_bytes_changed":0},indent=2))
