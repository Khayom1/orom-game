#!/usr/bin/env python3
"""Clip open streets and roof candidates into the native DSM near Panj arrival.
No Google imagery/derived geometry. Script inputs are public snapshots documented in the manifest.
"""
import argparse,math,json,hashlib,gzip,xml.etree.ElementTree as ET,collections
from pathlib import Path
from osgeo import ogr
from pyproj import Transformer
from compile_west import poly,line,hfile,dump,ROOT,MAP
RADIUS=350.
def point(x,z):
 g=ogr.Geometry(ogr.wkbPoint);g.AddPoint_2D(x,z);return g
def members(g,kind):
 if g.GetGeometryName()==kind:yield g;return
 for i in range(g.GetGeometryCount()):
  p=g.GetGeometryRef(i)
  if p.GetGeometryName()==kind:yield p
def main():
 a=argparse.ArgumentParser();a.add_argument('osm',type=Path);a.add_argument('roofs',type=Path);a.add_argument('--dest',type=Path,default=MAP/'panj-quarter.json');args=a.parse_args()
 v=json.loads((MAP/'yozgand.json').read_text());rd=json.loads((MAP/'route.json').read_text());ctx=json.loads((MAP/'corridor-context.json').read_text());dem=json.loads((MAP/'corridor-dem.json').read_text())
 proj=Transformer.from_crs(4326,32642,always_xy=True).transform
 ox,oy=proj(v['origin']['lon'],v['origin']['lat'])
 def xy(lon,lat):x,y=proj(lon,lat);return [round(x-ox,2),round(oy-y,2)]
 rs=[p[:2] for p in rd['samples']];end=rs[-1];cx,cz=end
 # Godot prepares its art frame from the 24 m station before the terminal.
 left=24.
 for i in range(len(rs)-1,0,-1):
  p,q=rs[i],rs[i-1];n=math.dist(p,q)
  if n<=left:left-=n;continue
  prev=[v+(w-v)*left/n for v,w in zip(p,q)];break
 dl=math.dist(end,prev);forward=[(e-p)/dl for e,p in zip(end,prev)]
 # Godot local +X right, local -Z forward.
 right=[-forward[1],forward[0]]
 def local(x,front):return [cx+right[0]*x+forward[0]*front,cz+right[1]*x+forward[1]*front]
 clip=point(cx,cz).Buffer(RADIUS,60)
 assert cx-RADIUS>=dem['x0'] and cx+RADIUS<=dem['x0']+(dem['nx']-1)*dem['step']
 assert cz-RADIUS>=dem['z0'] and cz+RADIUS<=dem['z0']+(dem['nz']-1)*dem['step']
 route=line(rs);reservation=poly([local(x,s) for x,s in [(-72,-4),(72,-4),(72,121),(-72,121)]])
 # Never duplicate the current road surface/shoulder or overlay the civic
 # set-piece. A marked game connector (if used) is separately authored.
 allowed=clip.Difference(reservation).Difference(route.Buffer(12.25,8))
 osm=ET.parse(args.osm).getroot()
 nodes={n.get('id'):xy(float(n.get('lon')),float(n.get('lat'))) for n in osm.findall('node')}
 roads=[];ref={};usable=ogr.Geometry(ogr.wkbMultiLineString)
 for w in osm.findall('way'):
  tags={q.get('k'):q.get('v') for q in w.findall('tag')}
  if tags.get('highway') not in ('tertiary','residential','unclassified','service') or tags.get('access') in ('private','no') or tags.get('service')=='driveway' or tags.get('layer','0')!='0':continue
  pts=[nodes[n.get('ref')] for n in w.findall('nd')];raw=line(pts);wid=int(w.get('id'))
  for idx,l in enumerate(members(raw.Intersection(allowed),'LINESTRING')):
   if l.Length()<9:continue
   coords=[[round(x,2),round(z,2)] for x,z,*_ in l.GetPoints()]
   g=line(coords);t=tags['highway'];width=6.6 if t=='tertiary' else (3.1 if t=='service' else 4.8)
   roads.append({'id':f'panj-quarter:{wid}:{idx}','osm_way':wid,'kind':t,'width_m':width,'points':coords,'osm_name':tags.get('name',''),'game_paved':t=='tertiary' or (bool(tags.get('name')) and t=='residential'),'tagged_surface':tags.get('surface','')})
   ref[str(wid)]=[int(w.get('version')),w.get('timestamp')]
   usable.AddGeometry(g)
 # Retain every road candidate, but render each street endpoint as a boundary
 # of the selected crop, not a protected/genuine public cul-de-sac.
 occupied=ogr.Geometry(ogr.wkbMultiPolygon)
 for row in ctx['building_candidates']:
  if math.dist(row['center'],end)<RADIUS+110 and route.Distance(point(*row['center']))<=85.3:occupied.AddGeometry(poly(row['footprint']))
 prior=occupied.UnionCascaded() if occupied.GetGeometryCount() else None
 keepout=reservation.Buffer(4).Union(route.Buffer(12,6)).Union(usable.Buffer(5,6))
 roofs=[];skip=collections.Counter()
 assert hfile(args.roofs)==ctx['sources']['microsoft']['sha256']
 lo,la=rd['to_lonlat']
 for s in gzip.open(args.roofs,'rt'):
  f=json.loads(s);ring=f['geometry']['coordinates'][0]
  if abs(ring[0][0]-lo)>.007 or abs(ring[0][1]-la)>.006:continue
  pts=[xy(*p[:2]) for p in ring[:-1]];g=poly(pts)
  if not g.IsValid() or not g.Within(clip):continue
  c=g.Centroid();x,z=c.GetX(),c.GetY()
  if prior and g.Intersects(prior):skip['existing']+=1;continue
  if g.Intersects(keepout):skip['civic_or_road']+=1;continue
  area=g.GetArea()
  if not 14<=area<=740:skip['area']+=1;continue
  key=hashlib.sha256(dump(pts).encode()).hexdigest()[:14];seed=int(key[:7],16)
  # Native art, not cadastral or occupation claims. Roof use and height absent.
  roofs.append({'id':'pr:'+key,'footprint':pts,'center':[round(x,2),round(z,2)],'area_m2':round(area,2),'kind':'outbuilding' if area<44 else 'dwelling','floors':2 if area>=120 and seed%6==0 else 1,'seed':seed})
 roofs.sort(key=lambda r:r['id']);roads.sort(key=lambda r:r['id'])
 # The fictional lower housing lane lies close to the two cropped ends of the
 # actual Akbar Sharifi street. Connect just those ends to the existing street
 # in the authored plaza, rather than continuing the surveyed line through art.
 game_access=[]
 for side,source_id,startx in [(-1,'panj-quarter:377332205:0',-53.),(1,'panj-quarter:377332205:1',52.)]:
  row=next(v for v in roads if v['id']==source_id)
  seq=list(reversed(row['points'])) if side<0 else list(row['points'])
  edge=seq[0]; offset=[edge[i]-end[i] for i in range(2)]; zedge=sum(offset[i]*forward[i] for i in range(2))
  nxt=seq[1];d=math.dist(nxt,edge)
  a,b,cc,e=local(startx,92.5),local(startx+side*7.,92.5),[edge[i]-(nxt[i]-edge[i])*7./d for i in range(2)],edge
  path=[[a[i]*(1-t)**3+3*b[i]*t*(1-t)**2+3*cc[i]*t*t*(1-t)+e[i]*t**3 for i in range(2)] for t in [j/8 for j in range(9)]]
  remaining=18.;old=edge;tail=[]
  for q in seq[1:]:
   dd=math.dist(q,old)
   if dd<=remaining:tail.append(q);remaining-=dd;old=q;continue
   tail.append([old[i]+(q[i]-old[i])*remaining/dd for i in range(2)]);break
  assert len(tail)>0
  path=[ [round(v,3) for v in pt] for pt in path+tail ]
  game_access.append({'id':'game:panj-access-'+('court-minus' if side<0 else 'court-plus'),'kind':'residential','game_paved':True,'points':path,'width_m':5.,'source_road':source_id,'source_trim_m':18.,'trim_from_end':side<0,'authorship':'Original game adaptation joining the existing housing street. Not surveyed.'})

 # The preserved separate 2.70 m footpath is at local station 97. Keep a
 # clear verge before the 5.0 m low-speed residential carriageway at 92.5.
 game_access.append({'id':'game:panj-residential-street','kind':'residential','game_paved':True,'points':[local(-53.,92.5),local(52.,92.5)],'width_m':5.,'source_road':'','source_trim_m':0.,'trim_from_end':False,'authorship':'Original traffic adaptation next to (not on top of) the existing lower-housing footpath; not surveyed.'})
 out={'schema':1,'scope':'350 m public game quarter around the retained Panj route endpoint. Not a cadastral boundary, census, facade survey or complete Panj.','center':end,'radius_m':RADIUS,'native_forward':forward,'protected_civic_polygon':[local(x,s) for x,s in [(-72,-4),(72,-4),(72,121),(-72,121)]],'roads':roads,'game_access':game_access,'buildings':roofs,'osm':{'bbox':[69.0893,37.2388,69.0998,37.2460],'sha256':hfile(args.osm),'ways':ref,'credit':'© OpenStreetMap contributors, ODbL 1.0: https://www.openstreetmap.org/copyright'},'footprints':{'sha256':ctx['sources']['microsoft']['sha256'],'credit':'Microsoft GlobalMLBuildingFootprints, CDLA-Permissive-2.0, 2026-11-12 publishing tile; original acquisition dates, occupants, heights and uses not provided.'}}
 args.dest.write_text(dump(out)+'\n')
 print('Panj accepted ways',len(ref),'road parts',len(roads),'length',round(usable.Length(),2),'outlines',len(roofs),'ignored',skip,'prior',occupied.GetGeometryCount(),'forward',forward)
if __name__=='__main__':main()
