"""Grounded interior forms and matte utility cabin for the OROM Dehqon."""
from math import cos, sin, pi, copysign
from mathutils import Vector

def grain_geometry(A):
    B,R,M=A.box,A.rod,A.mesh
    G='Cabin'
    fabric='Woven fabric'
    trim='Canvas seat'
    dark='Work graphite'
    steel='Galvanised steel'
    rubber='Rubber'
    pale='Clear lamp reflector'
    def loft(name,rings,material):
        verts=[v for row in rings for v in row];n=len(rings[0]);rows=len(rings)
        f=[]
        for j in range(rows-1):
            for k in range(n):
                i=j*n+k; i2=j*n+(k+1)%n
                f.append((i,i2,i2+n,i+n))
        f.extend([tuple(range(n-1,-1,-1)),tuple(range((rows-1)*n,rows*n))])
        # Seat longitudinal and upright meshes follow different axes. Determine
        # exterior winding from their ring centroid to keep physically lit edges.
        mid=rows//2-1
        center=sum((Vector(v) for v in rings[mid]),Vector())/n
        score=0.
        for k in range(n):
            face=f[mid*n+k]
            a,b,c,d=(Vector(verts[i]) for i in face)
            score+=(b-a).cross(d-a).dot((a+b+c+d)*.25-center)
        if score<0.:f=[tuple(reversed(p)) for p in f]
        return M(name,verts,f,G,material,smooth=True)
    def sq(x,p=.55):
        return copysign(abs(x)**p,x)
    def rings_x(xwidths,profiles):
        return [[(x,y,z) for y,z in p] for x,p in zip(xwidths,profiles)]
    for i in [0,1]:
        for x in [-.49,.49]:
            z=(.05 if i==0 else 1.14)
            # Smooth ringed seat surface with comfort volume. The seat position and
            # top envelope agree with the original foam and dorsal vertex maxima.
            loops=[]
            for dz,w,base,h in [(-.412,.225,.119,.113),(-.370,.271,.111,.150),(-.291,.282,.111,.178),
                                 (-.148,.282,.116,.175),(.057,.269,.116,.170),(.165,.247,.114,.147)]:
                rings=[]
                for j in range(12):
                    angle=pi*2*j/12
                    xx=x+w*sq(cos(angle),.63); yy=base+.50*h+.50*h*sq(sin(angle),.55)
                    if sin(angle)>.25:yy+=.031*sin(angle)*abs(cos(angle))
                    rings.append((xx,yy,z+dz))
                loops.append(rings)
            loft('tailored cloth seat cushion',loops,fabric)
            # Natural asymmetric side bolster rise from the adjustable support shell.
            for sign in [-1,1]:
                points=[(x+sign*.198,.256,z-.369),(x+sign*.248,.278,z-.278),
                        (x+sign*.252,.276,z-.130),(x+sign*.225,.276,z+.075)]
                A.tube('narrow rolled turf seam',points,.004,G,trim,5)
            loops=[]
            for yy,w,d,shift in [(.218,.230,.064,.103),(.300,.275,.085,.106),(.425,.276,.071,.119),
                                  (.590,.260,.075,.153),(.753,.266,.061,.173),(.863,.218,.056,.174),(.928,.178,.045,.191)]:
                rings=[]
                for j in range(14):
                    t=pi*2*j/14
                    rings.append((x+w*sq(cos(t),.59),yy,z+shift+d*sq(sin(t),.46)))
                loops.append(rings)
            loft('contoured upright cloth backrest',loops,fabric)
            for sign in [-1,1]:
                seam=[(x+sign*.191,.354,z+.042),(x+sign*.211,.498,z+.092),(x+sign*.210,.613,z+.094),
                      (x+sign*.193,.736,z+.112),(x+sign*.142,.875,z+.132)]
                A.tube('rolled upholstery back seam',seam,.004,G,trim,6)
            for dx in [-.102,.102]:
                R('real headrest slider',(x+dx,.899,z+.219),(x+dx,1.008,z+.222),.009,G,steel,6)
            top=[]
            for zz,w,h in [(z+.148,.142,.069),(z+.175,.170,.094),(z+.254,.168,.101),(z+.279,.153,.079)]:
                top.append([(x+w*sq(cos(pi*2*j/12)),1.015+h*sq(sin(pi*2*j/12)),zz) for j in range(12)])
            loft('wear-resistant padded head restraint',top,fabric)
            B('seat rail utility bracket',(x,.039,z-.124),(.466,.056,.483),G,dark,.015)

    # Work dash machined as intersecting material returns, not stack of slabs.
    # All original steering/instrument transforms remain at their exact original positions.
    xs=[-.830,-.747,-.628,-.365,-.270,-.209,-.038,.182,.413,.660,.799]
    strokes=[]
    for x in xs:
        edge=(abs(x)/.84)**4
        C=.022 if abs(x+.48)<.18 else 0.
        pts=[
            (.464+.041*edge,-.865),(.571+.047*edge+C,-.853),(.626-.086*edge+C,-.772),
            (.638-.086*edge+C,-.614),(.607-.024*edge+C,-.514),
            (.574-.005*edge+C,-.473),(.510-.017*edge,-.423),
            (.439-.017*edge,-.430),(.350-.010*edge,-.487),(.312,-.588),
            (.341,-.780)
        ]
        # Defer the visible driver trim behind the gauge plane z=-.469
        # with margin for the exact stock eye. Passenger return stays molded.
        driver=min(1.,max(0.,(-.209-x)/.066))
        pts=[(y,z-(z+.550)*driver) if z>-.550 and .424<y<.639 else (y,z) for y,z in pts]
        strokes.append(pts)
    loft('cast textured dash and windscreen return',rings_x(xs,strokes),dark)
    # A single installed scuttle seal and dark thin corner filler touch the
    # original windshield base. The loose painted slit at the A-pillar is gone.
    cowl_rows=[
      [(x,y,z) for y,z in [
        (.615-.017*abs(x)**5,-.934),(.627-.033*abs(x)**5,-.891),
        (.625-.052*abs(x)**5,-.818),(.609-.063*abs(x)**5,-.763),
        (.596-.065*abs(x)**5,-.763),(.571-.056*abs(x)**5,-.891)]]
      for x in [-.922,-.863,-.751,-.385,0.,.387,.749,.864,.922]]
    loft('integral cowl and cabin closeout gasket',cowl_rows,dark)
    for sign in [-1,1]:
        # Narrow liner inward of the thinner exterior stamped A-pillar.
        R('narrow molded A-pillar interior garnish',
          (sign*.925,.608,-.873),(sign*.786,1.176,-.486),.020,G,dark,10)
        outer=(sign*.915,.603,-.873); upper=(sign*.847,.606,-.775)
        inner=(sign*.778,.581,-.782); lower=(sign*.835,.559,-.864)
        points=[outer,upper,inner,lower]
        if sign<0:points.reverse()
        A.panel('curved windshield side-edge trim closure',points,G,dark,.022,.006)
    # Upper defroster demarcation and hard mounted HVAC near their real duct.
    for k in range(8):
        x=(k-3.5)*.169
        B('recess in molded windscreen defrost slot',(x,.642,-.776),(.097,.014,.041),G,rubber,.003)
    for x in [-.693,-.196,.175,.701]:
        dz=-.013 if x<-.6 else 0.
        B('molded HVAC inset outer ring',(x,.505,-.420+dz),(.153,.101,.040),G,trim,.015)
        B('flush warm charcoal deflector',(x,.503,-.396+dz),(.129,.074,.020),G,dark,.008)
        for y in [.481,.504,.528]:B('set-back molded vent guide',(x,y,-.381+dz),(.099,.006,.009),G,trim,.001)
    B('closed lip of real passenger glovebox',(.438,.399,-.404),(.418,.126,.038),G,trim,.017)
    B('glovebox undercut shadow',(.437,.352,-.382),(.372,.017,.014),G,dark,.003)
    B('glove-box release paddle',(.442,.413,-.377),(.103,.023,.014),G,dark,.004)
    B('recessed factory radio support',(0,.485,-.393),(.258,.171,.064),G,trim,.031)
    B('radio weather resistant black face',(0,.505,-.358),(.225,.133,.010),G,'Screen glass',.008)
    for i in range(6):
        x=(i-2.5)*.027
        B('subtle pale frequency indicia',(x,.538+.009*(i%3==1),-.350),(.011,.012,.006),G,pale,.001)
    for s in [-1,1]:
        R('rubber knurled heat control',(.086*s,.464,-.359),(.086*s,.464,-.319),.021,G,dark,12)
        R('printed dial tip ring',(.086*s,.464,-.320),(.086*s,.464,-.316),.013,G,trim,10)
    B('passenger grab handle inset',(.516,.559,-.428),(.276,.051,.036),G,dark,.019)
    B('grip actual lip under top',(.512,.557,-.402),(.229,.025,.036),G,trim,.012)
    # Folded bellows and shaped satin-painted stick base.
    for k in range(4):
        y=.303+.019*k;w=.123-.018*k
        B('fold in rubber shifter gaiter',(0,y,-.292),(w,.021,w+0.031),G,rubber,.009)
    B('short soft shift grip',(0,.480,-.300),(.084,.071,.094),G,dark,.033)
    B('shift insert worn satin cap',(0,.514,-.300),(.053,.007,.049),G,trim,.009)
    for x in [-.48,.48]:
        z=-.54;B('molded low floor mat',(x,.026,z),(.506,.028,.543),G,rubber,.013)
        for i in range(5):B('pressed boot mat rib',(x,.042,z-.209+i*.090),(.423,.008,.012),G,trim,.002)
