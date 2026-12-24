#!/usr/bin/env python3
"""World-aligned footway/door-yard/soft verge coverage; illustrative, not surveyed.
PNG encodes coverage only. No imagery, collision, route changes or runtime baking.
Run from any directory with Pillow, NumPy. Supersampling clips surfaces to
building polygons, the road beds and Panj's separately authored civic precinct.
"""
from pathlib import Path
import json
import numpy as np
from PIL import Image,ImageDraw
ROOT=Path(__file__).resolve().parents[2]; M=ROOT/'game/yozgand'
read=lambda name: json.loads((M/(name+'.json')).read_text())
S=2048; OUT=1024
def bake(names,base,span):
    step=S/span; images=[Image.new('L',(S,S)) for _ in range(3)]
    pens=[ImageDraw.Draw(im) for im in images];pave,track,plant=pens
    def pt(p):return tuple(round(float((p[i]-base[i])*step)) for i in (0,1))
    def strip(pen,pts,w,k):
        if len(pts)>1:pen.line([pt(p) for p in pts],fill=k,width=max(1,round(w*step)),joint='curve')
    roads=[];houses=[];civic=[]
    for name in names:
        d=read(name); houses+=d['buildings']; roads+=d['roads']+d.get('game_access',[])
        if 'protected_civic_polygon' in d:civic.append(d['protected_civic_polygon'])
    A=[];B=[];W=[]
    for j,r in enumerate(roads):
        pp=np.array(r['points'],float)
        if len(pp)<2:continue
        w=float(r.get('width_m',4.6))
        sealed=r.get('game_paved',r.get('kind') in ['primary','tertiary','unclassified'])
        for a,b in zip(pp[:-1],pp[1:]):
            ab=b-a; length=np.linalg.norm(ab)
            if length<.05:continue
            A.append(a);B.append(b);W.append(w/2)
            v=ab/length;n=np.array([-v[1],v[0]])
            for side in (-1,1):
                # Paved lanes: inset gravel bedding, 1.50 m walk, then planted edge.
                # On unsealed roads only a narrow uneven compacted verge is present.
                outer=w/2 + (.96 if sealed else .68)
                strip(pave if sealed else track,[a+side*n*outer,b+side*n*outer],1.6 if sealed else .85,247 if sealed else 127)
                strip(plant,[a+side*n*(outer+1.8),b+side*n*(outer+1.8)],2.8,188 if sealed else 99)
    A=np.asarray(A);D=np.asarray(B)-A;D2=(D*D).sum(axis=1);W=np.asarray(W)
    gates={int(x['seed']): np.mean(x['points'],axis=0) for x in read('frontages')['gate_aprons']}
    polys=[np.asarray(h['footprint']) for h in houses]
    mins=np.array([p.min(axis=0) for p in polys]);maxs=np.array([p.max(axis=0) for p in polys])
    def inside(p,poly):
        x,z=p; hit=False
        for a,b in zip(poly,np.roll(poly,1,axis=0)):
            if (a[1]>z)!=(b[1]>z) and x < (b[0]-a[0])*(z-a[1])/(b[1]-a[1])+a[0]:hit=not hit
        return hit
    links=0
    for row,hpoly in zip(houses,polys):
        seed=int(row.get('seed',0));gate=gates.get(seed)
        if gate is None:
            i=int(np.argmax(((np.roll(hpoly,-1,axis=0)-hpoly)**2).sum(axis=1)))
            gate=(hpoly[i]+hpoly[(i+1)%len(hpoly)])/2
        qa=gate-A;t=np.clip((qa*D).sum(axis=1)/D2,0.,1.);q=A+t[:,None]*D
        dist=np.linalg.norm(q-gate,axis=1);i=int(np.argmin(dist-W));gap=dist[i]-W[i]
        if not 1.3<gap<27.:continue
        # No stripe through another courtyard building. Sample no more than one
        # metre apart; use broad-phase extents before exact polygon containment.
        u=(q[i]-gate)/dist[i];target=q[i]-u*(W[i]+.2)
        if any(any(inside(p,polys[k]) for k in np.where(((p>mins)&(p<maxs)).all(axis=1))[0]) for p in np.linspace(gate+.52*u,target,max(2,int(gap)+1))):continue
        # Soft driveway/foot trail plus compacted strips along wheels where wide.
        pen_width=1.08 if seed%3 else 2.54
        strip(track,[gate,target],pen_width,216 if seed%3 else 164)
        if seed%3==0:
            n=np.array([-u[1],u[0]])*.71
            for side in (-1,1):strip(track,[gate+n*side,target+n*side],.42,249)
        links+=1
    for pen in pens:
        for a,b,w in zip(A,A+D,W):strip(pen,[a,b],2*w+.12,0)
        for poly in polys+civic:pen.polygon([pt(p) for p in poly],fill=0)
    print(','.join(names),len(roads),'mapped road pieces;',links,'approaches')
    return Image.merge('RGB',[im.resize((OUT,OUT),Image.Resampling.LANCZOS) for im in images])
if __name__=='__main__':
    atlas=Image.new('RGB',(OUT*2,OUT))
    for i,(names,base,span) in enumerate([(('yozgand','west-neighborhood'),(-730.,-414.),1280.),(('panj-quarter',),(2476.,5172.),728.)]):
        atlas.paste(bake(names,base,span),(i*OUT,0))
    atlas.save(M/'frontage_walks.png',optimize=True)
