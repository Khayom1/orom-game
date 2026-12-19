"""Build H05's upper timber floor and two woven bedcovers, retaining authored room geometry."""
import json,struct,io,numpy as np,math,sys,hashlib
from PIL import Image
from pathlib import Path
if len(sys.argv) != 3:
    raise SystemExit("usage: build_h124_upper_rooms.py ORIGINAL.glb OUTPUT.glb")
source,target=map(Path,sys.argv[1:3]);raw=source.read_bytes()
if hashlib.sha256(raw).hexdigest() != "99df0923cd91d1e3fb760a950a5c5c39d58211fb94cf6a08334c4aa46f8a223f":
    raise SystemExit("Expected pre-change H05 from review/058-android-phone; refusing to alter other art")
l=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+l]);b=raw[28+l:];views=[b[v.get('byteOffset',0):v.get('byteOffset',0)+v['byteLength']] for v in j['bufferViews']]
def arr(i):
 a=j['accessors'][i];t={5121:'u1',5123:'<u2',5126:'<f4',5125:'<u4'}[a['componentType']];return np.frombuffer(views[a['bufferView']],t).copy().reshape(a['count'],-1)
def write(i,A):
 a=j['accessors'][i];views[a['bufferView']]=A.tobytes();a['count']=len(A)
 if 'min' in a:a['min']=A.min(0).tolist();a['max']=A.max(0).tolist()
def addarr(i,A):
 a=j['accessors'][i].copy();v=j['bufferViews'][a['bufferView']].copy();a['bufferView']=len(views);views.append(b'');j['bufferViews'].append(v);idx=len(j['accessors']);j['accessors'].append(a);write(idx,A);return idx
def png(a,size):
 im=Image.fromarray(np.uint8(np.clip(a,0,255))).resize(size, Image.Resampling.LANCZOS).quantize(colors=28,dither=Image.Dither.NONE);s=io.BytesIO();im.save(s,format='PNG',optimize=True);return s.getvalue()
# 2.4 x 1.12 metre repeating staggered boards, nonlinear growth rings and subtle wear, all hand-authored.
yy,xx=np.mgrid[:112,:240];u=xx/240;v=yy/112;row=yy//16;v0=yy%16
seg=(xx+np.array([18,107,54,211,151,75,184])[row])%240;seed=row/7
phase=2*np.pi*(v0/16*2.6+.22*np.sin(2*np.pi*u+row*.6)+.27*np.sin(4*np.pi*u+row))
grain=3*np.cos(phase)+2*np.cos(phase*3)+2*np.cos(phase*7)+1.5*np.sin(2*np.pi*(u*3+v*49))
grain+=np.array([2,-7,5,-4,3,-1,5])[row];grain-=np.where(v0==0,40,np.where(v0==1,13,0));grain-=np.where(seg==0,34,np.where(seg==1,8,0))
for x,y in [(34,40),(161,75),(107,100)]:
 dx=(xx-x)/21;dy=(yy-y)/4.2;r=np.sqrt(dx*dx+dy*dy);grain-=np.exp(-r*r)* (8+5*np.cos(14*r))
floor=png(np.stack((197+grain,157+.82*grain,111+.65*grain),2),(144,70))
# Muted handwoven lozenges and narrow end stripes. Edge-to-edge U/V per cover, not a world-space checker.
yy,xx=np.mgrid[:128,:96];x=xx/95;y=yy/127;fade=.88+.09*np.cos(2*np.pi*(x*2+.6*y))+.022*np.cos(2*np.pi*(y*47+x*.5));base=np.stack((128+4*np.sin(6*y),166+4*np.cos(9*x),154+0*x),2)
for center in [.10,.18,.82,.90]:
 base[abs(y-center)<.014]=[216,176,103];base[abs(y-center-.021)<.006]=[118,75,49]
dx=np.abs(((x*5+.5)%1)-.5);dy=np.abs(((y*7+.5)%1)-.5)
base[(dx+dy<.28)&(dx+dy>.19)&(y>.23)&(y<.77)]=[208,197,155]
base[(dx+dy<.10)&(y>.23)&(y<.77)]=[187,131,74]
sel=(x<.045)|(x>.955);base[sel]*=.74
rug=png(base*fade[:,:,None],(64,80))
# Images 3..6 are byte-identical. Reuse the first, retain original IDs as names for unaffected later images.
assert len(set(views[i] for i in [3,4,5,6]))==1
for i in (4,5,6):j['materials'][i]['pbrMetallicRoughness']['baseColorTexture']['index']=3
# New material is split from existing floor surface only; no new shell faces.
ma={'name':'H05_floorboards','doubleSided':True,'pbrMetallicRoughness':{'baseColorTexture':{'index':4},'metallicFactor':0,'roughnessFactor':.80}};j['materials'].append(ma);views[4]=floor
# Separate quilt from existing rug tile; preserve rugs elsewhere, no new polys.
j['materials'].append({'name':'H05_pupil_cover','doubleSided':True,'pbrMetallicRoughness':{'baseColorTexture':{'index':5},'metallicFactor':0,'roughnessFactor':.97}});views[5]=rug
def split(m,p,facefilter,newmat,setup):
 oldi=p['indices'];a=p['attributes'];pos=arr(a['POSITION']);normal=arr(a['NORMAL']);I=arr(oldi).reshape(-1,3);keep=facefilter(pos[I],normal[I])
 ids,ij=np.unique(I[keep].ravel(),return_inverse=True)
 attrs={k:arr(v)[ids].copy() for k,v in a.items()};setup(attrs);nidx=addarr(oldi,ij.reshape(-1,1).astype(I.dtype));nattrs={k:addarr(a[k],A) for k,A in attrs.items()}
 # Prune source triangles, unused vertices (so imported bounds and unpacked mesh cost remain accurate).
 rest,inverse=np.unique(I[~keep].ravel(),return_inverse=True)
 for k,v in a.items():write(v,arr(v)[rest])
 write(oldi,inverse.reshape(-1,1).astype(I.dtype));m['primitives'].append({'material':newmat,'indices':nidx,'attributes':nattrs});return int(keep.sum())
def F(t,n):return (np.abs(t[:,:,1]-3.18).max(1)<.001)&(n[:,:,1].min(1)>.97)&(t[:,:,2].mean(1)>-5.3)
def floor_uv(a):
 p=a['POSITION'];a['TEXCOORD_0'][:]=p[:,[0,2]]/[2.4,1.12];a['COLOR_0'][:]=[151,114,83,255]
def R(t,n):return (t[:,:,1].min(1)>3.75)&(t[:,:,1].max(1)<3.86)&(t[:,:,2].min(1)>2.8)&(np.abs(t[:,:,0]).min(1)>3.7)
def rug_uv(a):
 pos=a['POSITION'];uv=a['TEXCOORD_0'];col=a['COLOR_0']
 for k in [pos[:,0]<0,pos[:,0]>0]:
  v=pos[k][:,[0,2]];uv[k]=(v-v.min(0))/(v.max(0)-v.min(0));col[k]=[155,188,191,255] if pos[k][0,0]<0 else [221,159,114,255]
for mi,mat,fn,new,setup in [(0,10,F,11,floor_uv),(1,8,R,12,rug_uv)]:
 m=j['meshes'][mi];p=next(p for p in m['primitives'] if p['material']==mat);print('moved original tris',split(m,p,fn,new,setup))
# Old orange surface bars on quilts interrupt the woven hems; blend as stitched bindings rather than orange plastic.
p=next(p for p in j['meshes'][1]['primitives'] if p['material']==1);a=p['attributes'];pos=arr(a['POSITION']);c=arr(a['COLOR_0']);mask=(pos[:,1]>3.837)&(pos[:,1]<3.855)&(np.abs(pos[:,0])>3.76)&(pos[:,2]<3.5)&(pos[:,2]>2.9); c[mask]=[172,149,106,255];write(a['COLOR_0'],c)
# On the indoor furnishings preserve hue and relative values while lifting dark timber grain.
p=next(p for p in j['meshes'][1]['primitives'] if p['material']==10);a=p['attributes'];pos=arr(a['POSITION']);c=arr(a['COLOR_0']);mask=(pos[:,1]>3.1)&(pos[:,2]>1.0)&(np.abs(pos[:,0])>1.0)&(c[:,0]<110);c[mask,:3]=np.minimum(245,c[mask,:3]*np.array([1.12,1.32,1.60])+np.array([17,19,20])).astype('uint8');write(a['COLOR_0'],c)
# Remove unreachable input texture 6 and buffer view, maintain stable extracted names.
for m in j['materials']:
 a=m['pbrMetallicRoughness']['baseColorTexture'];assert a['index']!=6
 if a['index']>6:a['index']-=1
for k in ['images','textures']:del j[k][6]
for i,(im,tx) in enumerate(zip(j['images'],j['textures'])):
 old=i if i<6 else i+1;tx['source']=i;im['name']=str(old)
 if i>=6:im['bufferView']-=1
del views[6];del j['bufferViews'][6]
for a in j['accessors']:
 assert a['bufferView']>6;a['bufferView']-=1
out=bytearray()
for v,data in zip(j['bufferViews'],views):
 out+=bytes(-len(out)%4);v['byteOffset']=len(out);v['byteLength']=len(data);out.extend(data)
out+=bytes(-len(out)%4);j['buffers'][0]['byteLength']=len(out)
raw_json=json.dumps(j,separators=(',',':')).encode();raw_json+=b' '*(-len(raw_json)%4);target.write_bytes(struct.pack('<III',0x46546c67,2,28+len(raw_json)+len(out))+struct.pack('<II',len(raw_json),0x4e4f534a)+raw_json+struct.pack('<II',len(out),0x004e4942)+out)
print('source',len(raw),'candidate',target.stat().st_size)
