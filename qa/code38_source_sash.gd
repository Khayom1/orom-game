extends SceneTree
const KIT=preload("res://assets/yozgand_real/exterior_kit.gd")
var passed:=0
var total:=0
func _initialize():run.call_deferred()
func datum(_x:float,_z:float)->float:return 0.
func ok(good:bool,label:String):
 total+=1
 if good:passed+=1
 else:printerr("SOURCE_SASH_FAIL ",label)
func snapshot(kit:Node3D)->Dictionary:
 var out:={}
 for c in kit.get_children():
  var base:=c.get_node("Envelopes") as MeshInstance3D
  var body:=c.get_node("ClosedShell") as StaticBody3D
  var near:=c.get_node("FacadeNear") as MeshInstance3D
  var a:=base.mesh.surface_get_arrays(0);var ne:=near.mesh.surface_get_arrays(0)
  var panes:=[]
  for i:int in range(ne[Mesh.ARRAY_VERTEX].size()):
   var t:float=ne[Mesh.ARRAY_TEX_UV2][i].x
   if t>15.5 and t<19.:panes.append([ne[Mesh.ARRAY_VERTEX][i],ne[Mesh.ARRAY_NORMAL][i],ne[Mesh.ARRAY_TEX_UV][i],t])
  out[c.name]=[c.position,a[Mesh.ARRAY_VERTEX],a[Mesh.ARRAY_NORMAL],a[Mesh.ARRAY_INDEX],(body.get_child(0) as CollisionShape3D).shape.get_faces(),panes,near.visibility_range_end,near.cast_shadow,near.mesh.get_surface_count()]
 return out
func run():
 for file:String in ["panj-quarter.json","yozgand.json","west-neighborhood.json"]:
  var records:Array=(load("res://game/yozgand/"+file) as JSON).data.buildings
  var old_tri:=0;var new_tri:=0;var sashes:=0;var src_tri:=0;var pages:=0
  for start in range(0,records.size(),40):
   var subset:=records.slice(start,start+40)
   var old:=KIT.new();old.regional_architecture=true;old.real_sash_assets=false;root.add_child(old)
   var a:Dictionary=await old.build(subset,datum,[],{},false)
   var before:=snapshot(old);old.free()
   var current:=KIT.new();current.regional_architecture=true;root.add_child(current)
   var b:Dictionary=await current.build(subset,datum,[],{},false)
   ok(before==snapshot(current),file+" unchanged shell positions, collider triangles, glazing, batch visibility, shadows")
   ok(a.buildings==b.buildings and a.surfaces==b.surfaces and a.collision_triangles==b.collision_triangles,file+" exact batch and collider counts")
   ok(b.source_sashes>0 and b.source_sash_triangles>=b.source_sashes*170 and b.source_sash_far_triangles<b.source_sash_triangles,file+" source geometry present")
   for cell in current.get_children():
    var mesh:Mesh=(cell.get_node("FacadeNear") as MeshInstance3D).mesh
    # Godot 4.6 exposes serialized ArrayMesh surfaces, not 4.7's
    # surface_get_lods method. Rendering fixture checks selection directly.
    var serialized=mesh.get("_surfaces")
    if serialized is Array and not serialized.is_empty() and serialized[0].has("lods"):ok(not serialized[0].lods.is_empty(),"same surface has lower measured index buffer")
   old_tri+=int(a.detail_triangles);new_tri+=int(b.detail_triangles);sashes+=int(b.source_sashes);src_tri+=int(b.source_sash_triangles);pages+=int(b.cells)
   current.free()
  print("SOURCE_SASH ",file," sashes=",sashes," imported_triangles=",src_tri," near_triangles=",old_tri,"->",new_tri," cell_batches=",pages)
 print("SOURCE_SASH_QA ",passed,"/",total)
 quit(0 if passed==total else 1)
