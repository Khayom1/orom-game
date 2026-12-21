extends "res://qa/yozgand_world_physics_stress.gd"
## Verify the large passenger van against every sampled bend of its licensed
## wide route, then observe an actual timed arrival at the mapped roadside.
const Catalog=preload("res://game/yozgand/road_vehicle_catalog.gd")
const Times=preload("res://game/yozgand/regional_traffic_day.gd")
func run()->void:
 if not check(await mount_solo(),"title/touch -> Solo"):quit(1);return
 var reg=world.find_child("RegionalRoadTraffic",true,false)
 for i in 550:
  if reg.route.ready:break
  await physics_frame
 var meta:Dictionary={}
 for q:Dictionary in Catalog.ROSTER.data.models:
  if q.get("wide_trunk",false):meta=q
 if not check(not meta.is_empty(),"minibus actually registered in traffic"):quit(1);return
 var road:Node=world.corridor
 var count:=0;var surface_errors:=0;var outside:=0.;var verge_errors:=0;var max_curv:=0.
 var max_edge:=0.
 for tr:RefCounted in [reg.route.outbound,reg.route.inbound]:
  if not check(tr.wide_last-tr.wide_first>5000. and not tr.wide_admits(0.) and not tr.wide_admits(tr.limit_m),"five-kilometre runway, no narrow termini"):quit(1);return
  var xx:float=float(meta.hull[0])*.5
  var zz:float=float(meta.hull[2])*.5
  var s:float=tr.wide_first
  while s<=tr.wide_last:
   var pose:Transform3D=tr.road_pose(s,true)
   var d_edge:float=minf(s-tr.wide_first,tr.wide_last-s)
   # Chords around each curve include the full long-body nose/overhang,
   # not only the centerline or four wheel points.
   var terrain_limit:=5.05 if d_edge<43. else 3.60
   for x:float in [-xx,xx]:
    for z:float in [-zz,0.,zz]:
     var at:Vector3=pose*Vector3(x,0,z);var c:Vector3=road.nearest(Vector2(at.x,at.z))
     max_edge=maxf(max_edge,c.z)
     if c.z>terrain_limit:
      outside=maxf(outside,c.z-terrain_limit)
      if d_edge<43.:verge_errors+=1
      else:surface_errors+=1
   max_curv=maxf(max_curv,absf(pose.basis.z.angle_to(tr.road_pose(s+1.,true).basis.z)))
   count+=1;s+=3.
 check(surface_errors==0 and verge_errors==0,"full van footprint stays inside both real road shoulders")
 var sign_dir:=0 if not "--in" in OS.get_cmdline_user_args() else 1
 var tr:RefCounted=reg.route.outbound if sign_dir==0 else reg.route.inbound
 var end:float=tr.wide_last
 var seek:float=end-56.
 var i:int=tr._index(seek)
 var age:float=lerpf(tr.times[i],tr.times[i+1],(seek-tr.dist[i])/(tr.dist[i+1]-tr.dist[i]))
 var pick:Dictionary={}
 for j in 15:
  var depart:int=Times.FIRST+j*Times.CADENCE+(23 if sign_dir else 0)
  for row:Dictionary in Times.candidates(depart+age,reg.route,{},true):
   if row.id!=j+32*sign_dir or row.direction!=sign_dir:continue
   var spec:=Catalog.spec_for(Times.PRESETS[row.style],row.id,sign_dir,"corridor")
   if spec.model==meta.model:pick={"minute":depart+age,"id":row.id};break
  if not pick.is_empty():break
 if not check(not pick.is_empty(),"scheduled minibus near signed road end"):quit(1);return
 reg.clock.elapsed=200.-reg.clock.START
 var terminal:Transform3D=tr.road_pose(end,true)
 var viewer:Vector3=terminal.origin+terminal.basis.x*11.
 viewer.y=world.visit_floor_at(viewer.x,viewer.z)+.075
 place(viewer);actor.yaw=atan2(terminal.basis.z.x,terminal.basis.z.z);actor.pivot.rotation.y=actor.yaw
 await ticks(60)
 reg.clock.elapsed=pick.minute-reg.clock.START
 for tick in 120:
  if reg.live.has(pick.id):break
  await physics_frame
 if not check(reg.live.has(pick.id),"production bus admitted at RB08, not a private fixture"):quit(1);return
 var car:RefCounted=reg.live[pick.id];var orig:int=car.body.get_instance_id();var start:float=car.s
 var bad:=0;var seen:=false;var jump:=0.;var last:Vector3=car.body.global_position
 actor.yaw+=PI;actor.pivot.rotation.y=actor.yaw
 for f in 2100:
  await physics_frame
  if not reg.live.has(pick.id):bad+=1;break
  var at:Transform3D=car.body.global_transform
  if not car.clear_at(at) or not car.supported(at):bad+=1
  jump=maxf(jump,at.origin.distance_to(last));last=at.origin
  seen=seen or reg._visible(at.origin,meta)
  if car.hold_time>4.:break
 check(car.body.get_instance_id()==orig and car.s-start>42. and car.hold_time>3.9 and seen and bad==0 and jump<.23,"witnessed same supported van brake and stop off the travelled lane")
 var park_offset:float=(car.body.global_position-tr.pose(end).origin).dot(tr.pose(end).basis.x)
 check(park_offset>2.1 and tr.wide_last< tr.limit_m-100.,"right-side layover before narrow settlement turn")
 print("BUS_ROUTE ",JSON.stringify({"dir":sign_dir,"bus":meta.model,"corridor_samples":count,"corner_errors":surface_errors,"verge_errors":verge_errors,"max_edge_from_road_center":max_edge,"overflow_m":outside,"max_curve_rad_m":max_curv,"signed_pullout_m":park_offset,"advanced":car.s-start,"overlap_or_no_support":bad,"max_step":jump,"checks":checks,"failures":failures}))
 game.return_to_menu();await ticks(10);quit(int(failures>0))
