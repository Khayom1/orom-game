extends "res://qa/yozgand_world_physics_stress.gd"
func run()->void:
 if not check(await mount_solo(),"normal title to Solo"):quit(1);return
 var svc=world.find_child("SchoolMarketTaxis",true,false)
 for n in 400:
  if svc.units.size()==10:break
  await physics_frame
 if not check(svc.units.size()==10,"fleet opened"):quit(1);return
 # Check a genuinely occupied taxi travelling on each carriageway in native
 # physics; only the observation camera changes location. No assigned taxi
 # station or speed, hand spawned bodies or change to the native wheel code.
 for idx in [4,7]:
  var u=svc.units[idx];var pose:Transform3D=u.track.pose(u.s)
  world.set_visit_focus(pose.origin)
  var q:=pose.origin+pose.basis.x*5.+pose.basis.z*6.
  place(Vector3(q.x,world.visit_floor_at(q.x,q.z)+.08,q.z))
  var away:=Vector3(q.x,0,q.z)-Vector3(pose.origin.x,0,pose.origin.z);actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
  var id:=-1;var seat:=false;var driver:=false;var moved:=0.;var stable:=true;var sign_ok:=false
  for n in 320:
   await physics_frame
   if u.car and is_instance_valid(u.car.body):
    if id==-1:id=u.car.body.get_instance_id()
    elif id!=u.car.body.get_instance_id():stable=false
    moved=maxf(moved,u.car.wheel_travel)
    seat=seat or (not u.riders.is_empty() and is_instance_valid(u.riders[0].seat))
    driver=driver or is_instance_valid(u.car.skin.driver)
    sign_ok=u.car.body.get_meta("next_rank","")==("Панҷ" if idx==4 else "Ёзғанд")
    if moved>8. and seat and driver:break
  print("LIVE TEN ",idx," id=",id," wheel=",moved," driver/rider/label=",driver,"/",seat,"/",sign_ok)
  check(id!=-1 and moved>5. and stable,"native physical "+u.phase+" advances, same body while followed")
  check(seat and driver and sign_ok,"named seated passenger and driver render separately; real direction label")
  check(svc.snapshot().live<=svc.NEAR_CAP,"far fleet remains data-only")
 game.return_to_menu();await ticks(8);quit(int(failures>0))
