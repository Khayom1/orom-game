"""OROM fictional rural hospital. Builds/reimports the 3D geometry for hospital verification."""
import bpy, math, random, os, sys, json, time
from mathutils import Vector
from pathlib import Path
ROOT=Path(__file__).resolve().parent
os.chdir(ROOT); sys.path.insert(0,str(ROOT))
O=ROOT/"out"; O.mkdir(exist_ok=True)
args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
MODE=args[0] if args else 'stage'
QUALITY=args[1] if len(args)>1 else 'draft'
def reset():
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
    for d in tuple(bpy.data.collections):
        if d.name=="Collection" and not d.objects and not d.children: bpy.data.collections.remove(d)
def principled(name, color, rough=.8, metal=0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Base Color'].default_value=(*color,1)
    p.inputs['Roughness'].default_value=rough; p.inputs['Metallic'].default_value=metal
    return m
def rocky(name,c0,c1,scale,micro=.35):
    m=principled(name,c1); N=m.node_tree.nodes; L=m.node_tree.links; p=N.get('Principled BSDF')
    co=N.new('ShaderNodeTexCoord'); noise=N.new('ShaderNodeTexNoise'); noise.inputs['Scale'].default_value=scale; noise.inputs['Detail'].default_value=4
    L.new(co.outputs['Object'],noise.inputs['Vector'])
    r=N.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position=.19; r.color_ramp.elements[0].color=(*c0,1)
    r.color_ramp.elements[1].position=.82; r.color_ramp.elements[1].color=(*c1,1)
    L.new(noise.outputs['Fac'],r.inputs[0]); L.new(r.outputs[0],p.inputs['Base Color'])
    fi=N.new('ShaderNodeTexNoise'); fi.inputs['Scale'].default_value=55; fi.inputs['Detail'].default_value=3
    L.new(co.outputs['Object'],fi.inputs['Vector']); bu=N.new('ShaderNodeBump'); bu.inputs['Strength'].default_value=micro; bu.inputs['Distance'].default_value=.06
    L.new(fi.outputs['Fac'],bu.inputs['Height']); L.new(bu.outputs['Normal'],p.inputs['Normal'])
    return m
def mesh(name,V,F,mat):
    m=bpy.data.meshes.new(name); m.from_pydata(V,[],F); m.update()
    ob=bpy.data.objects.new(name,m); bpy.context.collection.objects.link(ob)
    if mat: ob.data.materials.append(mat)
    return ob
def cube(name,loc,dim,mat):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    ob=bpy.context.object; ob.name=name; ob.dimensions=dim
    if mat: ob.data.materials.append(mat)
    return ob
def rod(name,a,b,r,mat,vertices=8):
    a,b=Vector(a),Vector(b); d=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=vertices,radius1=r,radius2=r*.65,depth=d.length,location=(a+b)/2)
    ob=bpy.context.object; ob.name=name; ob.rotation_euler=d.to_track_quat('Z','Y').to_euler(); ob.data.materials.append(mat); return ob
def setrender():
    s=bpy.context.scene
    s.render.engine='BLENDER_EEVEE_NEXT' if QUALITY=='realtime' else 'CYCLES'
    if QUALITY=='realtime':
        s.eevee.taa_render_samples=40
    elif QUALITY in ('final','review'):
        s.cycles.samples=88 if QUALITY=='final' else 58; s.cycles.adaptive_threshold=.045 if QUALITY=='final' else .065; s.cycles.adaptive_min_samples=14; s.cycles.use_denoising=False; s.cycles.max_bounces=6; s.cycles.transparent_max_bounces=7
    else:
        s.cycles.samples=14; s.cycles.use_denoising=False; s.cycles.max_bounces=4; s.cycles.transparent_max_bounces=6
    s.render.film_transparent=False
    s.render.threads_mode='FIXED'; s.render.threads=int(os.environ.get('OROM_THREADS','5')); s.render.film_transparent=False
    s.render.image_settings.file_format='PNG'; s.render.image_settings.color_mode='RGB'
    s.view_settings.view_transform='AgX'; s.view_settings.look='AgX - Medium High Contrast'
    return s
def lights(exterior=True):
    w=bpy.context.scene.world; w.use_nodes=True; n=w.node_tree.nodes; n.clear(); l=w.node_tree.links
    sky=n.new('ShaderNodeTexSky'); sky.sky_type='NISHITA'; sky.sun_elevation=math.radians(27); sky.sun_rotation=math.radians(236); sky.sun_disc=False
    bg=n.new('ShaderNodeBackground'); bg.inputs['Strength'].default_value=.28 if exterior else .43
    out=n.new('ShaderNodeOutputWorld'); l.new(sky.outputs[0],bg.inputs[0]); l.new(bg.outputs[0],out.inputs[0])
    bpy.ops.object.light_add(type='SUN',location=(-8,-9,12)); ob=bpy.context.object; ob.name='Preview sunlight'
    ob.rotation_euler=Vector((.86,1.02,-.98)).to_track_quat('-Z','Y').to_euler()
    ob.data.energy=2.8 if exterior else 3.1; ob.data.angle=math.radians(3.3); ob.data.color=(1.0,.86,.71)
    if not exterior:
        for x,q in [(-5.9,54),(-3.2,55),(3.2,58),(5.9,54)]:
            area((x,-4.43,1.88),(x*.93,-.65,.92),q,1.38,(.85,.92,1.0),'Front reflected daylight')
        for x,k in [(-7.51,-1),(7.51,1)]:
            area((x,2.42,1.92),(4.5*k,2.44,.81),44,1.6,(.84,.93,1.0),'Ward/exam reflected daylight')
        area((.13,-4.50,2.48),(.91,-.55,.94),22,1.4,(1.0,.89,.76),'Open entry reflected daylight')
        area((-.9,-2.4,2.95),(2.82,-.75,.92),17,2.2,(1.0,.91,.79),'Preview room bounce')
    else:
        area((.45,-4.52,2.36),(.9,-2.11,.92),29,1.2,(.86,.94,1),'Entry reflected daylight')
        if QUALITY=='draft':
            area((-4,-8,7),(0,0,1.6),275,9,(.80,.89,1),'Preview sky bounce')
def area(loc,target,power,size,color,name):
    bpy.ops.object.light_add(type='AREA',location=loc); o=bpy.context.object; o.name=name
    o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    o.data.energy=power; o.data.shape='DISK'; o.data.size=size; o.data.color=color
def terrain():
    rng=random.Random(52282)
    soil=rocky('Preview / dry meadow soil',(.089,.068,.037),(.21,.177,.093),1.14,.38)
    green=principled('Preview / dry sage blades',(.16,.178,.068),.91)
    dry=principled('Preview / ocher grass tips',(.32,.247,.104),.97)
    boulder=rocky('Preview / riverbed gravel',(.085,.075,.069),(.29,.246,.185),1.4,.2)
    def h(x,y):
        e=math.hypot(max(0,abs(x)-8.65),max(0,abs(y)-5.3))
        return -.052+min(1,e/12)*(.26*math.sin(.13*x+.25*y)+.16*math.sin(.46*x-.19*y)) + max(0,y-8)*.012
    N=84; lim=65; V=[(-lim+2*lim*i/N,-lim+2*lim*j/N,h(-lim+2*lim*i/N,-lim+2*lim*j/N)) for j in range(N+1) for i in range(N+1)]
    F=[(j*(N+1)+i,j*(N+1)+i+1,(j+1)*(N+1)+i+1,(j+1)*(N+1)+i) for j in range(N) for i in range(N)]
    o=mesh('Preview terrain / meadow',V,F,soil)
    for p in o.data.polygons: p.use_smooth=True
    # Blend the footpath into the same terrain surface: no floating sheet or hard seam.
    nd=soil.node_tree.nodes; lk=soil.node_tree.links; bs=nd.get('Principled BSDF')
    links=list(lk)
    prior=next(x.from_socket for x in links if x.to_socket==bs.inputs['Base Color'])
    geo=nd.new('ShaderNodeNewGeometry'); sep=nd.new('ShaderNodeSeparateXYZ')
    link=lk.new; link(geo.outputs['Position'],sep.inputs[0])
    def m(op,a,b=0):
        n=nd.new('ShaderNodeMath'); n.operation=op
        for j,v in enumerate((a,b)):
            if isinstance(v,(int,float)):n.inputs[j].default_value=v
            else:link(v,n.inputs[j])
        return n.outputs[0]
    xpos=m('SUBTRACT',sep.outputs[0],.03)
    ymask=m('MINIMUM',m('LESS_THAN',sep.outputs[1],-5.5),m('GREATER_THAN',sep.outputs[1],-28.0))
    n=nd.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value=4.6; n.inputs['Detail'].default_value=3
    link(geo.outputs['Position'],n.inputs['Vector'])
    path_coord=m('ADD',m('ABSOLUTE',xpos),m('MULTIPLY',n.outputs['Fac'],.26))
    mm=nd.new('ShaderNodeMapRange'); mm.clamp=True; mm.interpolation_type='SMOOTHERSTEP'
    link(path_coord,mm.inputs['Value']); mm.inputs['From Min'].default_value=1.06; mm.inputs['From Max'].default_value=1.72
    mm.inputs['To Min'].default_value=1; mm.inputs['To Max'].default_value=0
    fact=m('MULTIPLY',mm.outputs['Result'],ymask)
    ramp=nd.new('ShaderNodeValToRGB'); ramp.color_ramp.elements[0].color=(.112,.076,.039,1)
    ramp.color_ramp.elements[1].color=(.24,.181,.101,1); link(n.outputs['Fac'],ramp.inputs['Fac'])
    mix=nd.new('ShaderNodeMixRGB'); link(fact,mix.inputs[0]); link(prior,mix.inputs[1])
    link(ramp.outputs[0],mix.inputs[2]); link(mix.outputs[0],bs.inputs['Base Color'])
    V=[]; F=[]; mids=[]
    for i in range(4900):
        x=rng.uniform(-19,19); y=rng.uniform(-18,15)
        if (-8.4<x<8.4 and -5.17<y<5.3) or (abs(x-.06)<1.44 and -18<y<-4.6): continue
        if math.sin(x*1.05+y*1.4)+math.sin(x*.63-y*.98)<-.38: continue
        c=h(x,y); size=rng.uniform(.075,.28)
        for j in range(rng.randint(4,8)):
            t=rng.uniform(0,math.tau); b=rng.uniform(.016,.045)
            px=x+rng.uniform(-.086,.086); py=y+rng.uniform(-.086,.086); a=len(V)
            dx=math.cos(t); dy=math.sin(t); bend=rng.uniform(.27,.56)*size
            V.extend([(px-dy*b/2,py+dx*b/2,c),(px+dy*b/2,py-dx*b/2,c),(px+dx*bend,py+dy*bend,c+size*rng.uniform(.48,1.15))])
            F.append((a,a+1,a+2)); mids.append(rng.randrange(3)==0)
    o=mesh('Preview terrain / scrub detail',V,F,green); o.data.materials.append(dry)
    for p,m in zip(o.data.polygons,mids): p.material_index=int(m)
    for i in range(105):
        x=rng.uniform(-14,14); y=rng.uniform(-14,6)
        if -8.39<x<8.39 and -5.15<y<5.3: continue
        if -1.25<x<1.25 and -8.15<y<-4.55: continue
        r=rng.uniform(.024,.16)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=r,location=(x,y,h(x,y)+r*.16))
        o=bpy.context.object; o.name='Preview / path stone'; o.scale=(rng.uniform(.85,1.6),rng.uniform(.7,1.48),rng.uniform(.4,.72)); o.rotation_euler.z=rng.random()*6; o.data.materials.append(boulder)
    ridge=[rocky('Preview / misty ridge '+str(j),a,b,.08,.10) for j,(a,b) in enumerate([
        ((.10,.111,.104),(.198,.209,.166)),((.111,.133,.144),(.213,.245,.257)),((.155,.175,.203),(.25,.29,.316))])]
    # Ridge sheets are layered in distance and wrap the camera's northeast sightline.
    for j in range(3):
        V=[]; F=[]; rng2=random.Random(1803+j*140)
        for i in range(111):
            t=i/110; theta=math.radians(-27+174*t); R=84+j*39
            ar=4.2+j*4.4+abs(math.sin(t*11+j*.74))*5.2+abs(math.sin(t*28+.8*j))*2.0+math.sin(t*73)*.5+rng2.uniform(0,.68)
            X=math.cos(theta)*R; Y=math.sin(theta)*R
            for k in range(5):
                q=k/4; V.append((X*(.74+q*.26),Y*(.75+q*.25),q*ar-.7))
        for i in range(110):
            for l in range(4):
                a=i*5+l; F.append((a,a+1,a+6,a+5))
        o=mesh('Preview / mountain ridge '+str(j),V,F,ridge[j])
        for p in o.data.polygons: p.use_smooth=True
    bark=rocky('Preview / poplar bark',(.042,.034,.026),(.127,.098,.057),4.1,.21)
    leafm=[principled('Preview / poplar crown '+str(i),c,.88) for i,c in enumerate([(.092,.146,.045),(.149,.203,.062),(.181,.217,.081),(.205,.25,.092)])]
    for ti,(x,y,Z) in enumerate([(-12.1,.50,7.0),(-13.5,2.7,8.0),(10.9,4.8,6.2),(12.6,5.9,7.4)]):
        z=h(x,y); rod('Preview / poplar trunk',(x,y,z),(x+.13,y+.04,z+Z*.89),Z*.021,bark)
        for k in range(7):
            zz=z+Z*(.35+.079*k); t=k*2.39; le=(1.33-.12*k)*(.84+ti*.025)
            a=(x+.10,y+.04,zz-.44); b=(x+math.cos(t)*le,y+math.sin(t)*le,zz+.95)
            rod('Preview / branch',a,b,.053,bark)
        VV=[]; FF=[]; MM=[]
        for k in range(625):
            zz=rng.uniform(.34,1); factor=(1-((zz-.57)/.46)**2)**.55; rad=(.25+.87*factor)*math.sqrt(rng.random())*Z/7
            t=rng.uniform(0,6.283); px=x+math.cos(t)*rad+.1; py=y+math.sin(t)*rad; pz=z+zz*Z; s=rng.uniform(.037,.128)
            for n in range(3):
                t1=rng.uniform(0,6.283); dx=math.cos(t1)*s; dy=math.sin(t1)*s; a=len(VV)
                ax=Vector((dx,dy,.6*s)); bx=Vector((-dy*.47,dx*.47,-.16*s))
                tip=Vector((px,py,pz))
                VV.extend([tuple(tip-ax),tuple(tip-.37*ax+bx*.78),tuple(tip+.23*ax+bx),tuple(tip+ax),tuple(tip+.29*ax-bx*.83),tuple(tip-.37*ax-bx*.73)])
                FF.append(tuple(range(a,a+6))); MM.append(rng.randrange(4))
        o=mesh('Preview / layered poplar canopy',VV,FF,leafm[0])
        for m in leafm[1:]:o.data.materials.append(m)
        for p,m in zip(o.data.polygons,MM):p.material_index=m
def render(name,loc,look,lens,rx,ry):
    s=bpy.context.scene
    bpy.ops.object.camera_add(location=loc); cam=bpy.context.object; cam.name=name
    cam.rotation_euler=(Vector(look)-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.lens=lens; cam.data.clip_end=500; s.camera=cam
    f=1 if QUALITY=='final' else .865 if QUALITY in ('realtime','review') else .58
    s.render.resolution_x=int(rx*f); s.render.resolution_y=int(ry*f); s.render.resolution_percentage=100
    s.render.filepath=str(O/(name+('' if QUALITY=='final' else '-realtime' if QUALITY=='realtime' else '-review' if QUALITY=='review' else '-draft')+'.png'))
    print('RENDER',s.render.filepath,flush=True); bpy.ops.render.render(write_still=True)
def audit_geometry(tag):
    result={'mesh_objects':0,'triangles':0,'materials':0}
    mats=set(); dg=bpy.context.evaluated_depsgraph_get()
    for ob in bpy.context.scene.objects:
        if ob.type not in ('MESH','CURVE','FONT','SURFACE'):continue
        ev=ob.evaluated_get(dg); m=ev.to_mesh()
        if m:
            m.calc_loop_triangles(); result['mesh_objects']+=1; result['triangles']+=len(m.loop_triangles)
            mats.update(n.name for n in m.materials if n); ev.to_mesh_clear()
    result['materials']=len(mats); print('GEOMETRY',tag,result,flush=True); return result
def export_glb(name):
    kw=dict(filepath=str(O/name),export_format='GLB',export_yup=True,export_extras=True,
      export_apply=True, export_tangents=True, export_cameras=False, export_lights=False,export_animations=False,
      export_image_format='AUTO',export_image_quality=83)
    supported=bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    kw={k:v for k,v in kw.items() if k in supported}
    bpy.ops.export_scene.gltf(**kw)
def build():
    import exterior, interior
    exterior.build(); shell=set(bpy.context.scene.objects); interior.build()
    for ob in set(bpy.context.scene.objects)-shell:
        if not ob.name.startswith('INT_'): ob.name='INT_'+ob.name
    # The authored planar caps are n-gons in Blender. Evaluate eligible caps
    # with Blender's own tessellator before baking MikkTSpace tangents.
    for ob in bpy.context.scene.objects:
        if ob.type=='MESH' and any(len(face.vertices)>4 for face in ob.data.polygons):
            tr=ob.modifiers.new('GLB planar cap triangulation','TRIANGULATE')
            tr.min_vertices=5
            tr.ngon_method='BEAUTY'
            if hasattr(tr,'keep_custom_normals'): tr.keep_custom_normals=True
    bpy.context.view_layer.update()
reset(); setrender()
if MODE=='test-stage':
    # Temporary bounding geometry to check camera/render only. Never export.
    mat=principled('Test bounding shell',(.47,.38,.25))
    cube('DUMMY', (0,0,1.64),(16,9.4,3.30),mat)
elif MODE=='shell-exterior':
    import exterior
    exterior.build()
    export_glb('hospital-shell.glb')
    MODE='exterior'
elif MODE=='far':
    raise SystemExit('Run system python mobile.py out/hospital-near.glb out/hospital-far.glb instead.')
elif MODE.startswith('import-'):
    src=O/'hospital-near.glb'
    bpy.ops.import_scene.gltf(filepath=str(src))
    MODE=MODE.removeprefix('import-')
else:
    build()
if MODE in ['export','all']:
    sys.path.insert(0,str(ROOT.parent/'src'))
    import bake
    bake.bake(ROOT.name=='hospital',O,ROOT.parent)
    r=audit_geometry('near')
    export_glb('hospital-near.glb')
    (O/'near-audit.json').write_text(json.dumps(r,indent=2)+'\n')
    bpy.ops.wm.save_as_mainfile(filepath=str(O/'orom-hospital.blend'),compress=True)
if MODE in ['stage','test-stage','all','exterior']:
    lights(); terrain()
    render('hospital-exterior',(-10.5,-22.6,4.49),(.25,-.87,2.28),35,1440,940)
if MODE=='entry':
    lights(); terrain()
    render('hospital-entry',(-3.10,-13.4,2.06),(.1,-4.39,2.12),37,1200,860)
if MODE in ['interior','all']:
    # Reset if an exterior render added terrain, multiple lights, and cameras.
    if MODE=='all': reset(); build()
    lights(False); terrain()
    render('hospital-reception',(-1.86,-4.30,1.80),(2.75,-.76,1.22),22,1220,870)
if MODE=='ward':
    lights(False); terrain()
    render('hospital-ward',(2.88,.39,1.85),(5.50,3.14,1.15),22,1220,870)
if MODE=='exam':
    lights(False); terrain()
    render('hospital-exam',(-2.8,.40,1.80),(-5.6,3.2,1.18),22,1220,870)
if MODE=='neutral':
    lights(False)
    render('hospital-neutral',(-12.0,-22.0,4.1),(0,-.6,2.15),36,1380,910)
