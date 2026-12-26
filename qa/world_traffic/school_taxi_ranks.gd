extends "res://qa/yozgand_world_physics_stress.gd"
func run()->void:
 if not check(await mount_solo(),"normal production Solo"):quit(1);return
 var service=world.find_child("SchoolMarketTaxis",true,false)
 for n in 440:
  if service.units.size()==10:break
  await physics_frame
 for side in 2:
  var u=service.units[2*side];var v=service.units[2*side+1]
  var base:Vector3=u.track.pose(u.s).origin;var other:Vector3=v.track.pose(v.s).origin
  var q:Vector3=(base+other)*.5+u.track.pose(u.s).basis.x*10.
  place(Vector3(q.x,world.visit_floor_at(q.x,q.z)+.08,q.z))
  var mid:Vector3=(base+other)*.5;var away:=Vector3(q.x-mid.x,0,q.z-mid.z);actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
  var seen:=false
  for i in 240:
   await physics_frame
   if u.car and v.car:seen=true;break
  if not check(seen,"two distinct physically parked taxis at rank "+str(side)):continue
  var dest:="Панҷ" if side==0 else "Ёзғанд";var shown:=0
  for car in [u.car,v.car]:
   var vinyl:MeshInstance3D=car.skin._taxi_vinyl
   if is_instance_valid(vinyl) and vinyl.get_meta("destination","")==dest and vinyl.mesh!=null:shown+=2
  var gap:float=u.car.body.global_position.distance_to(v.car.body.global_position)-4.14
  print("NATIVE_RANK ",side," gap=",gap," text_faces=",shown," next=",dest)
  check(shown==4 and gap>=3.2 and is_zero_approx(u.car.speed) and is_zero_approx(v.car.speed),"both waiting; physical bumpers spaced and destination text visible on each side")
 game.return_to_menu();await ticks(8);quit(int(failures>0))
