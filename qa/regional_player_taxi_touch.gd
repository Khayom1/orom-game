extends "res://qa/yozgand_world_physics_stress.gd"
## Actual production title, regional rank units, live touch HUD and same chassis.
## Test-only observer placement near known mapped ranks. No synthetic taxi,
## NPC, floor or seat and no direct calls to the boarding handler.
var svc:Node
var ride:Node
var controls:Control

func tap(action:StringName)->bool:
 var centers:Dictionary=controls.action_centers()
 if not centers.has(action):return false
 var at:Vector2=Vector2(centers[action])*Vector2(root.size)/controls.size
 for down:bool in [true,false]:
  var e:=InputEventScreenTouch.new();e.index=3;e.position=at;e.pressed=down
  Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)
 return true

func approach(body:AnimatableBody3D,side:float,row:float)->void:
 var q:=body.to_global(Vector3(side*1.62,0.,row))
 place(Vector3(q.x,world.visit_floor_at(q.x,q.z)+.05,q.z))
 await ticks(16)

func rank(home:bool)->Dictionary:
 var indexes:Array=[0,1] if home else [2,3]
 var u:Dictionary=svc.units[indexes[0]];var v:Dictionary=svc.units[indexes[1]]
 var mid:Vector3=(u.track.pose(u.s).origin+v.track.pose(v.s).origin)*.5
 # Look away while the real service materializes both parked cars.
 var q:Vector3=mid+u.track.pose(u.s).basis.x*10.
 place(Vector3(q.x,world.visit_floor_at(q.x,q.z)+.08,q.z))
 var away:=Vector3(q.x-mid.x,0,q.z-mid.z);actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
 for i in 330:
  if u.car and v.car:break
  await physics_frame
 for car:Dictionary in [u,v]:
  if car.car and car.phase in ["stand","panj_stand"] and car.riders.size()<4:return car
 return {}

func run()->void:
 if not check(await mount_solo(),"normal title touch, real Solo district and existing HUD"):quit(1);return
 svc=world.find_child("SchoolMarketTaxis",true,false);ride=game.session.taxi_ride;controls=game.session.visit_controls
 for i in 550:
  if svc.units.size()==10:break
  await physics_frame
 if not check(svc.units.size()==10 and is_instance_valid(ride),"ten actual regional service units and ride controller"):quit(1);return
 var home:bool="--panj" not in OS.get_cmdline_user_args()
 var u:=await rank(home)
 if not check(not u.is_empty(),"real parked rank taxi with genuine live body at "+("Yozgand" if home else "Panj")):quit(1);return
 var body:AnimatableBody3D=u.car.body;var id:=body.get_instance_id()
 await approach(body,-1.,-.16)
 check(ride._shown!=id,"no driver-side front-seat offer")
 var offer:=false
 for p in [Vector2(1.,-.16),Vector2(1.,.78),Vector2(-1.,.78)]:
  await approach(body,p.x,p.y)
  if controls.context_action==ride.ACTION and ride._shown==id:offer=true;break
 if not check(offer,"ordinary taxi passenger door offers exactly the contextual icon"): 
  print("RANK_DIAG ",u.n," body=",body.global_transform," phase=",u.phase," actor=",actor.global_position," context=",controls.context_action," shown=",ride._shown," occupied=",u.riders.size()," idle=",ride._idle()," safe_r=",ride._safe_exit(body,1.,true)," safe_l=",ride._safe_exit(body,-1.,true))
  quit(1);return
 var foot:=actor.global_position;var chosen:int=ride._shown_slot;var chosen_side:float=ride._shown_side
 check(chosen in [0,1,2,3] and controls.context_label.is_empty() and controls.context_icon=="vehicle_door","door icon, precise vacant passenger slot, no extra text")
 var occupied:=false
 for r in u.riders:occupied=occupied or r.slot==chosen
 check(not occupied,"advertised slot is not an existing resident's seat")
 body.set_meta(ride.HOLD,99);await ticks(14)
 check(ride._shown!=id,"existing rider lease hides boarding offer")
 body.remove_meta(ride.HOLD);place(foot);await ticks(16)
 if not check(await tap(&"context") and ride.aboard and ride.current==body,"real touchscreen tap boards the regional taxi"):quit(1);return
 await ticks(3)
 check(ride.seat_slot==chosen and body.get_meta(ride.PLAYER_SLOT,-1)==chosen and body.get_meta(ride.HOLD,0)==ride.get_instance_id(),"exact taxi and passenger slot claimed")
 check(not actor.enabled and actor.collision_shape.disabled and actor.avatar._sitting and actor.avatar._cabin_foot_points.size()==2,"real player seated, normal capsule disabled and lower-leg fit active")
 check(controls.vehicle_mode and not controls.driver_controls and controls.action_centers().has(&"exit_vehicle") and not controls.action_centers().has(&"accelerate") and not game.session.fleet.aboard,"passenger camera/exit controls only; private fleet untouched")
 check(actor.global_position.distance_to(body.to_global(ride.seat_point))<.005,"immediate actual chassis seat attachment")
 await tap(&"camera")
 check(ride.inside and ride.camera.current,"existing camera icon switches to real passenger view")
 # A real camera consumes raw drag pixels, not radians. Test both settings.
 var original_invert:bool=actor.invert_y
 var original_sensitivity:float=actor.sensitivity
 actor.sensitivity=1.
 ride._look=Vector2.ZERO;actor.invert_y=false;controls.look_delta=Vector2(50.,10.)
 ride._camera_tick(0.)
 check(absf(ride._look.x+.11)<.0001 and absf(ride._look.y+.022)<.0001,"taxi cabin applies pixels-to-radians input scale")
 ride._look=Vector2.ZERO;actor.invert_y=true;controls.look_delta=Vector2(50.,10.)
 ride._camera_tick(0.)
 check(absf(ride._look.x+.11)<.0001 and absf(ride._look.y-.022)<.0001,"taxi cabin honours inverted vertical preference")
 actor.invert_y=original_invert;actor.sensitivity=original_sensitivity;ride._look=Vector2.ZERO
 await tap(&"camera")
 # Existing stationary exit at the same mapped rank.
 if u.phase in ["stand","panj_stand"]:
  await tap(&"exit_vehicle");await ticks(3)
  if check(not ride.aboard and actor.enabled and not body.has_meta(ride.PLAYER_SLOT) and not body.has_meta(ride.HOLD),"clear curb exit releases exact passenger lease and restores on-foot input"):
   await approach(body,chosen_side,-.16 if chosen==0 else .78)
   if controls.context_action==ride.ACTION and ride._shown==id:await tap(&"context")
 if not check(ride.aboard and ride.current==body,"same rank remains available or taxi already safely departed"):quit(1);return
 var total:=0.;var error:=0.;var prev:=body.global_position;var departed:=false
 Engine.time_scale=2.
 for i in 4800:
  await physics_frame
  if not ride.aboard:break
  total+=prev.distance_to(body.global_position);prev=body.global_position
  error=maxf(error,actor.global_position.distance_to(body.to_global(ride.seat_point)))
  if u.car.speed>1.8 and total>12.:departed=true;break
 Engine.time_scale=1.
 if not departed:
  var car:RefCounted=u.car
  print("STALL_DIAG ",u.n," phase=",u.phase," station=",u.s," car_station=",car.s," speed=",car.speed," mode=",car.mode," supported=",car._supported," blocked=",car._blocked," safe=",car._safe," turn=",car._turn," hold=",car.hold_time," yielding_wait=",car._yield_wait," actual=",body.global_transform)
  for advance:float in [0.,.02,.5,1.,2.,4.,6.]:
   var p:Transform3D=car.at(car.s+advance)
   car._probe.transform=Transform3D(p.basis,p*car._up);car._probe.motion=Vector3.ZERO
   var hits:Array=[]
   for hit:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(car._probe,12):
    var obj:Node=hit.collider
    hits.append([str(obj.get_path()),obj.global_position if obj is Node3D else Vector3.ZERO,obj.collision_layer if obj is CollisionObject3D else 0])
   print("STALL_PROBE ",advance," pose=",p.origin," supported=",car.supported(p)," hits=",hits)
 if check(departed,"real dispatcher moved the player on the same taxi; no driving input"):
  await tap(&"exit_vehicle")
  check(ride.aboard,"moving exit cannot eject the player")
  check(total>12. and error<.008 and body.get_instance_id()==id,"continuous native road motion; retained seat and real taxi identity")
 var overlap:=false
 for r in u.riders:overlap=overlap or r.slot==ride.seat_slot
 check(not overlap and u.riders.size()+1<=4,"NPC slots plus player never exceed four occupants or duplicate a seat")
 # On the fixed Panj departure, report the same two physically blocking
 # identities from the failing stock run (do not delete or disable them).
 if not home:
  for id0:String in ["p011_n01","bog_family_02_n01"]:
   var resident:Variant=svc.assigned.get(id0,null)
   var walker:CharacterBody3D=svc.d.walkers.get(id0,null) as CharacterBody3D
   if is_instance_valid(resident) and is_instance_valid(resident.body):walker=resident.body as CharacterBody3D
   if is_instance_valid(walker):
    var pos:Vector3=walker.global_position
    print("FORMER_BLOCKER ",id0," world=",pos," relative_to_actual_taxi=",body.to_local(pos)," collision_layer=",walker.collision_layer)
   elif is_instance_valid(resident):
    print("FORMER_BLOCKER ",id0," route_state=",resident.phase," slot=",resident.slot," route_position=",resident.position)
   else:print("FORMER_BLOCKER ",id0," resident_exists=",svc.d.rows.has(id0)," current_body_not_admitted")
 print("REGIONAL_PLAYER_METRICS rank=",home," unit=",u.n," travelled=",total," attachment_error_m=",error," slots=",u.riders.size()+1," phase=",u.phase)
 game.return_to_menu();await ticks(9)
 print("REGIONAL_PLAYER_TAXI_TOUCH ",checks-failures,"/",checks)
 quit(int(failures>0))
