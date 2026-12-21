extends "res://qa/yozgand_world_physics_stress.gd"
## Stock schedule spawns and drives. Stage a pedestrian, never an AI car.
func look_along(delta:Vector3)->void:
 actor.yaw=atan2(-delta.x,-delta.z);actor.pivot.rotation.y=actor.yaw
func stage(p:Vector3)->void:
 place(Vector3(p.x,world.visit_floor_at(p.x,p.z)+.08,p.z))
func run()->void:
 if not check(await mount_solo(),"stock title starts Solo"):quit(1);return
 var mgr=world.find_child("LocalRoadTraffic",true,false)
 if not check(is_instance_valid(mgr),"local manager present"):quit(1);return
 for _i in 1200:
  if mgr.registry.size()==mgr.PATHS.data.tracks.size():break
  await physics_frame
 var id:=-1;var minute:=0.;var start:=0.;var stage_point:=Vector3.ZERO;var tr:RefCounted
 for m in range(520,1120):
  for key:int in mgr.registry:
   var r:Dictionary=mgr.registry[key];var t:RefCounted=r.track
   if t.loop or r.zone!="village" or key%3==0:continue
   var s:float=mgr._virtual(key,m)
   if s<0 or t.limit_m-s<23. or t.limit_m-s>36.:continue
   var at:Vector3=t.point(s);var observer:Vector3=t.point(s-40.)
   if at.distance_to(observer)<34. or t.point(t.limit_m).distance_to(observer)>83.:continue
   var single:=true
   for other:int in mgr.registry:
    if key==other:continue
    var ot=mgr.registry[other].track
    for tm:float in [float(m),184.]:
     if tm<200. and other%3!=0:continue
     var os:float=mgr._virtual(other,tm)
     if os>=0. and ot.flat(os).distance_to(Vector2(observer.x,observer.z))<110.:single=false;break
    if not single:break
   if single:
    id=key;minute=m;start=s;stage_point=observer;tr=t;break
  if id>=0:break
 if not check(id>=0,"unforced scheduled trip approaching a dead end"):quit(1);return
 mgr.clock.elapsed=182.-mgr.clock.START;stage(stage_point);look_along(stage_point-tr.point(start));await ticks(70)
 mgr.clock.elapsed=minute-mgr.clock.START
 for _i in 160:
  await physics_frame
  if mgr.live.has(id):break
 if not check(mgr.live.has(id),"native off-camera scheduled car mounts"):quit(1);return
 var car:RefCounted=mgr.live[id];var physical:int=car.body.get_instance_id()
 for _i in 2400:
  await physics_frame
  if car.hold_time>=15.:break
 if not check(car.hold_time>=15. and car.mode==&"terminal" and car.speed<.05,"native car completes lane then dwells at rest"):quit(1);return
 var end:Vector3=car.body.global_position
 check(mgr.live.has(id) and car.body.get_instance_id()==physical and not mgr.parent_road._visible(end),"near, out of view, same car still parked after dwell")
 var away:Vector3=end+(stage_point-end).normalized()*115.
 stage(away);look_along(end-away);await ticks(90)
 check(mgr.live.has(id) and mgr.parent_road._visible(end),"beyond 88 m but observed: same parked car remains")
 look_along(away-end);await ticks(84)
 check(not mgr.live.has(id) and mgr.registry.has(id),"unseen and distant completed trip frees slot; logical identity retained")
 print("LOCAL_TERMINAL ",id," terminal_dwell_s=",car.hold_time," observed_distance_m=",away.distance_to(end)," ",checks-failures,"/",checks)
 tr=null;car=null
 game.return_to_menu();await ticks(12);quit(int(failures>0))
