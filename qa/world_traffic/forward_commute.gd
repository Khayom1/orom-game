extends "res://qa/yozgand_world_physics_stress.gd"
# Continuous driver-eye observer traverses the existing outbound road with the
# camera facing forward. Only the observer moves; NPCs, clocks and trip
# selection are the untouched production managers after title -> Solo.
var births:Dictionary={}
var bad_births:=0

# Record at the exact production skin creation, after its chassis transform
# was set. A frame-later sample may already have crossed a screen edge on a bend.
func skin_added(n:Node)->void:
 if n.name!=&"CivilianPaintAndDriver" or not is_instance_valid(world):return
 var body:=n.get_parent() as Node3D
 if not is_instance_valid(body) or not body.has_meta("route_trip_id"):return
 var eye:=world.get_viewport().get_camera_3d()
 if not is_instance_valid(eye):return
 var p:=body.global_position+Vector3.UP*.85
 var gap:=p.distance_to(eye.global_position)
 var front:=eye.is_position_in_frustum(p)
 var uid:=body.get_instance_id()
 var uv:=eye.unproject_position(p)/eye.get_viewport().get_visible_rect().size if not eye.is_position_behind(p) else Vector2(-99,-99)
 births[uid]={"id":int(body.get_meta("route_trip_id")),"gap":gap,"in_view":front,"screen":[uv.x,uv.y],"frame":Engine.get_physics_frames()}
 if front and gap<182.:bad_births+=1;print("MOUNT_IN_FRAME ",births[uid])

func run()->void:
 if not check(await mount_solo(),"production Title -> Solo"):quit(1);return
 var reg=world.get_node("PanjMarketTaxi/RegionalRoadTraffic")
 var local=reg.get_node("LocalRoadTraffic")
 for f in 1000:
  if reg.route.ready and local.routes_ready():break
  await physics_frame
 var tr=reg.route.outbound
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--minute="):reg.clock.elapsed=float(arg.trim_prefix("--minute="))-reg.clock.START
 var stamp:float=reg.clock.START+reg.clock.elapsed
 node_added.connect(skin_added)
 var view:=world.get_viewport().get_camera_3d()
 var seen:Dictionary={};var physical:Dictionary={};var near:Dictionary={}
 var ids:Dictionary={};var flashes:=0;var peak:=0;var high:=0
 var closest:=10000.;var frames:=0;var s:=2.
 var max_s:float=tr.limit_m-10.
 var fast:=4.0
 Engine.time_scale=fast
 # Test observer follows the real road at 22 m/s. Native simulation time,
 # observer speed and timetable all advance together. No trip-specific setup.
 while s<max_s:
  var pose:Transform3D=tr.pose(s)
  var at:Vector3=pose.origin+pose.basis.x*.17
  place(at+Vector3.UP*.075)
  actor.yaw=atan2(pose.basis.z.x,pose.basis.z.z);actor.pivot.rotation.y=actor.yaw
  await physics_frame
  if not is_instance_valid(view):break
  frames+=1;s+=22.*fast/60.
  var n:=0
  for group in [reg,local]:
   for c in group.live.values():
    if not is_instance_valid(c.skin.shell):continue
    var model:String=c.spec.model;var pos:Vector3=c.body.global_position
    var gap:=pos.distance_to(view.global_position)
    var id:int=c.body.get_instance_id()
    physical[model]=true
    var in_view:bool=view.is_position_in_frustum(pos+Vector3.UP*.85)
    if not ids.has(id) and in_view and gap<180.:
     flashes+=1
     print("NEXT_SAMPLE_IN_FRAME ",model," at_m=",s," gap_now=",gap," birth=",births.get(id,{}))
    ids[id]=true;n+=int(c.skin.near_model)
    if in_view and gap<162.:
     seen[model]=true
     if gap<35.:near[model]=true
     closest=minf(closest,gap)
  peak=maxi(peak,reg.live.size());high=maxi(high,n)
  if frames%640==0:print("ROAD_SLICE ",roundi(s)," ",seen.keys()," ",physical.keys())
 Engine.time_scale=1.
 check(peak<=4 and high<=1,"bounded expanded corridor bodies and one shared detailed rig")
 var control:=OS.get_cmdline_user_args().has("--stock")
 if not control:
  check(bad_births==0 and not births.is_empty(),"no camera-visible creation within the rendered envelope, sampled at exact skin mount")
  check(seen.has("toyota_corolla_s_2012") and seen.size()>=5,"normal forward commute sees moving Corolla and multiple distinct models")
 print("FORWARD_TRIP ",JSON.stringify({"start_game_minute":stamp,"end_game_minute":reg.clock.START+reg.clock.elapsed,"distance_m":s,"frames":frames,"seen_162m":seen.keys(),"close_35m":near.keys(),"physical":physical.keys(),"distinct_bodies":ids.size(),"closest_m":closest,"next_sample_visible_new":flashes,"at_mount_visible_new":bad_births,"mount_samples":births.size(),"peak_corridor":peak,"peak_rigs":high}))
 game.return_to_menu();await ticks(8);quit(int(failures>0))
