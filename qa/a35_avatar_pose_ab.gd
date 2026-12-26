extends SceneTree
const Before=preload("res://qa/fixtures/a35_avatar_before.gd")
const After=preload("res://game/character_visual.gd")
const Grip=preload("res://game/yozgand/district_wheel_grip.gd")
const Seat=preload("res://game/yozgand/chassis_seat_constraint.gd")
const Fleet=preload("res://game/yozgand/district_fleet.gd")
const BMW=preload("res://game/yozgand/bmw_m5_cs.gd")
const Porsche=preload("res://game/yozgand/porsche_911_gt3_rs.gd")
const Phone=preload("res://game/phone_model.gd")
class Car extends "res://game/yozgand/fleet/runtime/chassis/road_chassis_3d.gd":
 var model_key:String
var checks:=0
var bad:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:
  bad+=1
  if bad<7:printerr("AVATAR_AB_FAIL ",label)
func fixture(model:String)->Car:
 var car:=Car.new();car.model_key=model
 if not car.configure(model,"model","",true):car.free();return null
 car.freeze=true;car.collision_layer=0;car.collision_mask=0;root.add_child(car);return car
func cushion(car:Car)->Vector3:
 var p:Vector3=Fleet.ASTRA_SEATS[0] if car.model_key=="opel_astra_g" else Fleet.COROLLA_SEATS[0] if car.model_key=="toyota_corolla_s_2012" else BMW.SEATS[0] if car.model_key==BMW.MODEL else Porsche.SEATS[0]
 return car.get_visual_datum_local_m()+p
func avatar(script:GDScript,car:Car,index:int):
 var a=script.new();a.model_index=index;a.target_height=1.74 if index==0 else 1.69;car.add_child(a)
 var c:=cushion(car)
 a.transform=Seat.frame(car.model_key,0,c);a.set_instant_vehicle_pose(true)
 a.set_cabin_feet(car,Seat.foot_points(car,0,c),Seat.foot_pitch(car,0),Seat.foot_knee_bias(car,0))
 return a
func set_pose(car:Car,i:int)->void:
 var q:=i*.021
 car.transform=Transform3D(Basis(Vector3.UP,q*.65)*Basis(Vector3.RIGHT,sin(q*.7)*.09)*Basis(Vector3.FORWARD,cos(q*.51)*.05),Vector3(-150.+q*11.,.82+sin(q),7000.-q*7.))
func advance(a,car:Car,i:int,phone_phase:bool)->void:
 var use_phone:=phone_phase and i%180>=80 and i%180<140
 var frame:=car.global_transform*Transform3D(Basis(Vector3.RIGHT,.15),cushion(car)+Vector3(.10,.86,-.30))
 a.set_phone_pose(frame*Phone.GRIP_OFFSET,1. if use_phone else 0.,frame.basis,i%4<2)
 if use_phone:a.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.)
 else:
  Grip.apply(a,car,.41*sin(i*.031))
  if phone_phase and i%71==8:a._grip_strength=.51
 a.update_motion(1./60.,Vector3.ZERO,true,false,true,0.,i%64<32)
func equal_rig(a:Skeleton3D,b:Skeleton3D)->bool:
 if a==null or b==null:return a==null and b==null
 if a.get_bone_count()!=b.get_bone_count():return false
 for j in a.get_bone_count():
  if a.get_bone_pose_rotation(j)!=b.get_bone_pose_rotation(j) or a.get_bone_pose_position(j)!=b.get_bone_pose_position(j) or a.get_bone_pose_scale(j)!=b.get_bone_pose_scale(j) or a.get_bone_global_pose(j)!=b.get_bone_global_pose(j):return false
 return true
func release_fixture(node:Node)->void:
 var retained:Array[Material]=[]
 for mesh:MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
  if mesh.material_override!=null:retained.append(mesh.material_override)
  if mesh.material_overlay!=null:retained.append(mesh.material_overlay)
  if mesh.mesh!=null:
   for slot:int in mesh.mesh.get_surface_count():
    var override:=mesh.get_surface_override_material(slot)
    if override!=null:
     retained.append(override);mesh.set_surface_override_material(slot,null)
  mesh.material_override=null;mesh.material_overlay=null
 for i in 4:await process_frame
 node.queue_free()
 for i in 4:await process_frame
 retained.clear()
 for i in 2:await process_frame
func timed(script:GDScript)->int:
 var car:=fixture(BMW.MODEL);var a=avatar(script,car,0)
 for i in 90:set_pose(car,i);advance(a,car,i,false)
 var t:=Time.get_ticks_usec()
 for i in range(90,1290):set_pose(car,i);advance(a,car,i,false)
 var elapsed:=Time.get_ticks_usec()-t
 await release_fixture(car);return elapsed
func run()->void:
 RenderingServer.set_render_loop_enabled(false)
 for model:String in ["opel_astra_g","toyota_corolla_s_2012",BMW.MODEL,Porsche.MODEL]:
  var car:=fixture(model)
  if car==null:quit(2);return
  for index:int in [0,4]:
   var a=avatar(Before,car,index);var b=avatar(After,car,index)
   ck(a.ready_for_animation and b.ready_for_animation and a.skeleton!=null and b.skeleton!=null and (index!=0 or (a.arms_skeleton!=null and b.arms_skeleton!=null)),model+" rigs ready")
   var drive_seen:=false;var phone_seen:=false;var relaxed_seen:=false;var changed_strength:=false
   for i in 180:
    set_pose(car,i);advance(a,car,i,true);advance(b,car,i,true)
    drive_seen=drive_seen or (b._drive_weight>.99 and b._bones.has("digit_R_4") and b._bones.has("digit_L_4"))
    phone_seen=phone_seen or (b._phone_weight>.99 and b._drive_weight<.01 and not b._phone_relaxed_grip)
    relaxed_seen=relaxed_seen or (b._phone_weight>.99 and b._drive_weight<.01 and b._phone_relaxed_grip)
    changed_strength=changed_strength or (b._drive_weight>.01 and b._bones.get("grip_R_strength",0.)==.51)
    ck(equal_rig(a.skeleton,b.skeleton) and equal_rig(a.arms_skeleton,b.arms_skeleton) and a.active_clip==b.active_clip and a.animation_clock==b.animation_clock,model+" rig="+str(index)+" tick="+str(i))
   ck(drive_seen and phone_seen and relaxed_seen and changed_strength,model+" steering, phone contacts and cache invalidation exercised")
   await release_fixture(a);await release_fixture(b)
  await release_fixture(car)
 var old:Array[int]=[];var new:Array[int]=[]
 for j in 9:
  if j%2==0:old.append(await timed(Before));new.append(await timed(After))
  else:new.append(await timed(After));old.append(await timed(Before))
 var paired_deltas:Array[int]=[]
 for j in old.size():paired_deltas.append(old[j]-new[j])
 old.sort();new.sort()
 print("AVATAR_AB_METRIC ticks=1200 before_us=",old," after_us=",new," median_before_us=",old[4]," median_after_us=",new[4]," paired_deltas_us=",paired_deltas)
 print("AVATAR_AB_PARITY ",checks-bad,"/",checks," failures=",bad)
 for i in 12:await process_frame
 quit(1 if bad else 0)
