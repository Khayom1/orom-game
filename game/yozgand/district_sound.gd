extends Node
## Local audio for the inland visit only. Player movement remains the sole foot clock.
const WorldContact := preload("res://game/yozgand/world_contact.gd")
const WIND := preload("res://assets/yozgand_sound/inland_wind.ogg")
const BIRDS := [preload("res://assets/audio/bird_recorded.ogg"), preload("res://assets/audio/bird_recorded_1.ogg")]
const WET_PATH := "res://assets/audio/step_water_recorded.res"
# Optional recorded take: a missing asset must never disable the entire
# district mixer, footing query and other ambient/contact streams.
var _wet:AudioStream
const BANK := {
	&"paving": [preload("res://assets/yozgand_sound/hard0.wav"), preload("res://assets/yozgand_sound/hard1.wav"), preload("res://assets/yozgand_sound/hard2.wav"), preload("res://assets/yozgand_sound/hard3.wav"), preload("res://assets/yozgand_sound/hard4.wav"), preload("res://assets/yozgand_sound/hard5.wav")],
	&"boards": [preload("res://assets/yozgand_sound/wood0.wav"), preload("res://assets/yozgand_sound/wood1.wav"), preload("res://assets/yozgand_sound/wood2.wav"), preload("res://assets/yozgand_sound/wood3.wav"), preload("res://assets/yozgand_sound/wood4.wav"), preload("res://assets/yozgand_sound/wood5.wav")],
	&"rug": [preload("res://assets/yozgand_sound/soft0.wav"), preload("res://assets/yozgand_sound/soft1.wav"), preload("res://assets/yozgand_sound/soft2.wav"), preload("res://assets/yozgand_sound/soft3.wav"), preload("res://assets/yozgand_sound/soft4.wav"), preload("res://assets/yozgand_sound/soft5.wav")],
	&"gravel": [preload("res://assets/yozgand_sound/soil0.wav"), preload("res://assets/yozgand_sound/soil1.wav"), preload("res://assets/yozgand_sound/soil2.wav"), preload("res://assets/yozgand_sound/soil3.wav"), preload("res://assets/yozgand_sound/soil4.wav"), preload("res://assets/yozgand_sound/soil5.wav")],
	&"earth": [preload("res://assets/yozgand_sound/earth0.wav"), preload("res://assets/yozgand_sound/earth1.wav"), preload("res://assets/yozgand_sound/earth2.wav"), preload("res://assets/yozgand_sound/earth3.wav"), preload("res://assets/yozgand_sound/earth4.wav"), preload("res://assets/yozgand_sound/earth5.wav")],
	&"grass": [preload("res://assets/yozgand_sound/grass0.wav"), preload("res://assets/yozgand_sound/grass1.wav"), preload("res://assets/yozgand_sound/grass2.wav")],
}
var _world_contact:WorldContact.Context
var _land:Node3D
var _actor:CharacterBody3D
var _period:Callable
var _foot:=AudioStreamPlayer.new()
var _wind:=AudioStreamPlayer.new()
var _bird:=AudioStreamPlayer3D.new()
var _rng:=RandomNumberGenerator.new()
var _last:Dictionary={}
var _enabled:=true
var _focused:=true
var _app_active:=true
var _room:=false
var _room_clock:=0.0
var _bird_wait:=11.0
var _contact_clock:=1.0
var _period_id:=0
var _wind_target:=-28.0
var _events:=0
var _last_kind:StringName=&""
# The driver's ear is ~1.7 m from the engine instead of ~7.5 m in chase view.
# Stock inverse-distance attenuation alone made the cabin louder and brighter.
const CLOSED_CABIN_DB := -20.0
const CLOSED_CABIN_HZ := 1500.0
var exterior_bus:StringName=&"Master"
var _cabin_filter:AudioEffectLowPassFilter
var _cabin_blend:=0.
var _listen_fleet:Node
var _listen_taxi:Node

func bind_vehicle_view(visit:CanvasLayer)->void:
	if not is_instance_valid(visit) or _cabin_filter!=null:return
	_listen_fleet=visit.get("fleet");_listen_taxi=visit.get("taxi_ride")
	exterior_bus=StringName("DistrictRoadView_"+str(get_instance_id()))
	AudioServer.add_bus()
	var idx:=AudioServer.bus_count-1
	AudioServer.set_bus_name(idx,exterior_bus)
	AudioServer.set_bus_send(idx,&"Master")
	_cabin_filter=AudioEffectLowPassFilter.new()
	_cabin_filter.db=AudioEffectFilter.FILTER_12DB
	_cabin_filter.resonance=.7
	_cabin_filter.cutoff_hz=20000.
	AudioServer.add_bus_effect(idx,_cabin_filter)
	AudioServer.set_bus_effect_enabled(idx,0,false)
	_wind.bus=exterior_bus;_bird.bus=exterior_bus
	if is_instance_valid(_listen_fleet):
		for sound in _listen_fleet._sound_by_car.values():sound.set_exterior_bus(exterior_bus)

func _vehicle_view(dt:float)->void:
	if _cabin_filter==null:return
	var fleet:=_listen_fleet
	var taxi:=_listen_taxi
	var inside:bool=is_instance_valid(fleet) and fleet.aboard and fleet._interior and is_instance_valid(fleet.camera) and fleet.camera.current
	if not inside:inside=is_instance_valid(taxi) and taxi.aboard and taxi.inside and is_instance_valid(taxi.camera) and taxi.camera.current
	var blend:=move_toward(_cabin_blend,1. if inside else 0.,dt*7.)
	if blend==_cabin_blend:return
	var idx:=AudioServer.get_bus_index(exterior_bus)
	if idx<=0:return
	# Log-frequency fade and gain ramp avoid a hard pop on repeated toggles.
	if _cabin_blend==0.:AudioServer.set_bus_effect_enabled(idx,0,true)
	_cabin_blend=blend
	_cabin_filter.cutoff_hz=exp(lerpf(log(20000.),log(CLOSED_CABIN_HZ),blend))
	AudioServer.set_bus_volume_db(idx,CLOSED_CABIN_DB*blend)
	if blend==0.:AudioServer.set_bus_effect_enabled(idx,0,false)

func setup(land:Node3D, actor:CharacterBody3D)->void:
	if is_instance_valid(_actor) or land==null or actor==null or not actor.has_signal("stepped"):return
	_land=land; _actor=actor
	_world_contact=WorldContact.for_world(land)
	if ResourceLoader.exists(WET_PATH):_wet=load(WET_PATH) as AudioStream
	_rng.randomize()
	_foot.name="ShoeContact"; _wind.name="InlandWind"; _bird.name="Sparrow"
	add_child(_foot); add_child(_wind); add_child(_bird)
	# An imported no-loop asset can be shared by other scenes. Never modify it.
	var loop:=WIND.duplicate() as AudioStreamOggVorbis
	loop.loop=true; _wind.stream=loop; _wind.volume_db=-58.0
	_bird.max_distance=44.0; _bird.unit_size=8.0
	_actor.connect("stepped",_on_contact)
	_apply_gate()

func set_period_source(source:Callable)->void:
	_period=source

func set_enabled(value:bool)->void:
	_enabled=value
	_apply_gate()

func _notification(what:int)->void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT: _focused=false
		NOTIFICATION_APPLICATION_FOCUS_IN: _focused=true
		NOTIFICATION_APPLICATION_PAUSED: _app_active=false
		NOTIFICATION_APPLICATION_RESUMED: _app_active=true
		_: return
	_apply_gate()

func _apply_gate()->void:
	if not is_instance_valid(_actor):return
	var audible:=_enabled and _focused and _app_active
	set_process(audible)
	if audible and not _wind.playing:
		_wind.volume_db=-58.0; _wind.play()
	elif not audible:
		_foot.stop(); _bird.stop(); _wind.stop()
		_bird_wait=_rng.randf_range(8.,15.)

func _exit_tree()->void:
	if is_instance_valid(_actor) and _actor.is_connected("stepped",_on_contact):
		_actor.disconnect("stepped",_on_contact)
	_period=Callable()
	_listen_fleet=null;_listen_taxi=null
	var idx:=AudioServer.get_bus_index(exterior_bus)
	if idx>0:AudioServer.remove_bus(idx)
	exterior_bus=&"Master"
	_cabin_filter=null
	for track in [_foot,_bird,_wind]:
		if is_instance_valid(track):
			track.stop()
			track.stream=null

func _process(delta:float)->void:
	if not is_instance_valid(_actor) or not is_instance_valid(_land):return
	_vehicle_view(delta)
	_contact_clock+=delta
	_room_clock-=delta
	if _room_clock<=0.0:
		_room_clock=.30
		_room=not _world_contact.shelter_material_at(_actor.global_position).is_empty()
		_period_id=clampi(int(_period.call()),0,2) if _period.is_valid() else 0
		_wind_target= -46.0 if _room else (-34.0 if _period_id==2 else -28.0)
		if _room or _period_id==2:
			if _bird.playing:_bird.stop()
	_wind.volume_db=move_toward(_wind.volume_db,_wind_target,delta*16.)
	if _room or _period_id==2:return
	_bird_wait-=delta
	if _bird_wait<=0:
		_bird_wait=_rng.randf_range(18.,39.)*(1.9 if _period_id==1 else 1.)
		# A bird belongs outdoors, not inside the house or inside the listener.
		if not _bird.playing and _has_bird_habitat(_actor.global_position):
			var angle:=_rng.randf_range(-PI,PI)
			var dist:=_rng.randf_range(10.,20.)
			_bird.global_position=_actor.global_position+Vector3(cos(angle)*dist,3.4,sin(angle)*dist)
			_bird.stream=BIRDS[_variant(&"sparrow",0,BIRDS.size())]
			_bird.volume_db=_rng.randf_range(-17.,-12.)-(4. if _period_id==1 else 0.)
			_bird.play()

func _has_bird_habitat(at:Vector3)->bool:
	# Settled village / civic gardens. A middle-of-highway sparrow shouldn't
	# follow a vehicle continuously along the entire 7 km corridor.
	return absf(at.x)<900.0 and absf(at.z)<900.0 or (_land.get_node_or_null("PanjCivicArrival")!=null and _land.get_node("PanjCivicArrival").contains_position(at))

func _variant(key:StringName,start:int,count:int)->int:
	var p:int=_last.get(key,-1)
	var pick:=_rng.randi_range(start,start+count-1)
	if count>1 and pick==p:pick=start+((pick-start+_rng.randi_range(1,count-1))%count)
	_last[key]=pick
	return pick

func _on_contact(at:Vector3,hint:StringName,intensity:float)->void:
	if not _enabled or not _focused or not _app_active or not is_instance_valid(_actor):return
	if not bool(_actor.get("enabled")) or bool(_actor.get("sitting")) or not at.is_finite() or not is_finite(intensity):return
	# Guard duplicate physics notifications, not natural running strides.
	if _contact_clock<.085:return
	_contact_clock=0.0
	var strength:=clampf(intensity,0.,1.)
	var wet:=hint==&"water"
	var kind:=&"water" if wet else material_at(at)
	var heavy:=strength>=.66
	if wet:
		# Do not substitute a dry sound for a water contact or synthesize
		# a missing recording. Stop any previous shoe tail and stay silent.
		if _wet==null:
			_foot.stop();_foot.stream=null;_last_kind=&"water";return
		_foot.stream=_wet
	else:
		var options:Array=BANK.get(kind,BANK[&"earth"])
		var start:=3 if heavy and options.size()>3 else 0
		_foot.stream=options[_variant(StringName(str(kind)+str(start)),start,3)]
	# The short sample contains only one heel-to-toe contact. Single-voice output
	# precludes double/layered chimes even at sprint cadence. No resonant synth.
	_foot.pitch_scale=_rng.randf_range(.974,1.024)*(1.035 if heavy else 1.0)
	var material_gain:float=-3.5 if kind in [&"grass",&"rug"] else (-2.6 if kind==&"damp_earth" else (-1.6 if kind==&"earth" else 0.))
	_foot.volume_db=lerpf(-14.,-3.,strength)+material_gain+_rng.randf_range(-.55,.55)
	_foot.play()
	_last_kind=kind; _events+=1

# Legacy caller surface API; the physical result is independent of mute and
# of this audio node's process state. Chassis references the same map directly.
func damp_ground_weight(at:Vector3)->float:
	return _world_contact.damp_ground_weight(at) if _world_contact!=null else 0.

func material_at(at:Vector3)->StringName:
	return _world_contact.material_at(at) if _world_contact!=null else &"earth"

func outdoor_material_at(at:Vector3)->StringName:
	return _world_contact.outdoor_material_at(at) if _world_contact!=null else &"earth"
