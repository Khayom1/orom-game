"""Regenerate far meshes only; don't touch the hero's face or its 24-joint rig."""
import json
import subprocess
from pathlib import Path
import numpy as np

def reduce_mesh(name,vi,ti,x,n,t,w,indices,level):
    if level not in (1,2):raise ValueError('LOD')
    ratio={1:{'Tailoring':2450,'Shoes':830,'Sclera Iris':370,'Face Neck Hands':4500},
           2:{'Tailoring':1570,'Shoes':650,'Sclera Iris':220,'Face Neck Hands':2550}}
    target=ratio[level].get(name)
    i=indices.reshape(-1)
    if not target or len(i)//3<=target:return i
    pos=x[vi];uv=t[ti]
    a=np.column_stack((n,uv,w[vi]))
    lock=np.zeros(len(vi),np.uint8)
    if name=='Shoes':
        lock[pos[:,1]<.0006]=1
    if name=='Face Neck Hands':
        # Keep the native hm08 wet line of each eyelid at mid-range.
        if level==1:
            lock[(vi<75)|((vi>=6784)&(vi<6859))]=1
        lock[pos[:,1]>=1.737]=1
    params=dict(vertices=pos.ravel().tolist(),triangles=i.tolist(),attr=a.ravel().tolist(),
                keep=lock.tolist(),count=target,level=level)
    result=json.loads(subprocess.run(['node',str(Path(__file__).with_name('lod.mjs'))],
        input=json.dumps(params,separators=(',',':')),text=True,capture_output=True,check=True).stdout)
    new=np.asarray(result['triangles'],int)
    if not (0<new.size<=i.size and new.min()>=0 and new.max()<len(vi)):raise ValueError('invalid LOD')
    print(name,'lod',level,len(i)//3,'->',len(new)//3,'combined error',result['error'])
    return new
