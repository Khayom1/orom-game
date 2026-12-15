extends SceneTree
## Real capsules + real force-driven pickup, including a crossing person,
## staged terrain availability, lifecycle stop and a supported final exit.
const Pickup=preload("res://game/rural_pickup.gd")
const Resident=preload("res://game/village_resident.gd")
const Driver=preload("res://game/rural_driver.gd")
var checks: Array[Dictionary]=[]
var world: Node3D
var car: RigidBody3D
var actor: CharacterBody3D
var control: Node
var ground_ready:=true
var pins:=0
var finished: Array=[]
var states: Array=[]

func _initialize() -> void:_run.call_deferred()

func check(label: String, passed: bool, detail: Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count: int) -> void:
	for i in count:await physics_frame

func until_state(value: String, limit: int) -> bool:
	for i in limit:
		if control.state==value:return true
		await physics_frame
	return control.state==value

func _person(at: Vector3) -> CharacterBody3D:
	var body:=CharacterBody3D.new()
	body.position=at;body.collision_layer=4;body.collision_mask=1|4|16
	var shape:=CapsuleShape3D.new();shape.radius=.30;shape.height=1.7
	var node:=CollisionShape3D.new();node.shape=shape;node.position.y=.85
	body.add_child(node);world.add_child(body)
	return body

func _run() -> void:
	Engine.max_fps=0
	world=Node3D.new();root.add_child(world)
	var ground:=StaticBody3D.new();ground.position=Vector3(-280,33.5,695)
	var box:=BoxShape3D.new();box.size=Vector3(180,1,180)
	var collision:=CollisionShape3D.new();collision.shape=box;ground.add_child(collision);world.add_child(ground)
	car=Pickup.new()
	car.configure_owned({"id":"driver_pickup","owner":"bog_aziz","home":"bog_home_03"},func(_x:float,_z:float)->float:return 34.0)
	car.position=Vector3(-300,34.75,720);car.audio_enabled=false;world.add_child(car);car.set_observer(car.position)
	car.restore_cargo_manifest([{"slot":0,"item_id":"apricots_a","label":"Зардолу","mass_kg":150.0},{"slot":1,"item_id":"apricots_b","label":"Зардолу","mass_kg":150.0},{"slot":2,"item_id":"apricots_c","label":"Зардолу","mass_kg":150.0}])
	actor=Resident.new();actor.actor_id="bog_aziz";actor.home_id="bog_home_03";actor.visuals_enabled=false
	actor.position=Vector3(-306,34.045,723);world.add_child(actor)
	control=Driver.new()
	control.configure(func(_x:float,_z:float)->float:return 34.0,Callable(),func(_at:Vector3,_radius:float)->bool:return ground_ready,func(_at:Vector3,_radius:float,_seconds:float)->bool:pins+=1;return ground_ready)
	world.add_child(control)
	control.trip_finished.connect(func(id,complete,reason):finished.append({"id":id,"complete":complete,"reason":reason}))
	control.state_changed.connect(func(value):states.append(value))
	await frames(150)
	check("driver fixture carries an actual450kg physical payload",is_equal_approx(car.mass,2700) and car._cargo_view.multimesh.instance_count==3)
	var path: Array[Vector3]=[Vector3(-300,34,720),Vector3(-300,34,700),Vector3(-292,34,684),Vector3(-277,34,674),Vector3(-257,34,674)]
	var reversed:=path.duplicate();reversed[1]=Vector3(-300,34,730)
	check("unsafe initial reverse turn is rejected",not control.begin_trip(actor,car,reversed) and not control.is_active())
	var invalid:=path.duplicate();invalid[2]=Vector3(NAN,34,684)
	check("nonfinite road waypoints cannot enter the controller",not control.begin_trip(actor,car,invalid))
	var stranger:=_person(actor.position+Vector3.LEFT*2)
	check("a resident cannot drive another household's locked car",not control.begin_trip(stranger,car,path))
	stranger.queue_free();await frames(2)
	var pedestrian:=_person(Vector3(-300,34.045,704))
	check("owner reserves a nearby stopped car before walking",control.begin_trip(actor,car,path) and car.get_meta("npc_driver_reserved","")=="bog_aziz" and actor.get_meta("npc_driving",false))
	check("trip metadata exposes ownership without teleporting the actor",actor.get_meta("npc_trip_active",false) and actor.get_meta("npc_vehicle_id","")=="driver_pickup" and actor.get_meta("npc_vehicle_seat",0)==-1 and actor.position.distance_to(Vector3(-306,34.045,723))<.01)
	var second:=Driver.new();second.configure(func(_x:float,_z:float)->float:return 34.0);world.add_child(second)
	check("a second controller cannot steal a pending driver reservation",not second.begin_trip(actor,car,path))
	second.queue_free()
	var maximum_walk_step:=0.0
	var previous:=actor.global_position
	for i in 700:
		await physics_frame
		if control.state=="approach":maximum_walk_step=maxf(maximum_walk_step,actor.global_position.distance_to(previous))
		previous=actor.global_position
		if control.state=="drive" or control.state=="idle":break
	check("owner really walks to the door with bounded capsule steps",control.walked_metres>4.0 and maximum_walk_step<.045,{"walked_m":control.walked_metres,"largest_step_m":maximum_walk_step,"state":control.state,"reason":control.last_reason})
	check("door and seating transitions finish before applying throttle",control.state=="drive" and states.has("opening") and states.has("boarding") and states.has("closing") and car.doors[0].fraction<.02 and car.seat_of(actor)==0)
	check("actual driver owns the occupied seat while their walking planner is paused",actor.seated and not actor.is_physics_processing() and actor.collision_layer==0 and actor.get_meta("npc_vehicle_seat",-1)==0)
	if control.state!="drive":await _finish();return
	var initial:=car.global_position
	var minimum_gap:=INF
	var stopped_for_person:=false
	for i in 700:
		await physics_frame
		minimum_gap=minf(minimum_gap,car.global_position.distance_to(pedestrian.global_position))
		if control.block_reason=="pedestrian_or_obstacle" and car.movement_speed()<.12:
			stopped_for_person=true;break
	check("real tyre forces move the owner and pickup along the road",car.global_position.distance_to(initial)>3 and control.driven_metres>3 and absf(car.wheel_spins[0])>5,{"travel_m":control.driven_metres,"position":car.global_position})
	check("a crossing human causes braking before body contact",stopped_for_person and minimum_gap>3.2 and pedestrian.global_position.distance_to(Vector3(-300,34.045,704))<.01,{"gap_m":minimum_gap,"controller":control.diagnostics(),"speed_mps":car.movement_speed()})
	await frames(90)
	check("pedestrian hold does not repeatedly pulse gas while waiting",control.obstacle_stops==1 and car.throttle==0 and car.movement_speed()<.1,control.diagnostics())
	pedestrian.position.x-=7
	await frames(200)
	check("driver resumes after the actual person clears the lane",not control.blocked and car.movement_speed()>1.0 and control.state=="drive",control.diagnostics())
	ground_ready=false
	await frames(150)
	var blocked_position:=car.global_position
	await frames(80)
	check("missing streamed terrain is requested and held with physical brakes",pins>2 and control.block_reason=="terrain_loading" and car.movement_speed()<.10 and car.global_position.distance_to(blocked_position)<.10,{"pins":pins,"speed_mps":car.movement_speed(),"state":control.state})
	ground_ready=true
	await frames(160)
	control.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(160)
	check("application focus loss removes autonomous throttle and stops",car.throttle==0 and car.brake_input==1 and car.movement_speed()<.12)
	control.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var arrival:=await until_state("idle",4000)
	check("force-driven route negotiates actual bends and finishes at destination",arrival and finished.size()==1 and finished[0].complete and control.driven_metres>55 and car.global_position.distance_to(path.back())<2.0,{"distance_m":control.driven_metres,"path_error_m":control.maximum_path_error,"position":car.global_position,"completion":finished})
	check("parking does not slide or tip the loaded physical body",car.movement_speed()<.1 and car.global_basis.y.dot(Vector3.UP)>.95 and control.maximum_path_error<3.2)
	check("driver leaves at a supported capsule-clear position",car.seat_of(actor)==-1 and absf(actor.position.y-34.045)<.08 and actor.global_position.distance_to(car.global_position)>1.5 and states.has("exit_opening") and states.has("exiting"),actor.position)
	check("completed trip restores normal resident physics and clears ownership",actor.is_physics_processing() and actor.collision_layer==4 and not actor.seated and not actor.get_meta("npc_driving",false) and not actor.has_meta("npc_vehicle_id") and not car.has_meta("npc_driver_reserved"))
	check("completed trip stops the engine without modifying vehicle velocity",not car.engine_running and car.brake_input==1 and car.movement_speed()<.12)
	var forward: Vector3=-car.global_basis.z
	var next: Array[Vector3]=[car.global_position,car.global_position+forward*20]
	check("a new journey can reserve the restored owner normally",control.begin_trip(actor,car,next))
	control.cancel("schedule_changed")
	check("cancel during approach restores the actor without boarding",not control.is_active() and car.seat_of(actor)==-1 and actor.is_physics_processing() and not car.has_meta("npc_driver_reserved") and finished.back().reason=="schedule_changed")
	# This assignment reconstructs the positions saved in a cold checkpoint;
	# it is not used during any ordinary autonomous walking or driving step.
	actor.global_position=car.seat_transform(0).origin
	check("trusted saved seat recovers only its actual nearby vehicle owner",control.recover_seated(actor,car) and car.seat_of(actor)==0 and control.capture_state().seated)
	var recovered:=await until_state("idle",420)
	check("interrupted saved trip exits safely at saved location without a home snap",recovered and finished.back().reason=="restored_interrupted_trip" and actor.global_position.distance_to(car.global_position)<3.5 and car.seat_of(actor)==-1 and actor.is_physics_processing())
	next=[car.global_position,car.global_position-car.global_basis.z*24]
	check("owner can begin another real journey after saved-seat recovery",control.begin_trip(actor,car,next))
	var drives_again:=await until_state("drive",650)
	await frames(90)
	var remote: Dictionary=car.get_network_state()
	remote.linear_velocity=[0.0,0.0,0.0];remote.angular_velocity=[0.0,0.0,0.0]
	car.set_network_authority(false)
	car.apply_network_state(remote)
	await frames(12)
	check("authority loss retains a disabled seated capsule on the moving replica",drives_again and control.state=="replica" and car.seat_of(actor)==0 and actor.collision_layer==0 and not actor.is_physics_processing() and actor.global_position.distance_to(car.seat_transform(0).origin)<.02 and car.throttle==0)
	car.set_network_authority(true)
	var left_replica:=await until_state("idle",500)
	check("authority recovery parks and exits instead of releasing inside the body",left_replica and finished.back().reason=="authority_lost" and car.seat_of(actor)==-1 and actor.collision_layer==4 and actor.is_physics_processing() and actor.global_position.distance_to(car.global_position)>1.5)
	actor.global_position=car.seat_transform(0).origin
	control.recover_seated(actor,car)
	await frames(1)
	control.queue_free();await frames(2)
	check("unexpected coordinator teardown leaves an explicit safe recovery marker",actor.get_meta("npc_recovery_required",false) and actor.collision_layer==0 and car.seat_of(actor)==0)
	control=Driver.new();control.configure(func(_x:float,_z:float)->float:return 34.0);world.add_child(control)
	check("replacement coordinator accepts the same saved owner without duplication",control.recover_seated(actor,car))
	var replaced:=await until_state("idle",500)
	check("replacement restores original normal collision and planning flags",replaced and actor.collision_layer==4 and actor.collision_mask==(1|2|4|16) and actor.is_physics_processing() and not actor.get_meta("npc_recovery_required",false))
	await _finish()

func _finish() -> void:
	var passed:=checks.all(func(item):return item.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/rural-driver.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"passed":passed,"states":states,"scope":"Godot real physics on a flat road fixture; not yet the streamed multi-km shipping route."},"\t"));file.close()
	world.queue_free()
	await frames(12)
	print("OROM_RURAL_DRIVER_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
