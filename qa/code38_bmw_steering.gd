extends SceneTree
## Source asset after native import: original compact triangle partition,
## imported shadow/LOD resources and actual vehicle steering telemetry.
const Model=preload("res://game/yozgand/bmw_m5_cs.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Orders=preload("res://game/yozgand/district_car_orders.gd")
var checks:=0
var fails:=0
func _initialize():run.call_deferred()
func ck(ok:bool,name_:String)->bool:
 checks+=1
 if not ok:fails+=1
 print("PASS " if ok else "FAIL ",name_)
 return ok
func ticks(n:int):
 for i in n:await physics_frame
func count(mesh:Mesh)->int:
 var n:=0
 for i in mesh.get_surface_count():
  var a:=mesh.surface_get_arrays(i)
  n+=int((a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null else a[0].size())/3)
 return n
func lods(mesh:Mesh)->int:
 var result:=0
 for s:Dictionary in mesh.get("_surfaces"):result+=int(s.get("lods",[]).size()/2)
 return result
func run():
 var source=load(Model.ASSET_PATH).instantiate()
 var base:=source.find_child("BMW_Chassis",true,false) as MeshInstance3D
 var wheel:=source.find_child("BMW_OriginalSteeringAssembly",true,false) as MeshInstance3D
 if not ck(is_instance_valid(base) and is_instance_valid(wheel),"native imported distinct wheel and chassis"):source.free();quit(1);return
 ck(count(wheel.mesh)==7337 and count(base.mesh)+count(wheel.mesh)==217933,"no source cabin triangle lost")
 ck(base.mesh.shadow_mesh!=null and wheel.mesh.shadow_mesh!=null,"native importer retained body and wheel shadow meshes")
 # Baseline imported mesh had 59 generated LOD levels across 26
 # surfaces (before partition). Unchanged surfaces retain exact counts;
 # split surfaces can gain or lose individual thresholds on reimport.
 var old:=[4,3,3,2,4,3,2,4,0,3,4,1,0,2,1,2,3,0,2,2,2,3,3,2,1,3]
 var same:=true
 for i in old.size():
  if i not in [4,9,10,14,17]:
   same=same and int(base.mesh.get("_surfaces")[i].get("lods",[]).size()/2)==old[i]
 ck(same and lods(base.mesh)+lods(wheel.mesh)>=59 and lods(wheel.mesh)>=1,"native LOD counts conserved or improved and unedited surfaces unchanged")
 print("BMW_LODS ",lods(base.mesh)," ",lods(wheel.mesh))
 source.free()
 var g:=StaticBody3D.new();var c:=CollisionShape3D.new();var b:=BoxShape3D.new();b.size=Vector3(40.,1.,80.);c.shape=b;g.add_child(c);g.position.y=-.5;root.add_child(g)
 var row:Dictionary={}
 for x:Dictionary in Orders.new().rows():
  if x.model_key==Model.MODEL:row=x;break
 var car:=Stage.new();var art:=Visual.new()
 if not ck(car.init_stage(row,art,Store.new(true)),"actual BMW chassis stage"):car.free();quit(1);return
 car.position=Vector3(0.,car.get_spawn_origin_height_m()+.02,0.);car.collision_layer=16;car.collision_mask=1;car.road_query_mask=1;root.add_child(car)
 car.far_visual(false)
 if not ck(car._art.has("source_steering"),"source pivot bound to actual chassis"):quit(1);return
 var pivot:Node3D=car._art.source_steering
 var axis:Vector3=pivot.get_meta("axis")
 var fixed:=pivot.get_parent_node_3d().transform
 car.request_control(0.,1.,0.,true,0.);await ticks(65);car.begin_driver_range();car.select_driver_range(1)
 for direction:float in [1.,-1.,0.]:
  car.request_control(0.,1.,direction,false,0.);await ticks(50);car.sync_visual_wheels(1./60.)
  var steer:float=car.get_steering_center_rad()
  ck((absf(steer)<.025 if direction==0. else signf(steer)==signf(direction) and absf(steer)>.10) and pivot.basis.is_equal_approx(Basis(axis,-steer*15.)),"BMW real steering "+str(direction))
  ck(pivot.get_parent_node_3d().transform.is_equal_approx(fixed),"dashboard parent remains stationary")
 car.far_visual(true);car.far_visual(false)
 ck(is_instance_valid(pivot) and car._art.source_steering==pivot,"BMW native LODs use same original pivot without duplicate model")
 car.queue_free();print("BMW_ORIGINAL_STEERING ",checks-fails,"/",checks);quit(int(fails>0))
