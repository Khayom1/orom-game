extends SceneTree
## Actual force-based motion, wheel contacts, doors, collision, seats and replication.
const Vehicle = preload("res://game/vehicle.gd")
var checks: Array[Dictionary] = []
var world: Node3D
var car: RigidBody3D
var actor: CharacterBody3D
var elapsed := 0.0

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count: int) -> void:
	for i in count: await physics_frame

func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var resource := BoxShape3D.new()
	resource.size = size
	shape.shape = resource
	body.add_child(shape)
	world.add_child(body)
	return body

func _run() -> void:
	Engine.max_fps = 120
	world = Node3D.new()
	root.add_child(world)
	box(Vector3(0,-0.5,0),Vector3(180,1,180))
	car = Vehicle.new()
	car.position = Vector3(0,1.1,8)
	car.configure(func(_x:float,_z:float)->float:return 0.0)
	car.audio_enabled = false
	world.add_child(car)
	actor = CharacterBody3D.new()
	world.add_child(actor)
	actor.position = Vector3(-1.7,0,8)
	await frames(150)
	check("four loaded suspension contacts",car.wheel_contacts==[true,true,true,true],car.telemetry())
	check("stationary body supported above ground by springs",car.position.y>0.5 and car.position.y<0.9 and car.linear_velocity.length()<0.08,car.position)
	check("detailed authored model and six independently articulated panels",car.art!=null and car.doors.size()==6 and car.wheels.size()==4,{"panels":car.doors.size(),"wheels":car.wheels.size()})
	check("vehicle discoverable on phone map",car.is_in_group("orom_vehicle"))
	# A network interpolation proxy can overlap under the tyre for a frame; it
	# must never become suspension support or inject a giant spring impulse.
	var proxy := CharacterBody3D.new()
	proxy.collision_layer = 4
	proxy.collision_mask = 0
	proxy.set_meta("network_proxy",true)
	var proxy_shape := CollisionShape3D.new()
	var proxy_box := BoxShape3D.new()
	proxy_box.size = Vector3(0.24,0.44,0.24)
	proxy_shape.shape = proxy_box
	proxy.add_child(proxy_shape)
	world.add_child(proxy)
	proxy.global_position = car.global_transform*car.ANCHORS[0]
	proxy.global_position.y = 0.22
	car.add_collision_exception_with(proxy)
	for panel in car.doors: panel.leaf.add_collision_exception_with(proxy)
	var supported_height: float = car.position.y
	await frames(3)
	check("human proxy is never suspension road support",car.compression[0]<0.25 and absf(car.position.y-supported_height)<0.04,{"compression":car.compression[0],"height_delta":car.position.y-supported_height})
	car.assign_network_occupant(proxy,1)
	car.assign_network_occupant(null,1)
	var exceptions_survive: bool = proxy in car.get_collision_exceptions()
	for panel in car.doors: exceptions_survive=exceptions_survive and proxy in panel.leaf.get_collision_exceptions()
	check("remote passenger release retains interpolation collision exclusions",exceptions_survive)
	proxy.queue_free()
	await frames(30)
	var requests: Array[int] = []
	car.board_requested.connect(func(_actor:Node3D,seat:int):requests.append(seat))
	var door: Node3D = car.doors[0]
	actor.position = car.global_transform*Vector3(-2.6,0,-0.05)
	var hold_ok: bool = door.hold_use(actor)
	await frames(65)
	check("hold opens driver door without requesting a seat",hold_ok and door.fraction>0.98 and requests.is_empty() and car.occupants.is_empty(),door.fraction)
	var closed_before: Transform3D = door.leaf.global_transform
	door.set_open(false)
	await frames(65)
	check("closing hinge moves a real collision body",door.fraction<0.02 and not door.leaf.global_transform.is_equal_approx(closed_before) and door.collider.shape is BoxShape3D)
	var obstacle := box(door.global_transform*Vector3(-0.55,0.0,0.60),Vector3(0.28,1.25,0.40))
	door.set_open(true)
	await frames(65)
	check("hinged panel stops at a real obstruction",door.obstructed and door.fraction<0.95,{"fraction":door.fraction,"blocked":door.obstructed})
	obstacle.queue_free()
	await frames(65)
	check("hinge resumes after obstruction clears",not door.obstructed and door.fraction>0.98,door.fraction)
	actor.position = car.global_transform*Vector3(-1.65,-0.55,0)
	check("tap requests exact door seat once",door.use(actor,&"vehicle_enter") and requests==[0],requests)
	check("seat assignment accepts reachable driver",car.board(actor,0) and car.seat_of(actor)==0)
	var second := Node3D.new()
	world.add_child(second)
	second.global_position = actor.global_position
	check("occupied driver seat rejects another actor",not car.board(second,0) and not car.is_seat_available(0,second))
	second.global_position = car.global_transform*Vector3(1.7,-0.55,1.0)
	check("rear passenger has independent seat",car.board(second,3) and car.seat_of(second)==3)
	check("seat transform and camera match body",car.seat_transform(0).origin.distance_to(car.global_transform*car.SEAT_FEET[0])<0.001 and car.camera_transform(true,0).origin.distance_to(car.get_seat_position(0))<1.0)
	var targets: Array = car.steering_hand_targets()
	check("two steering hand contact targets",targets.size()==2 and targets[0].distance_to(targets[1])>0.25 and targets[0].distance_to(car.global_position)<1.4)
	# Let doors finish closing; all movement is through real RigidBody forces.
	await frames(160)
	var from := car.position
	car.set_drive_input(0.85,0,0)
	await frames(240)
	var forward_distance := from.z-car.position.z
	var powered_speed: float = car.speed_mps
	check("accelerator drives forward through tyre forces",forward_distance>7.0 and powered_speed>3.5 and powered_speed<16.0,{"distance_m":forward_distance,"speed_mps":powered_speed,"contacts":car.wheel_contacts})
	check("wheel rotation follows ground travel",absf(car.wheel_spins[0])>8.0,car.wheel_spins)
	check("exit blocked while moving",not car.safe_exit_position(actor,0).is_finite() and not car.leave(actor))
	car.set_drive_input(0,0,0)
	await frames(45)
	check("released accelerator coasts with inertia",car.speed_mps>powered_speed*0.60,car.speed_mps)
	car.set_drive_input(0,0,1)
	await frames(160)
	check("service brake brings body to rest",absf(car.speed_mps)<0.2,car.speed_mps)
	car.set_drive_input(-0.8,0,0)
	var reverse_start := car.position
	await frames(200)
	check("reverse drives backward after stopped",car.position.z>reverse_start.z+3.0 and car.speed_mps < -2.0,{"distance_m":car.position.z-reverse_start.z,"speed_mps":car.speed_mps})
	car.set_drive_input(0,0,1)
	await frames(120)
	var yaw_before := car.rotation.y
	car.set_drive_input(0.8,0.75,0)
	await frames(240)
	check("front tyre steering turns loaded vehicle",absf(angle_difference(yaw_before,car.rotation.y))>0.2 and absf(car.steering_angle)>0.1,{"yaw_delta":angle_difference(yaw_before,car.rotation.y),"steering":car.steering_angle,"position":car.position})
	check("chassis retains sensible attitude",car.global_basis.y.dot(Vector3.UP)>0.75,car.rotation)
	car.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check("focus loss clears throttle and sets brake",car.throttle==0.0 and car.steering_input==0.0 and car.brake_input==1.0)
	await frames(150)
	var exit_point: Vector3 = car.safe_exit_position(actor,0)
	check("stopped vehicle offers ground-supported clear exit",exit_point.is_finite() and absf(exit_point.y-0.045)<0.05,exit_point)
	car.set_weather(0,0)
	var dry: float = car.surface_grip(&"gravel")
	car.set_weather(1,0.8)
	check("wet tyres reduce grip and rain enables wipers",car.surface_grip(&"gravel")<dry*0.9 and car.wipers_on,{"dry":dry,"wet":car.surface_grip(&"gravel")})
	check("sand has different traction from track",car.surface_grip(&"sand")<car.surface_grip(&"gravel"))
	car.toggle_lights()
	await frames(4)
	check("headlights and rear emission follow switch",car.lights_on and car.headlights[0].visible and car.headlights_material!=null and car.headlights_material.emission_energy_multiplier>1.0)
	car.doors[4].set_open(true)
	car.doors[5].set_open(true)
	await frames(65)
	check("hood and luggage hatch open independently",car.doors[4].fraction>0.98 and car.doors[5].fraction>0.98,{"hood":car.doors[4].fraction,"tailgate":car.doors[5].fraction})
	check("all offline vehicle sounds decode",car._effect_streams.size()==5 and car._effect_streams.engine.get_length()>3.5 and car._effect_streams.horn.get_length()>0.3,car._effect_streams.size())
	check("driver can leave at rest and engine stops",car.leave(actor) and not car.engine_running and car.seat_of(actor)==-1)
	check("passenger independent of driver exit",car.seat_of(second)==3)
	# A second physical instance exercises network restoration without sharing ownership.
	var replica_world := SubViewport.new()
	replica_world.own_world_3d = true
	root.add_child(replica_world)
	var replica := Vehicle.new()
	replica.audio_enabled = false
	replica.position = Vector3(35,1,30)
	replica_world.add_child(replica)
	replica.set_network_authority(false)
	var snapshot: Dictionary = car.get_network_state()
	replica.apply_network_state(snapshot)
	await frames(3)
	check("replica consumes transform, panel and light state",replica.global_position.distance_to(car.global_position)<0.1 and absf(replica.doors[4].fraction-car.doors[4].fraction)<0.02 and replica.lights_on==car.lights_on,{"host":car.global_position,"replica":replica.global_position,"hood":replica.doors[4].fraction})
	var safe_position: Vector3 = replica.position
	var corrupt := snapshot.duplicate(true)
	corrupt.transform[9] = NAN
	replica.apply_network_state(corrupt)
	check("non-finite network transform rejected",replica.position.distance_to(safe_position)<0.001)
	check("network state cannot overwrite seat ownership",not snapshot.has("occupants") and not snapshot.has("seat_owners") and replica.occupants.is_empty())
	# An independent force-driven body must physically hit a wall, not pass through it.
	var crash_car := Vehicle.new()
	crash_car.position = Vector3(-35,0.9,8)
	crash_car.audio_enabled = false
	world.add_child(crash_car)
	crash_car.allow_unoccupied_input = true
	crash_car.engine_running = true
	box(Vector3(-35,1.5,-3),Vector3(12,3,0.35))
	await frames(90)
	crash_car.set_drive_input(0.95,0,0)
	await frames(250)
	check("solid wall arrests force-driven car without tunnelling",crash_car.global_position.z>-0.80 and crash_car.global_position.z<1.2 and absf(crash_car.speed_mps)<0.3,{"position":crash_car.global_position,"speed_mps":crash_car.speed_mps})
	crash_car.reset_controls()
	crash_car.set_drive_input(0.7,0.3,0.2)
	crash_car.set_network_authority(true)
	check("unchanged authority preserves active controls",crash_car.throttle==0.7 and crash_car.steering_input==0.3 and crash_car.brake_input==0.2)
	replica.assign_network_occupant(second,1)
	check("late-join seat reconciliation ignores stale user-action distance",replica.seat_of(second)==1)
	replica.assign_network_occupant(null,1)
	check("authoritative disconnect clears visual seat",replica.seat_of(second)==-1)
	var moving_snapshot := snapshot.duplicate(true)
	moving_snapshot.linear_velocity = [0.0,0.0,-4.0]
	replica.apply_network_state(moving_snapshot)
	check("moving replica rejects entry and exit before sending request",replica.movement_speed()>3.9 and not replica.board(actor,0) and not replica.safe_exit_position(actor,0).is_finite() and replica.doors[0].action_for(actor)==&"")
	var all_ok := true
	for item in checks: all_ok = all_ok and item.passed
	DirAccess.make_dir_recursive_absolute("res://build")
	var file := FileAccess.open("res://build/vehicle.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"scope":"Godot force-based physics; not A35 performance; no hardware LAN validation","checks":checks,"passed":all_ok},"\t"))
	if all_ok: print("OROM_VEHICLE_OK: suspension, traction, controls, seats, panels, audio and replica")
	quit(0 if all_ok else 1)
