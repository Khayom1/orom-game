extends "res://qa/yozgand_world_physics_stress.gd"
## Real district title -> touch Solo -> walk/enter a production car. One test
## setup placement per leg; no teleportation, forces or pose writes after it.
const WEST=preload("res://game/yozgand/west_neighborhood.gd")
const CORE=preload("res://game/yozgand/yozgand.json")
var curve:=Curve3D.new()
var car:RigidBody3D
var hud
var fleet
var peak_lateral:=0.
var max_step:=0.
var grounded:=0
var measured:=0
var distance:=0.
var end_offset:=0.
var bad:=""
func as3(p:Array)->Vector3:return Vector3(p[0],0,p[1])
func flat(p:Vector3)->Vector3:return Vector3(p.x,0,p.z)
func dir(a:float,b:float)->Vector3:return flat(curve.sample_baked(b)-curve.sample_baked(a)).normalized()
func append_span(points:Array,first:int,last:int)->void:
 for i in range(first,last+(1 if last>=first else -1),1 if last>=first else -1):
  var p:=as3(points[i])
  if curve.point_count==0 or curve.get_point_position(curve.point_count-1).distance_to(p)>.05:curve.add_point(p)
func make_path(outer:bool)->void:
 var roads:Dictionary={}
 for row in CORE.data.roads+WEST.DATA.data.roads:roads[row.id]=row.points
 curve.bake_interval=.65
 if outer:
  var a:Array=roads["osm:666756977:0"];append_span(a,0,a.size()-1)
  a=roads["west:666756977"];append_span(a,0,a.size()-1)
  a=roads["west:666756979"];append_span(a,0,a.size()-1)
  a=roads["west:666756978"];append_span(a,0,a.size()-1)
  a=roads["west:377212629"];append_span(a,1,a.size()-1)
  a=roads["west:666756980"];append_span(a,0,a.size()-1)
 else:
  var a:Array=roads["osm:377212634:0"];append_span(a,0,a.size()-1)
  a=roads["west:377212634"];append_span(a,0,a.size()-1)
  a=roads["west:377212651"];append_span(a,4,a.size()-1)
  a=roads["west:377212629"];append_span(a,2,6)
  a=roads["west:666756977"];append_span(a,1,0)
  a=roads["osm:666756977:0"];append_span(a,a.size()-1,0)
func steer(s:float,v:float,length:float)->void:
 var f:=dir(s,s+1.7);var bend:=0.
 for off:float in [4.,9.,15.,22.]:
  if s+off+2.<length:bend=maxf(bend,f.angle_to(dir(s+off,s+off+2.)))
 var target:=lerpf(9.6,3.05,smoothstep(.15,1.0,bend))
 if length-s<10.:target=minf(target,3.3)
 var look:=clampf(2.8+v*.39,3.3,7.)
 var aim:=flat(curve.sample_baked(minf(s+look,length))-car.global_position).normalized()
 var heading:=flat(-car.global_basis.z).normalized()
 var angle:=heading.signed_angle_to(aim,Vector3.UP)
 hud.move_vector=Vector2(clampf(-angle*1.75,-1.,1.),0.)
 pedal(91,&"accelerate",v<target-.27);pedal(92,&"brake",v>target+.36)
func pedal(id:int,name:StringName,on:bool)->void:
 if on:hud.action_fingers[id]=name
 else:hud.action_fingers.erase(id)
func stage(car_mode:bool)->void:
 var p:=curve.sample_baked(1.)
 p.y=world.visit_floor_at(p.x,p.z)+.14
 if not car_mode:
  place(p);hud.move_vector=Vector2.ZERO;await ticks(18);return
 var door:Vector3=fleet.door_position(car,0);door.y=world.visit_floor_at(door.x,door.z)+.07
 place(door);await ticks(16);hud._activate(&"context");await ticks(15)
 if not check(fleet.is_driver() and fleet.current==car,"actual driver boards via same context action"):return
 world.set_visit_focus(p);p.y=world.visit_floor_at(p.x,p.z)+car.get_spawn_origin_height_m()+.09
 car.freeze=true;car.global_transform=Transform3D(Basis.looking_at(dir(1.,3.),Vector3.UP),p)
 car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO;car.resume_after_recovery(p)
 pedal(92,&"brake",true);await ticks(18);car.freeze=false;car.sleeping=false;await ticks(20)
 pedal(92,&"brake",false)
func run()->void:
 if not check(await mount_solo(),"stock Solo starts"):quit(1);return
 hud=game.session.visit_controls;fleet=game.session.fleet;car=fleet.cars[0]
 var driving:=not "--walking" in OS.get_cmdline_user_args()
 var outer:bool="--outer" in OS.get_cmdline_user_args()
 make_path(outer);await stage(driving)
 if failures:quit(1);return
 var body:Node3D=car if driving else actor
 var previous:=body.global_position;var furthest:=0.;var since:=0
 var length:=curve.get_baked_length();var goal:=length-2.;var next_log:=200.
 var start:=curve.get_closest_offset(flat(previous))
 for i in ceili(length*65.0)+600:
  var p:=body.global_position;var station:=curve.get_closest_offset(flat(p));var lateral:=flat(p).distance_to(curve.sample_baked(station))
  var step:=p.distance_to(previous);distance+=step;previous=p;max_step=maxf(max_step,step)
  end_offset=station;peak_lateral=maxf(peak_lateral,lateral)
  if step>.85:bad="body discontinuity";break
  if lateral>(3.9 if driving else 1.3):bad="left mapped road";break
  if station>furthest+.45:furthest=station;since=0
  else:since+=1
  if since>360:bad="stalled";break
  if station>next_log:print("WEST_TRAVEL_PROGRESS ",roundi(station));next_log+=250.
  if i%6==0:
   measured+=1;grounded+=int(car.observed().contact_count>=3 if driving else actor.is_on_floor())
  if station>=goal:break
  if driving:steer(station,flat(car.linear_velocity).length(),length)
  else:
   var aim:=flat(curve.sample_baked(minf(length,station+.9))-actor.global_position)
   actor.yaw=atan2(-aim.x,-aim.z);hud.move_vector=Vector2.UP
  await physics_frame
 hud.move_vector=Vector2.ZERO
 if driving:
  pedal(91,&"accelerate",false);pedal(92,&"brake",true);await ticks(180)
 if end_offset<goal and bad=="":bad="did not reach end"
 check(bad.is_empty() and distance>length*.95 and end_offset-start>length*.98,"native body travelled continuously between both mapped street access points")
 check(max_step<.85 and grounded>=measured*.97,"contact supported without relocation or anomalous physics jumps")
 if driving:check(flat(car.linear_velocity).length()<.3 and fleet.is_driver(),"native brakes stop without losing driver's seat")
 print("WEST_TRAVEL ",JSON.stringify({"mode":"driving" if driving else "walking","outer":outer,"path_m":length,"end_m":end_offset,"actual_body_m":distance,"max_step_m":max_step,"peak_axis_offset_m":peak_lateral,"ground_support":grounded,"samples":measured,"finish_speed_mps":flat(car.linear_velocity).length() if driving else 0.,"failure":bad,"end_position":str(body.global_position)}))
 game.return_to_menu();await ticks(8);quit(1 if failures else 0)
