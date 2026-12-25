"""Bake crossed same-source, trimmed large-distance views, including real flowers."""
import numpy as np,ctypes as ct,sys,json
from PIL import Image
from scipy.ndimage import distance_transform_edt
from pathlib import Path
o=Path(sys.argv[1]);lib=ct.CDLL(str(o.resolve()/'portraits.so'));d=np.load(o/'specimen.npz')
src=np.asarray(Image.open(o/'leaf.webp').convert('RGBA'));a=[np.ascontiguousarray(d[k]) for k in ['p','n','uv','i']]
N=1024;r=round(float(abs(a[0][:,[0,2]]).max())+.03,3);H=1.10;por=[];bounds=[]
for axis in [0,1]:
 img=np.zeros((N,N,4),dtype='u1');z=np.zeros((N,N),dtype='f4')
 lib.bake(*[ct.c_void_p(x.ctypes.data) for x in a],ct.c_int(len(a[-1])),ct.c_void_p(src.ctypes.data),ct.c_int(src.shape[1]),ct.c_int(src.shape[0]),ct.c_void_p(img.ctypes.data),ct.c_void_p(z.ctypes.data),ct.c_int(N),ct.c_int(axis),ct.c_float(r),ct.c_float(H))
 im=Image.fromarray(img).resize((256,256),Image.Resampling.LANCZOS);im=np.array(im)
 good=im[:,:,3]>10
 yy,xx=distance_transform_edt(~good,return_distances=False,return_indices=True)
 im[:,:,:3]=im[yy,xx,:3]
 por.append(im); ymin,xmin=np.min(np.argwhere(good),axis=0);ymax,xmax=np.max(np.argwhere(good),axis=0);bounds.append([max(0,int(xmin)-2),max(0,int(ymin)-2),min(256,int(xmax)+3),min(256,int(ymax)+3)])
Image.fromarray(np.concatenate(por,axis=1)).save(o/'far.webp',lossless=True)
(o/'bounds.json').write_text(json.dumps(dict(r=r,H=H,rect=bounds)))
