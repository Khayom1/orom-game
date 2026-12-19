"""Retexture the actual beds and teacher/pupil desks at #123, preserving H03's material batches."""
from pathlib import Path
import hashlib,io,json,struct,sys
import numpy as np
from PIL import Image,ImageDraw

def build(source,target):
 if source.resolve()==target.resolve():raise ValueError("choose a separate output; do not overwrite the baseline")
 raw=source.read_bytes()
 if hashlib.sha256(raw).hexdigest()!='a22ac0e7f950720618a911cbee16cc34121f4231d774f3124fa5ac5bdab1e04b':raise ValueError("expected the stock H03 GLB")
 l=struct.unpack_from('<I',raw,12)[0]; j=json.loads(raw[20:20+l]); data=raw[28+l:]
 views=[data[v['byteOffset']:v['byteOffset']+v['byteLength']] for v in j['bufferViews']]
 def read(i):
  a=j['accessors'][i];return np.frombuffer(views[a['bufferView']],{5126:'<f4',5121:'u1',5123:'<u2'}[a['componentType']]).reshape(a['count'],-1).copy()
 def write(i,b):
  a=j['accessors'][i];views[a['bufferView']]=b.tobytes();a['count']=len(b)
  if 'min' in a:a['min']=b.min(axis=0).tolist();a['max']=b.max(axis=0).tolist()

 # Repack one of sixteen tiles; replace its former off-white-only field with a smaller
 # copy of the same material and hand-authored finishes. No new texture, material, or draw.
 im=Image.open(io.BytesIO(views[26])); old=im.copy(); tile=Image.new('RGB',(192,192),(160,141,111))
 region={'wood':(2,2,189,83),'spread':(2,92,76,189),'teacher':(83,91,134,135),
         'geometry':(139,91,189,135),'arithmetic':(83,142,133,189),'linen':(141,143,189,189)}
 def paste(k,pic):
  x,y,X,Y=region[k];tile.paste(pic.resize((X-x+1,Y-y+1),Image.Resampling.LANCZOS),(x,y))
  # Dilate past the sample rectangle to suppress filtered edge bleeding on zoom-out.
  for n in (1,2):
   tile.paste(tile.crop((x,y,x+1,Y+1)),(x-n,y));tile.paste(tile.crop((X,y,X+1,Y+1)),(X+n,y))
   tile.paste(tile.crop((x-n,y,X+n+1,y+1)),(x-n,y-n));tile.paste(tile.crop((x-n,Y,X+n+1,Y+1)),(x-n,Y+n))
 yy,xx=np.mgrid[:164,:376];row=yy//9;v=yy%9;u=xx/376; offsets=[27,112,74,166,46,132,89];colors=[3,-7,2,7,-5,0,4]
 seg=(xx+np.take(offsets,row%len(offsets)))%81
 grain=np.take(colors,row%len(colors))+2.2*np.sin(v*2+row+.65*np.sin(12*u+row)) + 1.8*np.cos(v*3+.7*np.sin(18*u-row))
 grain=grain-21*(v==0)-5*(v==1)-16*(seg==0)-4*(seg==1)
 paste('wood',Image.fromarray(np.uint8(np.stack((147+grain,115+.86*grain,86+.67*grain),2))))
 # Muted woven panels, diamond medallions, narrow selvedges and borders at the foot.
 yy,xx=np.mgrid[:192,:148];x=xx/147;y=yy/191
 cloth=np.zeros((192,148,3))+[172,178,156]
 edge=(x<.06)|(x>.94);cloth[edge]=[84,98,83]
 for c in [.09,.17,.83,.91]:
  cloth[np.abs(y-c)<.014]=[173,117,80];cloth[np.abs(y-c-.023)<.006]=[103,111,89]
 dx=np.abs((x*5+.5)%1-.5);dy=np.abs((y*7+.5)%1-.5);field=(y>.22)&(y<.78)&~edge
 cloth[field&(dx+dy>.18)&(dx+dy<.31)]=[104,135,121];cloth[field&(dx+dy<.11)]=[197,165,108]
 cloth*= (.97+.022*np.cos(4*np.pi*x+2*y)+.011*np.sin(2*np.pi*(29*x+.8*y)))[:,:,None]
 paste('spread',Image.fromarray(np.uint8(cloth)))
 paste('linen',old.crop((194,578,382,766)))
 # No invented identifying/personal details: anonymous grading lines, ruler geometry and arithmetic.
 for k in ['teacher','geometry','arithmetic']:
  page=Image.new('RGB',(156,132),(77,89,83));d=ImageDraw.Draw(page)
  d.rectangle((4,4,151,127),fill=(224,213,179));d.rectangle((6,6,77,125),fill=(243,234,206));d.rectangle((78,6,148,125),fill=(231,224,200))
  d.line((77,6,77,126),fill=(152,134,108),width=3)
  for x0 in [12,85]:
   for r in range(5):d.line((x0,40+15*r,x0+53,40+15*r),fill=(186,192,177),width=2)
   d.line((x0,20,x0+39,20),fill=(77,99,105),width=4)
  ink=(70,91,100);red=(156,61,41)
  if k=='teacher':
   for i,w in enumerate([29,36,22,31,28]):
    d.line((15,36+15*i,15+w,36+15*i),fill=ink,width=3);d.line((90,36+15*i,105+w//2,36+15*i),fill=ink,width=3)
    d.line([(127,34+15*i),(131,38+15*i),(139,28+15*i)],fill=red,width=3)
  if k=='geometry':
   d.line([(15,90),(50,42),(61,90),(15,90)],fill=ink,width=4);d.arc((24,69,44,92),190,270,fill=red,width=3)
   d.ellipse((91,50,132,91),outline=ink,width=3);d.line((91,76,130,53),fill=red,width=3)
  if k=='arithmetic':
   for r in range(3):
    for c in range(r+2):d.ellipse((14+11*c,35+21*r,20+11*c,41+21*r),fill=ink)
    d.line((92,36+21*r,105,36+21*r),fill=ink,width=3);d.line((99,29+21*r,99,42+21*r),fill=ink,width=3);d.line((115,35+21*r,128,35+21*r),fill=red,width=2);d.line((115,40+21*r,128,40+21*r),fill=red,width=2)
  paste(k,page)
 old.paste(tile,(192,576));buf=io.BytesIO();old.save(buf,format='JPEG',qtables=im.quantization,subsampling=0,optimize=True)
 # Expose the same colour atlas at its historical importer-generated path. This lets the
 # project pin its mipmapped, high-quality on-disk WebP import without duplicating the JPEG.
 target.with_name('house_0.jpg').write_bytes(buf.getvalue())
 assert j['images'][0]['bufferView']==26==len(views)-1
 j['images'][0]={'uri':'house_0.jpg'};views.pop();j['bufferViews'].pop()
 def uv(k,local):
  x,y,X,Y=region[k]
  return np.rint((np.asarray([192+x+.5,576+y+.5])+local*np.asarray([X-x,Y-y]))*65535/768).astype('<u2')
 for mi in (0,1):
  p=j['meshes'][mi]['primitives'][0];a=p['attributes'];ix=read(p['indices']).reshape(-1,3);pos=read(a['POSITION']);nu=read(a['NORMAL']);tex=read(a['TEXCOORD_0']);col=read(a['COLOR_0'])
  if mi==1:
   t=tex[ix].mean(1)/65535;oldwhite=(np.floor(t[:,0]*4)==1)&(np.floor(t[:,1]*4)==3);ids=np.unique(ix[oldwhite]);original=tex[ids]/65535;tex[ids]=uv('linen',(original-[.25,.75])*4)
   # Exact extents are read from the authored geometries, never from a random layout.
   def recolor_top(y,x0,x1,stamp,color=None):
    q=pos[ix];n=nu[ix];faces=(abs(q[:,:,1]-y).max(1)<.001)&(q[:,:,0].min(1)>x0)&(q[:,:,0].max(1)<x1)&(q[:,:,2].max(1)<-2.8)&(n[:,:,1].min(1)>.98)
    assert faces.sum()==2,(y,x0,x1,int(faces.sum()));ids=np.unique(ix[faces]);loc=pos[ids][:,[0,2]];tex[ids]=uv(stamp,(loc-loc.min(0))/np.ptp(loc,axis=0))
    if color:col[ids,:3]=color
   for left,right,tone in [(-5.11,-3.40,[234,212,190]),(-1.6,-.5,[191,212,233]),(1.8,2.82,[225,192,178])]:recolor_top(.84,left,right,'spread',tone)
   for y,x0,x1,stamp in [(1.032,-2.69,-2.35,'teacher'),(.988,.50,.78,'geometry'),(.918,4.08,4.36,'arithmetic')]:recolor_top(y,x0,x1,stamp,[255,255,255])
  else:
   # Replace only the rear bedroom strip of the old top quad with boarded flooring.
   # The adjoining kitchen/hall strip keeps its original continuous masonry UVs.
   q=pos[ix];s=(abs(q[:,:,1]-.14).max(1)<.001)&(np.ptp(q[:,:,0],axis=1)>10)&(nu[ix][:,:,1].min(1)>.98);assert s.sum()==2
   saved=ix[s];ix=ix[~s].tolist()
   corners={};
   for i in np.unique(saved):corners[(pos[i,0]>0,pos[i,2]>0)]=i
   seam=-1.72
   for wood,z1,z2 in [(False,1.25,seam),(True,seam,-5.1)]:
    verts=[]
    for right,z in [(False,z1),(True,z1),(True,z2),(False,z2)]:
     i=corners[(right,True)];k=corners[(right,False)];r=(z+5.1)/6.35;xyz=pos[i].copy();xyz[2]=z
     if wood:UV=uv('wood',np.array([int(right),(z+5.1)/(seam+5.1)]))
     else:UV=np.rint(r*tex[i]+(1-r)*tex[k]).astype('<u2')
     verts.append(len(pos));pos=np.vstack((pos,xyz));nu=np.vstack((nu,nu[i]));tex=np.vstack((tex,UV));col=np.vstack((col,col[i]))
    ix.extend(([verts[0],verts[1],verts[2]],[verts[0],verts[2],verts[3]]))
   ix=np.asarray(ix,dtype='<u2')
  # Drop now unused/redundant exact vertices with oriented triangle stream unchanged.
  ids,flat=np.unique(ix.ravel(),return_inverse=True);attrs=[pos[ids],nu[ids],tex[ids],col[ids]]; comp=np.concatenate([v.view('u1').reshape(len(ids),-1) for v in attrs],axis=1);_,idx,back=np.unique(comp,axis=0,return_index=True,return_inverse=True)
  for (name,v) in zip(['POSITION','NORMAL','TEXCOORD_0','COLOR_0'],attrs):write(a[name],v[idx])
  write(p['indices'],back[flat].reshape(-1,1).astype('<u2'))
 out=bytearray()
 for v,d in zip(j['bufferViews'],views):
  out+=bytes(-len(out)%4);v['byteOffset']=len(out);v['byteLength']=len(d);out+=d
 out+=bytes(-len(out)%4);j['buffers'][0]['byteLength']=len(out);js=json.dumps(j,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
 target.write_bytes(struct.pack('<III',0x46546c67,2,28+len(js)+len(out))+struct.pack('<II',len(js),0x4e4f534a)+js+struct.pack('<II',len(out),0x004e4942)+out)
 print(len(raw),'->',target.stat().st_size)
if __name__=='__main__':
 if len(sys.argv)!=3:raise SystemExit('usage: build_h123_family_finish.py ORIGINAL_H03.glb /separate/output/house.glb')
 build(*map(Path,sys.argv[1:3]))
