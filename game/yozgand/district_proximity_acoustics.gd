extends Node
## Plain nearby voice for both two- and three-person play.
## Only distance matters: no room, wall, cabin, directional or EQ effect.
const REACH_M:=28.0
const Echo=preload("res://game/yozgand/district_voice_echo.gd")
const MAX_DB:=-1.0
const SILENT_DB:=-80.0
var _previous:Dictionary={}
var _bus_name:StringName

static func distance_profile(metres:float)->Dictionary:
	if not is_finite(metres) or metres>=REACH_M:
		return {"distance_m":REACH_M,"gain_db":SILENT_DB,"audible":false}
	var range_fade:=1.-smoothstep(REACH_M-6.0,REACH_M,metres)
	var level:=range_fade/sqrt(maxf(1.,metres))
	return {"distance_m":metres,"gain_db":clampf(MAX_DB+linear_to_db(maxf(.0001,level)),SILENT_DB,MAX_DB),"audible":true}

func sample(_world:Node3D,listener:Vector3,source:Vector3,_excluded:Array=[]) -> Dictionary:
	if not listener.is_finite() or not source.is_finite():return distance_profile(INF)
	return distance_profile(listener.distance_to(source))

func smooth_profile(target:Dictionary,dt:float)->Dictionary:
	var weight:=1.-exp(-clampf(dt,0.,.5)/.08)
	var previous_db:=float(_previous.get("gain_db",target.gain_db))
	_previous=target.duplicate()
	_previous.gain_db=lerpf(previous_db,float(target.gain_db),weight)
	return _previous

func _ensure_bus()->void:
	if _bus_name!=&"" and AudioServer.get_bus_index(_bus_name)>=0:return
	var speakers:=Echo.bus()
	_bus_name=StringName("OromProximity_"+str(get_instance_id()))
	AudioServer.add_bus()
	var index:=AudioServer.bus_count-1
	AudioServer.set_bus_name(index,_bus_name)
	# One common safety limiter and speaker-echo reference, no reverb/filter
	# on the individual voice tracks.
	AudioServer.set_bus_send(index,speakers)

func apply_voice(player:AudioStreamPlayer3D,profile:Dictionary,source:Vector3)->void:
	if not is_instance_valid(player) or not source.is_finite():return
	_ensure_bus()
	player.bus=_bus_name
	player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.attenuation_filter_db=0.
	player.panning_strength=0.
	player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	player.max_distance=0.
	player.volume_db=float(profile.gain_db)
	# A non-positional game voice must not use a world reverb bus/Area3D.
	player.area_mask=0

func _exit_tree()->void:
	if _bus_name!=&"":
		var index:=AudioServer.get_bus_index(_bus_name)
		if index>0:AudioServer.remove_bus(index)
	_bus_name=&""
	_previous.clear()
