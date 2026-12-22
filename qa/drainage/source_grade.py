"""Audit the shipped historical DSM, NOT a survey of individual house thresholds."""
import ast, base64, json, math, re, statistics, struct
from pathlib import Path
root = Path(__file__).resolve().parents[2]
def load(p): return json.loads((root/p).read_text())
ref = (root/'assets/panj_yozgand_real/terrain/grid.gd').read_text()
grid = struct.unpack('<4225h',base64.b64decode(re.search(r'OFFSETS_B64 := "(.*?)"',ref)[1]))
datum = float(re.search(r'BASE_EGM2008_M := ([\d.]+)',ref)[1])
def h(p):
    x,z = [(c+960)/30 for c in p]
    i,j = int(x),int(z)
    assert 0<=i<64 and 0<=j<64
    fx,fz=x-i,z-j
    a=j*65+i
    return datum+.01*(grid[a]*(1-max(fx,fz))+grid[a+66]*min(fx,fz)+(grid[a+1]*(fx-fz) if fx>=fz else grid[a+65]*(fz-fx)))

def crossings(a,b):
    # Runtime triangulates each cell NW–SE. A line's extrema MUST occur at
    # endpoints or intersections with x, z or x-z grid lines.
    cuts={0.,1.}
    for lo,hi in zip([*a,a[0]-a[1]],[*b,b[0]-b[1]]):
        if hi==lo: continue
        for n in range(math.floor(min(lo,hi)/30),math.ceil(max(lo,hi)/30)+1):
            t=(30*n-lo)/(hi-lo)
            if 0<t<1: cuts.add(t)
    return [tuple(x+(y-x)*t for x,y in zip(a,b)) for t in sorted(cuts)]

def profile(points):
    points=[tuple(p) for p in points]
    knots=[points[0]]
    for p,q in zip(points,points[1:]): knots+=crossings(p,q)[1:]
    ys=[h(p) for p in knots]; dx=[math.dist(p,q) for p,q in zip(knots,knots[1:])]
    return {'metres':round(sum(dx),3), 'knots':len(ys), 'min_m':round(min(ys),4),
            'start_m':round(ys[0],4), 'end_m':round(ys[-1],4),
            'fall_m':round(ys[0]-ys[-1],4), 'max_up_step':round(max(v-u for u,v in zip(ys,ys[1:])),6)}

d=load('game/yozgand/yozgand.json')
assert d['north_ditch']==d['mask'][:6]
design=(root/'assets/yozgand_real/field_swale.gd').read_text()
paths={name:ast.literal_eval(s) for name,s in re.findall(r'^const (WEST|EAST|COLLECTOR) := (\[.*?\])$',design,re.M)}
assert paths['WEST'][-1]==paths['EAST'][-1]==paths['COLLECTOR'][0]
old=profile(d['north_ditch']); result={name:profile(points) for name,points in paths.items()}
assert old['max_up_step']>0.1 and old['start_m']>old['min_m'] and old['end_m']>old['min_m']
assert len(result)==3 and all(row['max_up_step']<=0 and row['fall_m']>0.02 for row in result.values())
houses=load('world/yozgand/family_sites.json')['placements']
lots={str(row['address']):[h(p) for p in row['lot_corners']] for row in houses}
assert len(lots)==20
range_m=[max(v)-min(v) for v in lots.values()]
print(json.dumps({'datum':'EGM2008 m, 30m filtered historical surface, not surveyed grades',
 'old_mask':old,'authored_field_routes':result,'20_lots_raw_corners_min_max_delta_m':[round(min(range_m),3),round(max(range_m),3)],
 'village_patch_median_height':round(datum+statistics.median(grid)*.01,2)},indent=2))
