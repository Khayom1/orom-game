extends Node
## Local audio for the inland visit only. Player movement remains the sole foot clock.
const VILLAGE := preload("res://game/yozgand/yozgand.json")
const CIVIC := preload("res://game/yozgand/civic.json")
const RURAL := preload("res://game/rural_layout.gd")
const PANJ := preload("res://game/yozgand/panj_civic_arrival.gd")
const WIND := preload("res://assets/yozgand_sound/inland_wind.ogg")
const BIRDS := [preload("res://assets/audio/bird_recorded.ogg"), preload("res://assets/audio/bird_recorded_1.ogg")]
const WET := preload("res://assets/audio/step_water.ogg")
const BANK := {
	&"paving": [preload("res://assets/yozgand_sound/hard0.wav"), preload("res://assets/yozgand_sound/hard1.wav"), preload("res://assets/yozgand_sound/hard2.wav"), preload("res://assets/yozgand_sound/hard3.wav"), preload("res://assets/yozgand_sound/hard4.wav"), preload("res://assets/yozgand_sound/hard5.wav")],
	&"boards": [preload("res://assets/yozgand_sound/wood0.wav"), preload("res://assets/yozgand_sound/wood1.wav"), preload("res://assets/yozgand_sound/wood2.wav"), preload("res://assets/yozgand_sound/wood3.wav"), preload("res://assets/yozgand_sound/wood4.wav"), preload("res://assets/yozgand_sound/wood5.wav")],
	&"rug": [preload("res://assets/yozgand_sound/soft0.wav"), preload("res://assets/yozgand_sound/soft1.wav"), preload("res://assets/yozgand_sound/soft2.wav"), preload("res://assets/yozgand_sound/soft3.wav"), preload("res://assets/yozgand_sound/soft4.wav"), preload("res://assets/yozgand_sound/soft5.wav")],
	&"gravel": [preload("res://assets/yozgand_sound/soil0.wav"), preload("res://assets/yozgand_sound/soil1.wav"), preload("res://assets/yozgand_sound/soil2.wav"), preload("res://assets/yozgand_sound/soil3.wav"), preload("res://assets/yozgand_sound/soil4.wav"), preload("res://assets/yozgand_sound/soil5.wav")],
	&"earth": [preload("res://assets/yozgand_sound/earth0.wav"), preload("res://assets/yozgand_sound/earth1.wav"), preload("res://assets/yozgand_sound/earth2.wav"), preload("res://assets/yozgand_sound/earth3.wav"), preload("res://assets/yozgand_sound/earth4.wav"), preload("res://assets/yozgand_sound/earth5.wav")],
	&"grass": [preload("res://assets/yozgand_sound/grass0.wav"), preload("res://assets/yozgand_sound/grass1.wav"), preload("res://assets/yozgand_sound/grass2.wav")],
}
var _hydrology:Node3D
var _land:Node3D
var _actor:CharacterBody3D
var _period:Callable
var _foot:=AudioStreamPlayer.new()
var _wind:=AudioStreamPlayer.new()
var _bird:=AudioStreamPlayer3D.new()
var _rng:=RandomNumberGenerator.new()
var _last:Dictionary={}
# Fixed authored bounds: the district has long roads, but only local segments
# participate in a footprint query. Preserve authored order for nearest ties.
const ROAD_BIN_M := 32.0
var _road_bins:Dictionary={}
var _empty_road_bin:Array=[]
var _fields:Array=[]
var _homes:Array=[]
var _village_civic:Array=[]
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

func setup(land:Node3D, actor:CharacterBody3D)->void:
	if is_instance_valid(_actor) or land==null or actor==null or not actor.has_signal("stepped"):return
	_land=land; _actor=actor
	_hydrology=land.get_node_or_null("DocumentedWaterPoints")
	_rng.randomize()
	_foot.name="ShoeContact"; _wind.name="InlandWind"; _bird.name="Sparrow"
	add_child(_foot); add_child(_wind); add_child(_bird)
	# An imported no-loop asset can be shared by other scenes. Never modify it.
	var loop:=WIND.duplicate() as AudioStreamOggVorbis
	loop.loop=true; _wind.stream=loop; _wind.volume_db=-58.0
	_bird.max_distance=44.0; _bird.unit_size=8.0
	_compile_geometry()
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
	for track in [_foot,_bird,_wind]:
		if is_instance_valid(track):
			track.stop()
			track.stream=null

func _process(delta:float)->void:
	if not is_instance_valid(_actor) or not is_instance_valid(_land):return
	_contact_clock+=delta
	_room_clock-=delta
	if _room_clock<=0.0:
		_room_clock=.30
		_room=not _shelter_material(_actor.global_position).is_empty()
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
		_foot.stream=WET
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

func _vec(p:Array)->Vector2:return Vector2(p[0],p[1])

func _compile_geometry()->void:
	for r in VILLAGE.data.roads:
		var major:bool=str(r.kind) in ["primary","secondary","trunk"]
		var track:bool=str(r.kind) in ["track","path","service","footway"]
		for i in range(r.points.size()-1):
			var a:=_vec(r.points[i])
			var b:=_vec(r.points[i+1])
			var half:=float(r.width_m)*.5
			var seg:=[a,b,half,&"paving" if major else (&"earth" if track else &"gravel")]
			var padding:=Vector2.ONE*(half+.45)
			var lo:=Vector2i(((a.min(b)-padding)/ROAD_BIN_M).floor())
			var hi:=Vector2i(((a.max(b)+padding)/ROAD_BIN_M).floor())
			for z in range(lo.y,hi.y+1):
				for x in range(lo.x,hi.x+1):
					var cell:=Vector2i(x,z)
					if not _road_bins.has(cell):_road_bins[cell]=[]
					_road_bins[cell].append(seg)
	for f in VILLAGE.data.fields:
		var polygon:=PackedVector2Array()
		for a in f.polygon:polygon.append(_vec(a))
		_fields.append([Rect2(polygon[0],Vector2.ZERO),polygon])
		for p in polygon:_fields[-1][0]=_fields[-1][0].expand(p)
	var homes:=_land.get_node_or_null("TwentyEnterableFamilyHomes")
	if homes:
		for home:Node3D in homes.get("houses").values():
			var solid:=home.get_node_or_null("Static")
			var slabs:Array=[]
			if solid:
				for c in solid.get_children():
					if not c is CollisionShape3D or not c.shape is BoxShape3D:continue
					var size:Vector3=c.shape.size; var loc:Vector3=c.position
					# Actual authored horizontal room slabs incl. offset/L-shaped wings.
					# Exclude the much larger lot, veranda steps and outbuildings.
					if size.y<=.56 and size.x>=2.35 and size.z>=2.35 and size.x<16 and size.z<16 and absf(loc.x)<5.4 and absf(loc.z)<5.4:
						slabs.append(Rect2(Vector2(loc.x-size.x*.5,loc.z-size.z*.5),Vector2(size.x,size.z)))
			var wet_rooms:Array=[]
			for room in ["Kitchen","Bathroom"]:
				var anchor:=home.get_node_or_null("Anchors/"+room) as Node3D
				if anchor:wet_rooms.append(Vector2(anchor.position.x,anchor.position.z))
			_homes.append([home,slabs,wet_rooms])
	for site in CIVIC.data:
		var node:=_land.get_node_or_null("CivicDestinations/"+str(site.id)) as Node3D
		if not node:continue
		var floor_node:Node3D
		match str(site.id):
			"school","clinic": floor_node=node.get_node_or_null("Static/Hull1")
			"shop": floor_node=node.get_node_or_null("Collision/Shop_floor_4")
			"mosque": floor_node=node.get_node_or_null("PrayerHall")
		if floor_node:_village_civic.append([str(site.id),floor_node])

func _shelter_material(at:Vector3)->StringName:
	for group in _homes:
		var home:Node3D=group[0]
		if home.global_position.distance_squared_to(at)>260.:continue
		var loc:=home.to_local(at); var q:=Vector2(loc.x,loc.z)
		# Avoid classifying a jumper above the roof as sheltered.
		if loc.y<-.45 or loc.y>float(home.get_meta("orom_floors",1))*3.5:continue
		for r:Rect2 in group[1]:
			if not r.has_point(q):continue
			for wet:Vector2 in group[2]:
				if loc.y<2.6 and wet.distance_squared_to(q)<2.:return &"paving"
			return &"boards"
	for row in _village_civic:
		var area:Node3D=row[1]; var q:=area.to_local(at)
		if q.y<-.55 or q.y>4.:continue
		if area is CollisionShape3D:
			var sz:Vector3=area.shape.size
			if absf(q.x)<sz.x*.5 and absf(q.z)<sz.z*.5:return &"paving"
		elif str(row[0])=="mosque" and absf(q.x)<4.0 and absf(q.z)<3.8:return &"rug"
	var panj:=_land.get_node_or_null("PanjCivicArrival")
	if panj and panj.contains_position(at):
		for building in panj.art.values():
			if building.under_roof(at) and absf(float(building.floor_height_at(at))-at.y)<1.4:return &"paving"
	return &""

# Shared by grounded feet and tire contacts. No extra ray, no global rain.
func damp_ground_weight(at:Vector3)->float:
	return _hydrology.damp_ground_weight(at) if is_instance_valid(_hydrology) else 0.

func material_at(at:Vector3)->StringName:
	var inside:=_shelter_material(at)
	if not inside.is_empty():return inside
	return outdoor_material_at(at)

func outdoor_material_at(at:Vector3)->StringName:
	# Tire contacts use the same outdoor map as footsteps. No audio state,
	# shelter-room traversal or physics query is involved.
	var p:=Vector2(at.x,at.z)
	var panj:=_land.get_node_or_null("PanjCivicArrival")
	if panj and panj.contains_position(at):
		var local:Vector3=panj.to_local(at)+PANJ.LEGACY_ARRIVAL
		var place:=Vector2(local.x,local.z)
		for lane in RURAL.CHASHMASOR_STREETS:
			for i in range(lane.points.size()-1):
				var a:Vector3=lane.points[i]; var b:Vector3=lane.points[i+1]
				if Geometry2D.get_closest_point_to_segment(place,Vector2(a.x,a.z),Vector2(b.x,b.z)).distance_to(place)<float(lane.width)+.1:return &"paving"
		for path in RURAL.CHASHMASOR_WALKS:
			if Geometry2D.get_closest_point_to_segment(place,path[0],path[1]).distance_to(place)<1.15:return &"paving"
		if Vector2(local.x-280.,local.z-1572.).length()<4.15:return &"paving"
		return &"grass" if place.y>1540. and absf(place.x-280.)<28. else &"earth"
	var best:=INF; var result:StringName=&""
	for seg in _road_bins.get(Vector2i((p/ROAD_BIN_M).floor()),_empty_road_bin):
		var d:=Geometry2D.get_closest_point_to_segment(p,seg[0],seg[1]).distance_to(p)
		var half:float=seg[2]
		var nd:=d/half
		if d<=half+.45 and nd<best:
			best=nd
			result=seg[3] if d<=half else &"gravel"
	if not result.is_empty():return result
	var corridor:=_land.get_node_or_null("YozgandToPanjRealRoad")
	if corridor and not corridor.widths.is_empty():
		var c:Vector3=corridor.nearest(p)
		if c.is_finite():
			var i:=clampi(corridor.station.bsearch(c.x)-1,0,corridor.widths.size()-1)
			if c.z<=float(corridor.widths[i]):return &"paving"
			if c.z<=float(corridor.widths[i])+1.2:return &"gravel"
	if damp_ground_weight(at)>.3:return &"damp_earth"
	for f in _fields:
		if f[0].has_point(p) and Geometry2D.is_point_in_polygon(p,f[1]):return &"grass"
	return &"earth"
