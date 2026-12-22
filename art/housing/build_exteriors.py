"""Original exterior typologies (no interiors or surveyed-address claim). Blender 4.x."""
import argparse,json,math,sys
from pathlib import Path
import bpy
from mathutils import Vector

P=argparse.ArgumentParser(description=__doc__)
P.add_argument('--out',required=True,type=Path)
P.add_argument('--render',action='store_true')
P.add_argument('--render-only',action='store_true',help='render from previously saved Blender files')
P.add_argument('--quick',action='store_true',help='Workbench viewport-style render instead of Cycles')
args=P.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
args.out=args.out.resolve();args.out.mkdir(parents=True,exist_ok=True)
TAU=math.tau

def basic(name,rgb,rough=.78,metal=0.):
    mat=bpy.data.materials.new(name);mat.diffuse_color=(*rgb,1.)
    mat.use_nodes=True; node=mat.node_tree.nodes.get('Principled BSDF')
    node.inputs['Base Color'].default_value=(*rgb,1.)
    node.inputs['Roughness'].default_value=rough;node.inputs['Metallic'].default_value=metal
    return mat

def geom(name,vs,fs,mat):
    m=bpy.data.meshes.new(name);m.from_pydata(vs,[],fs);m.update()
    o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o);m.materials.append(mat);return o

def block(name,center,size,mat,yaw=0.):
    if min(size)<=0:raise ValueError((name,size))
    x,y,z=center;sx,sy,sz=(v/2 for v in size);c=math.cos(yaw);s=math.sin(yaw)
    vs=[(x+a*c-b*s,y+a*s+b*c,z+d) for a,b,d in
        [(-sx,-sy,-sz),(sx,-sy,-sz),(sx,sy,-sz),(-sx,sy,-sz),
         (-sx,-sy,sz),(sx,-sy,sz),(sx,sy,sz),(-sx,sy,sz)]]
    return geom(name,vs,[(0,3,2,1),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)],mat)

def tube(name,a,b,r,mat,n=10):
    a,b=Vector(a),Vector(b);t=(b-a).normalized()
    u=t.cross(Vector((0,0,1)))
    if u.length<.01:u=t.cross(Vector((1,0,0)))
    u.normalize();v=t.cross(u).normalized()
    verts=[q+u*math.cos(TAU*j/n)*r+v*math.sin(TAU*j/n)*r for q in (a,b) for j in range(n)]
    faces=[(j,(j+1)%n,(j+1)%n+n,j+n) for j in range(n)]
    faces.extend((tuple(reversed(range(n))),tuple(range(n,2*n))))
    return geom(name,[tuple(p) for p in verts],faces,mat)

class Wall:
    def __init__(self,length,offset,yaw,zmin,zfall,mats):
        self.w=length;self.off=offset;self.yaw=yaw;self.zmin=zmin;self.ztop=zfall;self.m=mats
    def xyz(self,u,n,z):
        c,s=math.cos(self.yaw),math.sin(self.yaw);n+=self.off
        return (u*c-n*s,u*s+n*c,z)
    def box(self,name,u,n,z,w,d,h,material):
        block(name,self.xyz(u,n,z),(w,d,h),self.m[material],self.yaw)
    def perforated(self,openings):
        # Each exterior wall is built around real recesses rather than painted window planes.
        edges=sorted({-self.w/2,self.w/2,*[v for o in openings for v in (o[0],o[1])]})
        bands=sorted({self.zmin,self.ztop,*[v for o in openings for v in (o[2],o[3])]})
        for x0,x1 in zip(edges,edges[1:]):
            for z0,z1 in zip(bands,bands[1:]):
                u=(x0+x1)/2;z=(z0+z1)/2
                if any(a<u<b and c<z<d for a,b,c,d,_ in openings):
                    continue
                self.box('Plaster shell',u,-.091,z,x1-x0,.182,z1-z0,'wall')
        for a,b,c,d,kind in openings:self.detail(a,b,c,d,kind)
    def trim(self,cx,cz,w,h,fr,mat,n=-.019):
        for u in (cx-(w-fr)/2,cx+(w-fr)/2):
            self.box('Frame jamb',u,n,cz,fr,.094,h,mat)
        for z in (cz-(h-fr)/2,cz+(h-fr)/2):
            self.box('Frame crossbar',cx,n,z,w-2*fr,.094,fr,mat)
    def detail(self,a,b,c,d,kind):
        cx,cz=(a+b)/2,(c+d)/2;w,h=b-a,d-c
        self.trim(cx,cz,w+.16,h+.14,.073,'trim',.014)
        self.trim(cx,cz,w-.027,h-.030,.047,'frame',-.062)
        if kind=='door':
            self.box('Closed solid exterior door',cx,-.106,cz,w-.132,.058,h-.128,'door')
            for dz,hh in ((-.48,.57),(.29,.72)):
                self.box('Raised door panel',cx,-.071,cz+dz,w-.295,.026,hh,'panel')
            for dx in (-.16,.0,.16):
                self.box('Panel inset molding',cx+dx,-.052,cz+.29,.013,.028,.65,'door')
            self.box('Metal latch escutcheon',cx+w*.30,-.048,cz-.11,.084,.035,.20,'metal')
            tube('Door handle',self.xyz(cx+w*.30,-.024,cz-.105),self.xyz(cx+w*.18,.005,cz-.105),.012,self.m['metal'])
            self.box('Concrete threshold',cx,.025,c+.010,w+.16,.32,.042,'stone')
        else:
            # Opaque dark glazed panels hide the unmodeled interior.
            self.box('Dark glazing',cx,-.104,cz,w-.116,.016,h-.116,'glass')
            self.box('Central window mullion',cx,-.045,cz,.040,.048,h-.109,'frame')
            if kind=='window':
                self.box('Vent light transom',cx,-.043,cz+h*.18,w-.11,.048,.035,'frame')
            for dx in (-(w-.15)/2,(w-.15)/2):
                self.box('Inner sash bead',cx+dx,-.039,cz,.016,.03,h-.13,'trim')
            self.box('Cast window sill',cx,.062,c-.035,w+.21,.31,.10,'stone')
            self.box('Sill drip edge',cx,.168,c-.058,w+.22,.042,.045,'stone')
            self.box('Lintel head flashing',cx,.044,d+.056,w+.19,.139,.035,'metal')

def roof_part(name,x0,x1,y0,y1,z0,z1,thick,mat):
    geo=[(x0,y0,z0),(x1,y0,z0),(x1,y1,z1),(x0,y1,z1),
         (x0,y0,z0-thick),(x1,y0,z0-thick),(x1,y1,z1-thick),(x0,y1,z1-thick)]
    return geom(name,geo,[(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],mat)

def pitched(width,depth,walltop,rise,m,eave):
    ex=width/2+eave;ey=depth/2+eave
    edge=walltop+.04;peak=edge+rise
    for s in (-1,1):
        a,b,z0,z1=(0.,ey,peak,edge) if s==1 else (-ey,0.,edge,peak)
        panels=math.ceil(ex*2/1.38)
        for j in range(panels):
            xl=-ex+(2*ex*j)/panels;xr=-ex+(2*ex*(j+1))/panels
            roof_part('Sloped roof sheet',xl,xr,a,b,z0,z1,.082,m['roof' if j%4!=2 else 'roofalt'])
        n=math.ceil((2*ex)/.252)
        for j in range(n):
            x=-ex+(j+.5)*(ex*2/n)
            roof_part('Rolled standing seam',x-.012,x+.012,a,b,z0+.032,z1+.032,.037,m['roofalt'])
        block('Gutter bracket rail',(0,s*(ey+.042),edge-.085),(ex*2,.126,.108),m['gutter'])
        for t in (-1,1):block('Gutter end return',(t*ex,s*(ey+.040),edge-.085),(.092,.145,.114),m['gutter'])
        block('Painted timber fascia',(0,s*ey,edge-.077),(ex*2+.055,.095,.153),m['eave'])
        for s1 in (-1,1):
            x=s1*ex
            roof_part('Slope rake closure',x-.031,x+.031,a,b,z0+.012,z1+.012,.138,m['eave'])
    block('Folded ridge flashing',(0,0,peak+.016),(ex*2+.036,.23,.082),m['gutter'])
    for s in (-1,1):
        x=s*(width/2-.008);thick=.17;yy=depth/2
        gz=edge+.03
        # Solid upper gable shell, with two exterior surfaces but no interior finish.
        va=[(x+t*thick,y,z) for t in (-.5,.5) for y,z in [(-yy,walltop),(yy,walltop),(0,peak-.09)]]
        geom('Solid plaster gable',va,[(0,1,2),(3,5,4),(0,3,4,1),(1,4,5,2),(2,5,3,0)],m['wall'])
        x=s*(width/2-.36);y=(depth/2+eave)+.048
        pt0=(x,y,edge-.11);pt1=(x,y-.08,edge-.36);pt2=(x,depth/2+.075,edge-.50);pt3=(x,depth/2+.075,.32)
        for a,b in [(pt0,pt1),(pt1,pt2),(pt2,pt3),(pt3,(x,depth/2+.19,.15))]:
            tube('Drainpipe',a,b,.049,m['gutter'])
        for z in (.68,1.84,edge-.80):
            block('Downpipe clamp',(x,depth/2+.074,z),(.139,.132,.045),m['metal'])
    return peak+.057

def plinth_faces(w,d,z,m):
    block('Concrete footing to grade',(0,0,z/2),(w+.09,d+.08,z),m['base'])
    # A few staggered exterior block seams; different geometry for stone wainscot.
    for a in [(-math.pi/2,d,w/2),(math.pi/2,d,w/2),(0.,w,d/2),(math.pi,w,d/2)]:
        r=Wall(a[1],a[2],a[0],0.,z,m)
        for j in range(int(a[1]/.75)):
            x=-a[1]/2+(j+.55)*.75; s=.011 if j%2 else -.016
            r.box('Plinth mortar joint',x-s,.049,z*.47,.012,.008,z*.50,'mortar')

def steps(xc,w,back,rise,m,n=3):
    t=.245
    for k in range(n):
        height=rise*(k+1)/n
        deep=(n-k)*t+.125
        block('Solid entry tread',(xc,back+deep/2,height/2),(w,deep,height),m['stone'])
        block('Protected concrete nosing',(xc,back+deep+.014,height-.024),(w+.036,.070,.047),m['trim'])

def terrace(width,depth,m):
    y=depth/2
    block('Shaded courtyard terrace',(0,y+.61,.102),(width-.38,1.22,.204),m['stone'])
    # Post-and-header awning faces the inner yard, with clear walking space.
    for x in (-(width/2-.45),-1.63,1.62,width/2-.44):
        z=.23
        block('Porch cast pedestal',(x,y+1.04,z+.128),(.32,.32,.256),m['base'])
        block('Painted ayvon porch post',(x,y+1.04,1.481),(.158,.158,2.03),m['eave'])
        block('Timber post capital',(x,y+1.04,2.507),(.245,.238,.117),m['eave'])
    block('Timber porch header',(0,y+1.04,2.58),(width-.22,.173,.19),m['eave'])
    roof_part('Sloping courtyard awning',-width/2+.08,width/2-.08,y-.015,y+1.37,2.90,2.639,.065,m['roofalt'])
    for j in range(17):
        x=-width/2+.24+j*(width-.48)/16
        roof_part('Porch projecting wood rafter',x-.038,x+.038,y+.01,y+1.34,2.807,2.578,.06,m['eave'])
    block('Porch edge fascia',(0,y+1.374,2.615),(width-.15,.083,.123),m['eave'])
    steps(-.30,2.01,y+1.22,.204,m,2)

def house(kind):
    single=kind=='panj_courtyard_home'
    w,d,zbase,zroof=(9.30,6.65,.27,3.06) if single else (9.16,7.28,.335,5.95)
    m={
      'wall':basic('Warm matte plaster' if single else 'Soft cream render',(.64,.53,.355) if single else (.668,.594,.427),.91),
      'trim':basic('Pale painted lime trim',(.775,.717,.542),.89),
      'stone':basic('Sanded concrete',(.383,.368,.324),.81),
      'base':basic('Mineral foundations',(.246,.233,.200),.91),
      'mortar':basic('Matte mortar shade',(.150,.139,.120),.95),
      'eave':basic('Painted timber eaves',(.101,.188,.166) if single else (.206,.226,.173),.81),
      'roof':basic('Painted corrugated roofing',(.189,.074,.047) if single else (.089,.153,.126),.62,.11),
      'roofalt':basic('Weathered roofing seams',(.236,.091,.047) if single else (.106,.181,.142),.67,.13),
      'gutter':basic('Patinated painted zinc',(.162,.134,.100) if single else (.141,.181,.154),.59,.37),
      'frame':basic('Painted opening joinery',(.088,.166,.143) if single else (.123,.175,.151),.66),
      'door':basic('Amber varnished wood',(.253,.116,.048),.73),
      'panel':basic('Raised wooden panels',(.350,.171,.070),.68),
      'metal':basic('Dark cast metal',(.103,.106,.096),.50,.57),
      'glass':basic('Muted opaque glazing',(.053,.086,.087),.34,.21)
    }
    plinth_faces(w,d,zbase,m)
    spans={
        'front':Wall(w,d/2,0.,zbase,zroof,m),
        'right':Wall(d,w/2,-math.pi/2,zbase,zroof,m),
        'left':Wall(d,w/2,math.pi/2,zbase,zroof,m),
        'rear':Wall(w,d/2,math.pi,zbase,zroof,m)}
    if single:
        openings={
        'front':[(-3.40,-1.93,1.08,2.26,'window'),(-.84,.26,.27,2.42,'door'),(1.68,3.12,1.08,2.26,'window')],
        'right':[(-.75,.45,1.15,2.25,'window')],'left':[(-.62,.32,1.18,2.15,'window')],
        'rear':[(-2.90,-1.55,1.20,2.26,'window'),(1.75,2.78,1.29,2.24,'window')]}
    else:
        openings={
        'front':[(-3.38,-2.20,1.05,2.30,'window'),(-1.75,-.44,.335,2.53,'door'),
                 (.33,1.60,1.04,2.32,'window'),(2.43,3.61,1.12,2.24,'window'),
                 (-3.24,-1.94,3.80,5.02,'window'),(-.65,.72,3.88,5.06,'window'),(2.14,3.50,3.82,5.02,'window')],
        'right':[(-1.95,-.67,1.14,2.33,'window'),(.72,1.55,1.30,2.23,'window'),(-1.80,-.65,3.92,5.09,'window'),(.65,1.83,3.90,5.04,'window')],
        'left':[(-1.58,-.43,1.08,2.27,'window'),(.85,1.63,1.24,2.16,'window'),(-1.76,-.43,3.81,5.05,'window')],
        'rear':[(-2.75,-1.57,1.16,2.42,'window'),(1.72,2.83,1.18,2.38,'window'),
                (-2.92,-1.71,3.79,5.10,'window'),(1.69,2.93,3.78,5.10,'window')]}
    for side,r in spans.items():
        r.perforated(openings[side])
        if not single:
            for z in (2.986,zroof-.205):
                r.box('Raised horizontal plaster stringcourse',0,.023,z,r.w,.10,.097,'trim')
            for sign in (-1,1):
                r.box('Plastered corner return',sign*(r.w/2-.115),.019,(zbase+zroof)/2,.217,.083,zroof-zbase,'trim')
    roof_z=pitched(w,d,zroof,1.25 if single else 1.215,m,.407 if single else .361)
    if single:terrace(w,d,m)
    else:
        steps(-1.095,1.94,d/2,.335,m)
        for x in (-1.86,-.33):
            block('Canopy steel brace',(x,d/2+.30,2.731),(.125,.69,.108),m['eave'])
        roof_part('Street entry canopy',-2.12,-.055,d/2-.025,d/2+.86,2.968,2.813,.107,m['roof'])
        block('Canopy front fascia',(-1.088,d/2+.86,2.778),(2.065,.082,.144),m['eave'])
    for sign in (-1,1):
        x=sign*(w/2+.095);z=zroof+.36
        # A small outside gable vent, with opaque occlusion panels and real louvers.
        block('Gable vent recess shadow',(x,0,z),(.044,.665,.332),m['metal'])
        for j in range(5):
            block('Gable ventilator slat',(x+sign*.029,0,z-.105+j*.052),(.071,.60,.032),m['eave'])
        for y in (-.344,.344):
            block('Gable ventilator vertical trim',(x,y,z),(.070,.058,.372),m['eave'])
    return w,d,roof_z,m

def model(kind):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    w,d,roof,m=house(kind)
    o=[o for o in bpy.context.scene.objects if o.type=='MESH']
    xyz=[tuple(v.co) for p in o for v in p.data.vertices]
    low=[min(v[k] for v in xyz) for k in range(3)]
    high=[max(v[k] for v in xyz) for k in range(3)]
    tri=0
    for p in o:p.data.calc_loop_triangles();tri+=len(p.data.loop_triangles)
    assert tri<14000 and abs(low[2])<1e-6 and abs(roof-high[2])<.045,(kind,tri,low,high,roof)
    bpy.ops.object.select_all(action='DESELECT')
    for p in o:p.select_set(True)
    bpy.context.view_layer.objects.active=o[0]
    bpy.ops.object.join()
    chosen=bpy.context.object;chosen.name=kind;chosen.data.name=kind+"_exterior"
    chosen['exterior_only']=True;chosen['coordinate_system']="Blender metres; facade +Y; origin wall footprint center at grade"
    chosen['wall_box_m']=[w,d];chosen['reference_kind']='Original reusable typology; not surveyed'
    bpy.ops.wm.save_as_mainfile(filepath=str(args.out/(kind+'.blend')))
    bpy.ops.export_scene.gltf(filepath=str(args.out/(kind+'.glb')),export_format='GLB',use_selection=True,export_extras=True,export_animations=False)
    print('OROM_EXTERIOR',kind,len(o),tri,low,high,flush=True)
    return {'asset':kind,'wall_footprint_width_depth_m':[w,d],'aabb_min_m':low,'aabb_max_m':high,'triangles':tri,
            'facade_axis':'+Y','origin':'wall footprint center at grade','sealed_windows_doors':True,
            'source_claim':'original typology/modeling sample, no actual address surveyed'}

def render(kind,w,d,z):
    scene=bpy.context.scene
    scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=18;scene.cycles.use_denoising=False
    scene.render.threads_mode='FIXED';scene.render.threads=4
    if args.quick:
        scene.render.engine='BLENDER_WORKBENCH'
        sh=scene.display.shading
        sh.light='STUDIO';sh.color_type='MATERIAL'
        sh.show_shadows=True;sh.show_cavity=True;sh.cavity_type='BOTH'
        sh.show_specular_highlight=True
        scene.display.render_aa='8'
    floor=basic('Neutral preview earthen stage',(.315,.269,.197),.94)
    block('Preview floor / not exported',(0,0,-.09),(300,300,.16),floor)
    plaza=basic('Neutral preview patio concrete',(.396,.365,.302),.92)
    block('Preview apron / not exported',(0,0,-.028),(w+2.4,d+3.2,.045),plaza)
    if scene.world is None:scene.world=bpy.data.worlds.new("Preview ambient sky")
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.55,.64,.78,1);bg.inputs[1].default_value=.26
    def light(label,xyz,color,power,size):
        data=bpy.data.lights.new(label,'AREA');data.energy=power;data.color=color;data.shape='DISK';data.size=size
        obj=bpy.data.objects.new(label,data);bpy.context.collection.objects.link(obj);obj.location=xyz
        obj.rotation_euler=(Vector((0,0,z*.47))-obj.location).to_track_quat('-Z','Y').to_euler()
    light('Warm sky key',(0,8,14),(1.,.82,.63),2200.,6.0)
    light('Quiet cool sky fill',(-9,4,8),(.64,.78,1.0),900.,8.5)
    light('Soft roof rim',(3,-8,8),(1.,.89,.72),1700.,7.5)
    camdata=bpy.data.cameras.new('Exterior 3/4 evidence');cam=bpy.data.objects.new(camdata.name,camdata)
    bpy.context.collection.objects.link(cam);cam.location=(13.5,18.5,z*.5+8.5)
    cam.rotation_euler=(Vector((0,.27,z*.42))-cam.location).to_track_quat('-Z','Y').to_euler()
    camdata.type='ORTHO';camdata.ortho_scale=15.50 if z>5 else 15.15;scene.camera=cam
    scene.render.resolution_x=940;scene.render.resolution_y=740;scene.render.resolution_percentage=100
    scene.view_settings.view_transform='AgX'
    scene.render.image_settings.file_format='PNG';scene.render.filepath=str(args.out/(kind+('_workbench.png' if args.quick else '_blender.png')))
    bpy.ops.render.render(write_still=True)

# Save both portable models first; renders are optional and never included in the assets.
meta_file=args.out/'house_typologies_metadata.json'
if args.render_only:
    metadata=json.loads(meta_file.read_text())
else:
    metadata=[model(i) for i in ('panj_courtyard_home','panj_street_residence')]
    meta_file.write_text(json.dumps(metadata,indent=2)+'\n')
if args.render or args.render_only:
    for row in metadata:
        kind=row['asset'];w,d=row['wall_footprint_width_depth_m']
        bpy.ops.wm.open_mainfile(filepath=str(args.out/(kind+'.blend')))
        render(kind,w,d,row['aabb_max_m'][2])

