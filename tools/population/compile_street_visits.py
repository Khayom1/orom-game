"""Choose real, longer same-verge social walks between existing gameplay doors.
Never synthesize a resident, workplace or crossing. Run from the repository root.
Routes are deterministic; export only an improvement over an existing shorter tour.
"""
import collections, itertools, json, math
from pathlib import Path
G=Path('game/yozgand');D=Path('game/people')
read=lambda p:json.loads(Path(p).read_text())
v=lambda xy:complex(*xy)
dot=lambda a,b:(a*b.conjugate()).real
pathlen=lambda a:sum(abs(x-y) for x,y in zip(a,a[1:]))
def near(p,a,b):
    delta=b-a
    return a+delta*max(0,min(1,dot(p-a,delta)/max(1e-9,abs(delta)**2)))
def within(p,g):
    state=False
    for a,b in zip(g,g[1:]+g[:1]):
        if (a.imag>p.imag)!=(b.imag>p.imag) and p.real<(b.real-a.real)*(p.imag-a.imag)/(b.imag-a.imag)+a.real:state=not state
    return state
def cell(z):return math.floor(z.real/16),math.floor(z.imag/16)
obstacles=collections.defaultdict(list)
def index(ps,pad,thing):
    a,b=cell(complex(min(p.real for p in ps)-pad,min(p.imag for p in ps)-pad)),cell(complex(max(p.real for p in ps)+pad,max(p.imag for p in ps)+pad))
    for x in range(a[0],b[0]+1):
        for y in range(a[1],b[1]+1):obstacles[x,y].append(thing)
def add(ps):
    ps=list(map(v,ps));index(ps,.62,(ps,0.47))
def clear(q):
    for poly,pad in obstacles[cell(q)]:
        if len(poly)>2 and within(q,poly):return False
        if any(abs(q-near(q,a,b))<pad for a,b in zip(poly,poly[1:]+poly[:1])):return False
    return True
def walkable(path):
    for a,b in zip(path,path[1:]):
        n=max(1,math.ceil(abs(a-b)/.40))
        if not all(clear(a+(b-a)*i/n) for i in range(n+1)):return False
    return True

Y=read('world/yozgand/family_sites.json')['placements'];C=read(G/'civic.json')
exclude={h['source_id'] for h in Y}|{bid for site in C for bid in site['removed_ids']}
fits={r['id']:r['outline'] for r in read(G/'route_play_clearance.json')['shells']}
for h in Y:add(h['lot_corners'])
for h in C:add(h['polygon'])
for h in read('world/dehbaland/house_sites.json')['sites']:add(h['corners'])
for b in read(G/'frontages.json')['borders']:add(b['points'])
roads={}
for name in ['yozgand','west-neighborhood','panj-quarter']:
    m=read(G/(name+'.json'))
    for b in m['buildings']:
        if b['id'] not in exclude:add(fits.get(b['id'],b['footprint']))
    for road in m['roads']+m.get('game_access',[]):
        width=road['width_m']/2;pts=list(map(v,road['points']))
        roads[road['id']]=(width,pts)
        for a,b in zip(pts,pts[1:]):
            pair=[a,b];index(pair,width+.36,(pair,width+.36))
homes=read(D/'facade_homes.json'); byid={h['id']:h for h in homes}
for h in homes:
    p=v(h['screen']);t=v(h['axis'])*.97;ps=[p-t,p+t];index(ps,.60,(ps,.43))
ok_home={h['id']:walkable(list(map(v,h['path']))) for h in homes}
links=collections.defaultdict(list)
for group,rows in itertools.groupby(sorted(homes,key=lambda h:(h['zone'],h['road'],h['side'])),key=lambda h:(h['zone'],h['road'],h['side'])):
    zone,road,side=group; width,pts=roads[road];rows=list(rows)
    for a,b in itertools.combinations(rows,2):
        if not ok_home[a['id']] or not ok_home[b['id']] or a['visit_day']==b['visit_day'] or a['neighbor']==b['id'] or b['neighbor']==a['id']:continue
        ia=a['segment'];ib=b['segment'];corners=[]
        for i in range(min(ia,ib),max(ia,ib)):
            left=pts[i+1]-pts[i];right=pts[i+2]-pts[i+1]
            if abs(left)<1 or abs(right)<1:break
            l=left/abs(left)*1j*side;r=right/abs(right)*1j*side
            if dot(l,r)<.30:break
            corners.append(pts[i+1]+(l+r)/(1+dot(l,r))*(width+.85))
        else:
            if ia>ib:corners.reverse()
            sidewalk=[v(a['verge']),*corners,v(b['verge'])]
            full=[*map(v,a['path']),*corners,*map(v,b['path'][::-1])]
            distance=pathlen(full)
            if not 55<=distance<=205 or not walkable(sidewalk):continue
            for guest,host,points in ((a,b,corners),(b,a,corners[::-1])):
                old=pathlen(list(map(v,guest['path']+guest['street']+byid[guest['neighbor']]['path'][::-1])))
                if distance<old+16:continue
                links[guest['id']].append((abs(distance-114),host['id'],distance,points))
out={};uses=collections.Counter()
for guest,opts in sorted(links.items(),key=lambda p:(len(p[1]),p[0])):
    choices=[o for o in opts if uses[o[1]]<2]
    if not choices:continue
    _,host,dist,corners=min(choices,key=lambda o:(o[0]+uses[o[1]]*32,o[1]));uses[host]+=1
    out[guest]={'neighbor':host,'street':[[round(q.real,2),round(q.imag,2)] for q in corners]}
(D/'facade_street_links.json').write_text(json.dumps(out,sort_keys=True,separators=(',',':'))+'\n')
print(f"Admitted {len(out)} longer same-side doorstep routes; no new NPCs; by zone:",dict(collections.Counter(byid[g]['zone'] for g in out)))
# A separate quiet walk after a meal turns back on the public side, not in a
# stranger's garden. Prefer a real longer uninterrupted frontage; admit only
# complete, collision-clear door-to-verge approaches as above.
outings={}
for h in homes:
    if not ok_home[h['id']]:continue
    width,pts=roads[h['road']];i=h['segment'];sg=h['side'];w=width+.85
    options=[]
    for adv in (1,-1):
        physical=[];last=v(h['verge']);start=last;remaining=64
        for j in range(i,len(pts)-1 if adv==1 else -1,adv):
            a,b=pts[j],pts[j+1];axis=(b-a)/(abs(b-a) or 1)
            dest=(b if adv==1 else a)+axis*1j*sg*w
            nextidx=j+adv
            if 0<=nextidx<len(pts)-1:
                c,g=pts[nextidx],pts[nextidx+1];other=(g-c)/(abs(g-c) or 1);turn=dot(axis,other)
                if turn>.35:dest=(b if adv==1 else a)+(axis+other)*1j*sg*w/(1+turn)
            dist=abs(dest-last)
            if dist<.01:continue
            axis=(dest-last)/dist;usable=min(dist,remaining);n=max(1,math.ceil(usable/.35));end=last
            for k in range(1,n+1):
                q=last+axis*usable*k/n
                if not clear(q):break
                end=q
            if abs(end-last)>.4:physical.append(end)
            remaining-=abs(end-last)
            if abs(end-dest)>.04 or remaining<.3:break
            last=end
        length=pathlen([start]+physical)
        if length>=19.5:options.append((length,physical))
    if not options:continue
    maxlen=max(k for k,p in options)
    ways=[[[round(x.real,2),round(x.imag,2)] for x in path] for k,path in options if k>=min(35.,maxlen)]
    outings[h['id']]=ways
(D/'street_outings.json').write_text(json.dumps(outings,sort_keys=True,separators=(',',':'))+'\n')
print(f"{len(outings)} existing households with validated, public out-and-back footways; variants={sum(map(len,outings.values()))}.")
# Follow an actual junction around its near corner, to the SAME block-side
# pavement on the next mapped street. Do not cross either motor carriageway.
# This gives an open avenue users can follow, not hundreds of dead-end garden
# tracks. Find the intersection of the two offset sidewalk centerlines.
from functools import lru_cache
clear=lru_cache(240000)(clear)
def cross(u,v):return (u.conjugate()*v).imag
def label(z):return round(z.real,1),round(z.imag,1)
arms=collections.defaultdict(list)
for rid,(width,pts) in roads.items():
    for a,b in zip(pts,pts[1:]):
        if abs(a-b)>3:
            arms[label(a)].append((rid,a,b,width));arms[label(b)].append((rid,b,a,width))
changed=0
for h in homes:
    if not ok_home[h['id']]:continue
    rid=h['road'];width,pts=roads[rid];side=h['side'];i=h['segment']
    start=v(h['verge']);options=[]
    for adv in (1,-1):
        past=[start]
        for j in range(i,len(pts)-1 if adv==1 else -1,adv):
            a,b=pts[j],pts[j+1];delta=b-a
            if abs(delta)<.02:break
            east=delta/abs(delta);t=east*adv;n1=east*1j*side*(width+.85);J=b if adv==1 else a
            if abs(J-past[-1])+pathlen(past)>118:break
            for other,C,B,W in arms[label(J)]:
                if other==rid or abs(C-J)>.16:continue
                s=(B-C)/abs(B-C)
                if abs(dot(s,t))>.94 or dot(s,n1)<.18:continue
                n2=s*1j*(W+.85);n2=n2 if dot(n2,-t)>0 else -n2
                k=cross(n2-n1,s)/cross(t,s)
                q=J+n1+t*k
                if k>1.1 or abs(k)>13 or dot(q-past[-1],t)<-1 or not walkable([past[-1],q]):continue
                dist=min(67.,abs(B-C)-abs(q-C),134-pathlen(past)-abs(q-past[-1]))
                if dist<18:continue
                end=q
                for x in range(1,math.ceil(dist/.38)+1):
                    dest=q+s*min(dist,.38*x)
                    if not clear(dest):break
                    end=dest
                if abs(end-q)<16:continue
                path=past+[q,end];L=pathlen(path)
                if L<37:continue
                options.append((abs(L-106.),other,[(round(p.real,2),round(p.imag,2)) for p in path[1:]]))
            # Follow the actual curb of the source road up to the NEXT corner.
            k=j+adv
            if k<0 or k+1>=len(pts):break
            u=pts[k+1]-pts[k]
            if abs(u)<.02:break
            nxt=u/abs(u);bend=dot(east,nxt)
            if bend<.35:break
            edge=J+(east+nxt)*1j*side*(width+.85)/(1+bend)
            if not walkable([past[-1],edge]):break
            past.append(edge)
    if options:
        _,other,route=min(options)
        # Keep a quiet alternative and prefer the collecting avenue on the
        # first of the daily itineraries. Streets remain usable on quiet days.
        existing=outings.get(h['id'],[])
        outings[h['id']]=[route]+existing[:1]
        changed+=1
(D/'street_outings.json').write_text(json.dumps(outings,sort_keys=True,separators=(',',':'))+'\n')
print(f"{changed} homes have collision-verified corner-to-adjoining-street walks; {len(outings)} households; {sum(map(len,outings.values()))} distinct walks.")
