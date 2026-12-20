"""Rework the three existing potable station taps and their public apron's material.
No new or removed triangles, fixtures, travel paths, or invented water-network geography.
Requires a baseline model explicitly; original bytes derive solely from the OROM repo.
"""
import sys, struct, json, io, hashlib
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
p,dest=map(Path,sys.argv[1:3]);raw=p.read_bytes()
assert hashlib.sha256(raw).hexdigest()=='d23663f1c76c9d29de30837df4bd47636f53e6d91dcfe95d00a9c4a3955beed6'
ln=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+ln]);blob=memoryview(raw)[28+ln:]
primitive=j['meshes'][0]['primitives'][0];att=primitive['attributes']
def acc(ix):
 a=j['accessors'][ix];v=j['bufferViews'][a['bufferView']];dt={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']]
 return np.frombuffer(blob,dt,count=a['count']*{'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']],offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],-1)
xyz=acc(att['POSITION']);normal=acc(att['NORMAL']);orig_uv=acc(att['TEXCOORD_0']);uv=orig_uv.astype(float)/65535;indices=acc(primitive['indices']).ravel().reshape(-1,3)
assert len(indices)==4494 and np.all(acc(att['COLOR_0'])==255)
view=j['bufferViews'][j['images'][0]['bufferView']];start=view.get('byteOffset',0);original=Image.open(io.BytesIO(blob[start:start+view['byteLength']])).convert('RGB');assert original.size==(896,448)
tex=np.array(original).copy();avg=uv[indices].mean(1);tile=(avg[:,0]*8).astype(int)+8*(avg[:,1]*4).astype(int)
used=set(np.unique(tile).tolist())
rng=np.random.default_rng(6011)
# The common source atlas includes electric and waste signs never referenced by
# this water model. Keep a 5px bleed guard, neutralise only their unused centres.
for t in set(range(32))-used:
 x=t%8*112;y=t//8*112;tex[y+5:y+107,x+5:x+107]=tex[y+5,x+5]
comp={};metal=np.zeros((448,896),np.uint8);rough=np.full((448,896),232,np.uint8)
def longslot(k, im, r, m):
 x=k%8*112;y=k//8*112;h,w=im.shape[:2];assert x+w<=896 and y+h<=448
 tex[y:y+h,x:x+w]=np.rint(np.clip(im,0,255)).astype(np.uint8)
 rough[y:y+h,x:x+w]=np.rint(np.clip(r,0,255)).astype(np.uint8)
 metal[y:y+h,x:x+w]=np.rint(np.clip(m,0,255)).astype(np.uint8)
def multi(v):return np.repeat(v[:,:,None],3,2)
def noise(w,h,sx,sy,scale):
 q=rng.normal(0,1,(sy,sx)).astype('f');return np.asarray(Image.fromarray(q).resize((w,h),Image.Resampling.BICUBIC))*scale
# 3.63m public-facing washdown wall. A restrained twin ceramic band gives a
# legible service silhouette in shade; keep the base and joints matte, not wet.
W,H=336,112;Y,X=np.mgrid[:H,:W];u=X/(W-1);v=Y/(H-1)
fine=rng.normal(0,1.25,(H,W));coarse=noise(W,H,18,8,1.4)
c=(X//19+6*(Y//24));variation=np.sin(c*13.23)*2.2+np.cos(c*3.49)*1.6
grout=np.minimum(np.abs((X+1)%20-1),np.abs((Y+2)%25-1))<1
bank=np.broadcast_to([200.,204.,183.],(H,W,3)).copy()+multi(variation+fine+coarse)
bank[grout]=[146.,154.,139.];bank+=multi(-np.maximum(0,(v-.60))**1.5*26)
band=(Y>=13)&(Y<=29);bank[band]=np.array([56.,113.,111.])+np.column_stack([coarse[band]]*3)
line=((Y>=11)&(Y<=12))|((Y>=30)&(Y<=31));bank[line]=[120,151,139]
# Commissioned tile diamond rhythm; no national emblem or survey claim.
q=(X+5)%28-14;ar=np.abs(q)*.58+np.abs(Y-21);motif=(ar>5.8)&(ar<7.4)&band
bank[motif]=[166,195,181];bank[(abs(q)<1)&(abs(Y-21)<2)&band]=[219,205,156]
base=v>.88;bank[base]=np.array([128,132,119])+np.column_stack([coarse[base]]*3)
for z in (-3.93,-2.87,-1.81):
 t=(z+4.68)/3.63;mark=np.exp(-((u-t)/.033)**2)*np.clip((v-.44)*.8,0,1)
 bank+=multi(mark*(2.5*coarse-5))
longslot(13,bank,np.where(band,116.,np.where(grout,234.,182.+fine)),0)
# Countertop with true tap positions, pale aggregate and discreet fitted collars.
# Not a rendered stream: this is a dry/washable public fill station.
bank2=np.broadcast_to([181.,183.,164.],(H,W,3)).copy()+multi(coarse*1.6+fine*1.7)
for z in (-3.93,-2.87,-1.81):
 t=(z+4.68)/3.63;rr=np.hypot((u-t)*3.63,(v-(.23+.43)/.94)*.94)
 ring=(rr>.028)&(rr<.057);bank2[ring]=np.array([120.,124.,107.])+np.column_stack([fine[ring]]*3)
 bank2+=multi(np.exp(-((rr-.072)/.015)**2)*-7)
bank2+=multi(-np.exp(-((v-.962)/.017)**2)*14);longslot(16,bank2,191.+fine,0)
# Three separate, flush removable drain-grate plates directly beneath outlets.
# Existing slab is 3.53 x 0.55m and 23mm above the same modeled ground.
grade=np.broadcast_to([104.,111.,110.],(H,W,3)).copy()+multi(fine*.9+coarse*1.6)
py=(Y-7)%19;slots=((py>=4)&(py<=9)&(Y>7)&(Y<H-8));cut=(np.mod(X+1,56)>4)&(np.mod(X+1,56)<51);groove=slots&cut
grade[groove]=[43,52,52];grade[(py==3)&cut&(Y>8)&(Y<104)]=[153,155,146]
edge=np.minimum.reduce([X,W-1-X,Y,H-1-Y]);grade[edge<3]=[124,132,126]
joint=(np.abs((X-111)%112)<2);grade[joint]=[58,64,62]
for xx in (5,106,117,218,229,330):
 for yy in (5,106):
  rr=(X-xx)**2+(Y-yy)**2
  grade[rr<7]=[156,157,144];grade[(rr<4)&(abs((X-xx)+(Y-yy))<.9)]=[62,69,66]
longslot(21,grade,np.where(groove,224,159+fine*1.4),np.where(groove,35,92))
# Precise original supply spouts use the local tiles below; no whole-site
# "metal filter" on trellis/water tank, no animated material or new reflection pass.
for slot,base,r,m in [(8,[143,146,133],97,183),(9,[128,150,146],111,129),(25,[149,134,97],125,136)]:
 h=w=112;yy,xx=np.mgrid[:h,:w];pat=noise(w,h,11,13,3.2)+rng.normal(0,1.6,(h,w))+.7*np.cos(yy*1.11)
 longslot(slot,np.broadcast_to(base,(h,w,3))+multi(pat),r+pat*.9,m)
# Replace lettering only on the existing entrance enamel, not a new sign/HUD.
t=12;S=336;plate=Image.new('RGB',(S,S),(34,68,78));draw=ImageDraw.Draw(plate)
draw.rounded_rectangle((11,10,325,324),radius=16,outline=(208,211,188),width=6)
draw.rounded_rectangle((19,18,317,316),radius=11,outline=(91,138,132),width=2)
def centred(y,s,size,col):
 f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',size);b=draw.textbbox((0,0),s,font=f);draw.text(((336-b[2]+b[0])//2,y-b[1]),s,font=f,fill=col)
centred(30,'ЁЗҒАНД',38,(220,218,186));draw.line((46,84,290,84),fill=(112,151,143),width=3)
centred(101,'ОБИ',68,(244,241,220));centred(196,'НӮШОКӢ',58,(244,241,220))
draw.line((61,275,275,275),fill=(163,183,166),width=3)
small=np.asarray(plate.resize((112,112),Image.Resampling.LANCZOS),dtype=float);longslot(t,small,151,20)
# Rebind just the seven original texture regions; every vertex corner position
# and normal and every primitive remains unmodified. Clear verification on input change.
cent=xyz[indices].mean(1);nn=normal[indices].mean(1);uv_by=uv[indices].copy()
changes=np.zeros(len(indices),dtype=bool)
def map_surface(mask,slot,xx,yy,w=336,h=112):
 a=slot%8*112;b=slot//8*112
 uv_by[mask, :, 0]=(a+3+(w-7)*np.clip(xx,0,1))/896
 uv_by[mask, :, 1]=(b+3+(h-7)*np.clip(yy,0,1))/448
 changes[mask]=True
for mask,slot,xc,zc,dimx,dimz,kind in [(np.isclose(cent[:,0],.4,atol=.0005)&(nn[:,0]>.999)&(tile==1),13,0,-4.68,1,3.63,'front'),(np.isclose(cent[:,1],1.02,atol=.0001)&(nn[:,1]>.999)&(tile==0),16,-.43,-4.68,.94,3.63,'top'),(np.isclose(cent[:,1],.023,atol=.0001)&(nn[:,1]>.999)&(tile==24)&(cent[:,0]>.52)&(cent[:,0]<1.09),21,.53,-4.63,.55,3.53,'grate')]:
 assert mask.sum()==2,(kind,mask.sum());vtx=xyz[indices[mask]]
 map_surface(mask,slot,(vtx[:,:,2]-zc)/dimz,1-vtx[:,:,1]/.92 if kind=='front' else (vtx[:,:,0]-xc)/dimx)
for old,new in [(3,8),(7,9),(11,25)]:
 m=(tile==old)&(cent[:,1]>=1.017)&(cent[:,1]<1.351)&(cent[:,0]>.196)&(cent[:,0]<.66)&(np.min(abs(cent[:,2:3]-np.array([-3.93,-2.87,-1.81])),axis=1)<.11)
 assert m.sum()=={3:192,7:108,11:120}[old],(old,m.sum())
 uv_by[m,:,0]+=(new%8-old%8)/8;uv_by[m,:,1]+=(new//8-old//8)/4;changes[m]=True
# Repack only *our* ranges into a close-service trim. Original JPEG and
# original StandardMaterial stay untouched on the distant tank, fence, shelters,
# road, gate hardware and protected cabinet; all keep the original source UVs.
signmask=tile==12;changes[signmask]=True
trim=Image.new('RGB',(384,384),(71,85,83));mr=Image.new('RGB',(384,384),(255,201,0))
P=np.stack([np.full_like(metal,255),rough,metal],2)
# slot,original width, where the area goes in the small atlas (u,v,width,height)
layouts=[(13,336,(0,0,336,96)),(16,336,(0,96,336,96)),(21,336,(0,192,336,76)),
         (12,112,(0,268,112,112)),(8,112,(112,268,92,96)),(9,112,(204,268,90,96)),(25,112,(294,268,90,96))]
now=uv_by.mean(1)
for k,iw,(ox,oy,ow,oh) in layouts:
 sx=k%8*112;sy=k//8*112;sub=tex[sy:sy+112,sx:sx+iw];rs=P[sy:sy+112,sx:sx+iw]
 trim.paste(Image.fromarray(sub).resize((ow,oh),Image.Resampling.LANCZOS),(ox,oy));mr.paste(Image.fromarray(rs).resize((ow,oh),Image.Resampling.BOX),(ox,oy))
 m=(now[:,0]>=sx/896)&(now[:,0]<(sx+iw)/896)&(now[:,1]>=sy/448)&(now[:,1]<(sy+112)/448)&changes
 mask_count=int(m.sum())
 assert mask_count=={13:2,16:2,21:2,12:2,8:192,9:108,25:120}[k],(k,mask_count)
 uv_by[m,:,0]=(ox+(uv_by[m,:,0]*896-sx)/iw*ow)/384
 uv_by[m,:,1]=(oy+(uv_by[m,:,1]*448-sy)/112*oh)/384
qu=np.rint(np.clip(uv_by,0,1)*65535).astype('<u2')
attrs=np.column_stack([indices.ravel(),qu.reshape(-1,2)]).astype('<u4')
uniq,inverse=np.unique(attrs,axis=0,return_inverse=True);ii=inverse.astype('<u2').reshape(-1,3);old=uniq[:,0];tc=uniq[:,1:].astype('<u2')
import math
origbytes=bytes(blob[start:start+view['byteLength']])
out=io.BytesIO();trim.save(out,'WEBP',quality=93,method=6);alb=out.getvalue()
out=io.BytesIO();mr.resize((96,96),Image.Resampling.BOX).save(out,'PNG',optimize=True);orm=out.getvalue()
buff=bytearray();views=[]
def append(b,target=None):
 buff.extend(b'\0'*(-len(buff)%4));v={'buffer':0,'byteOffset':len(buff),'byteLength':len(b)}
 if target:v['target']=target
 views.append(v);buff.extend(b);return len(views)-1
ac=[]
def accessor(arr,typ,kind,norm=False,pos=False):
 v=append(arr.tobytes(),34963 if kind=='SCALAR' else 34962);a=dict(bufferView=v,componentType=typ,type=kind,count=len(arr))
 if norm:a['normalized']=True
 if pos:a.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
 ac.append(a);return len(ac)-1
def subset_surface(mask,material):
    selected=ii[mask].ravel()
    used,local=np.unique(selected,return_inverse=True);orig=old[used]
    # Independent tightly sized streams. Never ask an Android driver to upload
    # every distant fence vertex again for the 428 close service faces.
    attrs={'POSITION':accessor(xyz[orig],5126,'VEC3',pos=True),'NORMAL':accessor(normal[orig],5126,'VEC3'),
           'TEXCOORD_0':accessor(tc[used],5123,'VEC2',norm=True),'COLOR_0':accessor(np.full((len(used),4),255,np.uint8),5121,'VEC4',norm=True)}
    return {'attributes':attrs,'indices':accessor(local.astype('<u2'),5123,'SCALAR'),'material':material}
pr=[subset_surface(~changes,0),subset_surface(changes,1)]
imgs=[{'bufferView':append(origbytes),'mimeType':'image/jpeg'},
      {'bufferView':append(alb),'mimeType':'image/webp','name':'ServiceTrim'},
      {'bufferView':append(orm),'mimeType':'image/png','name':'ServiceResponse'}]
j['bufferViews']=views;j['accessors']=ac;j['meshes'][0]['primitives']=pr;j['images']=imgs
j['textures']=[{'source':0},{'extensions':{'EXT_texture_webp':{'source':1}}},{'source':2}];j['extensionsUsed']=['EXT_texture_webp'];j['extensionsRequired']=['EXT_texture_webp']
j['materials'].append({'name':'Water service / ceramic, enamel and worn metal','doubleSided':True,'pbrMetallicRoughness':{'baseColorTexture':{'index':1},'metallicFactor':1,'roughnessFactor':1,'metallicRoughnessTexture':{'index':2}}})
j['asset']['generator']='OROM original village utilities / public service finish';j['buffers']=[{'byteLength':len(buff)}]
js=json.dumps(j,ensure_ascii=False,separators=(',',':')).encode();js+=b' '*(-len(js)%4);buff.extend(b'\0'*(-len(buff)%4))
out=struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(buff),len(js),b'JSON')+js+struct.pack('<I4s',len(buff),b'BIN\0')+buff;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(out)
print(json.dumps({'input':len(raw),'output':len(out),'triangles':len(indices),'source_vertices':len(xyz),'vertices':len(old),'new_uv_faces':int(changes.sum()),'new_triangles':0,'detail_texture':len(alb),'orm_texture':len(orm),'sha256':hashlib.sha256(out).hexdigest()}))
