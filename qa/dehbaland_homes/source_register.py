"""Verify the archived six native scenes, current fictional household roster and site exclusions.
Optional source audit: /usr/bin/python3 source_register.py --osm extract.osm --roofs footprints.csv.gz
No network requests or claims about real households.
"""
import argparse,gzip,hashlib,json,math,subprocess,sys
from pathlib import Path
root=Path(__file__).resolve().parents[2];load=lambda x:json.loads((root/x).read_text());data=load('world/dehbaland/house_sites.json');rows=data['sites'];reg=load('docs/model-inventory/household-40-interiors/panj-address-school-register.json')['houses'];current=load('game/people/roster.json')
assert len(current)==159 and len({person['id'] for person in current})==159 and len({person['address'] for person in current})==40
assert {q['address'] for q in current if q['village']=='yozgand'}==set(range(121,141)) and {q['address'] for q in current if q['village']=='debland'}==set(range(141,161))
ids=set(); roof_count=0
for r in rows:
 rec=next(s for s in reg if s['address']==r['address']);assert all(r[k]==rec[k] for k in ('address','house_id','household_id','storeys')) and rec['village']=='debland'
 roster=[q for q in current if q['address']==r['address']];assert len(roster)==r['resident_count'] and all(q['village']=='debland' for q in roster) and not ({q['id'] for q in roster}&ids);ids|={q['id'] for q in roster}
 expected=r['native_scene_git_tree'];actual=subprocess.check_output(['git','rev-parse','HEAD:assets/panj_housing/'+r['house_id']],cwd=root,text=True).strip();assert actual==expected
 assert r['road'].startswith('west:') and math.dist(r['gate_xz'],r['road_edge_xz'])<7.5 and 0<=r['delta_m']<.85
assert len(ids)==26 and len(rows)==6 and {r['address'] for r in rows}==set(range(141,147)) and sum(r['storeys']==2 for r in rows)==2
p=argparse.ArgumentParser();p.add_argument('--osm',type=Path);p.add_argument('--roofs',type=Path);args=p.parse_args()
if bool(args.osm)!=bool(args.roofs):p.error('pass both original sources or neither')
if args.osm:
 from osgeo import ogr
 from pyproj import Transformer
 import xml.etree.ElementTree as ET
 assert hashlib.sha256(args.osm.read_bytes()).hexdigest()==data['sources']['openstreetmap_sha256']
 assert hashlib.sha256(args.roofs.read_bytes()).hexdigest()==data['sources']['microsoft_footprints_sha256']
 trans=Transformer.from_crs(4326,32642,always_xy=True);a,b=trans.transform(69.0627344,37.2922125)
 def xy(lon,lat):x,y=trans.transform(lon,lat);return x-a,b-y
 def geom(points,kind):
  if kind=='poly':
   r=ogr.Geometry(ogr.wkbLinearRing);g=ogr.Geometry(ogr.wkbPolygon)
   for x,z in points:r.AddPoint_2D(x,z)
   r.CloseRings();g.AddGeometry(r)
  else:
   g=ogr.Geometry(ogr.wkbLineString)
   for x,z in points:g.AddPoint_2D(x,z)
  return g
 lots=[geom(r['corners'],'poly') for r in rows]
 for n,g in enumerate(lots):
  assert all(g.Distance(other)>=2.29 for other in lots[:n])
 for src in gzip.open(args.roofs,'rt'):
  ring=json.loads(src)['geometry']['coordinates'][0]
  if abs(ring[0][0]-69.0604168)>.0065 or abs(ring[0][1]-37.2878863)>.005:continue
  g=geom([xy(*p[:2]) for p in ring[:-1]],'poly')
  if g.IsValid():roof_count+=1;assert all(g.Distance(lot)>=1.34 for lot in lots)
 x=ET.parse(args.osm);nodes={n.get('id'):xy(float(n.get('lon')),float(n.get('lat'))) for n in x.findall('node')}
 for w in x.findall('way'):
  t={n.get('k'):n.get('v') for n in w.findall('tag')};pts=[nodes[n.get('ref')] for n in w.findall('nd')]
  if len(pts)<2:continue
  if t.get('highway') or t.get('waterway'):
   g=geom(pts,'line');margin=2.69 if t.get('highway') else 3.29;assert all(g.Distance(lot)>=margin for lot in lots)
  if pts[0]==pts[-1] and (t.get('landuse') in ('farmland','orchard','vineyard','cemetery','forest') or t.get('amenity') in ('school','grave_yard','place_of_worship') or t.get('natural') in ('water','wood') or 'building' in t):
   g=geom(pts,'poly')
   if g.IsValid():assert all(g.Distance(lot)>=.79 for lot in lots)
print('six archive-identical house trees; 26 existing fictional residents; #141–146; two upper floors;',str(roof_count)+' nearby licensed outlines checked' if args.osm else 'catalog-only gate')
