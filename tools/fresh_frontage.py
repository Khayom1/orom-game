"""Original frontage geometry on the independent Osm/Meter Panj site.

Rudaki OSM name or explicit design-only way overrides choose the focused corridor.
No assumption that a named building, yard wall, or store actually exists here.
"""
from bisect import bisect_right
from collections import defaultdict, Counter
from math import ceil, floor, hypot, cos, sin, pi, inf
import re, unicodedata

G=28.
ART=(
 ('Panj / wall-foot pale lime',(.33,.283,.226),.84),
 ('Panj / rendered warm gray cement',(.247,.226,.192),.87),
 ('Panj / faded clay base tile',(.337,.236,.169),.79),
 ('Panj / brushed dark door steel',(.088,.102,.109),.59),
 ('Panj / slate blue painted eaves',(.105,.194,.231),.56),
 ('Panj / gray-green painted eaves',(.134,.199,.164),.60),
 ('Panj / earthen cloth shade',(.302,.176,.103),.81),
 ('Panj / pale canvas trim',(.432,.351,.245),.79),
)
KEYS=('name','official_name','alt_name','name:en','name:tg','name:ru')
RUDAKI=re.compile(r'(?<!\w)(руд[аa]ки|rudaki)(?!\w)')
CAP={'awning':225, 'downpipe':430, 'grille':98}

def namefold(v):
    return ''.join(c for c in unicodedata.normalize('NFKD',str(v).casefold()) if not unicodedata.combining(c))

def names_match(tags):
    return any(RUDAKI.search(namefold(tags.get(k,''))) for k in KEYS)

def cells(p):
    return floor(p[0]/G),floor(p[1]/G)

def boxcells(a,b,extra=0):
    for i in range(floor((min(a[0],b[0])-extra)/G),floor((max(a[0],b[0])+extra)/G)+1):
        for j in range(floor((min(a[1],b[1])-extra)/G),floor((max(a[1],b[1])+extra)/G)+1):
            yield i,j

def pair(r):return list(zip(r,r[1:]+r[:1]))

def cross(a,b,c):
    return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])

def crosshit(a,b,c,d):
    for i in (0,1):
        if max(a[i],b[i])<min(c[i],d[i]) or max(c[i],d[i])<min(a[i],b[i]):return False
    return cross(a,b,c)*cross(a,b,d)<=1e-12 and cross(c,d,a)*cross(c,d,b)<=1e-12

def inside(p,ring):
    hit=False
    for a,b in pair(ring):
        if (a[1]>p[1])==(b[1]>p[1]):continue
        if p[0]<(b[0]-a[0])*(p[1]-a[1])/(b[1]-a[1])+a[0]:hit=not hit
    return hit

def nearest(x,y,a,b):
    dx,dy=b[0]-a[0],b[1]-a[1]
    k=dx*dx+dy*dy
    r=max(0.,min(1.,((x-a[0])*dx+(y-a[1])*dy)/k)) if k>1.e-10 else 0.
    px,py=a[0]+dx*r,a[1]+dy*r
    return hypot(x-px,y-py),px,py

class Frontage:
    def __init__(self,data,add,mat,mats):
        self.add=add;self.k=len(mats);self.stats=Counter();self.target_road_ids=set()
        mats.extend(mat(*a) for a in ART)
        self.mode=data.get('frontage_focus_mode','osm-rudaki')
        self.overrides={str(i) for i in data.get('frontage_design_way_ids',[])}
        self.roads=defaultdict(list);self.blocks=defaultdict(list);self.t=data.get('terrain')
        self.focus=[];self.admitted=[]
        for road in data['roads']:
            tags=road.get('osm_tags',{})
            ident=str(road.get('id',''))
            tagged=bool(names_match(tags))
            selected=tagged or ident in self.overrides
            if selected:
                self.target_road_ids.add(ident)
                self.stats['focus_ways_named_osm' if tagged else 'focus_ways_design_only']+=1
            width=max(1.,min(8.,float(road.get('design_width_m',4.))*0.5))
            for a,b in zip(road['points'],road['points'][1:]):
                if selected:self.focus.append((a,b))
                rec=(tuple(a[:2]),tuple(b[:2]),width)
                for key in boxcells(a,b,width+1.):self.roads[key].append(rec)
        if not self.focus and self.mode!='district':self.stats['no_verified_or_design_axis']=1
        for row in data['buildings']:
            pts=row['ring']
            if len(pts)<3:continue
            xx,yy=zip(*(p[:2] for p in pts))
            for key in boxcells((min(xx),min(yy)),(max(xx),max(yy))):
                self.blocks[key].append((int(row['id']),pts))
    def priority(self,x,y):
        return min((nearest(x,y,a,b)[0] for a,b in self.focus), default=inf)
    def near_edges(self,x,y):
        cx,cy=cells((x,y))
        return {r for i in (-1,0,1) for j in (-1,0,1) for r in self.roads.get((cx+i,cy+j),())}
    def visible(self,x,y,nx,ny):
        score=inf
        for a,b,w in self.near_edges(x,y):
            d,xx,yy=nearest(x,y,a,b)
            if 2.0<d<29. and ((xx-x)*nx+(yy-y)*ny)/d>.36:score=min(score,d-w)
        return score
    def height(self,p,z):
        if not self.t:return z
        x,y,h=(self.t[k] for k in ('x','y','z'))
        X,Y=p[:2]
        if not (x[0]<=X<=x[-1] and y[0]<=Y<=y[-1]):return z
        i=min(len(x)-2,bisect_right(x,X)-1);j=min(len(y)-2,bisect_right(y,Y)-1)
        u=(X-x[i])/(x[i+1]-x[i]);v=(Y-y[j])/(y[j+1]-y[j])
        return (1-v)*(h[j][i]*(1-u)+h[j][i+1]*u)+v*(h[j+1][i]*(1-u)+h[j+1][i+1]*u)
    def open_rectangle(self,bid,pos,a,b,inset,out):
        # Exact projected segment/polygon clearance (not a bounding mask, no imagery).
        plan=[pos(x,0,d)[:2] for x,d in ((a,inset),(b,inset),(b,out),(a,out))]
        rows=pair(plan)
        xx,yy=zip(*plan)
        rights=set();blocks={}
        for c in boxcells((min(xx),min(yy)),(max(xx),max(yy))):
            rights.update(self.roads.get(c,()))
            blocks.update((i,r) for i,r in self.blocks.get(c,()) if i!=bid)
        for p,q,w in rights:
            if inside(p,plan) or inside(q,plan) or any(crosshit(p,q,x,y) for x,y in rows):return False
            d=min(min(nearest(*x,p,q)[0] for x in plan),min(nearest(*x,u,v)[0] for u,v in rows for x in (p,q)))
            if d<w+1.-1e-8:return False
        for r in blocks.values():
            if (any(inside(x,r) for x in plan) or any(inside(x,plan) for x in r)
                    or any(crosshit(x,y,p,q) for x,y in rows for p,q in pair(r))):return False
        self.admitted.append((bid,plan))
        return True
    def facade(self,label,bid,edge,p,q,l,pos,z,roof,isfront,entry):
        if l<2.4 or roof-z<2.38:return
        h=((bid^(bid>>13))*31+edge*19)%5767
        x,y=(p[0]+q[0])/2,(p[1]+q[1])/2
        focus=self.priority(x,y)
        if self.mode!='district' and focus>39.:return
        k=self.k
        def add(v,f,m):
            self.add(label,[pos(*r) for r in v],f,[k+i for i in m])
        def prism(a,b,z0,back,out,z_in,z_out,m):
            if min(b-a,out-back,z_out-z0,z_in-z0)<.008:return
            v=[(a,z0,back),(b,z0,back),(b,z0,out),(a,z0,out),
               (a,z_in,back),(b,z_in,back),(b,z_out,out),(a,z_out,out)]
            add(v,[(0,1,2,3),(4,7,6,5),(3,2,6,7),(0,3,7,4),(2,1,5,6)],[m]*5)
        def box(a,b,lo,hi,back,out,m):prism(a,b,lo,back,out,hi,hi,m)
        # Continuous, thin weather strip follows the footprint's own sloping baseline.
        A,B=p[2]-.048,q[2]-.048
        ht=(.26,.43,.59)[(h//5)%3];m=h%3
        if self.open_rectangle(bid,pos,.056,l-.056,.006,.057):
            add([(.056,A,.006),(l-.056,B,.006),(l-.056,B,.052),(.056,A,.052),
                 (.056,A+ht,.006),(l-.056,B+ht,.006),(l-.056,B+ht,.052),(.056,A+ht,.052)],
                [(3,2,6,7),(4,7,6,5),(0,3,7,4),(2,1,5,6)],[m]*4)
            self.stats['plinth']+=1
        road=self.visible(x,y,(q[1]-p[1])/l,-(q[0]-p[0])/l)
        if road>20.:return
        self.stats['road_visible']+=1
        if l>5.0 and h%4 and self.stats['downpipe']<CAP['downpipe']:
            a=.24 if h%2 else l-.24
            if self.open_rectangle(bid,pos,a-.075,a+.075,.008,.214):
                # Swaged bottom outlet, 7-side faceting won't appear round from all distances.
                path=[(z+.19,.174),(z+.36,.115),(roof-.25,.115),(roof-.14,.161)]
                n=7
                v=[(a+cos(2*pi*j/n)*.038,zz,o+sin(2*pi*j/n)*.038) for zz,o in path for j in range(n)]
                f=[]
                for i in range(len(path)-1):
                    for j in range(n):
                        b=(j+1)%n
                        f.append((i*n+j,(i+1)*n+j,(i+1)*n+b,i*n+b))
                add(v,f,[3]*len(f))
                for u in (z+.74,roof-.62):box(a-.049,a+.049,u,u+.043,.011,.127,3)
                self.stats['downpipe']+=1

        secondary=not isfront and road<14.8 and h%11<5 and l>=5.3
        if isfront and entry:
            mid,w,lo,hi=entry
        elif secondary:
            mid=l*(.45 if h%2 else .58);w=min(2.2,l*.4);lo=z+.13;hi=z+2.07
        else:return
        if l>4.6 and roof-hi>.24 and self.stats['awning']<CAP['awning']:
            wide=isfront and road<16 and l>=6.2 and h%7<3
            span=min(l-.50,(3.85 if wide else w+.80)+(h%4)*.13)
            a=max(.25,min(l-.25-span,mid-span/2));b=a+span
            d=(.69,1.11,1.31,.92)[h%4] if isfront else (.54,.72,.83)[h%3]
            lift=min(roof-.23,hi+.27); fall=(.13,.17,.15,.094)[(h//3)%4]
            if self.open_rectangle(bid,pos,a,b,.014,d+.045):
                typ=4+h%3
                prism(a,b,lift-fall-.055,.016,d,lift+.043,lift-fall,typ)
                box(a,b,lift-fall-.10,lift-fall-.019,d-.037,d+.024,typ)
                if wide and typ==6:
                    for j in range(7):
                        x=a+(j+.5)*span/7
                        box(x-.042,x+.042,lift-fall-.10,lift-fall-.022,d+.024,d+.036,7)
                for x in (a+.14,b-.14):
                    A=x-.024;B=x+.024;H=lift-fall-.068
                    add([(A,H-.24,.033),(A,H,.033),(A,H,d*.75),(B,H-.24,.033),(B,H,.033),(B,H,d*.75)],
                        [(0,2,1),(3,4,5),(0,3,5,2),(2,5,4,1),(1,4,3,0)],[3]*5)
                self.stats['awning']+=1
                if wide:self.stats['shop_style_inferred']+=1
                if secondary:self.stats['secondary_shade']+=1
        if not isfront or not entry:return

        d=(1.17,1.51,1.83)[h%3];span=max(.68,w*.66)
        a,b=max(.11,mid-span),min(l-.11,mid+span)
        if b-a>=1.2 and self.open_rectangle(bid,pos,a,b,.010,d):
            zl,zr=(self.height(pos(u,0,d),z)+.024 for u in (a,b))
            if max(abs(lo-zl),abs(lo-zr))<.31:
                add([(a,lo,.011),(a,zl,d),(b,zr,d),(b,lo,.011)],[(0,1,2,3)],[1])
                self.stats['access_apron']+=1
        if l<5.25 or road<5.0 or h%5>2 or self.stats['grille']>=CAP['grille']:return
        a,b=max(.14,mid-2.3),min(l-.14,mid+2.46)
        if min(mid-a,b-mid)<1.33 or not self.open_rectangle(bid,pos,a-.025,b+.025,d-.12,d+.12):return
        lcap,rcap=mid-.68,mid+.68
        for low,high in ((a,lcap),(rcap,b)):
            ht=self.height(pos((low+high)/2,0,d),z)
            if abs(ht-z)>.36:return
        for low,high in ((a,lcap),(rcap,b)):
            ht=self.height(pos((low+high)/2,0,d),z)
            box(low,high,ht-.033,ht+.26,d-.083,d+.083,0)
            box(low-.025,high+.025,ht+.26,ht+.314,d-.105,d+.105,1)
            box(low+.058,high-.058,ht+.79,ht+.832,d-.03,d+.03,5)
            seg=ceil((high-low)/.19)
            for j in range(1,seg):
                x=low+(high-low)*(j/seg)
                box(x-.014,x+.014,ht+.32,ht+.814,d-.023,d+.023,5)
            for x in (low+.065,high-.065):
                box(x-.048,x+.048,ht-.024,ht+.96,d-.063,d+.063,2)
        self.stats['grille']+=1
