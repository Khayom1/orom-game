extends "res://qa/yozgand_world_physics_stress.gd"
## Stock Title -> Solo, actual authored tracks/roster/service. The long
## offscreen simulation reuses the production game-minute dt and normal
## virtual stream policy; live rank steps use actual native collision bodies.
var svc:Node
var now:float
var far:=Vector3(895,0,-795)
var baseline:=false
var moved:Array=[]
var max_idle:=0.
var max_stand_home:=0
var max_stand_town:=0
var all_unique:=true
var progress:=Dictionary()
var seen_departures:=0
var directions:Dictionary={}
var native:Dictionary={}
func count_states():
 var current:Dictionary=svc.snapshot();max_stand_home=maxi(max_stand_home,current.stand);max_stand_town=maxi(max_stand_town,current.panj_stand)
 var ids:Dictionary={};var people:Dictionary={};var bays:Dictionary={}
 for u:Dictionary in svc.units:
  if ids.has(u.n):all_unique=false
  ids[u.n]=true
  if u.phase in ["stand","panj_stand"]:
   var k:=Vector2i(int(u.bay),int(u.phase=="panj_stand"))
   if bays.has(k):all_unique=false
   bays[k]=true
  var seats:Dictionary={}
  for r in u.riders:
   if people.has(r.id) or seats.has(r.slot) or r.slot<0 or r.slot>=4:all_unique=false
   people[r.id]=true;seats[r.slot]=true
  if u.riders.size()>4:all_unique=false
  if not progress.has(u.n):progress[u.n]=0.
 if ids.size()!=10:all_unique=false
func live_departure(u:Dictionary,home:bool)->void:
 # Do not inject a trip or force a seat/phase. This is a normally dispatched
 # vehicle paused on the first scan after its real timetable chose to leave.
 var at:Transform3D=u.track.pose(u.s)
 var eye:=at.origin+at.basis.x*8.+at.basis.z*7.
 place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.08,eye.z))
 var away:Vector3=eye-at.origin;actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
 for turn in 360:
  if u.car:break
  await physics_frame
  if turn%12==0:svc._car(u,actor.global_position)
 if not u.car:
  native["home" if home else "panj"]={"mounted":false,"s":u.s};place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z));await ticks(5);return
 var start:float=u.s;var first:int=u.car.body.get_instance_id();var max_step:=0.;var before:Vector3=u.car.body.global_position
 var collision_ok:=true;var max_speed:=0.;var moved_m:=0.;var wheel0:float=u.car.wheel_travel;var original_phase:String=u.phase
 # Ordinary 60 Hz native real vehicle control; unchanged stock collision
 # sweep, support, wheel animation and speed curve.
 for step in 600:
  await physics_frame
  var old:Vector3=u.car.body.global_position
  svc._run(u,1./60.,now,actor.global_position,step%14==0)
  if not u.car:collision_ok=false;break
  var cur:Vector3=u.car.body.global_position
  max_step=maxf(max_step,cur.distance_to(old));moved_m+=cur.distance_to(old);max_speed=maxf(max_speed,u.car.speed)
  if u.car.body.get_instance_id()!=first:collision_ok=false;break
  if u.s-start>12.:break
 native["home" if home else "panj"]={"mounted":true,"delta_m":u.s-start,"wheel_m":u.car.wheel_travel-wheel0,"peak_step_m":max_step,"speed_mps":max_speed,"same_body":collision_ok,"mode":str(u.car.mode),"phase":original_phase}
 place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z));await ticks(5)
 svc._car(u,actor.global_position)
func legacy_local_probe()->Dictionary:
 # These are separate local routes, not any of the ten regional IDs.
 var manager:Node=world.get_node_or_null("PanjMarketTaxi")
 var west:Node=manager.get_node_or_null("WestSharedTaxi")
 var day:=floori(now/1440.)+1
 var report:Dictionary={}
 var city_stop:Vector3=manager._pose(manager.second_stop).origin
 var city_gap:=INF
 for tr in svc.tracks:city_gap=minf(city_gap,city_stop.distance_to(tr.town_origin))
 manager.clock.elapsed=float(day*1440+514-manager.clock.START)
 var eye:Vector3=world.panj.to_global(Vector3(9.,.1,-52.))
 place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.08,eye.z))
 for i in 650:
  if is_instance_valid(manager.body):break
  await physics_frame
 var city_m:=0.
 if is_instance_valid(manager.body):
  var s0:float=manager.wheel_travel
  for i in 650:
   await physics_frame
   if not is_instance_valid(manager.body):break
   city_m=manager.wheel_travel-s0
   if city_m>4.:break
 report["panj_local"]={"stop_distance_to_intertown_bays_m":city_gap,"wheel_m":city_m}
 var hub:=Vector3(-246.4,0,114.95)
 manager.clock.elapsed=float((day+1)*1440+397-manager.clock.START)
 place(Vector3(hub.x+9.,world.visit_floor_at(hub.x+9.,hub.z)+.08,hub.z))
 for i in 650:
  if is_instance_valid(west.car):break
  await physics_frame
 var west_m:=0.;var west_gap:=INF
 if west.mapped:
  var station:Vector3=west._pose(west.mapped.origin).origin
  for tr in svc.tracks:west_gap=minf(west_gap,station.distance_to(tr.home_origin))
 if is_instance_valid(west.car):
  var from:float=west.car.station
  for i in 650:
   await physics_frame
   if not is_instance_valid(west.car):break
   west_m=west.car.station-from
   if west_m>4.:break
 report["west_local"]={"stop_distance_to_intertown_bays_m":west_gap,"station_moved":west_m}
 return report
func mount_solo()->bool:
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 root.size=Vector2i(1280,720)
 var source:=load(String(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
 if source==null:printerr("MISSING_MAIN_SCENE");return false
 game=source.instantiate()
 root.add_child(game);current_scene=game
 for i in 8:await process_frame
 if not is_instance_valid(game):printerr("MAIN_NOT_VALID");return false
 var spawn_name:="SpawnYozgand" if OS.get_environment("TAXI_SPAWN")=="yozgand" else "SpawnPanj"
 for key in [spawn_name,"SoloButton"]:
  var b:=game.find_child(key,true,false) as Button
  if not is_instance_valid(b) or not b.is_visible_in_tree():
   printerr("MISSING_TITLE_CONTROL ",key);return false
  for down:bool in [true,false]:
   var e:=InputEventScreenTouch.new();e.index=0;e.position=b.get_global_rect().get_center();e.pressed=down
   Input.parse_input_event(e);Input.flush_buffered_events()
   await process_frame;await process_frame
 for i in 9000:
  await process_frame
  if mounted():break
  if i%500==0:print("TAXI_MOUNT ",i," ",game.mount_stage," ",game._loading)
  if not game._loading and not mounted():break
 if not mounted():
  printerr("TAXI_MOUNT_UNREADY ",game.mount_stage," ",game.last_spawn_preparation)
  return false
 world=game.session.world;actor=game.session.visitor
 return is_instance_valid(world) and is_instance_valid(actor) and game.session.lan_role.is_empty()
func audit_town_paths()->Dictionary:
 var out:Dictionary={"samples":0,"invalid_ground":0,"static_contacts":0,"issues":[]}
 var query:=PhysicsShapeQueryParameters3D.new();query.collision_mask=1|2|16;query.shape=svc.d._shape
 for bay in 2:
  var u:Dictionary={"track":svc.tracks[bay]}
  var town:Node3D=svc.reg.world.panj
  for slot in 4:
   for purpose in ["shopping","school","pharmacy"]:
    var points:PackedVector3Array=svc._town_path(u,slot,purpose)
    if slot==0:print("CURB_PATH ",bay," ",purpose," ",Array(points).map(func(p):return town.to_local(p)))
    for i in range(1,points.size()):
     var n:=maxi(1,ceili(points[i].slide(Vector3.UP).distance_to(points[i-1].slide(Vector3.UP))/.25))
     for j in range(1,n+1):
      var raw:=points[i-1].lerp(points[i],float(j)/n)
      var q:Vector3=svc.d.foot(raw,false);out.samples+=1
      if not q.is_finite():
       out.invalid_ground+=1
       if out.issues.size()<40:out.issues.append([bay,slot,purpose,town.to_local(raw),"ground"])
       continue
      query.transform.origin=q+Vector3.UP*.908
      var hit:Array=svc.d.get_world_3d().direct_space_state.intersect_shape(query,1)
      if not hit.is_empty():
       out.static_contacts+=1
       if out.issues.size()<40:out.issues.append([bay,slot,purpose,town.to_local(q),String(hit[0].collider.name)])
 print("TAXI_TOWN_PATH_AUDIT ",JSON.stringify(out))
 if out.static_contacts>0 or out.invalid_ground>0:solve_west_paths(query)
 check(out.static_contacts==0 and out.invalid_ground==0,"every corrected queue and return route has actual resident-capsule support/clearance")
 return out
func static_open(town:Node3D,p:Vector2,query:PhysicsShapeQueryParameters3D)->bool:
 var q:Vector3=svc.d.foot(town.to_global(Vector3(p.x,0.,p.y)),false)
 if not q.is_finite():return false
 query.transform.origin=q+Vector3.UP*.908
 return svc.d.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()
func static_segment(town:Node3D,a:Vector2,b:Vector2,query:PhysicsShapeQueryParameters3D)->bool:
 var n:=maxi(1,ceili(a.distance_to(b)/.18))
 for i in range(n+1):
  if not static_open(town,a.lerp(b,float(i)/n),query):return false
 return true
func solve_west_paths(query:PhysicsShapeQueryParameters3D)->void:
 var town:Node3D=svc.reg.world.panj
 var base:=Vector2(-24.,-63.);var interval:=.25
 var g:=AStarGrid2D.new();g.region=Rect2i(0,0,41,157);g.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES;g.update()
 query.collision_mask=1
 for z in g.region.size.y:
  for x in g.region.size.x:
   var c:=Vector2i(x,z);var p:=base+Vector2(c)*interval
   var valid:=p.x<=(-15.75 if p.y>-42. else -14.0) and static_open(town,p,query)
   g.set_point_solid(c,not valid)
 var pairs:Array=[];var target:=Vector2(-21.9,-42.)
 for bay in 2:
  for slot in 4:
   var q:Vector3=town.to_local(svc._curb({"track":svc.tracks[bay]},false,slot))
   pairs.append([Vector2(q.x,q.z),target,"bay%d-slot%d"%[bay,slot]])
 pairs.append([target,Vector2(-16.5,-61.),"pharmacy"])
 for row:Array in pairs:
  var a:Vector2=row[0];var b:Vector2=row[1]
  var start:=Vector2i((a-base)/interval+Vector2(.5,.5));var end:=Vector2i((b-base)/interval+Vector2(.5,.5))
  var raw:=g.get_id_path(start,end)
  if raw.is_empty():print("WEST_PATH_FAILED ",row);continue
  var points:Array[Vector2]=[a]
  for c:Vector2i in raw:points.append(base+Vector2(c)*interval)
  points.append(b)
  var sparse:Array[Vector2]=[a];var j:=0;var valid:=true
  while j<points.size()-1:
   var best:=-1
   for k in range(points.size()-1,j,-1):
    if static_segment(town,points[j],points[k],query):best=k;break
   if best<0:valid=false;break
   sparse.append(points[best]);j=best
  print("WEST_PATH ",row[2]," ",valid," ",sparse)

func run():
 baseline=OS.get_environment("TAXI_BASELINE")=="1"
 if not check(await mount_solo(),"stock title actual Solo"):quit(1);return
 svc=world.find_child("SchoolMarketTaxis",true,false)
 if OS.get_environment("TAXI_STARTUP_ONLY")=="1":
  var receipt:Dictionary=game.last_spawn_preparation.duplicate(true)
  var opened_at_reveal:bool=is_instance_valid(svc) and svc.ranks_ready and svc.units.size()==10
  check(opened_at_reveal,"all logical taxi ranks ready at initial title reveal")
  check(int(receipt.get("final_pending",{}).get("traffic",-1))==0 and String(receipt.get("error","" )).is_empty() and int(receipt.get("elapsed_ms",180001))<=180000,"bounded prewarm fence finished normally")
  print("TAXI_STARTUP_RECEIPT ",JSON.stringify({"spawn":OS.get_environment("TAXI_SPAWN"),"ranks_ready":opened_at_reveal,"fence":receipt}))
  game.return_to_menu();await ticks(8);print("TAXI_NATIVE_FINAL ",checks-failures,"/",checks);quit(int(failures>0));return
 for n in 600:
  if svc.units.size()==10:break
  await physics_frame
 if not check(svc.units.size()==10,"actual persistent fleet initialized"):quit(1);return
 var opened:Dictionary=svc.snapshot()
 check(opened.stand==2 and opened.panj_stand==2 and opened.outbound==3 and opened.inbound==3,"two real bay slots and six circulating identities at open")
 var route_report:Dictionary={}
 if OS.get_environment("TAXI_SPAWN")!="yozgand":
  route_report=audit_town_paths()
 var before:={}
 for u:Dictionary in svc.units:before[u.n]=[u.phase,u.s]
 svc.set_physics_process(false)
 place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z))
 await ticks(6)
 now=float(svc.reg.clock.START)+svc.reg.clock.elapsed
 var initial_time:=now
 var recent:=0.;var dispatch_by_side:Dictionary={"home":0,"panj":0}
 var rolls:=0;var samples:=0;var max_station_jump:=0.
 # The active-day flow metric excludes the explicitly closed night shift.
 for n in range(maxi(1,ceili((1150.-initial_time)/.5))):
  var prev:Dictionary={}
  for u:Dictionary in svc.units:prev[u.n]=[u.phase,u.s]
  svc._update(.5,now,actor.global_position,n%2==0);now+=.5
  var moving:=0
  for u:Dictionary in svc.units:
   var old:Array=prev[u.n]
   if old[0] in ["stand","panj_stand"] and u.phase in ["outbound","inbound"]:
    var home:bool=old[0]=="stand"
    var key:="home" if home else "panj"
    dispatch_by_side[key]+=1
    if not baseline and not native.has(key):
     await live_departure(u,home)
   if old[0]==u.phase and u.phase in ["outbound","inbound"]:
    var delta:float=u.s-float(old[1])
    if delta>.025:moving+=1;progress[u.n]=float(progress.get(u.n,0.))+delta
    if delta<-.001:all_unique=false
    max_station_jump=maxf(max_station_jump,delta)
  if moving>=1:recent=0.
  else:recent+=.5
  max_idle=maxf(max_idle,recent)
  if n%8==0:
   samples+=1;if moving>=4:rolls+=1
  count_states()
  if n%480==0:print("TAXI_NATIVE_FLOW minute=",now," moved=",moving," dispatch=",svc.dispatches," arrivals=",svc.arrivals," board=",svc.boardings," homecomings=",svc.homecomings)
 var local_report:Dictionary={}
 if not baseline:local_report=await legacy_local_probe()
 var final:Dictionary=svc.snapshot();var report:Dictionary={"baseline":baseline,"clock_minutes":now-initial_time,"dispatches":svc.dispatches,"arrivals":svc.arrivals,"boardings":svc.boardings,"homecomings":svc.homecomings,"directions":dispatch_by_side,"maximum_fully_idle_game_minutes":max_idle,"max_home_bays":max_stand_home,"max_panj_bays":max_stand_town,"identities_and_slots_unique":all_unique,"moving_four_plus_samples":rolls,"sample_count":samples,"native":native,"progress":progress,"opened":opened,"final":final,"max_offscreen_station_step":max_station_jump,"legacy_local":local_report,"town_paths":route_report}
 print("TAXI_SCHEDULE_RECEIPT ",JSON.stringify(report))
 var out:=OS.get_environment("TAXI_RESULT")
 if not out.is_empty():
  var f:=FileAccess.open(out,FileAccess.WRITE);f.store_string(JSON.stringify(report));f.close()
 if not baseline:
  check(all_unique and max_stand_home<=2 and max_stand_town<=2,"stable 10 identities, actual bays and seats never overlap")
  check(dispatch_by_side.home>=3 and dispatch_by_side.panj>=3 and svc.arrivals>=8,"independent repeated dispatches and arrivals both directions")
  check(max_idle<85. and rolls>samples/3,"no permanent all-service idle through day")
  check(svc.boardings>=4 and svc.homecomings>=1,"existing real passengers boarded and handed back home")
  check(local_report.get("panj_local",{}).get("stop_distance_to_intertown_bays_m",0.)>2.2 and local_report.get("panj_local",{}).get("wheel_m",0.)>2.,"separate Panj local taxi does not share bay and actually moves")
  check(local_report.get("west_local",{}).get("stop_distance_to_intertown_bays_m",0.)>8. and local_report.get("west_local",{}).get("station_moved",0.)>2.,"separate western local taxi moves, far from intertown rank")
  for key:String in ["home","panj"]:
   var result:Dictionary=native.get(key,{})
   check(result.get("mounted",false) and result.get("delta_m",0.)>4. and result.get("same_body",false) and result.get("peak_step_m",99.)<.25,"actual native collision-body departure and bounded wheel movement "+key)
 # Close via the same controller only after real evening errands return.
 # Do not discard assigned riders to make the assertion pass.
 place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z));await ticks(5)
 for i in 880:
  if not svc.ranks_ready:break
  svc._update(.5,now,actor.global_position,i%2==0);now+=.5
 check(not svc.ranks_ready and svc.units.is_empty() and svc.owned_claims.is_empty() and svc.offboard.is_empty() and svc.assigned.is_empty(),"actual evening return journeys finish before offscreen shift closes")
 var dawn:float=(floorf(now/1440.)+1.)*1440.+340. if fposmod(now,1440.)>=340. else floorf(now/1440.)*1440.+340.
 svc._open(dawn)
 check(svc.ranks_ready and svc.units.size()==10,"actual ten taxi identities return at next dawn")
 svc.set_physics_process(true)
 game.return_to_menu();await ticks(8)
 print("TAXI_NATIVE_FINAL ",checks-failures,"/",checks)
 quit(int(failures>0))
