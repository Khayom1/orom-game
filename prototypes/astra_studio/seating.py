"""Astra G upholstery, trim and insulated tub in metres.

Visual references (viewed only, no embedded photography):
https://commons.wikimedia.org/wiki/File:Opel_Astra-G_Interior.jpg
https://commons.wikimedia.org/wiki/File:Opel_Astra_G_innen.jpg
https://dixi-car.pl/doc/opel-astra-classic-dane.pdf

The inset cloth is an original approximation of the dark, patterned fabric.
Back row and luggage trim are estimates; exact PL 2007 trim not verified.
"""
from math import copysign, cos, sin, tau
import bpy
from mathutils import Vector


def material(name, rgb, roughness=.76, metallic=0):
    mat = bpy.data.materials.new("Trim_" + name)
    mat.use_nodes = True
    inputs = mat.node_tree.nodes.get('Principled BSDF').inputs
    color = (*[(x / 255)**2.2 for x in rgb], 1)
    mat.diffuse_color = color
    inputs['Base Color'].default_value = color
    inputs['Roughness'].default_value = roughness
    inputs['Metallic'].default_value = metallic
    return mat


def weave():
    mat = material('Jacquard', (68, 70, 82), .92)
    image = bpy.data.images.new('ClassicJacquard', width=128, height=128, alpha=False)
    image.file_format = 'PNG'
    pixels = []
    for y in range(128):
        for x in range(128):
            u = (x + (y // 32) * 16) % 32
            v = y % 32
            shade = 7 * sin((x + y) * tau / 4) + 4 * cos((x - y) * tau / 8)
            if 10 < u < 22 and 6 < v < 25:
                rgb = (43, 45, 58)
            elif 6 < u < 25 and 3 < v < 7:
                rgb = (115, 72, 67)
            else:
                rgb = (71, 73, 84)
            pixels.extend([(c + shade) / 255 for c in rgb] + [1])
    image.pixels.foreach_set(pixels)
    image.update()
    image.pack()
    tree = mat.node_tree
    tex = tree.nodes.new('ShaderNodeTexImage')
    tex.image = image
    tree.links.new(tex.outputs['Color'], tree.nodes['Principled BSDF'].inputs['Base Color'])
    return mat


class Trim:
    def __init__(self):
        self.cabin = self.parent = bpy.data.objects['Cabin']
        self.cloth = weave()
        self.velour = material('Velour', (45, 46, 54), .94)
        self.felt = material('Felt', (37, 38, 42), .98)
        self.binding = material('Edging', (62, 62, 65))
        self.vinyl = material('Grained', (51, 52, 55), .59)
        self.abs = material('ABS', (28, 29, 32), .47)
        self.chasm = material('Recess', (12, 12, 13))
        self.chrome = material('Lever', (163, 165, 168), .29, .83)
        self.red = material('Release', (192, 34, 27), .58)
        self.web = material('Webbing', (35, 36, 39), .71)

    def skin(self, name, rings, mat, uv=(0, 2), mirror=False):
        n = len(rings[0])
        vertices = [v for ring in rings for v in ring]
        faces = []
        for j in range(0, len(vertices) - n, n):
            for k in range(n):
                a, b = j+k, j+(k+1)%n
                faces.append((a, b, b+n, a+n))
        faces += [tuple(reversed(range(n))), tuple(range(len(vertices)-n, len(vertices)))]
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(vertices, [], faces)
        if mirror:
            mesh.flip_normals()
        mesh.materials.append(mat)
        if mat == self.cloth:
            layer = mesh.uv_layers.new(name="TrimUV")
            for loop in mesh.loops:
                v = vertices[loop.vertex_index]
                layer.data[loop.index].uv = (v[uv[0]] * 8, v[uv[1]] * 8)
        for p in mesh.polygons:
            p.use_smooth = p.index < len(faces)-2
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.parent = self.parent
        obj.matrix_parent_inverse = self.parent.matrix_world.inverted()

    def loft(self, name, mat, sections, axis=2, power=.45, n=16):
        """Sections are (axial station, centre U,V, radii U,V) in cyclic axes."""
        def curve(x):
            return copysign(abs(x)**power, x)
        rings = []
        for h, u, v, ru, rv in sections:
            ring = []
            for i in range(n):
                t = (i+.5)*tau/n
                p = (u+ru*curve(cos(t)), v+rv*curve(sin(t)), h)
                d = 2-axis
                ring.append(p[d:]+p[:d])
            rings.append(ring)
        self.skin(name, rings, mat, (0, 1 if axis == 1 else 2))

    def pad(self, label, mat, center, size, r=.004, lean=0, axis=2, power=.32, n=12):
        coords = [(axis+i)%3 for i in range(3)]
        h, u, v = [center[i] for i in coords]
        d, a, b = [size[i]*.5 for i in coords]
        r = min(d*.9, a*.8, b*.8, r)
        self.loft(label, mat, [(h+z, u, v+z*lean, a-k, b-k)
                               for z,k in ((-d,r),(-d+r,0),(d-r,0),(d,r))], axis, power, n)

    def strip(self, name, mat, points, width, thickness):
        """Carry rectangular cross sections along a path with fixed X width."""
        rings = []
        for i, p in enumerate(points):
            tangent = Vector(points[min(len(points)-1, i+1)])-Vector(points[max(0,i-1)])
            u = Vector((width*.5, 0, 0))
            v = tangent.cross(u).normalized()*(thickness*.5)
            rings.append([Vector(p)+u*a+v*b for a,b in ((-1,-1),(1,-1),(1,1),(-1,1))])
        self.skin(name, rings, mat)

    def headrest(self, x, y, z):
        for a in (-.073,.073):
            self.pad('Guide', self.abs, (x+a,y,z), (.026,.026,.031), power=1)
            self.pad('Post', self.chrome, (x+a,y,z+.034), (.012,.012,.085), power=1)
        self.loft('Head restraint', self.velour, [
            (z+.048,x,y,.092,.039),(z+.054,x,y,.115,.052),
            (z+.082,x,y,.126,.065),(z+.153,x,y-.01,.119,.063),
            (z+.187,x,y-.015,.11,.05),(z+.201,x,y-.016,.092,.036),
            (z+.205,x,y-.016,.06,.021)], power=.56)

    def front(self, side):
        x = .36*side
        for s in (-1, 1):
            self.pad('Runner', self.abs, (x+s*.188,-.02,.23), (.04,.53,.069))
            self.pad('Track', self.binding, (x+s*.188,-.02,.26), (.032,.5,.021))
        self.pad('Apron', self.abs, (x,-.041,.297), (.491,.5,.109), r=.023)
        self.loft('Cushion', self.cloth, [
            (-.302,.373,x,.02,.128),(-.287,.379,x,.054,.157),
            (-.245,.38,x,.066,.163),(-.181,.372,x,.063,.159),
            (-.159,.363,x,.058,.158),(-.149,.359,x,.05,.157),
            (-.135,.36,x,.056,.157),(-.02,.352,x,.054,.159),
            (.101,.351,x,.05,.151),(.13,.347,x,.038,.132)], axis=1)
        self.loft('Back shell', self.velour, [
            (.306,x,.135,.192,.051),(.348,x,.137,.225,.066),
            (.532,x,.161,.226,.061),(.78,x,.212,.226,.052),
            (.906,x,.235,.201,.049),(.948,x,.24,.161,.042),
            (.961,x,.242,.116,.027)])
        self.loft('Lumbar panel', self.cloth, [
            (.39,x,.092,.145,.034),(.452,x,.097,.164,.048),
            (.588,x,.118,.162,.049),(.73,x,.146,.156,.04),
            (.746,x,.151,.156,.036),(.758,x,.154,.156,.042),
            (.867,x,.176,.164,.038),(.922,x,.195,.142,.028),
            (.942,x,.209,.115,.021)])
        for s in (-1,1):
            self.loft('Thigh bolster', self.velour, [
                (y,z,x+s*w,r,t) for y,z,w,r,t in (
                (-.305,.372,.184,.015,.024),(-.289,.381,.189,.046,.041),
                (-.243,.393,.193,.071,.056),(-.14,.403,.197,.084,.058),
                (-.03,.405,.199,.086,.057),(.064,.387,.197,.068,.058),
                (.128,.36,.192,.047,.056))],1,.68)
            self.loft('Flank', self.velour, [
                (z,x+s*w,y,r,t) for z,w,y,r,t in (
                (.326,.184,.125,.048,.051),(.411,.19,.103,.057,.081),
                (.562,.193,.102,.058,.105),(.704,.193,.128,.055,.093),
                (.818,.187,.175,.053,.071),(.899,.168,.21,.044,.055),
                (.943,.142,.23,.028,.029))],power=.72)
            self.strip('Piping', self.binding, [
                (x+s*w,y,z) for w,y,z in ((.190,.026,.411),(.193,-.002,.562),
                (.193,.036,.704),(.187,.105,.818),(.168,.155,.899))],.0025,.003)
        self.pad('Recline wheel', self.abs, (x+side*.248,.133,.355), (.039,.095,.095),
                 axis=0,power=1,n=20)
        self.pad('Hub', self.vinyl, (x+side*.267,.133,.355), (.009,.071,.071),axis=0,power=1)
        self.headrest(x,.228,.954)
        self.buckle(x-side*.267,.05,.398)

    def buckle(self,x,y,z):
        self.pad('Receiver',self.abs,(x,y,z),(.037,.06,.118),lean=-.245)
        self.pad('Belt release',self.red,(x,y-.03,z+.057),(.031,.029,.013))
        self.pad('Slot',self.chasm,(x,y-.005,z+.059),(.025,.006,.004))

    def door(self, s, rear):
        self.parent = bpy.data.objects['Door'+('R' if rear else 'F')+('L' if s>0 else 'R')]
        a,b = (.282,1.186) if rear else (-.772,.211)
        c = (a+b)/2
        z = .845+.055*c

        def panel(name, mat, profile, depth, thick, bevel=.004):
            # YZ perimeter anticlockwise. Additional loops round the leading edges.
            mid_y = sum(y for y,h in profile)/len(profile)
            mid_z = sum(h for y,h in profile)/len(profile)
            self.skin(name, [
                [(s*d,y+(mid_y-y)*shrink,h+(mid_z-h)*shrink) for y,h in profile]
                for d,shrink in ((depth,.04),(depth+bevel,0),
                                 (depth+thick-bevel,0),(depth+thick,.04))], mat, mirror=s<0)

        cut = [(.91,.264),(.914,.288),(.92,.387),(.947,.478),(.991,.558),
               (1.057,.623),(1.13,.679),(b,.712)] if rear else [(b-.032,.264),(b,.294)]
        panel('Door liner',self.vinyl,[(a,.298),(a+.028,.264)]+cut+
              [(b,z+.008),(b-.023,z+.022),(a+.026,z-.029),(a,z-.055)],.746,.05)
        end = b-.052
        stop = b-(.223 if rear else .103)
        panel('Door insert',self.velour,[
            (a+.044,z-.267),(stop-.028,z-.265),(stop,z-.245),
            (end,z-.086),(end-.012,z-.058),(a+.045,z-.101)],.738,.022)
        by = a+.344
        palm = (by+stop)/2
        self.pad('Armrest',self.vinyl,(s*.712,palm,z-.263),(.089,stop-by+.046,.058),.012)
        panel('Grab',self.vinyl, [(by-.037,z-.272),(by+.017,z-.272),
             (by+.028,z-.248),(by-.052,z-.084),(by-.086,z-.087),(by-.088,z-.12)],
             .658,.059,.009)
        self.pad('Latch bezel', self.abs,(s*.72,by-.145,z-.126),(.045,.165,.079),.01)
        self.pad('Latch cavity', self.chasm,(s*.70,by-.145,z-.126),(.022,.136,.054),.007)
        self.pad('Latch', self.chrome,(s*.688,by-.143,z-.134),(.019,.112,.019),.006)
        self.pad('Lock pin',self.abs,(s*.767,b-.041,z+.035),(.013,.013,.055),power=1)
        self.pad('Window rocker',self.abs,(s*.694,by+.062,z-.233),(.038,.035,.017))
        lower = .887 if rear else b-.038
        # A pocket with open top, returned sides and a bottom.
        front = a+.201
        self.pad('Map pocket',self.vinyl,(s*.694,(lower+front)/2,.377),
                 (.023,lower-front,.124),.009)
        self.pad('Pocket base',self.abs,(s*.723,(lower+front)/2,.318),
                 (.078,lower-front,.02))
        for y in (front,lower):
            self.pad('Pocket return',self.vinyl,(s*.722,y,.377),(.069,.02,.125))
        for depth,r,m in ((.726,.162,self.abs),(.705,.146,self.chasm),(.701,.138,self.vinyl)):
            self.pad('Speaker',m,(s*depth,a+.121,.392),(.05 if depth>.71 else .012,r,r),
                     axis=0,power=1,n=24)
        for k in range(-6,7):
            self.pad('Grille',self.abs,(s*.693,a+.121,.392+.01*k),
                     (.004,2*(.065**2-(k*.01)**2)**.5,.005),.001,n=8)
        self.parent = self.cabin

    def tub(self):
        self.pad('Carpet', self.felt,(0,.024,.166),(1.53,1.684,.061))
        self.strip('Bulkhead',self.felt,[(0,-.625,.17),(0,-.754,.248),
                   (0,-.828,.343),(0,-.85,.782)],1.506,.05)
        self.pad('Seat pan',self.felt,(0,.823,.267),(1.163,.529,.182))
        self.pad('Luggage carpet',self.felt,(0,1.485,.49),(1.134,.89,.078))
        self.pad('Loading lip',self.abs,(0,1.883,.555),(1.332,.078,.089))
        self.pad('Shelf',self.felt,(0,1.484,.86),(1.294,.67,.046),.014)
        self.pad('Shelf rib',self.velour,(0,1.743,.882),(1.196,.064,.019))
        self.loft('Rear bench',self.velour,[
            (.548,.405,0,.045,.579),(.582,.406,0,.067,.67),(.875,.397,0,.069,.67),
            (.929,.396,0,.067,.63),(.966,.396,0,.065,.593),(1.045,.396,0,.06,.576)],axis=1)
        self.pad('Split bench back',self.velour,(0,1.098,.684),(1.157,.129,.531),.041,lean=.343)
        for side in (-1,1):
            x = side*.405
            self.pad('Squab',self.cloth,(x,.777,.427),(.36,.467,.101),.039,axis=1)
            self.pad('Back panel',self.cloth,(x,1.053,.687),(.36,.1,.468),.038,lean=.343)
            self.headrest(x,1.181,.942)
            self.buckle(side*.183,.942,.47)
            self.strip('Rear shoulder belt',self.web,[
                (side*.561,1.276,.848),(side*.561,1.208,.951),
                (side*.561,1.124,.955),(side*.561,.949,.466)],.043,.006)
            self.loft('Wheel tub',self.felt,[
                (.295,.562*side,1.336,.029,.381),(.56,.565*side,1.336,.032,.369),
                (.627,.572*side,1.336,.034,.312),(.679,.641*side,1.336,.101,.249),
                (.799,.656*side,1.336,.092,.227),(.854,.665*side,1.336,.083,.201)])
            # Bridge the inboard surface of the wheelhouse to the door aperture.
            self.loft('Wheel arch lining',self.felt,[
                (.22,.666*side,.952,.096,.024),(.39,.666*side,.965,.096,.024),
                (.478,.666*side,.998,.096,.032),(.558,.666*side,1.045,.093,.035),
                (.643,.666*side,1.142,.087,.044),(.716,.666*side,1.27,.084,.063)])
            self.pad('Seat riser',self.felt,(side*.61,.755,.283),(.177,.377,.179),.018)
            self.pad('Toe board liner',self.felt,(side*.676,-.771,.415),(.057,.131,.472),.012)
            self.loft('Pillar trim',self.vinyl,[
                (.22,.726*side,.239,.046,.03),(.808,.726*side,.239,.042,.03),
                (.889,.726*side,.239,.04,.032),(1.139,.688*side,.254,.033,.042),
                (1.294,.638*side,.266,.028,.042)])
            self.pad('Luggage side',self.felt,(side*.658,1.537,.79),(.147,.653,.17),.043)
            self.pad('Kick panel',self.felt,(side*.731,-.82,.406),(.107,.073,.46),.029)
            self.pad('Sill',self.abs,(side*.731,.092,.229),(.095,1.68,.081),.016)
            self.pad('Mat',self.velour,(side*.367,-.42,.201),(.475,.522,.011))
            self.pad('Heel pad',self.abs,(side*.367,-.474,.207),(.314,.18,.009))
            for k in range(10):
                self.pad('Mat grooves',self.vinyl,(side*.367,-.553+.017*k,.212),
                         (.296,.006,.004),.001,n=8)
            self.pad('Upper anchor',self.abs,(side*.66,.238,1.149),(.048,.093,.064),.011)
            self.strip('Shoulder harness',self.web,[(side*.667,.26,1.157),
                       (side*.65,.214,1.123),(side*.653,.211,.817),
                       (side*.677,.195,.397),(side*.7,.171,.24)],.042,.006)
            self.pad('Tongue',self.chrome,(side*.659,.207,.693),(.071,.008,.048))
            self.pad('Tongue slot',self.abs,(side*.645,.201,.694),(.018,.007,.026))


def build():
    trim = Trim()
    trim.tub()
    for side in (-1,1):
        trim.front(side)
        for rear in (False,True):
            trim.door(side,rear)

