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

# Shape-preserving cubic interpolation. Flat tangents at profile extrema
# prevent overshoot at the shoulder and at the bumper parting line.
from functools import lru_cache

@lru_cache(None)
def slopes(table):
    ds=[(y1-y0)/(x1-x0) for (x0,y0),(x1,y1) in zip(table,table[1:])]
    return [ds[0]]+[2*a*b/(a+b) if a*b>0 else 0 for a,b in zip(ds,ds[1:])]+[ds[-1]]

def fair(x,table):
    m=slopes(tuple(table))
    for i,((a,b),(c,d)) in enumerate(zip(table,table[1:])):
        if x<=c:
            t=max(0,(x-a)/(c-a))
            return lerp(b,d,t*t*(3-2*t))+(c-a)*t*(1-t)*((1-t)*m[i]-t*m[i+1])
    return table[-1][1]

def belt(y):
    return fair(y,[(-1.622,.753),(-.9,.806),(.1,.861),(.978,.909),(1.696,.952),(1.9,.954)])

def width(y,z):
    # Continuous rolled shoulder, shallow swage and concave lower rocker.
    h=belt(y)-z
    return (.846-.034*((z-.56)/.37)**2-.003*y*y
            -.018*exp(-((z-.212)/.049)**2)-.017*exp(-(h/.049)**2)
            +.003*exp(-((h-.091)/.017)**2))

def pane(y,z):
    d=z-belt(y)
    return width(y,belt(y))-.191*d-.26*d*d

def border(fn,n=40,k=16):
    return ([fn(t,0) for t in knots(n)]+[fn(1,t) for t in knots(k)[1:]]+
            [fn(1-t,1) for t in knots(n)[1:]]+[fn(0,1-t) for t in knots(k)[1:-1]])

def side(s):
    outward=(s,0,0)
    front=pivot('DoorF'+('L' if s>0 else 'R'),(.846*s,-.804,.608))
    back=pivot('DoorR'+('L' if s>0 else 'R'),(.851*s,.24,.616))
    def point(y,z,d=0):
        return (s*(width(y,z)+d),y,z)
    def skin(name,parent,stations,low,high):
        surface(name,paint,parent,[[point(y,lerp(low(y),high(y),v)) for y in stations]
                                  for v in knots(32)],outward)
    def arc(y,r):
        return .30+sqrt(max(0,r*r-(y-1.34)**2))
    def cut(y):
        if y<.925:return .264
        if y<=1.145:return arc(y,.415)
        return fair(y,[(1.145,arc(1.145,.415)),(1.19,.704),(1.215,.769),(1.226,belt(1.226))])
    for axle in (-1.266,1.34):
        for left,right in [(-1,0),(0,1)]:
            ys=[axle+.356*sin(pi/2*lerp(left,right,t)) for t in knots(56)]
            if axle>0 and left<0:
                ys=sorted(ys+[1.145,1.19,1.215,1.226])
            skin('Quarter pressing',shell,ys,lambda y: .30+sqrt(max(0,.356**2-(y-axle)**2)),
                 lambda y:cut(y) if axle>0 and y<=1.226 else belt(y))
        def lip(t,d):
            y=axle-(.356+d)*cos(pi*t)
            z=.30+(.356+d)*sin(pi*t)
            return point(y,z,fair(d,[(-.006,-.012),(0,.003),(.009,.011525),(.021,.0104),(.039,.006),(.054,-.001)]))
        surface('Arch rolled lip',paint,shell,[[lip(t,d) for t in knots(96)]
                  for d in (-.006,0,.004,.009,.015,.021,.03,.039,.048,.054)],outward)
        for wing in (0,1):
            def skirt(u,v):
                x,y,z=lip(wing,u*.054)
                h=.205+.095*v
                return (s*(width(y,h)+(s*x-width(y,z))*v**.55),y,h)
            patch('Arch runout',paint,shell,skirt,10,7,outward)
        path=[(axle-.356,.205)]+[(axle-.356*cos(pi*t),.30+.356*sin(pi*t)) for t in knots(96)]+[(axle+.356,.205)]
        surface('Wheelhouse',rubber,shell,[[point(y,z,d) for y,z in path] for d in (0,-.235)])
        surface('Inner arch',gap,shell,[[point(y,lerp(.205,z,v),-.229) for y,z in path] for v in (0,1)])
    skin('Front wing',shell,[-.910+.103*t for t in knots(8)],lambda y:.205,belt)
    skin('Wheel heel',shell,[.925+.059*t for t in knots(12)],lambda y:.205,cut)
    skin('Outer rocker',shell,[-.91+1.835*t for t in knots(60)],lambda y:.205,lambda y:.264)
    for p,a,b in [(front,-.805,.239),(back,.243,1.226)]:
        ys=[lerp(a,b,t) for t in knots(52)] if p==front else (
            [lerp(a,.924,t) for t in knots(36)]+[1.34-.415*cos(1.292*t) for t in knots(64)])
        skin('Door pressing',p,ys,cut,belt)
        for h in (cut,belt):
            surface('Door hem',paint,p,[[point(y,h(y),d) for y in ys] for d in (0,-.047)])
        for y in ([a,b] if p==front else [a]):
            run=[lerp(cut(y),belt(y),t) for t in knots(44)]
            surface('Door return',paint,p,[[point(y,z,d) for z in run] for d in (0,-.052)])
            tube('Vertical shut',gap,p,[point(y,z) for z in run],.00175)
        tube('Lower shut',gap,p,[point(y,cut(y),.0005) for y in ys],.0028)
        y=.098 if p==front else .978
        z=belt(y)-.127
        x=width(y,z)
        block('Handle seal',rubber,p,(s*(x+.003),y,z),(.025,.168,.076),.013,(.052,0,0))
        block('Pull pocket',gap,p,(s*(x+.014),y,z),(.012,.132,.05),.006,(.052,0,0))
        block('Lever',satin,p,(s*(x+.02),y,z+.012),(.019,.115,.027),.009,(.052,0,0))
        oval('Lock barrel',chrome,p,(s*(x+.016),y+.067,z),(.005,.009,.009))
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

# Shared stations for the gutters, glass, roof and A/C pillars.
A, B, C, D = -.887,-.197,1.047,1.825
def crown(y):
    return 1.425-.071*((y-.48)/.74)**2
def edge_z(y):
    if y<B:
        t=(y-A)/(B-A)
        return lerp(.857,crown(B)-.041,t)+.027*sin(pi*t)
    if y>C:
        t=(y-C)/(D-C)
        return lerp(crown(C)-.041,.957,t)+.033*sin(pi*t)
    return crown(y)-.041

def roof_x(y):
    return pane(y,edge_z(y))

def greenhouse(s,front,back):
    outward=(s,0,0)
    def pt(y,z,d=0):
        return (s*(pane(y,z)+d),y,z)
    def rail(y):
        return pt(y,edge_z(y))
    # The B post leans rearward, blending to zero shear at the ends.
    def pos(y,v):
        return y+.064*v*max(0,1-abs(y-.26)/.872)
    for p,a,b,top in [
         (front,-.718,.212,[(-.718,.863),(-.654,.946),(-.385,1.13),(-.202,1.237),
             (-.080,1.282),(.061,1.308),(.276,1.327)]),
         (back,.316,1.181,[(.316,1.329),(.521,1.332),(.787,1.324),(.937,1.313),
             (1.038,1.287),(1.106,1.243),(1.149,1.176),(1.171,1.102),(1.181,.993)])]:
        def window(u,v):
            y=lerp(a,b,u)
            return pt(pos(y,v),lerp(belt(y)+.014,fair(pos(y,1),top),v))
        patch('Side glazing',glass,p,window,64,14,outward)
        ring=border(window,64,20)
        tube('Painted surround',paint,p,[(x-s*.014,y,z) for x,y,z in ring],.019,True)
        tube('Glass guide',rubber,p,ring,.010,True)
        tube('Belt weatherstrip',rubber,p,[window(t,0) for t in knots(38)],.012)
        def header(u,v):
            x,y,h=window(u,1)
            return pt(y,lerp(h,edge_z(y),v),-.003*(1-v))
        patch('Cantrail',paint,shell,header,72,8,outward)
        if p==back:
            tube('Quarterlight divider',rubber,p,[window(.816,t) for t in knots(16)],.011)
    for a,b in [(A,-.718),(.212,.316),(1.181,D)]:
        def pillar(u,v):
            y=pos(lerp(a,b,u),v)
            return pt(y,lerp(belt(y),edge_z(y),v),-.0015*sin(pi*v))
        patch('Pillar',paint,shell,pillar,52,18,outward)
        if a>0:
            tube('Door shut',gap,shell,[pillar(.34 if a<1 else .059,t) for t in knots(36)],.0024)
    block('Lower B post',rubber,shell,(s*.718,.237,.591),(.053,.081,.693),.018)
    tube('Roof drip rail',satin,shell,[(s*(roof_x(y)-.034),y,edge_z(y)+.009)
                                    for y in [lerp(B,C,t) for t in knots(60)]],.005)
    tube('Roof hem',paint,shell,[rail(lerp(B,C,t)) for t in knots(52)],.006)
    # Triangular sail, stalk and split mirror housing.
    patch('Sail',rubber,front,lambda u,v:pt(lerp(-.762,-.526,u),belt(lerp(-.762,-.526,u))+.182*u*v,.012),14,9,outward)
    tube('Mirror stalk',rubber,front,[pt(-.598,.882),(.846*s,-.613,.881),(.89*s,-.62,.911)],.033)
    oval('Mirror lower',rubber,front,(.896*s,-.615,.925),(.094,.058,.055))
    oval('Mirror cap',paint,front,(.895*s,-.621,.937),(.096,.061,.05))
    def mirror(u,v):
        a=2*pi*u
        return (s*(.90+.084*cos(a)*v),-.56-.012*v*v-.011*cos(a)*v,.93+.041*sin(a)*v)
    patch('Mirror glass',chrome,front,mirror,44,9,Y)
    tube('Mirror bezel',rubber,front,[mirror(u,1) for u in knots(44)],.006,True)

def roof(f,y):
    return (f*roof_x(y),y,crown(y)-.041*(.24*f*f+.76*f**6))

def screen(f,t,front):
    end,top=(A,B) if front else (D,C)
    y=lerp(end,top,t)
    bulge=(1-f*f)*(1-t)
    return (f*roof_x(y),y+(-.083 if front else .068)*bulge,
            edge_z(y)+(.046 if front else .016)*bulge+.041*t*(1-.24*f*f-.76*f**6))

def glazing():
    patch('Roof panel',paint,shell,lambda u,v:roof(2*u-1,lerp(B,C,v)),52,42,Z)
    patch('Roof liner',lining,cabin,lambda u,v:Vector(roof(2*u-1,lerp(B,C,v)))-Vector((0,0,.031)),34,22,(0,0,-1))
    def windshield(u,v):return screen(2*u-1,v,True)
    def rear_screen(u,v):return screen(2*u-1,v,False)
    for p,f in [(shell,windshield),(boot,rear_screen)]:
        patch('Bonded glass',glass,p,f,56,28,Z)
        tube('Bond line',rubber,p,border(f,56,32),.010,True)
        for j in (0,1):
            sign=2*j-1
            patch('Ceramic edge',rubber,p,lambda u,v:f(j-sign*(.012+.009*(2*v-1)**4)*u,v),6,28,Z)
            tube('Pillar lining',lining,cabin,[Vector(f(j,t))+Vector((-sign*.019,0,-.024)) for t in knots(36)],.022)
            tube('Outer pillar',paint,shell,[Vector(f(j,t))+Vector((sign*.003,0,-.014)) for t in knots(36)],.013)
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

front_profile=[(.177,1.936),(.197,1.974),(.21,1.993),(.222,2.014),(.256,2.026),
               (.317,2.035),(.401,2.05),(.416,2.054),(.423,2.049),(.43,2.055),
               (.492,2.05),(.55,2.027),(.576,2.002),(.58,1.996),
               (.63,1.981),(.699,1.947),(.728,1.917),(.756,1.851)]
rear_profile=[(.211,1.936),(.232,1.975),(.276,2.009),(.375,2.04),
              (.482,2.055),(.502,2.051),(.507,2.046),(.515,2.051),
              (.563,2.041),(.604,2.008),(.62,1.987),(.665,1.979),
              (.78,1.967),(.86,1.96),(.917,1.98),(.949,1.987),(.959,1.973)]

def cap(sign,x,z,d=0):
    end=1.622 if sign<0 else 1.696
    depth=fair(z,front_profile if sign<0 else rear_profile)-end
    r=abs(x)/width(sign*end,z)
    arc=max(0,1-r**(3.65 if sign<0 else 4.1))**.48
    return (x,sign*(end+depth*arc+d),z)

def bumper(sign):
    front=sign<0
    end=1.622 if front else 1.696
    data=front_profile[:14] if front else rear_profile[:11]
    def band(z,t):
        return cap(sign,sin(pi*(t-.5))*width(sign*end,z),z)
    zs=[lerp(a[0],b[0],t) for a,b in zip(data,data[1:]) for t in knots(4)[:-1]]+[data[-1][0]]
    surface('Wraparound bumper',paint,shell,[[band(z,t) for t in knots(96)] for z in zs],(0,sign,0))
    for z in ([.211,.423,.58] if front else [.507,.62]):
        tube('Fascia break',rubber,shell,[band(z,t) for t in knots(96)],.0024)
    if not front:return
    tube('Air dam',rubber,shell,[band(.19,t) for t in knots(96)],.014)
    def duct(u,v):
        return cap(-1,(2*u-1)*(.618+v*.065-.012*(2*v-1)**8),.267+v*.122,.004)
    patch('Intake shadow',gap,shell,duct,64,12,(0,-1,0))
    tube('Rolled intake rim',paint,shell,border(duct,64),.007,True)
    for j in range(4):
        tube('Intake vane',satin,shell,[cap(-1,(2*t-1)*.49,.28+.03*j,.009) for t in knots(40)],.005)
    for s in (-1,1):
        def fog(u,v):
            return cap(-1,s*(.487+.014*v+(.11+.044*v)*u),.28+.09*v,.011)
        patch('Fog lamp reflector',reflector,shell,fog,14,6,(0,-1,0))
        tube('Fog surround',satin,shell,border(fog,14),.009,True)
        for j in range(8):
            tube('Fog lens ribs',chrome,shell,[fog((j+1)/9,t) for t in knots(6)],.002)
        for x in (.34,.408):
            tube('Bumper mould line',satin,shell,[cap(-1,s*x,.395+.178*t,.001) for t in knots(24)],.0014)
    tube('Bumper blade',paint,shell,[cap(-1,.65*(2*t-1),.34,.015) for t in knots(66)],.008)

def emblem(p,s,z):
    def badge(x,h,d=.026):
        return cap(s,x,z+h,d)
    tube('Medallion',chrome,p,[badge(.053*sin(2*pi*t),.053*cos(2*pi*t)) for t in knots(64)],.005,True)
    tube('Bolt',chrome,p,[badge(x,h,.034) for x,h in [(-.071,.009),(.007,.005),(-.007,-.005),(.071,-.009)]],.005)

def nose():
    bumper(-1)
    def brow(r):
        return fair(r,[(0,.727),(.45,.724),(.64,.735),(.836,.745),(1,.753)])
    def bonnet(s,r,v):
        h=brow(r)
        start=cap(-1,s*r*width(-1.622,h),h)
        end=screen(s*r,0,True)
        y=lerp(start[1],end[1],v)
        center=lerp(h,end[2],v)+.021*sin(pi*v)
        line=.59+.285*v
        press=.009*exp(-((r-line+.043)/.052)**2)
        z=center+press*sin(pi*v)+(.007*r**2-.025*r**8)*sin(pi*v)
        # Carry the wing edge into the cowl without a separate flat nose patch.
        z=lerp(z,belt(y)+.051*v**6,r**10)
        x=lerp(abs(start[0]),abs(end[0]),v)
        x+=r**8*(width(y,belt(y))-lerp(width(-1.622,belt(-1.622)),width(A,belt(A)),v))
        return (s*x,y,z)
    for s in (-1,1):
        def scuttle_corner(u,v):
            x,y,z=bonnet(s,1,u)
            return (lerp(s*width(y,belt(y)),x,v),y,lerp(belt(y),z,v))
        patch('Cowl fillet',paint,shell,scuttle_corner,40,8,(s,0,0))
        def shut(v):return .59+.285*v
        for outer in (True,False):
            def panel(u,v):
                r=lerp(shut(v),1,sin(pi*u/2)) if outer else shut(v)*u
                return bonnet(s,r,v)
            patch('Wing crown' if outer else 'Pressed bonnet',paint,shell if outer else hood,panel,40,40,Z)
        tube('Hood shut',gap,hood,[bonnet(s,shut(t),t) for t in knots(44)],.0024)
        def face(r,t,d=0):
            h=lerp(.58,brow(r),t)
            return cap(-1,s*r*width(-1.622,h),h,d)
        def cut(t):return .425+.165*t
        def inner(t):return .446+.102*t+.045*t**5+.015*(1-t)**24
        def outer(t):return .973-.011*t-.085*t**8-.013*(1-t)**24
        def lower(u):return .027+.061*(1-u)**5+.017*u
        def upper(u):return .744+.139*sin(pi*u*.94)-.117*u**12-.034*(1-u)**12
        def lamp(u,v,d=0):
            t=lerp(lower(u),upper(u),v)
            return face(lerp(inner(t),outer(t),u),t,d)
        patch('Hood leading edge',paint,hood,lambda u,v:face(cut(v)*u,v),28,18,(0,-1,0))
        tube('Bonnet edge',gap,hood,[face(cut(t),t,.001) for t in knots(24)],.0025)
        patch('Light inner fillet',paint,shell,lambda u,v:face(lerp(cut(v),inner(v),u),v),6,32,(0,-1,0))
        patch('Wing return',paint,shell,lambda u,v:face(lerp(outer(v),1,sin(pi*u/2)),v),12,24,(s,0,0))
        for high in (False,True):
            def filler(u,v):
                t=lerp(upper(u),1,v) if high else lower(u)*v
                return face(lerp(inner(t),outer(t),u),t)
            patch('Light rail',paint,shell,filler,52,8,Z if high else (0,-1,0))
        patch('Headlamp bucket',gap,shell,lambda u,v:lamp(u,v,-.047),40,12,(0,-1,0))
        surface('Reflector wall',satin,shell,[border(lambda u,v:lamp(u,v,d)) for d in (-.048,.003)])
        tube('Lens gasket',gap,shell,border(lamp),.006,True)
        for i,(a,b,m) in enumerate([(.012,.363,reflector),(.375,.766,reflector),(.78,.993,white)]):
            def optic(u,v):
                depth=-.005-.034*sin(pi*u)*sin(pi*v)+.0018*cos(18*pi*u)
                return lamp(lerp(a,b,u),.052+.90*v,depth)
            patch('Parabolic reflector',m,shell,optic,42,18,(0,-1,0))
            tube('Reflector rim',chrome,shell,border(optic),.003,True)
            if i<2:
                tube('Bowl',chrome,shell,[lamp(lerp(a,b,.5+.426*cos(2*pi*t)),.507+.385*sin(2*pi*t),-.009) for t in knots(48)],.005)
                oval('Bulb shield',chrome,shell,lamp((a+b)/2,.5,-.012),(.023,.018,.018))
            else:
                oval('Turn bulb',amber,shell,lamp(.879,.49,-.013),(.018,.016,.023))
            for j in range(6):
                tube('Optical fluting',chrome,shell,[optic((j+1)/7,t*.26) for t in knots(6)],.0013)
        patch('Headlamp cover',lens,shell,lambda u,v:lamp(u,v,.004+.012*sin(pi*u)*sin(pi*v)),48,20,(0,-1,0))

    def grille(u,v,d=.003):
        w=.292+.061*v-.021*(2*v-1)**8
        return cap(-1,(2*u-1)*w,.594+.116*v,d)
    patch('Radiator opening',gap,hood,grille,48,14,(0,-1,0))
    surface('Grille reveal',rubber,hood,[border(lambda u,v:grille(u,v,d)) for d in (.003,.019)])
    tube('Grille rim',paint,hood,border(lambda u,v:grille(u,v,.018)),.006,True)
    for j in range(6):
        patch('Grille louvre',satin,hood,lambda u,v:grille(u,.044+j*.166+.082*v,.016-.007*v),32,3,(0,-1,0))
    emblem(hood,-1,.652)

def tail():
    bumper(1)
    # The number plate sits in a pressed well below the grip.
    def hatch(x,z):
        inset=fair(abs(x),[(0,.048),(.269,.048),(.289,.044),(.312,.012),(.335,0)])
        inset*=fair(z,[(.63,0),(.655,.86),(.676,1),(.79,1),(.817,0)])
        return cap(1,x,z,-inset)
    def split(z):return .508+.197*(z-.62)-.021*exp(-((z-.62)/.017)**2)
    surface('Tailgate',paint,boot,[[hatch((2*t-1)*split(z),z) for t in knots(104)]
                                  for z in [lerp(.62,.952,v) for v in knots(62)]],Y)
    for s in (-1,1):
        def corner(u,v):
            z=.62+.332*v
            return cap(1,s*lerp(split(z),width(1.696,z),sin(pi*u/2)),z)
        def sail(u,v):
            a=Vector(corner(1,1))
            b=Vector(screen(s,0,False))
            y=lerp(1.696,D,u)
            return a.lerp(b,u).lerp(Vector((s*width(y,belt(y)),y,belt(y))),v)
        patch('Rear shoulder',paint,shell,sail,14,5,(s,0,0))
        patch('Rear corner',paint,shell,corner,36,36,Y)
        def lamp(u,v,d=.006):
            z=lerp(.631+.006*u,.913-.055*u**2,v)
            f=lerp(split(z)+.009,width(1.696,z)-.006-.013*v-.031*v**4,u)
            return cap(1,s*f,z,d+.007*sin(pi*u))
        for lo,hi,m in [(0,.106,red),(.106,.329,stop),(.329,.506,white),(.506,.669,amber),(.669,.914,stop),(.914,1,red)]:
            patch('Rear lens',m,shell,lambda u,v:lamp(u,lerp(lo,hi,v),.011+.001*cos(62*pi*u)),68,7,Y)
            for t in knots(4)[:-1]:
                tube('Fresnel rib',red if m==stop else m,shell,[lamp(u,lerp(lo,hi,t),.013) for u in knots(36)],.0015)
        surface('Lamp sidewall',red,shell,[border(lambda u,v: lamp(u,v,d)) for d in (-.006,.012)])
        tube('Optic gasket',gap,shell,border(lamp),.005,True)
        tube('Liftgate gap',gap,boot,[corner(0,v) for v in knots(46)],.0035)
    def deck(u,v):
        r=sin(pi*(u-.5))
        a=Vector(cap(1,r*width(1.696,.952),.952))
        return a.lerp(Vector(screen(r,0,False)),v)+Vector((0,0,.013*sin(pi*v)*(1-r*r)))
    patch('Deck lip',paint,boot,deck,94,18,Z)
    tube('Lower hem',gap,boot,[hatch(.489*(2*u-1),.621) for u in knots(48)],.003)
    block('Tailgate release',paint,boot,(0,1.98,.82),(.626,.066,.055),.026)
    oval('Boot lock',chrome,boot,(0,2.013,.818),(.015,.007,.015))
    emblem(boot,1,.899)
    block('Latch escutcheon',satin,shell,(0,2.027,.582),(.101,.016,.021),.007)
    block('Rear valance',rubber,shell,(0,1.849,.22),(1.329,.163,.082),.033)
    tube('Tailpipe',satin,shell,[(.479,1.56,.206),(.479,1.981,.198)],.036)
    oval('Exhaust outlet',gap,shell,(.479,1.983,.198),(.031,.002,.031))
    for s,word in [(1,'OPEL'),(-1,'ASTRA')]:
        data=bpy.data.curves.new('Tailgate lettering','FONT')
        data.body=word
        data.align_x='CENTER'
        data.size=.028
        data.space_character=1.17
        data.extrude=.0018
        obj=bpy.data.objects.new('Model script',data)
        bpy.context.collection.objects.link(obj)
        obj.location=cap(1,s*.423,.817,.004)
        obj.rotation_euler=(pi/2,0,pi-s*.094)
        put(obj,chrome,boot)
def plates():
    for s,p,z,y in [(-1,shell,.46,-2.055),(1,boot,.724,1.941)]:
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
    # Body dimensions exclude the antenna, mirrors, wheels and external plates.
    shell['variant']='Astra G Classic II / PL 2007 / 5-door / Z16XEP MT5'
    shell['factory_mm']=[4110,1709,1425,2606,1484,1460]
    shell['tyre']='195/60 R15 88H'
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
