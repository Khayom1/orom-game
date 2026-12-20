"""Create the vendor-specific market goods, with paired render and collision planning."""
from math import pi, tau, sin, cos, sqrt
from appearance import goods_slot, veg_slot, objects_slot, uv_split

def around(m, x,y,z, steps, n, c, tex, phase=0., aspect=1., wobble=0., cap=None, crown=False):
    """Welded radial shell. Position jitter and PBR skin are authored, not instanced gloss.

    steps are (radius, height, light) from lowest ring to the crown. A return
    path gives bowls and jars an actual lip and a recessed inner surface.
    """
    X,Y,R,B=tex
    top=steps[-1][1];base=steps[0][1]
    if top-base<1e-6:top=max(q[1] for q in steps)
    rings=[]
    for j,(r,h,l) in enumerate(steps):
        p=steps[max(0,j-1)]
        q=steps[min(len(steps)-1,j+1)]
        dy=q[1]-p[1];dr=p[0]-q[0]
        L=sqrt(dy*dy+dr*dr)
        if L<1e-7:dy=1.;L=1.
        ring=[]
        for k in range(n+1):
            angle=(k % n)/n*tau+phase
            f=1+wobble*(.45*sin(3*angle+phase)+.55*cos(5*angle+.7*phase))
            cx,cz=cos(angle),sin(angle)
            pt=(x+r*f*cx,y+h,z+aspect*r*f*cz)
            nm=(cx*dy,dr,cz*dy/aspect)
            ll=sqrt(sum(w*w for w in nm))
            nm=tuple(q/ll for q in nm)
            uv=(X+(R-X)*k/n,B-(B-Y)*j/(len(steps)-1))
            ring.append((pt,nm,uv,l))
        rings.append(ring)
    for j in range(1,len(rings)):
        p=rings[j-1];q=rings[j]
        for k in range(n):
            v=[p[k+1],p[k],q[k],q[k+1]]
            m.face([w[0] for w in v],c,uv=[w[2] for w in v],norm=[w[1] for w in v],ao=[w[3] for w in v])
    if cap is not None:
        U,V,S,T=cap
        ring=rings[-1]
        for k in range(n):
            u=(U+S)/2;v=(V+T)/2
            def tex(k):
                th=k*tau/n
                return u+cos(th)*.5*(S-U),v+sin(th)*.5*(T-V)
            center=(x,y+steps[-1][1]+(.060*steps[-1][0] if crown else 0.),z)
            m.face([center,ring[k+1][0],ring[k][0]],c,dir=(0,1,0),uv=[(u,v),tex(k+1),tex(k)],
                   norm=[(0.,1.,0.),ring[k+1][1],ring[k][1]] if crown else None)

def top_shadow(m, x,y,z, wx,wz, cloth):
    # Dark plane within the solid tray face (not a translucent overlapping object).
    m.flat(x,y,z,wx,wz,'a88b72',cloth)

def merchandise(m,rng,X,Z,a,shop,wood,white,carpet,price,uvselect,tint,pals):
    from math import radians
    z=Z+a*1.515
    box=m.box; face=m.face; panel=m.panel; flat=m.flat
    metal=objects_slot(1)
    fibre=objects_slot(3)
    glaze=objects_slot(0)
    slab=objects_slot(4)
    def jar(x,z,r,col,h,cap='b49757',y=.929,small=False):
        # A low-profile body with printable wrap; no extraneous concentric rings.
        profile=[(.87,0.,.62),(1,.21,.98),(1,1.62,1.0),(.83,1.89,.91),(.83,2.12,.89)]
        if small:
            profile=[(.86,0,.68),(1,.38,1),(.93,1.63,1.02),(.76,2.12,.93)]
        around(m,x,y,z,[(r*u,r*v*h,l) for u,v,l in profile],6 if small else 9,col,glaze,phase=.14)
        m.spin(x,y,z,[(r*.89,2.11*r*h,.83),(r*.89,2.258*r*h,1.04)],6 if small else 8,cap,top=True)
        wid=r*(1.47 if small else 1.32);thick=r*.80
        panel(x,y+r*.89*h,z+a*.985*r,wid,thick,a,price(0 if shop==4 else 5),'edd5a8')
    def pot(x,z,r,col,style,y=.928):
        curves=[
            ((.50,0,.70),(.82,.25,.91),(1,1.13,1.03),(.76,1.48,1.06),(.55,1.86,1),(.66,2.06,.95),(.47,2.11,.79),(.42,1.74,.57)),
            ((.64,0,.74),(1,.599,1),(1.05,.93,1.02),(1.11,1.044,.93),(1.02,1.13,.79),(.81,.77,.56),(.25,.66,.45))]
        profile=curves[style] if y<1 else curves[style][:-1:2]+(curves[style][-1],)
        around(m,x,y,z,[(r*u,r*v,l) for u,v,l in profile],10 if y<1 else 6,col,glaze,phase=.31,wobble=.019)
        if style==0 and y<1 and (col=='2f716c' or col=='9a573e'):
            for t in [1,-1]:
                q=[(x+t*r*.62,y+1.32*r,z),(x+t*r*1.10,y+1.51*r,z),
                   (x+t*r*1.24,y+1.09*r,z),(x+t*r*.94,y+.76*r,z)]
                for v0,v1 in zip(q,q[1:]):
                    m.beam(v0,v1,r*.165,col,r*.148,glaze)
    def scale(x,iz,heading):
        tint_='33696b' if heading>0 else '4e6759'
        box(x,.993,iz,.411,.128,.356,tint_,metal,'FBLRU',ao=(.58,.58,.93,.93))
        box(x,1.106,iz-a*.04,.172,.116,.13,'889891',metal,'FBLR')
        around(m,x,1.169,iz-a*.044,[(.12,0,.67),(.251,.085,1.02),(.254,.104,1.08),(.223,.099,.92),(.121,.051,.68)],14,
               'c7c3b4',metal,aspect=.744,cap=metal)
        panel(x,.993,iz+a*.179,.287,.066,a,metal,'1f3632')
        panel(x,.998,iz+a*.180,.106,.031,a,price(6),'9fc6ac')
        for q in [-1,1]:
            panel(x+q*.099,.988,iz+a*.182,.031,.019,a,white,'8eaa8d')
    def crumb(x,y,iz,r,style,theta,final=True,small=False):
        profile=[(.82,0,.67),(1,.16,.83),(1,.29,1.01),(.83,.42,1.03),(.59,.46,1.0),(.47,.33,.86)]
        if not final or small:
            profile=[(.83,0.0,.64),(1,.162,1.01),(.84,.377,1.06)]
        around(m,x,y,iz,[(r*u,r*v,h) for u,v,h in profile],(6 if small else 8) if not final or small else 12,
               'efe2c0' if style else 'ead3aa', goods_slot(7),phase=theta,aspect=.91,wobble=.037,
               cap=slab if final and not small else None)
    def stock_crate(x,iz,y,w,d,f,angle,liner=False):
        # Transform every slat consistently. Depth and 3 cm height differences
        # make the layers readable, while the display never enters public lanes.
        c=cos(angle);s=sin(angle)
        def trans(px,py,pz):return (x+px*c-pz*s,py,iz+px*s+pz*c)
        def slabface(v,mat,tex):
            face([trans(*p) for p in v],mat,tex)
        lo=-w/2;hi=w/2;b=-d/2;t=d/2
        for step in [0,1]:
            base=y+.008+step*.078
            top=base+.065
            mat='ad8358' if step else '926640'
            slabface([(lo,base,t),(hi,base,t),(hi,top,t),(lo,top,t)],mat,wood)
            slabface([(hi,base,b),(lo,base,b),(lo,top,b),(hi,top,b)],mat,wood)
            slabface([(hi,base,t),(hi,base,b),(hi,top,b),(hi,top,t)],mat,wood)
            slabface([(lo,base,b),(lo,base,t),(lo,top,t),(lo,top,b)],mat,wood)
            # The end grain is visible at the lip.
            slabface([(lo,top,t),(hi,top,t),(hi,top,t-.036),(lo,top,t-.036)],'b08b59',wood)
            slabface([(lo,top,b+.036),(hi,top,b+.036),(hi,top,b),(lo,top,b)],'a78550',wood)
        slabface([(lo+.031,y+.108,t-.026),(hi-.031,y+.108,t-.026),(hi-.031,y+.108,b+.026),(lo+.031,y+.108,b+.026)],'c4b397',veg_slot(f))
        if liner:
            # Undyed washable stall cloth protects the scallions/radishes from
            # the old vegetable slats. Small fitted lip, not a sign or emitter.
            for j in range(5):
                l=lo+.022+(w-.044)*j/5;rh=lo+.022+(w-.044)*(j+1)/5
                y0=y+.133+.013*sin(j*2.70);y1=y+.133+.013*sin((j+1)*2.7)
                d0=b+.018;d1=b+.118
                face([trans(l,y+.111,t-.024),trans(rh,y+.111,t-.024),trans(rh,y1,d1),trans(l,y0,d1)],'e1ddc6' if j%3 else 'd5d0ba',objects_slot(3),(0,1,0))
                face([trans(l,y0,d1),trans(rh,y1,d1),trans(rh,y+.168,d0),trans(l,y+.169,d0)],'d3ceb2',objects_slot(3),(0,1,0))
        # An opaque dark card side represents the closed under-tray interior.
        for px in [lo+.031,hi-.031]:
            for pz in [b+.023,t-.023]:
                dx,yy,dz=trans(px,y+.079,pz)
                box(dx,yy,dz,.03,.16,.035,'8c6135',objects_slot(2),'FBLRU',ao=(.64,.64,.91,.91))
        return trans
    from counter_profiles import vegetable, upright_non
    def fruit(x,y,z,r,f,phase,hero=False,display=None):
        variant='fffaf2' if f in (0,1,2,5) else 'f1dfc6'
        dim=rng.uniform(.88,1.02)
        if display:
            vegetable(m,display,x,y,z,r,phase,a,white)
            return
        c=tint(variant,dim)
        n=(11 if f==0 else 10) if hero else 6
        profile=[(.58,0.,.52),(.92,.32,.83),(1,.72,.97),(.73,1.21,1.06),(.32,1.40,1.02)]
        asp=1.
        if f==2:
            profile=[(.57,0,.58),(.92,.24,.86),(1,.64,1.03),(.53,1.20,1.05),(.24,1.65,.97)]
            asp=.88
        elif f==5:
            profile=[(.49,0,.58),(.87,.27,.85),(1,.65,1.04),(.87,1.12,1.08),(.54,1.33,.92)]
            asp=1.40
        elif f>=3:
            profile=[(.67,0,.62),(1,.53,1.04),(.70,1.08,.93)]
            asp=1.1
        if not hero and f<3:
            profile=[profile[0],profile[2],profile[-1]]
        around(m,x,y,z,[(r*u,r*v,l) for u,v,l in profile],n,c,goods_slot(f),phase=phase,aspect=asp,
               wobble=.033 if f<=2 else .061,cap=uv_split(goods_slot(f),.12,.24,.74,.66),crown=hero)
        if hero and f==0:
            cy=y+1.394*r
            pts=[(x+r*.113*cos(phase+k*tau/5),cy,z+r*.113*sin(phase+k*tau/5)) for k in range(5)]
            for k in range(5):
                th=phase+(k+.48)*tau/5
                hi=(x+r*.178*cos(th),cy+r*(.18+.036*sin(k)),z+r*.178*sin(th))
                m.face([pts[k],hi,pts[(k+1)%5]],'7d4227',white,(0,1,0))
            m.face(list(reversed(pts)),'482e1b',white,(0,1,0),uv=[(1970,2000)]*5)
        elif hero and f in (1,2):
            cy=y+r*(1.419 if f==1 else 1.67)
            ang=phase*.57+.88
            q0=(x,cy-r*.015,z);q1=(x+.061*cos(ang),cy+.025,z+.052*sin(ang))
            m.beam(q0,q1,.011,'556333',.006,white)
            # Leaf silhouette on a deliberately irregular branch, normals top.
            lp=(x+.041*cos(ang),cy+.017,z+.043*sin(ang))
            wh=.023
            le=.063
            p=(lp[0]+le*cos(ang),lp[1]+.014,lp[2]+le*sin(ang))
            e1=(lp[0]+.025*cos(ang)+wh*sin(ang),lp[1]+.016,lp[2]+.025*sin(ang)-wh*cos(ang))
            e2=(lp[0]+.033*cos(ang)-wh*sin(ang),lp[1]+.026,lp[2]+.033*sin(ang)+wh*cos(ang))
            m.face([lp,e1,p,e2],'618144',white,(0,1,0),ao=(.72,.87,1.0,1.06))

    for j in range(2):
        xx=X+(-1 if j==0 else 1)*1.8
        shelves=[1.246,1.856] if shop in (3,4,5,7) else [1.412 if shop<2 else 1.277]
        for row,yy in enumerate(shelves):
            if shop==6: continue
            w=3.17 if not row else 2.31+.23*((j+shop)%3)
            box(xx,yy,Z+a*.245,w,.053,.158,'926744',wood,'FBLRUD',ao=(.66,.66,.93,.93))
            for k in [-1,1]:
                box(xx+k*w*.397,yy-.097,Z+a*.212,.053,.168,.107,'805434',wood,'FBLR')
            if shop<=3:
                for k in range(3+(j+shop)%2):
                    xc=xx+(k-(1.+.5*((j+shop)%2)))*.75
                    xz=Z+a*.213
                    f=([2,1,0,4][k%4]+shop+j+row)%7
                    # Thin ornaments keep both stock aisles open to a standing capsule.
                    box(xc,yy+.117,xz,.642,.188,.125,'9a7248',wood,'FBLRU')
                    panel(xc,yy+.206,xz+a*.064,.604,.085,a,uvselect(veg_slot(f),.05,.24,.96,.74),'ae9877')
                    panel(xc,yy+.084,xz+a*.066,.64,.035,a,wood,'aa8155')
                    for h in range(3):
                        if shop==2:
                            crumb(xc+(h-1)*.186,yy+.204,xz,.079,1,.4+k,small=True)
                        else:
                            fruit(xc+(h-1)*.18,yy+.196,xz,.053,f,.9+h)
            elif shop in (4,5,7):
                for k in range(4 if row else 6):
                    x=xx+(k-(1.5 if row else 2.5))*.463+rng.uniform(-.04,.04)
                    xz=Z+a*(.212 if shop==5 else .252)
                    if shop==5:
                        pot(x,xz,rng.uniform(.083,.106),rng.choice(['9a573e','2f716c','8e795d','3e6d6a']),k%2,yy+.026)
                    else:
                        jar(x,xz,rng.uniform(.056,.067),rng.choice(['9e512d','9f7232','b47e2b']),1.,y=yy+.027,small=True)
        # Nonuniform counter goods and exposed utility space in each bay.
        if shop in (0,1,3,7):
            for k in range(4):
                x=xx+(k-1.5)*.799
                if (k,j) == (3,1):
                    scale(x,z,-1 if shop%2 else 1)
                    continue
                if shop==0 and j==1 and k==2:
                    # Cut pomegranate at the scales, presented on ceramic.
                    around(m,x,.932,z,[(.056,0,.64),(.191,.041,1.0),(.196,.054,.96),(.177,.046,.83)],
                           10,'6ea18d',glaze,phase=.41,aspect=1.2,cap=glaze)
                    for sign in (-1,1):
                        px=x+sign*.079
                        pz=z+sign*.109
                        r=.087 if sign>0 else .097
                        around(m,px,.98,pz,[(r*.56,0,.71),(r*.88,.039,.94),(r,.063,1.03),(r*.98,.078,1.02)],
                               8,'fff9ed',goods_slot(0),phase=.31*sign,cap=objects_slot(5))
                    continue
                f={0:([1,0,2,0] if j==0 else [0,0,2,0]),
                   1:[5,2,4,5],
                   3:[3,4,1,3],
                   7:[6,4,6,7]}[shop][k]
                w=rng.uniform(.677,.732)
                d=rng.uniform(.533,.613)
                tr=stock_crate(x,z,.929,w,d,f,rng.uniform(-.05,.051),liner=shop==1 and (j==1 or k==2))
                display=None
                if shop==1:
                    display={0:{1:'pepper',2:'carrot'},1:{0:'onions',1:'radish',2:'coriander'}}[j].get(k)
                for h in range(2):
                    for q in range(3):
                        if q==2 and h==0 and (j+k)%3==0:continue
                        size=rng.uniform(.071,.101) if shop in (0,1) else rng.uniform(.054,.082)
                        x0,y0,z0=tr((q-1)*.208+rng.uniform(-.016,.022),1.035,
                                     (h-.5)*.212+rng.uniform(-.027,.028))
                        fruit(x0,y0,z0,size,f,rng.random()*tau,hero=h==1 and shop in (0,1),display=display)
                if k%2==1 and shop in (0,1):
                    x0,y0,z0=tr(rng.uniform(-.09,.07),1.103,rng.uniform(-.091,.095))
                    fruit(x0,y0,z0,rng.uniform(.088,.103),f,rng.random()*tau,hero=True,display=display)
                if (k+j)%2==0:
                    xy=x+.137
                    box(xy,1.104,z+a*.321,.025,.136,.012,'a17e55',wood,'FBLR')
                    box(xy,1.174,z+a*.324,.166,.081,.022,'2f4740',metal,'FBLRU')
                    panel(xy,1.173,z+a*.336,.157,.077,a,price((shop+j*4+k)%8),'e4ddd0')
        elif shop == 2:
            for k in range(5):
                x=xx+(k-2)*.573+rng.uniform(-.037,.031)
                tray_z=z+rng.uniform(-.064,.049)
                nxt=(j*3+k)%4+1
                rx=.157+rng.random()*.093
                around(m,x,.933,tray_z,[(rx*.89,0, .52),(rx,.061,.98),(rx*.94,.079,.75),(rx*.76,.060,.64)],8,
                    'b08953',fibre)
                for l in range(nxt):
                    cx,cy,cz=x+rng.uniform(-.045,.045),.983+l*.074,tray_z+rng.uniform(-.044,.047)
                    radius,twist=rx*rng.uniform(.83,1.12),rng.random()*tau
                    if k in (1,3) and l+1==nxt:
                        upright_non(m,cx,cy,cz,radius,twist,a,white)
                    else:
                        crumb(cx,cy,cz,radius,k%2,twist,final=l+1==nxt)
        elif shop==4:
            for k in range(6):
                x=xx+(k-2.5)*.465
                if k==0 and j==0:
                    scale(x,z,-1);continue
                for h in range(2 if (k+j)%3 else 1):
                    jar(x+rng.uniform(-.047,.047),z-a*.160+a*h*.334,rng.uniform(.099,.135),
                        rng.choice(['a26525','c07f22','874b24'] if j==0 else ['933630','6d382b','9e4938']),
                        rng.uniform(.82,1.08),rng.choice(['a98448','c0a05c','a97f49']))
        elif shop==5:
            for k in range(6):
                x=xx+(k-2.5)*.502+rng.uniform(-.036,.038)
                c=rng.choice(['9a573e','2f716c','a99671','3e6d6a','805634'])
                pot(x,z-a*(.117 if k%2 else .042),rng.uniform(.150,.205),c,1 if (k+j)%5==1 else 0)
                if k%3==1:
                    pot(x+.073,z+a*.207,.111,'ab9a72',1)
        elif shop==6:
            for k in range(4):
                x=xx+(k-1.5)*.717
                if j==1 and k==1:
                    # A rolled corner with actual visible end grain, spindle and folds.
                    for q in range(3):
                        p=(x-.264,.992+q*.074,z-a*.18+q*a*.174)
                        tip=(x+.278*(.8+q*.1),p[1]+.02*q,p[2]+.047)
                        m.beam(p,tip,.117,pals[(q+j+1)%8],.111,carpet((q+j+1)%8))
                else:
                    for q in range(2+(k+j)%3):
                        c=(shop+k+q+j)%8
                        xc=x+rng.uniform(-.026,.026)
                        y=.974+q*.091
                        box(xc,y,z,.642,.090,.658,pals[c],carpet(c),'FBLR',ao=(.57,.57,.97,.97))
                        panel(xc,y,z+a*.331,.636,.081,a,uvselect(carpet(c),0,.32,1,.4),'d3b99c')
                        if q==1+(k+j)%3:
                            flat(xc,y+.048,z,.642,.658,'fff9e7',carpet(c))
                f=(j*4+k)%8
                ylow=1.345+(.136 if k%2 else 0.)
                yu=2.463-(.102 if k==0 else 0.)
                # Three folds keep the hanging textiles visibly different from
                # a printed wall. The back stays clear of the vendor footprint.
                stack=[0,.20,.53,.81,1.]
                for p,q in zip(stack,stack[1:]):
                    def xy(i,h):
                        return (x+(i-.50)*.621,h,Z+a*(.230+.035*sin(i*12.))
                                +a*(.018*sin(i*7.2) if h<1.8 else 0.))
                    face([xy(p,ylow+.035*sin(p*9)),xy(q,ylow+.035*sin(q*9)),xy(q,yu),xy(p,yu)],
                         'e7d3ae',uvselect(carpet(f),p,0,q,1),(0,0,a),ao=(.85,.72,.95,.91))
                box(x,yu+.019,Z+a*.205,.672,.039,.051,'a4794b',wood,'FBLRU')
                for q in range(5):
                    panel(x+(q-2)*.109,ylow-.028+.017*sin(q*3.1),Z+a*.222,.019,.053,a,white,'ead8ac')
        # Rag draped over sturdy wood, not repeated on each bay.
        if shop in [2,4,5,6] and (shop+j)%2==0:
            x=xx+1.14
            tex=carpet((shop+j+1)%8)
            for k in range(4):
                u=k/4
                v=(k+1)/4
                def point(q,y):return x+(q-.5)*.455,y-(.053*sin(q*pi) if y<.65 else 0),z+a*(.447+.009*sin(q*15))
                face([point(u,.228),point(v,.228),point(v,.918),point(u,.918)],'d5c6a9',
                     uvselect(tex,u,0,v,1),(0,0,a),ao=(.66,.73,.82,.96))

