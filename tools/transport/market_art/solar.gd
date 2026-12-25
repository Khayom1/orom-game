extends SceneTree
## Refit one source-derived solar caster; never regenerate unrelated vehicles.
func _initialize()->void:
 var path:=OS.get_environment("OROM_BAKE_DIR")
 if not path.is_absolute_path():quit(1);return
 var args:=OS.get_cmdline_user_args()
 if "--pack" in args:
  var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path.path_join("hulls.json")))
  var lib:=load("res://assets/traffic_fleet/afternoon_casters.res") as MeshLibrary
  var id:=lib.find_item_by_name("market_supply");assert(id>=0)
  var vs:=PackedVector3Array()
  for v:Array in data.market_supply[0]:vs.append(Vector3(v[0],v[1],v[2])*.001)
  var arr:=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=vs;arr[Mesh.ARRAY_INDEX]=PackedInt32Array(data.market_supply[1])
  var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
  mesh.surface_set_material(0,lib.get_item_mesh(id).surface_get_material(0));mesh.resource_name="market_supply_solar_hull"
  lib.set_item_mesh(id,mesh)
  quit(ResourceSaver.save(lib,"res://assets/traffic_fleet/afternoon_casters.res",ResourceSaver.FLAG_COMPRESS));return
 var van:Node3D=load("res://assets/panj_service_bodies/market_near.scn").instantiate()
 var file:=FileAccess.open(path.path_join("market_supply.tri"),FileAccess.WRITE)
 var ws:Array=[];ws.resize(4)
 var names:=["WheelFL","WheelFR","WheelRL","WheelRR"]
 for ob:MeshInstance3D in van.find_children("*","MeshInstance3D",true,false):
  var rel:=Transform3D.IDENTITY;var n:Node=ob;var wheel:=-1
  while n!=van:
   if n is Node3D:rel=n.transform*rel
   if str(n.name) in names:wheel=names.find(str(n.name))
   n=n.get_parent()
  if wheel<0:file.store_buffer((rel*ob.mesh.get_faces()).to_byte_array())
  else:
   var box:AABB=rel*ob.mesh.get_aabb()
   ws[wheel]=[box.position.x,box.position.y,box.position.z,box.size.x,box.size.y,box.size.z]
 FileAccess.open(path.path_join("market_supply.json"),FileAccess.WRITE).store_string(JSON.stringify(ws))
 van.free();quit()
