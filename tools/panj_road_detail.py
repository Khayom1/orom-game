"""Authored Panj road markings for major mapped corridors; never survey claims."""
import math

def decorate(data,add,elev,mat,mats):
    slot=len(mats)
    mats.append(mat('Faded warm-white road paint',(.59,.555,.47),.67))
    dashed=0;count=0
    for r in data['roads']:
        if r['lane_count']!=2 or r['osm_tags'].get('highway') not in {'primary','tertiary'}:continue
        if r['display_material'] not in {'asphalt','planned_asphalt','paved','concrete'}:continue
        points=r['points']; # inset from every OSM way endpoint to avoid painting into junctions.
        segs=[(p,q,math.hypot(q[0]-p[0],q[1]-p[1])) for p,q in zip(points,points[1:])]
        segs=[r for r in segs if r[2]>.05]
        total=sum(r[2] for r in segs)
        if total<24:continue
        count+=1;s=0.
        for p,q,L in segs:
            dx=(q[0]-p[0])/L;dy=(q[1]-p[1])/L
            start=max(8.,s);stop=min(total-8.,s+L)
            n=math.floor((start-8.)/7.)
            while 8.+7.*n<stop:
                lo=max(start,8.+7.*n);hi=min(stop,10.35+7.*n)
                if hi-lo>.36:
                    pts=[]
                    for m,o in ((lo,.065),(lo,-.065),(hi,-.065),(hi,.065)):
                        px=p[0]+dx*(m-s)-dy*o;py=p[1]+dy*(m-s)+dx*o
                        pts.append((px,py,elev(px,py)+.079))
                    x,y=pts[0][:2];add(f'Markings_{math.floor(x/512)}_{math.floor(y/512)}',pts,[(0,1,2,3)],[slot])
                    dashed+=1
                n+=1
            s+=L
    return {'designed_center_dashes':dashed,'major_way_segments_annotated':count,'surveyed':False}

def sidewalks(data,add,elev,mat,mats):
    """Design curb/sidewalk bays only where the mapped street actually has room.
    No existing mapped centerline/building outline is moved."""
    k=len(mats)
    mats.extend([mat('Pale clean sidewalk concrete',(.39,.385,.361),.8),
       mat('Panj precast curb, vertical face',(.31,.305,.284),.82),
       mat('Sidewalk expansion joint',(.23,.23,.212),.84)])
    rds=[]; boxes=[]
    for r in data['roads']:
       for p,q in zip(r['points'],r['points'][1:]):
          if math.hypot(q[0]-p[0],q[1]-p[1])>.15:rds.append((r['id'],*p[:2],*q[:2],r['design_width_m']/2))
    for b in data['buildings']:
       boxes.append((min(p[0] for p in b['ring']),min(p[1] for p in b['ring']),max(p[0] for p in b['ring']),max(p[1] for p in b['ring'])))
    from collections import defaultdict
    grid=defaultdict(list); house=defaultdict(list);cell=35.
    def add_to(g,box,item):
        ax,ay,bx,by=box
        for x in range(math.floor(ax/cell),math.floor(bx/cell)+1):
            for y in range(math.floor(ay/cell),math.floor(by/cell)+1):g[x,y].append(item)
    for ident,ax,ay,bx,by,hw in rds:add_to(grid,(min(ax,bx)-hw-3,min(ay,by)-hw-3,max(ax,bx)+hw+3,max(ay,by)+hw+3),(ident,ax,ay,bx,by,hw))
    for box in boxes:
        ax,ay,bx,by=box;add_to(house,(ax-1,ay-1,bx+1,by+1),box)
    def sd(px,py,ax,ay,bx,by):
        dx,dy=bx-ax,by-ay; q=dx*dx+dy*dy;u=min(1,max(0,((px-ax)*dx+(py-ay)*dy)/q))
        return math.hypot(px-ax-u*dx,py-ay-u*dy)
    nslabs=0;nroads=set()
    for r in data['roads']:
       if r['osm_tags'].get('highway') not in {'primary','tertiary'} or r['lane_count']!=2:continue
       if r['display_material'] not in {'asphalt','planned_asphalt','concrete','paved'}:continue
       hw=r['design_width_m']/2
       for p,q in zip(r['points'],r['points'][1:]):
        L=math.hypot(q[0]-p[0],q[1]-p[1])
        if L<7.4:continue
        dx=(q[0]-p[0])/L;dy=(q[1]-p[1])/L
        for sign in (-1,1):
          nx,ny=-dy*sign,dx*sign
          for i in range(int((L-3)/1.8)):
            u=1.5+1.8*i; v=min(L-1.5,u+1.78)
            if v-u<1.5:continue
            corners=[(p[0]+dx*d+nx*o,p[1]+dy*d+ny*o) for d,o in ((u,hw+.06),(v,hw+.06),(v,hw+1.76),(u,hw+1.76))]
            mx=sum(p[0] for p in corners)/4.;my=sum(p[1] for p in corners)/4.
            # No sidewalks across open agricultural corridors. A 23 m
            # frontage check keeps the design in built-up blocks.
            gx,gy=math.floor(mx/cell),math.floor(my/cell)
            if not any(math.hypot(max(0,l-mx,mx-h),max(0,b-my,my-t))<23.
                       for dx0 in (-1,0,1) for dy0 in (-1,0,1)
                       for l,b,h,t in house[gx+dx0,gy+dy0]):continue
            # Inset at intersections, avoid crossing a second roadway and leave
            # existing footprints clear. A clear site can still be an estimate.
            if any(any(l-.18<=xx<=h+.18 and b-.18<=yy<=t+.18 for l,b,h,t in house[math.floor(xx/cell),math.floor(yy/cell)]) or
                any(ident!=r['id'] and sd(xx,yy,ax,ay,bx,by)<rw+.22 for ident,ax,ay,bx,by,rw in grid[math.floor(xx/cell),math.floor(yy/cell)])
                for xx,yy in (*corners,(mx,my))):continue
            vv=[(xx,yy,elev(xx,yy)+.18) for xx,yy in corners]
            vv += [(xx,yy,elev(xx,yy)+.04) for xx,yy in corners]
            f=[(0,1,2,3),(0,4,5,1),(2,6,7,3),(1,5,6,2),(3,7,4,0)]
            if sign<0:f=[tuple(reversed(face)) for face in f]
            add(f'Curbs_{math.floor(mx/512)}_{math.floor(my/512)}',vv,f,[k,k+1,k+1,k+2,k+2])
            nslabs+=1;nroads.add(r['id'])
    return {'authored_sidewalk_panels':nslabs,'arterial_ways_with_sidewalk_sections':len(nroads),'unverified_design':True}
