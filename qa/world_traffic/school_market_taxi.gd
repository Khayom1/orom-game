extends "res://qa/yozgand_world_physics_stress.gd"
const Register=preload("res://game/yozgand/school_taxi_register.gd")
func mount_solo()->bool:
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 root.size=Vector2i(1280,720)
 var source:=load(String(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
 if source==null:printerr("MISSING_MAIN_SCENE");return false
 game=source.instantiate()
 root.add_child(game);current_scene=game
 for i in 8:await process_frame
 if not is_instance_valid(game):printerr("MAIN_NOT_VALID");return false
 var spawn_name:="SpawnYozgand"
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
func run()->void:
 if not check(await mount_solo(),"title to production Solo"):quit(1);return
 var service=world.find_child("SchoolMarketTaxis",true,false)
 if not check(is_instance_valid(service),"service mounted in normal game"):quit(1);return
 for i in 330:
  if service.units.size()==10:break
  await physics_frame
 if not check(service.units.size()==10,"ten inter-settlement taxis"):quit(1);return
 var bench=service.units[0].track;var second=service.units[1].track
 var eye:Vector3=bench.home_origin+Vector3(-5.,.25,14.)
 place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.08,eye.z))
 actor.yaw=PI;actor.pivot.rotation.y=PI
 print("SCHOOL_STAND ",bench.home_origin," / ",second.home_origin," market ",bench.market,": ",world.panj.to_local(bench.town_origin)," second ",world.panj.to_local(second.town_origin))
 check(bench.home_origin.distance_to(second.home_origin)>7.5,"waiting sedans have over three metres bumper spacing")
 check(bench.market>6200. and bench.limit_m>13000.,"outbound and return span actual district trunk")
 check(bench.pose(bench.limit_m).origin.distance_to(bench.home_origin)<.12,"continuous driveable return to same Yozgand stand")
 var groups=Register.manifest(service.d.rows,0);var union=groups[0]+groups[1]
 check(groups[0].size()==4 and groups[1].size()==1 and union.size()==5,"weekday fixed workers and pupils use only real scheduled names")
 var all_real:=true
 for id in union:all_real=all_real and service.d.rows.has(id) and not Register.Ownership.owns_car(id) and (Register.PURPOSES[id]!="school" or service.d.rows[id].school=="panj_town_existing")
 check(all_real,"real existing non-car-owning workers, buyers and genuine Panj pupils")
 # The default new game opens after the weekday workers have already boarded.
 # Locate a genuine upcoming shopper using the actual calendar and use the
 # same production offscreen time integration until she approaches the rank.
 var target_id:="p017_n01"
 var far:=Vector3(895.,0.,-795.)
 var target:Variant=null
 var full_watch:=OS.get_environment("TAXI_WATCH_FULL_DAY")=="1"
 var now:float=service.reg.clock.START+service.reg.clock.elapsed
 if not full_watch:
  service.set_physics_process(false)
  place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z))
  await ticks(8)
  for n in 600:
   service._update(.5,now,actor.global_position,n%2==0)
   now+=.5
   for e:Dictionary in service.offboard:
    if e.r.id==target_id and e.home and e.state=="to_rank" and e.r.position.slide(Vector3.UP).distance_to(eye.slide(Vector3.UP))<75.:
     target=e.r;break
   if target!=null:break
  if target==null:
   game.return_to_menu();await ticks(8);quit(1);return
  print("LIVE_APPROACH ",target.id," ",target.position," clock ",now)
  service.reg.clock.elapsed=now-service.reg.clock.START
  place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.08,eye.z))
  actor.yaw=PI;actor.pivot.rotation.y=PI
  service.set_physics_process(true)
 var spawned=[false,false];var phases:={};var occupied_departure:=false
 var ever_walked:=false;var arrived_door:=false;var real_seat:=false;var last_px:=Vector3.INF
 var motion_m:=0.;var occupied_car_id:=-1;var start_station:=-1.
 var max_step:=0.
 var prev_boardings:int=service.boardings
 for t in (9000 if full_watch else 6000):
  if t==120:Engine.time_scale=3.
  if target==null:
   for e:Dictionary in service.offboard:
    if e.r.id==target_id and e.home and e.state=="to_rank":target=e.r;break
  for u:Dictionary in service.units:
   if u.car and u.n<2:spawned[u.n]=true
   if u.car and u.phase=="stand":spawned[u.bay]=true
   phases[str(u.n)+u.phase]=true
   if target in u.riders and is_instance_valid(u.car) and is_instance_valid(u.car.body):
    if occupied_car_id<0:occupied_car_id=u.car.body.get_instance_id();start_station=u.s
    if occupied_car_id==u.car.body.get_instance_id():
     real_seat=real_seat or is_instance_valid(target.seat)
     if u.phase=="outbound" and u.s-start_station>9.:occupied_departure=true
  if target!=null and is_instance_valid(target.body):
   if last_px.is_finite():max_step=maxf(max_step,target.body.global_position.distance_to(last_px));motion_m+=target.body.global_position.distance_to(last_px)
   last_px=target.body.global_position
   ever_walked=ever_walked or target.body.distance_walked>4.
   arrived_door=arrived_door or target.at_door
  if target!=null and t%440==0:
   if target.arrived:
    for u:Dictionary in service.units:
     if u.phase=="stand" or u.phase=="inbound" and u.track.limit_m-u.s<200.:print("RANK ",u.n," bay=",u.bay," phase=",u.phase," remaining=",u.track.limit_m-u.s," car=",is_instance_valid(u.car)," mode=",u.car.mode if u.car else "data"," visible=",service.reg._visible(u.track.point(u.s)))
   print("OBSERVE ",t," clock=",service.reg.clock.now()," phase=",target.phase," position=",target.position," leg=",target.leg," arrived=",target.arrived," door=",target.at_door," body=",is_instance_valid(target.body)," boardings=",service.boardings," seat=",real_seat)
  if occupied_departure and real_seat:break
  await physics_frame
 check(target!=null and service.used_on.get(target_id,-1)==0,"actual household shopper approached rank according to calendar")
 check(spawned[0] and spawned[1],"both physical Yozgand bays streamed during observation")
 check(ever_walked and motion_m>4. and max_step<.5,"named NPC walked under native collision physics with bounded visible motion")
 check(arrived_door and service.boardings>prev_boardings,"real resident reached the actual curb and boarded")
 check(real_seat and occupied_departure,"same resident seated in actual moving taxi; departed beyond nine metres")
 print("SUMMARY full_watch=",full_watch," clock=",service.reg.clock.now()," boardings=",service.boardings," ",phases," ",spawned," walked_m=",motion_m," peak_step_m=",max_step," seat=",real_seat)
 Engine.time_scale=1.;game.return_to_menu();await ticks(12);quit(int(failures>0))
