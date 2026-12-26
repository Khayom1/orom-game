extends "res://qa/yozgand_world_physics_stress.gd"
func run()->void:
 root.size=Vector2i(1280,720)
 if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
 await process_frame;await process_frame
 game=current_scene
 var solo:=game.find_child("SoloButton",true,false) as Button
 var y:=game.find_child("SpawnYozgand",true,false) as Button
 if not check(solo!=null and y!=null,"stock Solo + Yozgand selection"):quit(2);return
 y.button_pressed=true;await process_frame;solo.pressed.emit()
 var deadline=Time.get_ticks_msec()+180000
 while Time.get_ticks_msec()<deadline:
  if is_instance_valid(game.session) and not game._loading and game.mount_stage=="ready":break
  await process_frame
 if not check(is_instance_valid(game.session) and not game._loading and game.mount_stage=="ready","stock Solo"):quit(1);return
 world=game.session.world;actor=game.session.visitor
 var road=world.find_child("RegionalRoadTraffic",true,false)
 var bus=world.find_child("SchoolMinibusService",true,false)
 var taxi=world.find_child("SchoolMarketTaxis",true,false)
 if not check(road!=null and bus!=null and taxi!=null,"production school dispatcher mounted with ten taxi controller"):quit(3);return
 # The clock remains the actual market clock. Starting a fresh test day
 # before route preparation means no fabricated mid-service passengers.
 road.clock.elapsed=185.-road.clock.START
 for n in 600:
  if bus.track!=null and bus.d!=null:break
  await physics_frame
 if not check(bus.track!=null and bus.d!=null,"actual route and household resident manager attached"):quit(3);return
 bus.set_physics_process(false);road.set_physics_process(false);taxi.set_physics_process(false)
 var local=road.get_node_or_null("LocalRoadTraffic");if local:local.set_physics_process(false)
 var far=Vector3(920.,0.,-820.)
 place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z))
 var seen:Array=[];var clock_start=185.
 # Recovery may legitimately have initialized the current day from the
 # stock 08:00 start. Complete it first; then simulate actual weekday.
 if bus.phase=="class_wait":
  for minute in range(480,1170):
   road.clock.elapsed=float(minute)-road.clock.START;bus.tick(1.,float(minute),far)
   if minute%25==0:await physics_frame
  print("RECOVERY ",bus.snapshot())
  clock_start=1440.+185.
  check(bus.phase=="idle","existing during-class session returns to home state")
 var moved:=0.;var home_moved:=false;var school_moved:=false;var return_moved:=false;var block_clear:=true;var block_tested:=false;var saw_seats:=false;var stable:=true;var physical_ids:Array=[]
 var last:Dictionary=bus.snapshot();var start=clock_start
 for step in range(0,1040):
  var now:float=start+float(step)
  road.clock.elapsed=now-road.clock.START
  bus.tick(1.,now,far)
  var snap:Dictionary=bus.snapshot()
  if snap.phase!=last.phase:
   print("BUS_STAGE ",now," ",snap);seen.append(snap.phase);last=snap
  # Native physical observation, without changing actual vehicle station.
  # Warm the vehicle with observer beside and facing away, then witness
  # continuous movement from the actual station with existing collision.
  if not home_moved and snap.phase=="outbound" or not return_moved and snap.phase=="inbound":
   # Materialize on a continuous off-camera approach, never create a
   # moving bus in an already watched rank. Only QA observer moves.
   var warm_seen:=false;var warm_bad:=false;var warm_id:=-1
   for offset in [218.,178.,138.,95.,58.,25.,12.]:
    var tr:Transform3D=bus.track.pose(bus.station+offset)
    var pos:Vector3=tr.origin+tr.basis.x*5.
    place(Vector3(pos.x,world.visit_floor_at(pos.x,pos.z)+.08,pos.z))
    var away:Vector3=pos-bus.track.point(bus.station)
    actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
    await ticks(25)
    if road._visible(bus.track.point(bus.station),bus.profile):
     actor.yaw+=PI;actor.pivot.rotation.y=actor.yaw;await ticks(18)
    var was_visible:bool=road._visible(bus.track.point(bus.station),bus.profile)
    var existed:=is_instance_valid(bus.car)
    bus._maybe_car(actor.global_position)
    if is_instance_valid(bus.car) and not existed:
     warm_seen=true;warm_bad=was_visible;warm_id=bus.car.body.get_instance_id()
     print("BUS_WARM ",snap.phase," offset=",offset," visible=",was_visible," id=",warm_id)
   check(warm_seen and not warm_bad,"native body warmed before visible "+String(snap.phase))
   var pose:Transform3D=bus.track.pose(bus.station)
   var near:=pose.origin+pose.basis.x*8.+pose.basis.z*9.
   place(Vector3(near.x,world.visit_floor_at(near.x,near.z)+.08,near.z));await ticks(35)
   var before:float=bus.station;var identity:=-1;var peak:=0
   # Temporary diagnostic road blocker on actual outbound lane. Do not
   # change bus position/velocity or disable its production sweep. Remove
   # the obstruction afterwards and observe ordinary movement resume.
   if snap.phase=="outbound" and is_instance_valid(bus.car):
    var wall:=StaticBody3D.new();wall.collision_layer=8
    var box:=BoxShape3D.new();box.size=Vector3(1.65,1.55,1.6)
    var shape:=CollisionShape3D.new();shape.shape=box;shape.position.y=.82;wall.add_child(shape);world.add_child(wall)
    wall.global_transform=bus.track.pose(bus.station+10.)
    await physics_frame
    var p0:float=bus.station
    for k in 360:
     await physics_frame;bus.tick(1./60.,now+float(k)/60.,actor.global_position)
     if is_instance_valid(bus.car):
      block_clear=block_clear and bus.car.clear_at(bus.car.body.global_transform)
     else:block_clear=false;break
    print("BUS_BLOCKER native delta=",bus.station-p0," speed=",bus.car.speed if is_instance_valid(bus.car) else -1.," clear=",block_clear)
    block_tested=true;wall.queue_free();await physics_frame;await physics_frame
   before=bus.station
   for frame in 900:
    await physics_frame;road.clock.elapsed=now+float(frame)/60.-road.clock.START
    bus.tick(1./60.,now+float(frame)/60.,actor.global_position)
    if is_instance_valid(bus.car):
     if identity==-1:identity=bus.car.body.get_instance_id()
     elif identity!=bus.car.body.get_instance_id():stable=false
     var live_seats:=0
     for id:String in bus.boarded:
      var r:RefCounted=bus.riders[id].r
      if is_instance_valid(r.seat):
       live_seats+=1
       if r.seat.get_parent()!=bus.car.body:stable=false
     peak=maxi(peak,live_seats)
     if bus.station-before>8. and peak>0:break
   print("NATIVE_MINIBUS ",snap.phase," station_advance=",bus.station-before," id=",identity," actual_seated=",peak)
   moved+=bus.station-before;saw_seats=saw_seats or peak>0
   if snap.phase=="outbound":home_moved=bus.station-before>8.
   else:return_moved=bus.station-before>8.
   physical_ids.append(identity)
   place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z));await ticks(12)
   if snap.phase=="outbound" and not home_moved or snap.phase=="inbound" and not return_moved:
    check(false,"observed school bus moves without teleport");break
  if now>start+800 and bus.phase=="idle":break
  if step%25==0:await physics_frame
 print("FINAL_BUS ",bus.snapshot()," phases=",seen," native metres=",moved)
 check(bus.actual_boardings>=18 and bus.school_arrivals==6 and bus.homecomings>=12 and bus.return_boarded>=12 and bus.late_riders==0,"six pupils actually board/drop/return in same service ledger")
 check(bus.dropped_before_bell==6,"morning drop-offs before class")
 check(bus.track.child_drop_station>bus.track.market and bus.child_drop_count>=6,"three southern pupils leave the same ride ledger at the southern stop on both runs")
 check(home_moved and return_moved and saw_seats and stable,"actual outbound and inbound physical chassis carry visible children")
 check(block_tested and block_clear and home_moved,"native bus respects actual swept obstruction and resumes after clearance")
 check(bus.phase=="idle" and bus.claimed.is_empty() and bus.boarded.is_empty(),"finished shift releases identities and no indefinite hold")
 game.return_to_menu();await ticks(8);quit(int(failures>0))
