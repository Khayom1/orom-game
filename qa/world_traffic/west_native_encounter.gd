extends "res://qa/yozgand_world_physics_stress.gd"
const Table=preload("res://game/yozgand/panj_service_timetable.gd")
const Sight=preload("res://game/yozgand/regional_traffic_visibility.gd")
var west:Node
var local:Node
var regional:Node
func run()->void:
 var minute:=660.
 var target:=1010013
 var side:=7.0
 var rotate:=0.0
 var stop_after:=2100
 var trace:="--trace" in OS.get_cmdline_user_args()
 var parked:="--parked" in OS.get_cmdline_user_args()
 var pedestrian:="--pedestrian" in OS.get_cmdline_user_args()
 var block_old:="--expect-old" in OS.get_cmdline_user_args()
 var solved:="--expect-fixed" in OS.get_cmdline_user_args()
 var two_lanes:="--expect-two-lanes" in OS.get_cmdline_user_args()
 var blocked:="--expect-blocked" in OS.get_cmdline_user_args()
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--minute="):minute=float(arg.trim_prefix("--minute="))
  if arg.begins_with("--id="):target=int(arg.trim_prefix("--id="))
  if arg.begins_with("--side="):side=float(arg.trim_prefix("--side="))
  if arg.begins_with("--rotate="):rotate=float(arg.trim_prefix("--rotate="))
  if arg.begins_with("--frames="):stop_after=int(arg.trim_prefix("--frames="))
 if not check(await mount_solo(),"stock title/touch -> Solo"):quit(1);return
 regional=world.find_child("RegionalRoadTraffic",true,false)
 local=world.find_child("LocalRoadTraffic",true,false)
 west=world.find_child("WestSharedTaxi",true,false)
 regional.clock.elapsed=215.-regional.clock.START
 place(Vector3(-247.,world.height_local(-247.,115.)+.07,115.));await ticks(230)
 if not check(is_instance_valid(west.mapped) and local.routes_ready() and local.registry.has(target),"native target local strip and West taxi routes ready"):quit(1);return
 var w:Vector2i=Table.window(west.ROLE,int(minute))
 if not check(w.x>=0,"native timetable has paid West route departure"):quit(1);return
 var vt:Dictionary=Table.virtual_trip(west.mapped.stops,6.75,w.y)
 var taxi_pose:Transform3D=west._pose(west.mapped.origin+float(vt.s))
 var track:RefCounted=local.registry[target].track
 var virtual:float=local._virtual(target,minute)
 if not check(virtual>=0.,"same real commuter has native scheduled trip"):quit(1);return
 var car_pose:Transform3D=track.pose(virtual)
 var both:Vector3=taxi_pose.origin.lerp(car_pose.origin,.5)
 var p:Vector3=both+car_pose.basis.x*side
 var original_private:Array=[]
 for a in game.session.fleet.cars:original_private.append(a.get_instance_id())
 p.y=world.visit_floor_at(p.x,p.z)+.075;place(p)
 var direction:Vector3=(taxi_pose.origin-car_pose.origin).normalized().rotated(Vector3.UP,rotate)
 actor.yaw=atan2(-direction.x,-direction.z);actor.pivot.rotation.y=actor.yaw
 await ticks(73)
 regional.clock.elapsed=minute-regional.clock.START
 var pair_frames:=0
 var close_nose_frames:=0
 var both_stopped_frames:=0
 var maximum_stop_run:=0
 var stop_run:=0
 var min_gap:=99.
 var min_player_gap:=99.
 var min_pc:=99.
 var swaps:=0
 var reverse:=0.
 var max_step:=0.
 var overlap:=0
 var prior_delta:=0.
 var first_positions:Array
 var last_positions:Array
 var trace_frames:Array=[]
 var near_stopped:Array=[]
 var ids:Array
 var ids_changed:=0
 var dropped:=0
 var was_valid:=false
 var local_shown:Array=[]
 var private_car:RigidBody3D=game.session.fleet.cars[0] if not game.session.fleet.cars.is_empty() else null
 if parked and not is_instance_valid(private_car):
  check(false,"parked-case fixture requires a live private car");game.return_to_menu();await ticks(8);quit(1);return
 var old_private:Vector3=private_car.global_position if is_instance_valid(private_car) else Vector3.INF
 var phases:Dictionary={}
 var recovery_taxi_pass:=false
 var unsupported:=0
 var ped_ticks:=0
 var actor_overlaps:=0
 var enter_frame:=-1
 var leave_frame:=-1
 var ped_goal:=Vector3(-449.25,0.,145.75) if target==1000010 else Vector3(-366.52,0.,26.66)
 var ped_shape:=CapsuleShape3D.new()
 ped_shape.radius=.24;ped_shape.height=1.40
 var ped_q:=PhysicsShapeQueryParameters3D.new()
 ped_q.shape=ped_shape;ped_q.collision_mask=16;ped_q.margin=0.
 var space:=world.get_world_3d().direct_space_state
 for i in stop_after:
  await physics_frame
  if pedestrian and i>=48:
   # Walk a real player into and then away from the potential shoulder.
   # Every displacement uses the actual pawn and stock touch control.
   var goal:Vector3=ped_goal if i<1010 else p
   var dest:=goal-actor.global_position;dest.y=0.
   if dest.length()>.48:
    actor.yaw=atan2(-dest.x,-dest.z)
    game.session.visit_controls.move_vector=Vector2.UP
   else:game.session.visit_controls.move_vector=Vector2.ZERO
   if i<1010 and dest.length()<.65:ped_ticks+=1;enter_frame=i if enter_frame<0 else enter_frame
   if i>=1010 and Vector2(actor.global_position.x-ped_goal.x,actor.global_position.z-ped_goal.z).length()>3.5 and leave_frame<0:leave_frame=i
   ped_q.transform=actor.collision_shape.global_transform
   actor_overlaps+=int(not space.intersect_shape(ped_q,1).is_empty())
  if parked and i==48:
   # After both scheduled drivers have entered off-camera, stage an existing
   # private car 5 m on the other verge. The NPCs aren't moved or controlled.
   var opel:RigidBody3D=game.session.fleet.cars[0]
   var meeting:=Vector3(-457.,0.,138.4) if target==1000010 else Vector3(-358.3,0.,19.4)
   var bay:Vector3=meeting-car_pose.basis.x*5.3
   var excluded:Array[RID]=[actor.get_rid(),opel.get_rid()]
   var ground:Dictionary=game.session.fleet._ground(Vector2(bay.x,bay.z),excluded)
   if not ground.is_empty():
    var basis:=car_pose.basis.orthonormalized()
    opel.freeze=true
    opel.global_transform=Transform3D(basis,ground.position-basis*opel.get_visual_datum_local_m()+Vector3.UP*.016)
    old_private=opel.global_position
  if trace and i%90==0:
   trace_frames.append([i,Array(local.live.keys()),pack(west.car.body.global_position) if is_instance_valid(west.car) else []])
  if not local.live.has(target) or not is_instance_valid(west.car):
   if was_valid:dropped+=1
   continue
  was_valid=true
  if local_shown.is_empty():local_shown=Array(local.live.keys())
  var car:RefCounted=local.live[target]
  var taxi:RefCounted=west.car
  var a:Transform3D=car.body.global_transform
  var b:Transform3D=taxi.body.global_transform
  var start_ids:Array=[car.body.get_instance_id(),taxi.body.get_instance_id()]
  phases[str(car.mode)]=int(phases.get(str(car.mode),0))+1
  if regional.get("pull_aside")!=null and car.mode in [&"pulling_aside",&"waiting_to_pass",&"rejoining_lane"]:
   unsupported+=int(not regional.pull_aside._support(a,car))
  if car.mode==&"waiting_to_pass" and a.basis.z.dot(b.origin-a.origin)>5.2:recovery_taxi_pass=true
  if ids.is_empty():
   ids=start_ids
   first_positions=[i,a.origin,b.origin,car.s,taxi.station]
  elif ids!=start_ids:ids_changed+=1
  var dx:Vector3=b.origin-a.origin
  var distance:float=dx.length()
  min_gap=minf(min_gap,distance)
  min_player_gap=minf(min_player_gap,minf(actor.global_position.distance_to(a.origin),actor.global_position.distance_to(b.origin)))
  if old_private.is_finite():min_pc=minf(min_pc,minf(old_private.distance_to(a.origin),old_private.distance_to(b.origin)))
  if distance<6.8 and overlap_hull(a,car._shape.size,b,taxi.collider_size):overlap+=1
  var along:float=dx.dot(a.basis.z)
  var facing:bool=a.basis.z.dot(b.basis.z)<-.65
  if not last_positions.is_empty():
   var d1:Vector3=a.origin-last_positions[1]
   var d2:Vector3=b.origin-last_positions[2]
   max_step=maxf(max_step,maxf(d1.length(),d2.length()))
   reverse+=maxf(0.,d1.dot(a.basis.z))
   if along>0. and prior_delta<0. and facing and distance<8.:swaps+=1
  var near:bool=facing and distance<13. and along< -1.0
  close_nose_frames+=int(near)
  if near and car.speed<.06 and taxi.speed<.06:
   if near_stopped.is_empty():near_stopped=[i,pack(a.origin),pack(b.origin),a.basis.x.x,a.basis.x.z]
   both_stopped_frames+=1
   stop_run+=1
   maximum_stop_run=maxi(maximum_stop_run,stop_run)
  else:stop_run=0
  prior_delta=along;pair_frames+=1
  last_positions=[i,a.origin,b.origin,car.s,taxi.station,str(car.mode),str(taxi.mode)]
  if trace and i%120==0:
   trace_frames.append([i,pack(a.origin),pack(b.origin),car.speed,taxi.speed,car.mode,taxi.mode])
 var stats:Dictionary={"minute":minute,"target":target,"side":side,"rotate":rotate,"pair_frames":pair_frames,"nose_frames":close_nose_frames,"both_stopped_frames":both_stopped_frames,"longest_stop":maximum_stop_run,"gap_m":min_gap,"player_center_gap_m":min_player_gap,"private_center_gap_m":min_pc,"reverse_m":reverse,"max_step_m":max_step,"interpenetration_frames":overlap,"swap":swaps,"body_replacements":ids_changed,"recovery_phase_frames":phases,"passing_taxi_ahead_before_return":recovery_taxi_pass,"unsupported_manoeuvre_frames":unsupported,"frames_off_camera_after_pair":dropped,"overlaps":overlap,"nearby_at_first":local_shown,"started":0,"completed":0,"probes":0,"stopped_at":near_stopped,"player_overlap_frames":actor_overlaps,"player_wait_frames":ped_ticks,"player_in":enter_frame,"player_clear":leave_frame,"private_move_m":old_private.distance_to(private_car.global_position) if is_instance_valid(private_car) else 0.}
 if not last_positions.is_empty():
  stats.first=[first_positions[0],pack(first_positions[1]),pack(first_positions[2]),first_positions[3],first_positions[4]]
  stats.last=[last_positions[0],pack(last_positions[1]),pack(last_positions[2]),last_positions[3],last_positions[4],last_positions[5],last_positions[6]]
  stats.moved=[float(last_positions[3])-float(first_positions[3]),float(last_positions[4])-float(first_positions[4])]
 if "pull_aside" in regional and regional.pull_aside!=null:
  var recovery=regional.pull_aside
  stats.started=recovery.started;stats.completed=recovery.completed;stats.probes=recovery.attempts
 if solved or blocked or block_old or two_lanes:
  check(pair_frames>600 and ids_changed==0 and dropped==0,"same natural real trip and taxi bodies remain nearby")
  check(min_gap<6. and max_step<.18 and overlap==0,"sensible physical speed; close visit but no overlap or relocation")
  check((pedestrian or p.distance_to(actor.global_position)<.35) and original_private.size()==game.session.fleet.cars.size(),"observer and private fleet are not commandeered")
 if pedestrian:
  check(ped_ticks>150 and leave_frame>1010 and actor_overlaps==0,"real walker occupies the shoulder and leaves without vehicle overlap")
 if parked and (solved or blocked):
  check(min_pc<13. and min_pc>3. and float(stats.private_move_m)<.03,"the original parked Opel stays nearby, untouched")
 if solved:
  check(int(stats.started)==1 and int(stats.completed)==1 and recovery_taxi_pass and unsupported==0,"one supported manoeuvre finished after the peer passed")
  check(swaps==1 and float(stats.moved[0])>28. and float(stats.moved[1])>27. and reverse>3.5,"the same two drivers genuinely pass and both resume along their scheduled routes")
 if two_lanes:
  check(swaps==1 and overlap==0 and float(stats.moved[0])>20. and float(stats.moved[1])>20.,"normal opposing drivers pass and carry on without touching")
 if blocked or block_old:
  check(maximum_stop_run>500 and min_gap>4. and not recovery_taxi_pass and unsupported==0,"old or fully blocked shoulder holds without penetration")
 print("NATIVE_ENCOUNTER ",JSON.stringify(stats))
 if trace:print("NATIVE_TRACE ",JSON.stringify(trace_frames))
 game.session.visit_controls.move_vector=Vector2.ZERO
 game.return_to_menu();await ticks(8);quit(int(failures>0))
func pack(p:Vector3)->Array:return [snappedf(p.x,.01),snappedf(p.y,.01),snappedf(p.z,.01)]
func overlap_hull(a:Transform3D,sa:Vector3,b:Transform3D,sb:Vector3)->bool:
 var v:Vector3=b.origin-a.origin
 if absf(v.y)>1.:return false
 for n:Vector3 in [a.basis.x,a.basis.z,b.basis.x,b.basis.z]:
  n.y=0.;n=n.normalized()
  var ext:float=(absf(n.dot(a.basis.x))*sa.x+absf(n.dot(a.basis.z))*sa.z+absf(n.dot(b.basis.x))*sb.x+absf(n.dot(b.basis.z))*sb.z)*.5
  if absf(v.dot(n))>ext-.025:return false
 return true
