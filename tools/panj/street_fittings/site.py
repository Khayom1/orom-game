"""Bake illustrative verge lanterns, never facade/road edits. No network deps."""
from pathlib import Path
from math import hypot,dist,atan2,degrees
import json
ROOT=Path(__file__).resolve().parents[3]
D=ROOT/'game/yozgand'
rd=lambda p:json.loads((D/p).read_text())
lerp=lambda a,b,t:(a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t)
def distance(p,a,b):
    dx,dz=b[0]-a[0],b[1]-a[1];l=dx*dx+dz*dz
    t=min(1,max(0,((p[0]-a[0])*dx+(p[1]-a[1])*dz)/l)) if l else 0
    return dist(p,lerp(a,b,t))
def near_line(p,pts,gap): return any(distance(p,a,b)<gap for a,b in zip(pts,pts[1:]))
def in_poly(p,q):
    inside=False
    for a,b in zip(q,q[1:]+q[:1]):
        if (a[1]>p[1])!=(b[1]>p[1]) and p[0] < (b[0]-a[0])*(p[1]-a[1])/(b[1]-a[1])+a[0]:inside=not inside
    return inside
def at(q,s):
    for a,b in zip(q,q[1:]):
        l=dist(a,b)
        if l<1e-5: continue
        if s<=l:
            return (lerp(a,b,s/l),(-(b[1]-a[1])/l,(b[0]-a[0])/l))
        s-=l
    return (q[-1],(1,0))
def clear_polygon(p,q,gap):
    return not in_poly(p,q) and not near_line(p,q+[q[0]],gap)
def bake():
    out=[];panj=rd('panj-quarter.json');yo=rd('yozgand.json')
    foliage={k:[] for k in ('panj','yozgand')}
    for f in ('local-street-verges.json','district-landscape.json'):
        for r in rd(f)['regions']:
            if r['name'] in foliage: foliage[r['name']]+=[row[:2] for row in r['records'] if row[2]<3]
    base=rd('route.json')['samples']
    for area,data in [('panj',panj),('yozgand',yo)]:
        roads=data['roads']; borders=[r['footprint'] for r in data['buildings']]
        guards=[(r['points'],r['width_m']/2+2.3) for r in roads+data.get('game_access',[])]
        guards += [(list(x[:2] for x in base),6.55)]
        shrub=foliage[area];squared=0
        if area=='panj':borders+=[panj['protected_civic_polygon']]
        else:
            civic=rd('civic.json');families=json.loads((ROOT/'world/yozgand/family_sites.json').read_text())['placements']
            borders+= [r['polygon'] for r in civic]+[r['lot_corners'] for r in families]
            guards += [([r['gate'],r['join']],2.5) for r in civic]+[([r['gate_xz'],r['road_join_xz']],2.3) for r in families]
            for k,footway in rd('school_taxi_footways.json').items(): guards.append((footway,1.5))
            guards.extend((r['points'],1.3) for r in rd('frontages.json')['gate_aprons'])
            shrub=shrub+[(r['x'],r['z']) for r in rd('district_fleet_parking.json')['slots']]
        for i,r in enumerate(roads):
            if not (r.get('game_paved',False) if area=='panj' else i in (1,3,5)):continue
            pts=r['points'];length=sum(dist(a,b) for a,b in zip(pts,pts[1:]))
            spacing=(39 if area=='panj' else 66)
            # Side stays consistent within each mapped street. Adjust station,
            # then side, only to keep a genuine gap at trees, gates or junctions.
            side=1 if (area=='panj' and i%3==0) or (area=='yozgand' and i==3) else -1
            for si,s0 in enumerate(range(15,round(length-6),spacing)):
                found=False
                for trial in [side,-side]:
                    for ds in (0,4,-4,8,-8,12,-12):
                        s=s0+ds
                        if s<8 or s>length-6:continue
                        q,n=at(pts,s);setback=r['width_m']*.5+(2.64 if area=='panj' else 2.87)
                        p=(round(q[0]+trial*n[0]*setback,3),round(q[1]+trial*n[1]*setback,3))
                        if any(dist(p,(row['x'],row['z']))<spacing*.67 for row in out):continue
                        if any(not clear_polygon(p,b,1.35) for b in borders):continue
                        if any(near_line(p,line,gap) for line,gap in guards):continue
                        if any(dist(p,v)<3.45 for v in shrub):continue
                        # Some named stretches inherit misleading mid-block linear
                        # termini: plaques use the actual source way name only.
                        code=(int(r.get('osm_way',0)) if area=='panj' else 0)
                        if code in (1595525913,377332205):label=0
                        elif code==377332214:label=1
                        elif code==377332218:label=2
                        elif code==377332234:label=3
                        else:label=-1
                        if si%3!=0:label=-1
                        out.append(dict(x=p[0],z=p[1],yaw=round(degrees(atan2(n[1]*trial,-n[0]*trial)),3),label=label,
                                        zone=area,way=r['id'],s_m=round(s,2)))
                        found=True;break
                    if found:break
    (D/'street_fitting_sites.json').write_text(json.dumps(dict(classification='Authored, not surveyed lamp locations. Metres in retained source-road frame. Street labels follow mapped name only.',sites=out),ensure_ascii=False,separators=(',',':'))+'\n')
    print(len(out),{a:sum(r['zone']==a for r in out) for a in ('panj','yozgand')},'labeled',sum(r['label']>=0 for r in out))
if __name__=='__main__':bake()
