extends SceneTree
## Portable source PBR + render geometry and original mount invariants. No phones or FPS claims.
const SPAWN=preload("res://game/yozgand/props/solo_loose_cargo.gd")
var passed:int
var failed:int
class FlatLand extends Node3D:
 var panj:Node3D
 var build_ok:=false
 signal initial_build_finished(ok:bool)
 func height_local(_x:float,_z:float)->float:return 0.
func ck(test:bool, what:String)->void:
 if test:passed+=1
 else:failed+=1;printerr("FAIL ",what)
func _initialize()->void:go.call_deferred()
func go()->void:
 var land:=FlatLand.new();root.add_child(land)
 var floor:=StaticBody3D.new();var hull:=CollisionShape3D.new();hull.shape=BoxShape3D.new();hull.shape.size=Vector3(320,.6,120);floor.add_child(hull);land.add_child(floor);floor.position=Vector3(0,-.3,0)
 var depot:=SPAWN.new();land.add_child(depot);depot.set_physics_process(false);depot._build_profiles()
 for f in 3:await physics_frame
 for i:int in 5:
  var row:Array=SPAWN.ROWS[i] if i<4 else SPAWN.PANJ_MARKET_ROWS[0]
  depot._place(row,Vector3(i*4.,0,0),Vector3.FORWARD)
  var body:RigidBody3D=depot.get_node_or_null(NodePath(row[0]))
  ck(is_instance_valid(body),str(row[0])+" native place")
  if not body:continue
  var steel:bool=row[1];var key:String="can" if steel else "crate"
  var expected:Vector3=Vector3(.45,.59,.3845) if steel else Vector3(.65,.42,.49)
  ck(is_equal_approx(body.mass,3.8 if steel else 6.2),"original mass")
  ck(body.sleeping and body.can_sleep,"original sleep")
  ck(body.collision_layer==40 and body.collision_mask==31 and body.continuous_cd,"original layers and CCD")
  ck(body.get_child_count()==2 and body.get_child(0) is CollisionShape3D and body.get_child(1) is MeshInstance3D,"single original solver and visual")
  var geom:=body.get_child(0) as CollisionShape3D
  if steel:ck(geom.shape is CylinderShape3D and is_equal_approx(geom.shape.radius,.225) and is_equal_approx(geom.shape.height,.59),"original return cylinder")
  else:ck(geom.shape is BoxShape3D and geom.shape.size.is_equal_approx(expected),"original crate box")
  var art:=body.get_child(1) as MeshInstance3D
  ck(is_equal_approx(art.visibility_range_end,90.),"original streaming boundary")
  var mesh:=art.mesh as ArrayMesh;ck(mesh!=null and mesh==load("res://assets/market_cargo/"+key+".res"),"fitted mesh shared by actual placement")
  if i>1:continue
  ck(mesh.get_surface_count()==1,"one surface")
  var b:=mesh.get_aabb()
  ck(b.size.distance_to(expected)<.001 and b.get_center().length()<.001,"grounded and centered game scale")
  var a:=mesh.surface_get_arrays(0)
  ck(a[Mesh.ARRAY_VERTEX].size()==(1255 if steel else 657),"compact shared vertex bank")
  ck(a[Mesh.ARRAY_INDEX].size()==3*(1606 if steel else 698),"near genuine indexed source topology")
  ck(a[Mesh.ARRAY_NORMAL].size()==a[Mesh.ARRAY_VERTEX].size() and a[Mesh.ARRAY_TANGENT].size()==4*a[Mesh.ARRAY_VERTEX].size(),"indexed light normals and normal-map tangents")
  ck(a[Mesh.ARRAY_TEX_UV].size()==a[Mesh.ARRAY_VERTEX].size(),"native surface source UVs")
  var mat:=mesh.surface_get_material(0) as ORMMaterial3D
  ck(mat!=null and mat.ao_enabled and mat.normal_enabled,"shared physically-based material")
  for tex:Texture2D in [mat.albedo_texture,mat.orm_texture,mat.normal_texture]:
   ck(tex is PortableCompressedTexture2D and tex.get_size()==Vector2(1024,1024),"source PBR 1024² for "+key)
 print("MARKET_CARGO_NATIVE ",passed,"/",passed+failed)
 quit(0 if failed==0 else 1)
