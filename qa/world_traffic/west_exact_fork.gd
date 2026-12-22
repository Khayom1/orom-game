extends "res://qa/yozgand_world_physics_stress.gd"
## Photo area localized by the north-up minimap (roads confirmed at .63 px/m).
## Actors start on the centerlines of the actual two runtime routes; no fixture
## writes to either AI body, acceleration, steering or station after placement.
const Taxi=preload("res://game/yozgand/panj_service_car.gd")
const LocalCar=preload("res://game/yozgand/regional_traffic_car.gd")
const Times=preload("res://game/yozgand/regional_traffic_day.gd")
const FORK:=Vector2(-422.76,209.25)
const STAMP:=1305.
func run()->void:
 if not check(await mount_solo(),"stock title to Solo"):quit(1);return
 var reg:Node=world.find_child("RegionalRoadTraffic",true,false)
 var local:Node=world.find_child("LocalRoadTraffic",true,false)
 var west:Node=world.find_child("WestSharedTaxi",true,false)
 reg.clock.elapsed=215.-reg.clock.START
 place(Vector3(-247.,world.height_local(-247.,115.)+.07,115.))
 await ticks(230)
 if not check(is_instance_valid(west.mapped) and local.routes_ready(),"native western mapped bus and local tracks"):quit(1);return
 var phase:float=3.8
 var trial:int=1000010
 var blue:bool="--parked" in OS.get_cmdline_user_args()
 var blocked:bool="--expect-stock" in OS.get_cmdline_user_args()
 for arg:String in OS.get_cmdline_user_args():
  if arg.begins_with("--spacing="):phase=float(arg.trim_prefix("--spacing="))
 var anchor:=Vector3(FORK.x,world.visit_floor_at(FORK.x,FORK.y)+.106,FORK.y)
 var west_s:float=fposmod(west.mapped.road.get_closest_offset(anchor)-west.mapped.origin,west.mapped.stops.length)-phase
 var local_s:float=334.9486-phase
 var track:RefCounted=local.registry[trial].track
 reg.set_physics_process(false);local.set_physics_process(false);west.set_physics_process(false)
 for id:int in local.live.keys():local._release(id)
 for id:int in reg.live.keys():reg._drop(id,false)
 if west.car:west._release()
 reg.clock.elapsed=STAMP-reg.clock.START
 var photo:Vector3=anchor+track.pose(local_s).basis.x*-5.2
 photo.y=world.visit_floor_at(photo.x,photo.z)+.075
 place(photo)
 actor.yaw=atan2(photo.x-anchor.x,photo.z-anchor.z)
 actor.pivot.rotation.y=actor.yaw
 await ticks(35)
 var taxi:=Taxi.new()
 if not check(taxi.start(west,&"western_shared_taxi",Vector2i(1120,0),west.mapped.stops,west.mapped.crossing_offsets,true),"original real West taxi on native path"):quit(1);return
 west.car=taxi;taxi.station=west_s;taxi._dwell=0.;taxi.body.global_transform=taxi.pose(taxi.station)
 var driver:=LocalCar.new()
 var spec:Dictionary=Times.PRESETS[posmod(trial,Times.PRESETS.size())].duplicate()
 spec.driver_id="local_commuter_"+str(trial)
 var row:Dictionary={"id":trial,"direction":0,"station":local_s,"depart":1120}
 if not check(driver.mount(local,row,track,spec),"same real local commuter on its native path"):quit(1);return
 local.live[trial]=driver
 var owned:RigidBody3D=game.session.fleet.cars[0]
 if blue:
  var at:Vector3=photo+track.pose(local_s).basis.z*4.1
  var ex:Array[RID]=[actor.get_rid(),owned.get_rid()]
  var g:Dictionary=game.session.fleet._ground(Vector2(at.x,at.z),ex)
  if g.is_empty():quit(3);return
  var b:Basis=track.pose(local_s).basis
  owned.freeze=true;owned.global_transform=Transform3D(b,g.position-b*owned.get_visual_datum_local_m()+Vector3.UP*.016)
 var owned_start:=owned.global_position
 var same_ids:=Vector2i(driver.body.get_instance_id(),taxi.body.get_instance_id())
 var minimum:=99.;var maximum:=0.;var reverse_m:=0.;var waiting:=0;var pen:=0;var phase_list:Dictionary={}
 var passed:=false;var count:=0;var taxi_idling:=0;var clear_ticks:=0;var lost:=0
 var last1:=driver.body.global_position;var last2:=taxi.body.global_position
 var fixed:bool="pull_aside" in reg and reg.pull_aside!=null
 for i in 2580:
  driver.tick(1./60.);taxi.tick(1./60.);await physics_frame
  if not is_instance_valid(driver.body) or not is_instance_valid(taxi.body):lost+=1;break
  var a:=driver.body.global_transform;var b:=taxi.body.global_transform
  var d:Vector3=b.origin-a.origin
  minimum=minf(minimum,d.length())
  maximum=maxf(maximum,maxf(a.origin.distance_to(last1),b.origin.distance_to(last2)))
  reverse_m+=maxf(0.,(a.origin-last1).dot(a.basis.z));last1=a.origin;last2=b.origin
  waiting+=int(driver.mode==&"yielding" and taxi.speed<.06 and driver.speed<.06)
  taxi_idling+=int(taxi.speed<.06)
  phase_list[str(driver.mode)]=int(phase_list.get(str(driver.mode),0))+1
  if not driver.clear_at(a):pen+=1
  if fixed and driver.mode in [&"pulling_aside",&"waiting_to_pass",&"rejoining_lane"] and reg.pull_aside._support(a,driver):clear_ticks+=1
  if driver.mode==&"waiting_to_pass" and a.basis.z.dot(d)>5.2:passed=true
  count+=1
 var completed:int=reg.pull_aside.completed if fixed else 0
 var starts:int=reg.pull_aside.started if fixed else 0
 var attempts:int=reg.pull_aside.attempts if fixed else 0
 print("PHOTO_FORK ",JSON.stringify({"stock":blocked,"parked":blue,"stamp":STAMP,"spacing":phase,"local":driver.s-local_s,"taxi":taxi.station-west_s,"minimum":minimum,"max":maximum,"reverse":reverse_m,"yield_frames":waiting,"no_speed_frames_taxi":taxi_idling,"phases":phase_list,"crossing":passed,"attempts":attempts,"starts":starts,"completed":completed,"lost":lost,"collision":pen,"supported_pullout_ticks":clear_ticks,"parked_car_motion":owned_start.distance_to(owned.global_position),"ticks":count}))
 check(lost==0 and Vector2i(driver.body.get_instance_id(),taxi.body.get_instance_id())==same_ids and pen==0 and maximum<.16 and owned_start.distance_to(owned.global_position)<.03,"same actors and untouched parking; no warping or ghosting")
 if blocked:
  check(waiting>1500 and reverse_m<.05 and not passed,"stock reproduces stuck on the exact screenshot fork")
 else:
  check(completed==1 and passed and reverse_m>4. and driver.s>local_s+12. and taxi.station>west_s+15.,"safe verged yield, pass and both continue at screenshot fork")
 game.return_to_menu();await ticks(9);quit(int(failures>0))
