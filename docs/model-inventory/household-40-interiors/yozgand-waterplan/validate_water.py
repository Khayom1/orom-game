from pathlib import Path
from collections import defaultdict, deque
import json,math
root=Path(__file__).parent
original=json.loads((root.parent/'yozgand-masterplan/yozgand-plan.json').read_text())
proposed=json.loads((root/'yozgand-water-plan.json').read_text())
net=proposed['water_network']
warnings=[]; checks={}; eps=1e-8
def chk(name,p,detail=None):
    checks[name]={'pass':bool(p),'detail':detail}
def cross(a,b,c):return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
def clamp(x):return max(0,min(1,x))
def pointseg(p,a,b):
    d=(b[0]-a[0],b[1]-a[1]); l=d[0]**2+d[1]**2
    if l<eps:return math.dist(p,a)
    t=clamp(((p[0]-a[0])*d[0]+(p[1]-a[1])*d[1])/l)
    return math.dist(p,(a[0]+d[0]*t,a[1]+d[1]*t))
def segdist(a,b,c,d):
    r,s,t,u=cross(a,b,c),cross(a,b,d),cross(c,d,a),cross(c,d,b)
    if r*s<0 and t*u<0:return 0
    return min(pointseg(p,x,y) for p,x,y in ((a,c,d),(b,c,d),(c,a,b),(d,a,b)))
def rectdist(a,b,rect):
    x,z,u,v=rect
    if any(x<=p[0]<=u and z<=p[1]<=v for p in (a,b)):return 0
    e=[(x,z),(u,z),(u,v),(x,v)]
    return min(segdist(a,b,e[i],e[(i+1)%4]) for i in range(4))
def segs(ps):return list(zip(ps[:-1],ps[1:]))
D=net['edges']; B=[e for e in D if e['kind']!='river_symbol'];R=[e for e in D if e['kind']=='residential_rill'];T=[e for e in D if e['kind']=='tributary']
chk('original_model_keys_unchanged',all(original[k]==proposed[k] for k in original),list(original))
chk('addresses_121_to_140_unchanged',sorted(x['address'] for x in proposed['houses'])==list(range(121,141)),len(proposed['houses']))
chk('road_and_service_count_unchanged',len(proposed['paths'])==len(original['paths']) and len(proposed['civic_and_farm_proposals'])==12,{'paths':len(original['paths']),'services':12})
chk('schematic_world_binding_absent',all(net[x] is None for x in ['world_anchor_xyz','world_stream_mouth_xyz']) and not net['terrain_elevations_bound'] and not net['flow_gradient_verified'])
G=defaultdict(list)
for e in D:G[e['from']].append(e['to'])
def reach(start):
    visited=set();q=deque([start])
    while q:
        u=q.popleft()
        if u in visited:continue
        visited.add(u);q.extend(G[u])
    return visited
chk('each_street_to_tributary_to_big_river',len(R)==2 and all('river_join' in reach(r['from']) and 'river_continuation' in reach(r['from']) for r in R),{r['road_id']:sorted(reach(r['from'])) for r in R})
chk('outlet_nodes_are_exact_join',all(e['points_xz'][0]==net['nodes_xz'][e['from']] and e['points_xz'][-1]==net['nodes_xz'][e['to']] for e in D))
chk('acyclic_two_sources_no_backflow_graph',not any(k in reach(v) for k,vs in G.items() for v in vs),len(D))
chk('sources_exclude_potable_sewage_livestock_waste',all(k in net['excluded_connections'] for k in ['potable_water','sewage','livestock_waste','waste_site']),net['excluded_connections'])
# Clearance is to the drawable local border (schematic river excluded).
min_lot=1e9;lot_bad=[]
for h in original['houses']:
    x,z=h['lot_local_xz_m'];w,d=h['lot_size_m']; rect=(x-w/2,z-d/2,x+w/2,z+d/2)
    for e in B:
        sep=min(rectdist(a,b,rect) for a,b in segs(e['points_xz']))-e['width_m']/2
        min_lot=min(min_lot,sep)
        if sep<-.0001:lot_bad.append((h['address'],e['id'],round(sep,3)))
chk('no_channel_crosses_any_of_20_lots',not lot_bad,{'minimum_edge_gap_m':round(min_lot,3),'overlaps':lot_bad})
protected={s['id']:s['bounds_xz'] for s in original['civic_and_farm_proposals']}
sep={}
for id,rect in protected.items():
    sep[id]=round(min(rectdist(a,b,rect)-e['width_m']/2 for e in B for a,b in segs(e['points_xz'])),3)
chk('no_channel_crosses_any_public_site',min(sep.values())>0,sep)
chk('potable_livestock_waste_no_discharge_proximity',sep['water']>10 and sep['waste']>15 and sep['herd']>15,{'geometric_gaps_m':{k:sep[k] for k in ('water','waste','herd')},'engineering_setback_approval':False})
# Water corridors are parallel only to their intended street. Local width
# test excludes the world river symbol; future extending road reservation is
# documentary. Road/walk crossings use the compact covers at existing x.
planned=[];bad=[];mins={}
for e in B:
    for p in original['paths']:
        best=min(segdist(a,b,c,d) for a,b in segs(e['points_xz']) for c,d in segs(p['points_xz']))
        gap=best-e['width_m']/2-p['width_m']/2
        if gap>=-eps:continue
        if e['kind']!='residential_rill':
            bad.append((e['id'],p['id'],'unexpected tributary intersects plan access',round(gap,3)));continue
        z=e['points_xz'][0][1]; xmin,xmax=sorted((e['points_xz'][0][0],e['points_xz'][-1][0]))
        # Clip each near-vertical corridor to the culvert stationing and
        # require the entire road or path width to be covered, not center only.
        pieces=[]
        for a,b in segs(p['points_xz']):
            if abs(a[0]-b[0])<eps and min(a[1],b[1])<=z+e['width_m']/2+p['width_m']/2 and max(a[1],b[1])>=z-e['width_m']/2-p['width_m']/2 and xmin<=a[0]<=xmax:
                pieces.append((a[0]-p['width_m']/2,a[0]+p['width_m']/2))
            elif abs(a[1]-b[1])<eps and abs(a[1]-z)<=(e['width_m']+p['width_m'])/2:
                pieces.append((min(a[0],b[0])-p['width_m']/2,max(a[0],b[0])+p['width_m']/2))
        for low,high in pieces:
            if not any(c['channel']==e['id'] and c['x0']<=low+eps and c['x1']>=high-eps for c in net['covers']):
                bad.append((e['id'],p['id'],[low,high],round(gap,3)))
            else:planned.append((e['id'],p['id'],[low,high]))
        if not pieces:
            bad.append((e['id'],p['id'],'overlap without a validated covered crossing',round(gap,3)))
for e in R:
    road=next(p for p in original['paths'] if p['id']==e['road_id'])
    walk_id='walk_-4' if e['road_id']=='entry_lane' else 'walk_74'
    walk=next(p for p in original['paths'] if p['id']==walk_id)
    mins[e['id']]={v['id']:round(abs(e['points_xz'][0][1]-v['points_xz'][0][1])-v['width_m']/2-e['width_m']/2,4) for v in (road,walk)}
chk('street_rills_run_in_verge_not_on_carriageway_or_footway',all(min(v.values())>0 for v in mins.values()),mins)
chk('all_geom_crossings_covered_no_open_jump',not bad,{'covered_crossings':planned,'uncovered':bad})
caps=[c for c in net['covers'] if c['kind']=='house_frontage_cap']
expected=[h['address'] for h in original['houses'] if h['gate_local_xz_m'][1]<h['road_center_z_m']]
chk('dry_south_frontage_caps_preserve_relevant_house_gates',sorted(c['address'] for c in caps)==sorted(expected),sorted(expected))
chk('no_herd_road_or_vet_spur_intersection',not any('herd' in r[1] or 'vet' in r[1] for r in planned+bad),['herd_approach','vet_visit_only','access_herd'])
chk('field_and_drinking_system_original_unchanged',all(original[x]==proposed[x] for x in ['irrigation','herd_access']))
out={'pass':all(k['pass'] for k in checks.values()),'checks':checks,'status_limit':'Village-local 2D only; no confirmed water source, hydraulic grades, drainage capacities, terrain or river tie-in.'}
(root/'validation.json').write_text(json.dumps(out,indent=2,ensure_ascii=False)+'\n')
print(json.dumps(out,ensure_ascii=False))
raise SystemExit(0 if out['pass'] else 1)
