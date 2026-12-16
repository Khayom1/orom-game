extends SceneTree
## Isolated chassis and ownership integration. No production spawn count claim.
const Compact = preload("res://game/rural_compact.gd")
var checks := []
var samples := []
var failed := 0
var world: Node3D
var cars: Array[RigidBody3D] = []
var drivers: Array[CharacterBody3D] = []

func _initialize() -> void: run.call_deferred()

func check(name: String, ok: bool, measured: Variant="") -> void:
	if not ok: failed += 1
	checks.append({"test":name,"passed":ok,"observed":measured})
	print(("PASS " if ok else "FAIL ")+name+" "+str(measured))

func frames(count: int) -> void:
	for i in count: await physics_frame

func platform(center: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = dimensions
	body.add_child(box)
	world.add_child(body)

func make_vehicle(kind: String, id: String, place: Vector3) -> RigidBody3D:
	var car := Compact.new()
	car.configure_owned({"kind":kind,"id":id,"owner":"test_owner_"+id,"home":"test_home_"+id,
		"at":Vector2(place.x,place.z),"yaw":0.0,"color":Color("aaaeb0") if kind=="hatchback" else Color("eeeae1")},
		func(_x: float,_z: float)->float: return 10.0)
	car.position = place
	world.add_child(car)
	car.set_observer(place)
	return car

func panels(car: RigidBody3D) -> void:
	for door in car.doors: door.set_open(true)
	await frames(56)
	check(car.kind+" all articulated panels open",car.doors.size()==6 and car.doors.all(func(d):return d.fraction>.99))
	for door in car.doors: door.set_open(false)
	await frames(56)
	check(car.kind+" latch and hood closed",car.doors.all(func(d): return d.fraction<.01))

func visual() -> void:
	root.size = Vector2i(1200,720)
	var scene := WorldEnvironment.new()
	scene.environment = Environment.new()
	scene.environment.background_mode = Environment.BG_COLOR
	scene.environment.background_color = Color("adbdc8")
	scene.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	scene.environment.ambient_light_color = Color("eaf2ff")
	scene.environment.ambient_light_energy = .53
	world.add_child(scene)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-43,-39,0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(150,150)
	ground.position = Vector3(0,10,150)
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.albedo_color = Color("837769")
	world.add_child(ground)
	var camera := Camera3D.new()
	camera.near = .03
	world.add_child(camera)
	for car in cars:
		for angle in ["front","rear","dash","open"]:
			if angle=="open":
				for door in car.doors: door.set_open(true)
				await frames(55)
			camera.fov = 40.
			camera.position = car.global_position+(Vector3(-4.4,1.73,-5.27) if angle=="front" else Vector3(4.5,1.68,5.1))
			camera.look_at(car.global_position+Vector3.UP*.29)
			if angle=="dash":
				camera.fov = 80.
				camera.global_transform = car.camera_transform(true)
				camera.rotate_object_local(Vector3.RIGHT,-.228)
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			var err := root.get_texture().get_image().save_png("res://build/compact-"+car.kind+"-"+angle+".png")
			print("CAPTURE ",car.kind," ",angle," ",err)
			if err!=OK: failed += 1
	quit(failed)

func run() -> void:
	Engine.max_fps = 0
	world = Node3D.new()
	root.add_child(world)
	platform(Vector3(0,9.5,150),Vector3(120,1,100))
	DirAccess.make_dir_recursive_absolute("res://build")
	cars.append(make_vehicle("hatchback","qa_hatch",Vector3(-7,10.59,161)))
	cars.append(make_vehicle("sedan","qa_sedan",Vector3(7,10.59,161)))
	await frames(90)
	if "--compact-images" in OS.get_cmdline_user_args():
		await visual()
		return
	var hatch := cars[0]
	var sedan := cars[1]
	check("Different silhouettes, masses and footprints",hatch.mass==1085 and sedan.mass==1285
		and hatch.art.get_node("Body").mesh.get_aabb().size.z+0.4<sedan.art.get_node("Body").mesh.get_aabb().size.z
		and hatch.doors[5].position.y>sedan.doors[5].position.y+.55,
		[hatch.art.get_node("Body").mesh.get_aabb().size,sedan.art.get_node("Body").mesh.get_aabb().size])
	for car in cars:
		var kind: String = car.kind
		var mesh_count := 0
		var triangles := 0
		var valid := true
		for node in car.find_children("*","MeshInstance3D",true,false):
			mesh_count += 1
			for i in node.mesh.get_surface_count():
				var indices: int = node.mesh.surface_get_array_index_len(i)
				triangles += (indices if indices>0 else node.mesh.surface_get_array_len(i))/3
				for n in node.mesh.surface_get_arrays(i)[Mesh.ARRAY_NORMAL]: valid = valid and n.is_normalized()
		check(kind+" normalized geometry, bounded batches and triangles",valid and mesh_count<27 and triangles<8800,[mesh_count,triangles])
		check(kind+" 4 tyre contacts and settled",car.wheel_contacts.count(true)==4 and car.movement_speed()<.06,[car.global_position,car.compression.duplicate()])
		check(kind+" gauge/steering and camera below roof",car.instruments!=null and car.camera_transform(true).origin.y<car.global_position.y+car._roof
			and car.steering_grip_frame().origin.distance_to(car.steering_wheel.global_position)<.001)
		await panels(car)
		var actor := CharacterBody3D.new()
		world.add_child(actor)
		drivers.append(actor)
		actor.global_position = car.global_transform*Vector3(-1.65,0,0)
		car.board_requested.connect(func(who: Node3D,seat: int): car.board(who,seat))
		check(kind+" guest blocked without loan",not car.board(actor,0) and not car.engine_running)
		car.set_guest_access(true)
		check(kind+" driver door boards with existing grant",car.doors[0].use(actor,&"vehicle_enter") and car.seat_of(actor)==0 and car.engine_running)
		car.toggle_lights()
		car.set_weather(0.0,.22)
	await frames(160)
	check("Repurposed gauges and lamps have class-specific engine pitch",hatch.engine_sound.playing and sedan.engine_sound.playing
		and hatch.engine_sound.pitch_scale>sedan.engine_sound.pitch_scale and hatch.headlights[0].visible and sedan.wipers_on,
		[hatch.engine_sound.pitch_scale,sedan.engine_sound.pitch_scale])
	platform(Vector3(0,10.014,157.4),Vector3(34,.028,.24))
	for car in cars: car.set_drive_input(1,0,0)
	var crest := [0.,0.]
	for i in 144:
		await physics_frame
		for n in 2:
			var car := cars[n]
			crest[n] = maxf(crest[n],car.compression.max())
			if (i+1)%24==0:
				samples.append([car.kind,i+1,car.speed_mps,car.global_position.z,car.compression.duplicate(),car.wheel_contacts.count(true)])
	check("Both FWD cars traverse the same 28 mm ridge",hatch.global_position.z<156 and sedan.global_position.z<156
		and crest.min()>.12 and hatch.wheel_contacts.count(true)==4 and sedan.wheel_contacts.count(true)==4,crest)
	check("Different acceleration on matched pedals",hatch.speed_mps>3 and sedan.speed_mps>hatch.speed_mps+.20,[hatch.speed_mps,sedan.speed_mps])
	for car in cars:
		car.set_weather(.75,.58)
		car.set_drive_input(.33,.47,0)
	await frames(67)
	check("Wet turn on both distinct racks",absf(hatch.rotation.y)>.12 and absf(sedan.rotation.y)>.12
		and absf(hatch.steering_angle)>absf(sedan.steering_angle) and hatch.wheel_contacts.count(true)==4 and sedan.wheel_contacts.count(true)==4,
		[hatch.rotation.y,sedan.rotation.y,hatch.steering_angle,sedan.steering_angle])
	for i in 2:
		var car := cars[i]
		check(car.kind+" moving exit denied",not car.request_exit(drivers[i]))
		car.set_drive_input(0,0,1)
	await frames(180)
	for i in 2:
		var car := cars[i]
		var driver := drivers[i]
		check(car.kind+" brake, safe exit and release",car.movement_speed()<.09 and car.request_exit(driver)
			and car.leave(driver) and not car.engine_running,car.movement_speed())
		var copy := make_vehicle(car.kind,"qa_replica"+str(i),car.global_position+Vector3.RIGHT*35.)
		copy.set_network_authority(false)
		copy.apply_network_state(car.get_network_state(),.1)
		check(car.kind+" remote replay and shared geometry",copy.freeze and copy._remote_valid
			and copy.art.get_node("Body").mesh==car.art.get_node("Body").mesh and copy.doors.size()==6
			and copy.global_position.distance_to(car.global_position)<.001 and copy.wheels.size()==4)
		copy.queue_free()
		car.doors[0].set_open(false)
		car.set_observer(Vector3(330,10,180))
	await frames(220)
	for car in cars:
		check(car.kind+" unoccupied car conserves physics when distant",car.freeze and car._hibernating,car.movement_speed())
		car.set_observer(car.global_position)
		check(car.kind+" near observer wakes again",not car.freeze and not car._hibernating)
	var file := FileAccess.open("res://build/rural-compact.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"failures":failed,"checks":checks,
		"columns":["kind","tick","speed_mps","world_z_m","spring_compression_m","contact_count"],"trace":samples},"  ")+"\n")
	file.close()
	print("COMPACT ",checks.size()-failed,"/",checks.size())
	world.queue_free()
	# Fixed simulated frames alone cannot retire native Vorbis mixer buffers.
	for i in 18:
		OS.delay_msec(15)
		await process_frame
	quit(1 if failed>0 else 0)
