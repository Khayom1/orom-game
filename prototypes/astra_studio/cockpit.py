"""Astra G driver controls. Original geometry in millimetres.

Authoring coordinates are those of the driver, X right and Y aft. Swivels
and vertex buffers convert these to Blender X left and Y aft. Steering and
needles turn clockwise about Blender local -Y. The stick uses +X for forward
and -Y for right. Dial full sweeps are 240 deg (220 km/h and 7,000 rpm) and
100 deg (temperature and fuel).

Photographic references for instrument scales, panel cross sections and controls
(no pixels, logos or models copied):
https://commons.wikimedia.org/wiki/File:Astra_G_instruments_dashboard.jpg
https://commons.wikimedia.org/wiki/File:Opel_Astra-G_Interior.jpg
https://commons.wikimedia.org/wiki/File:Opel_Astra_G_Cabrio_Cockpit.JPG
https://commons.wikimedia.org/wiki/File:Astra_Cabrio_Linea_Rossa_Innenraum.JPG
"""
from math import pi, sin, cos, radians, tau
from mathutils import Vector, Euler
import bpy
import bmesh


def material(name, color, rough=.51, metal=0, light=0):
    m = bpy.data.materials.new('Cockpit ' + name)
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    rgba = tuple((v / 255)**2.2 for v in bytes.fromhex(color)) + (1,)
    p.inputs['Base Color'].default_value = rgba
    p.inputs['Metallic'].default_value = metal
    p.inputs['Roughness'].default_value = rough
    if light:
        p.inputs['Emission Color'].default_value = rgba
        p.inputs['Emission Strength'].default_value = light
    m.diffuse_color = rgba
    return m


def swivel(name, pos, parent, rot=(0, 0, 0)):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.location = Vector((-pos[0], pos[1], pos[2])) / 1000
    obj.rotation_euler = rot
    return obj


def rounded(w, h, r, segments=5):
    r = min(r, w/2-.001, h/2-.001)
    for k,(a,b) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
        for j in range(segments + 1):
            t = (k + j/segments)*pi/2
            yield a*(w/2-r)+r*cos(t), b*(h/2-r)+r*sin(t)


def circle(r,n=36):
    return [(r*cos(t*tau/n),r*sin(t*tau/n)) for t in range(n)]


class Batch:
    """Join static parts sharing the same pivot while keeping their material slots."""
    def __init__(self, parent):
        self.parent = parent
        self.v, self.f, self.ids, self.mats = [], [], [], []

    def faces(self, mat, vertices, faces):
        if mat not in self.mats:
            self.mats.append(mat)
        self.ids.extend([self.mats.index(mat)]*len(faces))
        n = len(self.v)
        self.f.extend(tuple(i+n for i in reversed(f)) for f in faces)
        self.v.extend((-p[0]/1000, p[1]/1000, p[2]/1000) for p in vertices)

    def loft(self, mat, rings, closed=False):
        n = len(rings[0])
        fs = []
        if not closed:
            fs.append(tuple(reversed(range(n))))
            fs.append(tuple(range((len(rings)-1)*n,len(rings)*n)))
        for j in range(len(rings) if closed else len(rings)-1):
            a, b = j*n, ((j+1)%len(rings))*n
            for i in range(n):
                k = (i+1)%n
                fs.append((a+i,a+k,b+k,b+i))
        self.faces(mat,[p for ring in rings for p in ring],fs)

    def box(self, mat, pos, dims, r=2, rot=(0,0,0)):
        w,d,h = dims
        b = min(r*.5, d*.45)
        M = Euler(rot).to_matrix()
        self.loft(mat,[[Vector(pos)+M@Vector((x,y,z))
                        for x,z in rounded(w-2*cut,h-2*cut,r-cut,3)]
                       for y,cut in [(-d/2,b),(-d/2+b,0),(d/2-b,0),(d/2,b)]])

    def turn(self, mat, pos, profile, n=32, closed=False):
        x,y,z = pos
        self.loft(mat,[[(x+i,y+v,z+j) for i,j in circle(r,n)] for v,r in profile],closed)

    def line(self,mat,a,b,r,n=10):
        d = (Vector(b)-Vector(a)).normalized()
        u = d.orthogonal().normalized()
        v = d.cross(u)
        self.loft(mat,[[Vector(p)+u*i+v*j for i,j in circle(r,n)] for p in (a,b)])

    def label(self, mat, pos, size, text, tilt=0):
        curve = bpy.data.curves.new("Stencil","FONT")
        curve.body, curve.align_x, curve.align_y = text,'CENTER','CENTER'
        curve.resolution_u = 2
        src = bpy.data.objects.new('Stencil',curve)
        bpy.context.collection.objects.link(src)
        mesh = src.to_mesh()
        M = Euler((pi/2+tilt,0,pi)).to_matrix()
        self.faces(mat,[Vector(pos)+M@Vector((-v.co.x*size,v.co.y*size,0)) for v in mesh.vertices],
                   [tuple(p.vertices) for p in mesh.polygons])
        src.to_mesh_clear()
        bpy.data.objects.remove(src,do_unlink=True)
        bpy.data.curves.remove(curve)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v,[],self.f)
        for mat in self.mats:
            mesh.materials.append(mat)
        mesh.polygons.foreach_set('material_index',self.ids)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:])
        # The only triangular source faces are single-sided legend glyphs.
        # Recalculation alone can flip these disconnected planar islands.
        for f in bm.faces:
            if len(f.verts)==3 and (f.normal.z if name=='FiveSpeed' else f.normal.y)<0:
                f.normal_flip()
            f.smooth = True
        for e in bm.edges:
            e.smooth = e.calc_face_angle(0) < .85
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        obj.parent = self.parent


def build():
    cabin = bpy.data.objects['Cabin']
    black = material('Apertures','0d0e10',.86)
    pvc = material('Grained vinyl','383b40',.59)
    rubber = material('Rubber','242529',.66)
    bezel = material('Bezel','202225',.41)
    panel = material('Console','505359',.46)
    leather = material('Leather','29282a',.45)
    polished = material('Shift cap','1a191b',.23)
    white = material('Dial ivory','e8e3d9',.51,light=.24)
    orange = material('Amber LCD','ff981e',light=1.6)
    red = material('Vermilion','df2923',light=.24)
    nickel = material('Nickel','c7c8c9',.26,.72)
    b = Batch(cabin)
    # Swept double-curvature fascia. Return over foot wells towards firewall.
    contour = [(-855,780),(-843,855),(-834,874),(-802,882),(-733,891),
               (-675,895),(-627,893),(-590,888),(-567,879),(-548,864),
               (-529,839),(-511,804),(-505,783),(-506,749),(-511,746),
               (-515,743),(-515,715),(-529,602),(-559,518),(-583,498),
               (-660,480),(-845,446)]
    b.loft(pvc,[[(x,y-48*(x/725)**2,z-23*(x/725)**4) for y,z in contour]
                for x in range(-720,721,40)])
    b.box(rubber,(0,-847,358),(1440,42,410),18)
    b.box(rubber,(0,-756,887),(953,44,12),6)
    for j in range(7):
        b.box(black,(0,-771+j*5,894),(920,2.3,1),.4)
    b.box(black,(366,-533,636),(458,32,197),22,(.18,0,0))
    b.box(pvc,(366,-528,636),(451,33,190),19,(.18,0,0))
    b.box(bezel,(339,-498,667),(90,18,39),8)
    b.box(panel,(339,-487,674),(83,8,20),5)
    b.turn(polished,(367,-482,674),[(0,7),(2,6)])
    b.box(nickel,(367,-479,674),(8,1,2),.5)
    b.label(panel,(359,-532,845),11,'AIRBAG')
    # Recessed louvre packs and thumb wheels.
    def vent(x,y,z,w):
        b.box(bezel,(x,y,z),(w+12,41,78),14)
        b.box(black,(x,y+21,z),(w,4,66),9)
        for k in (-2,-1,0,1,2):
            b.box(pvc,(x,y+26,z+k*12),(w-5,10,3),1,(.22,0,0))
        for k in (-1,0,1):
            b.box(rubber,(x+21*k,y+25,z),(3,5,63),1)
        b.box(panel,(x,y+33,z),(23,9,8),3)
    for s in (-1,1):
        vent(643*s,-553,777,94)
        for i in range(6):
            b.box(bezel,(621*s,-638-i*10,884),(58+i*4,5,6),1)
    b.box(bezel,(-632,-543,656),(110,60,119),11)
    b.turn(rubber,(-635,-509,671),[(0,26),(12,23),(14,20)])
    b.box(panel,(-635,-492,671),(13,10,42),6,(0,-.33,0))
    b.label(white,(-635,-508,706),10,'0     o     D')
    for i in range(3):
        b.box(pvc,(-663+i*28,-508,621),(23,19,28),3)
    # Cluster binnacle and slightly raked dial glass plane.
    bx = -360
    b.loft(bezel,[[(bx+x,y,z+h) for x,h in rounded(w,H,r,14)]
                  for y,z,w,H,r in [(-750,865,340,50,24),(-646,843,424,193,92),
                                     (-558,845,420,208,102),(-495,845,412,208,102),
                                     (-488,845,408,202,99),(-486,845,400,197,95)]])
    b.box(black,(bx,-485,840),(391,8,188),93)
    dials = Batch(swivel('DialBoard',(bx,-459,835),cabin,(.23,0,0)))
    for name,x,z,r,limit,step,legend in [
            ('RPM',-59,0,54,7,10,'x1000'),
            ('Speed',59,0,54,220,4,'km/h'),
            ('Fuel',143,-19,25,2,4,'L'),
            ('Temp',-143,-19,25,2,4,'C')]:
        sweep = 240 if r>30 else 100
        major = limit if limit<10 else 11
        dials.turn(pvc,(x,0,z),[(-15,r+6),(2,r+5),(4,r+2),(4,r),(0,r)],64)
        dials.turn(bezel,(x,0,z),[(0,r),(1,r)],64)
        for i in range(major*step+1):
            t = radians(sweep*(i/(major*step)-.5))
            def tick(radius,y):
                return (x+radius*sin(t),y,z+radius*cos(t))
            ink = red if ((name=='RPM' and i>=65) or
                          (name=='Fuel' and i==0) or (name=='Temp' and i==8)) else white
            is_major = i%step==0
            dials.line(ink,tick(r-.3,1.6),tick(r-(6 if is_major else 3),1.6),.65 if is_major else .35,5)
            if is_major:
                n = i//step
                value = {'Temp':('80','90','100'),'Fuel':('0','1/2','1')}.get(name)
                dials.label(white,tick(r*.685,1.4),9.6 if r>30 else 5,
                            value[n] if value else str(n*limit//major))
        dials.label(white,(x,1.4,z+(17 if r>30 else -10)),5.7,legend)
        if r>30:
            dials.box(bezel,(x,1.9,z-33),(48,1,22),9)
            if name=='Speed':
                dials.label(orange,(x,2.6,z-33),7,'182370')
        needle = Batch(swivel('Needle'+name,(x,5,z),dials.parent))
        needle.box(white,(-.5*r*sin(radians(sweep/2)),0,.5*r*cos(radians(sweep/2))),
                   (2.2,1.4,r*.96),.65,(0,radians(-sweep/2),0))
        needle.turn(bezel,(0,0,0),[(-2,5),(3,5),(4,4)])
        needle.finish(name+'Pointer')
    dials.finish('InstrumentCluster')

    # Three-spoke wheel and column switches. Layback on separate fixed parent.
    shaft = swivel('Column',(-360,-313,812),cabin,(.36,0,0))
    fixed = Batch(shaft)
    fixed.turn(rubber,(0,0,0),[(-214,68),(-65,53),(-58,50),(-48,34),(-29,33)])
    for s in (-1,1):
        fixed.line(bezel,(30*s,-94,6),(132*s,-75,40),8)
        fixed.line(rubber,(116*s,-78,35),(173*s,-70,40),14,20)
        fixed.line(panel,(151*s,-74,38),(154*s,-73,38),14.5,20)
    fixed.finish('ColumnStalks')
    w = Batch(swivel('Steering',(0,0,0),shaft))
    w.loft(leather,[[(sin(t)*(167+u),v,cos(t)*(167+u))
                     for u,v in circle(16+3.5*abs(sin(3*t))**12,16)]
                    for t in (i*tau/112 for i in range(112))],True)
    for s in (-1,1):
        w.loft(leather,[[(s*x,y+dy,z+dz) for dy,dz in rounded(depth,height,13)]
                         for x,y,z,depth,height in [(44,0,0,70,111),(89,0,14,50,64),
                                                     (123,0,20,38,48),(145,0,16,34,54),
                                                     (162,0,15,31,62)]])
        w.box(rubber,(122*s,20,19),(34,10,29),12)
        w.box(pvc,(122*s,25,19),(29,6,24),11)
    w.loft(leather,[[(x,y,z) for x,y in rounded(width,d,11)]
                    for z,width,d in [(-162,53,36),(-146,39,34),(-117,36,34),
                                      (-88,53,43),(-49,131,61),(-15,152,66)]])
    w.loft(leather,[[(x,y,z+h) for x,h in rounded(width,H,r,10)]
                    for y,z,width,H,r in [(-37,0,148,130,58),(17,0,156,145,68),
                                          (31,2,148,136,66),(39,3,127,110,52),
                                          (42,4,75,58,28)]])
    w.turn(polished,(0,42,14),[(0,25),(2,24),(3,21)])
    w.turn(nickel,(0,44,14),[(0,19),(1,19),(1,17),(0,17)],48,True)
    for a,end in [((-23,47,17),(2,47,15)),((2,47,15),(-2,47,13)),((-2,47,13),(23,47,11))]:
        w.line(nickel,a,end,1.5)
    w.label(pvc,(0,42,-25),7,'AIRBAG')
    w.finish('WheelAndHorn')
    # Radio, hazard switch, heater stack and ashtray.
    b.loft(panel,[[(x,y+v,z) for x,v in rounded(width,depth,15)]
                  for z,y,width,depth in [(272,-462,181,210),(365,-476,198,193),
                      (428,-502,211,177),(618,-563,236,176),(777,-593,253,160),
                      (885,-628,254,148),(914,-646,231,112),(923,-652,189,79)]])
    b.box(black,(0,-548,864),(194,42,51),14,(.28,0,0))
    b.label(orange,(0,-522,864),18,'14:27     23.5 C',.28)
    for s in (-1,1):
        vent(58*s,-522,779,84)
    b.box(red,(0,-490,779),(19,17,42),5)
    b.label(white,(0,-480,779),13,'/\\')
    b.box(bezel,(0,-478,693),(212,46,73),6)
    b.box(black,(10,-454,711),(162,4,6),2)
    b.turn(rubber,(-82,-452,685),[(0,15),(14,14),(16,12)])
    b.label(white,(-82,-435,685),6,'VOL')
    for row in range(2):
        for i,txt in enumerate(('FM','AM','AS','TP','RDS','CD') if row else '123456'):
            x,z = -48+26*i,672+row*19
            b.box(pvc,(x,-451,z),(24,11,16),3)
            b.label(white,(x,-445,z),7,txt)
    for j in range(3):
        x = (j-1)*68
        b.turn(bezel,(x,-459,600),[(0,31),(8,31),(11,29)])
        b.turn(nickel,(x,-448,600),[(0,25),(2,24),(2,22),(0,21)],36,True)
        b.turn(rubber,(x,-446,600),[(0,22),(20,21),(22,19)])
        angle = (.84,-.68,.33)[j]
        b.box(pvc,(x,-423,600),(12,11,40),5,(0,angle,0))
        b.box(white,(x+14*sin(angle),-416,600+14*cos(angle)),(3,3,7),1,(0,angle,0))
        for i in range(9):
            angle = (i-4)*.47
            b.line(white if j else red if i>4 else nickel,
                   (x+25*sin(angle),-447,600+25*cos(angle)),
                   (x+29*sin(angle),-447,600+29*cos(angle)),.88)
    for j in range(3):
        b.box(bezel,((j-1)*38,-432,543),(36,26,19),6)
        b.label(white,((j-1)*38,-418,543),8,('AC','AIR','DEF')[j])
    b.box(black,(0,-416,485),(175,45,56),7,(.25,0,0))
    b.box(bezel,(0,-386,389),(167,51,72),7,(.23,0,0))
    b.box(pvc,(-23,-354,388),(108,16,53),5,(.23,0,0))
    b.turn(polished,(56,-356,392),[(0,17),(17,16),(18,14)])
    b.turn(nickel,(56,-338,392),[(0,12),(2,12),(2,10),(0,10)],28,True)
    # Tunnel, leather gaiter, lever and parking brake.
    b.loft(rubber,[[(x,y,z+h) for x,h in rounded(width,H,23)]
                   for y,width,z,H in [(-545,200,260,178),(-327,193,255,155),
                       (-147,181,247,141),(180,159,231,106),(414,152,229,101)]])
    b.box(bezel,(0,-190,322),(149,155,10),5)
    b.loft(leather,[[(x,-190+y,z+3*sin(i*2.52)) for i,(x,y) in enumerate(rounded(w,w,15))]
                    for z,w in [(322,143),(340,119),(342,96),(354,111),
                                (363,79),(369,90),(380,45),(396,42)]])
    g = Batch(swivel('GearLever',(0,-190,325),cabin))
    g.line(polished,(0,0,0),(0,0,136),12,24)
    g.loft(leather,[[(x,y,z) for x,y in circle(r)] for z,r in
                   [(100,13),(113,19),(137,28),(149,28),(156,24),(159,20)]])
    g.line(nickel,(0,0,158),(0,0,161),21,36)
    g.label(bezel,(0,-6,162),8,'R  1  3  5',-pi/2)
    g.label(bezel,(0,6,162),8,'    2  4',-pi/2)
    g.finish('FiveSpeed')
    b.line(rubber,(0,219,267),(0,-18,352),17,24)
    b.line(leather,(0,91,314),(0,-42,361),21,24)
    b.line(nickel,(0,-41,361),(0,-53,365),9,20)
    for x in (-484,-365,-244):
        b.line(bezel,(x,-776,545),(x,-642,284),10)
        b.box(rubber,(x,-643,283),(54,21,83),9,(.35,0,0))
        for i in range(-3,4):
            b.box(pvc,(x,-631-i*3.4,287+i*9.4),(47,4,4),1,(.35,0,0))
    fabric = material('Visor cloth','a49f93',.92)
    for s in (-1,1):
        b.box(fabric,(347*s,-57,1324),(430,166,29),12,(.07,0,0))
        b.box(fabric,(348*s,-55,1308),(173,89,6),2,(.07,0,0))
        b.line(pvc,(s*515,-139,1308),(s*570,-123,1347),7)
    b.line(bezel,(0,-266,1261),(0,-148,1201),9)
    b.box(rubber,(0,-138,1203),(247,35,78),26,(.08,0,-.18))
    b.box(material('Mirror','95a3aa',.12,.92),(3,-121,1204),(231,9,66),23,(.08,0,-.18))
    b.finish('Fascia')

