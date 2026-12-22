"""Add bounded authored Rudaki public realm to the committed independent scene.
blender -b geo/Panj-Independent.blend --python-exit-code 3 --python blender_publicrealm.py -- OUT [--render]
"""
import argparse, hashlib, json, math, random, sys
from pathlib import Path
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from street_plan import *
ap=argparse.ArgumentParser(description=__doc__)
ap.add_argument('out',type=Path)
ap.add_argument('--render',action='store_true')
ap.add_argument('--integrate',action='store_true',help='Save canonical scene and update the staged GLB manifest')
ap.add_argument('--stage',type=Path,help='Optional recovered original panj-stage.json; checks alignment against modeled map data')
args=ap.parse_args(sys.argv[sys.argv.index('--')+1:])
out=args.out; out.mkdir(parents=True,exist_ok=True)
if args.stage:
    staged=json.loads(args.stage.read_text())
    road=next(r for r in staged['roads'] if str(r['id'])=='398042157')
    if abs(road['design_width_m']-2*ROAD_HALF)>.02:
        raise ValueError('Original stage width differs from placement design')
    x,y=road['points'][2:4]
    if min(math.dist(A,x[:2])+math.dist(B,y[:2]),math.dist(A,y[:2])+math.dist(B,x[:2]))>.04:
        raise ValueError('Original stage geographic basis differs from placement design')
scene=bpy.context.scene
if bpy.data.collections.get('Rudaki_R111_DESIGN'):
    raise RuntimeError('Public realm already present: open the source without that collection')
collection=bpy.data.collections.new('Rudaki_R111_DESIGN'); scene.collection.children.link(collection)
materials={}
def material(name,rgb,rough,metal=0):
    m=bpy.data.materials.new(name);m.diffuse_color=(*rgb,1);m.use_nodes=True
    p=m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value=(*rgb,1);p.inputs['Roughness'].default_value=rough
    p.inputs['Metallic'].default_value=metal;materials[name]=m
    return m
stone=material('Utility original precast concrete',(.31,.30,.262),.83)
zinc=material('Treated galvanized utility iron',(.21,.224,.219),.48,.60)
ceramic=material('Dark ceramic insulators',(.075,.039,.022),.28)
cable=material('Wire dark oxidized metal',(.042,.036,.032),.67,.50)
invert=material('Drain channel weathered dark gray',(.11,.106,.096),.86)
edge=material('Drain rim cast concrete',(.27,.261,.221),.84)
trunk=material('Pruned shade tree bark',(.105,.073,.043),.91)
foliage=[material('Shade leaf canopy '+str(i),v,.82) for i,v in enumerate(((.105,.145,.047),(.08,.134,.041),(.134,.162,.067),(.076,.108,.038)))]
def batch_bvh(prefix):
    vertices=[]; polygons=[]
    for obj in list(scene.objects):
        if obj.type!='MESH' or not obj.name.startswith(prefix):continue
        starts=len(vertices);vertices.extend(obj.matrix_world@v.co for v in obj.data.vertices)
        polygons += [tuple(starts+idx for idx in f.vertices) for f in obj.data.polygons]
    if not polygons:raise RuntimeError('Required scene mesh missing: '+prefix)
    return BVHTree.FromPolygons(vertices,polygons,all_triangles=False)
terrain=batch_bvh('Terrain_'); curbs=batch_bvh('Curbs_'); buildings=batch_bvh('Buildings_'); roads=batch_bvh('Roads_')
def cast(tree,x,y):
    hit=tree.ray_cast((x,y,600),(0,0,-1),1200)[0]
    return None if hit is None else hit.z
def z(s,d):
    p=position(s,d);g=cast(terrain,*p)
    if g is None:raise RuntimeError('Terrain footprint not found')
    return g
rng=random.Random(4192026)
added=[]; checked=[]
class Mesh:
    def __init__(self,name):
        self.name=name;self.v=[];self.f=[];self.slots=[];self.face_slots=[];self.smooth=[]
    def part(self,verts,faces,m,smooth=False):
        n=len(self.v);self.v.extend(verts);self.f.extend(tuple(n+i for i in f) for f in faces)
        if m not in self.slots:self.slots.append(m)
        self.face_slots.extend([self.slots.index(m)]*len(faces));self.smooth.extend([smooth]*len(faces))
    def tube(self,a,b,r0,r1,m,sides=8):
        a,b=Vector(a),Vector(b)
        axis=(b-a).normalized();normal=axis.cross(Vector((1,0,0)))
        if normal.length<.001:normal=axis.cross(Vector((0,1,0)))
        normal.normalize();bit=axis.cross(normal)
        v=[tuple(p+(math.cos(i*math.tau/sides)*normal+math.sin(i*math.tau/sides)*bit)*r)
           for p,r in ((a,r0),(b,r1)) for i in range(sides)]
        f=[(i,(i+1)%sides,(i+1)%sides+sides,i+sides) for i in range(sides)]
        f.extend((tuple(reversed(range(sides))),tuple(range(sides,sides*2))))
        self.part(v,f,m,sides>5)
    def cloud(self,c,r,m,steps=12,rings=7):
        x,y,h=c;v=[(x,y,h-r[2])];f=[]
        for k in range(1,rings):
            el=-math.pi/2+math.pi*k/rings
            for j in range(steps):
                a=j*math.tau/steps; wobble=rng.uniform(.87,1.13)
                v.append((x+r[0]*math.cos(el)*math.cos(a)*wobble,y+r[1]*math.cos(el)*math.sin(a)*wobble,h+r[2]*math.sin(el)))
        v.append((x,y,h+r[2]))
        for j in range(steps):
            jj=(j+1)%steps; f.append((0,1+jj,1+j))
            for k in range(rings-2):
                a=1+k*steps; f.append((a+j,a+jj,a+steps+jj,a+steps+j))
            a=1+(rings-2)*steps; f.append((a+j,a+jj,len(v)-1))
        self.part(v,f,m,True)
    def finish(self,kind):
        mesh=bpy.data.meshes.new(self.name);mesh.from_pydata(self.v,[],self.f);mesh.update()
        for m in self.slots:mesh.materials.append(m)
        for f,k,s in zip(mesh.polygons,self.face_slots,self.smooth):f.material_index=k;f.use_smooth=s
        ob=bpy.data.objects.new(self.name,mesh);collection.objects.link(ob)
        ob['attribution']='Rudaki OSM way 398042157 © OpenStreetMap contributors; design geometry only'
        ob['source_class']='PublicRealm';ob['design_component']=kind
        mesh.calc_loop_triangles();added.append(ob)
        return ob
def verify_footprint(component,s,d,r):
    for ds in (-r,0.,r):
        for dd in (-r,0.,r):
            x,y=position(s+ds,d+dd)
            if abs(d+dd)<=WALK_OUTER+.03 or cast(buildings,x,y) is not None or cast(roads,x,y) is not None:
                raise RuntimeError(f'{component}: authored footprint overlaps reserved walk, road or building at station {s}')
    checked.append({'component':component,'station_m':s,'center_offset_m':d,'tested_radius_m':r})
def local(s,d,h):
    return (*position(s,d),h)
poles=Mesh('PublicRealm_Rudaki_poles')
attachments=Mesh('PublicRealm_Rudaki_hardware')
tops=[]
for s in POLES:
    d=POLE_OFFSET; g=z(s,d); verify_footprint('pole',s,d,.28)
    poles.tube(local(s,d,g-.14),local(s,d,g+.19),.27,.23,edge,8)
    poles.tube(local(s,d,g+.13),local(s,d,g+8.25),.143,.088,stone,10)
    attachments.tube(local(s,d-.74,g+7.94),local(s,d+.74,g+7.94),.045,.045,zinc,4)
    tops.append((s,g+8.15))
    for e in (-.62,0,.62):
        attachments.tube(local(s,d+e,g+7.95),local(s,d+e,g+8.15),.050,.043,ceramic)
        attachments.tube(local(s,d+e,g+8.02),local(s,d+e,g+8.095),.073,.061,ceramic)
poles.finish('poles');attachments.finish('hardware')
wires=Mesh('PublicRealm_Rudaki_cables')
clear=float('inf')
for (sa,za),(sb,zb) in zip(tops,tops[1:]):
    for e in (-.62,0,.62):
        d=POLE_OFFSET+e
        rail=[(sa+(sb-sa)*u/14,za+(zb-za)*u/14-1.03*4*u/14*(1-u/14)) for u in range(15)]
        for (s0,z0),(s1,z1) in zip(rail,rail[1:]):
            wires.tube(local(s0,d,z0),local(s1,d,z1),.016,.016,cable,5)
            clear=min(clear,z0-z(s0,d),z1-z(s1,d))
if clear<6.5:raise RuntimeError('Wire clearance failed in design')
wires.finish('wires')
wood=Mesh('PublicRealm_Rudaki_tree_bark'); leaves=Mesh('PublicRealm_Rudaki_tree_crowns')
# A visual canopy needs irregular thin branches, dappled edges and asymmetric tiers.
# Leaf cards are individual folded silhouettes with no alpha-test or extra texture.
def leafcard(center,direction,length,width,i):
    c=Vector(center);axis=Vector(direction).normalized()
    side=axis.cross(Vector((0,0,1)))
    if side.length<.02:side=axis.cross(Vector((1,0,0)))
    side.normalize(); up=side.cross(axis)
    side=(side+up*rng.uniform(-.9,.9)).normalized()
    v=[c-axis*length*.50,c-axis*length*.10+side*width*.50,
       c+axis*length*.33+side*width*.26,c+axis*length*.50,
       c+axis*length*.29-side*width*.28,c-axis*length*.11-side*width*.50,c+up*width*.14]
    leaves.part(v,[(i,(i+1)%6,6) for i in range(6)],foliage[i%4])
for s in TREES:
    d=TREE_OFFSET;g=z(s,d);verify_footprint('tree trunk',s,d,.36)
    wood.tube(local(s,d,g-.1),local(s+.16,d+.05,g+2.74),.20,.102,trunk,10)
    for i in range(8):
        angle=i*math.tau/8+rng.uniform(-.19,.19)
        ext=rng.uniform(.73,1.37)
        a=s+ext*math.cos(angle); b=d+ext*math.sin(angle);H=g+rng.uniform(3.30,4.58)
        wood.tube(local(s+.10,d,g+rng.uniform(1.80,2.42)),local(a,b,H),.067,.019,trunk,8)
        leaves.cloud(local(a,b,H-.04),(.58,.54,.52),foliage[i%4],10,6)
        for j in range(4):
            th=angle+j*math.tau/4+rng.uniform(-.27,.27)
            dr=rng.uniform(.31,.56)
            aa=a+dr*math.cos(th);bb=b+dr*math.sin(th); hh=H+rng.uniform(-.26,.41)
            wood.tube(local(a,b,H-.23),local(aa,bb,hh),.026,.008,trunk,5)
            leaves.cloud(local(aa,bb,hh+.10),(rng.uniform(.33,.54),rng.uniform(.33,.52),rng.uniform(.27,.44)),foliage[(i+j)%4],9,5)
            for n in range(8):
                ph=n*math.tau/8+rng.uniform(-.34,.34); radius=rng.uniform(.25,.52)
                leafcard(local(aa+radius*math.cos(ph),bb+radius*math.sin(ph),hh+rng.uniform(-.22,.35)),
                         (math.cos(ph+.3),math.sin(ph+.3),rng.uniform(-.57,.57)),rng.uniform(.19,.31),rng.uniform(.073,.15),i+j+n)
    leaves.cloud(local(s+.2,d+.03,g+4.47),(.9,.85,.86),foliage[1],11,6)
wood.finish('tree trunks');leaves.finish('tree crowns')
drains=Mesh('PublicRealm_Rudaki_dry_drainage')
# Original *shallow*, above-grade precast channels. No alteration to underlying DEM.
for sa,sb in DRAINS:
    d=DRAIN_OFFSET
    for i in range(12):verify_footprint('drain',sa+(sb-sa)*i/11,d,.29)
    for i in range(6):
        a=sa+(sb-sa)*i/6+.014;b=sa+(sb-sa)*(i+1)/6-.014
        profile=((-0.29,.18),(-0.21,.18),(-.138,.034),(.138,.034),(.21,.18),(.29,.18))
        v=[local(s,d+l,z(s,d+l)+h) for s in (a,b) for l,h in profile]
        drains.part(v,[tuple(reversed((k,k+1,k+7,k+6))) for k in range(5)],edge)
        for k in range(1,4):drains.face_slots[len(drains.f)-5+k]=drains.slots.index(invert) if invert in drains.slots else len(drains.slots)
        if invert not in drains.slots:drains.slots.append(invert)
        for sign in (0,5):
            k=sign; low=[local(s,d+profile[k][0],z(s,d+profile[k][0])-.06) for s in (a,b)]
            drains.part((v[k],v[k+6],*low),[(0,1,3,2) if sign==0 else (0,2,3,1)],edge)
drains.finish('dry drainage')
clearances=[]
for ob in added:
    lateral=[abs(station_and_offset(v.co.x,v.co.y)[1]) for v in ob.data.vertices]
    lo=min(lateral);clearances.append((ob.name,lo))
    if lo <= WALK_OUTER:raise RuntimeError(f'Visual mesh enters reserved band: {ob.name} ({lo})')
assert all(cast(roads,*position(s,0.)) is not None for s in range(21,133,4))
def export(path):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in added:ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path.resolve()),export_format='GLB',use_selection=True,export_animations=False,export_cameras=False,export_lights=False)
path=out/('Panj_Rudaki_PublicRealm.glb' if args.integrate else 'Rudaki-PublicRealm-Design.glb');export(path)
def camera(s,d,aim_s,aim_d,label):
    p=position(s,d);base=cast(curbs,*p)
    if base is None:raise RuntimeError('Pedestrian frame is not above an authored sidewalk')
    position0=Vector((*p,base+1.62)); target=Vector(local(aim_s,aim_d,z(aim_s,aim_d)+2.2))
    c=bpy.data.cameras.new(label);c.lens=33;c.clip_end=6000
    ob=bpy.data.objects.new(c.name,c);scene.collection.objects.link(ob);ob.location=position0
    ob.rotation_euler=(target-position0).to_track_quat('-Z','Y').to_euler()
    return ob
cameras=[camera(28.8,4.4,71.,-1.9,'Rudaki_walk_northwest'),camera(123.9,-4.35,79.,2.1,'Rudaki_walk_southeast')]
world=bpy.data.worlds.new('Rudaki design daylight');world.use_nodes=True;scene.world=world
n=world.node_tree.nodes.new('ShaderNodeTexSky');n.sky_type='NISHITA';n.sun_disc=False
n.sun_elevation=math.radians(47.3901);n.sun_rotation=math.radians(33.8998);n.dust_density=.8
bg=world.node_tree.nodes.get('Background');world.node_tree.links.new(n.outputs['Color'],bg.inputs[0]);bg.inputs[1].default_value=.30
sun=bpy.data.lights.new('Panj 14:00 equinox design sun','SUN');sun.energy=2.6;sun.angle=math.radians(.53)
sl=bpy.data.objects.new(sun.name,sun);scene.collection.objects.link(sl)
sl.rotation_euler=Vector((.376,.563,-.736)).to_track_quat('-Z','Y').to_euler()
scene.camera=cameras[0]
scene.render.engine='CYCLES';scene.cycles.samples=12;scene.cycles.max_bounces=3;scene.cycles.use_denoising=False
scene.view_settings.view_transform='AgX'
scene.render.resolution_x=1000;scene.render.resolution_y=625;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='JPEG';scene.render.image_settings.quality=94
blend=out/('Panj-Independent.blend' if args.integrate else 'Rudaki-PublicRealm-Daylight.blend')
bpy.ops.wm.save_as_mainfile(filepath=str(blend.resolve()),compress=True)
summary={'source_osm_way':398042157,'source_osm_way_version':4,'source_osm_segment_nodes':[3807077361,3808787967],
         'source_update_note':'Only map location comes from OSM; authored design, not surveyed furniture or services.',
         'designed_corridor_length_m':DESIGN_STATION[1]-DESIGN_STATION[0],'source_segment_length_m':L,
         'poles':len(POLES),'spans':len(POLES)-1,'trees':len(TREES),'dry_channels':len(DRAINS),
         'road_halfwidth_m':ROAD_HALF,'reserved_walk_outer_from_center_m':WALK_OUTER,
         'min_mesh_gap_from_designed_road_edge_m':min(x[1] for x in clearances)-ROAD_HALF,
         'min_mesh_gap_from_reserved_walk_m':min(x[1] for x in clearances)-WALK_OUTER,
         'approx_centerline_road_raycast_checks':28,'footprint_checks':len(checked),
         'wire_min_modeled_terrain_clearance_m':clear,'scene_meshes':len(added),
         'overlay_triangles':sum(len(ob.data.loop_triangles) for ob in added),
         'overlay_sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
         'camera_height_over_actual_walk_m':1.62,'model_evidence':'Blender only, not Unreal or Android'}
if args.integrate:
    m=out/'panj_scene.json'
    manifest=json.loads(m.read_text(encoding='utf-8'))
    manifest['outputs']=[r for r in manifest['outputs'] if r['file']!=path.name]
    manifest['outputs'].append({'file':path.name,'sha256':summary['overlay_sha256']})
    manifest['rudaki_public_realm']=summary
    m.write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
(out/'rudaki_public_realm_QA.json').write_text(json.dumps(summary,indent=2)+'\n')
print('Rudaki evidence:',json.dumps(summary),flush=True)
if args.render:
    for i,cam in enumerate(cameras):
        scene.camera=cam;scene.render.filepath=str((out/f'Panj-Rudaki-Eyeline-{i+1}.jpg').resolve())
        bpy.ops.render.render(write_still=True)
