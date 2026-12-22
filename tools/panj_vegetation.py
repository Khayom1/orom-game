"""Original Panj verge vegetation add-on. No aerial-photo copy or surveyed plant claims.

Run against a saved integrated independent Blender world:
blender -b /path/Panj-Independent.blend --python-exit-code 3 --python panj_vegetation.py -- STAGE.json OUT
"""
import argparse, collections, hashlib, json, math, random, struct, sys
from pathlib import Path
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ap=argparse.ArgumentParser(description=__doc__)
ap.add_argument("stage",type=Path);ap.add_argument("out",type=Path)
ap.add_argument("--view",type=Path,help="Optional previous inspection JSON; take exactly same street camera")
ap.add_argument("--wind-mask",action="store_true",help="Bake portable TEXCOORD_1.x weight, no Blender animation or geometry change")
ap.add_argument("--foreground-patches",action="store_true",help="Place two bounded low, irregular scrub pockets beside Rudaki only")
ap.add_argument("--protect-collection",action="append",default=[],help="Optional existing forecourt/driveway Blender collection, exact name; keeps all circles projected clear")
a=ap.parse_args(sys.argv[sys.argv.index('--')+1:]);a.out.mkdir(exist_ok=True,parents=True)
data=json.loads(a.stage.read_text());sc=bpy.context.scene
pre_render=(sc.render.resolution_x,sc.render.resolution_y,sc.render.resolution_percentage,sc.render.engine)
COLLECTION='Panj_Vegetation_Design'
if bpy.data.collections.get(COLLECTION) is not None:
    raise ValueError('Input already contains this generated vegetation: use the pre-vegetation composed base')
col=bpy.data.collections.new(COLLECTION);sc.collection.children.link(col)
rng=random.Random(7840263)
dist=math.dist
def seglen(p,q):return math.hypot(p[0]-q[0],p[1]-q[1])
def projection(p,a,b):
    x,y=p;dx,dy=b[0]-a[0],b[1]-a[1]; l2=dx*dx+dy*dy
    t=min(1,max(0,((x-a[0])*dx+(y-a[1])*dy)/l2)) if l2 else 0.
    return a[0]+dx*t,a[1]+dy*t
def toseg(p,a,b):return dist(p,projection(p,a,b))
def world(p,q,s,h):
    L=seglen(p,q);u=(q[0]-p[0])/L;v=(q[1]-p[1])/L
    return p[0]+s*u-h*v,p[1]+s*v+h*u
def bounds(points):
    xs,ys=zip(*(p[:2] for p in points)); return min(xs),min(ys),max(xs),max(ys)
def box_dist(p,b):
    x,y=p;l,d,r,t=b
    return math.hypot(max(l-x,x-r,0.),max(d-y,y-t,0.))
def index(rows,margin,boxf):
    bins=collections.defaultdict(list); cell=30.
    for row in rows:
        l,d,r,t=boxf(row)
        for i in range(math.floor((l-margin)/cell),math.floor((r+margin)/cell)+1):
            for j in range(math.floor((d-margin)/cell),math.floor((t+margin)/cell)+1):bins[i,j].append(row)
    return lambda p:bins[math.floor(p[0]/cell),math.floor(p[1]/cell)]
roads=[]
for r in data['roads']:
    for j,(p,q) in enumerate(zip(r['points'],r['points'][1:])):
        if seglen(p,q)>.2:roads.append((int(r['id']),j,tuple(p[:2]),tuple(q[:2]),r['design_width_m']/2,r['osm_tags'].get('highway','')))
byroads=index(roads,22.,lambda r:bounds(r[2:4]))
boxes=[bounds(b['ring']) for b in data['buildings']];byhouses=index(boxes,25.,lambda b:b)
def circle_polygon_distance(p,shape):
    if len(shape)<2:return math.inf
    closed=zip(shape,(*shape[1:],shape[0]))
    nearest=math.inf
    inside=False
    x,y=p
    for a,b in closed:
        nearest=min(nearest,toseg(p,a,b))
        if (a[1]>y)!=(b[1]>y) and x<(b[0]-a[0])*(y-a[1])/(b[1]-a[1])+a[0]:inside=not inside
    return 0.0 if inside else nearest
def protected_faces(names):
    faced=[]
    for name in names:
        group=bpy.data.collections.get(name)
        if group is None:raise ValueError(f'Missing named protective collection: {name}')
        for o in group.all_objects:
            if o.type!='MESH':continue
            xy=[tuple((o.matrix_world@v.co)[:2]) for v in o.data.vertices]
            for f in o.data.polygons:
                poly=tuple(xy[i] for i in f.vertices)
                faced.append((bounds(poly),poly))
    if names and not faced:raise ValueError('Protection requested but output guard has no mesh faces')
    return faced
byforecourt=index(protected_faces(a.protect_collection),6.,lambda f:f[0])
def mesh_bvh(prefix):
    v=[];f=[]
    for o in sc.objects:
        if o.type!='MESH' or not o.name.startswith(prefix):continue
        n=len(v);v.extend(o.matrix_world@x.co for x in o.data.vertices)
        f.extend(tuple(n+j for j in p.vertices) for p in o.data.polygons)
    return BVHTree.FromPolygons(v,f,all_triangles=False) if f else None
terrain=mesh_bvh('Terrain_'); fullroad=mesh_bvh(('Roads_','Curbs_')); public=mesh_bvh(('PublicRealm_','Civic_'))
if terrain is None or fullroad is None:raise ValueError('Missing original world layers')
def hit(tree,p):
    return tree.ray_cast((p[0],p[1],600),(0,0,-1),1200)[0] if tree else None
def z(p):
    n=hit(terrain,p)
    if n is None:raise ValueError('Vegetation off terrain grid')
    return n.z
def access_arms():
    out=[]
    for b in boxes:
        l,d,r,t=b;c=((l+r)/2,(d+t)/2)
        nearby=sorted((toseg(c,p,q),p,q,w) for _,_,p,q,w,h in byroads(c) if h not in {'service','path','track'})
        if not nearby or nearby[0][0]>33.:continue
        _,p,q,_=nearby[0]; road=projection(c,p,q)
        # From mapped building center to nearest modeled traversable road.
        # Envelope protects the likely direct access instead of declaring a door survey.
        out.append((c,road))
    return out
byaccess=index(access_arms(),7.,bounds)
class Mesh:
    def __init__(self,name):
        self.name=name; self.v=[]; self.f=[]; self.m=[]; self.s=[];self.wind=[]
    def add(self,v,f,m,smooth=False,weights=None):
        off=len(self.v);self.v.extend(v); self.f.extend(tuple(off+j for j in row) for row in f)
        self.m.extend([m]*len(f));self.s.extend([smooth]*len(f))
        self.wind.extend([0.]*len(v) if weights is None else weights)
    def ob(self,tile):
        if not self.f:return None
        mesh=bpy.data.meshes.new(self.name);mesh.from_pydata(self.v,[],self.f);mesh.update()
        if a.wind_mask:
            base=mesh.uv_layers.new(name='PanjBaseUV')
            weights=mesh.uv_layers.new(name='PanjWindWeight')
            base.active_render=True;mesh.uv_layers.active_index=0
            px,py=self.v[0][:2]  # stable local anchor; original materials are untextured
            assert len(self.v)==len(self.wind)
            for loop in mesh.loops:
                vi=loop.vertex_index; pt=self.v[vi]
                base.data[loop.index].uv=((pt[0]-px)*.5,(pt[1]-py)*.5)
                weights.data[loop.index].uv=(self.wind[vi],1.) # glTF V inversion; U unaffected
        keys=sorted(set(self.m));slots={k:i for i,k in enumerate(keys)}
        for k in keys:mesh.materials.append(materials[k])
        for p,k,s in zip(mesh.polygons,self.m,self.s):p.material_index=slots[k];p.use_smooth=s
        ob=bpy.data.objects.new(self.name,mesh);col.objects.link(ob)
        ob['source_class']='Vegetation';ob['design_only']=True;ob['local_tile']=tile
        mesh.calc_loop_triangles();return ob
    def rod(self,p,q,r,s,m,n=6,wind=(0.,0.)):
        p,q=Vector(p),Vector(q);axis=(q-p).normalized()
        u=axis.cross(Vector((1,0,0)))
        if u.length<.01:u=axis.cross(Vector((0,1,0)))
        u.normalize(); v=axis.cross(u)
        ring=[tuple(a+b*(u*math.cos(i*math.tau/n)+v*math.sin(i*math.tau/n))) for a,b in ((p,r),(q,s)) for i in range(n)]
        self.add(ring,[(j,(j+1)%n,(j+1)%n+n,j+n) for j in range(n)],m,n>5,[wind[0]]*n+[wind[1]]*n)
    def lobes(self,c,ax,ay,az,m,n=9,rings=6,wind=0.):
        x,y,h=c;v=[(x,y,h-az)]
        for i in range(1,rings):
            el=-math.pi/2+math.pi*i/rings
            for j in range(n):
                u=j*math.tau/n;w=rng.uniform(.83,1.15)
                v.append((x+ax*math.cos(el)*math.cos(u)*w,y+ay*math.cos(el)*math.sin(u)*w,h+az*math.sin(el)))
        v.append((x,y,h+az));f=[]
        for j in range(n):
            r=(j+1)%n;f.append((0,1+r,1+j))
            for i in range(rings-2):
                k=1+i*n;f.append((k+j,k+r,k+n+r,k+n+j))
            k=len(v)-1-n;f.append((k+j,k+r,len(v)-1))
        self.add(v,f,m,True,[wind]*len(v))
palette=[
('Dry khaki grass',(.211,.193,.075),.91),('Old wheat stalks',(.28,.219,.092),.88),
('Deep roadside blue-green',(.066,.099,.033),.88),('Fresh olive grass',(.126,.166,.047),.82),
('Young leaves',(.184,.217,.066),.85),('Bronze ground herb',(.129,.117,.033),.91),
('Clay-red gravel',(.151,.112,.078),.89),('Dust-gray gravel',(.21,.198,.152),.88),
('Dried litter',(.136,.09,.052),.92),('Tree bark charcoal umber',(.105,.076,.040),.92),
('Deep foliage',(.071,.108,.038),.81),('Cool foliage',(.083,.132,.063),.83),
('Soft side foliage',(.113,.163,.064),.79),('New foliage',(.154,.197,.077),.82)]
materials=[]
for name,rgb,rough in palette:
    m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*rgb,1);m.use_backface_culling=False
    bsdf=m.node_tree.nodes['Principled BSDF'];bsdf.inputs['Base Color'].default_value=(*rgb,1);bsdf.inputs['Roughness'].default_value=rough
    materials.append(m)
batches={};counts=collections.Counter();tested=[];centers=[];forecourt_rejected=0
def batch(p,kind):
    t=(math.floor(p[0]/112.),math.floor(p[1]/112.));k=(*t,kind)
    return batches.setdefault(k,Mesh(f'PanjVeg_{kind}_{t[0]}_{t[1]}'))
def site(p,r,kind):
    global forecourt_rejected
    if any(box_dist(p,bb)<r+.12 and circle_polygon_distance(p,f)<r+.12 for bb,f in byforecourt(p)):
        forecourt_rejected+=1
        return False
    road_clear=min((toseg(p,u,v)-w-r for _,_,u,v,w,_ in byroads(p)),default=30.)
    house_clear=min((box_dist(p,b)-r for b in byhouses(p)),default=30.)
    path_clear=min((toseg(p,*access)-r for access in byaccess(p)),default=30.)
    if road_clear<2.03 or house_clear<(2.4 if kind=='tree' else .82) or path_clear<1.15:return False
    # Geometry check for each envelope, including existing sidewalk not in OSM.
    if any(hit(fullroad,q) is not None or hit(public,q) is not None for q in (
       p,(p[0]+r,p[1]),(p[0]-r,p[1]),(p[0],p[1]+r),(p[0],p[1]-r),
       (p[0]+r*.707,p[1]+r*.707),(p[0]+r*.707,p[1]-r*.707),
       (p[0]-r*.707,p[1]+r*.707),(p[0]-r*.707,p[1]-r*.707))):return False
    tested.append((kind,road_clear,house_clear,path_clear)); centers.append({'kind':kind,'xy_m':list(p),'envelope_radius_m':r})
    return True
def blade(mesh,p,h,tilt,direction,width,material):
    theta=direction; tangent=(math.cos(theta),math.sin(theta));across=(-tangent[1],tangent[0]);base=z(p)-.026
    v=[]
    for e,sw in ((0.,1.),(.40,.76),(.75,.38),(1.,0.)):
        x=p[0]+tangent[0]*tilt*e*e;y=p[1]+tangent[1]*tilt*e*e
        v.extend([(x+sign*width*sw*across[0],y+sign*width*sw*across[1],base+h*e) for sign in (-1,1)] if sw else [(x,y,base+h)])
    mesh.add(v,[(0,1,3,2),(2,3,5,4),(4,5,6)],material,weights=[0.,0.,.40,.40,.75,.75,1.])
def grass(p,tall):
    r=.48 if tall else .33; k='tall' if tall else 'short'
    if not site(p,r,k):return
    mesh=batch(p,'Grass')
    n=rng.randrange(12,20) if tall else rng.randrange(9,15)
    for i in range(n):
        th=rng.uniform(0,math.tau);sp=rng.uniform(0,.18 if tall else .13)
        q=p[0]+math.cos(th)*sp,p[1]+math.sin(th)*sp
        hh=rng.uniform(.26,.67) if tall else rng.uniform(.07,.26)
        tilt=rng.uniform(.06,.23) if tall else rng.uniform(.034,.16)
        blade(mesh,q,hh,tilt,th+rng.uniform(-.55,.55),rng.uniform(.012,.027 if tall else .021),rng.randrange(0,6))
        if tall and i%6==0:
            u=(q[0]+math.cos(th)*tilt*.52,q[1]+math.sin(th)*tilt*.52,z(q)+hh*.57)
            tip=(u[0]+math.cos(th)*.075,u[1]+math.sin(th)*.075,u[2]+.124)
            mesh.rod(u,tip,.004,.002,1,4,wind=(.51,.88))
            mesh.lobes(tip,.014,.014,.037,1,4,3,wind=.88)
    counts[k]+=1;counts['blades']+=n
def litter(p):
    if not site(p,.23,'stones_and_litter'):return
    b=batch(p,'VergeGravel')
    ang=rng.uniform(0,math.tau);g=z(p)
    b.lobes((*p,g-.014),rng.uniform(.060,.16),rng.uniform(.043,.095),rng.uniform(.032,.072),rng.choice([6,7]),6,4)
    q=(p[0]+.13*math.cos(ang),p[1]+.13*math.sin(ang)); t=rng.uniform(.045,.086)
    shape=[(q[0]+math.cos(ang+i*math.tau/5)*t,q[1]+math.sin(ang+i*math.tau/5)*t*.50,z(q)+.027+(i%2)*.011) for i in range(5)]
    b.add(shape,[(0,1,2),(0,2,3),(0,3,4)],8)
    counts['stones_and_litter']+=1
foreground_patches=[]
def low_scrub(p):
    if not site(p,.34,'low_scrub'):return
    mesh=batch(p,'LowScrub')
    for k in range(rng.randrange(7,13)):
        ph=rng.uniform(0.,math.tau)
        rad=rng.uniform(.025,.20)
        q=(p[0]+math.cos(ph)*rad,p[1]+math.sin(ph)*rad);g=z(q)
        lift=rng.uniform(.063,.206)
        base=Vector((*q,g-.016));head=Vector((q[0]+math.cos(ph)*.045,q[1]+math.sin(ph)*.045,g+lift))
        mesh.rod(base,head,.005,.0025,5,4,wind=(0.,.68))
        for i in range(2,5):
            d=ph+i*math.tau/3.;axis=Vector((math.cos(d),math.sin(d),.11))*rng.uniform(.036,.063)
            leaf=base+(head-base)*(i/4.)
            side=Vector((-math.sin(d),math.cos(d),.13))*.021
            mesh.add((leaf,leaf+axis*.53+side,leaf+axis,leaf+axis*.55-side,leaf+axis*.51+Vector((0,0,.012))),
                     [(0,1,4),(1,2,4),(2,3,4),(3,0,4)],rng.choice((2,3,4,5)),weights=[i*.17,i*.17+.11,i*.17+.20,i*.17+.12,i*.17+.12])
    counts['low_scrub']+=1
def add_foreground(p,q):
    # Same two small, intentionally unequal dry-lawn pockets each run, not ribbons.
    for n,(s0,d0,spread,depth) in enumerate(((32.4,6.92,3.1,.86),(54.6,-7.58,3.9,.76))):
        before=counts.copy()
        for i in range(36):
            ang=rng.uniform(0,math.tau);r=rng.random()**.5;along=math.cos(ang)*spread*r
            outward=math.sin(ang)*depth*r+.091*along*math.sin(.9*along)
            low_scrub(world(p,q,s0+along,d0+outward))
            if i%3==0:grass(world(p,q,s0+along*.88,d0+outward*1.07),i in (6,15,27))
        foreground_patches.append({'index':n,'station_center_m':s0,'offset_center_m':d0,'length_cap_m':2*spread,
                                   'species_note':'mixed original stylized low verge herb forms, not a botanical survey',
                                   'pieces':dict(counts-before)})
newtrees=[]
def tree(p):
    r=2.65
    if any(dist(p,q)<17 for q in newtrees) or not site(p,r,'tree'):return
    newtrees.append(p);g=z(p);tr=batch(p,'Bark');fol=batch(p,'Crowns')
    h=rng.uniform(4.35,5.52);p1=(p[0]+.26,p[1]-.16,g+h*.38)
    tr.rod((*p,g-.07),p1,.19,.11,9,9)
    for i in range(7):
        ang=i*math.tau/7+rng.uniform(-.29,.29);reach=rng.uniform(.73,1.18)
        q=(p[0]+math.cos(ang)*reach,p[1]+math.sin(ang)*reach,g+h*rng.uniform(.65,.91))
        tr.rod(p1,q,.068,.022,9,7)
        fol.lobes(q,.69,.64,.55,10+i%4,wind=.18)
        for j in range(3):
            th=ang+j*math.tau/3;r1=rng.uniform(.22,.47)
            e=(q[0]+math.cos(th)*r1,q[1]+math.sin(th)*r1,q[2]+rng.uniform(-.16,.43))
            tr.rod(q,e,.022,.006,9,5)
            fol.lobes(e,.46,.43,.32,10+(i+j)%4,8,5,wind=.25)
            for n in range(6):
                ph=n*math.tau/6+rng.uniform(-.22,.22);ext=rng.uniform(.29,.49)
                u=Vector((e[0]+math.cos(ph)*ext,e[1]+math.sin(ph)*ext,e[2]+rng.uniform(-.20,.21)))
                along=Vector((math.cos(ph),math.sin(ph),rng.uniform(-.4,.4)))*rng.uniform(.10,.20)
                across=Vector((-math.sin(ph),math.cos(ph),.24))*.068
                fol.add((u-along,u+across,u+along,u-across,u+Vector((0,0,.018))),[(0,1,4),(1,2,4),(2,3,4),(3,0,4)],10+(i+n)%4,weights=[.25,.33,.38,.33,.31])
    fol.lobes((p[0],p[1],g+h*.86),.68,.63,.59,11,wind=.22)
    counts['trees']+=1
rudaki=next(r for r in roads if r[:2]==(398042157,2))
def score(r):
    i,j,p,q,w,t=r;mid=world(p,q,seglen(p,q)*.5,0.)
    return sum(box_dist(mid,b)<34. for b in byhouses(mid))
options=[r for r in roads if r[0]!=rudaki[0] and r[-1] in ('tertiary','primary') and 42<seglen(*r[2:4])<170 and score(r)>=2]
options.sort(key=lambda r:(-score(r), math.hypot(*world(r[2],r[3],12,0)),r[0],r[1]))
chosen=[rudaki]
for r in options:
    if r[0] not in {u[0] for u in chosen}:chosen.append(r)
    if len(chosen)>=6:break
reports=[]
for road in chosen:
    i,j,p,q,w,t=road;L=seglen(p,q);lo,hi=(21.,132.) if road is rudaki else (11.,L-10.)
    before=counts.copy()
    for sign in (-1,1):
        # Broad low shoulder patches, not evenly spaced stripes. Joins preserve the open curb.
        n=int((hi-lo)/(2.3 if road is rudaki else 4.9))
        for _ in range(n):
            s=rng.uniform(lo,hi);d=sign*rng.uniform(w+2.65,w+(10.5 if road is rudaki else 6.1))
            for k in range(rng.randrange(3,10) if road is rudaki else rng.randrange(2,6)):
                sp=min(hi,max(lo,s+rng.gauss(0,.96)))
                dp=d+sign*rng.gauss(0,.53)
                if abs(dp)>w+2.42:grass(world(p,q,sp,dp),k%5==0 and abs(dp)>w+3.25)
        for _ in range(n*2):
            s=rng.uniform(lo,hi);d=sign*rng.uniform(w+2.46,w+8.7)
            litter(world(p,q,s,d))
        for s in (lo+(hi-lo)*.43,lo+(hi-lo)*.81):
            if rng.random()<.18 and road is not rudaki:continue
            for _ in range(5):
                count=counts['trees'];d=sign*rng.uniform(w+6.25,w+11.9)
                tree(world(p,q,s+rng.uniform(-3,3),d))
                if counts['trees']>count:break
    if road is rudaki and a.foreground_patches:add_foreground(p,q)
    reports.append({'osm_way':i,'part_index':j,'authored_span_m':round(hi-lo,2),'pieces':dict(counts-before)})
objects=[ob for (x,y,k),m in sorted(batches.items()) if (ob:=m.ob(str((x,y))))]
if counts['short']<55 or counts['tall']<16 or counts['trees']<3:raise ValueError('Failure to create varied verified coverage')
assert pre_render==(sc.render.resolution_x,sc.render.resolution_y,sc.render.resolution_percentage,sc.render.engine)
# Main output never alters the rendering configuration or deletes a base object.
blend=a.out/'Panj-Vegetation-Integrated.blend'
bpy.ops.wm.save_as_mainfile(filepath=str(blend.resolve()),compress=True)
bpy.ops.object.select_all(action='DESELECT')
for o in objects:o.select_set(True)
glb=a.out/'Panj_Vegetation.glb'
bpy.ops.export_scene.gltf(filepath=str(glb.resolve()),export_format='GLB',use_selection=True,export_lights=False,export_cameras=False,export_animations=False)
qa={'original_asset':'Original modeled variation; no surveyed plan or plant species claim',
    'source_sha256':hashlib.sha256(a.stage.read_bytes()).hexdigest(),
    'counts':dict(counts),'mapped_road_reports':reports,'foreground_patches':foreground_patches,'base_render_configuration_unchanged':True,
    'accepted_clearance_envelopes':len(tested),'min_envelope_gap_from_design_road_m':min(r[1] for r in tested),
    'min_envelope_gap_from_mapped_buildings_m':min(r[2] for r in tested),
    'min_envelope_gap_from_estimated_facade_access_m':min(r[3] for r in tested),
    'actual_road_curb_and_civic_rays_per_accepted_envelope':9,'protected_collections':a.protect_collection,'forecourt_rejections':forecourt_rejected,
    'mesh_batches':len(objects),'triangles':sum(len(o.data.loop_triangles) for o in objects),
    'wind_mask_attribute':'TEXCOORD_1.x' if a.wind_mask else None,'overlay_sha256':hashlib.sha256(glb.read_bytes()).hexdigest(),'glb_bytes':glb.stat().st_size}
(a.out/'panj_vegetation_envelopes.json').write_text(json.dumps(centers,separators=(',',':'))+'\n')
(a.out/'panj_vegetation_QA.json').write_text(json.dumps(qa,indent=2)+'\n')
print('PANJ_VEGETATION',json.dumps(qa),flush=True)
if a.view:
    v=json.loads(a.view.read_text())['views'][0]
    c=bpy.data.cameras.new('Vegetation review camera');c.lens=v['lens_mm'];c.clip_end=6000.
    co=bpy.data.objects.new(c.name,c);sc.collection.objects.link(co)
    co.location=Vector(v['camera_m']);co.rotation_euler=(Vector(v['target_m'])-co.location).to_track_quat('-Z','Y').to_euler();sc.camera=co
    sc.render.engine='CYCLES';sc.cycles.samples=16;sc.cycles.use_denoising=False
    sc.render.resolution_x=960;sc.render.resolution_y=540;sc.render.resolution_percentage=100
    sc.render.image_settings.file_format='PNG';sc.render.filepath=str((a.out/'Rudaki-Vegetation-Blender.png').resolve())
    bpy.ops.render.render(write_still=True)
