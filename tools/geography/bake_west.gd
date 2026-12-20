extends SceneTree
## Offline, run on an imported Android-profile resource project/pack. Uses the
## exact district shell kit and actual padded Copernicus-derived terrain height.
## Geometry alone is saved: no copied textures, personal data, new art library or duplicated materials.
const TILE := 132
const KIT:Script=preload("res://assets/yozgand_real/exterior_kit.gd")
const STREETS:Script=preload("res://assets/yozgand_real/streets.gd")
const TERRAIN:Script=preload("res://assets/panj_yozgand_real/terrain/terrain.gd")
var dest:String
var envelope:Node3D
var shell_tools:Dictionary={}
var physics_bags:Dictionary={}
var road_tools:Dictionary={}
var near_tiles:Dictionary={}
var bounds:Dictionary={}
var failed:=false

func _initialize()->void:call_deferred("bake")

func tile_at(p:Vector3)->Vector2i:
 return Vector2i(floori(p.x/TILE),floori(p.z/TILE))
func origin(k:Vector2i)->Vector3:return Vector3(k.x*TILE,0,k.y*TILE)
func label(k:Vector2i)->String:return "%d_%d"%[k.x,k.y]
func rooted(parent:Node,child:Node,tag:String)->void:
 child.name=tag;parent.add_child(child);child.owner=parent
func save_group(node:Node3D,where:String)->void:
 var pack:=PackedScene.new()
 if pack.pack(node)!=OK or ResourceSaver.save(pack,dest+"/"+where,ResourceSaver.FLAG_COMPRESS)!=OK:
  printerr("Cannot save ",where);failed=true
func st_for(bins:Dictionary,k:Vector2i)->SurfaceTool:
 if not bins.has(k):
  var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES);bins[k]=t
 return bins[k]
func add_triangle_vertex(t:SurfaceTool,a:Array,i:int,d:Vector3)->void:
 t.set_normal(a[Mesh.ARRAY_NORMAL][i]);t.set_color(a[Mesh.ARRAY_COLOR][i]);t.set_uv(a[Mesh.ARRAY_TEX_UV][i]);t.set_uv2(a[Mesh.ARRAY_TEX_UV2][i]);t.add_vertex(a[Mesh.ARRAY_VERTEX][i]+d)
func emit_batches(tools:Dictionary,kind:String)->void:
 for k:Vector2i in tools:
  var tool:SurfaceTool=tools[k];tool.index()
  var vis:=MeshInstance3D.new();vis.mesh=tool.commit();vis.position=origin(k);vis.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind=="Lane" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
  rooted(envelope,vis,kind+"_"+label(k))
func bake()->void:
 dest=OS.get_environment("OROM_WEST_BAKE_DIR")
 if dest.is_empty(): dest=ProjectSettings.globalize_path("res://assets/yozgand_west")
 var source:=OS.get_environment("OROM_WEST_DATA")
 if source.is_empty():source="res://game/yozgand/west-neighborhood.json"
 var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(source))
 var terrain:Node3D=TERRAIN.new()
 var pads:Array=(load("res://world/yozgand/family_sites.json") as JSON).data.pads.duplicate(true)
 for site:Dictionary in (load("res://game/yozgand/civic.json") as JSON).data:pads.append(site.pad)
 terrain.configure_pads(pads)
 var kit:Node3D=KIT.new();root.add_child(kit)
 var st:Dictionary=await kit.build(data.buildings,Callable(terrain,"height_local"),[],{},false)
 var roads:Node3D=STREETS.new();root.add_child(roads)
 var lane_stats:Dictionary=roads.build(data.roads,[],Callable(terrain,"height_local"),{"north_verge_art":false})
 envelope=Node3D.new();envelope.name="WesternMappedApproach"
 for cell:Node3D in kit.get_children():
  var high:=cell.get_node("FacadeNear") as MeshInstance3D
  var low:=cell.get_node("Envelopes") as MeshInstance3D
  var k:=tile_at(cell.position+Vector3(22,0,22))
  var o:=origin(k)
  var a:Array=low.mesh.surface_get_arrays(0)
  var t:=st_for(shell_tools,k)
  for i:int in a[Mesh.ARRAY_INDEX]:add_triangle_vertex(t,a,i,cell.position-o)
  var collider:=cell.get_node("ClosedShell").get_child(0) as CollisionShape3D
  if not physics_bags.has(k):physics_bags[k]=PackedVector3Array()
  var faces:PackedVector3Array=collider.shape.get_faces()
  var prior:PackedVector3Array=physics_bags[k]
  for p:Vector3 in faces:prior.append(p+cell.position-o)
  physics_bags[k]=prior
  if not near_tiles.has(k):
   var g:=Node3D.new();g.name="Near_"+label(k);near_tiles[k]=g
  var v:=MeshInstance3D.new();v.mesh=high.mesh;v.mesh.surface_set_material(0,null)
  v.position=cell.position-o;v.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  v.visibility_range_end=high.visibility_range_end;v.visibility_range_end_margin=high.visibility_range_end_margin
  rooted(near_tiles[k],v,String(cell.name))
  var bb:=v.get_aabb()
  var rr:=Rect2(Vector2(bb.position.x+cell.position.x,bb.position.z+cell.position.z),Vector2(bb.size.x,bb.size.z))
  bounds[k]=rr if not bounds.has(k) else (bounds[k] as Rect2).merge(rr)
 var road:MeshInstance3D=roads.get_node("RoadFieldSurface")
 var a:Array=road.mesh.surface_get_arrays(0)
 var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
 for j in range(0,ix.size(),3):
  var p:Vector3=(a[Mesh.ARRAY_VERTEX][ix[j]]+a[Mesh.ARRAY_VERTEX][ix[j+1]]+a[Mesh.ARRAY_VERTEX][ix[j+2]])/3.
  var k:=tile_at(p);var t:=st_for(road_tools,k)
  for i in 3:add_triangle_vertex(t,a,ix[j+i],-origin(k))
 emit_batches(shell_tools,"Shell");emit_batches(road_tools,"Lane")
 for k:Vector2i in physics_bags:
  var body:=StaticBody3D.new();body.position=origin(k);rooted(envelope,body,"Solid_"+label(k))
  var ss:=ConcavePolygonShape3D.new();ss.backface_collision=true;ss.set_faces(physics_bags[k])
  var coll:=CollisionShape3D.new();coll.name="Surface";coll.shape=ss;body.add_child(coll);coll.owner=envelope
 save_group(envelope,"base.scn")
 var idx:=[]
 for k:Vector2i in near_tiles:
  var f:="near_"+label(k)+".scn";save_group(near_tiles[k],f)
  var b:Rect2=bounds[k]
  idx.append({"file":f,"origin":[k.x*TILE,k.y*TILE],"bounds":[b.position.x,b.position.y,b.size.x,b.size.y]})
  near_tiles[k].free()
 var file:=FileAccess.open(dest+"/cells.json",FileAccess.WRITE)
 file.store_line(JSON.stringify({"tile_m":TILE,"cells":idx,"buildings":st.buildings,"roads":lane_stats.roads,"road_m":lane_stats.road_m}))
 print("WEST_BAKE ",JSON.stringify({"shells":st,"streets":lane_stats,"base_draw_groups":shell_tools.size(),"road_groups":road_tools.size(),"near_tile_files":idx.size(),"collision_groups":physics_bags.size()}))
 terrain.free();kit.free();roads.free();envelope.free();quit(1 if failed else 0)
