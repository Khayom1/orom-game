"""Original procedural offset metalwork and utility cabin construction (OROM CC0)."""
from math import sin, cos, pi, sqrt
from mathutils import Vector
PROTECTED={'WheelFL','WheelFR','WheelRL','WheelRR','WiperL','WiperR','Steering','CargoCrate'}
def profile(A,name,group,mat,rows):
    """A pressed skin with a real surface across the panel, not box overlays."""
    verts=[v for row in rows for v in row]
    n=len(rows[0]);f=[]
    for j in range(len(rows)-1):
        for k in range(n-1):
            i=j*n+k;f.append((i,i+n,i+n+1,i+1))
    return A.mesh(name,verts,f,group,mat,smooth=True)

def fit(A):
    B,R,M,P=A.box,A.rod,A.mesh,A.panel
    grey,dark,paint,black,rubber,red,amber=('Galvanised steel','Work graphite','Utility enamel','Screen glass','Rubber','Red lamp','Amber indicator')
    pale='Clear lamp reflector'
    for side in [-1,1]:
        def skin(name,group,mat,yz,offset):
            q=[(side*(x+offset),y,z) for x,y,z in yz]
            if side==1:q.reverse()
            return P(name,q,group,mat,.010,.004)
        # Continuous grown wheel openings, pressed overlapping quarter shoulders and door swage.
        for rear in [False,True]:
            group=('DoorRL' if side<0 else 'DoorRR') if rear else ('DoorFL' if side<0 else 'DoorFR')
            z0,z1=(.338,1.402) if rear else (-.861,.294)
            section=[
               [(side*x,y,z0+(z1-z0)*t) for x,y in [
                    (.950,.054),(.972,.082),(.982,.116),(.987,.154),(.978,.187),(.981,.257),
                    (.988,.319),(.997,.412),(.995,.453),(.985,.486),(.963,.537),(.946,.551)]]
               for t in [0.,.024,.198,.506,.812,.975,1.]]
            # Taper the bulged outer skin into each real seam, away from the rear swing.
            section=[[(a-(side*(.012*(abs(2*(i/(len(section)-1))-1)**2))),b,c) for a,b,c in row] for i,row in enumerate(section)]
            if side>0:section.reverse()
            profile(A,'deep stamped door skin',group,paint,section)
            # Fold back a true lip on all visible boundaries: the door skin moves
            # with the hinge and each edge rolls into a hidden dark seal.
            edge=[(side*.947,.553,z0+.015),(side*.967,.539,z1-.017),
                  (side*.976,.480,z1+.001),(side*.979,.268,z1-.012),
                  (side*.958,.063,z1-.024),(side*.953,.039,z0+.018),
                  (side*.966,.201,z0-.002),(side*.972,.387,z0-.002),
                  (side*.964,.536,z0+.003)]
            def fold(name,edge,outer,inner,color):
                pts=[(x+side*outer,y,z) for x,y,z in edge]+[(x+side*inner,y,z) for x,y,z in edge]
                N=len(edge)
                faces=[(i,(i+1)%N,(i+1)%N+N,i+N) for i in range(N)]
                return M(name,pts,faces,group,color,smooth=True)
            fold('folded visible moving door flange',edge,0.,-.012,paint)
            fold('recessed compressed door gasket',[(x,y-.006,z) for x,y,z in edge],-.014,-.034,dark)
            B('rubber beltline',(side*.946,.553,(z0+z1)*.5),(.027,.026,z1-z0-.016),group,dark,.002)
            # Handle recess is surrounded by stamped body, with a proper aperture lip.
            zz=z1-.196
            B('formed grab pocket',(side*1.003,.434,zz),(.016,.101,.239),group,dark,.016)
            B('brushed handle underside',(side*1.017,.444,zz),(.014,.018,.182),group,grey,.005)
            B('black handle insert',(side*1.025,.471,zz+.028),(.017,.025,.154),group,dark,.007)
            # Black inserts and cloth change the character of the stock door-card rather than only its color.
            B('card wrap',(side*.885,.349,(z0+z1)*.5),(.032,.231,(z1-z0)*.842),group,'Canvas seat',.023)
            B('shaped textile insert',(side*.856,.336,(z0+z1)*.5-.020),(.021,.141,(z1-z0)*.65),group,dark,.023)
            B('release backing',(side*.866,.461,z0+.218),(.027,.064,.186),group,dark,.014)
            for j in range(4):
                zz=z1-.216-j*.019
                B('anti-slip door pocket teeth',(side*.826,.193,zz),(.010,.017,.008),group,dark,.001)
        for z in [-1.55,1.80]:
            group='Chassis'
            rows=[]
            n=22
            for i in range(n+1):
                a=(-.089+(i/n)*(pi+.178))
                row=[]
                for rr,xx,yy in [(.482,1.021,.001),(.506,1.045,.021),(.558,1.010,.029),(.596,.984,.025)]:
                    row.append((side*xx,-.27+rr*sin(a)+yy,z+rr*cos(a)))
                rows.append(row)
            if side>0:rows.reverse()
            profile(A,'formed flare with stock wheel envelope',group,dark,rows)
        # A cut-out fender sheet, its rolled arch and the painted upper lip are
        # truly continuous from the headlamp to the door (no background slit).
        rows=[]
        # Match the actual stock hood skin precisely while retaining a closed-panel
        # asymmetric gap of 10–14mm. The lower radial opening remains around the tyre.
        H=[(-2.358,.799,.367),(-2.31,.82,.40),(-2.14,.91,.51),(-1.70,.94,.58),
           (-1.18,.94,.65),(-.93,.91,.65),(-.913,.916,.646)]
        def h_edge(z):
            for A0,B0 in zip(H,H[1:]):
                if z<=B0[0]:
                    f=max(0.,min(1.,(z-A0[0])/(B0[0]-A0[0])))
                    return A0[1]+(B0[1]-A0[1])*f,A0[2]+(B0[2]-A0[2])*f
            return H[-1][1:]
        trim_run=[]
        z_values=sorted(set([-2.358+j*(2.358-.913)/23 for j in range(24)]+[q[0] for q in H]))
        for z in z_values:
            k=(z+2.358)/1.445
            width,ht=h_edge(z)
            up=ht-.012
            rr=max(0., .499**2-(z+1.55)**2)
            lo=max(-.142,-.252+sqrt(rr))
            xx=.865+.114*(1-(1-k)**3)
            lower=[(side*(xx+dx),lo+(up-lo)*h,z) for h,dx in [
              (0.,.009),(.158,.020),(.344,.027),(.608,.025),(.760,.022)]]
            # Fold down the painted flange below the shut line; the hood itself
            # stays at its original pivot with no geometry through the closure.
            lower.extend([(side*(width+.031),up-.020,z),
                          (side*(width+.011),up,z),
                          (side*(width+.005),up-.022,z)])
            rows.append(lower)
            trim_run.append((side*(width+.004),up-.024,z))
        if side>0:rows.reverse()
        profile(A,'painted formed fender flush to actual hood edge','Chassis',paint,rows)
        M('under-hood folded soft barrier',trim_run+[(x+side*.013,y-.017,z) for x,y,z in trim_run],
          [(i,i+1,i+1+len(trim_run),i+len(trim_run)) for i in range(len(trim_run)-1)],'Chassis',dark,smooth=True)
        # Fixed painted jamb returns beneath the narrow three pairs of articulated
        # door shut lines. Rubber disappears into the gap, not the outer paint.
        for z0,z1,y0,y1,x0,x1 in [
          (-.914,-.873,.055,.630,.952,.933),(.301,.328,.056,.566,.971,.949),
          (1.411,1.486,.054,.561,.952,.929)]:
            pts=[(side*x0,y0,z0),(side*x0,y0,z1),(side*(x0+.010),(y0+y1)*.5,z1),
                 (side*x1,y1,z1),(side*x1,y1,z0),(side*(x0+.010),(y0+y1)*.5,z0)]
            if side>0:pts.reverse()
            P('painted closed seam filler with folded jamb return',pts,'Chassis',paint,.021,0.)
            if z0<0:
                R('front door lower hinge seal',(side*(x0-.027),.052,z1),
                  (side*(x1-.013),.617,z1),.007,'Chassis',dark,4)
        # Continuous weather gutters catch the upper paint highlight.
        for q0,q1 in [((-0.474,.792,1.179),(-.331,.830,1.240)),((-.331,.830,1.240),(1.315,.841,1.232)),
                      ((1.315,.841,1.232),(1.484,.811,1.183))]:
            R('rolled cab gutter',(side*q0[1],q0[2],q0[0]),(side*q1[1],q1[2],q1[0]),.013,'Chassis',paint,8)
        # Bed and door gaps are finished with seals, not filled over the moving panels.
        B('rear cab joint rubber',(side*.890,.367,1.477),(.072,.460,.040),'Chassis',rubber,.013)
        # Front light housings remain at exact runtime lamp positions.
        sx=side*.718
        B('dowel-fit outer lamp gasket',(sx,.390,-2.366),(.436,.227,.030),'Chassis',dark,.021)
        B('recessed headlamp inner bowl frame',(sx,.393,-2.393),(.338,.157,.031),'FrontLights',dark,.019)
        # A pair of concave internal reflector cups in a single original unit.
        for dx in [-.080,.079]:
            verts=[]; n=14
            for r,z in [(.069,-2.419),(.060,-2.410),(.040,-2.396),(.017,-2.390)]:
                for k in range(n):
                    t=k*2*pi/n
                    verts.append((sx+dx+r*cos(t),.390+r*.863*sin(t),z))
            faces=[]
            for j in range(3):
                for k in range(n):
                    i=j*n+k;kn=j*n+(k+1)%n
                    faces.append((i,i+n,kn+n,kn))
            M('optically recessed light cup',verts,faces,'FrontLights',pale,smooth=True)
            R('silver halogen core',(sx+dx,.390,-2.393),(sx+dx,.390,-2.413),.013,'FrontLights',grey,8)
        for y in [.328,.451]:
            for j in range(4):
                B('fine reflector anchoring channel',(sx-.120+j*.080,y,-2.417),(.061,.004,.008),'FrontLights',grey,.001)
        B('smoked low-alpha lamp cover',(sx,.390,-2.427),(.333,.142,.011),'FrontLights','Glass',.015)
        B('outside running indicator',(side*.892,.387,-2.404),(.074,.133,.026),'FrontLights',amber,.016)
        B('return indicator lens',(side*.943,.399,-2.333),(.020,.107,.103),'FrontLights',amber,.009)
        B('corner formed bumper wear cap',(side*.775,.046,-2.492),(.328,.122,.041),'Chassis',dark,.014)
        B('small sand-worn satin insert',(side*.785,.064,-2.516),(.145,.033,.009),'Chassis',grey,.006)
        B('thin steel scuff along running-board edge',(side*1.055,-.192,.13),(.019,.017,1.524),'Chassis',grey,.005)
        B('rubber anti-scrape cheek',(side*.902,-.085,-2.407),(.124,.128,.153),'Chassis',rubber,.019)
        # Side of the real open bed, including a cylindrical fuel door, fuller wheel tubs, and cockpit screen support.
        X=side
        bed=[
          [(side*x,y,z) for x,y in [( .946,.045),(.973,.112),(.991,.213),(1.005,.323),(1.003,.435),(.978,.542),(.940,.602)]]
          for z in [1.556+j*(3.095-1.556)/23 for j in range(24)]]
        bed=[[(x,y+(max(.0,-.263+sqrt(max(0.,.508**2-(row[0][2]-1.80)**2)))-.045)*(1.-k/6.),z)
              for k,(x,y,z) in enumerate(row)] if 1.50<row[0][2]<2.33 else row for row in bed]
        if side>0:bed.reverse()
        profile(A,'utility pressed bed quarter skin','CargoBed',paint,bed)
        if side<0:
            R('fuel access recess',(-1.005,.448,2.424),(-1.012,.448,2.424),.074,'CargoBed',dark,18)
            R('matching fuel cap cover',(-1.013,.448,2.424),(-1.020,.448,2.424),.062,'CargoBed',paint,18)
        B('bed rounded composite top moulding',(side*.94,.632,2.336),(.145,.041,1.555),'CargoBed',dark,.013)
        for z in (1.756,2.311,2.884):B('stake pocket throat',(side*.934,.655,z),(.088,.011,.122),'CargoBed',dark,.008)
        B('front mud splash guard',(side*.946,.087,1.545),(.189,.260,.084),'CargoBed',dark,.011)
        B('bed inner rib base',(side*.834,.226,2.328),(.026,.164,1.420),'CargoBed',grey,.008)
        for j in range(5):
            z=1.73+j*.242
            B('painted liner anti-abrasion dimple',(side*.817,.345,z),(.029,.145,.036),'CargoBed',dark,.005)
        # Reverse and stop use existing red/clear materials; physical divisions improve silhouette.
        B('rear lens upper stacked brake',(side*.950,.458,3.175),(.102,.081,.016),'RearLights',red,.012)
        B('rear amber turning cap',(side*.95,.348,3.174),(.108,.072,.016),'RearLights',amber,.014)
        B('rear reflector body',(side*.932,.281,3.158),(.090,.035,.021),'RearLights',pale,.007)
        B('retroreflector broad bumper inset',(side*.714,-.008,3.270),(.205,.043,.024),'RearLights',red,.008)
    # A lower mesh intake, paired broad grille crosspieces, sharp black seal and real stop brackets.
    B('grille shadow chamber',(0,.349,-2.367),(1.062,.319,.035),'Chassis',dark,.024)
    for i in range(4):
        y=.220+i*.087
        B('horizontal pressed vent bar',(0,y,-2.402),(1.040,.035,.044),'Chassis',grey,.008)
        B('black backed grille separation',(0,y+.025,-2.436),(1.027,.013,.012),'Chassis',dark,.003)
    for x in [-.418,-.210,0,.210,.418]:
        B('upright behind grille',(x,.347,-2.390),(.019,.298,.018),'Chassis',rubber,.004)
    B('lower bumper open grille greenline',(0,-.112,-2.472),(.865,.100,.030),'Chassis',dark,.012)
    for x in [-.29,-.14,0,.14,.29]:
        B('open bumper cooling partitions',(x,-.107,-2.492),(.020,.076,.016),'Chassis',rubber,.004)
    # Non-functional upper weather grille beneath screen plus realistic sill texture.
    B('cowl seal',(0,.647,-.930),(1.722,.035,.062),'Chassis',rubber,.009)
    for i in range(9):
        x=(i-4)*.111
        B('heated cowl microvent',(x,.659,-.907),(.045,.009,.105),'Chassis',dark,.003)
    # Drain channel/lining details visible in empty bed, without false box collision.
    for y in [.157,.264]:
        B('bed bulkhead rib crosspiece',(0,y,1.636),(1.570,.046,.036),'CargoBed',grey,.007)
    for x in [-.643,.643]:
        B('drain recess',(x,.130,3.019),(.086,.005,.075),'CargoBed',dark,.007)
        for j in range(3):B('drain openings',(x+(j-1)*.021,.134,3.020),(.011,.003,.061),'CargoBed',dark,.001)
    B('tailgate pressed badge field',(0,.337,3.175),(1.491,.147,.029),'Tailgate',paint,.016)

    # Raised original short Cyrillic lettering, no imported font/logo texture.
    glyphs=[
      [(0,0),(1,0),(1,.22),(.84,.22),(.84,1),(.31,1),(.20,.24),(0,.24),(0,0)],
      [(1,1),(0,1),(0,0),(1,0),None,(0,.50),(.82,.50)],
      [(0,1),(0,0),None,(.88,1),(.88,-.16),None,(0,.53),(.88,.53)],
      [(0,0),(0,1),None,(.01,.48),(.90,1),None,(.02,.49),(.94,0),(.94,-.16)],
      [(.18,0),(.81,0),(1,.25),(1,.75),(.81,1),(.18,1),(0,.75),(0,.25),(.18,0)],
      [(0,0),(0,1),None,(1,0),(1,1),None,(0,.51),(1,.51)]]
    for j,pts in enumerate(glyphs):
        prev=None
        for p in pts:
            if p is None:prev=None;continue
            point=(.139*(j-2.5)+p[0]*.080-.04,.306+p[1]*.076,3.197)
            if prev:R('embossed Dehqon nameplate stroke',prev,point,.0064,'Tailgate',grey,5)
            prev=point
