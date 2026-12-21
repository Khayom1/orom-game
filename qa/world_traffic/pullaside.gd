extends "res://qa/yozgand_world_physics_stress.gd"
## Controlled meeting uses actual West taxi and local traffic car classes on
## the West taxi route. Initial lane pinch stages an in-game obstruction;
## thereafter no fixture moves either body or commands steering/acceleration.
const Civilian=preload("res://game/yozgand/regional_traffic_car.gd")
const Taxi=preload("res://game/yozgand/panj_service_car.gd")
const Times=preload("res://game/yozgand/regional_traffic_day.gd")
const Table=preload("res://game/yozgand/panj_service_timetable.gd")
const Local=preload("res://game/yozgand/local_traffic_track.gd")
var west:Node
var regional:Node
var local:Node
var car:RefCounted
var taxi:RefCounted
var blockers:Array[StaticBody3D]=[]
func make_lane(mid:Transform3D,offset:float)->RefCounted:
 # Reverse the guide's exact sampled West motor road, replacing just the
 # 16 m test pinch with an offset on the same physical driveable road.
 var path:Array=[]
 var station:float=west.mapped.road.get_closest_offset(mid.origin)
 for i in range(43,-46,-1):
  var p:Transform3D=west._pose(station+i)
  var right:Vector3=-p.basis.x
  # Shift the opposing car toward clashing wheel tracks, as when a driver
  # enters a narrow part while passing parked traffic.
  var v:Vector3=p.origin+right*offset
  path.append([v.x,v.z])
 var tr:=Local.new();tr.setup(world,{"points":path,"loop":false,"zone":"village"})
 return tr
func choose()->Dictionary:
 # Straight existing 7.2 m route span alongside the West taxi circuit.
 var hub:=Vector3(-246.4,0.,114.95)
 hub.y=world.height_local(hub.x,hub.z)+.10
 var station:float=west.mapped.road.get_closest_offset(hub)
 return {"station":station+49.,"middle":west._pose(station+49.)}
func test_block(pose:Transform3D)->void:
 var body:=StaticBody3D.new()
 var col:=CollisionShape3D.new();var shape:=BoxShape3D.new()
 shape.size=Vector3(.50,1.,3.);col.shape=shape;body.add_child(col);world.add_child(body)
 body.global_transform=Transform3D(pose.basis,pose*Vector3(.75,.66,0));blockers.append(body)
func run()->void:
 if not check(await mount_solo(),"ordinary title/Tap Solo loads the actual world"):quit(1);return
 regional=world.find_child("RegionalRoadTraffic",true,false)
 local=world.find_child("LocalRoadTraffic",true,false)
 west=world.find_child("WestSharedTaxi",true,false)
 var quiet:=215.
 regional.clock.elapsed=quiet-regional.clock.START
 place(Vector3(-247.,world.height_local(-247.,115.)+.07,115.));await ticks(230)
 if not check(is_instance_valid(west.mapped) and local.routes_ready(),"mapped West transit and local strip registry ready"):quit(1);return
 local.set_physics_process(false);regional.set_physics_process(false);west.set_physics_process(false)
 var spec:Dictionary=choose();var middle:Transform3D=spec.middle
 var mode_blocked:bool="--closed-bay" in OS.get_cmdline_user_args()
 place(middle*Vector3(7.8,.10,0.));await ticks(75)
 for id in local.live.keys():local._release(id)
 for id in regional.live.keys():regional._drop(id,false)
 if is_instance_valid(west.car):west._release()
 # Give only start positions; then both stock tick methods determine every
 # transform thereafter. Avoid the route's scheduled dwell in this test leg.
 var ts:float=fposmod(float(spec.station)-west.mapped.stops.origin-6.,west.mapped.stops.length)
 var clean_plan:Dictionary=west.mapped.stops.duplicate(true)
 clean_plan.stops=[{"offset":ts+95.,"key":&"fixture_untouched_due","dwell":8.}]
 var drive:=Taxi.new()
 if not check(drive.start(west,&"western_shared_taxi",Vector2i(631,0),clean_plan,west.mapped.crossing_offsets,true),"real West community taxi and physical hull admitted"):quit(1);return
 west.car=drive;taxi=drive
 taxi.station=ts;taxi._dwell=0.;taxi.body.global_transform=taxi.pose(ts)
 var tr:=make_lane(middle,-.20)
 var row:={"id":1000611,"direction":0,"station":38.,"depart":630}
 var civil:=Civilian.new()
 if not check(civil.mount(local,row,tr,Times.PRESETS[1].duplicate()),"real local sedan and physical hull admitted on mapped road"):quit(1);return
 car=civil;local.live[row.id]=car
 if mode_blocked:
  # Place a parked-roadside obstruction along the entire recovery shoulder,
  # without touching either starting body.
  for d in range(-2,17,3):
   var pose:Transform3D=car.at(car.s-d)
   pose.origin+=pose.basis.x*1.80
   test_block(pose)
  await ticks(2)
 var car_id:int=car.body.get_instance_id();var taxi_id:int=taxi.body.get_instance_id()
 var car_start:float=car.s;var taxi_start:float=taxi.station
 var last_car:Vector3=car.body.global_position;var last_taxi:Vector3=taxi.body.global_position
 var max_step:=0.;var bay:=false;var backwards:=0.;var settled:=false;var clips:=0
 var clear_per_frame:=0;var pose_has_support:=0;var last_moves:=[]
 for i in 2520:
  car.tick(1./60.);taxi.tick(1./60.);await physics_frame
  var a:Transform3D=car.body.global_transform;var b:Transform3D=taxi.body.global_transform
  var ca:=a.origin.distance_to(last_car);var cb:=b.origin.distance_to(last_taxi)
  max_step=maxf(max_step,maxf(ca,cb))
  backwards+=maxf(0.,(a.origin-last_car).dot(a.basis.z));last_car=a.origin;last_taxi=b.origin
  if car.mode==&"waiting_to_pass":bay=true
  if car.mode==&"yielding" and taxi.mode==&"yielding" and car.speed<.05 and taxi.speed<.05:settled=true
  if not car.clear_at(a):clips+=1
  if regional.pull_aside._support(a,car):pose_has_support+=1
  clear_per_frame+=1
  if i==180 or i==600 or i==1200 or i==1800:
   last_moves.append([i,car.mode,taxi.mode,car.s,taxi.station,car.speed,taxi.speed,regional.pull_aside.attempts,str(car.body.global_position),str(taxi.body.global_position)])
  if bay and regional.pull_aside.completed>=1 and car.s>car_start+5. and taxi.station>taxi_start+26.:break
 print("PULLASIDE_REPLAY ",{"closed":mode_blocked,"stats":last_moves,"car_m":car.s-car_start,"taxi_m":taxi.station-taxi_start,"reverse_m":backwards,"stopped":settled,"bay":bay,"completed":regional.pull_aside.completed,"started":regional.pull_aside.started,"probes":regional.pull_aside.attempts,"overlap_frames":clips,"support":pose_has_support,"frames":clear_per_frame,"max_frame":max_step})
 check(settled,"both cars locally stopped on an opposing lane before any manoeuvre")
 check(car_id==car.body.get_instance_id() and taxi_id==taxi.body.get_instance_id() and car.id==row.id and car.body.get_meta("route_trip_id")==row.id,"original bodies, driver and trip IDs remain")
 check(max_step<.25 and clips==0 and pose_has_support==clear_per_frame,"no teleport, cars do not overlap and sedan stays physically supported")
 if mode_blocked:
  check(not bay and regional.pull_aside.started==0 and backwards<.05,"with its shoulder blocked the driver holds instead of reversing unsafely")
 else:
  check(bay and backwards>=4.9 and regional.pull_aside.completed==1 and car.s>car_start+5. and taxi.station>taxi_start+26.,"sedan backs into a clear mapped bay, yields to actual West taxi, and both resume")
 game.return_to_menu();await ticks(10)
 print("PULLASIDE_VERDICT ",checks-failures,"/",checks);quit(int(failures>0))
