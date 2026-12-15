extends Node3D
## Four persistent pasture identities. Near animals use physical capsules;
## distant records keep needs and bounded travel without invisible physics.
const Layout=preload("res://game/rural_layout.gd")
const Goat=preload("res://game/rural_goat.gd")
const Model=preload("res://game/model.gd")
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

func setup(observer:Node3D,climate_model:RefCounted,terrain_stream:Node3D) -> void:
	player=observer;climate=climate_model;stream=terrain_stream
	if records.is_empty():restore_state(default_state())
	if player!=null:observers=[player.global_position]
	if climate!=null:apply_conditions(climate.conditions)
	add_to_group("orom_fauna_manager")
	add_to_group("orom_map_provider")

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
	if _replica:return
	for row:Dictionary in records:
		row.phase=float(row.phase)+elapsed
		_update_needs(row,elapsed)
		var shelter:=bool(conditions.get("shelter",false))
		if shelter and row.state!="shelter":_set_goal(row,"shelter",shelter_point(int(row.index)),20.0)
		elif not shelter and row.state=="shelter":row.until=clock
		var threat:=_near_person(row.position,2.2)
		if threat.is_finite() and row.state!="shelter":
			var away:Vector3=(row.position-threat).normalized()
			var escape:Vector3=row.position+away*5.0;escape.x=clampf(escape.x,REGION.position.x+3,REGION.end.x-3);escape.z=clampf(escape.z,REGION.position.y+3,REGION.end.y-3)
			_set_goal(row,"flee",ground(escape),4.0)
		elif clock>=float(row.until):_choose(row)
		if not bodies.has(row.id):_logical_move(row,elapsed)

func _near_person(at:Vector3,radius:float) -> Vector3:
	for observer in observers:
		if Vector2(at.x-observer.x,at.z-observer.z).length()<radius:return observer
	return Vector3(INF,INF,INF)

func shelter_point(index:int) -> Vector3:
	return ground(Vector3(REFUGE.x+(-.85 if index%2==0 else .85),0,REFUGE.y+(-.8 if index<2 else .8)))

func drink_point(index:int) -> Vector3:
	# West of the surveyed channel, with the muzzle reaching real exposed water.
	var z:=1361.0+float(index)*1.3
	var center:=385.0+(z-1325.0)/90.0*30.0
	return ground(Vector3(center-1.95,0,z))

func _set_goal(row:Dictionary,state:String,at:Vector3,duration:float) -> void:
	row.state=state;row.goal=at;row.arrived=false;row.until=clock+duration

func _choose(row:Dictionary) -> void:
	if bool(conditions.get("shelter",false)):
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
	var offset:Vector3=row.goal-row.position;offset.y=0
	if offset.length()<.18:
		row.arrived=true;row.velocity=Vector3.ZERO
		if row.state=="drink":row.yaw=-PI*.5
		return
	var velocity:=offset.normalized()*(2.2 if row.state=="flee" else .85)
	var next:Vector3=row.position+velocity*minf(delta,offset.length()/velocity.length())
	row.position=ground(next);row.velocity=velocity;row.yaw=atan2(-velocity.x,-velocity.z);row.arrived=false

func steer(goat:CharacterBody3D,desired:Vector3) -> Vector3:
	# Roads are crossed only for a water/return/shelter route. Actual vehicles
	# win right of way; no collision impulse or teleport is used for avoidance.
	var position:=goat.global_position
	if goat.record.state=="shelter" and (absf(position.x-REFUGE.x)>1.6 or position.z>REFUGE.y+3.3):
		# Enter through the open middle rather than cutting across a corner post.
		var entry:=ground(Vector3(REFUGE.x,0,REFUGE.y+3.0))-position;entry.y=0
		desired=entry.normalized()*.85
	for car in get_tree().get_nodes_in_group("orom_vehicle"):
		if not car is Node3D:continue
		var gap:Vector3=position-car.global_position;gap.y=0
		if gap.length()<5.5 and car.has_method("movement_speed") and car.movement_speed()>.15:return Vector3.ZERO
	var avoid:=Vector3.ZERO
	for other in bodies.values():
		if other==goat:continue
		var gap:Vector3=position-other.global_position;gap.y=0
		if gap.length()>.02 and gap.length()<.85:avoid+=gap.normalized()*(.85-gap.length())*1.8
	var next:=position+desired.normalized()*.55
	var water:=Layout.water_height(next.x,next.z)
	var returning:bool=Layout.stream_sample(position.x,position.z).x<2.4 and Layout.stream_sample(next.x,next.z).x>Layout.stream_sample(position.x,position.z).x
	if goat.record.state!="drink" and is_finite(water) and not returning:return avoid
	return (desired+avoid).limit_length(2.2 if goat.record.state=="flee" else .95)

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
	var goat:Node=bodies[id];goat.set_physics_process(false);goat.queue_free();bodies.erase(id)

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
	return true

func role_changed(is_replica:bool) -> void:
	if _replica==is_replica:return
	for id in bodies.keys():_retire(id)
	_replica=is_replica

func diagnostics() -> Dictionary:
	return {"records":records.size(),"physical":bodies.size(),"clock":clock,"replica":_replica,"refuge":_refuge!=null,"packet_bytes":var_to_bytes(capture_state()).size()}

func map_points() -> Array[Dictionary]:
	return [{"id":"pasture_refuge","name":"Паноҳгоҳи бузҳо","position":ground(Vector3(REFUGE.x,0,REFUGE.y)),"kind":"pasture"}]
