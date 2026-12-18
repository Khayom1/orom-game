extends Node
## Runs only for an active nearby voice. Sample from physics; interpolate in playout.
const REACH_M := 28.0
const Echo=preload("res://game/yozgand/district_voice_echo.gd")
const SAMPLE_INTERVAL := 1.0/6.0
const MAX_DB := -1.0
const SILENT_DB := -80.0
const OPEN_HZ := 7600.0
var _previous:Dictionary = {}
var _geometry_world_id:=0
var _home_regions:Array = []
var _civic_regions:Array = []
var _bus_name:StringName
var _lp:AudioEffectLowPassFilter
var _room:AudioEffectReverb
var last_ray_count:=0

static func _silent(d:float) -> Dictionary:
	return {"distance_m":d,"gain_db":SILENT_DB,"cutoff_hz":OPEN_HZ,"occlusion":0.0,
			"listener_indoors":false,"source_indoors":false,"wet":0.0,"audible":false}

func _cache_home(home:Node3D)->void:
	var solid:=home.get_node_or_null("Static")
	if solid==null:return
	var slabs:Array[AABB]=[]
	# Authored family assets use horizontal floor boxes split per wing. Do not
	# treat the lot, veranda, gate or a family's whole bounding box as indoors.
	for c in solid.get_children():
		if not c is CollisionShape3D or not c.shape is BoxShape3D:continue
		var s:Vector3=c.shape.size
		var loc:Vector3=c.position
		if s.y>.56 or s.x<2.35 or s.z<2.35 or s.x>=16.0 or s.z>=16.0:continue
		if absf(loc.x)>=5.4 or absf(loc.z)>=5.4:continue
		var floor_y:=loc.y+s.y*.5
		slabs.append(AABB(Vector3(loc.x-s.x*.5,floor_y-.20,loc.z-s.z*.5),Vector3(s.x,3.35,s.z)))
	if not slabs.is_empty():_home_regions.append([home,slabs])

func _index_world(world:Node3D)->void:
	if _geometry_world_id==world.get_instance_id():return
	_geometry_world_id=world.get_instance_id(); _home_regions.clear(); _civic_regions.clear()
	var layer:=world.get_node_or_null("TwentyEnterableFamilyHomes")
	if layer:
		for child in layer.get_children():
			if child is Node3D and child.has_meta("household_id"):_cache_home(child)
	elif world.has_meta("household_id"):_cache_home(world)
	for path in ["CivicDestinations/school/Static/Hull1","CivicDestinations/clinic/Static/Hull1","CivicDestinations/shop/Collision/Shop_floor_4","CivicDestinations/mosque/PrayerHall"]:
		var node:=world.get_node_or_null(path)
		if is_instance_valid(node):_civic_regions.append(node)

func _indoors(world:Node3D,at:Vector3)->bool:
	for row:Array in _home_regions:
		var home:=row[0] as Node3D
		if not is_instance_valid(home) or home.global_position.distance_squared_to(at)>340.0:continue
		var p:=home.to_local(at)
		for slab:AABB in row[1]:
			if slab.has_point(p):return true
	for node:Node3D in _civic_regions:
		var local:=node.to_local(at)
		if local.y<-.25 or local.y>4.0:continue
		if node is CollisionShape3D and node.shape is BoxShape3D:
			var size:Vector3=node.shape.size
			if absf(local.x)<size.x*.5 and absf(local.z)<size.z*.5:return true
		elif node.name==&"PrayerHall" and absf(local.x)<4.0 and absf(local.z)<3.8:return true
	var panj:=world.get_node_or_null("PanjCivicArrival")
	if panj and panj.has_method("contains_position") and panj.call("contains_position",at):
		for art:Node3D in panj.get("art").values():
			if art.has_method("under_roof") and art.call("under_roof",at):
				var above:=at.y-float(art.call("floor_height_at",at))
				if above>=-.25 and above<=3.7:return true
	return false

static func _material_block(hit:Dictionary)->float:
	if hit.is_empty():return 0.0
	var body:=hit.get("collider") as CollisionObject3D
	if not is_instance_valid(body):return 1.
	var id:=body.shape_find_owner(int(hit.get("shape",-1)))
	if id<0:return 1.
	var node:=body.shape_owner_get_owner(id) as CollisionShape3D
	if is_instance_valid(node) and node.shape is BoxShape3D:
		var d:Vector3=node.shape.size
		# Thin vertical solid panes/fences transmit more than a masonry wall.
		if minf(d.x,d.z)<=.078 and maxf(d.x,d.z)>.5 and d.y>.4:return .70
	return 1.

func sample(world:Node3D,listener_ear:Vector3,source_mouth:Vector3,excluded:Array=[]) -> Dictionary:
	last_ray_count=0
	if not is_instance_valid(world) or not world.is_inside_tree() or not listener_ear.is_finite() or not source_mouth.is_finite():return _silent(REACH_M)
	var distance:=listener_ear.distance_to(source_mouth)
	if distance>=REACH_M:return _silent(distance)
	_index_world(world)
	var inside_listener:=_indoors(world,listener_ear)
	var inside_source:=_indoors(world,source_mouth)
	var delta:=source_mouth-listener_ear
	var side:=Vector3(-delta.z,0,delta.x).normalized()
	if side.length_squared()<.1:side=Vector3.RIGHT
	var space:=world.get_world_3d().direct_space_state
	var skip:Array[RID]=[]
	for obj in excluded:
		if typeof(obj)==TYPE_RID:skip.append(obj)
	var block:=0.
	if distance>.25:
		var query:=PhysicsRayQueryParameters3D.new()
		query.exclude=skip
		query.hit_from_inside=true
		query.collide_with_areas=false
		var i:=0
		for offset:Vector3 in [Vector3.ZERO,side*.22+Vector3.UP*.10,-side*.22-Vector3.UP*.12]:
			query.from=listener_ear+offset
			query.to=source_mouth+offset
			block+=_material_block(space.intersect_ray(query))*(.50 if i==0 else .25)
			i+=1
		last_ray_count=3
	var boundary:=inside_listener!=inside_source
	var loss:=linear_to_db(1.0/maxf(1.,distance))
	var fade:=1.-smoothstep(REACH_M-6.0,REACH_M,distance)
	var gain:=MAX_DB+loss+linear_to_db(maxf(.0001,fade))-14.0*block-(2.0 if boundary else 0.0)
	var air:=lerpf(OPEN_HZ,6200.0,clampf(distance/REACH_M,0.,1.))
	if boundary:air*=.90
	var cutoff:=exp(lerpf(log(air),log(950.),block))
	return {"distance_m":distance,"gain_db":clampf(gain,SILENT_DB,MAX_DB),"cutoff_hz":cutoff,
			"occlusion":block,"listener_indoors":inside_listener,"source_indoors":inside_source,
			"wet":(.105 if inside_source else .075) if inside_listener else (0.025 if inside_source else 0.),
			"audible":gain>SILENT_DB}

func smooth_profile(target:Dictionary,dt:float)->Dictionary:
	if _previous.is_empty():_previous=target.duplicate();return _previous
	var w:=1.-exp(-clampf(dt,0.,.5)/.105)
	var gain:=lerpf(float(_previous.gain_db),float(target.gain_db),w)
	var wet:=lerpf(float(_previous.wet),float(target.wet),w)
	var hz:=exp(lerpf(log(float(_previous.cutoff_hz)),log(float(target.cutoff_hz)),w))
	_previous=target.duplicate()
	_previous.gain_db=gain;_previous.wet=wet;_previous.cutoff_hz=hz
	return _previous

func _ensure_bus()->void:
	if _lp!=null:return
	var speakers:=Echo.bus()
	_bus_name=StringName("OromProximity_"+str(get_instance_id()))
	AudioServer.add_bus()
	var index:=AudioServer.bus_count-1
	AudioServer.set_bus_name(index,_bus_name);AudioServer.set_bus_send(index,speakers)
	_lp=AudioEffectLowPassFilter.new()
	_lp.db=AudioEffectFilter.FILTER_12DB
	_lp.resonance=.5
	_room=AudioEffectReverb.new()
	_room.room_size=.23;_room.predelay_msec=13.;_room.damping=.72;_room.dry=1.;_room.wet=0.
	AudioServer.add_bus_effect(index,_lp)
	AudioServer.add_bus_effect(index,_room)

func apply_voice(player:AudioStreamPlayer3D,profile:Dictionary,source_mouth:Vector3)->void:
	if not is_instance_valid(player) or not source_mouth.is_finite():return
	_ensure_bus()
	player.bus=_bus_name
	player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.attenuation_filter_db=0.
	player.max_distance=0.
	player.volume_db=float(profile.gain_db)
	if player.is_inside_tree():player.global_position=source_mouth
	_lp.cutoff_hz=float(profile.cutoff_hz);_room.wet=float(profile.wet)

func _exit_tree()->void:
	if _bus_name!=&"":
		var index:=AudioServer.get_bus_index(_bus_name)
		if index>0:AudioServer.remove_bus(index)
	_bus_name=&"";_lp=null;_room=null;_previous.clear()
