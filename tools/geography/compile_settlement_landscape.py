#!/usr/bin/env python3
"""Build typed, bounded scenery around OROM's two new quarters. Not a tree census.
Inputs: ESA WorldCover 2021 v200 tile N36E069 (or spatial-only subset in EPSG:4326)
plus OROM's already curated road/roof vector data. No imagery distributed.
"""
import argparse,collections,hashlib,json,math,pathlib,random
from osgeo import gdal,ogr
from pyproj import Transformer
from PIL import Image,ImageFilter
import numpy as np
from compile_west import ROOT,MAP,poly,line,dump
from compile_panj_quarter import point
def read(name):return json.loads((MAP/(name+'.json')).read_text())
def field(g,x,z):return g.Intersects(point(x,z))
def dist(x,z,a,b):
 u,v=b[0]-a[0],b[1]-a[1]
 t=max(0.,min(1.,((x-a[0])*u+(z-a[1])*v)/(u*u+v*v or 1.)))
 return math.hypot(x-(a[0]+u*t),z-(a[1]+v*t))
def stable(*parts):return int(hashlib.blake2s((':'.join(map(str,parts))).encode(),digest_size=8).hexdigest(),16)
def main():
 p=argparse.ArgumentParser();p.add_argument('cover',type=pathlib.Path);p.add_argument('--dataset',type=pathlib.Path,default=MAP/'district-landscape.json');p.add_argument('--png',type=pathlib.Path,required=True);a=p.parse_args()
 west,town,core,ctx,route=[read(k) for k in ('west-neighborhood','panj-quarter','yozgand','corridor-context','route')]
 c=town['center'];road=route['samples'];rootx,rooty=Transformer.from_crs(4326,32642,always_xy=True).transform(core['origin']['lon'],core['origin']['lat'])
 backward=Transformer.from_crs(32642,4326,always_xy=True).transform
 src=gdal.Open(str(a.cover));t=src.GetGeoTransform();assert not t[2] and not t[4];raw=src.ReadAsArray()
 def cover(x,z):
  lon,lat=backward(x+rootx,rooty-z);ix=math.floor((lon-t[0])/t[1]);iy=math.floor((lat-t[3])/t[5])
  return int(raw[iy,ix]) if 0<=ix<raw.shape[1] and 0<=iy<raw.shape[0] else 0
 link=ogr.Geometry(ogr.wkbMultiLineString)
 for r in west['roads']:link.AddGeometry(line(r['points']))
 mask=poly(core['mask'])
 w=link.Buffer(142.,8).Difference(mask.Buffer(5.,4))
 town_disk=point(*c).Buffer(348.,48)
 q=town_disk.Difference(poly(town['protected_civic_polygon']).Buffer(6.,4))
 trunk=line([v[:2] for v in road])
 # Keep the visual/physical context owned by the existing route team.
 w=w.Difference(trunk.Buffer(18.,4));q=q.Difference(trunk.Buffer(20.,4))
 ktx=collections.defaultdict(list);struct=collections.defaultdict(list)
 def indexed(table,g,rec,grow):
  x1,x2,y1,y2=g.GetEnvelope()
  for ix in range(math.floor((x1-grow)/48),math.floor((x2+grow)/48)+1):
   for iz in range(math.floor((y1-grow)/48),math.floor((y2+grow)/48)+1):table[ix,iz].append(rec)
 for row in west['roads']+town['roads']+town['game_access']+core['roads']:
  pts=row['points']
  for aa,bb in zip(pts,pts[1:]):
   width=row['width_m']/2
   indexed(ktx,line([aa,bb]),(aa,bb,width),width+12)
 for row in west['buildings']+town['buildings']+ctx['building_candidates']+core['buildings']:
  shape=poly(row['footprint']);indexed(struct,shape,shape,12.)
 cx,cz=c
 regions=[('west',w,west,[-850.,-245.,870.,1230.]),('panj',q,town,[cx-355,cz-355,710.,710.])]
 obs=[];audit={};mask_img=Image.new('RGB',(128,96))
 for area,region,data,rect in regions:
  x0,z0,sx,sz=rect;records=[];bins=collections.defaultdict(list);ways=data['roads'];seen=collections.Counter()
  def admissible(x,z,k,spacing):
   pt=point(x,z);key=(math.floor(x/48),math.floor(z/48))
   if not region.Intersects(pt):return False
   crown=[3.0,4.6,3.7,1.,1.45][k]
   if any(dist(x,z,aa,bb)<wd+crown+.95 for aa,bb,wd in ktx[key]):return False
   if any(g.Distance(pt)<crown+1.1 for g in struct[key]):return False
   return all(math.hypot(x-xx,z-zz)>=max(spacing,ss) for i in range(key[0]-1,key[0]+2) for j in range(key[1]-1,key[1]+2) for xx,zz,ss in bins[i,j])
  def add(x,z,k,mode,spacing):
   if not admissible(x,z,k,spacing):return False
   x=round(x,1);z=round(z,1)
   rng=random.Random(stable(x,z,k,area));sc=rng.randrange(81,113);sy=rng.randrange(94,112);yaw=rng.randrange(628);tint=rng.randrange(66,98)
   rec=[x,z,k,sc,sy,yaw,tint,mode];records.append(rec)
   bins[math.floor(x/48),math.floor(z/48)].append((x,z,spacing));seen[mode]+=1;return True
  # Class 10 (woody canopy) is broad historical evidence. No actual trunk or species locations are implied.
  ix0,ix1,iz0,iz1=region.GetEnvelope()
  for ix in range(math.floor(ix0/17),math.ceil(ix1/17)):
   for iz in range(math.floor(iz0/17),math.ceil(iz1/17)):
    rng=random.Random(stable(ix,iz,area,'canopy'));x=(ix+rng.uniform(.12,.88))*17;z=(iz+rng.uniform(.12,.88))*17
    if cover(x,z)==10:
     k=0 if rng.random()<.30 else (1 if rng.random()<.36 else 2);add(x,z,k,'canopy',10.5)
  # Cultural artwork on game-admitted exterior lots. Orient shade to a surviving roof edge and leave all travel widths clear.
  for r in sorted(data['buildings'],key=lambda row:stable(row['id'],'yard')):
   if r.get('kind')!='dwelling' or stable(r['id'],'take')%4==0:continue
   pts=r['footprint'];cent=r['center'];edges=list(zip(pts,pts[1:]+pts[:1]));edges.sort(key=lambda aa:-math.dist(*aa))
   for aa,bb in edges:
    x,z=(aa[0]+bb[0])/2,(aa[1]+bb[1])/2;dx,dz=x-cent[0],z-cent[1];mag=math.hypot(dx,dz) or 1.
    off=5.4+((stable(r['id'],'shade')%40)/10)
    xx,zz=x+dx/mag*off,z+dz/mag*off
    if cover(xx,zz) in (10,20,30,40,50) and add(xx,zz,2,'illustrative-yard',10.2):break
  # Windbreak rows only at isolated edges adjacent to genuine crop pixels, parallel to game-admitted local streets.
  for r in ways:
   cum=0.
   for aa,bb in zip(r['points'],r['points'][1:]):
    dx,dz=bb[0]-aa[0],bb[1]-aa[1];length=math.hypot(dx,dz)
    if length<1.:continue
    ux,uz=dx/length,dz/length
    for j in range(math.ceil(cum/16.5),math.floor((cum+length)/16.5)+1):
     at=j*16.5-cum;bx,bz=aa[0]+ux*at,aa[1]+uz*at
     for sign in (-1,1):
      n=r['width_m']*.5+6.+stable(r['id'],j,sign)%25/10.
      x,z=bx-uz*n*sign,bz+ux*n*sign
      if cover(x,z)==40 and cover(x-uz*13*sign,z+ux*13*sign) in (10,40):add(x,z,0,'illustrative-crop-edge',13.)
    cum+=length
  # Tiny filtered masks. R=real cropland, G=historical tree cover, B=selected exterior neighborhood.
  pix=np.zeros((96,64,3),np.uint8);rr=[]
  for row in range(96):
   for col in range(64):
    x=x0+sx*(col+.5)/64;z=z0+sz*(row+.5)/96
    if not field(region,x,z):continue
    cc=cover(x,z);rr.append(cc)
    pix[row,col]=(255 if cc==40 else 0,255 if cc==10 else 0,245 if cc==50 else 0)
  local=Image.fromarray(pix).filter(ImageFilter.GaussianBlur(.60));mask_img.paste(local,(0 if area=='west' else 64,0))
  obs.append({'name':area,'bounds':rect,'records':records});audit[area]={'stems':len(records),'modes':dict(seen),'mask_class_counts':dict(collections.Counter(rr))}
 mask_img.save(a.png);out={'schema':1,'classification':'Historical land-cover classes; illustrated trunk positions, fruit species and shelterbelt arrangement, not a contemporary survey. Local x east, z south. No new building entrances or home claims.','source':'© ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium; CC BY 4.0, doi:10.5281/zenodo.7254221.','regions':obs,'audit':audit}
 a.dataset.write_text(dump(out)+'\n');print(json.dumps(audit))
if __name__=='__main__':main()
