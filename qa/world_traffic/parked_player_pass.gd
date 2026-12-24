extends "res://qa/yozgand_world_physics_stress.gd"
const Civil=preload("res://game/yozgand/regional_traffic_car.gd")
const Times=preload("res://game/yozgand/regional_traffic_day.gd")
func run()->void:
 if not check(await mount_solo(),"stock title Solo and fleet"):quit(1);return
 var reg:Node=world.find_child("RegionalRoadTraffic",true,false)
 var local:Node=reg.get_node("LocalRoadTraffic")
 reg.clock.elapsed=220.-reg.clock.START
 for i in 500:
  if reg.route.ready:break
  await physics_frame
 if not check(reg.route.ready,"mapped highway ready"):quit(1);return
 var tr=reg.route.outbound
 var s:=1240.
 var village:bool="--village" in OS.get_cmdline_user_args()
 var facing:bool="--facing" in OS.get_cmdline_user_args()
 if village:
  for i in 220:
   if local.routes_ready():break
   await physics_frame
  tr=local.registry[1000010].track;s=326.
 for arg:String in OS.get_cmdline_user_args():
  if arg.begins_with("--station="):s=float(arg.trim_prefix("--station="))
 var back:bool="--behind" in OS.get_cmdline_user_args()
 var seal:bool="--closed" in OS.get_cmdline_user_args()
 var parked:RigidBody3D=game.session.fleet.cars[0]
 var pose:Transform3D=tr.pose(s+(-8. if back else 11.))
 if facing:pose.basis=pose.basis.rotated(Vector3.UP,PI)
 place(pose.origin+pose.basis.x*11.+Vector3.UP*.25)
 await ticks(120)
 reg.set_physics_process(false);local.set_physics_process(false)
 for id in reg.live.keys():reg._drop(id,false)
 for id in local.live.keys():local._release(id)
 var ex:Array[RID]=[actor.get_rid(),parked.get_rid()]
 var g:Dictionary=game.session.fleet._ground(Vector2(pose.origin.x,pose.origin.z),ex)
 if not check(not g.is_empty(),"physical surface for player's own parked car"):quit(1);return
 parked.freeze=true;parked.global_transform=Transform3D(pose.basis,g.position-pose.basis*parked.get_visual_datum_local_m()+Vector3.UP*.016)
 if seal:
  for side:float in [-1.,1.]:
   var ob:=StaticBody3D.new();var cs:=CollisionShape3D.new();var size:=BoxShape3D.new()
   size.size=Vector3(.95,1.4,13.);cs.shape=size;ob.add_child(cs);world.add_child(ob);ob.global_transform=Transform3D(pose.basis,pose*Vector3(side*3.,.80,0.))
 await ticks(3)
 if "--occupied" in OS.get_cmdline_user_args():
  game.session.fleet._board(parked,0)
  if not check(game.session.fleet.is_driver() and game.session.fleet.current==parked,"player in native driver seat at obstruction"):quit(1);return
  # No steering or throttle from the player; lock the fixture pose to prove the NPC solves it.
  parked.freeze=true;parked.linear_velocity=Vector3.ZERO;parked.angular_velocity=Vector3.ZERO
  await ticks(2)
 var start_pos:=parked.global_position
 var c:=Civil.new();var id:=100031
 var host:Node=local if village else reg
 if not check(c.mount(host,{"id":id,"direction":0,"station":s,"depart":210},tr,Times.PRESETS[1].duplicate()),"ordinary traffic body created"):quit(1);return
 host.live[id]=c
 var opened:=false;var moved_after_bay:=false;var bay_frames:=0
 var old:Vector3=c.body.global_position;var jump:=0.;var overlaps:=0;var stop_time:=0.;var begin:=-1.;var lastmode:=""
 for i in (3800 if village else 2600):
  c.tick(1./60.);await physics_frame
  var loc:Vector3=c.body.global_position
  jump=maxf(jump,loc.distance_to(old));old=loc
  if not c.clear_at(c.body.global_transform):overlaps+=1
  if c.speed<.07 and c._blocked:stop_time+=1./60.
  if begin<0. and c.mode in [&"backing_for_gap",&"pulling_aside"]:begin=i/60.
  if c.mode==&"waiting_to_pass":
   bay_frames+=1
   if not opened:
    var lane_free:=true
    for reach in range(32):
     var user_pose:=pose;user_pose.origin-=pose.basis.z*float(reach)
     if not reg.pull_aside._separate(c.body.global_transform,c._shape.size,user_pose,Vector3(1.88,1.45,4.65)):lane_free=false;break
    opened=lane_free
   if opened and "--occupied" in OS.get_cmdline_user_args() and bay_frames<=320:
    # After the NPC independently freed the road, let the driver use that
    # space at a steady modest speed. No NPC pose/route is ever scripted.
    parked.global_position-=pose.basis.z*.09;moved_after_bay=true
  if c.mode!=lastmode:
   if c.mode in [&"backing_for_gap",&"passing_parked_vehicle",&"pulling_aside",&"waiting_to_pass",&"rejoining_lane"]:print("PASS_ACT ",i,c.mode)
   lastmode=c.mode
  if c.s>s+31.:break
 print("PARKED_RESULT ",{"opened":opened,"moved_after_bay":moved_after_bay,"facing":facing,"village":village,"closed":seal,"behind":back,"delta":c.s-s,"starts":reg.pull_aside.stalled_pass.starts,"finishes":reg.pull_aside.stalled_pass.finishes,"max_frame_m":jump,"overlap_frames":overlaps,"wait_s":stop_time,"start_s":begin,"station":s,"stopped_at":str(c.body.global_position),"player_at":str(parked.global_position)})
 check(overlaps==0 and jump<.25 and (moved_after_bay or start_pos.distance_to(parked.global_position)<.003),"no clipping, warp or NPC-driven movement of the player")
 if back:check(c.s>s+30. and reg.pull_aside.stalled_pass.starts==0,"player behind never blocks open lane")
 elif seal:check(c.s<s+10. and reg.pull_aside.stalled_pass.starts==0 and stop_time>5.,"no road space: holds instead of clipping")
 else:check(c.s>s+30. and (reg.pull_aside.stalled_pass.finishes==1 and begin>1. and begin<15. or opened and moved_after_bay and reg.pull_aside.completed==1),"stopped road user is passed or independently offered a clear passing pocket, then normal travel resumes")
 game.return_to_menu();await ticks(5);quit(int(failures>0))
