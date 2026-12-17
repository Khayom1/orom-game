"""Original T98 hatch body. X across, Y aft, Z up. SI units."""
import bpy
import math
from math import cos, sin, pi, sqrt, exp
from mathutils import Vector

def finish(name, rgb, rough, met=0, alpha=1, coat=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    color = [((int(rgb[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4)]
    m.diffuse_color = (*color,alpha)
    shader = m.node_tree.nodes.get('Principled BSDF')
    for key,value in [('Base Color', (*color,1)), ('Metallic',met), ('Roughness',rough),
                      ('Alpha',alpha), ('Coat Weight',coat), ('Coat Roughness',.12)]:
        shader.inputs[key].default_value = value
    if alpha < 1:
        m.surface_render_method = 'BLENDED'
    return m

paint=finish('Enamel','747c7e',.295,.52,coat=.9)
glass=finish('Window','456775',.095,.33,.34,.7)
lens=finish('Lens','b8cad6',.1,.24,.22,.6)
rubber=finish('EPDM','222327',.54)
gap=finish('Shadow','090910',.71)
satin=finish('Graphite','393a3e',.39,.21)
chrome=finish('Brightwork','e1e5ea',.19,.93)
reflector=finish('Dipped','d9dfe4',.26,.54)
amber=finish('Indicator','f98a15',.24,.42,coat=.85)
stop=finish('Stop','c50920',.23,.36,coat=.85)
red=finish('Reflex','890a17',.22,.32,coat=.9)
white=finish('Reverse','f0f1e9',.31,.4)
lining=finish('Headlining','88847e',.87)
ink=finish('PlateInk','161821',.46)
plate=finish('Plate','ebeee5',.44)
X,Y,Z=(1,0,0),(0,1,0),(0,0,1)
def pivot(name,loc=(0,0,0),tilt=0):
    obj=bpy.data.objects.new(name,None)
    bpy.context.collection.objects.link(obj)
    obj.location=loc
    obj.rotation_euler.x=tilt
    bpy.context.view_layer.update()
    return obj
shell=pivot('Monocoque')
cabin=pivot('Cabin')
hood=pivot('Bonnet',(0,-.822,.858))
boot=pivot('Hatch',(0,1.116,1.362))
def put(o,m,p):
    o.data.materials.append(m)
    o.parent=p
    o.matrix_parent_inverse=p.matrix_world.inverted()
    return o

def surface(name,m,p,rows,hint=None):
    a,b=len(rows),len(rows[0])
    pts=[Vector(point) for row in rows for point in row]
    faces=[(i,i+1,i+b+1,i+b) for i in range((a-1)*b) if i%b!=b-1]
    if hint:
        i=(a//2-1)*b+b//2-1
        if (pts[i+1]-pts[i]).cross(pts[i+b]-pts[i]).dot(Vector(hint))<0:
            faces=[tuple(reversed(f)) for f in faces]
    data=bpy.data.meshes.new(name)
    data.from_pydata(pts,[],faces)
    data.polygons.foreach_set('use_smooth',[True]*len(faces))
    o=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(o)
    return put(o,m,p)
def knots(n):
    return [i/n for i in range(n+1)]
def patch(name,m,p,f,n,k,hint):
    return surface(name,m,p,[[f(u,v) for u in knots(n)] for v in knots(k)],hint)
def lerp(a,b,t):
    return a+(b-a)*t
def profile(t,points):
    for (a,x),(b,y) in zip(points,points[1:]):
        if t<=b:
            return lerp(x,y,max(0,(t-a)/(b-a)))
    return points[-1][1]
def tube(name,m,p,pts,r=.003,loop=False):
    curve=bpy.data.curves.new(name,'CURVE')
    curve.dimensions='3D'
    curve.bevel_depth=r
    curve.bevel_resolution=1 if r>=.008 else 0
    curve.use_fill_caps=True
    poly=curve.splines.new('POLY')
    poly.points.add(len(pts)-1)
    for a,b in zip(poly.points,pts):
        a.co=(*b,1)
    poly.use_cyclic_u=loop
    o=bpy.data.objects.new(name,curve)
    bpy.context.collection.objects.link(o)
    return put(o,m,p)
def block(name,m,p,pos,size,rad=.008,rot=(0,0,0)):
    a,b,c=[d/2 for d in size]
    data=bpy.data.meshes.new(name)
    data.from_pydata([(x,y,z) for z in (-c,c) for y in (-b,b) for x in (-a,a)],[],
        [(0,2,3,1),(4,5,7,6),(0,1,5,4),(1,3,7,5),(3,2,6,7),(2,0,4,6)])
    o=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(o)
    o.location=pos
    o.rotation_euler=rot
    bevel=o.modifiers.new('rolled edge','BEVEL')
    bevel.width=min(rad,a*.96,b*.96,c*.96)
    bevel.segments=4
    o.modifiers.new('face normals','WEIGHTED_NORMAL')
    return put(o,m,p)
def oval(name,m,p,pos,size):
    return patch(name,m,p,lambda u,v:(pos[0]+size[0]*cos(2*pi*u)*sin(pi*v),
        pos[1]+size[1]*sin(2*pi*u)*sin(pi*v),pos[2]-size[2]*cos(pi*v)),32,14,(-1,0,0))

def belt(y):
    return .855+.055*y-.032*max(0,(-y-.887)/.735)
def width(y,z):
    return (.846-.079*((z-.575)/.4)**2*.54-.011*y*y/3
            -.016*exp(-((z-.22)/.055)**2)-.014*min(1,max(0,(z-belt(y)+.078)/.078))**2
            +.003*exp(-((z-belt(y)+.087)/.021)**2))
def pane(y,z):
    return width(y,belt(y))-.215*(z-belt(y))-.247*(z-belt(y))**2
def arch(y):
    d=min(abs(y+1.266),abs(y-1.34))
    return .3+sqrt(.356**2-min(.356,d)**2) if d<.356 else .202
def seam(z):
    return .241+.082*max(0,z-.71)
def rear(z):
    return min(1.222-.18*max(0,z-.84),1.34-sqrt(max(0,.415**2-(max(.3,z)-.3)**2)))
def side(s):
    outward=(s,0,0)
    front=pivot('DoorF'+('L' if s>0 else 'R'),(.846*s,-.804,.608))
    back=pivot('DoorR'+('L' if s>0 else 'R'),(.851*s,.24,.616))
    def point(y,z,d=0):
        return (s*(width(y,z)+d),y,z)
    def panel(p,lo,hi,z0,z1,n=16):
        def f(u,v):
            z=lerp(z0,z1,v)
            y=lerp(lo(z),hi(z),u)
            return point(y,z)
        if z1 is None:
            def f(u,v):
                z=lerp(z0,.868,v)
                y=lerp(lo(z),hi(z),u)
                return point(y,lerp(z0,belt(y),v))
        patch('Pressed skin',paint,p,f,n,28,outward)
    for p,a,b in [(front,lambda z:-.806,lambda z:seam(z)-.0036),
                  (back,lambda z:seam(z)+.0036,lambda z:rear(z)-.002)]:
        panel(p,a,b,.264,None)
        for edge in (a,b):
            pts=[(edge(z),z) for z in [.264+i*.005 for i in range(138)] if z<=belt(edge(z))]
            surface('Door return',paint,p,[[point(y,z,d) for y,z in pts] for d in (0,-.065)])
            tube('Panel shut',gap,p,[point(y,z) for y,z in pts],.0016)
        for level in (0,1):
            yy=[lerp(a(.87),b(.87),i) for i in knots(48)] if level else [lerp(a(.264),b(.264),i) for i in knots(48)]
            surface('Door hem',paint,p,[[point(y,belt(y) if level else .264,d) for y in yy] for d in (0,-.052)])
        y=.098 if p==front else .978
        z=belt(y)-.127
        x=width(y,z)
        block('Handle seal',rubber,p,(s*(x+.003),y,z),(.025,.168,.076),.013,(.052,0,0))
        block('Pull pocket',gap,p,(s*(x+.014),y,z),(.012,.132,.05),.006,(.052,0,0))
        block('Lever',satin,p,(s*(x+.02),y,z+.012),(.019,.115,.027),.009,(.052,0,0))
        oval('Lock barrel',chrome,p,(s*(x+.016),y+.067,z),(.005,.009,.009))
    for y0 in (-1.266,1.34):
        # Uniform angle sampling of the circular opening, with two vertical tangents.
        stations=[y0-.356]+[y0-.356*cos(pi*t) for t in knots(96)]+[y0+.356]
        lows=[.202]+[.30+.356*sin(pi*t) for t in knots(96)]+[.202]
        def edge(y):
            if y0>0 and y<1.22:
                return .3+sqrt(max(0,.415**2-(y-y0)**2)) if y>=.925 else .264
            return belt(y)
        if y0<0:
            top=[belt(y) for y in stations]
        else:
            top=[edge(y) for y in stations]
        surface('Wing',paint,shell,[[point(y,lerp(z,h,v)) for y,z,h in zip(stations,lows,top)] for v in knots(22)],outward)
        def lip(i,d):
            a=pi*i
            return point(y0-(.356+d)*cos(a),.30+(.356+d)*sin(a),profile(d,[(0,.002),(.009,.014),(.028,.012),(.052,.001)]))
        surface('Stamped flare',paint,shell,[[lip(t,d) for t in knots(80)] for d in (0,.004,.009,.018,.028,.042,.052)],outward)
        surface('Wheelhouse',rubber,shell,[[point(y,z,d) for y,z in zip(stations,lows)] for d in (0,-.235)])
        surface('Inner arch',gap,shell,[[point(y,lerp(.207,z,v),-.229) for y,z in zip(stations,lows)] for v in (0,1)])
    panel(shell,lambda z:-.91,lambda z:-.809,.202,None)
    panel(shell,lambda z:.925,lambda z:.984,.202,.30)
    panel(shell,lambda z:rear(z)+.002,lambda z:1.226,.696,None)
    # Continuous inner weather seals, visible when the doors are swung out.
    for lo,hi in [(-.795,.213),(.262,.907)]:
        tube('Aperture seal',rubber,shell,[(s*.725,lo,.846),(s*.725,lo,.33),(s*.725,lo+.043,.278),
            (s*.725,hi-.039,.278),(s*.725,hi,.319),(s*.725,hi if lo<0 else 1.1,.723),
            (s*.725,hi if lo<0 else 1.12,.857)],.012)
    block('Sill',satin,shell,(s*.763,.037,.215),(.108,1.884,.092),.022)
    block('Threshold',paint,shell,(s*.749,.037,.252),(.126,1.882,.02))
    for p,a,b in [(front,-.799,.232),(back,.251,.928)]:
        surface('Rubbing strip',satin,p,[[point(y,z+.021*y,d) for y in [lerp(a,b,u) for u in knots(28)]]
            for z,d in [(.47,0),(.475,.01),(.502,.014),(.51,.009),(.512,0)]],outward)
    oval('Repeater bezel',chrome,shell,point(-1.063,.7,.002),(.013,.041,.018))
    oval('Side marker',white,shell,point(-1.063,.7,.008),(.012,.037,.015))
    if s==-1:
        tube('Fuel flap',gap,shell,[point(1.48+.084*cos(2*pi*t),.797+.086*sin(2*pi*t),.001) for t in knots(56)],.002)
    return front,back

def crown(y):
    return 1.425-.083*((y-.49)/.77)**2
def edge_z(y):
    return crown(y)-.035
def roof_x(y):
    return pane(y,edge_z(y))
def greenhouse(s,front,back):
    outward=(s,0,0)
    def pt(y,z,d=0):
        return (s*(pane(y,z)+d),y,z)
    # Curved side lights. On each panel the upper and lower boundaries share stations.
    for p,a,b,top in [
        (front,-.739,.222,[(-.739,.848),(-.68,.92),(-.54,1.05),(-.34,1.187),(-.2,1.264),(-.09,1.296),(.04,1.31),(.222,1.321)]),
        (back,.328,1.19,[(.328,1.326),(.635,1.328),(.88,1.318),(1,1.302),(1.077,1.276),(1.135,1.229),(1.166,1.159),(1.19,1.057)])]:
        def limits(t):
            y=lerp(a,b,t)
            return y,belt(y)+.016,profile(y,top)
        def window(u,v):
            y,l,h=limits(u)
            return pt(y+.085*v*(h-l) if p==front else y+.118*(1-u)*v*(h-l),lerp(l,h,v))
        patch('Drop glass',glass,p,window,46,12,outward)
        ring=([window(t,0) for t in knots(48)]+[window(1,t) for t in knots(20)[1:]]+
              [window(1-t,1) for t in knots(48)[1:]]+[window(0,1-t) for t in knots(20)[1:-1]])
        tube('Window channel',rubber,p,ring,.012,True)
        tube('Painted surround',paint,p,[(x-s*.011,y,z) for x,y,z in ring],.019,True)
        tube('Belt weatherstrip',rubber,p,[pt(y,belt(y)+.007,.005) for y in [lerp(a,b,t) for t in knots(40)]],.011)
        if p==back:
            tube('Quarterlight bar',rubber,p,[window(.815,t) for t in knots(18)],.013)
    # Pillars and the roof rails
    def span(p,path,m=paint):
        for i,(l,r) in enumerate(zip(path,path[1:])):
            patch('Pillar',m,p,lambda u,v:pt(lerp(l[0],r[0],u),lerp(lerp(l[1],r[1],u),lerp(l[2],r[2],u),v),-.008),4,12,outward)
    span(shell,[(-.887,belt(-.887),.862),(-.739,belt(-.739),.977),(-.68,.91,1.023),(-.53,1.032,1.13),(-.33,1.161,1.257),(-.18,1.238,edge_z(-.18)),(-.09,1.284,edge_z(-.09)),(.04,1.302,edge_z(.04)),(.23,1.31,edge_z(.23)),(.64,1.319,edge_z(.64)),(.89,1.31,edge_z(.89)),(1.03,1.286,edge_z(1.03)),(1.116,1.239,edge_z(1.116)),(1.17,1.16,1.315),(1.19,.92,1.304),(1.26,.91,1.271),(1.52,.919,1.134),(1.81,.93,.966),(1.91,.942,.95)])
    patch('B post',paint,shell,lambda u,v:pt(.229+.091*u+.048*v,.85+.517*v,-.008),6,25,outward)
    tube('B post shut',gap,shell,[pt(.255+.054*v,.866+.513*v,.001) for v in knots(18)],.0025)
    block('Lower B post',rubber,shell,(s*.718,.237,.591),(.053,.081,.693),.018)
    tube('Division seal',rubber,shell,[pt(1.218-.029*t,.925+.378*t,.002) for t in knots(20)],.003)
    tube('Roof drip rail',satin,shell,[(s*(roof_x(y)-.032),y,edge_z(y)+.005) for y in [lerp(-.18,1.116,t) for t in knots(60)]],.004)
    # Triangular sail, stalk and split mirror housing.
    patch('Sail',rubber,front,lambda u,v:pt(lerp(-.762,-.526,u),belt(lerp(-.762,-.526,u))+.182*u*v,.012),14,9,outward)
    tube('Mirror stalk',rubber,front,[pt(-.598,.882),(.846*s,-.613,.881),(.89*s,-.62,.911)],.033)
    oval('Mirror lower',rubber,front,(.896*s,-.615,.925),(.094,.058,.055))
    oval('Mirror cap',paint,front,(.895*s,-.621,.937),(.096,.061,.05))
    oval('Mirror glass',chrome,front,(.902*s,-.576,.929),(.078,.018,.038))

def glazing():
    def roof(u,v):
        y=lerp(-.18,1.116,v)
        return ((2*u-1)*roof_x(y),y,crown(y)-.035*(2*u-1)**4)
    patch('Roof panel',paint,shell,roof,42,34,Z)
    patch('Roof liner',lining,cabin,lambda u,v:Vector(roof(u,v))-Vector((0,0,.031)),30,18,(0,0,-1))
    def windshield(u,v):
        f=2*u-1
        z=lerp(.864+.036*(1-f*f),edge_z(-.18)+.035*(1-f**4),v)+.027*sin(v*pi)
        y=lerp(-.887,-.18,v)-.074*(1-v)*(1-f*f)
        return (f*pane(y,z),y,z)
    def rear_screen(u,v):
        f=2*u-1
        y=lerp(1.804,1.116,v)+.061*(1-v)*(1-f*f)
        z=lerp(.951+.021*(1-f*f),edge_z(1.116)+.035*(1-f**4),v)+.025*sin(pi*v)
        return (f*pane(y,z),y,z)
    for p,f in [(shell,windshield),(boot,rear_screen)]:
        patch('Bonded glass',glass,p,f,44,24,Z)
        for side_no in (0,1):
            tube('Header seal',rubber,p,[f(t,side_no) for t in knots(42)],.013)
            tube('Pillar seal',rubber,p,[f(side_no,t) for t in knots(36)],.012)
            def rail(u,v):
                x,y,z=f(side_no,v)
                sign=2*side_no-1
                h=z-.052*u
                return (sign*(pane(y,h)-.004+.006*sin(pi*u)),y,h)
            patch('Pillar skin',paint,shell,rail,8,40,(2*side_no-1,0,0))
            tube('Pillar lining',lining,cabin,[Vector(f(side_no,t))+Vector(((1-2*side_no)*.018,0,-.024)) for t in knots(36)],.021)
    # Recessed black scuttle behind the wiper spindle line.
    patch('Scuttle',rubber,shell,lambda u,v: Vector(windshield(u,0))+Vector((0,.171*v,-.007-.055*v)),44,4,Z)
    for i in range(1,13):
        tube('Demister',satin,boot,[rear_screen(t,i/14) for t in knots(26)],.0008)
    for sign in (-1,1):
        a=.43 if sign<0 else .906
        base=Vector(windshield(a,.025))
        w=pivot('WiperL' if sign>0 else 'WiperR',base,math.radians(34))
        tube('Wiper arm',satin,w,[base,Vector(windshield(a-.14,.067))+Vector((0,-.014,.012)),Vector(windshield(a-.232,.096))+Vector((0,-.012,.009))],.008)
        tube('Blade',rubber,w,[Vector(windshield(a-.413+.36*t,.102-.023*t))+Vector((0,-.005,.004)) for t in knots(22)],.008)
    tube('Rear wiper',rubber,boot,[rear_screen(.51,.068),rear_screen(.35,.102),rear_screen(.18,.094)],.01)
    tube('Blade',rubber,boot,[rear_screen(.09+.31*t,.099) for t in knots(14)],.007)
    oval('Aerial foot',rubber,shell,(0,.934,crown(.934)),(.031,.047,.019))
    tube('Aerial',rubber,shell,[(0,.934,crown(.934)),(0,1.105,1.628)],.0035)

front_profile=[(.17,1.94),(.187,1.994),(.205,1.998),(.221,2.021),(.24,2.029),(.31,2.04),(.401,2.05),(.418,2.054),(.425,2.048),(.43,2.055),(.486,2.05),(.523,2.035),(.569,2.002),(.579,1.99),(.63,1.976),(.68,1.941),(.71,1.906),(.735,1.827),(.77,1.62)]
rear_profile=[(.208,1.956),(.233,1.986),(.257,2.001),(.29,2.006),(.348,2.038),(.43,2.053),(.459,2.055),(.464,2.049),(.47,2.053),(.504,2.049),(.545,2.036),(.585,2.006),(.616,1.982),(.696,1.97),(.813,1.956),(.881,1.95),(.938,1.985),(.959,1.978),(.975,1.939)]
def cap(sign,x,z,d=0):
    end=1.622 if sign<0 else 1.696
    depth=profile(z,front_profile if sign<0 else rear_profile)-end
    r=abs(x)/width(sign*end,z)
    return (x,sign*(end+depth*max(0,1-r**3.1)**.42+d),z)
def bumper(sign):
    end=1.622 if sign<0 else 1.696
    data=front_profile[:14] if sign<0 else rear_profile[:13]
    def band(z,t):
        return cap(sign,sin(pi*(t-.5))*width(sign*end,z),z)
    surface('Fascia',paint,shell,[[band(z,t) for t in knots(84)] for z,_ in data],(0,sign,0))
    for z in ([.206,.425,.576] if sign<0 else [.464,.611]):
        tube('Fascia break',rubber,shell,[band(z,t) for t in knots(92)],.002)
    if sign==-1:
        tube('Air dam',rubber,shell,[band(.189,t) for t in knots(84)],.012)
        patch('Lower intake',gap,shell,lambda u,v:cap(-1,(2*u-1)*(.49+v*.047),.278+v*.104,.004),44,8,(0,-1,0))
        for i in range(4):
            tube('Vent slat',satin,shell,[cap(-1,(2*t-1)*(.49+.012*i),.293+.023*i,.009) for t in knots(32)],.005)
        for s in (-1,1):
            patch('Fog recess',rubber,shell,lambda u,v:cap(-1,s*(.498+.049*v+.15*u),.28+.10*v,.006),20,6,(0,-1,0))
            tube('Bumper fin',paint,shell,[cap(-1,s*.699*t,.338,.019) for t in knots(42)],.012)

def nose():
    bumper(-1)
    def bonnet(u,v):
        f=2*u-1
        y=lerp(-1.622,-.887-.074*(1-f*f),v)
        # Round the shoulder down to the exact station of the side skin.
        center=lerp(.772,.9,v)+.014*sin(pi*v)
        edge=belt(lerp(-1.622,-.887,v))
        t=abs(f)
        z=lerp(center,edge,.52*t**3+.48*t**10)
        z+=.004*exp(-((abs(f)-.666-.18*v)/.045)**2)
        return (f*width(y,z),y,z)
    for s in (-1,1):
        p0=lambda t:.74+.133*t
        for outer in (True,False):
            patch('Fender crown' if outer else 'Hood',paint,shell if outer else hood,
                lambda u,v:bonnet(.5+.5*s*(lerp(p0(v),1,u) if outer else p0(v)*u),v),24,26,Z)
        tube('Hood shut',gap,shell,[bonnet(.5+.5*s*p0(t),t) for t in knots(42)],.0027)
        # From bonnet nose down to the bumper. Swept reflector chambers sit over the return.
        def fascia(u,v):
            z=lerp(.579,.704+.03*u,v)
            return cap(-1,s*u*width(-1.622,z),z)
        def brow(u,v):
            x,y,z=bonnet(.5+s*.5*u,0)
            q=fascia(u,1)
            return (lerp(q[0],x,v),lerp(q[1],y,v),
                    lerp(q[2],z,v)+.006*sin(pi*v))
        # The inner grille swings with the bonnet. Lamp buckets stay with the wings.
        for outer in (False,True):
            p=shell if outer else hood
            def split(t,w):
                return lerp(w,1,t) if outer else w*t
            patch('Nose return',paint,p,lambda u,v:fascia(split(u,.438+.14*v),v),38,18,(0,-1,0))
            patch('Hood lip',paint,p,lambda u,v:brow(split(u,.578+.162*v),v),38,15,Z)
        tube('Bonnet edge',gap,hood,[fascia(.438+.14*t,t) for t in knots(18)]+[brow(.578+.162*t,t) for t in knots(18)],.0024)
        def lamp(u,v,d=.008):
            left=.374+.103*v
            right=.804-.016*v
            x=lerp(left,right,u)
            z=lerp(.587+.012*u-.008*sin(pi*u),.675+.048*u+.013*sin(pi*u),v)
            return cap(-1,x*s,z,d+.005*sin(pi*u)*sin(pi*v))
        def edge(f):
            return ([f(t,0) for t in knots(32)]+[f(1,t) for t in knots(14)[1:]]+
                    [f(1-t,1) for t in knots(32)[1:]]+[f(0,1-t) for t in knots(14)[1:-1]])
        patch('Lamp housing',rubber,shell,lamp,40,16,(0,-1,0))
        tube('Lens gasket',gap,shell,edge(lamp),.007,True)
        for i,(a,b,m) in enumerate([(.022,.323,reflector),(.34,.767,reflector),(.784,.977,white)]):
            def optic(u,v):
                x=lerp(a,b,u)
                return lamp(x,.067+.858*v,.012+.003*cos(10*pi*u)+.002*sin(6*pi*v))
            patch('Fluted reflector',m,shell,optic,30,13,(0,-1,0))
            tube('Reflector lip',chrome,shell,edge(optic),.004,True)
            if i<2:
                tube('Bowl',chrome,shell,[lamp(lerp(a,b,.5+.39*cos(2*pi*t)),.502+.34*sin(2*pi*t),.021) for t in knots(52)],.008)
                oval('Bulb shield',chrome,shell,lamp((a+b)/2,.5,.024),(.021,.013,.018))
        oval('Turn bulb',amber,shell,lamp(.876,.47,.022),(.016,.014,.021))
        patch('Headlamp cover',lens,shell,lambda u,v:lamp(u,v,.032),32,16,(0,-1,0))
    def grille(u,v):
        w=.294+.056*v-.014*(2*v-1)**8
        return cap(-1,(2*u-1)*w,.591+.11*v,.007)
    patch('Radiator opening',gap,hood,grille,40,12,(0,-1,0))
    tube('Intake surround',satin,hood,edge(grille),.007,True)
    for i in range(5):
        tube('Intake blade',rubber,hood,[grille(t,.08+i*.19) for t in knots(32)],.0065)
    emblem(hood,-1,.648)
def emblem(p,s,z):
    y=cap(s,0,z,.028)[1]
    tube('Medallion',chrome,p,[(.054*sin(pi*2*t),cap(s,0,z+.054*cos(pi*2*t),.024)[1],z+.054*cos(pi*2*t)) for t in knots(56)],.005)
    tube('Bolt',chrome,p,[(-.068,y,z+.009),(.01,y,z+.006),(-.01,y,z-.006),(.068,y,z-.009)],.005)

def tail():
    bumper(1)
    for s in (-1,1):
        def lamp(u,v,d=.007):
            x=lerp(.527+v*.048,.817-.052*v,u)
            z=lerp(.617,.915-.088*u+.015*sin(pi*u),v)
            return cap(1,s*x,z,d)
        patch('Rear corner',paint,shell,lambda u,v:cap(1,s*lerp(.514+.064*v,width(1.696,.616+.331*v),sin(pi*u/2)),.616+.331*v),36,20,Y)
        for lo,hi,m in [(0,.15,red),(.15,.33,stop),(.33,.51,white),(.51,.69,amber),(.69,.91,stop),(.91,1,red)]:
            patch('Tail optic',m,shell,lambda u,v:lamp(u,lerp(lo,hi,v),.01+.0018*cos(44*pi*u)*sin(8*pi*v)),48,8,Y)
            tube('Fresnel stripe',red if m==stop else m,shell,[lamp(t,lo,.012) for t in knots(36)],.003)
            tube('Prism',m,shell,[lamp(t,(lo+hi)/2,.012) for t in knots(36)],.0018)
        tube('Cluster edge',gap,shell,[lamp(1,t) for t in knots(24)]+[lamp(1-t,1) for t in knots(36)],.004)
        tube('Liftgate gap',gap,boot,[cap(1,s*(.514+.064*t),.616+.331*t,.005) for t in knots(24)],.0035)
    surface('Tailgate',paint,boot,[[cap(1,(2*t-1)*(.514+.064*(z-.616)/.331),z) for t in knots(64)]
        for z in [.616,.636,.696,.78,.813,.881,.916,.938,.947]],Y)
    patch('Deck lip',paint,boot,lambda u,v:Vector(cap(1,(2*u-1)*width(1.696,.947),.947)).lerp(Vector(((2*u-1)*.768,1.804+.061*(1-(2*u-1)**2),.951+.021*(1-(2*u-1)**2))),v)+Vector((0,0,.016*sin(pi*v))),58,12,Z)
    block('Number recess',satin,boot,(0,1.97,.737),(.623,.039,.186),.019)
    block('Tailgate release',paint,boot,(0,1.988,.825),(.63,.072,.061),.03)
    oval('Boot lock',chrome,boot,(0,2.025,.823),(.016,.008,.016))
    emblem(boot,1,.899)
    block('Rear valance',rubber,shell,(0,1.849,.22),(1.329,.163,.082),.033)
    tube('Tailpipe',satin,shell,[(.479,1.56,.206),(.479,1.929,.198)],.036)
    oval('Exhaust outlet',gap,shell,(.479,1.931,.198),(.031,.002,.031))
def plates():
    for s,p,z,y in [(-1,shell,.46,-2.055),(1,boot,.725,2.001)]:
        block('Number backing',rubber,p,(0,y,z),(.53,.027,.124))
        block('Registration',plate,p,(0,y+s*.014,z),(.511,.008,.105))
        data=bpy.data.curves.new('Virtual plate','FONT')
        data.body='OROM  001'
        data.align_x='CENTER'
        data.align_y='CENTER'
        data.size=.089
        data.extrude=.001
        obj=bpy.data.objects.new('Number',data)
        bpy.context.collection.objects.link(obj)
        obj.location=(0,y+s*.019,z)
        obj.rotation_euler=(pi/2,0,pi if s>0 else 0)
        put(obj,ink,p)
def build():
    for s in (-1,1):
        greenhouse(s,*side(s))
    glazing()
    nose()
    tail()
    plates()
    block('Undertray',rubber,shell,(0,-.017,.185),(1.17,3.793,.075),.035)
    # No engine model. Moulded acoustical shield, latch carrier and suspension towers.
    block('Cowl seal',rubber,shell,(0,-.839,.818),(1.504,.154,.094),.045)
    block('Plenum',rubber,shell,(0,-1.355,.383),(1.206,1,.403),.075)
    block('Sound cover',satin,shell,(0,-1.33,.575),(.82,.61,.118),.055)
    for i in range(7):
        block('Rib',rubber,shell,(.079*i-.24,-1.33,.635),(.026,.417,.014))
    block('Crossmember',paint,shell,(0,-1.802,.584),(1.254,.124,.073),.024)
    block('Latch',satin,shell,(0,-1.791,.63),(.127,.074,.039))
    for s in (-1,1):
        oval('Strut dome',paint,shell,(s*.523,-1.222,.619),(.124,.127,.084))
        oval('Top mount',rubber,shell,(s*.523,-1.222,.689),(.067,.067,.031))
        tube('Hatch seal',rubber,shell,[(s*.521,1.934,.617),(s*.567,1.905,.928),(s*.56,1.12,1.326)],.016)
    for s in (-1,1):
        block('Rail',satin,shell,(s*.41,.055,.139),(.091,2.32,.048))
    tube('Exhaust',satin,shell,[(0,-1.3,.129),(0,.92,.129),(.479,1.56,.206)],.024)
