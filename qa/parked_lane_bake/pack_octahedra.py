"""Bake two 6-face views of the live district into independent, padded octahedral environment islands."""
from PIL import Image
import numpy as np,sys, pathlib
root=pathlib.Path(sys.argv[1]);out=pathlib.Path(sys.argv[2])
D=np.array([[1,0,0],[-1,0,0],[0,1,0],[0,-1,0],[0,0,1],[0,0,-1]])
U=np.array([[0,1,0],[0,1,0],[0,0,-1],[0,0,1],[0,1,0],[0,1,0]])
n=128; pad=2
y,x=(np.indices((n,n))+.5)/n*2-1
px=x.copy();py=1-abs(x)-abs(y);pz=y.copy()
fold=py<0
px[fold]=np.sign(x[fold])*(1-abs(y[fold]));pz[fold]=np.sign(y[fold])*(1-abs(x[fold]))
directions=np.stack([px,py,pz],axis=-1);major=np.argmax(directions@D.T,axis=-1)
probes=[]
for j in range(2):
 data=np.zeros((n,n,3),np.uint8)
 for k in range(6):
  mask=major==k;ray=directions[mask];f=D[k];up=U[k];right=np.cross(f,up)
  uv=ray@np.stack([right,-up]).T/((ray@f)[:,None])*.5+.5
  image=np.asarray(Image.open(root/f'{j}-{k}.png').convert('RGB'));h,w=image.shape[:2]
  assert w==h, f'not square {w}x{h}'
  coord=np.clip(uv*[w,h]-.5,[0,0],[w-1.00001,h-1.00001])
  a=coord.astype('int');sx,sy=(coord-a).T;u,v=a.T
  data[mask]=np.clip((image[v,u]*(1-sx[:,None])+image[v,u+1]*sx[:,None])*(1-sy[:,None])+(image[v+1,u]*(1-sx[:,None])+image[v+1,u+1]*sx[:,None])*sy[:,None],0,255).round()
 # Opposite half of each octahedral edge meets the same direction folded back.
 padded=np.pad(data,((pad,pad),(pad,pad),(0,0)),mode='edge')
 padded[:pad,pad:-pad]=data[:pad,::-1][::-1]
 padded[-pad:,pad:-pad]=data[-pad:,::-1][::-1]
 padded[pad:-pad,:pad]=data[::-1,:pad][:,::-1]
 padded[pad:-pad,-pad:]=data[::-1,-pad:][:,::-1]
 probes.append(padded)
Image.fromarray(np.concatenate(probes,axis=1)).save(out)
