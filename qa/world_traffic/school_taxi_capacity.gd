extends "res://qa/yozgand_world_physics_stress.gd"
func run()->void:
 if not check(await mount_solo(),"stock Title to Solo"):quit(1);return
 var svc=world.find_child("SchoolMarketTaxis",true,false)
 for n in 380:
  if svc.units.size()==10:break
  await physics_frame
 var far:=Vector3(875.,0.,-810.);place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z))
 var target:Dictionary={};var now:=480.
 # Do not inject a person, set a seat number, change a departure or move a
 # car: advance the normal offscreen schedule until a real full cab exists.
 for n in 1300:
  svc._update(.5,now,far,n%2==0);now+=.5
  for u in svc.units:
   if u.riders.size()==4:target=u;break
  if not target.is_empty():break
 if not check(not target.is_empty(),"four people selected by normal board/overflow policy"):quit(1);return
 svc.reg.clock.elapsed=now-svc.reg.clock.START
 var t:Transform3D=target.track.pose(target.s);var q:=t.origin+t.basis.x*5.+t.basis.z*6.
 place(Vector3(q.x,world.visit_floor_at(q.x,q.z)+.08,q.z))
 var away:=Vector3(q.x-t.origin.x,0,q.z-t.origin.z);actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
 var seats:Dictionary={};var ids:Dictionary={};var driver_id:="";var m:=0.
 for i in 360:
  await physics_frame
  if not target.car or not target.car.skin.driver:continue
  seats.clear();ids.clear();driver_id=String(target.car.skin.driver.get_meta("actor_id",""))
  for r in target.riders:
   if is_instance_valid(r.seat):
    seats[r.seat.position]=true;ids[String(r.seat.get_meta("seated_resident",""))]=true
  m=target.car.wheel_travel
  if seats.size()==4:break
 print("FIVE_SEATER n=",target.n," driver=",driver_id," passenger_identities=",ids," places=",seats)
 check(seats.size()==4 and ids.size()==4 and not ids.has(driver_id) and not driver_id.is_empty(),"five distinct genuinely rendered occupants and four distinct passenger positions")
 game.return_to_menu();await ticks(8);quit(int(failures>0))
