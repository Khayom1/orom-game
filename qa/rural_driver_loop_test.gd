extends SceneTree
## The actual Bogiston buildings/fences, streamed road collision and work pickup.
const Stream=preload("res://game/world_stream.gd")
const Layout=preload("res://game/rural_layout.gd")
const Settlement=preload("res://game/settlement.gd")
const Pickup=preload("res://game/rural_pickup.gd")
const Resident=preload("res://game/village_resident.gd")
const Driver=preload("res://game/rural_driver.gd")
var world: Node3D
var stream: Node3D
var site: Node3D
var car: RigidBody3D
var actor: CharacterBody3D
var control: Node
var checks: Array[Dictionary]=[]
var completion: Array=[]

func _initialize() -> void:_run.call_deferred()
func frames(count: int) -> void:
	for i in count:await physics_frame
func check(label: String, ok: bool, detail: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func point(x: float,z: float) -> Vector3:return Vector3(x,Layout.walk_height(x,z),z)

func loop_route() -> Array[Vector3]:
	var path: Array[Vector3]=[point(-235,840),point(-238,826),point(-238,774)]
	for i in range(1,13):
		var angle: float=-PI*float(i)/12.0
		path.append(point(-250+12*cos(angle),774+12*sin(angle)))
	path.append(point(-262,826))
	for i in range(1,13):
		var angle: float=PI-PI*float(i)/12.0
		path.append(point(-250+12*cos(angle),826+12*sin(angle)))
	path.append(point(-238,824));path.append(point(-235,818))
	return path

func _run() -> void:
	Engine.max_fps=0
	world=Node3D.new();root.add_child(world)
	stream=Stream.new();world.add_child(stream)
	var material:=StandardMaterial3D.new();stream.configure(material)
	stream.set_observers([point(-250,800)])
	var ready:=false;var deadline:=Time.get_ticks_msec()+25000
	while Time.get_ticks_msec()<deadline:
		ready=stream.is_area_ready(point(-250,800),55)
		if ready:break
		await process_frame
	check("real Bogiston road collision is ready over the whole local circuit",ready)
	if not ready:await _finish();return
	site=Settlement.new();site.configure(Layout.walk_height);site.configure_site(Layout.VILLAGES[0]);world.add_child(site)
	check("actual inhabited homes and bakery fences are present",site.is_built and site.homes.size()==3 and site.doors.size()==10 and site.service_kind=="bakery")
	car=Pickup.new();car.configure_owned({"id":"bogiston_pickup","owner":"bog_aziz","home":"bog_home_03"},Layout.walk_height)
	car.position=point(-235,840)+Vector3.UP*.75;car.rotation.y=0;car.audio_enabled=false
	world.add_child(car);car.set_observer(car.position)
	car.restore_cargo_manifest([{"slot":0,"item_id":"flour_delivery","label":"Орд","mass_kg":20.0}])
	actor=Resident.new();actor.actor_id="bog_aziz";actor.home_id="bog_home_03";actor.visuals_enabled=false
	actor.position=point(-241,843)+Vector3.UP*.045;world.add_child(actor)
	control=Driver.new();control.configure(Layout.walk_height,Callable(),stream.is_area_ready,stream.pin_ground);world.add_child(control)
	control.trip_finished.connect(func(id,done,reason):completion.append({"id":id,"done":done,"reason":reason}))
	await frames(150)
	check("parked footprint rests on all four springs inside the flat village pad",car.wheel_contacts==[true,true,true,true] and car.global_basis.y.dot(Vector3.UP)>.995 and car.compression.all(func(value):return value>.03 and value<.25) and car.movement_speed()<.10,car.telemetry())
	var support: Array=[]
	for local: Vector3 in car.PICKUP_ANCHORS:
		var at: Vector3=car.global_transform*local
		var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*6,at-Vector3.UP*6,1)
		var hit:=world.get_world_3d().direct_space_state.intersect_ray(query)
		support.append({"at":at,"analytic":Layout.walk_height(at.x,at.z),"body":str(hit.collider.get_path()) if not hit.is_empty() else "none","actual":hit.position if not hit.is_empty() else Vector3.ZERO,"normal":hit.normal if not hit.is_empty() else Vector3.ZERO})
	print("LOOP_START_SUPPORT ",JSON.stringify({"basis":car.basis,"support":support}))
	var path:=loop_route()
	check("validated parked owner starts a real local supply trip",control.begin_trip(actor,car,path),{"car":car.telemetry(),"actor":actor.position,"car_position":car.position,"approach_clear":control._clear_approach(actor,Vector3(car.position.x-2.5,Layout.walk_height(car.position.x-2.5,car.position.z)+.045,car.position.z))})
	var worst_error:=0.0;var slow_frames:=0;var tilted:=false;var max_step:=0.0
	var old:=car.position
	for i in 11000:
		await physics_frame
		car.set_observer(car.global_position)
		if control.state=="drive":
			worst_error=maxf(worst_error,control.maximum_path_error)
			if control.blocked:slow_frames+=1
			tilted=tilted or car.global_basis.y.dot(Vector3.UP)<.92
			max_step=maxf(max_step,car.position.distance_to(old))
		old=car.position
		if control.state=="idle":break
	check("actual home and garden collisions permit the complete local circuit",completion.size()==1 and completion[0].done and control.driven_metres>170,{"completion":completion,"controller":control.diagnostics(),"position":car.position,"blocked_frames":slow_frames})
	check("loaded worktruck negotiates the12m road arcs without clipping or tipping",worst_error<1.85 and not tilted and max_step<.20,{"error_m":worst_error,"largest_step_m":max_step})
	check("unloading stop leaves the main road and community fence clear",car.position.distance_to(path.back())<1.8 and car.movement_speed()<.10 and car.position.x>-237,{"position":car.position,"yaw":car.rotation.y})
	var tail: Node3D=car.doors[5]
	tail.set_open(true);await frames(70)
	var loading: Vector3=car.global_transform*Vector3(0,0,4.3)
	loading.y=Layout.walk_height(loading.x,loading.z)+.045
	check("rear unloading door opens beside the actual bakery gate",tail.fraction>.99 and not tail.obstructed and car._clear_exit(loading,actor),{"rear_access":loading,"gate":site.walk_points[-2]})
	check("driver exits through actual streamed support beside the parked truck",car.seat_of(actor)==-1 and not actor.seated and actor.is_physics_processing() and stream.is_ground_ready(actor.position))
	await _finish()

func _finish() -> void:
	var passed:=checks.all(func(item):return item.passed)
	var file:=FileAccess.open("res://build/rural-driver-loop.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"scope":"Actual Bogiston Settlement geometry/fences, native streamed terrain and20kg loaded pickup; separate from complete product dispatcher/job execution."},"\t"));file.close()
	if stream!=null:stream.shutdown()
	world.queue_free();await frames(14)
	print("OROM_RURAL_DRIVER_LOOP_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
