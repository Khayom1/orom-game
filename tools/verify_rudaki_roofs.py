"""Road-capsule, geometry footprint, profile, winding and budget checks."""
import json, math, sys, collections
from pathlib import Path
from panj_roofs import plan, detail, area, within, MAX_ROOFS, MAX_DISTANCE_M
from fresh_frontage import names_match, nearest, inside, crosshit, pair
src=json.loads(Path(sys.argv[1]).read_text())
out=plan(src)
assert 35<=len(out)<=MAX_ROOFS,len(out)
assert {r['profile'] for r in out.values()}=={'gable','hip'}
rings={int(b['id']):b['ring'] for b in src['buildings']}
seg=[(a,b) for row in src['roads'] if names_match(row['osm_tags']) for a,b in zip(row['points'],row['points'][1:])]
stats=collections.Counter()
for id,r in out.items():
    shape=r['approved_outline']
    assert all(within(p,r['source']) for p in shape)
    assert all(min(nearest(*p,*sd)[0] for sd in seg)<=MAX_DISTANCE_M for p in shape)
    assert .85<=r['covered_area_ratio']<=1.0
    xmin,ymin=map(min,zip(*shape));xmax,ymax=map(max,zip(*shape))
    for other,s in rings.items():
        if other==id:continue
        ax,ay=map(min,zip(*(x[:2] for x in s)));bx,by=map(max,zip(*(x[:2] for x in s)))
        if bx<xmin or ax>xmax or by<ymin or ay>ymax:continue
        assert not any(inside(p,s) for p in shape) and not any(inside(p,shape) for p in s)
        assert not any(crosshit(a,b,c,d) for a,b in pair(shape) for c,d in pair(s))
    stage=[]
    def add(name,v,f,m):
        assert len(f)==len(m)
        assert all(within(p,r['source']) for p in v)
        for row in f:
            a,b,c=[v[i] for i in row[:3]]
            u,w=[[y-x for x,y in zip(a,p)] for p in (b,c)]
            n=(u[1]*w[2]-u[2]*w[1],u[2]*w[0]-u[0]*w[2],u[0]*w[1]-u[1]*w[0])
            assert math.hypot(*n)>1.e-8,(id,row)
            if len(stage)==1 and (r['profile']=='hip' or tuple(row) in ((0,1,5,4),(2,3,4,5))):
                assert n[2]>0.,(id,row,n)
        stage.append(v)
    res=detail(add,'Verification',r,16,4)
    stats.update(res)
    stats[r['profile']]+=1
    assert 0.25<r['lift']<=2.75
assert stats['roof_triangles']<=16000,stats
print('PASS source roof shapes contained by convex mapped footprints and 111m source capsule; no neighboring footprint intersections.')
print('PASS all polygon normals/finite profiles and triangle budget.',json.dumps(stats,sort_keys=True))
