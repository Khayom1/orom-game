extends "res://qa/yozgand_world_physics_stress.gd"
## Genuine title -> Solo. Find each model's real recurring scheduled route at
## a known supported mid-corridor station, enter the region looking away and
## watch the *production* manager admit, move, detail and then retire that trip.
## No direct Car.mount(), body placement, speed/route changes or injected cars.
const Catalog=preload("res://game/yozgand/road_vehicle_catalog.gd")
const Times=preload("res://game/yozgand/regional_traffic_day.gd")
var reg:Node
var seen:Dictionary={}
var near_peak:=0
func run()->void:
 if not check(await mount_solo(),"title/touch enters full Solo map"):quit(1);return
 reg=world.find_child("RegionalRoadTraffic",true,false)
 for f in 500:
  if reg.route.ready:break
  await physics_frame
 var models:Array=Catalog.STOCK.duplicate()
 for p:Dictionary in Catalog.ROSTER.data.models:models.append(p.model)
 var wanted:=""
 for arg:String in OS.get_cmdline_user_args():
  if arg.begins_with("--model="):wanted=arg.trim_prefix("--model=")
 if wanted!="":models=[wanted]
 var owners:Array=[]
 for node:Node in game.session.fleet.cars:owners.append(node.get_instance_id())
 var track:RefCounted=reg.route.outbound
 var target_s:=3100.
 var ci:int=track._index(target_s)
 var elapsed:float=lerpf(track.times[ci],track.times[ci+1],(target_s-track.dist[ci])/(track.dist[ci+1]-track.dist[ci]))
 for model:String in models:
  var pick:Dictionary={}
  for i in 16:
   var depart:=Times.FIRST+i*Times.CADENCE
   for row:Dictionary in Times.candidates(depart+elapsed,reg.route,{},true):
    if row.id!=i or row.direction!=0:continue
    if Catalog.spec_for(Times.PRESETS[row.style],row.id,row.direction,"corridor").model==model:
     pick={"id":row.id,"minute":depart+elapsed,"s":row.station};break
   if not pick.is_empty():break
  if not check(not pick.is_empty(),"finite recurring departure for "+model):continue
  # A daytime timetable jump chooses a run, never changes the live trip once
  # found. Far-away nighttime observation flushes previous cells naturally.
  reg.clock.elapsed=200.-reg.clock.START
  place(Vector3(45.,world.visit_floor_at(45.,20.)+.075,20.))
  await ticks(70)
  var pose:Transform3D=track.pose(pick.s)
  var viewer:Vector3=pose.origin+pose.basis.x*4.-pose.basis.z*45.
  viewer.y=world.visit_floor_at(viewer.x,viewer.z)+.075
  place(viewer);actor.yaw=atan2(pose.basis.z.x,pose.basis.z.z);actor.pivot.rotation.y=actor.yaw
  await ticks(45)
  if not check(not reg._visible(pose.origin),"observer facing away before "+model+" enters"):continue
  reg.clock.elapsed=pick.minute-reg.clock.START
  for f in 120:
   if reg.live.has(pick.id):break
   await physics_frame
  if not check(reg.live.has(pick.id),"real schedule materialized "+model):continue
  var car:RefCounted=reg.live[pick.id];var first:float=car.s
  var instance:int=car.body.get_instance_id();var far_asset:bool=not car.skin.near_model
  var expected:Dictionary=car.spec.get("traffic_profile",{});var exact_skins:=true;var head:=Vector3.ZERO;var took_head:=false
  var wheels:=0;var same:=true;var met:=false;var penetrations:=0
  var seen_far:=far_asset;var detail_radius:=0.;var dist:=999.
  for f in 580:
   await physics_frame
   if not reg.live.has(pick.id) or not is_instance_valid(car.body):same=false;break
   var gap:float=car.body.global_position.distance_to(actor.global_position)
   dist=minf(dist,gap)
   if not expected.is_empty() and car.skin.shell.scene_file_path!=String(expected.near if car.skin.near_model else expected.far):exact_skins=false
   if car.skin.near_model:
    if not took_head and is_instance_valid(car.skin.driver) and car.skin.driver.ready_for_animation:
     head=car.body.to_local(car.skin.driver.head_position_world());took_head=true
    if not met:detail_radius=gap
    met=true;wheels=maxi(wheels,car.skin._wheels.size())
   elif met and gap>30.:break
   var high:=0
   for id:int in reg.live:high+=int(reg.live[id].skin.near_model)
   near_peak=maxi(high,near_peak)
   if not car.clear_at(car.body.global_transform):penetrations+=1
   if f==10:actor.yaw+=PI;actor.pivot.rotation.y=actor.yaw
  var moved:float=car.s-first
  seen[model]={"id":pick.id,"move_m":moved,"wheel_pivots":wheels,"far":seen_far,"near":met,"closest":dist,"detail_in":detail_radius,"overlaps":penetrations,"head_m":[head.x,head.y,head.z]}
  check(same and car.body.get_instance_id()==instance and moved>12. and car.spec.model==model and penetrations==0,"same "+model+" drove past without touching viewer")
  check(seen_far and met and wheels==4 and exact_skins,"both exact real LODs and four rolling wheel pivots for "+model)
  if not expected.is_empty():
   var ceiling:float=float(expected.hull_center[1])+.5*float(expected.hull[1])
   check(took_head and head.y>0.85 and head.y+.08<ceiling and head.x<-.04 and absf(head.x)<float(expected.hull[0])*.5 and absf(head.z)<float(expected.hull[2])*.40,"seated driver head stays below "+model+" roof, in left front compartment")
 var after:Array=[]
 for node:Node in game.session.fleet.cars:after.append(node.get_instance_id())
 check(owners.size()==4 and owners==after and near_peak<=1 and reg.peak_live<=Times.MAX_ACTIVE,"owner car identities, local shell and body caps intact")
 print("FLEET_SCHEDULE ",JSON.stringify({"models":seen,"peak_near":near_peak,"peak_live":reg.peak_live,"checks":checks,"failures":failures}))
 game.return_to_menu();await ticks(10);quit(int(failures>0))
