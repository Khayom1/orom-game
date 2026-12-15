extends Node
## A finite delivery uses the real owner, actual walking, tyre-force driving,
## tailgate access and one removed cargo crate. Interrupted/blocked trips never
## earn stock. Scheduling is local to the physically loaded Bogiston site.
const Controller=preload("res://game/rural_driver.gd")
const Layout=preload("res://game/rural_layout.gd")
const ACTOR:="bog_aziz"
const CAR:="bogiston_pickup"
const PAD:=Vector3(-235,34,818)
var life: Node3D
var driver: Node
var enabled:=true
var phase:="idle"
var last_day:=-1
var completed:=0
var delivered:=0
var goods:=0
var seeded:=false
var cargo_item:=""
var _clock:=0.0
var _started:=0.0
var _retry_at:=0.0
var _recovery: Dictionary={}
var _handoff_goal:=""
var _last_error:=""

func setup(owner: Node3D) -> void:
	life=owner
	driver=Controller.new();driver.name="RuralRoadDriver";add_child(driver)
	driver.configure(life.rural_world.ground_height,_walking_route,_ground_ready,_pin_ground)
	driver.trip_finished.connect(_trip_finished)

func _process(delta: float) -> void:
	if life==null or life._replica:return
	_clock+=delta
	if _clock<.25:return
	_clock=0.0
	var car: RigidBody3D=life._trip_vehicle()
	if car==null:return
	if not _recovery.is_empty():
		_try_recovery(car)
		return
	if not seeded:
		# One initial offline supply, then the saved manifest is authoritative.
		# Six visible twenty-kilogram crates fit the actual payload budget.
		if car.cargo_manifest().is_empty():
			var items: Array=[]
			for index in 6:items.append({"slot":index,"item_id":"bog_flour_"+str(index+1),"label":"Орди нонвойхона","mass_kg":20.0})
			car.restore_cargo_manifest(items)
		seeded=true
	var actor: CharacterBody3D=life.resident_by_id(ACTOR)
	if phase=="idle":
		if not enabled or actor==null or last_day==life.day or life.clock_seconds<_retry_at or life.hour<9.5 or life.hour>=16.0 or life._shelter():return
		if not life.near_sites.has("bogiston") or not life.near_sites.bogiston.nav_ready:return
		if car.freeze or car.movement_speed()>.15 or not car.occupants.is_empty() or car.cargo_manifest().is_empty():return
		if int(life.services.bogiston.stock)>20 or actor.alarm>.2 or actor.daily_activity in ["conversation","meal","night_rest","shelter"]:return
		var parked:=Vector2(car.position.x+235,car.position.z-840).length()<5.0 or Vector2(car.position.x-PAD.x,car.position.z-PAD.z).length()<5.0
		if not parked or -car.global_basis.z.dot(Vector3.FORWARD)<.7:return
		var approach:=car.global_transform*Vector3(-1.87,0,-.03)
		approach.y=life.rural_world.ground_height(approach.x,approach.z)
		if _walk_to(actor,approach,"trip_approach"):
			phase="approach";_started=life.clock_seconds;life.services.bogiston.incoming=4
	elif phase=="approach":
		if actor==null or life.clock_seconds-_started>130 or actor.alarm>.5 or life._shelter():_abort("approach_interrupted");return
		if car.movement_speed()>.25 or not car.occupants.is_empty():_abort("vehicle_became_busy");return
		if actor.global_position.distance_to(car.global_position)<22.0:
			var path:=_local_loop(car.global_position)
			if driver.begin_trip(actor,car,path):phase="driving";last_day=life.day
	elif phase=="unload":
		if actor==null or car.movement_speed()>.25 or car.global_position.distance_to(PAD)>3.5:_abort("unloading_position_changed");return
		if life.clock_seconds-_started>100:_abort("unloading_obstructed");return
		car.doors[5].set_open(true,3.0)
		if car.cargo_accessible(actor):
			var manifest: Array=car.cargo_manifest()
			var selected:=-1
			for index in manifest.size():
				if str(manifest[index].item_id).begins_with("bog_flour_"):selected=index;break
			if selected<0:_abort("no_flour_cargo");return
			var item: Dictionary=manifest[selected]
			manifest.remove_at(selected)
			if car.set_cargo_manifest(manifest,actor):
				cargo_item=str(item.item_id);goods=4
				life.records[ACTOR].food_carried=goods
				phase="handoff";_started=life.clock_seconds
				_handoff_goal=""
	elif phase=="handoff":
		if actor==null:return
		if goods<=0:_abort("missing_delivery_goods");return
		if actor.alarm>.5 or not life.service_status("bogiston").open:
			_handoff_goal="";return
		var target: Vector3=life.anchors.bogiston.goals.bogiston_counter.at
		if _handoff_goal.is_empty():
			if _walk_to(actor,target,"trip_delivery"):_handoff_goal="trip_delivery"
		elif actor.arrived and actor.goal_id=="trip_delivery" and actor.global_position.distance_to(target)<.65:
			var status: Dictionary=life.service_status("bogiston")
			if status.open and int(life.services.bogiston.stock)+goods<=24:
				life.services.bogiston.stock=int(life.services.bogiston.stock)+goods
				delivered+=goods;goods=0;life.records[ACTOR].food_carried=0;life.services.bogiston.incoming=0
				phase="idle";actor.plan_until=0.0;actor.goal_id="";actor._decision_timer=0.0
				if life.player!=null and life.player.global_position.distance_to(actor.global_position)<8.0:life.subtitle_requested.emit("Орди овардаро ба нонвойхона расондам.",actor.display_name,4.5)

func controls(actor: Node3D) -> bool:
	if actor==null or str(actor.get("actor_id"))!=ACTOR:return false
	if phase=="handoff" and (float(actor.get("alarm"))>.5 or not life.service_status("bogiston").open):return false
	return phase in ["approach","driving","unload","handoff"]

func retained() -> bool:
	return phase in ["approach","driving","unload","handoff"] or not _recovery.is_empty()

func _walk_to(actor: Node3D,point: Vector3,id: String) -> bool:
	if actor.ecosystem==null or not actor.ecosystem.has_method("_begin_plan"):return false
	return actor.ecosystem._begin_plan(actor,"work",{"id":id,"at":point,"seat":false,"yaw":actor.facing})

func _walking_route(actor: Node3D,to: Vector3) -> Array[Vector3]:
	if actor.ecosystem!=null and actor.ecosystem.has_method("route_for"):return actor.ecosystem.route_for(actor.global_position,to)
	return []

func _ground_ready(at: Vector3,radius: float) -> bool:
	var stream: Node=life.rural_world.get("stream")
	if stream!=null and stream.has_method("is_area_ready"):return stream.is_area_ready(at,radius)
	return life.rural_world.is_ground_ready(at)

func _pin_ground(at: Vector3,radius: float,seconds: float) -> bool:
	var stream: Node=life.rural_world.get("stream")
	return stream.pin_ground(at,radius,seconds) if stream!=null and stream.has_method("pin_ground") else true

func _local_loop(start: Vector3) -> Array[Vector3]:
	var path: Array[Vector3]=[Vector3(start.x,34,start.z)]
	if start.z>830:path.append(Vector3(-238,34,826))
	path.append(Vector3(-238,34,800));path.append(Vector3(-238,34,774))
	for index in range(1,13):
		var angle:=-float(index)*PI/12.0
		path.append(Vector3(-250+cos(angle)*12,34,774+sin(angle)*12))
	path.append(Vector3(-262,34,800));path.append(Vector3(-262,34,826))
	for index in range(1,13):
		var angle:=PI-float(index)*PI/12.0
		path.append(Vector3(-250+cos(angle)*12,34,826+sin(angle)*12))
	path.append(Vector3(-238,34,824));path.append(PAD)
	return path

func _trip_finished(_id: String,success: bool,reason: String) -> void:
	if phase!="driving":return
	var car: RigidBody3D=life._trip_vehicle()
	var actor: CharacterBody3D=life.resident_by_id(ACTOR)
	if not success or reason=="restored_interrupted_trip" or actor==null or car==null or car.position.distance_to(PAD)>3.5:
		_abort(reason);return
	completed+=1
	phase="unload";_started=life.clock_seconds
	var point:=car.global_transform*Vector3(-1.75,0,3.25)
	point.y=life.rural_world.ground_height(point.x,point.z)
	if not _walk_to(actor,point,"trip_unload"):_abort("unloading_route_blocked")

func _abort(reason: String) -> void:
	_last_error=reason;_retry_at=life.clock_seconds+60.0
	if driver!=null and driver.is_active():driver.cancel(reason);return
	phase="idle"
	if goods==0:life.services.bogiston.incoming=0
	var actor: Node3D=life.resident_by_id(ACTOR)
	if actor!=null:actor.goal_id="";actor.plan_until=0.0;actor._decision_timer=0.0

func capture_trip_state() -> Dictionary:
	return _recovery.duplicate(true) if not _recovery.is_empty() else (driver.capture_state() if driver!=null else {})

func restore_trip_state(value: Dictionary) -> bool:
	if value.is_empty():return true
	if life._replica or int(value.get("version",0))!=1:return false
	if str(value.get("phase","idle"))=="idle":return true
	if str(value.get("actor_id",""))!=ACTOR or str(value.get("vehicle_id",""))!=CAR:return false
	if bool(value.get("seated",false)):
		_recovery=value.duplicate(true);phase="driving"
	else:phase="idle"
	return true

func _try_recovery(car: RigidBody3D) -> void:
	if car.freeze or car.movement_speed()>.15 or not _ground_ready(car.global_position,3.0):return
	var actor: CharacterBody3D=life.ensure_trip_actor(ACTOR,car)
	if actor!=null and driver.recover_seated(actor,car):
		_recovery.clear();phase="driving";last_day=life.day

func save_state() -> Dictionary:
	return {"version":1,"phase":phase,"last_day":last_day,"completed":completed,"delivered":delivered,"goods":goods,"seeded":seeded,"cargo_item":cargo_item,"retry_at":_retry_at}

func validate_saved(value: Dictionary) -> bool:
	return int(value.get("version",0))==1 and str(value.get("phase","")) in ["idle","approach","driving","unload","handoff"] and life._valid_number(value.get("last_day"),-1,99999) and life._valid_number(value.get("completed"),0,99999) and life._valid_number(value.get("delivered"),0,99999) and life._valid_number(value.get("goods"),0,4) and value.get("seeded") is bool and value.get("cargo_item") is String and value.cargo_item.length()<=64 and life._valid_number(value.get("retry_at"),0,1.0e9)

func restore_state(value: Dictionary) -> void:
	if not validate_saved(value):return
	last_day=int(value.last_day);completed=int(value.completed);delivered=int(value.delivered);goods=int(value.goods);seeded=bool(value.seeded);cargo_item=str(value.cargo_item);_retry_at=float(value.retry_at)
	phase="handoff" if goods>0 else "idle"
	life.services.bogiston.incoming=4 if goods>0 else 0
	_handoff_goal="";_started=life.clock_seconds

func diagnostics() -> Dictionary:
	var result:=save_state()
	result.driver=driver.diagnostics() if driver!=null else {}
	result.last_error=_last_error
	result.recovery_pending=not _recovery.is_empty()
	return result

func prepare_world_restore() -> bool:
	if driver!=null and driver.is_active():
		driver.cancel("world_restore")
		return false
	phase="idle";_recovery.clear();_handoff_goal=""
	return true
