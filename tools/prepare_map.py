"""Convert independent public OSM vectors and Copernicus elevation to a local metric Panj scene."""
import argparse, collections, json, math, subprocess, xml.etree.ElementTree as ET
from pathlib import Path

BBOX=(69.067,37.212,69.132,37.265)
CENTER=(69.0947128,37.2422965)
DRIVE={
    'primary':(6.8,'arterial'), 'primary_link':(6.5,'arterial'),
    'tertiary':(6.5,'collector'), 'unclassified':(6.0,'local'), 'residential':(5.5,'local'),
    'service':(3.3,'service'), 'track':(3.2,'track'), 'path':(1.25,'path'),
}
def tags(el):
    return {t.attrib['k']:t.attrib['v'] for t in el.findall('tag')}
def number(s):
    try: return float(s)
    except (ValueError, TypeError): return None
def project(coords):
    p=subprocess.run(['gdaltransform','-s_srs','EPSG:4326','-t_srs','EPSG:32642'],
         input=''.join(f'{x:.9f} {y:.9f}\n' for x,y in coords),text=True,check=True,capture_output=True)
    return [tuple(map(float,t.split()[:2])) for t in p.stdout.splitlines()]
def load_dem(path):
    rows=collections.defaultdict(dict)
    for line in path.read_text().splitlines():
        x,y,z=map(float,line.split())
        if not math.isfinite(z) or z<-500 or z>9000:raise ValueError('Invalid or missing elevation in the requested region')
        rows[y][x]=z
    ys=sorted(rows);xs=sorted(rows[ys[0]])
    if len(xs)<5 or len(ys)<5 or any(sorted(row)!=xs for row in rows.values()):
        raise ValueError('DEM must be a complete regular XYZ grid')
    return xs,ys,[[rows[y][x] for x in xs] for y in ys]
def altitude(xs,ys,zs,x,y):
    a=max(0,min(len(xs)-1-1e-10,(x-xs[0])/(xs[1]-xs[0])))
    b=max(0,min(len(ys)-1-1e-10,(y-ys[0])/(ys[1]-ys[0])))
    i,j=int(a),int(b);u,v=a-i,b-j
    return (1-v)*((1-u)*zs[j][i]+u*zs[j][i+1])+v*((1-u)*zs[j+1][i]+u*zs[j+1][i+1])
def main(osm,dem):
    root=ET.parse(osm).getroot()
    coords={x.attrib['id']:(float(x.attrib['lon']),float(x.attrib['lat'])) for x in root.findall('node')}
    origin,*pos=project([CENTER,*coords.values()])
    xy=dict(zip(coords,pos,strict=True));e0,n0=origin
    xs,ys,zs=load_dem(dem);z0=altitude(xs,ys,zs,e0,n0)
    def place(i):
        x,y=xy[i];return [round(x-e0,3),round(y-n0,3),round(altitude(xs,ys,zs,x,y)-z0,3)]
    roads=[];buildings=[];poi=[]
    def add_poi(el,t,center):
        if any(k in t for k in ('amenity','healthcare','shop','tourism')):
            poi.append({'source':f"https://www.openstreetmap.org/{el.tag}/{el.attrib['id']}",'tags':t,'enu_m':center})
    for el in root.findall('node'):
       add_poi(el,tags(el),place(el.attrib['id']))
    for el in root.findall('way'):
        t=tags(el); refs=[r.attrib['ref'] for r in el.findall('nd')]
        if any(r not in xy for r in refs):continue
        points=[place(i) for i in refs]
        if not points:continue
        id_=el.attrib['id']
        if t.get('highway') in DRIVE and len(points)>=2:
            w,style=DRIVE[t['highway']]
            count=number(t.get('lanes'))
            design_lanes=2 if style in ('arterial','collector','local') and t.get('oneway')!='yes' else 1
            roads.append({'id':id_,'points':points,'osm_tags':t,
                'design_width_m':number(t.get('width')) or w,'lane_count':int(count) if count and count.is_integer() else design_lanes,
                'lane_basis':'osm_tag' if count and count.is_integer() else 'design_assumption',
                'surface_basis':'osm_tag' if 'surface' in t else 'unknown',
                'display_material':t.get('surface','planned_asphalt' if style in ('arterial','collector','local') else 'unknown')})
        if 'building' in t and len(points)>=4 and refs[0]==refs[-1]:
            h=number(t.get('height')); levels=number(t.get('building:levels'))
            buildings.append({'id':id_,'ring':points[:-1],'height_m':h or (3.1*levels if levels else 3.6),
                'height_basis':'osm_height' if h else ('level_estimate' if levels else 'unverified_placeholder'),'tags':t})
        add_poi(el,t,[round(sum(p[i] for p in points)/len(points),3) for i in range(3)])
    return {'bounds_wgs84':BBOX,'origin_wgs84':CENTER,'origin_utm42n_m':[e0,n0,z0],'projection':'EPSG:32642',
       'terrain':{'x':[round(v-e0,3) for v in xs],'y':[round(v-n0,3) for v in ys],
       'z':[[round(v-z0,3) for v in row] for row in zs]},'roads':roads,'buildings':buildings,'poi':poi}
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('osm',type=Path);p.add_argument('dem_xyz',type=Path);p.add_argument('output',type=Path);a=p.parse_args()
    j=main(a.osm,a.dem_xyz);a.output.write_text(json.dumps(j,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
    print(len(j['roads']),len(j['buildings']),len(j['poi']))
