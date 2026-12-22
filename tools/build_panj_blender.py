"""Build the independent Panj geography foundation; run in Blender background mode."""
import argparse,json,math,sys,collections,hashlib
from pathlib import Path
import bpy
from mathutils import Vector
from mathutils.geometry import tessellate_polygon
sys.path.insert(0,str(Path(__file__).resolve().parent))
from road_mesh import RoadSpec,build
from terrain_conform import TerrainConform
from fresh_exteriors import describe_scene
from panj_roofs import plan as roof_plan, detail as roof_detail, materials as roof_materials
from panj_road_detail import decorate,sidewalks
from panj_asphalt import apply as asphalt_material
from panj_ground_material import apply as ground_material, METRES_PER_TILE
from panj_facade_material import build_wall_finish
from panj_sidewalk_material import apply as walk_material, add_uv as walk_uv
A=argparse.ArgumentParser(description=__doc__)
A.add_argument('stage',type=Path);A.add_argument('output',type=Path);A.add_argument('--quicklook',action='store_true')
a=A.parse_args(sys.argv[sys.argv.index('--')+1:])
data=json.loads(a.stage.read_text());a.output.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
def mat(name,color,roughness=.87):
    m=bpy.data.materials.new(name);m.use_nodes=True
    m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
    m.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=roughness
    m.diffuse_color=(*color,1);return m
mats=[mat('Dry plain / foundation',(.245,.222,.149)),mat('Asphalt / tagged or gameplay design',(.035,.039,.040)),
      mat('Concrete / tagged',(.17,.18,.18)),mat('Natural surface or unknown minor track',(.215,.178,.119)),
      mat('Estimated clay plaster',(.48,.39,.28)),mat('Estimated zinc-gray roof',(.23,.235,.22)),
      mat('Estimated muted terracotta roof',(.29,.155,.109)),mat('Estimated light plaster',(.63,.57,.45))]
ground_material(mats[0])
asphalt_material(mats[1])
build_wall_finish([(mats[4],(.48,.39,.28)),(mats[7],(.63,.57,.45))])
batches={}
def add(key,v,f,m):
    vertices,faces,mi=batches.setdefault(key,([],[],[]))
    n=len(vertices);vertices.extend(v);faces.extend(tuple(n+i for i in row) for row in f);mi.extend(m)
x,y,z=[data['terrain'][k] for k in ('x','y','z')]
terrain=TerrainConform(x,y,z)
elev=terrain.height
def add_paved(key,vertices,faces,slot,lift):
    interior=[]
    for face in faces:
        points=[vertices[i] for i in face]
        if all(x[0]<=p[0]<=x[-1] and y[0]<=p[1]<=y[-1] for p in points):
            interior.append(face)
        else:
            # Preserve the original extent where the mapped way exceeds the DEM.
            flat=[(p[0],p[1],elev(*p[:2])+lift) for p in points]
            add(key,flat,[tuple(range(len(flat)))],[slot])
    v,f=terrain.project(vertices,interior,lift)
    if f:add(key,v,f,[slot]*len(f))
for j0 in range(0,len(y)-1,32):
 for i0 in range(0,len(x)-1,32):
    ix=range(i0,min(i0+33,len(x)));iy=range(j0,min(j0+33,len(y))); w=len(ix)
    v=[(x[i],y[j],z[j][i]) for j in iy for i in ix]
    f=[(j*w+i,j*w+i+1,(j+1)*w+i+1,(j+1)*w+i) for j in range(len(iy)-1) for i in range(w-1)]
    f=[t for a,b,c,d in f for t in ((a,b,c),(a,c,d))]
    add(f'Terrain_{i0}_{j0}',v,f,[0]*len(f))
def resample(points):
    result=[points[0]]
    for p,q in zip(points,points[1:]):
        dist=math.hypot(q[0]-p[0],q[1]-p[1])
        if dist<.05:continue
        n=math.ceil(dist/11)
        for i in range(1,n+1):
            u=i/n;xx=p[0]+u*(q[0]-p[0]);yy=p[1]+u*(q[1]-p[1])
            result.append((xx,yy,elev(xx,yy)+.055))
    return [(result[0][0],result[0][1],elev(*result[0][:2])+.055),*result[1:]]
road_count=0; fallback=[];two=0
for r in data['roads']:
    points=resample(r['points'])
    if len(points)<2:continue
    wid=r['design_width_m'];sf=r['display_material'];mi=1 if sf in ('asphalt','planned_asphalt','paved') else 2 if sf=='concrete' else 3
    if r['lane_count']==2 and 3<=wid<=15:
        if sf in ('asphalt','concrete','paved'): surface={'paved':'paved-unspecified'}.get(sf,sf); basis='source-reported'
        elif sf=='planned_asphalt':surface='asphalt';basis='design-assumption'
        else:surface='unknown';basis='unknown'
        w_basis='source-reported' if 'width' in r['osm_tags'] and str(wid)==r['osm_tags']['width'] else 'design-assumption'
        try:
            s=RoadSpec(r['id'],wid,w_basis,surface,basis,'source-reported' if r['lane_basis']=='osm_tag' else 'design-assumption',f"https://www.openstreetmap.org/way/{r['id']}",'Copernicus DEM EGM2008')
            out=build(points,s)
            mid=points[len(points)//2]
            add_paved(f'Roads_{math.floor(mid[0]/512)}_{math.floor(mid[1]/512)}',out.vertices,out.triangles,mi,.055)
            road_count+=1;two+=1;continue
        except ValueError as e:fallback.append([r['id'],str(e)])
    for p,q in zip(points,points[1:]):
        dx,dy=q[0]-p[0],q[1]-p[1];l=math.hypot(dx,dy)
        if l<.05:continue
        h=wid/2; nx=-dy*h/l;ny=dx*h/l
        pts=[(p[0]+nx,p[1]+ny),(p[0]-nx,p[1]-ny),(q[0]-nx,q[1]-ny),(q[0]+nx,q[1]+ny)]
        add_paved(f'Roads_{math.floor(p[0]/512)}_{math.floor(p[1]/512)}',pts,[(0,1,2,3)],mi,.055)
    road_count+=1
building_count=0;rejected=[]
roof_design=roof_plan(data); roof_mat=roof_materials(mats,mat); roof_stats=collections.Counter()
for b in data['buildings']:
    ring=[tuple(p) for p in b['ring']]
    ring=[p for i,p in enumerate(ring) if p!=ring[i-1]]
    n=len(ring)
    if n<3:rejected.append(b['id']);continue
    area=0.5*sum(p[0]*q[1]-q[0]*p[1] for p,q in zip(ring,ring[1:]+ring[:1]))
    if abs(area)<.15:rejected.append(b['id']);continue
    if area<0:ring.reverse()
    roof=max(zc for _,_,zc in ring)+b['height_m']
    v=[(px,py,pz-.16) for px,py,pz in ring]+[(px,py,roof) for px,py,pz in ring]
    f=[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    vec=[Vector((px,py,0.)) for px,py,_ in ring]
    tri=tessellate_polygon([vec]); f.extend(tuple(int(k)+n for k in t) for t in tri)
    if not tri:rejected.append(b['id']);continue
    facade=7 if int(b['id'])%6==0 else 4; color=6 if int(b['id'])%5==0 else 5
    batch=f'Buildings_{math.floor(ring[0][0]/384)}_{math.floor(ring[0][1]/384)}'
    add(batch,v,f,[facade]*n+[color]*len(tri))
    treatment=roof_design.get(int(b['id']))
    if treatment:
        roof_stats.update(roof_detail(add,batch,treatment,roof_mat,facade))
        roof_stats['pitched_roofs']+=1
        roof_stats['roof_profile_'+treatment['profile']]+=1
    building_count+=1
road_art=decorate(data,add_paved,mat,mats)
road_art.update(sidewalks(data,add,elev,mat,mats))
road_art.update(walk_material(mats))
exterior_counts=describe_scene(data,add,mat,mats)
for key,(v,f,mi) in sorted(batches.items()):
    if key.startswith(('Roads_','Markings_')):
        indexed=[];ids={};remap=[]
        for p in v:
            index=ids.setdefault(tuple(round(c,6) for c in p),len(indexed))
            if index==len(indexed):indexed.append(p)
            remap.append(index)
        clean=[]; kept=[]
        for face,slot in zip(f,mi,strict=True):
            face=tuple(remap[i] for i in face)
            if len(set(face))==len(face):clean.append(face);kept.append(slot)
        v,f,mi=indexed,clean,kept
    m=bpy.data.meshes.new(key);m.from_pydata(v,[],f);m.update()
    used=sorted(set(mi)); slots={i:j for j,i in enumerate(used)}
    for k in used:m.materials.append(mats[k])
    for p,i in zip(m.polygons,mi):p.material_index=slots[i]
    if key.startswith('Roads_') and 1 in used:
        uv=m.uv_layers.new(name='World aggregate scale')
        for loop in m.loops:
            coords=m.vertices[loop.vertex_index].co
            uv.data[loop.index].uv=(coords.x/2.4,coords.y/2.4)
    if key.startswith('Terrain_'):
        uv=m.uv_layers.new(name='Panj soil metres')
        for loop in m.loops:
            co=m.vertices[loop.vertex_index].co
            uv.data[loop.index].uv=(co.x/METRES_PER_TILE,co.y/METRES_PER_TILE)
    if key.startswith('Curbs_'):walk_uv(m)
    if key.startswith('Buildings_'):
        uv=m.uv_layers.new(name='Facade projected in metres')
        for face in m.polygons:
            n=face.normal
            # World-coordinate planar material basis without UV degeneration on diagonal walls.
            hw=math.hypot(n.x,n.y)
            for li in face.loop_indices:
                po=m.vertices[m.loops[li].vertex_index].co
                uv.data[li].uv=(((-n.y*po.x+n.x*po.y)/hw if hw>.001 else po.x)/1.3,
                                (po.z if hw>.001 else po.y)/1.3)
    o=bpy.data.objects.new(key,m);bpy.context.collection.objects.link(o)
    o['source_class']=key.split('_')[0]
    if key.startswith('Markings_'):o.visible_shadow=False
for row in data['poi']:
    t=row['tags']
    e=bpy.data.objects.new(t.get('name') or t.get('amenity') or t.get('tourism') or 'POI',None)
    e.location=row['enu_m'];e['osm_url']=row['source'];bpy.context.collection.objects.link(e)
bpy.context.scene['Attribution']='© OpenStreetMap contributors (ODbL); Copernicus DEM GLO-30 (EU/ESA, DLR and Airbus); see README.'
bpy.ops.wm.save_as_mainfile(filepath=str((a.output/'Panj-Independent.blend').resolve()),compress=True)
files=[]
for key in ('Terrain','Roads','Buildings','Exteriors','Markings','Curbs'):
    bpy.ops.object.select_all(action='DESELECT')
    for o in bpy.context.scene.objects:
        if o.type=='MESH' and o.name.startswith(key+'_'):o.select_set(True)
    f=a.output/f'Panj_{key}.glb'
    bpy.ops.export_scene.gltf(filepath=str(f.resolve()),export_format='GLB',use_selection=True,export_animations=False,export_cameras=False,export_lights=False)
    files.append({'file':f.name,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()})
m={'projection':data['projection'],'bounds_wgs84':data['bounds_wgs84'],'origin_wgs84':data['origin_wgs84'],'origin_utm42n_m':data['origin_utm42n_m'],'road_centerlines':road_count,'joined_two_lane_design_ribbons':two,'bevel_fallback_way_count':len(fallback),
   'building_massings':building_count,'photo_verified_facades':0,'rejected_footprints':rejected,
   'exterior_details':exterior_counts,'rudaki_roof_typologies':dict(roof_stats),'authored_road_markings':road_art,'mapped_poi':len(data['poi']),'generated_mesh_batches':len(batches),'outputs':files,'warning':'Draft massing. Lanes, width, height, material and roof colors can be design assumptions; no verification of UE runtime.'}
(a.output/'panj_scene.json').write_text(json.dumps(m,indent=2)+'\n')
(a.output/'rudaki_roof_design.json').write_text(json.dumps({'scope':'111m max. named Rudaki or declared design ways; no roof survey','buildings':list(roof_design.values())},ensure_ascii=False,indent=2)+'\n')
print('OROM_PANJ_INDEPENDENT',json.dumps(m))

