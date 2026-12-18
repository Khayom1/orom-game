#!/usr/bin/env python3
"""Read actual Godot coordinates in an isolated temp project. No source changes or world mounts."""
from pathlib import Path
import argparse, collections, heapq, json, math, os, shutil, subprocess, tempfile
ap=argparse.ArgumentParser()
ap.add_argument("--game",required=True,type=Path); ap.add_argument("--godot",required=True,type=Path)
ap.add_argument("--out",type=Path); a=ap.parse_args()
src=Path(__file__).resolve().parent
files=['game/rural_layout.gd','game/world_stream.gd','game/shore.gd','game/village_layout.gd','docs/model-inventory/household-40-interiors/panj-village-building-register.json']
pin='3865ebd288784983e529bf129bcb42704f5474de'
def blobid(path):
    import hashlib
    data=path.read_bytes(); return hashlib.sha1(f'blob {len(data)}\0'.encode()+data).hexdigest()
with tempfile.TemporaryDirectory() as t:
    t=Path(t); (t/'game').mkdir()
    for f in files:
        if f.endswith('.gd') and 'world_stream' not in f: shutil.copyfile(a.game/f,t/f)
    (t/'project.godot').write_text('config_version=5\n[application]\nconfig/name="OROM route survey"\n')
    shutil.copyfile(src/'read_layout.gd',t/'read_layout.gd')
    res=subprocess.run([str(a.godot.resolve()),'--headless','--path',str(t),'--script','res://read_layout.gd'],capture_output=True,text=True,env={**os.environ,'HOME':str(t),'XDG_DATA_HOME':str(t/'xdg-data'),'XDG_CACHE_HOME':str(t/'xdg-cache'),'XDG_CONFIG_HOME':str(t/'xdg-config')},timeout=60,check=True)
    lines=[l for l in res.stdout.splitlines() if l.startswith('OROM_ROUTE_JSON=')]
    if len(lines)!=1:raise RuntimeError(res.stdout+res.stderr)
    d=json.loads(lines[0].split('=',1)[1])
roads={r['id']:[tuple(p) for p in r['points']] for r in d['roads']}
west,east,visitor=(roads[n] for n in ('cha_west','cha_east','cha_visitor'))
orig=tuple(d['school_bypass'])
assert orig in west and west[0]==east[0] and west[-1]==east[-1]
valley=roads['valley']; assert valley[-2][2]<visitor[0][2]<west[0][2]<orig[2]<west[-1][2]<valley[-1][2]
# The old central trunk inside market is now walking, split before and after
# the market; attach both finished vehicle bypasses and visitor-meadow link.
roads['valley']=valley[:-1]+[visitor[0],west[0]]
roads['valley_rejoin']=[west[-1],valley[-1]]
graph=collections.defaultdict(dict)
for name,ps in roads.items():
    if name in ('ridge_footpath','highland_walk'):continue
    for p,q in zip(ps,ps[1:]):
        e=(math.dist(p,q),name); graph[p][q]=e;graph[q][p]=e
queue=[(0,orig)];ds={orig:0};prev={}
while queue:
    dist,p=heapq.heappop(queue)
    if dist!=ds[p]:continue
    for q,(w,_) in graph[p].items():
        nd=dist+w
        if nd<ds.get(q,math.inf):ds[q]=nd;prev[q]=p;heapq.heappush(queue,(nd,q))
assert len(ds)==len(graph)
def chain(p):
    names=[]
    while p!=orig:
        n=prev[p];name=graph[n][p][1];names.append(name);p=n
    return [k for k,_ in __import__('itertools').groupby(reversed(names))]
def stats(point):
    return {'xyz':point,'shortest_3d_road_m':round(ds[point],2),'horizontal_straight_from_road_origin_m':round(math.hypot(orig[0]-point[0],orig[2]-point[2]),2),'route':chain(point),'additional_centerline_to_3000_m':round(3000-ds[point],2)}
ends={n:stats(p) for n,p in [('valley_to_lakeshore_link',valley[0]),('upper_ridge_motor_end',roads['upper_watershed'][-1]),('orchard_end',roads['orchard'][-1]),('spring_ridge_link',roads['spring'][-1])]}
assert len([p for p in graph if len(graph[p])==1])==3
assert max(ds.values()) < 3000
register=json.loads((a.game/files[-1]).read_text())
area={}
for n,v in register['villages'].items():
    if not v.get('plots'):continue
    ps=v['plots'];xs=[];zs=[]
    for p in ps:
        x,z=p['lot_local_xz_m'];w,h=p['lot_size_m'];xs.extend([x-w/2,x+w/2]);zs.extend([z-h/2,z+h/2])
    area[n]={'plots':len(ps),'lots_bbox_local_m':[min(xs),min(zs),max(xs),max(zs)],'minimum_bbox_dimensions_m':[max(xs)-min(xs),max(zs)-min(zs)]}
legacy_paths=d['legacy_loop_half_paths']
assert all(p['max_distance_from_finished_gravel_center_m']<=2.1 for p in legacy_paths)
legacy_min=ends['valley_to_lakeshore_link']['shortest_3d_road_m']+min(p['length_m'] for p in legacy_paths)
hashes={f:blobid(a.game/f) for f in files}
expected=['ed3082e00817e7a52a83321f7e6794d0f3093b1a','8f46f702be308e40c5439571bd54e2ce082b94cf','a3f31b3894e33cc4dcda07df1443c02481444b8b','51d23fb132b98c6f70a0fb399bcb321d4ed03a45','28bfc1e2553dc9ae194e325ffbba5cef596b4239']
assert list(hashes.values())==expected, 'Source differs from reference pin: rerun validation explicitly on updated game'
report={'legacy_extension':{'description':'From valley endpoint along original village loop and original beach motor loop to its opposite point (0,12.5). Ground height sampled at <=0.25 m. Left/right alternatives measured, not additional independent arms.','paths':legacy_paths,'shorter_road_route_from_panj_m':round(legacy_min,2)},'reference_pin' :pin,'local_file_blob_ids':hashes,'hub':d['hub'],'services_xyz':{k:d[k] for k in ('school','hospital','bazaar')},'district_xz_boundary_m':[d['bounds_min'],d['bounds_max']],'vehicle_route_origin_school_west_bypass_xyz':orig,'road_network':'Rural roads and three town streets, junctions deduplicated, market pedestrian trunk bypassed; no footpaths, no repeated loops; excludes original lakeshore and implicit local village loops. Three-dimensional centerline distances, not a drive test.','network_connected_nodes':len(graph),'furthest_vehicle_graph_vertex':stats(max(ds,key=ds.get)),'route_landmarks':ends,'town_exits':{'toward_decreasing_z':stats(west[0]),'toward_increasing_z':stats(west[-1])},'registered_village_minimum_land_footprints':area}
s=json.dumps(report,indent=2,ensure_ascii=False);print(s)
if a.out:a.out.write_text(s+'\n')
