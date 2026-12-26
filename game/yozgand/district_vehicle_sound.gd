extends Node3D
## Vehicle audio reads, but never changes, physics and seat authority.
## All mix and lifecycle are local. Player/UI audio and Master stay untouched.
const BASE:="res://assets/yozgand_astra_audio/"
const LOOPS:=["engine_idle","engine_mid","engine_load","tire_asphalt","tire_gravel","skid"]
const ONESHOTS:=["engine_start","brake","horn","door_open","door_close","impact_metal","impact_wood","impact_masonry","impact_earth"]
const Catalog=preload("world_contact_catalog.gd")
const MATERIALS:=[&"metal",&"wood",&"masonry",&"earth"]
# Existing CC0 recorded road-car horn (sources.json), not a generated beep.
const HORN_PITCH:=.88
const HORN_DB:=-7.
const HORN_OFFSET:=Vector3(0.,.40,-1.82)
var vehicle:RigidBody3D
var _road:Callable
var _players:Dictionary={}
var _fx:Array[AudioStreamPlayer3D]=[]
var _horn:AudioStreamPlayer3D
var _banks:Dictionary={}
var _fx_slot:=0
var _enabled:=true
var _focused:=true
var _app_active:=true
var _seat:=-1
var _managed_parking:=false
var _engine_live:=false
var _bmw:=false
var _shift_dip:=0.
var _running_gear:=0
var _peer_engine:Dictionary={}
var _peer_engine_at:=-1
var _horn_wait:=0.
var _impact_wait:=0.
var _brake_wait:=0.
var _road_wait:=0.
var _last_speed:=0.
var _last_brake:=0.
var _surface:StringName=&"earth"
var _last_hit:Dictionary={}
var _fired:Dictionary={}
var _mix:Dictionary={}
# These collision shapes already exist. Cedar bench seats and the thin
# upper wire panels of the power compound have explicit acoustic tags;
# foundations and unspecified mixed-material walls retain ordinary masonry.
const SITE_CONTACTS:={
	"CivicDestinations/bus/Solids/C13":&"wood",
	"CivicDestinations/bus/Solids/C16":&"wood",
	"CivicDestinations/power/Static/Hull9":&"metal",
	"CivicDestinations/power/Static/Hull11":&"metal",
	"CivicDestinations/power/Static/Hull13":&"metal",
	"CivicDestinations/power/Static/Hull15":&"metal",
}

static func tag_authored_sites(world:Node3D,solo:=false)->void:
	if solo:
		Catalog.tag_yozgand(world)
		var panj:Node=world.get("panj")
		if is_instance_valid(panj):panj.enable_solo_contact_catalog()
		return
	for path:String in SITE_CONTACTS:
		var solid:=world.get_node_or_null(path) as CollisionShape3D
		if solid!=null:solid.set_meta("impact_material",SITE_CONTACTS[path])


func setup(car:RigidBody3D, road_query:Callable)->void:
	vehicle=car
	_bmw=(car.get("model_key")=="bmw_m5_cs")
	_road=road_query
	for key:String in LOOPS+ONESHOTS:
		var path:=BASE+key+".ogg"
		if not ResourceLoader.exists(path,"AudioStream"):continue
		var source:=load(path) as AudioStreamOggVorbis
		if source==null:continue
		if key in LOOPS:
			var clip:=source.duplicate() as AudioStreamOggVorbis
			clip.loop=true
			var stream:=_make_player(key)
			stream.stream=clip
			stream.volume_db=-65.
			_players[key]=stream
		else:_banks[key]=source
	for i in 3:
		_fx.append(_make_player("ContactVoice"+str(i)))
	# A horn must never be stolen by a collision/door sound or inherit a
	# point voice's velocity after a teleport. Keep one car-relative emitter.
	if _banks.has("horn"):
		_horn=_make_player("HornEmitter",false)
		_horn.stream=_banks["horn"]
		_horn.position=HORN_OFFSET
		_horn.volume_db=HORN_DB
		_horn.pitch_scale=HORN_PITCH
	set_process(not _players.is_empty())

func _make_player(label:String,doppler:=true)->AudioStreamPlayer3D:
	var player:=AudioStreamPlayer3D.new()
	player.name=label
	player.unit_size=3.8
	player.max_distance=43.
	player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP if doppler else AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	player.panning_strength=.63
	add_child(player)
	if label.begins_with("engine"):
		player.position=Vector3(0.,.42,1.45) if is_instance_valid(vehicle) and vehicle.model_key=="porsche_911_gt3_rs" else Vector3(0.,.42,-1.45)
	return player

# Keep each existing source; an acoustic view change never restarts a loop or
# creates a duplicate. The scene-private bus filters the physical exterior.
func set_exterior_bus(bus:StringName)->void:
	for p:AudioStreamPlayer3D in _players.values():p.bus=bus
	for p:AudioStreamPlayer3D in _fx:p.bus=bus
	if is_instance_valid(_horn):_horn.bus=bus

func is_audible()->bool:return _enabled and _focused and _app_active

func set_enabled(value:bool)->void:
	_enabled=value
	if not is_audible():_stop_all()
	elif _seat>=0:set_process(true)

func _notification(what:int)->void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:_focused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_focused=true
		NOTIFICATION_APPLICATION_PAUSED:_app_active=false
		NOTIFICATION_APPLICATION_RESUMED:_app_active=true
		_:return
	if not is_audible():_stop_all()

func _stop_all()->void:
	for p:AudioStreamPlayer3D in _players.values():p.stop()
	for p:AudioStreamPlayer3D in _fx:p.stop()
	if is_instance_valid(_horn):_horn.stop()
	_engine_live=false

func _exit_tree()->void:
	_stop_all()
	for p:AudioStreamPlayer3D in _players.values():p.stream=null
	for p:AudioStreamPlayer3D in _fx:p.stream=null
	if is_instance_valid(_horn):_horn.stream=null
	_road=Callable()

func boarded(seat:int,at:Vector3)->void:
	_managed_parking=true
	_seat=seat
	set_process(true)
	_play("door_close",at,-9.,1.)
	if seat==0:_engine_live=false

func start_parked()->void:
	_managed_parking=true
	set_process(false)

func update_peer_engine(value:Dictionary)->void:
	_peer_engine=value
	_peer_engine_at=Time.get_ticks_msec()

func left(at:Vector3)->void:
	_peer_engine={};_peer_engine_at=-1
	_seat=-1
	_play("door_open",at,-9.,1.)
	_horn_wait=0.

func horn()->void:
	if _seat!=0 or _horn_wait>0. or not is_audible() or not is_instance_valid(_horn):return
	if _horn.playing:return
	_horn_wait=.58
	_horn.play()
	_fired["horn"]=int(_fired.get("horn",0))+1

func _play(key:String,at:Vector3,db:float,pitch:float)->void:
	if not is_audible() or not _banks.has(key) or _fx.is_empty() or not at.is_finite():return
	# Three bounded voices; steadiest noise does not spawn per collision point.
	var p:AudioStreamPlayer3D=_fx[_fx_slot]
	_fx_slot=(_fx_slot+1)%_fx.size()
	for other:AudioStreamPlayer3D in _fx:
		if not other.playing:p=other;break
	p.global_position=at
	p.stream=_banks[key];p.volume_db=db;p.pitch_scale=pitch;p.play()
	_fired[key]=int(_fired.get(key,0))+1

func _smooth_layer(key:String,target:float,rate:float,pitch:float,delta:float)->void:
	_mix[key]=target
	var p:=_players.get(key) as AudioStreamPlayer3D
	if p==null:return
	if target>-55. and not p.playing:
		p.volume_db=-65.;p.play()
	p.volume_db=lerpf(p.volume_db,target,1.-exp(-rate*delta))
	p.pitch_scale=lerpf(p.pitch_scale,clampf(pitch,.65,2.15),1.-exp(-12.*delta))
	if target<=-60. and p.playing and p.volume_db< -57.:p.stop()

func _process(delta:float)->void:
	if not is_instance_valid(vehicle):return
	_horn_wait=maxf(0.,_horn_wait-delta)
	_impact_wait=maxf(0.,_impact_wait-delta)
	_brake_wait=maxf(0.,_brake_wait-delta)
	var hit:Dictionary=vehicle.take_vehicle_audio_hit()
	if not is_audible():return
	# Drain actual contacts even with an empty seat; the impact belongs at
	# the bumper, not to a player input or timer.
	if not hit.is_empty() and _impact_wait<=0.:
		_impact(hit)
	# Idle-parked Astra consumes no wheel/engine readback. Finish any departing
	# fade without doing a second physics state update.
	var live_peer:=_seat>0 and _peer_engine_at>=0 and Time.get_ticks_msec()-_peer_engine_at<1100
	var s:Dictionary=vehicle.get_vehicle_audio_state() if _seat==0 else (_peer_engine if live_peer else {})
	var running:bool=bool(s.get("engine",false)) and ((_seat==0 and not vehicle.freeze) or live_peer)
	var rpm:float=float(s.get("rpm",0.))
	var load_factor:=clampf(float(s.get("load",0.)),0.,1.)
	var overrun:=clampf(float(s.get("overrun",0.)),0.,1.)
	if running and not _engine_live:
		_play("engine_start",vehicle.to_global(Vector3(0.,.37,-1.35)),-13.,1.)
	_engine_live=running
	if _bmw:
		# One set of the actual bundled recordings. Keep the engine audible behind
		# glass, without turning up tyres, contacts, music, voice, or the global bus.
		var current_gear:=int(s.get("gear",0))
		if running and current_gear>0 and _running_gear>0 and current_gear!=_running_gear:_shift_dip=1.
		_running_gear=current_gear if running else 0
		_shift_dip=maxf(0.,_shift_dip-delta*5.8)
		var idx:=AudioServer.get_bus_index((_players.engine_idle as AudioStreamPlayer3D).bus) if _players.has("engine_idle") else -1
		var cabin_comp:=clampf(-AudioServer.get_bus_volume_db(idx)*.34,0.,6.8) if idx>0 else 0.
		var mid:=smoothstep(890.,1910.,rpm)
		var top:=smoothstep(1880.,4200.,rpm)
		var demand:=clampf(load_factor,0.,1.)
		var high_weight:=top*(.71+.29*demand)
		var sweep:=clampf((rpm-680.)/6500.,0.,1.)
		var shift_db:=-4.8*_shift_dip
		_engine_layer("engine_idle",1.-mid,.75+clampf((rpm-570.)/1970.,0.,.76),running,-13.+cabin_comp,delta)
		_engine_layer("engine_mid",mid*(1.-high_weight),.79+1.31*sweep,running,-17.+4.*demand-3.*overrun+cabin_comp+shift_db,delta)
		_engine_layer("engine_load",high_weight,.73+1.38*sweep,running,-17.+6.*demand-5.*overrun+cabin_comp+shift_db,delta)
	else:
		var low:=1.-smoothstep(940.,1510.,rpm)
		var high:=smoothstep(1740.,2940.,rpm)*(0.65+.35*load_factor)
		var middle:=maxf(0.,1.-low-high)
		_engine_layer("engine_idle",low,rpm/830.,running,-16.,delta)
		_engine_layer("engine_mid",middle,rpm/1350.,running,-21.+5.*load_factor-4.*overrun,delta)
		_engine_layer("engine_load",high,rpm/2610.,running,-21.+4.5*load_factor-3.*overrun,delta)
	var speed:float=float(s.get("speed",0.))
	if live_peer and s.get("velocity") is Vector3:speed=s.velocity.slide(Vector3.UP).length()
	var touching:bool=int(s.get("grounded",0))>=2
	var brake:float=float(s.get("brake",0.))
	var slip:float=float(s.get("slip",0.))
	_road_wait-=delta
	if touching and speed>.50 and _road_wait<=0. and _road.is_valid():
		_surface=StringName(str(_road.call(vehicle.global_position)))
		_road_wait=.14
	_tire_layers(speed,slip,touching,brake,delta)
	if touching and _last_speed>3.6 and brake>.54 and _last_brake<.36 and _brake_wait<=0.:
		_brake_wait=.65
		_play("brake",vehicle.to_global(Vector3(0.,-.14,-1.25)),-18.+clampf((_last_speed-4.)*.46,0.,7.),1.)
	_last_speed=speed;_last_brake=brake
	if _managed_parking and _seat<0 and _players.values().all(func(p:AudioStreamPlayer3D)->bool:return not p.playing):
		set_process(false)

func _engine_layer(key:String,weight:float,pitch:float,running:bool,base_gain:float,delta:float)->void:
	var desired:=base_gain+linear_to_db(weight) if running and weight>.025 else -65.
	_smooth_layer(key,desired,9.,pitch,delta)

func _tire_layers(speed:float,slip:float,touching:bool,brake:float,delta:float)->void:
	var gain:=lerpf(-39.,-15.,smoothstep(.72,15.5,speed))
	if not touching or speed<.64:gain=-65.
	var paving:=_surface in [&"paving",&"asphalt",&"boards"]
	_smooth_layer("tire_asphalt",gain if paving else -65.,11.,.68+speed*.026,delta)
	_smooth_layer("tire_gravel",gain-2. if not paving and gain>-60. else -65.,11.,.75+speed*.019,delta)
	var harsh:=touching and paving and speed>3.7 and slip>.29 and (brake>.22 or speed>6.4)
	_smooth_layer("skid",lerpf(-37.,-18.,smoothstep(.27,.77,slip)) if harsh else -65.,14.,.80+speed*.027,delta)

static func _impact_owner(collider:Object,shape:int)->Node:
	if not is_instance_valid(collider):return null
	var n:=collider as Node
	if collider is CollisionObject3D and shape>=0:
		var owners:PackedInt32Array=(collider as CollisionObject3D).get_shape_owners()
		if not owners.is_empty() and shape<128:
			var id:int=collider.shape_find_owner(shape)
			if id in owners:
				var named:=collider.shape_owner_get_owner(id) as Node
				if named!=null:n=named
	return n

static func _material_of_node(n:Node)->StringName:
	if not is_instance_valid(n):return &"masonry"
	var names:=[]
	var node:=n
	for _i in 6:
		if node==null:break
		var tagged:=StringName(str(node.get_meta("impact_material","")))
		if tagged in MATERIALS:return tagged
		names.append(str(node.name).to_lower())
		node=node.get_parent()
	var path:="/".join(names)
	if ["metal","steel","iron","guardrail","bollard","vehicle","astra","sarband","pipe","signpost","wirefence"].any(func(s:String):return path.contains(s)):return &"metal"
	if ["wood","timber","tree","trunk","veranda_post","pergola","bench","crate","bough"].any(func(s:String):return path.contains(s)):return &"wood"
	if ["terrain","ground","embankment","earth","land_","roadbed"].any(func(s:String):return path.contains(s)):return &"earth"
	return &"masonry"

static func material_of(collider:Object,shape:int=-1)->StringName:
	return _material_of_node(_impact_owner(collider,shape))

static func describe_contact(collider:Object,shape:int)->Dictionary:
	var n:=_impact_owner(collider,shape)
	if is_instance_valid(n):
		var source:StringName=n.get_meta(Catalog.SOURCE,Catalog.UNKNOWN)
		if source!=Catalog.UNKNOWN:return {"source":source,"material":n.get_meta(Catalog.MATERIAL,&"masonry")}
		# Don't guess members of a reviewed mixed terminal body by mesh name.
		if collider.has_meta(Catalog.COMPOUND):return {"source":Catalog.UNKNOWN,"material":&"masonry"}
	# Backward compatibility for existing terrain, timber and loose cargo
	# outside this authored catalog. Never reports a guessed source ID.
	return {"source":Catalog.UNKNOWN,"material":_material_of_node(n)}

func _impact(hit:Dictionary)->void:
	var speed:float=float(hit.get("speed",0.))
	var at:Vector3=hit.get("at",Vector3.INF)
	if not is_finite(speed) or speed<.86 or not at.is_finite():return
	var obj:=instance_from_id(int(hit.get("id",0)))
	var shape:=int(hit.get("shape",-1))
	var kind:StringName
	var solo:=bool(vehicle.get("solo_ceramic_contacts"))
	var source:=Catalog.UNKNOWN
	if solo:
		var result:=describe_contact(obj,shape)
		kind=result.material;source=result.source
	else:kind=material_of(obj,shape)
	_impact_wait=.24
	_play("impact_"+str(kind),at,lerpf(-25.,-8.,smoothstep(.86,8.6,speed)),lerpf(.87,1.12,smoothstep(.86,8.6,speed)))
	_last_hit={"material":kind,"speed":speed,"world":at}
	if solo:
		_last_hit.source=source
		_last_hit.shape=shape
		_last_hit.collider_id=int(hit.get("id",0))

func diagnostic()->Dictionary:
	return {"seat":_seat,"mix":_mix.duplicate(true),"hits":_last_hit.duplicate(true),"events":_fired.duplicate(true),"asset_voices":_players.size()+_banks.size(),"audible":is_audible()}
