extends SceneTree
## Bounded native geometry/material proof. It deliberately never renders an
## image or reports GPU/Android FPS. Optional exact source fixtures copied with
## git show from c065507 compare every unchanged source tree/ground-clump array.
const BASE_FOLIAGE:="res://qa/_environment_baseline_foliage.gd"
const BASE_CORRIDOR:="res://qa/_environment_baseline_corridor.gd"
const FOLIAGE=preload("res://assets/yozgand_real/foliage.gd")
const CORRIDOR=preload("res://game/yozgand/corridor_landscape.gd")
const TERRAIN=preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
const ROUTE=preload("res://game/yozgand/route_corridor.gd")
const PANJ=preload("res://game/yozgand/panj_civic_arrival.gd")
const MAP=preload("res://game/yozgand/yozgand.json")
const ROUTE_DATA=preload("res://game/yozgand/route.json")
const DEM=preload("res://game/yozgand/corridor-dem.json")
const MINERAL=preload("res://assets/yozgand_real/materials/road_gravel_2k.webp")
const LEAF=preload("res://assets/yozgand_real/yozgand_leafatlas.png")
const PAVERS=["res://game/yozgand/panj_housing_walk.gdshader",
 "res://game/yozgand/panj_reception_footpath.gdshader",
 "res://game/yozgand/panj_school_pavers.gdshader"]
var checked:=0
var failures:=0
var near_triangles:=0
var far_triangles:=0
var bark_vertices:=0
var leaf_vertices:=0
var fruit_vertices:=0
var corridor_instances:=0
var exact_baseline:=false
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->void:
 checked+=1
 if not ok:failures+=1;printerr("ENV_DETAIL_FAIL ",label)
func ticks(n:int)->void:
 for i in n:await physics_frame
func geometry_equal(a:Mesh,b:Mesh)->bool:
 if a==null or b==null or a.get_surface_count()!=b.get_surface_count():return false
 for i in a.get_surface_count():
  var one:=a.surface_get_arrays(i);var two:=b.surface_get_arrays(i)
  for attr:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
   if one[attr]!=two[attr]:return false
 return a.get_aabb()==b.get_aabb()
func material_of(node:MeshInstance3D)->ShaderMaterial:
 return node.get_active_material(0) as ShaderMaterial if node.mesh!=null and node.mesh.get_surface_count()>0 else null
func run()->void:
 exact_baseline=ResourceLoader.exists(BASE_FOLIAGE) and ResourceLoader.exists(BASE_CORRIDOR)
 ck(LEAF.get_width()==4096 and LEAF.get_height()==1024,"real 2x atlas imported")
 ck(LEAF.get_image()!=null and LEAF.get_image().has_mipmaps(),"full mip chain retained")
 ck(MINERAL.get_width()==2048 and MINERAL.get_height()==2048,"original 2K CC0 scan reused")
 var bank:=FOLIAGE.new()
 bank._make_meshes()
 var old:Node3D
 if exact_baseline:
  old=(load(BASE_FOLIAGE) as Script).new()
  old._make_meshes()
 for k in 5:
  var m:Mesh=bank._near[k]
  ck(m!=null and m.get_surface_count()==1,"exact one near surface "+str(k))
  var arr:=m.surface_get_arrays(0)
  near_triangles+=arr[Mesh.ARRAY_VERTEX].size()/3
  var tags:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV2]
  ck(tags.size()==arr[Mesh.ARRAY_VERTEX].size(),"finish semantic per vertex "+str(k))
  ck(tags.size()%3==0,"triangle-coherent finish attributes")
  var mat:=m.surface_get_material(0) as ShaderMaterial
  ck(mat!=null,"near material active "+str(k))
  if k!=3:
   ck(mat.shader.resource_path.ends_with("near_tree_finish.gdshader") and mat.get_shader_parameter("leaf_atlas")==LEAF,"shared actual detailed foliage atlas "+str(k))
  else:
   ck(mat.shader.resource_path.ends_with("verge_understory.gdshader") and mat.get_shader_parameter("preserve_verge_distance_fade")==false,"standing sedge retained without second distance fade")
  for i in range(0,tags.size(),3):
   var tag:=tags[i]
   if tag.x<0.:
    bark_vertices+=3
    ck(tags[i+1].x<0. and tags[i+2].x<0. and tag.y>=0.,"trunk/branch material is one fixed bark triangle")
   else:
    ck(tags[i+1].x==tag.x and tags[i+2].x==tag.x,"one semantic per leaf/solid triangle")
    if tag.x==1.:leaf_vertices+=3
    elif tag.x==4.:fruit_vertices+=3
  if exact_baseline:ck(geometry_equal(m,old._near[k]),"all near positions, normal, UV, color, indices, bounds equal "+str(k))
  if k<3:
   var far:Mesh=bank._far[k]
   far_triangles+=far.surface_get_array_len(0)/3
   ck(far.get_surface_count()==1 and far.surface_get_material(0) is StandardMaterial3D,"unchanged far material "+str(k))
   if exact_baseline:ck(geometry_equal(far,old._far[k]),"all far geometry exact "+str(k))
 ck(bark_vertices>100 and leaf_vertices>100 and fruit_vertices>0,"actual bark, foliage cards and fruit drawn")
 bank.free()
 if old!=null:old.free()
 # Native terrain and roadway, without mounting the unrelated full game title.
 var terrain:Node3D=TERRAIN.instantiate();root.add_child(terrain)
 var ground_meshes:=terrain.find_children("*","MeshInstance3D",true,false)
 ck(not ground_meshes.is_empty(),"native terrain chunks exist")
 var bound:=0
 for n:MeshInstance3D in ground_meshes:
  var m:=material_of(n)
  if m!=null and m.shader.resource_path.ends_with("/earth.gdshader"):
   ck(m.get_shader_parameter("soil_gravel_scan")==MINERAL and m.get_shader_parameter("soil_gravel_ready")==true,"same full-resolution gravel study on earth")
   bound+=1
 ck(bound==terrain.chunk_count and bound>0,"all native ground chunks bound")
 await ticks(3)
 var y_rays:=0
 for p:Vector2 in [Vector2(4,18),Vector2(-200,90),Vector2(315,-250),Vector2(500,440),Vector2(-400,-350)]:
  var h:float=terrain.height_local(p.x,p.y)
  var at:=Vector3(p.x,h,p.y)
  var hit:=terrain.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.7,at-Vector3.UP*.7,1))
  if not hit.is_empty() and absf(hit.position.y-h)<.045:y_rays+=1
 ck(y_rays==5,"actual original terrain support at 5 sites")
 var elevation:=Callable(terrain,"height_local")
 var mapped:=preload("res://assets/yozgand_real/streets.gd").new()
 root.add_child(mapped)
 # The native district appends these exact civic/family connector paths
 # after reading the base public road map; they are actual game footways.
 var mapped_roads:Array=MAP.data.roads.duplicate(true)
 for site:Dictionary in (preload("res://game/yozgand/civic.json") as JSON).data:
  mapped_roads.append({"id":"service:"+str(site.id),"kind":"footway","width_m":1.7,"points":[site.gate,site.join]})
 for home:Dictionary in (preload("res://world/yozgand/family_sites.json") as JSON).data.placements:
  mapped_roads.append({"id":"home:"+str(home.address),"kind":"footway","width_m":1.45,"points":[home.gate_xz,home.road_join_xz]})
 var rd:=mapped.build(mapped_roads,MAP.data.fields,elevation)
 var street:=mapped.get_node("RoadFieldSurface") as MeshInstance3D
 var mm:=material_of(street)
 ck(rd.surfaces==1 and mm!=null and mm.get_shader_parameter("road_gravel_detail")==MINERAL,"all mapped street styles use the existing 2K shared resource")
 var road_kinds:Dictionary={}
 var street_uvs:PackedVector2Array=street.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
 for tag in street_uvs:
  road_kinds[int(round(tag.x*100.))]=true
 ck(road_kinds.has(12) and road_kinds.has(27) and road_kinds.has(36),"native paved, unsealed residential and track/footway styles actually present")
 ck(road_kinds.has(42) and road_kinds.has(80),"actual separate ditch and water retained")
 mapped.queue_free()
 await process_frame
 var route:=ROUTE.new();root.add_child(route)
 ck(route.setup(ROUTE_DATA.data,elevation,MAP.data.roads,DEM.data),"original route and checked DEM")
 ck(absf(route.length_m-7198.46263289452)<.05,"unaltered surveyed-source route length")
 ck(route.ground_mat.get_shader_parameter("soil_gravel_scan")==MINERAL and route.ground_mat.get_shader_parameter("soil_gravel_ready")==true and route.road_mat.get_shader_parameter("road_gravel_detail")==MINERAL,"road and corridor ground share one actual 2K resource")
 var lane_rays:=0
 var lane_total:=0
 for ratio:float in [.19,.51,.86]:
  var at:Vector3=route.point_at(route.length_m*ratio)
  route.set_focus(at);await ticks(3)
  ck(route.fields.size()>0 and route.roads.size()>0,"native streamed terrain + road at "+str(ratio))
  for n:MeshInstance3D in route.fields.values():
   var m:=material_of(n)
   ck(m==route.ground_mat,"streamed field uses shared real soil material")
  for dx:float in [-.75,0.,.75]:
   var c:=route.point_at(route.length_m*ratio+dx)
   var hit:=route.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(c+Vector3.UP, c-Vector3.UP,1))
   lane_total+=1
   if not hit.is_empty() and absf(hit.position.y-c.y)<.22:lane_rays+=1
 ck(lane_rays==lane_total,"actual contact-support rays remain "+str(lane_rays)+"/"+str(lane_total))
 # Native corridor tree and herb recipe; compare real positions, tints, bounds.
 var layer:=CORRIDOR.new();root.add_child(layer);layer.setup(route)
 ck(layer.stats.selected_stems==88 and layer.stats.ground_clumps==1699,"actual roadside inventory 88 trees and 1699 clumps")
 var older:Node3D
 if exact_baseline:
  older=(load(BASE_CORRIDOR) as Script).new();root.add_child(older);older.setup(route)
  ck(layer.spots==older.spots,"all authored roadside inventory unchanged")
 for kind in range(2,5):
  var m:Mesh=layer.near_mesh[kind]
  var mat:=m.surface_get_material(0) as ShaderMaterial
  ck(mat!=null and mat.shader.resource_path.ends_with("verge_understory.gdshader") and mat.get_shader_parameter("preserve_verge_distance_fade")==false,"existing corridor soft blades keep their native shape and range")
  if exact_baseline:ck(geometry_equal(m,older.near_mesh[kind]),"identical original herb mesh geometry "+str(kind))
 for cell:Vector2i in layer.spots:
  for k in 5:
   var rows:Array=layer.spots[cell][k]
   if rows.is_empty():continue
   var payload:Dictionary=layer._instance_payload(cell,k,rows)
   corridor_instances+=rows.size()
   if exact_baseline:
    var before:Dictionary=older._instance_payload(cell,k,rows)
    ck(payload.transforms==before.transforms and payload.colors==before.colors and payload.bounds==before.bounds,"same exact roadside transforms, tints and bounds")
 ck(corridor_instances==1787,"all modeled roadside instances tested")
 if older!=null:older.queue_free()
 layer.queue_free()
 # Production sidewalk attachment, actual location and original collision.
 var school_rows:Array=(preload("res://game/yozgand/civic.json") as JSON).data
 var school:Dictionary=school_rows.filter(func(r:Dictionary):return r.id=="school")[0]
 var threshold:=preload("res://assets/yozgand_real/school_threshold.gd").new()
 root.add_child(threshold)
 var th:=threshold.build(school,MAP.data.roads,elevation)
 ck(th.draws==1 and th.colliders==0 and th.triangles>0,"native Yozgand concrete walk: same one surface, no new collision")
 var town:=PANJ.new()
 ck(town.prepare(route.point_at(route.length_m),route.point_at(route.length_m-24.)),"actual native Panj endpoint")
 town.lower_homes_enabled=true;root.add_child(town)
 ck(town.build_now() and town.art.size()==6,"actual civic sites")
 var walks:Dictionary={}
 for n:MeshInstance3D in town.find_children("*","MeshInstance3D",true,false):
  var m:=material_of(n)
  if m==null or m.shader.resource_path not in PAVERS:continue
  walks[m.shader.resource_path]=true
  ck(n.mesh.get_surface_count()==1 and n.find_children("*","CollisionObject3D",true,false).is_empty(),"walk relief only; original one mesh")
 ck(walks.size()==3,"all three native Panj walkway finishes attached")
 print("PANJ_ENV_DETAIL ", checked-failures,"/",checked," exact_baseline=",exact_baseline," near_triangles=",near_triangles," far_triangles=",far_triangles," bark_vertices=",bark_vertices," leaf_vertices=",leaf_vertices," fruit_vertices=",fruit_vertices," field_support=",lane_rays,"/",lane_total," terrain_chunks=",bound," corridor_instances=",corridor_instances," walks=",walks.size()+1," engine=",Engine.get_version_info().string)
 quit(1 if failures>0 else 0)
