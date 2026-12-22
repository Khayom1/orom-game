#!/usr/bin/env python3
"""Open local survey extracts -> geography for the western approach. No imagery/API keys.
Usage: /usr/bin/python3 tools/geography/compile_west.py osm-map.xml microsoft-tile.csv.gz
Published coordinates are metre offsets from OROM's existing EPSG:32642 anchor.
"""
import argparse, gzip, hashlib, json, math, pathlib, xml.etree.ElementTree as ET
from osgeo import ogr
from pyproj import Transformer
ROOT = pathlib.Path(__file__).resolve().parents[2]
MAP = ROOT / "game/yozgand"
# Only mapped, linked roads inside the native DEM with existing two-way access.
# Values are inclusive bounding source-node IDs; None means the whole way.
SPANS = {
 377212634: (3806120483,3805919293),  # overlap with pre-existing clipped stub trimmed below
 666756977: (3805919251,3805919228),
 377212651: None, 377212629: None, 377212632: None, 666756978: None, 666756979: None,
 666756980: None, 377212649: None, 377633034: None,
}
TIES = {377212634:"osm:377212634:0",666756977:"osm:666756977:0"}
def line(pts):
 geom=ogr.Geometry(ogr.wkbLineString)
 for x,y in pts: geom.AddPoint_2D(x,y)
 return geom
def poly(pts):
 outer=ogr.Geometry(ogr.wkbLinearRing)
 for x,y in pts: outer.AddPoint_2D(x,y)
 outer.CloseRings(); geom=ogr.Geometry(ogr.wkbPolygon); geom.AddGeometry(outer); return geom
def dump(value): return json.dumps(value,separators=(",",":"),ensure_ascii=False)
def hfile(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser();p.add_argument("osm",type=pathlib.Path);p.add_argument("roofs",type=pathlib.Path);p.add_argument("--dest",type=pathlib.Path,default=MAP/"west-neighborhood.json");args=p.parse_args()
 village=json.loads((MAP/"yozgand.json").read_text()); corridor=json.loads((MAP/"corridor-context.json").read_text())
 proj=Transformer.from_crs(4326,32642,always_xy=True).transform
 x0,y0=proj(village["origin"]["lon"],village["origin"]["lat"])
 def world(lon,lat):
  x,y=proj(lon,lat);return [round(x-x0,2),round(y0-y,2)]
 osm=ET.parse(args.osm).getroot()
 nodes={n.get("id"):world(float(n.get("lon")),float(n.get("lat"))) for n in osm.findall("node")}
 ways={int(w.get("id")):w for w in osm.findall("way")}
 source_roads={r["id"]:r for r in village["roads"]}; roads=[];versions={}; aggregate=ogr.Geometry(ogr.wkbMultiLineString)
 for wid,span in SPANS.items():
  w=ways[wid]; refs=[int(n.get("ref")) for n in w.findall("nd")]
  if span: refs=refs[refs.index(span[0]):refs.index(span[1])+1]
  coords=[nodes[str(n)] for n in refs];tags={t.get("k"):t.get("v") for t in w.findall("tag")};assert tags["highway"]=="residential"
  row={"id":"west:"+str(wid),"osm_way":wid,"kind":tags["highway"],"width_m":4.6,"points":coords,"node_ids":refs}
  if wid in TIES:
   # The first point is an intersection of the old art mask with a real
   # segment, not an OSM node; retain the exact old geometry to this seam.
   stub_end=source_roads[TIES[wid]]["points"][-1]
   segment=line(coords[:2]);pt=ogr.Geometry(ogr.wkbPoint);pt.AddPoint_2D(*stub_end)
   assert segment.Distance(pt)<.025 and math.dist(coords[0],stub_end)>1
   row["points"]=[stub_end]+coords[1:];row["node_ids"]=[None]+refs[1:];row["joins_existing"]=TIES[wid]
  aggregate.AddGeometry(line(row["points"]));roads.append(row);versions[str(wid)]=[int(w.get("version")),w.get("timestamp")]
 # Admit published exterior candidate polygons only within the 75 m street envelope; never
 # let a roof/wall or eave intrude into a playable road. Previous mask/footprints have priority.
 near=aggregate.Buffer(75,6)
 roads_all=ogr.Geometry(ogr.wkbMultiLineString)
 for row in village["roads"]+roads: roads_all.AddGeometry(line(row["points"]))
 carriageways=roads_all.Buffer(4.8,6)
 mask=poly(village["mask"]).Buffer(1.5)
 earlier=ogr.Geometry(ogr.wkbMultiPolygon)
 for row in list(village["buildings"])+list(corridor["building_candidates"]):earlier.AddGeometry(poly(row["footprint"]))
 existing=earlier.UnionCascaded()
 cand=[];skips={"road":0,"mask":0,"overlap":0,"area":0}
 expected=corridor["sources"]["microsoft"]["sha256"]
 assert hfile(args.roofs)==expected,"Microsoft release tile changed; inspect before regeneration"
 with gzip.open(args.roofs,"rt") as ins:
  for l in ins:
   raw=json.loads(l);ring=raw["geometry"]["coordinates"][0]
   if not 69.052<ring[0][0]<69.063 or not 37.283<ring[0][1]<37.295:continue
   pts=[world(*xy[:2]) for xy in ring[:-1]];g=poly(pts)
   if not g.IsValid() or not g.Intersects(near):continue
   c=g.Centroid();cx,cz=c.GetX(),c.GetY()
   if not near.Contains(c):continue
   if g.Intersects(mask):skips["mask"]+=1;continue
   if g.Intersects(carriageways):skips["road"]+=1;continue
   if g.Intersects(existing):skips["overlap"]+=1;continue
   a=g.GetArea()
   if not 12<=a<=620:skips["area"]+=1;continue
   key=hashlib.sha256(dump(pts).encode()).hexdigest()[:14]
   # Store no personal info, invented families, road names, cadastral or floor claims.
   seed=int(key[:7],16)
   cand.append({"id":"wr:"+key,"footprint":pts,"center":[round(cx,2),round(cz,2)],"area_m2":round(a,2),"kind":"outbuilding" if a<48 else "dwelling","floors":2 if a>130 and seed%13==0 else 1,"seed":seed})
 cand.sort(key=lambda r:r["id"])
 out={"schema":1,"scope":"West of the reference artwork mask. Public local road geometry plus fictional exteriors, not a surveyed village boundary or dwelling count.","roads":roads,"buildings":cand,"osm":{"bbox":[69.052,37.284,69.0734,37.3008],"sha256":hfile(args.osm),"ways":versions,"credit":"© OpenStreetMap contributors, ODbL 1.0: https://www.openstreetmap.org/copyright"},"footprints":{"sha256":expected,"credit":"Microsoft GlobalMLBuildingFootprints, CDLA-Permissive-2.0; same 2026-11-12 release tile as corridor-context.json. Imagery date, height, use, storeys, occupants unknown."}}
 args.dest.write_text(dump(out)+"\n")
 print("new roads:",len(roads),"road length m:",round(aggregate.Length(),2),"admitted roof outlines:",len(cand),"rejections:",skips)
if __name__=="__main__": main()
