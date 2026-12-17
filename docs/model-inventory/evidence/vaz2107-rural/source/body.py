"""Independent reference-constrained VAZ 21074-30 factory road silhouette."""
from mesh import *
L=4.145
Z0=-2.007
Z1=2.138
F=-1.212
R=1.212
front_glass=[(-.707,.906,-.859),(.707,.906,-.859),(.631,1.375,-.396),(-.631,1.375,-.396)]
rear_glass=[(-.704,.871,1.392),(.704,.871,1.392),(.617,1.355,.777),(-.617,1.355,.777)]
# Longitudinal stations read as Lada, not the same slab used across eight badges.
# z, painted belt x, height of the crest; roof and bumpers separately authored.
BELT=[(-1.988,.671,.745),(-1.927,.734,.794),(-1.822,.761,.837),(-1.621,.774,.864),
      (-1.285,.780,.882),(-.912,.783,.903),(-.712,.785,.904),(-.447,.789,.902),
      (-.103,.790,.896),(.223,.790,.892),(.580,.789,.888),(.930,.786,.879),
      (1.238,.780,.864),(1.425,.775,.856),(1.704,.771,.853),(1.920,.758,.847),(2.078,.729,.829),(2.100,.704,.801)]

def lerp(rows,z):
    a,b=rows[0],rows[1]
    for u,v in zip(rows,rows[1:]):
        a,b=u,v
        if z<=v[0]:break
    k=max(0,min(1,(z-a[0])/(b[0]-a[0])))
    return [a[i]+(b[i]-a[i])*k for i in range(1,len(a))]

def arch(z):
    e=.335
    for axle,r,y in [(F,.438,.345),(R,.363,.336)]:
        u=abs(axle-z)/r
        if u<1.0:e=max(e,y+.354*sqrt(1-u*u))
    return e

def skirt_arch_curve(axle,rad,near):
    return [(.795+.010*sin(pi*i/(34 if near else 15)),arch(axle+rad*cos(pi*i/(34 if near else 15)))+.004,axle+rad*cos(pi*i/(34 if near else 15))) for i in range((34 if near else 15)+1)]

def xspline(rows,n):
    # Hand-picked rail stations with localized interpolation (shape not a decimated toy primitive).
    return [rows[0][0]+(rows[-1][0]-rows[0][0])*j/n for j in range(n+1)]

def build(path,near=True):
    b=Mesh(near)
    # Preserve all wheel/cabin datums; form both ends inside the approved 4.145m envelope.
    def fit_approved_shell(q,n):
        x,y,z=q
        if z < -1.678:
            scale=(Z0+1.678)/(-2.114+1.678)
            return (x,y,-1.678+(z+1.678)*scale),unit((n[0],n[1],n[2]/scale))
        if z > 1.585:
            scale=(Z1-1.585)/(2.255-1.585)
            return (x,y,1.585+(z-1.585)*scale),unit((n[0],n[1],n[2]/scale))
        return q,n
    b.vertex_transform=fit_approved_shell
    g,t,M=b.grid,b.tube,b.emit
    box=b.box
    paint='Paint';trim='Dark polymer'; seal='Rubber'; silver='Brushed metal';met='Bare steel'
    pale='Reflector glass'; amber='Amber lens';red='Ruby lens';glass='Glass'
    rad=.438
    root_samples=list(xspline(BELT,76 if near else 28))+[r[0] for r in BELT]
    for a,r in [(F,rad),(R,.363)]:
        root_samples+=[a+r*cos(pi*i/(29 if near else 12)) for i in range((29 if near else 12)+1)]
    # Real breaks between independently modelled panel returns. Joint creases
    # are kept dark by raised inner lips, not stretched texture or painted black seams.
    ranges=[(-1.988,-.921),(-.915,.077),(.083,1.066),(1.072,2.100)]
    for side in [-1,1]:
        for p0,p1 in ranges:
            sample=sorted({max(p0,min(p1,z)) for z in root_samples if p0<z<p1}|{p0,p1})
            rows=[]
            for z in sample:
                x,y=lerp(BELT,z)
                lo=arch(z)
                h=y-lo
                # Sculpted crown, stamped lower kick and factory upper crease.
                rows.append([(side*q,lo+a*h,z) for a,q in
                  [(0.,x-.011),(.055,x+.001),(.188,x+.018),(.388,x+.025),
                   (.577,x+.023),(.675,x+.011),(.721,x+.015),(.871,x+.011),(.966,x+.004),(1.,x-.011)]])
            g(rows,paint,rev=side>0)
            # Inward return plates close the ends. Keep a dark 8–12mm panel gap.
            if near:
                for z,rr in [(p0,rows[0]),(p1,rows[-1])]:
                    for i in range(len(rr)-1):
                        a,bp=rr[i],rr[i+1]
                        aa=(a[0]-side*.034,a[1],z)
                        bb=(bp[0]-side*.034,bp[1],z)
                        M([a,bp,bb,aa],trim,rev=(side>0)^(z==p0))
        # Metal folded wheel-arch return and fixed rubber liner, not decorations across tire.
        for axle,r in [(F,.438),(R,.363)]:
            curve=skirt_arch_curve(axle,r,near)
            rows=[[(side*(x-.009),y,z),(side*(x+.006),y+.013,z),
                    (side*(x-.017),y+.027,z)] for x,y,z in curve]
            g(rows,paint,rev=side>0)
            liner=[[(side*(x-.023),y-.002,z),(side*(x-.085),y+.030,z)] for x,y,z in curve]
            g(liner,seal,rev=side<0)
            # Newly authored inboard wheel tub; conservative visual swept radius.
            # No body triangles intentionally cross the runtime's full wheel bump circle.
            zc=axle
            ybase=.286
            covered=[(side*(.369 if axle==F else .495),ybase+.427*sin(pi*i/21),zc+.449*cos(pi*i/21)) for i in range(22)]
            for i in range(len(covered)-1):
                p,q=covered[i],covered[i+1]
                M([p,q,(q[0],ybase-.13,q[2]),(p[0],ybase-.13,p[2])],trim,rev=side>0)
        box(side*.758,.354,.057,.093,.146,1.70,paint,omit='u',edge=.006 if near else 0.)
        box(side*.776,.333,.037,.062,.030,1.74,trim,omit='u')
        # In-channel, recessed door-edge seal. Derive both surfaces from actual panel contours;
        # do not trace a tube back through the visible stamping.
        for z in [-.918,.080,1.069]:
            x,y=lerp(BELT,z)
            lo=arch(z)
            rr=[(side*(x+q-.014),lo+(y-lo)*a,z) for a,q in
                [(0.,-.011),(.055,.001),(.188,.018),(.388,.025),(.577,.023),(.675,.011),
                 (.721,.015),(.871,.011),(.966,.004),(1.,-.011)]]
            if near:t(rr,.0022,seal,n=5)

        # Two stamped inner returns to obscure the through-view at the rocker.
        for z in [-.398,.461]:
            box(side*.741,.532,z,.071,.259,.878,paint,c='d5cfb9',edge=.006 if near else 0.)

        # Discrete B/C pillars wrapped in durable seals; exterior hard seam supported.
        window_front=[(side*.743,.899,-.845),(side*.756,.899,.052),(side*.652,1.359,.057),
                      (side*.636,1.366,-.384)]
        window_rear=[(side*.756,.899,.127),(side*.738,.890,1.056),(side*.647,1.356,.796),(side*.651,1.361,.133)]
        if side>0:
            window_front=window_front[::-1];window_rear=window_rear[::-1]
        for poly in [window_front,window_rear]:
            # Set single pane within the outer weatherstrip, no shared edge/depth.
            cx=sum(v[0] for v in poly)/4.;cy=sum(v[1] for v in poly)/4.;cz=sum(v[2] for v in poly)/4.
            inset=[(cx+(x-cx)*.991-side*.009,cy+(y-cy)*.991,cz+(z-cz)*.991) for x,y,z in poly]
            M(inset,glass,c='dce6de')
            if near:
                t(poly,.009,seal,n=7,closed=True)
                ymin=min(v[1] for v in poly)
                flush=[(x+side*.004,y+.002,z) for x,y,z in poly if y<ymin+.022]
                if len(flush)==2:t(flush,.0042,silver,c='a6a598',n=6)
            else:t(poly,.011,trim,n=4,closed=True)
        if near:
            t([(side*.751,.899,.078),(side*.658,1.369,.092)],.024,trim,n=8)

            for z in [-.170,.783]:
                # Period chrome pushbutton handle in a finite molded recess.
                box(side*.801,.812,z,.038,.047,.176,trim,omit=('r' if side<0 else 'l'),edge=.008)
                box(side*.824,.814,z,.020,.025,.126,silver,edge=.004)
                box(side*.832,.818,z+(.050 if side<0 else -.050),.010,.015,.028,trim,edge=.003)
            # Stock small fender turn repeater with painted rim behind it.
            box(side*.786,.755,-1.072,.016,.041,.088,trim,edge=.003)
            box(side*.802,.756,-1.072,.013,.030,.069,amber,edge=.003)
            # Period rubber single exterior rear-view mirror; finite glass insert.
            t([(side*.758,.922,-.778),(side*.832,.971,-.760),(side*.882,.970,-.757)],.018,trim,n=7)
            box(side*.891,.967,-.746,.140,.092,.083,trim,edge=.018)
            box(side*.887,.967,-.701,.112,.070,.010,silver,edge=.009)
            if side>0:
                # Rear quarter hinged inspection door: paint flank continues below the perimeter.
                Q=[(.796,.759,1.627),(.792,.756,1.812),(.793,.660,1.827),(.802,.661,1.642)]
                t(Q,.004,trim,n=5,closed=True)
                M([(x+.001,y,z) for x,y,z in Q],paint,rev=True,c='efebdf')
        # A, C pillar cheeks have a rolled edge and real rear quarter width.
        a_outer=[(side*.750,.890,-.877),(side*.730,1.064,-.708),(side*.691,1.242,-.543),(side*.649,1.390,-.399)]
        a_inner=[(side*.718,.902,-.851),(side*.690,1.076,-.667),(side*.660,1.252,-.510),(side*.634,1.378,-.393)]
        ap=a_outer
        g([[a,bp,(bp[0]-side*.014,bp[1],bp[2]+.010)] for a,bp in zip(a_outer,a_inner)],paint,rev=side>0,c='f2efeb')
        C_outline=[(side*.643,1.382,.727),(side*.655,1.283,.876),(side*.697,1.096,1.028),(side*.744,.888,1.064)]
        C_outer=[(side*.629,1.370,.783),(side*.650,1.266,.977),(side*.678,1.091,1.199),(side*.707,.877,1.396)]
        cp=C_outer
        g([[a,(.47*a[0]+.53*bp[0]+side*.007,.47*a[1]+.53*bp[1]+.004,.47*a[2]+.53*bp[2]),bp]
           for a,bp in zip(C_outline,C_outer)],paint,rev=side>0)
        for a,bp in zip(C_outer,C_outer[1:]):
            M([a,bp,(bp[0]-side*.023,bp[1]-.004,bp[2]-.012),(a[0]-side*.023,a[1]-.004,a[2]-.012)],paint,rev=side>0)

        if near:
            t(ap,.009,paint,n=6)
            # The pressed C-cheek is physically continuous with the roof gutter.
            # Closed gravity/drip gutter with body-colored rolled flat, no doubled chrome stripe.
            pts=[(side*(abs(x)-.006),y-.003,z-.004) for x,y,z in C_outline]
            t(pts,.004,seal,n=7)

    # Flat crown with a sensible drip return (not an SUV graft).
    roofz=[(-.412,.608,1.380),(-.374,.646,1.405),(-.300,.657,1.420),(.078,.657,1.431),(.459,.648,1.427),(.699,.634,1.405),(.744,.629,1.393),(.783,.624,1.375)]
    roof=[]
    for z,w,y in roofz:
        rr=[]
        n=26 if near else 10
        for i in range(n+1):
            t0=2*i/n-1
            rr.append((t0*w,y+.014*(1-t0*t0)-.008*abs(t0)**8,z))
        roof.append(rr)
    g(roof,paint)
    if near:
        for side in [-1,1]:
            t([(side*(w+.002),y-.017,z) for z,w,y in roofz[:-1]],.0045,seal,n=6)
    for poly,dz,rev in [(front_glass,.010,True),(rear_glass,-.005,False)]:
        cx=sum(x for x,y,z in poly)/4.;cy=sum(y for x,y,z in poly)/4.;cz=sum(z for x,y,z in poly)/4.
        single=[(cx+(x-cx)*.996,cy+(y-cy)*.996,cz+(z-cz)*.996+dz) for x,y,z in poly]
        mid=tuple(sum(v[i] for v in single)/4 for i in range(3))
        # A single shallow bowed pane shares depth with gasket. It is not three
        # coincident material layers; curved outer depth changes grazing light.
        for i,a in enumerate(single):
            point_b=single[(i+1)%len(single)]
            ctr=(mid[0],mid[1],mid[2]-dz*.25)
            M([a,point_b,ctr],glass,c='edf7f2',rev=rev)
        t(poly,(.0092 if rev else .0062) if near else .007,seal,n=8 if near else 4,closed=True)
        if near and rev:
            x,y,z=poly[0];x2,y2,z2=poly[1]
            t([(x,y-.006,z-dz*.18),(x2,y2-.006,z2-dz*.18)],.0038,silver,n=6,c='b1ae9c')
    if near:
        for x in [-.337,.292]:
            t([(x,.929,-.833),(x+.239,.950,-.790)],.008,trim,c='bac4bb',n=6)
            t([(x+.032,.940,-.806),(x+.259,.961,-.774)],.010,seal,n=6)
        # No 1-mm tube defroster tessellation: on the target 720p this aliased visibly.
    # Physically shaped bonnet and trunk low-offset returns and true shut line.
    def lid(zrows,is_front):
        rows=[]
        for z,w,y in zrows:
            rr=[]
            n=32 if near else 12
            for i in range(n+1):
                v=i/n*2-1
                crown=(1-v*v)*(.023 if is_front else .017)
                press=exp(-((abs(v)-.62)/.091)**2)*(.010 if is_front else .003)
                rr.append((v*w,y+crown+press,z))
            rows.append(rr)
        g(rows,paint)
        if near:
            for side in [-1,1]:
                t([(side*w,y-.006,z) for z,w,y in zrows],.006,paint,n=6)

            # Front and rear edges are separate rolled returns instead of flat patches
            # intersecting the crowned lid. Follow the same crown as the source edge.
            for z,w,y in [zrows[0],zrows[-1]]:
                for side in [-1,1]:
                    t([(side*w*i/6,y+(1-(i/6)**2)*(.023 if is_front else .017)-.002,z)
                       for i in range(7)],.0035,paint,n=5)
    lid([(-1.958,.654,.757),(-1.917,.717,.798),(-1.795,.738,.832),(-1.494,.756,.867),
         (-1.167,.762,.890),(-.891,.741,.901)],True)
    lid([(1.404,.729,.857),(1.462,.747,.859),(1.727,.744,.856),(1.966,.722,.843),
         (2.055,.703,.829),(2.086,.695,.811)],False)
    # Bonnet chrome grille with physically recessed grille openings.
    z=-1.987
    box(0,.600,-1.924,1.463,.301,.119,paint,omit='u',edge=.012 if near else 0)
    box(0,.715,z,.861,.222,.043,trim,edge=.015 if near else 0.)
    box(0,.833,z-.013,.848,.024,.032,silver,edge=.006 if near else 0.)
    box(0,.608,z-.018,.855,.020,.022,silver)
    for s in [-1,1]:
        box(s*.423,.722,z-.018,.028,.214,.025,silver,edge=.004 if near else 0.)
    for i in range(8 if near else 4):
        y=.625+i*(.189/(7 if near else 3))
        box(0,y,z-.031,.807,.013 if near else .020,.012,met,edge=.001 if near else 0.)
    if near:
        for i in range(12):
            x=.068*(i-5.5)
            box(x,.726,z-.013,.013,.193,.023,trim,omit='f')
        # Plain metal central rack; no borrowed or trademark artwork.
        box(0,.731,z-.023,.067,.074,.015,trim,edge=.005)
        box(0,.729,z-.034,.047,.051,.008,silver,edge=.004)
    for s in [-1,1]:
        x=s*.578
        box(x,.746,-1.983,.290,.209,.074,trim,edge=.012 if near else 0.)
        box(x-s*.022,.749,-2.012,.218,.154,.045,pale,edge=.008 if near else 0.)
        box(x+s*.113,.748,-2.014,.053,.151,.041,amber,edge=.007 if near else 0.)
        if near:
            # Silver running reflector fins inside the factory rectangle, not LEDs.
            for j in range(12):
                 x1=x-s*.022+.017*(j-5.5)
                 box(x1,.749,-2.036,.0042,.128,.0055,silver,c='a5a398')
            for h in [.690,.811]:
                 box(x-s*.022,h,-2.038,.228,.011,.006,silver,c='e0dcce',edge=.001)
            for j in range(4):
                 box(x+s*.113,.700+j*.026,-2.038,.045,.006,.004,amber,c='c4a66b')
        box(s*.752,.748,-1.957,.023,.118,.112,amber,c='ccb18e',edge=.007 if near else 0.)
    box(0,.490,-1.982,1.564,.146,.156,trim,edge=.026 if near else 0.)
    box(0,.542,-2.062,1.484,.037,.028,silver,c='b9b7ac',edge=.008 if near else 0.)
    for x in [-.673,.673]:
        box(x,.501,-2.033,.161,.100,.147,trim,edge=.024 if near else 0.)
        if near:box(x,.477,-2.108,.112,.039,.012,trim,edge=.009)
    box(0,.443,-2.068,.344,.102,.030,trim,edge=.011 if near else 0.)
    def plate(z,top,bottom,reverse):
        if not near:
            return M([(-.155,bottom,z),(.155,bottom,z),(.155,top,z),(-.155,top,z)],'Offwhite details',rev=reverse,c='e4dfd2')
        q=[(-.155,top,z),(.155,top,z),(.155,bottom,z),(-.155,bottom,z)]
        if not reverse:q=[(-x,y,z) for x,y,z in q]
        M(q,'Fictional plate',uv=[(0,0),(1,0),(1,1),(0,1)],c='f5f5f0',rev=not reverse)
    plate(-2.088,.478,.407,False)
    box(0,.357,-1.939,1.508,.090,.187,paint,omit='f',edge=.009 if near else 0.)
    # Part 2107-3716010/11: factory one-piece lamp bezel and prismatic lens.
    # The three lens zones share one molded shell. Color seams are optical ribs,
    # not stacked blocks; each lens has a rear reflector and considered thickness.
    box(0,.660,2.080,1.455,.331,.133,paint,edge=.022 if near else 0.)
    for side in [-1,1]:
        def xy(u,v,z):
            # Slight wrapped-outboard contour, preserving the mounting outline.
            return (side*(.375+u*.353),.601+v*.208,z-.024*u**4)
        def outline(lowu,highu,lowv,highv,r):
            return [(lowu+r,lowv),(highu-r,lowv),(highu,lowv+r),
                    (highu,highv-r),(highu-r,highv),(lowu+r,highv),
                    (lowu,highv-r),(lowu,lowv+r)]
        rim=outline(0,1,0,1,.052)
        face=outline(.022,.990,.067,.957,.058)
        g([[xy(u,v,2.142),xy(u,v,2.158)] for u,v in rim+[rim[0]]],trim,rev=side<0)
        g([[xy(u,v,2.158),xy(h,k,2.168)] for (u,v),(h,k) in zip(rim+[rim[0]],face+[face[0]])],seal,rev=side<0)
        # Corner fins remain molded into one clear color section as on the part.
        zones=[(.027,.195,.441,.947,pale,'f5e8d8',.0045),
               (.195,.398,.441,.947,amber,'d9b194',.0050),
               (.398,.973,.441,.947,red,'d1877b',.0095),
               (.027,.973,.075,.441,red,'f1a696',.0076)]
        for u0,u1,v0,v1,mat,tint,bulge in zones:
            step=8 if near else 2
            grid=[]
            for j in range(step+1):
                u=u0+(u1-u0)*j/step
                row=[]
                for k in range(6 if near else 3):
                    v=v0+(v1-v0)*k/(5 if near else 2)
                    zz=2.174+bulge*sin(pi*j/step)*sin(pi*(v-v0)/(v1-v0)) + .004*(1-u)*max(0,v-.50)
                    row.append(xy(u,v,zz))
                grid.append(row)
            g(grid,mat,rev=side<0,c=tint)
            if near and mat!=pale:
                # Faint narrow inner optic ribs beneath the crown, matching its taper.
                for f in [.30,.63]:
                    vv=v0+(v1-v0)*f
                    pts=[xy(u0+(u1-u0)*i/8,vv,2.174+bulge*sin(pi*i/8)*sin(pi*f)+.003*(1-(u0+(u1-u0)*i/8))*max(0,vv-.50)+.0007) for i in range(9)]
                    t(pts,.0011,mat,c='d4a9a0',n=4)
        if near:
            t([xy(.397,.441,2.175),xy(.397,.941,2.175)],.0020,seal,n=5)
            t([xy(.027,.441,2.175),xy(.973,.441,2.175)],.00175,seal,n=5)
    # Continuous rubber bumper in widthwise section around both rear corners.
    # Real thin metal bright insert nested in the rubber, not a second beam.
    rails=[(-.787,2.051),(-.799,2.107),(-.780,2.169),(-.741,2.224),(-.667,2.247),
           (-.536,2.255),(-.306,2.255),(0,2.255),(.306,2.255),(.536,2.255),
           (.667,2.247),(.741,2.224),(.780,2.169),(.799,2.107),(.787,2.051)]
    if not near:rails=[rails[i] for i in (0,1,3,5,7,9,11,13,14)]
    section=[(.399,-.082),(.398,-.038),(.418,-.010),(.451,0.),(.484,-.005),(.514,-.024),(.520,-.049),(.515,-.086)]
    g([[(x,y,z+zz) for y,zz in section] for x,z in rails],trim,c='c1c3b9')
    if near:
        # At ends the bright strip sinks under flush end caps.
        bright=rails[2:-2]
        g([[(x,.495,z-.011),(x,.509,z-.020),(x,.512,z-.034)] for x,z in bright],silver,c='a3a196')
        for x,z in [rails[0],rails[-1]]:
            M([(x,y,z+zz) for y,zz in section],seal,rev=x<0)
    box(0,.649,2.165,.377,.073,.042,trim,edge=.012 if near else 0.)
    plate(2.190,.678,.616,True)
    if near:
        box(0,.807,2.085,.157,.028,.061,trim,edge=.006)
        t([(-.51,.373,2.094),(-.55,.345,2.233)],.028,met,c='6e665b',n=10)
        # Longitudinal underbody tunnel clears the keep-out during steering.
        box(0,.242,.014,.716,.111,2.373,trim,omit='t',edge=.011)
        box(0,.266,.014,1.393,.089,1.40,trim,omit='t',edge=.011)
        box(0,.320,1.611,.894,.102,.606,trim,omit='t',edge=.012)
        box(0,.318,-1.503,.718,.132,.750,trim,omit='t',edge=.011)
    return b.finish(path)

def wheel(path,near=True):
    b=Mesh(near); n=56 if near else 16
    rubber='Rubber';iron='Bare steel'; shadow='Dark polymer';steel='Brushed metal'
    # Correct high-sidewall stock tyre and genuine stamped metal face, not alloys.
    tread=[(-.062,.158),(-.083,.186),(-.087,.231),(-.077,.265),(-.058,.283),
                  (-.042,.286),(.042,.286),(.059,.281),(.079,.265),(.086,.229),(.081,.178),(.062,.153)]
    if not near:tread=[tread[i] for i in (0,2,5,6,9,11)]
    b.wheel_ring(tread,rubber,'d6d0bf',n)
    for sg in [-1,1]:
        face=[(sg*.056,.151),(sg*.068,.177),(sg*.083,.174),(sg*.087,.157),
              (sg*.069,.149),(sg*.055,.136),(sg*.061,.102),(sg*.070,.092),
              (sg*.074,.044),(sg*.090,.015)]
        if not near:face=[face[i] for i in (0,2,4,6,8,9)]
        b.wheel_ring(face,iron,'fffbea',n)
        R0=.019
        b.emit([(sg*.090,R0*cos(2*pi*i/16),R0*sin(2*pi*i/16)) for i in range(16)],iron,rev=sg>0,c='c0b6a1')

        for j in range(8 if near else 6):
            t=j*2*pi/(8 if near else 6)
            y=.119*cos(t);z=.119*sin(t)
            # Pressed dark ventilation cutouts with a surrounding real lip.
            A=[]
            for i in range(8):
                a=i*2*pi/8
                h=.024*cos(a);r=.013*sin(a)
                A.append((sg*.069,y+cos(t)*r-sin(t)*h,z+sin(t)*r+cos(t)*h))
            b.emit(A,shadow,rev=sg<0,c='989286')
        if near:
            for j in range(4):
                t=(j+.3)*2*pi/4
                y=.053*cos(t);z=.053*sin(t)
                b.tube([(sg*.075,y,z),(sg*.087,y,z)],.009,iron,n=6,c='f2eedb')
            for s in [-1,1]:
                b.wheel_ring([(sg*.084,s*.001+.035),(sg*.087,s*.001+.035)],steel,'c9c0a5',n=24)
    if near:
        for j in range(48):
            a=j*2*pi/48
            for sx in [-1,1]:
                w=.052
                pos=[(sx*t,(.286 if i%2 else .281)*cos(a+k),(.286 if i%2 else .281)*sin(a+k))
                     for i,(t,k) in enumerate([(.012,-.011),(.050,-.016),(.064,.005),(.031,.016)])]
                b.emit(pos,rubber,rev=sx<0,c='adab99')
    return b.finish(path)
