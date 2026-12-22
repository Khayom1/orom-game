extends SceneTree
func _initialize()->void:run.call_deferred()
func measure(root:Node3D)->Dictionary:
 var triangles:=0;var surfaces:=0;var geometry:=0;var texture_peak:=0;var texture_bytes:=0;var wrong_nodes:=0
 var body_bounds:=AABB();var have:=false;var known:Dictionary={};var pivots:Dictionary={}
 for node:Node in root.find_children("*","Node",true,false):
  if node is CollisionObject3D or node is Light3D or node is Camera3D or node.get_script()!=null:
   wrong_nodes+=1
  if node.name in [&"WheelFL",&"WheelFR",&"WheelRL",&"WheelRR"] and node is Node3D:
   pivots[str(node.name)]=str(root.to_local(node.global_position))
  var mi:=node as MeshInstance3D
  if not is_instance_valid(mi) or mi.mesh==null:continue
  geometry+=1
  var bounds:AABB=(root.global_transform.affine_inverse()*mi.global_transform)*mi.get_aabb()
  body_bounds=body_bounds.merge(bounds) if have else bounds;have=true
  for i:int in mi.mesh.get_surface_count():
   surfaces+=1
   var arr:=mi.mesh.surface_get_arrays(i)
   var pos:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
   var ix:Variant=arr[Mesh.ARRAY_INDEX]
   if mi.mesh.surface_get_primitive_type(i)==Mesh.PRIMITIVE_TRIANGLES:
    triangles+=int((ix.size() if ix!=null and not ix.is_empty() else pos.size())/3)
   var mat:=mi.get_active_material(i) as BaseMaterial3D
   if not is_instance_valid(mat):continue
   for tex:Texture2D in [mat.albedo_texture,mat.normal_texture,mat.roughness_texture,mat.metallic_texture,mat.emission_texture,mat.ao_texture]:
    if not is_instance_valid(tex) or known.has(tex.get_instance_id()):continue
    known[tex.get_instance_id()]=true
    texture_peak=maxi(texture_peak,maxi(tex.get_width(),tex.get_height()))
    texture_bytes+=tex.get_width()*tex.get_height()*4
 return {"tris":triangles,"surfaces":surfaces,"mesh_nodes":geometry,"width":body_bounds.size.x,"height":body_bounds.size.y,"length":body_bounds.size.z,"min_y":body_bounds.position.y,"center_x":body_bounds.get_center().x,"center_z":body_bounds.get_center().z,"pivot_xyz":pivots,"unique_textures":known.size(),"texture_max":texture_peak,"uncompressed_texture_estimate":texture_bytes,"unexpected_nodes":wrong_nodes}
func run()->void:
 var failures:=0
 for file:String in OS.get_cmdline_user_args():
  var rec:Dictionary={"name":file.get_file(),"bytes":FileAccess.get_size(file),"dependencies":ResourceLoader.get_dependencies(file)}
  var p:=load(file) as PackedScene
  if not is_instance_valid(p):
   push_error("Invalid native traffic scene: "+file);failures+=1;continue
  var n:=p.instantiate() as Node3D
  if not is_instance_valid(n):
   push_error("Scene root isn't spatial: "+file);failures+=1;continue
  root.add_child(n)
  rec.merge(measure(n))
  print("TRAFFIC_SCENE ",JSON.stringify(rec))
  n.free()
  if rec.unexpected_nodes!=0 or not rec.dependencies.is_empty() or rec.tris<=0:failures+=1
 quit(int(failures>0))
