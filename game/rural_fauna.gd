extends Node3D
## Four persistent pasture identities. Near animals use physical capsules;
## distant records keep needs and bounded travel without invisible physics.
const Layout=preload("res://game/rural_layout.gd")
const Goat=preload("res://game/rural_goat.gd")
const Model=preload("res://game/model.gd")
const Navigation=preload("res://game/fauna_quality_navigation.gd")
const FaunaAudio=preload("res://game/fauna_quality_audio.gd")
const REGION:=Rect2(338,1342,80,90)
const REFUGE:=Vector2(357,1367)
const STATES:=["walk","graze","drink","rest","shelter","flee"]
const LOAD_DISTANCE:=64.0
const UNLOAD_DISTANCE:=76.0
var player:Node3D
var climate:RefCounted
var stream:Node3D
var observers:Array[Vector3]=[]
var records:Array=[]
var bodies:Dictionary={}
var clock:=0.0
var visuals_enabled:=true
var conditions:Dictionary={"hour":12.0,"rain":0.0,"wind":.2,"shelter":false}
var _replica:=false
var _timer:=0.0
var _refuge:Node3D
var _roof_y:=0.0
# Disposable simulation aids deliberately stay outside the v1 save/LAN rows.
var _navigation:Dictionary={}
var _arrival_seen:Dictionary={}
var _dwell:Dictionary={}
var _flee_reconsider:Dictionary={}
var _moving_vehicles:Array[Vector3]=[]
var audio:Node3D

func setup(observer:Node3D,climate_model:RefCounted,terrain_stream:Node3D) -> void:
	player=observer;climate=climate_model;stream=terrain_stream
	if records.is_empty():restore_state(default_state())
	if player!=null:observers=[player.global_position]
	if climate!=null:apply_conditions(climate.conditions)
	add_to_group("orom_fauna_manager")
	add_to_group("orom_map_provider")
	if audio==null:
		audio=FaunaAudio.new();audio.name="PastureAudio";add_child(audio)
		var parent:=get_parent()
		var soundscape:Variant=parent.get("soundscape") if parent!=null else null
		audio.setup(player,bool(soundscape.enabled) if soundscape is Node else true)

func ground(at:Vector3) -> Vector3:
	return Vector3(at.x,Layout.walk_height(at.x,at.z)+.018,at.z)

func default_state() -> Dictionary:
	var goats:Array=[]
	for i in 4:
		var at:=ground(Vector3(365+(i%2)*4,0,1380+floori(i/2.0)*5))
		goats.append({"id":"pasture_%02d"%(i+1),"index":i,"position":at,"goal":at,"velocity":Vector3.ZERO,
			"state":"graze","hunger":.35+float(i)*.09,"thirst":.28+float(i)*.07,"fatigue":.15,
			"phase":float(i)*1.7,"yaw":float(i)*.65,"until":6.0+float(i)*2.0,"arrived":true})
	return {"version":1,"clock":0.0,"goats":goats}

func set_observers(values:Array) -> void:
	observers.clear()
	for value in values:
		if value is Vector3 and Layout.contains_position(value,6) and observers.size()<8:observers.append(value)
	if observers.is_empty() and is_instance_valid(player):observers.append(player.global_position)

func observer_distance(at:Vector3) -> float:
	var value:=INF
	for observer in observers:value=minf(value,Vector2(at.x-observer.x,at.z-observer.z).length())
	return value

func apply_conditions(value:Dictionary) -> void:
	conditions=value.duplicate()

func _physics_process(delta:float) -> void:
	if records.is_empty():return
	if not _replica:clock+=delta
	_timer+=delta
	if _timer<.20:return
	var elapsed:=minf(_timer,.5);_timer=0.0
	_reconcile()
	if audio!=null:audio.update_context(records,bodies.keys(),conditions,elapsed)
	if _replica:return
	_moving_vehicles.clear()
	for car in get_tree().get_nodes_in_group("orom_vehicle"):
		if car is Node3D and car.has_method("movement_speed") and car.movement_speed()>.15:_moving_vehicles.append(car.global_position)
	for row:Dictionary in records:
		row.phase=float(row.phase)+elapsed
		_observe_arrival(row)
		_update_needs(row,elapsed)
		var shelter:=_wants_shelter()
		if shelter and row.state!="shelter":_set_goal(row,"shelter",shelter_point(int(row.index)),20.0)
		elif not shelter and row.state=="shelter":_choose(row)
		var threat:=_near_person(row.position,2.2)
		if threat.is_finite() and row.state!="shelter":
			# Hold a real escape target briefly instead of moving it every 200 ms.
			if row.state!="flee" or clock>=float(_flee_reconsider.get(row.id,0.0)):_flee(row,threat)
		elif bool(row.arrived) and clock>=float(row.until):_choose(row)
		elif not shelter and row.state not in ["drink","flee"] and float(row.thirst)>.92:
			_set_goal(row,"drink",drink_point(int(row.index)),65.0)
		if not bodies.has(row.id):
			_logical_move(row,elapsed)
		else:
			var goat:CharacterBody3D=bodies[row.id]
			if not _navigation.has(row.id):_navigation[row.id]=Navigation.new()
			_navigation[row.id].tick(goat,_travel_target(row),elapsed,_path_supported.bind(row))

func _near_person(at:Vector3,radius:float) -> Vector3:
	var closest:=Vector3.INF
	var best:=radius
	for observer in observers:
		var distance:=Vector2(at.x-observer.x,at.z-observer.z).length()
		if distance<best:best=distance;closest=observer
	return closest

func _wants_shelter() -> bool:
	var hour:=fposmod(float(conditions.get("hour",12.0)),24.0)
	return bool(conditions.get("shelter",false)) or bool(conditions.get("night",false)) or hour<5.5 or hour>=20.0 or float(conditions.get("rain",0.0))>.08 or float(conditions.get("wind",.2))>.73

func _flee(row:Dictionary,threat:Vector3) -> void:
	var away:Vector3=row.position-threat;away.y=0
	if away.length_squared()<.0025:
		var angle:=float(row.index)*1.7+float(row.yaw)
		away=Vector3(cos(angle),0,sin(angle))
	away=away.normalized()
	# Try a small bounded fan, retaining dry land and the refuge's real posts.
	# All samples are arithmetic; no distant invisible body or ray is created.
	var target:Vector3=row.position
	for angle in [0.0,.65,-.65,1.3,-1.3,PI]:
		var candidate:Vector3=row.position+away.rotated(Vector3.UP,angle)*5.0
		candidate.x=clampf(candidate.x,REGION.position.x+1.0,REGION.end.x-1.0)
		candidate.z=clampf(candidate.z,REGION.position.y+1.0,REGION.end.y-1.0)
		candidate=ground(candidate)
		if _path_supported(row.position,candidate,row):target=candidate;break
	_set_goal(row,"flee",target,4.0)
	_flee_reconsider[row.id]=clock+.8

func shelter_point(index:int) -> Vector3:
	return ground(Vector3(REFUGE.x+(-.85 if index%2==0 else .85),0,REFUGE.y+(-.8 if index<2 else .8)))

func drink_point(index:int) -> Vector3:
	# West of the surveyed channel, with the muzzle reaching real exposed water.
	var z:=1361.0+float(index)*1.3
	var center:=385.0+(z-1325.0)/90.0*30.0
	return ground(Vector3(center-1.95,0,z))

func _set_goal(row:Dictionary,state:String,at:Vector3,duration:float) -> void:
	_dwell[row.id]=duration
	if row.state==state and bool(row.arrived) and (row.goal as Vector3).distance_squared_to(at)<.0001:
		# Renew an arrived night/refuge stay without a false walking transition.
		row.until=clock+duration;return
	row.state=state;row.goal=at;row.arrived=false;row.until=clock+duration
	_arrival_seen[row.id]=false
	if _navigation.has(row.id):_navigation[row.id].reset()

func _observe_arrival(row:Dictionary) -> void:
	var arrived:bool=row.arrived
	if arrived and not bool(_arrival_seen.get(row.id,arrived)):
		# Activity time belongs to actual eating/rest/drinking, not the commute.
		row.until=maxf(float(row.until),clock+float(_dwell.get(row.id,_activity_duration(row))))
	_arrival_seen[row.id]=arrived

func _activity_duration(row:Dictionary) -> float:
	match str(row.state):
		"drink":return 65.0
		"shelter":return 20.0
		"rest":return 12.0
		"flee":return 4.0
	return 18.0+float(row.index)*3.0

func _choose(row:Dictionary) -> void:
	if _wants_shelter():
		_set_goal(row,"shelter",shelter_point(int(row.index)),20);return
	if float(row.thirst)>.64:
		_set_goal(row,"drink",drink_point(int(row.index)),65);return
	if float(row.fatigue)>.72:
		_set_goal(row,"rest",row.position,12);return
	var angle:=float(row.phase)*.31+float(row.index)*1.9
	var at:=Vector3(367.0+sin(angle)*10.0,0,1380.0+cos(angle*.73)*13.0)
	_set_goal(row,"graze",ground(at),18.0+float(row.index)*3.0)

func _update_needs(row:Dictionary,delta:float) -> void:
	var arrived:bool=row.arrived
	row.hunger=clampf(float(row.hunger)+delta*(-.022 if arrived and row.state=="graze" else .0018),0,1)
	var drinking:bool=arrived and row.state=="drink" and _water_contact(row)
	row.thirst=clampf(float(row.thirst)+delta*(-.07 if drinking else .0015),0,1)
	row.fatigue=clampf(float(row.fatigue)+delta*(-.025 if arrived and row.state in ["rest","shelter"] else .0013),0,1)
	if drinking and float(row.thirst)<.12:row.until=clock

func _water_contact(row:Dictionary) -> bool:
	var muzzle:Vector3=row.position+Vector3(.88,.17,0)
	if bodies.has(row.id):
		muzzle=bodies[row.id].muzzle_position()
		var water:=Layout.water_height(muzzle.x,muzzle.z)
		return is_finite(water) and absf(muzzle.y-water)<.18
	# Far records represent the same arrived bank activity without an invisible rig.
	return is_finite(Layout.water_height(muzzle.x,muzzle.z)) and row.position.distance_to(drink_point(int(row.index)))<.25

func _logical_move(row:Dictionary,delta:float) -> void:
	var final:Vector3=row.goal-row.position;final.y=0
	if final.length()<.18:
		row.arrived=true;row.velocity=Vector3.ZERO
		if row.state=="drink":row.yaw=-PI*.5
		return
	var offset:Vector3=_travel_target(row)-row.position;offset.y=0
	if offset.length_squared()<.000001:
		row.velocity=Vector3.ZERO;row.arrived=false;return
	var velocity:=offset.normalized()*(2.2 if row.state=="flee" else .85)
	var next:Vector3=ground(row.position+velocity*minf(delta,offset.length()/velocity.length()))
	if not _path_supported(row.position,next,row):
		row.velocity=Vector3.ZERO;row.arrived=false;return
	row.position=ground(next);row.velocity=velocity;row.yaw=atan2(-velocity.x,-velocity.z);row.arrived=false

func _travel_target(row:Dictionary) -> Vector3:
	var at:Vector3=row.position
	if row.state=="shelter" and (absf(at.x-REFUGE.x)>1.6 or at.z>REFUGE.y+3.3):
		return ground(Vector3(REFUGE.x,0,REFUGE.y+3.0))
	return row.goal

func _path_supported(from:Vector3,to:Vector3,_row:Dictionary) -> bool:
	if not from.is_finite() or not to.is_finite() or not REGION.grow(-.35).has_point(Vector2(to.x,to.z)):return false
	var distance:=Vector2(to.x-from.x,to.z-from.z).length()
	if absf(to.y-from.y)>maxf(.22,distance*.70):return false
	var samples:=clampi(ceili(distance/.40),1,16)
	var previous:=from
	for sample in range(1,samples+1):
		var point:=from.lerp(to,float(sample)/float(samples))
		var support:=Layout.walk_height(point.x,point.z)
		var water:=Layout.water_height(point.x,point.z)
		if is_finite(water) and support<water+.035:
			# An already wet record may leave the channel, never deepen its entry.
			var leaving:=Layout.stream_sample(previous.x,previous.z).x<2.4 and Layout.stream_sample(point.x,point.z).x>Layout.stream_sample(previous.x,previous.z).x+.0001
			if not leaving:return false
		for x in [-2.0,2.0]:
			for z in [-2.0,2.0]:
				if Vector2(point.x-REFUGE.x-x,point.z-REFUGE.y-z).length()<.41:return false
		previous=point
	return true

func steer(goat:CharacterBody3D,desired:Vector3) -> Vector3:
	# Roads are crossed only for a water/return/shelter route. Actual vehicles
	# win right of way; no collision impulse or teleport is used for avoidance.
	var position:=goat.global_position
	if _navigation.has(goat.record.id):
		desired=_navigation[goat.record.id].direction(position,desired.length())
		# Keep the sampled search origin stable while the bounded job runs.
		if _navigation[goat.record.id].waiting:return Vector3.ZERO
	else:
		var offset:=_travel_target(goat.record)-position;offset.y=0
		desired=offset.normalized()*desired.length()
	for car in _moving_vehicles:
		var gap:=position-car;gap.y=0
		if gap.length()<5.5:return Vector3.ZERO
	var avoid:=Vector3.ZERO
	for other in bodies.values():
		if other==goat:continue
		var gap:Vector3=position-other.global_position;gap.y=0
		if gap.length()>.02 and gap.length()<.85:avoid+=gap.normalized()*(.85-gap.length())*1.8
	var result:Vector3=(desired+avoid).limit_length(2.2 if goat.record.state=="flee" else .95)
	var next:=ground(position+result.normalized()*.30)
	if not _path_supported(position,next,goat.record):return Vector3.ZERO
	return result

func _reconcile() -> void:
	var refuge_at:=ground(Vector3(REFUGE.x,0,REFUGE.y))
	if observer_distance(refuge_at)<85 and _refuge==null and (stream==null or stream.is_area_ready(refuge_at,4.0)):_build_refuge()
	elif observer_distance(refuge_at)>100 and _refuge!=null:_refuge.queue_free();_refuge=null
	for row:Dictionary in records:
		var distance:=observer_distance(row.position)
		if bodies.has(row.id):
			if distance>UNLOAD_DISTANCE:_retire(str(row.id))
		elif distance<LOAD_DISTANCE and (stream==null or stream.is_area_ready(row.position,2.0)):
			var goat:=Goat.new();goat.manager=self;goat.record=row;goat.replica=_replica;goat.visuals_enabled=visuals_enabled
			goat.position=row.position;goat.rotation.y=float(row.yaw);add_child(goat);bodies[row.id]=goat

func _retire(id:String) -> void:
	if audio!=null:audio.retire_id(id)
	var goat:Node=bodies[id];goat.set_physics_process(false);goat.queue_free();bodies.erase(id)
	_navigation.erase(id)

func _exit_tree() -> void:
	_navigation.clear()
	shutdown_audio()

func hoof_contact(id:String,at:Vector3,speed:float) -> void:
	if audio==null:return
	var water:=Layout.water_height(at.x,at.z)
	var surface:StringName=&"water" if is_finite(water) and at.y<water+.025 else Layout.surface(at)
	audio.hoof_contact(id,at,speed,surface)

func shutdown_audio() -> int:
	return audio.shutdown() if is_instance_valid(audio) else 0

func audio_retired() -> bool:
	return audio.playbacks_retired() if is_instance_valid(audio) else true

func _build_refuge() -> void:
	_refuge=Node3D.new();_refuge.name="PastureTimberRefuge";add_child(_refuge)
	var model:=Model.new();var wood:Material=model.material("cedar");var roof_material:Material=model.material("slate")
	_roof_y=-INF
	for x in [-2.0,2.0]:
		for z in [-2.0,2.0]:_roof_y=maxf(_roof_y,Layout.height(REFUGE.x+x,REFUGE.y+z)+1.85)
	var posts:=MultiMesh.new();var post_mesh:=CylinderMesh.new();post_mesh.top_radius=.085;post_mesh.bottom_radius=.11;post_mesh.height=1;post_mesh.radial_segments=8
	posts.transform_format=MultiMesh.TRANSFORM_3D;posts.mesh=post_mesh;posts.instance_count=4
	var index:=0
	for x in [-2.0,2.0]:
		for z in [-2.0,2.0]:
			var base:=Layout.height(REFUGE.x+x,REFUGE.y+z);var height:=_roof_y-base
			var at:=Vector3(REFUGE.x+x,base+height*.5,REFUGE.y+z)
			posts.set_instance_transform(index,Transform3D(Basis().scaled(Vector3(1,height,1)),at));index+=1
			_box_collision(at,Vector3(.20,height,.20))
	var pillars:=MultiMeshInstance3D.new();pillars.multimesh=posts;pillars.material_override=wood;_refuge.add_child(pillars)
	var roof:=MeshInstance3D.new();var roof_mesh:=BoxMesh.new();roof_mesh.size=Vector3(4.9,.16,4.9);roof.mesh=roof_mesh
	roof.position=Vector3(REFUGE.x,_roof_y,REFUGE.y);roof.material_override=roof_material;_refuge.add_child(roof);_box_collision(roof.position,roof_mesh.size)

func _box_collision(at:Vector3,size:Vector3) -> void:
	var body:=StaticBody3D.new();body.collision_layer=1;body.position=at
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=size;shape.shape=box;body.add_child(shape);_refuge.add_child(body)

func has_physical_roof(at:Vector3) -> bool:
	if not is_inside_tree() or _refuge==null:return false
	var hit:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.4,at+Vector3.UP*6.0,1))
	return not hit.is_empty() and _refuge.is_ancestor_of(hit.collider)

func capture_state() -> Dictionary:
	return {"version":1,"clock":clock,"goats":records.duplicate(true)}

func _decode(value:Dictionary) -> Dictionary:
	if var_to_bytes(value).size()>8192 or not value.get("version") is int or value.get("version")!=1:return {}
	if not _number(value.get("clock"),0,1e10):return {}
	var rows:Variant=value.get("goats");if not rows is Array or rows.size()!=4:return {}
	var decoded:Array=[]
	for i in 4:
		if not rows[i] is Dictionary:return {}
		var row:Dictionary=rows[i]
		if row.get("id")!="pasture_%02d"%(i+1) or not row.get("index") is int or row.index!=i:return {}
		if not row.get("state") is String or not STATES.has(row.state) or not row.get("arrived") is bool:return {}
		for key in ["position","goal"]:
			var at:Variant=row.get(key)
			if not at is Vector3 or not at.is_finite() or not REGION.grow(2).has_point(Vector2(at.x,at.z)):return {}
			if absf(at.y-Layout.walk_height(at.x,at.z))>2.0:return {}
		if not row.get("velocity") is Vector3 or not row.velocity.is_finite() or row.velocity.length()>5:return {}
		for key in ["hunger","thirst","fatigue"]:
			if not _number(row.get(key),0,1):return {}
		if not _number(row.get("phase"),0,1e9) or not _number(row.get("yaw"),-TAU*2,TAU*2) or not _number(row.get("until"),0,float(value.clock)+600):return {}
		var clean:Dictionary={}
		for key in ["id","index","position","goal","velocity","state","hunger","thirst","fatigue","phase","yaw","until","arrived"]:clean[key]=row[key]
		decoded.append(clean)
	return {"version":1,"clock":float(value.clock),"goats":decoded}

func _number(value:Variant,minimum:float,maximum:float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=minimum and float(value)<=maximum

func valid_state(value:Dictionary) -> bool:return not _decode(value).is_empty()

func receive_state(value:Dictionary) -> bool:
	var decoded:=_decode(value)
	if decoded.is_empty():return false
	clock=decoded.clock
	if records.size()!=4:records=decoded.goats
	else:
		for i in 4:
			records[i].clear();records[i].merge(decoded.goats[i])
	return true

func restore_state(value:Dictionary) -> bool:
	var decoded:=_decode(value)
	if decoded.is_empty():return false
	for id in bodies.keys():_retire(id)
	records=decoded.goats;clock=decoded.clock
	_arrival_seen.clear();_dwell.clear();_flee_reconsider.clear()
	for row:Dictionary in records:
		_arrival_seen[row.id]=bool(row.arrived);_dwell[row.id]=_activity_duration(row)
	return true

func role_changed(is_replica:bool) -> void:
	if _replica==is_replica:return
	for id in bodies.keys():_retire(id)
	_replica=is_replica

func diagnostics() -> Dictionary:
	var navigation:Dictionary={}
	for id in _navigation:navigation[id]=_navigation[id].diagnostics()
	return {"records":records.size(),"physical":bodies.size(),"clock":clock,"replica":_replica,"refuge":_refuge!=null,"packet_bytes":var_to_bytes(capture_state()).size(),"navigation":navigation,"audio":audio.diagnostics() if audio!=null else {}}

func map_points() -> Array[Dictionary]:
	return [{"id":"pasture_refuge","name":"Паноҳгоҳи бузҳо","position":ground(Vector3(REFUGE.x,0,REFUGE.y)),"kind":"pasture"}]
