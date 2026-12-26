extends SceneTree
## Only original, hash-pinned source triangles. Real chassis telemetry, not
## a visual slider. This checks mesh conservation, transform, instance/LOD.
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Wheel=preload("res://game/yozgand/district_source_steering.gd")
const Grip=preload("res://game/yozgand/district_wheel_grip.gd")
const PlayerArt=preload("res://game/character_visual.gd")
const Seat=preload("res://game/yozgand/chassis_seat_constraint.gd")
var checks:=0
var failed:=0
func _initialize():run.call_deferred()
func ck(ok:bool,what:String)->bool:
 checks+=1
 if not ok:failed+=1
 print("PASS " if ok else "FAIL ",what)
 return ok
func ticks(n:int):
 for i in n:await physics_frame
func count(mesh:Mesh)->int:
 var n:=0
 for s in mesh.get_surface_count():
  var a:=mesh.surface_get_arrays(s)
  n+=int((a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null and not a[Mesh.ARRAY_INDEX].is_empty() else a[Mesh.ARRAY_VERTEX].size())/3)
 return n
func make(row:Dictionary,art:RefCounted,store:RefCounted,x:float)->RigidBody3D:
 var car:=Stage.new()
 if not car.init_stage(row,art,store):car.free();return null
 car.position=Vector3(x,car.get_spawn_origin_height_m()+.03,0.);car.collision_layer=16;car.collision_mask=1;car.road_query_mask=1
 root.add_child(car);car.far_visual(false)
 return car
func run():
 var art:=Visual.new();var store:=Store.new(true)
 var g:=StaticBody3D.new();var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(30.,1.,200.);cs.shape=box;g.add_child(cs);g.position.y=-.5;root.add_child(g)
 for row:Dictionary in Orders.new().rows():
  var model:String=row.model_key
  if not Wheel.SPECS.has(model):continue
  var car:=make(row,art,store,-5.)
  if not ck(is_instance_valid(car) and car._art.has("source_steering"),model+" original steering assembly registered"):
   if is_instance_valid(car):car.queue_free()
   continue
  var pivot:Node3D=car._art.source_steering;var source:Dictionary=art._steering_cache[model]
  var original:MeshInstance3D=pivot.get_child(0)
  var axis:Vector3=pivot.get_meta("axis")
  ck(count(source.body)+count(source.wheel)==source.total and count(source.wheel)==Wheel.SPECS[model][4],model+" all original triangles conserved")
  ck(pivot.position.is_equal_approx(Wheel.SPECS[model][1]) and absf(axis.length()-1.)<.001,model+" source-local centre and column axis")
  var other:=make(row,art,Store.new(true),5.)
  if ck(is_instance_valid(other) and other._art.has("source_steering"),model+" repeated near cabin"):
   var other_pivot:Node3D=other._art.source_steering
   ck(other_pivot!=pivot and other_pivot.get_child(0).mesh==original.mesh and other_pivot.basis.is_equal_approx(Basis.IDENTITY),model+" shared geometry independent pivot")
  var static_parent:=pivot.get_parent_node_3d().transform
  var human:=PlayerArt.new();car.add_child(human)
  human.transform=Seat.frame(model,0,car.seat_marker_local())
  human.set_instant_vehicle_pose(true)
  Grip.apply(human,car,0.)
  var neutral:Array[Vector3]=human._drive_targets.duplicate()
  ck(human.ready_for_animation and neutral.size()==2,model+" original human driver rig grip")
  var world_axis:Vector3=(pivot.get_parent_node_3d().global_basis*axis).normalized()
  Grip.apply(human,car,.20)
  if neutral.size()==2 and human._drive_targets.size()==2:
   for i in 2:
    var radial:Vector3=neutral[i]-pivot.global_position
    var tangent:Vector3=-world_axis.cross(radial)
    ck((human._drive_targets[i]-neutral[i]).dot(tangent)>0.,model+" hand "+str(i)+" follows actual right-turn direction")
  for i in 35:human.update_motion(1./60.,Vector3.ZERO,true,false,true,0.,false)
  ck(human.hand_transform().is_finite(),model+" evaluated animated hand remains finite")
  human.queue_free()
  car.request_control(0.,1.,0.,true,0.);await ticks(65);car.begin_driver_range();car.select_driver_range(1)
  for direction in [1.,-1.,0.]:
   car.request_control(0.,1.,direction,false,0.);await ticks(50)
   car.sync_visual_wheels(1./60.)
   var steer:float=car.get_steering_center_rad()
   ck((absf(steer)<.025 if direction==0. else signf(steer)==signf(direction) and absf(steer)>.10) and pivot.basis.is_equal_approx(Basis(axis,-steer*15.)),model+" actual chassis steering "+str(direction)+" rad="+str(steer))
   ck(pivot.get_parent_node_3d().transform.is_equal_approx(static_parent),model+" dashboard parent stays fixed")
  if is_instance_valid(other):ck(other._art.source_steering.basis.is_equal_approx(Basis.IDENTITY),model+" second car not affected")
  car.far_visual(true);ck(not car._art.has("source_steering") and not is_instance_valid(pivot),model+" far cabin releases original wheel")
  car.far_visual(false);ck(car._art.has("source_steering"),model+" near cabin restores wheel")
  if is_instance_valid(other):other.queue_free()
  car.queue_free();await ticks(3)
 print("CODE38_SOURCE_STEERING ",checks-failed,"/",checks)
 quit(int(failed>0))
