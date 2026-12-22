extends "res://qa/yozgand_world_physics_stress.gd"
## Collect actual native audio mixer samples, not simulated/estimated gains.
## --audio-driver Dummy (real time, not --fixed-fps). Test in a fresh save.
var cap:=AudioEffectCapture.new()
var voice:Node3D
var session:CanvasLayer
var fleet:Node3D
var info:Dictionary={}
var bus0:=0
func sample(tag:String)->Dictionary:
 await create_timer(.48).timeout
 cap.clear_buffer()
 await create_timer(.63).timeout
 var d:=cap.get_buffer(cap.get_frames_available())
 var energy:=0.;var hf:=0.;var peak:=0.;var prev:=0.
 for v:Vector2 in d:
  var x:float=(v.x+v.y)*.5
  energy+=v.length_squared()*.5;hf+=(x-prev)*(x-prev);prev=x
  peak=maxf(peak,maxf(absf(v.x),absf(v.y)))
 var ret:Dictionary={"n":d.size(),"rms_db":linear_to_db(maxf(.000000001,sqrt(energy/maxi(1,d.size())))),"hf_ratio":hf/maxf(.0000000001,energy),"peak":peak,"event":voice.diagnostic().events.duplicate(),"distance":fleet.camera.global_position.distance_to(voice._players.engine_idle.global_position),"bus":str(voice._players.engine_idle.bus),"nvoices":voice._players.size()+voice._fx.size()}
 info[tag]=ret
 print("VEH_VIEW_SAMPLE ",tag," ",JSON.stringify(ret))
 return ret
func board(slot:int,seat:int)->bool:
 var car:RigidBody3D=fleet.cars[slot]
 var p:Vector3=fleet.door_position(car,seat)+Vector3.UP*.04
 place(p);await ticks(12)
 session.visit_controls.action_requested.emit(&"district_vehicle_enter");await ticks(10)
 return fleet.aboard and fleet.current==car and fleet.seat_index==seat
func run()->void:
 if not check(await mount_solo(),"real Title touch to Solo"):quit(2);return
 session=game.session;fleet=session.fleet
 var env:Node=session.district_sound
 # Isolate the real engine stream when metering it. In production ambience
 # remains unmuted and must follow the same view, separately asserted below.
 env._wind.stream_paused=true;env._bird_wait=10000
 cap.buffer_length=1.5
 AudioServer.add_bus_effect(0,cap);bus0=AudioServer.get_bus_index("Master")
 var stock:bool="--before" in OS.get_cmdline_user_args()
 for slot in [0,3]:
  var model:String=fleet.cars[slot].model_key
  if not check(await board(slot,0),"enter "+model+" through driver door"):quit(3);return
  voice=fleet.car_sound
  await create_timer(1.25).timeout
  print("AUDIO_ENGINE ",fleet.current.get_vehicle_audio_state()," ",voice.diagnostic()," ",AudioServer.get_driver_name())
  if not check(voice._players.engine_idle.playing,"one actual engine idle layer running"):quit(4);return
  var outer:=await sample(model+"_chase")
  session.visit_controls.action_requested.emit(&"camera")
  await ticks(8)
  var inner:=await sample(model+"_driver")
  check(inner.distance<outer.distance and fleet._interior and fleet.camera.current,"real cabin vs chase position")
  check(outer.n>1000 and inner.n>1000 and inner.peak>.00001 and outer.peak>.00001,"audible mixer PCM for both views")
  if not stock:
   check(inner.rms_db<outer.rms_db-3.,"cabin idle is softer than chase")
   check(inner.hf_ratio<outer.hf_ratio*.86,"interior attenuates more treble than bass")
   check(voice._players.engine_idle.bus==env._wind.bus and env._bird.bus==env._wind.bus and env._wind.bus!=&"Master","same local cabin strip for street bed and car")
   check(voice._fx.all(func(p):return p.bus==env._wind.bus) and env._foot.bus==&"Master","horn/contact share strip; shoes bypass it")
   check(voice.diagnostic().events.get("engine_start")==1 and inner.nvoices==9,"no extra playback/emitter")
  session.visit_controls.action_requested.emit(&"camera");await ticks(8)
  var again:=await sample(model+"_again")
  if not stock:check(absf(again.rms_db-outer.rms_db)<1.7,"exterior mix restored")
  session.visit_controls.action_requested.emit(&"exit_vehicle");await ticks(8)
  check(not fleet.aboard,"returns on foot")
 if not stock:
  check(await board(0,1),"parked passenger seat")
  session.visit_controls.action_requested.emit(&"camera");await ticks(30)
  var idx:=AudioServer.get_bus_index(env._wind.bus)
  check(idx>0 and AudioServer.get_bus_volume_db(idx)<-12 and AudioServer.is_bus_effect_enabled(idx,0),"passenger interior also filters ambience")
  session.visit_controls.action_requested.emit(&"exit_vehicle");await ticks(35)
  check(not fleet.aboard and is_zero_approx(AudioServer.get_bus_volume_db(idx)) and not AudioServer.is_bus_effect_enabled(idx,0),"on-foot full-band returns")
 var scene_bus:StringName=env._wind.bus
 var capture_index:=-1
 for i in AudioServer.get_bus_effect_count(bus0):
  if AudioServer.get_bus_effect(bus0,i)==cap:capture_index=i
 if capture_index>=0:AudioServer.remove_bus_effect(bus0,capture_index)
 game.return_to_menu();await ticks(12)
 if not stock:check(AudioServer.get_bus_index(scene_bus)<0,"private cabin bus released on title")
 print("VEH_VIEW_AUDIO ",JSON.stringify({"checks":checks,"passed":checks-failures,"samples":info}))
 quit(int(failures>0))
