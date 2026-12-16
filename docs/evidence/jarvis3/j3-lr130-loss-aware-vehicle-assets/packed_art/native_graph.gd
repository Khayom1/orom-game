extends SceneTree
## Native import/material/geometry byte comparison (not renderer drawing/memory).
const ALLOWED_ROLES := ["body_near","body_far","interior_near","wheel_near","wheel_far"]
const ROOT_A := "res://released/generated/"
const ROOT_B := "res://packed/generated/"
var checks:=0
var failures:Array[String]=[]
var entries:Dictionary={}

func ck(b:bool, message:String)->void:
 checks+=1
 if not b:
  failures.append(message)

func _initialize()->void:
 call_deferred("run")

func material_snapshot(m:Material)->Dictionary:
 if m==null: return {}
 # Storage values shared by both importer paths. Exclude process/path identity
 # while looking at actual transparency, PBR, vertex color, culling and flags.
 var out := {"class":m.get_class(),"name":m.resource_name}
 for p:Dictionary in m.get_property_list():
  var n:String=p.name
  if (int(p.usage)&PROPERTY_USAGE_STORAGE)==0 or n in ["resource_path","resource_scene_unique_id","resource_name","script"]:
   continue
  var value:Variant=m.get(n)
  if value is Object:
   out[n]="object:"+value.get_class()
  else:
   out[n]=value
 return out

func surface(mesh:Mesh,i:int)->Dictionary:
 var data:Array=mesh.surface_get_arrays(i)
 var ind:PackedInt32Array=data[Mesh.ARRAY_INDEX]
 var pos:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
 var normal:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
 var col:PackedColorArray=data[Mesh.ARRAY_COLOR]
 var array_mesh:=mesh as ArrayMesh
 var m:=mesh.surface_get_material(i)
 var material:=material_snapshot(m)
 return {"array_variant_bytes":var_to_bytes(data),
  "vertex_count":pos.size(),"normal_count":normal.size(),"color_count":col.size(),"indices":ind.size(),
  "type":array_mesh.surface_get_primitive_type(i) if array_mesh!=null else -1,
  "format":array_mesh.surface_get_format(i) if array_mesh!=null else 0,
  "material":material,"material_variant_bytes":var_to_bytes(material)}

func raw_sha(bytes:PackedByteArray)->String:
 var q:=HashingContext.new()
 q.start(HashingContext.HASH_SHA256)
 q.update(bytes)
 return q.finish().hex_encode()

func open_scene(p:String)->Node:
 var f:=load(p) as PackedScene
 if f==null:
  return null
 return f.instantiate()

func gather(n:Node)->Array[MeshInstance3D]:
 var out:Array[MeshInstance3D]=[]
 if n is MeshInstance3D: out.append(n)
 for c:Node in n.get_children(): out.append_array(gather(c))
 return out

func structure(n:Node)->Array:
 var child:Array=[]
 for c:Node in n.get_children(): child.append(structure(c))
 return [str(n.name),n.get_class(),n.transform if n is Node3D else null,child]

func run()->void:
 var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT_A+"manifest.json"))
 var packed:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT_B+"manifest.json"))
 ck(old.models.size()==8 and packed.models.size()==8,"eight exact roles")
 ck(old.geometry_revision==packed.geometry_revision and packed.transport_revision=="orom.lr130.glb-lossless/1","explicit lossless transport lineage")
 var count:=0
 for key:String in old.models:
  var a:Dictionary=old.models[key]
  var b:Dictionary=packed.models[key]
  ck(a.wheels==b.wheels and a.seats==b.seats and a.parked_preview_box_proxies==b.parked_preview_box_proxies
     and a.visual_suspension_opening_si==b.visual_suspension_opening_si and a.visible_budget==b.visible_budget,
     key+":wheel_seat_opening_budget_metadata_preserved")
  for role:String in ALLOWED_ROLES:
   var h:=key+"/"+role
   var left:=open_scene(ROOT_A+h+".gltf")
   var right:=open_scene(ROOT_B+h+".glb")
   ck(left!=null and right!=null,h+":imported_and_instantiated")
   if left==null or right==null:
    if left!=null: left.free()
    if right!=null: right.free()
    continue
   ck(structure(left)==structure(right),h+":node_names_hierarchy_axis_and_local_transforms")
   var l:=gather(left);var r:=gather(right)
   ck(l.size()==1 and r.size()==1,h+":exact_single_mesh")
   if l.size()!=1 or r.size()!=1:
    left.free();right.free();continue
   var u:=l[0].mesh;var v:=r[0].mesh
   ck(u!=null and v!=null and u is ArrayMesh and v is ArrayMesh,h+":imported_arraymesh")
   if u==null or v==null:
    left.free();right.free();continue
   ck(u.get_aabb()==v.get_aabb() and u.get_blend_shape_count()==0 and v.get_blend_shape_count()==0,
     h+":identical_native_bounds_and_no_blend_shapes")
   ck(left.find_children("*","Skeleton3D",true,false).is_empty() and right.find_children("*","Skeleton3D",true,false).is_empty()
      and left.find_children("*","AnimationPlayer",true,false).is_empty() and right.find_children("*","AnimationPlayer",true,false).is_empty(),
     h+":no_new_skin_skeleton_or_animation")
   var receipt:Array=[]
   var ns:=u.get_surface_count()
   var triangles:=0
   ck(ns==v.get_surface_count() and ns==int(a.files[role].surfaces),h+":same_native_surface_budget")
   if ns==v.get_surface_count():
    for i in ns:
     var xs:=surface(u,i);var ys:=surface(v,i)
     ck(xs==ys,h+":indexed_vertex_normal_color_and_pbr_"+str(i))
     ck(xs.normal_count==xs.vertex_count and xs.color_count==xs.vertex_count and xs.indices%3==0,
        h+":actual_indexed_attributes_"+str(i))
     triangles+=int(xs.indices)/3
     receipt.append({"native_array_sha256":raw_sha(xs.array_variant_bytes),
      "native_material_sha256":raw_sha(xs.material_variant_bytes),
      "name":xs.material.get("name",""),"native_vertex_count":xs.vertex_count,"native_index_count":xs.indices,
      "native_format":xs.format,"native_primitive_type":xs.type})
   ck(triangles==int(a.files[role].triangles),h+":actual_triangle_budget")
   var bounds:=u.get_aabb()
   entries[h]={"native_surface_results":receipt,"native_triangles":triangles,
    "pos":[bounds.position.x,bounds.position.y,bounds.position.z],
    "end":[bounds.end.x,bounds.end.y,bounds.end.z]}
   left.free();right.free()
   count+=1
 ck(count==40,"forty native role comparisons")
 print("LR130_IMPORT "+JSON.stringify({"schema":"orom.lr130.native-glb-parity/1","engine":Engine.get_version_info().string,
  "headless":DisplayServer.get_name()=="headless","checks":checks,"failures":failures,"roles":entries}))
 quit(0 if failures.is_empty() else 1)
