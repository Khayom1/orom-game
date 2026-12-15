extends SceneTree
## Native WorldStream collision on the actual surveyed rising valley road.
## No car transform/velocity assignment occurs after its initial spawn.
const Stream=preload("res://game/world_stream.gd")
const Layout=preload("res://game/rural_layout.gd")
const Bridge=preload("res://game/rural_bridge.gd")
const Pickup=preload("res://game/rural_pickup.gd")
const Resident=preload("res://game/village_resident.gd")
const Driver=preload("res://game/rural_driver.gd")
var checks: Array[Dictionary]=[]
var world: Node3D
var stream: Node3D
var car: RigidBody3D
var actor: CharacterBody3D
var control: Node
var completion: Array=[]

func _initialize() -> void:_run.call_deferred()
func check(label: String, passed: bool, detail: Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func frames(count: int) -> void:
	for i in count:await physics_frame

func _run() -> void:
	Engine.max_fps=0
	world=Node3D.new();root.add_child(world);world.add_child(Bridge.new())
	stream=Stream.new();world.add_child(stream)
	var material:=StandardMaterial3D.new();material.albedo_color=Color(.4,.5,.2)
	stream.configure(material)
	var path: Array[Vector3]=[Vector3(-250,34,848),Vector3(-205,37,940),Vector3(-151,41.7,996)]
	stream.set_observers([path[0],path[1],path[2]])
	var deadline:=Time.get_ticks_msec()+25000
	while Time.get_ticks_msec()<deadline:
		if stream.is_area_ready(path[0],10) and stream.is_area_ready(path[1],8) and stream.is_area_ready(path[2],8):break
		await process_frame
	var ready: bool=stream.is_area_ready(path[0],10) and stream.is_area_ready(path[1],8) and stream.is_area_ready(path[2],8)
	check("actual streamed valley-road collision is ready before spawn",ready,stream.diagnostics())
	if not ready:await _finish();return
	car=Pickup.new()
	car.configure_owned({"id":"graded_pickup","owner":"bog_aziz","home":"bog_home_03"},Layout.walk_height)
	car.position=path[0]+Vector3.UP*.75
	var forward:=path[1]-path[0]
	car.rotation.y=atan2(-forward.x,-forward.z)
	car.audio_enabled=false;world.add_child(car);car.set_observer(car.position)
	car.restore_cargo_manifest([{"slot":0,"item_id":"produce_a","label":"Зардолу","mass_kg":150.0},{"slot":1,"item_id":"produce_b","label":"Зардолу","mass_kg":150.0}])
	actor=Resident.new();actor.actor_id="bog_aziz";actor.home_id="bog_home_03";actor.visuals_enabled=false
	actor.position=car.transform*Vector3(-5.4,0,1.7)
	actor.position.y=Layout.walk_height(actor.position.x,actor.position.z)+.045
	world.add_child(actor)
	control=Driver.new();control.configure(Layout.walk_height,Callable(),stream.is_area_ready,stream.pin_ground);world.add_child(control)
	control.trip_finished.connect(func(id,done,reason):completion.append({"id":id,"done":done,"reason":reason}))
	await frames(150)
	check("owner starts from actual valley parking without teleporting",control.begin_trip(actor,car,path),{"actor":actor.position,"car":car.position})
	var minimum_up:=1.0
	var maximum_step:=0.0
	var maximum_road_gap:=0.0
	var maximum_support_error:=0.0
	var driving_frames:=0
	var contact_frames:=0
	var previous:=car.global_position
	var deadline_sim:=9500
	for i in deadline_sim:
		await physics_frame
		stream.set_observers([car.global_position])
		car.set_observer(car.global_position)
		if control.state=="drive":
			driving_frames+=1
			if car.wheel_contacts.all(func(value):return value):contact_frames+=1
			maximum_step=maxf(maximum_step,car.global_position.distance_to(previous))
			maximum_road_gap=maxf(maximum_road_gap,Layout.road_distance(car.position.x,car.position.z))
			maximum_support_error=maxf(maximum_support_error,absf(car.position.y-Layout.walk_height(car.position.x,car.position.z)-.68))
			minimum_up=minf(minimum_up,car.global_basis.y.dot(Vector3.UP))
		previous=car.global_position
		if control.state=="idle":break
	check("loaded pickup drives the real rising valley road to its end",completion.size()==1 and completion[0].done and car.position.distance_to(path.back())<2.0 and control.driven_metres>170 and car.position.y>40.8,{"completion":completion,"controller":control.diagnostics(),"position":car.position})
	check("physical movement stays continuous through streamed cells",maximum_step<.20 and driving_frames>300 and maximum_support_error<.30,{"max_step_m":maximum_step,"surface_error_m":maximum_support_error,"driving_frames":driving_frames})
	check("all four tyres stay supported on the graded road",float(contact_frames)/maxi(1,driving_frames)>.98 and minimum_up>.94,{"four_contact_ratio":float(contact_frames)/maxi(1,driving_frames),"minimum_upright_dot":minimum_up})
	check("native steering remains inside the actual road corridor",maximum_road_gap<1.85 and control.maximum_path_error<1.85,{"maximum_road_distance_m":maximum_road_gap,"controller_error_m":control.maximum_path_error})
	check("owner exits onto streamed supporting ground at the destination",not control.is_active() and not actor.seated and car.seat_of(actor)==-1 and stream.is_ground_ready(actor.position) and absf(actor.position.y-Layout.walk_height(actor.position.x,actor.position.z))<.16,{"actor":actor.position,"terrain_y":Layout.walk_height(actor.position.x,actor.position.z)})
	await _finish()

func _finish() -> void:
	var passed:=checks.all(func(item):return item.passed)
	var file:=FileAccess.open("res://build/rural-driver-route.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"scope":"Godot4.6.3 native WorldStream heightmap collision on the actual181m valley-road segment; no complete main-world props/NPC schedule claim."},"\t"));file.close()
	stream.shutdown()
	world.queue_free();await frames(14)
	print("OROM_RURAL_DRIVER_ROUTE_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
