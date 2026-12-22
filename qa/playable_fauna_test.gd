extends SceneTree
## Production Main, fresh spawn, physical phone screen touches and W.
## One disclosed player-only checkpoint on the surveyed meadow road.
## The animals are never moved by the fixture. With a display, additionally
## capture the live viewport. Headless projection is NOT a rendered frame.
const Scene = preload("res://game/main.tscn")
const Layout = preload("res://game/rural_layout.gd")
const Shore = preload("res://game/shore.gd")
var game: Node3D
var checks: Array[Dictionary] = []
var shots: Array[String] = []

func _initialize() -> void: run.call_deferred()
func check(test: String, ok: bool, detail: Variant = "") -> bool:
	checks.append({"test":test,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+test+" "+str(detail))
	return ok

func frames(n: int) -> void:
	for i in n: await physics_frame

func snap(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var pixels := root.get_texture().get_image()
	if pixels and not pixels.is_empty() and pixels.save_png("user://fauna-"+label+".png") == OK:
		shots.append(label)

func exposed(body: Node3D, at: Vector3) -> bool:
	var eye := root.get_camera_3d()
	if eye != game.player.camera or not body.is_visible_in_tree() or not eye.is_position_in_frustum(at):
		return false
	if not root.get_visible_rect().has_point(eye.unproject_position(at)): return false
	var query := PhysicsRayQueryParameters3D.create(eye.global_position,at)
	if body is CollisionObject3D: query.exclude = [body.get_rid()]
	return eye.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func tap(at: Vector2) -> void:
	var phone: Node3D = game.products.phone
	var event := InputEventScreenTouch.new()
	event.index = 4
	event.position = phone.focus_camera.unproject_position(phone.screen_to_global(at))
	event.pressed = true
	phone.handle_input(event)
	event.pressed = false
	phone.handle_input(event)
	await process_frame

func forward(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	root.size = Vector2i(1280,720)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	Engine.max_fps = 0
	await frames(30)
	var herd: Node3D = game.rural_fauna
	var start: Vector3 = game.player.global_position
	var away: float = start.distance_to(herd.records[0].position)
	check("Four existing identities distant at cold start; no remote bodies",
		herd.records.size()==4 and away>1400 and herd.bodies.is_empty(), [start,away])
	var birds := 0
	for bird: Node3D in game.life.birds:
		if exposed(bird,bird.global_position+Vector3.UP*.09): birds+=1
	check("Original seven sparrow slots remain independent",game.life.birds.size()==7,
		{"clear_camera_rays":birds})
	var pair := get_nodes_in_group("orom_lake_duck")
	var ducks: Node3D = game.products.objects.get("ducks")
	var seen := 0
	var projections := []
	var triangles := 0
	var opaque := true
	var surfaces := 0
	var origins := []
	for duck: Node3D in pair:
		origins.append(duck.global_position)
		var box := Rect2()
		var first := true
		for mesh: MeshInstance3D in duck.get_children():
			surfaces+=mesh.mesh.get_surface_count()
			var mat := mesh.get_active_material(0) as StandardMaterial3D
			opaque = opaque and mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			var faces := mesh.mesh.get_faces()
			triangles+=faces.size()/3
			for v in faces:
				var point: Vector2 = game.player.camera.unproject_position(mesh.to_global(v))
				if first: box = Rect2(point,Vector2.ZERO); first = false
				else: box = box.expand(point)
		projections.append({"rect":box,"at":duck.global_position})
		if exposed(duck,duck.global_position+Vector3.UP*.105) and box.size.x>=15 and box.size.y>=8:
			seen+=1
	check("Default start has two visible-sized, unoccluded domestic swimmers",seen==2,projections)
	check("Four opaque surfaces, bounded geometry",opaque and surfaces==4 and triangles>500 and triangles<=1800,[surfaces,triangles])
	await snap("coast")
	var phone: Node3D = game.products.phone
	phone.toggle()
	phone._update_pose(.5)
	phone.set_focus(true)
	phone.ui.show_home(0)
	await tap(Vector2(70,407))
	if check("Handset tap opens Maps",phone.ui.current_app=="maps",phone.ui.current_app):
		var map: Control = phone.ui._map
		await tap(Vector2(89,182))
		var fits := true
		var distance := 0.0
		var last := start
		for p: Vector3 in map._route_points:
			distance+=last.distance_to(p)
			last = p
			fits = fits and Rect2(Vector2(36,70),map.size-Vector2(72,140)).has_point(map.world_to_map(Vector2(p.x,p.z)))
		check("One screen tap fits the current road graph to the pasture",
			map.destination=="meadow" and not map.follow and map._route_points.size()>4 and fits,
			[map.destination,map.zoom,map._route_points.size(),distance])
		await snap("map")
	phone.put_away()
	await frames(40)
	if ducks == null or pair.size()!=2:
		await finish()
		return
	var water := true
	var tipped := false
	for frame in 330:
		await physics_frame
		for i in 2:
			var p: Vector3 = pair[i].global_position
			water = water and Shore.height(p.x,p.z)<p.y-.08
			tipped = tipped or ducks.necks[i].rotation.x>.8
	check("Both swim independently above the bed and dabble",
		water and tipped and pair[0].position.distance_to(origins[0])>.7 and pair[1].position.distance_to(origins[1])>.7,
		[pair[0].position,pair[1].position,tipped,water])
	var packed: PackedVector4Array = game.products.objects.capture_state().ducks
	# Exercise the actual shared-state adapter without opening a socket.
	var objects: Node = game.products.objects
	var lan: Node = game.products.lan
	lan.state = "connected"
	objects.role_changed(true)
	objects.receive_state({"stones":[],"birds":[]})
	check("Legacy host leaves the pair hidden, not guest-simulated",not ducks._sampled and not ducks.visible)
	objects.receive_state({"stones":[],"birds":[],"ducks":packed})
	var bad := packed.duplicate()
	bad[0].z = .1
	bad[1].x = NAN
	objects.receive_state({"stones":[],"birds":[],"ducks":bad})
	check("Guest holds the original pair on forged packet; bounded wire extension",ducks.capture_state()==packed and ducks._sampled and var_to_bytes(packed).size()<64,var_to_bytes(packed).size())
	lan.state = "offline"
	objects.role_changed(false)
	var before: Vector3 = game.player.global_position
	forward(true)
	var escape_speed := 0.0
	var clearance := INF
	for step in 315:
		await physics_frame
		for i in 2:
			escape_speed = maxf(escape_speed,ducks._velocities[i].length())
			clearance = minf(clearance,pair[i].global_position.distance_to(game.player.global_position))
	forward(false)
	await frames(8)
	check("Normal walk from spawn reaches the beach without a duck blocker",
		before.z-game.player.position.z>5.0 and pair.size()==2,game.player.position)
	check("A wading player triggers offshore avoidance without overlap",escape_speed>.8 and clearance>.7,[escape_speed,clearance])
	await snap("shore")
	# A real world checkpoint loads the approach, not a hand-placed herd.
	var checkpoint: Dictionary = game.world_save.capture_state()
	var road := Vector3(331.9,Layout.walk_height(331.9,1335.5),1335.5)
	checkpoint.player.position = road
	checkpoint.player.yaw = atan2(-85,-75)
	var restore_ok: bool = game.world_save.restore_state(checkpoint)
	var deadline := Time.get_ticks_msec()+32000
	while not game.world_save._pending.is_empty() and Time.get_ticks_msec()<deadline: await process_frame
	if not check("Player-only meadow road fixture uses real ground-ready restore",
		restore_ok and game.player.enabled and game.player.position.distance_to(road)<1.0,game.player.position):
		await finish()
		return
	var began := Time.get_ticks_msec()
	var steps := 0
	while herd.bodies.size()<4 and steps<360:
		await physics_frame
		steps+=1
	await frames(25)
	check("Exactly four bodies activate while lake simulation sleeps",
		herd.bodies.size()==4 and not ducks.visible and not ducks._active,
		{"physics_steps":steps,"wall_ms":Time.get_ticks_msec()-began})
	forward(true)
	var goal := Vector2(367,1366.5)
	var stride := 0
	while stride<1500:
		await physics_frame
		stride+=1
		var p: Vector3 = game.player.global_position
		if Vector2(p.x,p.z).distance_to(goal)<.55: break
	forward(false)
	await frames(30)
	var count := 0
	var grounded := 0
	for animal: CharacterBody3D in herd.bodies.values():
		if animal.skeleton != null and animal.skeleton.get_bone_count()==15 and animal.is_on_floor(): grounded+=1
		if exposed(animal,animal.global_position+Vector3.UP*.62): count+=1
	check("Actual W approach on the pasture road reveals skinned grounded goats",
		stride<1500 and grounded==4 and count>0,
		{"end":game.player.position,"ticks":stride,"shown":count,"grounded":grounded,"metres":road.distance_to(game.player.position)})
	await snap("meadow")
	phone.toggle()
	phone._update_pose(.5)
	phone.set_focus(true)
	phone.ui.show_home(0)
	await tap(Vector2(70,407))
	if check("Player can reopen Maps by the pasture",phone.ui.current_app=="maps",phone.ui.current_app):
		var map: Control = phone.ui._map
		await tap(Vector2(89,182))
		var fits := true
		for row in herd.records:
			fits = fits and Rect2(Vector2(35,60),map.size-Vector2(70,120)).has_point(map.world_to_map(Vector2(row.position.x,row.position.z)))
		check("Near the meadow the button fits live herd positions",fits and map.zoom>1.5 and map.destination=="meadow",[map.zoom,map.destination])
		await snap("meadow-map")
	phone.put_away()
	await finish()

func finish() -> void:
	var failed := checks.filter(func(row): return not row.passed).size()
	var report := {"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),
		"captures":shots,"checks":checks,"failed":failed}
	var file := FileAccess.open("user://playable-fauna.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	game.queue_free()
	await frames(8)
	print("OROM_PLAYABLE_FAUNA checks=",checks.size()," failed=",failed)
	quit(0 if failed==0 else 1)
