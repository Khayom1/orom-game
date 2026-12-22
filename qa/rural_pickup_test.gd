extends SceneTree
## New pickup art, lower tailgate, force-driven loading and bounded replication.
const Pickup=preload("res://game/rural_pickup.gd")
const SUV=preload("res://game/vehicle.gd")
const Layout=preload("res://game/rural_layout.gd")
var checks: Array[Dictionary]=[]
var world: Node3D
var car: RigidBody3D
var guest: CharacterBody3D

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count: int) -> void:
	for i in count:await physics_frame

func payload() -> Array:
	var result: Array=[]
	for i in 6:result.append({"slot":i,"item_id":"fruit_%d"%i,"label":"Зардолу","mass_kg":125.0})
	return result

func _run() -> void:
	Engine.max_fps=0
	world=Node3D.new();root.add_child(world)
	var ground:=StaticBody3D.new()
	ground.position=Vector3(-300,33.5,800)
	var collider:=CollisionShape3D.new();var floor_shape:=BoxShape3D.new()
	floor_shape.size=Vector3(180,1,180);collider.shape=floor_shape;ground.add_child(collider);world.add_child(ground)
	car=Pickup.new()
	car.configure_owned({"id":"farm_pickup","owner":"rustam","home":"bog_home_01","color":Color(.60,.34,.13)},func(_x:float,_z:float)->float:return 34.0)
	car.position=Vector3(-300,34.90,800);car.audio_enabled=false
	world.add_child(car)
	car.set_observer(car.global_position)
	guest=CharacterBody3D.new();world.add_child(guest)
	await frames(150)
	check("original pickup has a short cab and independent open cargo bed",car.art!=null and car._assembly("CargoBed")!=null and car._cargo_mesh!=null and car.PICKUP_MODEL!=SUV.MODEL_PATH)
	check("all six moving assemblies and four different wheel hubs exist",car.doors.size()==6 and car.wheels.size()==4 and car.PICKUP_ANCHORS[2].z-car.PICKUP_ANCHORS[0].z>3.3)
	check("empty pickup rests on all four loaded springs",car.wheel_contacts==[true,true,true,true] and car.movement_speed()<.08 and car.position.y>34.5 and car.position.y<34.9,car.telemetry())
	check("configured physical mass is distinct from the SUV",is_equal_approx(car.mass,2250) and is_equal_approx(car.PICKUP_RADIUS,.405))
	check("empty bed does not display invented cargo",car.cargo_manifest().is_empty() and not car._cargo_view.visible and car._cargo_colliders.is_empty())
	guest.global_position=car.global_transform*Vector3(-1.8,-.65,0)
	check("owner consent remains required for a guest driver",not car.board(guest,0))
	car.set_guest_access(true)
	check("pickup uses existing four-seat boarding contract",car.board(guest,0) and car.seat_of(guest)==0 and car.engine_running)
	var grips: Array=car.steering_hand_targets()
	check("driver rig and fixed cabin eye keep the validated ergonomic anchors",car.seat_transform(0).origin.distance_to(car.global_transform*SUV.SEAT_FEET[0])<.001 and grips.size()==2 and car.camera_transform(true,0).origin.distance_to(car.get_seat_position(0))<1.0)
	await frames(150)
	var first:=car.global_position
	car.set_drive_input(.8,0,0)
	await frames(180)
	var empty_distance:=first.z-car.global_position.z
	var empty_speed: float=car.speed_mps
	check("empty pickup accelerates using real tyre forces",empty_distance>6.0 and empty_speed>3.5 and empty_speed<12,{"distance_m":empty_distance,"speed_mps":empty_speed})
	check("wheel rotation comes from actual contact travel",absf(car.wheel_spins[0])>12)
	check("moving pickup rejects unloading and unsafe egress",not car.set_cargo_manifest(payload()) and not car.safe_exit_position(guest,0).is_finite() and not car.leave(guest))
	car.set_drive_input(0,0,1)
	await frames(160)
	check("utility brakes stop the truck without assigning velocity",car.movement_speed()<.15,car.movement_speed())
	car.streaming_blocked=true
	car.set_drive_input(.8,0,0)
	var stopped:=car.global_position
	await frames(90)
	check("unready terrain forces the pickup to brake despite throttle",car.movement_speed()<.10 and car.global_position.distance_to(stopped)<.15)
	car.streaming_blocked=false
	car.reset_controls()
	check("closed gate prevents ordinary loading",not car.set_cargo_manifest(payload()))
	car.leave(guest)
	guest.global_position=car.global_transform*Vector3(0,-.65,4.2)
	var tail: Node3D=car.doors[5]
	var closed_top: Vector3=tail.leaf.global_transform*Vector3(0,.49,0)
	check("tailgate context has a dedicated nonboarding action",tail.use(guest,tail.action_for(guest)))
	await frames(65)
	var opened_top: Vector3=tail.leaf.global_transform*Vector3(0,.49,0)
	check("pickup gate opens downward into a real load platform",tail.fraction>.99 and opened_top.y<closed_top.y-.40 and opened_top.z>closed_top.z+.40,{"closed_top":closed_top,"open_top":opened_top})
	check("nearby authorized person can physically access the cargo bed",car.cargo_accessible(guest))
	var empty_rear: float=(car.compression[2]+car.compression[3])*.5
	var empty_center: Vector3=car.center_of_mass
	check("six real secured crates load through the stopped open gate",car.set_cargo_manifest(payload(),guest))
	await frames(140)
	check("cargo has visible instances and real colliders",car._cargo_view.visible and car._cargo_view.multimesh.instance_count==6 and car._cargo_colliders.size()==6)
	check("750kg cargo changes actual body mass and centre of gravity",is_equal_approx(car.mass,3000) and is_equal_approx(car.cargo_mass_kg,750) and car.center_of_mass.z>empty_center.z+.4,car.center_of_mass)
	check("loaded rear suspension compresses under actual cargo weight",(car.compression[2]+car.compression[3])*.5>empty_rear+.025,{"empty_rear_m":empty_rear,"loaded_rear_m":(car.compression[2]+car.compression[3])*.5})
	var before: Array=car.cargo_manifest()
	var invalid:=payload();invalid[1].slot=0
	check("duplicate slot cargo is rejected atomically",not car.set_cargo_manifest(invalid,guest) and car.cargo_manifest()==before)
	invalid=payload();invalid[0].mass_kg=NAN
	check("nonfinite cargo cannot corrupt mass or source state",not car.restore_cargo_manifest(invalid) and is_equal_approx(car.mass,3000) and car.cargo_manifest()==before)
	invalid=payload();invalid[0].mass_kg=250
	check("overweight manifest cannot bypass the750kg limit",not car.restore_cargo_manifest(invalid) and car.cargo_manifest()==before)
	invalid=payload();invalid[0].item_id="fruit_1"
	check("one inventory item cannot be duplicated into multiple crates",not car.restore_cargo_manifest(invalid))
	tail.set_open(false)
	await frames(65)
	check("loaded gate closes without clipping secured crates",tail.fraction<.01 and not tail.obstructed)
	guest.global_position=car.global_transform*Vector3(-1.8,-.65,0)
	car.board(guest,0)
	await frames(150)
	var loaded_start:=car.global_position
	car.set_drive_input(.8,0,0)
	await frames(180)
	var loaded_distance:=loaded_start.z-car.global_position.z
	check("loaded acceleration responds to real added mass",loaded_distance>4 and loaded_distance<empty_distance*.95 and car.speed_mps<empty_speed,{"empty_distance":empty_distance,"loaded_distance":loaded_distance,"empty_speed":empty_speed,"loaded_speed":car.speed_mps})
	car.set_drive_input(0,0,1)
	await frames(180)
	check("loaded vehicle remains stable and offers a supported exit",car.global_basis.y.dot(Vector3.UP)>.96 and car.movement_speed()<.15 and car.safe_exit_position(guest,0).is_finite(),car.telemetry())
	var view:=SubViewport.new();view.own_world_3d=true;root.add_child(view)
	var replica:=Pickup.new();replica.audio_enabled=false;view.add_child(replica)
	replica.set_network_authority(false)
	var snapshot: Dictionary=car.get_network_state()
	replica.apply_network_state(snapshot)
	await frames(3)
	check("pickup replica accepts real district coordinates beyond350m",replica.global_position.distance_to(car.global_position)<.1,{"host":car.global_position,"replica":replica.global_position})
	check("host cargo snapshot restores actual visible bounded load",replica.cargo_manifest()==car.cargo_manifest() and replica._cargo_view.multimesh.instance_count==6 and is_equal_approx(replica.mass,3000))
	var previous: Vector3=replica.global_position
	var bad:=snapshot.duplicate(true);bad.cargo[0].mass_kg=INF
	replica.apply_network_state(bad)
	check("bad snapshot cargo cannot mutate replica physics or transform",replica.global_position.distance_to(previous)<.001 and is_equal_approx(replica.mass,3000))
	check("five distinct original utility audio streams decode",car._effect_streams.size()==5 and car._effect_streams.engine.get_length()>2.9)
	view.queue_free()
	await finish()

func finish() -> void:
	var passed:=checks.all(func(row):return row.passed)
	var file:=FileAccess.open("res://build/rural-pickup.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"engine":Engine.get_version_info().string,"checks":checks,"scope":"Actual separate pickup model/hinges/tyre-force dynamics/cargo mass and district replication on flat physical fixture; no physical-phone performance claim"},"\t"));file.close()
	print("OROM_RURAL_PICKUP_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	world.queue_free()
	await process_frame
	quit(0 if passed else 1)
