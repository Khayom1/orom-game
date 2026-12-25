extends "res://qa/traffic_cabin_pose_audit.gd"
## Native exact real Astra traffic skin + complete original weighted human
## vertices. Both legacy and four regional passenger slots, same runtime fit.
const Ride=preload("res://game/yozgand/solo_shared_ride.gd")
class Visitor extends CharacterBody3D:
 var avatar:Node3D
 var yaw:=0.
func run()->void:
 var car:=AnimatableBody3D.new();car.sync_to_physics=false;root.add_child(car)
 var art:=Visual.new();var skin:=Service.new()
 var spec:Dictionary={"model":"opel_astra_g","label":"ТАКСӢ","driver_model":0,"driver_id":"seatproof","tint":"cabd9a","stripe":"715936"}
 if not skin.mount(car,art,&"regional_school_taxi",spec) or not skin.set_detail(true):
  printerr("real source mesh unavailable");quit(2);return
 var hull:=Surfaces.new();hull.build(car,skin.shell)
 var a:=Visitor.new();root.add_child(a);a.avatar=Driver.new();a.add_child(a.avatar)
 await process_frame
 if not a.avatar.ready_for_animation:quit(3);return
 for slot:int in [-1,0,1,2,3]:
  var p:Vector3=Book.SEATS[slot] if slot>=0 else Ride.SEAT
  var link:=Cabin.new();a.avatar.set_instant_vehicle_pose(true,true)
  Ride.attach_passenger_pose(link,a,car,p,slot)
  a.avatar.skeleton.force_update_all_bone_transforms()
  var coords:=points(car,a.avatar.body);var after:=sample(coords,hull,"opel_astra_g")
  check(after.n>1000,"full weighted geometry")
  check(after.outer_bottom>=.005 and is_finite(after.outer_bottom),"no exterior underside clip")
  check(after.floor_fit>=-.015,"footwell floor")
  check(after.roof>=.006 and after.missing==0,"actual roof and shell coverage")
  check(after.min_x>-.75 and after.max_x<.75,"side shell width no exterior protrusion")
  var relative:=car.global_transform.affine_inverse()*a.global_transform
  car.global_transform=Transform3D(Basis.from_euler(Vector3(.2,.4,.3)),Vector3(31,2,-4))
  await process_frame
  check(relative.origin.distance_to((car.global_transform.affine_inverse()*a.global_transform).origin)<.0001,"authentic chassis attachment")
  print("PLAYER_TAXI_POSE ",slot," ",JSON.stringify(after))
  link.release(a);a.avatar.set_instant_vehicle_pose(false);car.global_transform=Transform3D.IDENTITY
  await process_frame
 a.free();skin.retire();car.free()
 print("PLAYER_TAXI_POSE_RESULT ",checks-failures,"/",checks)
 quit(int(failures>0))
