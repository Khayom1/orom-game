extends SceneTree
## Real OROM Main, existing Sarband approach, no changes to gameplay harness.
const Main = preload("res://game/main.tscn")
const Manager = preload("res://game/courtyard_hens.gd")
const Climate = preload("res://game/climate.gd")
const Village = preload("res://game/village_layout.gd")
var game: Node3D
var hens: Node3D
var checks := 0
var fails := 0
var samples: Array[Dictionary] = []

func _initialize() -> void: _run.call_deferred()

func frames(n: int) -> void:
	for i in n: await physics_frame

func check(name: String, ok: bool, detail: Variant="") -> void:
	checks += 1
	if not ok: fails += 1
	print(("PASS " if ok else "FAIL ")+name+" "+str(detail))

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func floor_at(x: float, z: float) -> Vector3:
	return Vector3(x,game._walk_height(x,z)+.06,z)

func put(at: Vector3, direction: float, looking := -.24) -> void:
	game.player.global_position = at
	game.player.reset_motion()
	game.player.yaw = direction
	game.player.pitch = looking
	game.player.first_person = true
	await frames(30)

func clear_sight(target: Vector3) -> bool:
	var camera: Camera3D = game.player.camera
	if not camera.is_position_in_frustum(target): return false
	var sight := PhysicsRayQueryParameters3D.create(camera.global_position,target,1|16)
	return game.get_world_3d().direct_space_state.intersect_ray(sight).is_empty()

func geometry() -> void:
	var triangles := 0
	var surfaces := 0
	var normals_valid := true
	for node in hens.find_children("*","MeshInstance3D",true,false):
		if node.mesh == null: continue
		triangles += node.mesh.get_faces().size()/3
		surfaces += node.mesh.get_surface_count()
		for surface in node.mesh.get_surface_count():
			for normal in node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_NORMAL]:
				if not normal.is_finite() or absf(normal.length_squared()-1.0)>.025:
					normals_valid = false
	check("Near mobile geometry budget",triangles>1700 and triangles<=3500 and surfaces<=19 and normals_valid,[triangles,surfaces,normals_valid])
	check("No collider, player blocker, trigger or per-bird audio",hens.find_children("*","CollisionObject3D",true,false).is_empty() and hens.find_children("*","AudioStreamPlayer3D",true,false).is_empty() and get_nodes_in_group("orom_courtyard_hen").size()==3)
	for h in hens.flock:
		var at: Vector3 = h.body.global_position
		var support: Vector3 = hens._floor(Vector2(h.at.x,h.at.z))
		check("Garden ground, no porch/road overlap",support.is_finite() and absf(h.at.y-support.y)<.025 and not game.settlement.under_roof(at+Vector3.UP*.5) and Village.road_distance(at.x,at.z)>3.1,[at,support,Village.road_distance(at.x,at.z)])

func timing(active: bool) -> void:
	hens._watch.stop()
	hens.set_physics_process(active)
	hens.visible=active
	await frames(30)
	var start_steps: int = hens.simulation_steps
	var raw: Array[int] = []
	var mark := Time.get_ticks_usec()
	for i in 100:
		await physics_frame
		var now := Time.get_ticks_usec()
		raw.append(now-mark)
		mark = now
	raw.sort()
	var delta_steps: int = hens.simulation_steps-start_steps
	var row := {"active":active,"steps":delta_steps,"count":raw.size(),"median_usec":raw[49],"p95_usec":raw[94]}
	samples.append(row)
	check("Matched headless callback bound, active "+str(active),delta_steps>=14 and delta_steps<=18 if active else delta_steps==0,row)

func _run() -> void:
	Engine.max_fps=0
	root.size=Vector2i(1280,720)
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	await frames(48)
	hens=game.get_node_or_null("CourtyardHens")
	check("Authored Main registers one dormant flock at beach",is_instance_valid(hens) and hens._at_rest and hens.flock.is_empty() and hens.simulation_steps==0)
	if not is_instance_valid(hens):
		quit(1)
		return
	check("Existing two ducks, seven sparrows, four goat records",get_nodes_in_group("orom_lake_duck").size()==2 and game.life.birds.size()==7 and game.rural_fauna.records.size()==4)
	var yard := floor_at(10.25,126.85)
	await put(yard,-PI*.5)
	await frames(25)
	check("Existing route wakes exactly three hens",hens.visible and not hens._at_rest and hens.flock.size()==3 and hens.simulation_steps>0)
	if hens.flock.size()!=3:
		quit(1)
		return
	geometry()
	var start: Vector3 = game.player.global_position
	key(KEY_W,true)
	await frames(102)
	key(KEY_W,false)
	var entered: Vector3 = game.player.global_position
	check("Ordinary movement from the public lane towards the home",entered.x>start.x+2.6 and game.player.is_on_floor(),[start,entered])
	await frames(8)
	var seen := 0
	var camera_start: Vector3 = game.player.camera.global_position
	var point: Vector3 = hens.to_global(Vector3(Manager.CENTER.x,.28,Manager.CENTER.y))
	var dir: Vector3 = (point-camera_start).normalized()
	game.player.yaw = atan2(-dir.x,-dir.z)
	game.player.pitch = clampf(asin(dir.y),-1.18,.68)
	await frames(24)
	for h in hens.flock:
		if clear_sight(h.body.global_position+Vector3.UP*.24): seen += 1
	check("Ordinary camera has unobstructed garden hen sightlines",seen>=2,[seen,game.player.camera.global_position])
	# Return to the same public lane before observing a full 5.8-second
	# browse cycle. Waiting in alarm range would intentionally suppress pecks.
	await put(yard,-PI*.5)
	var peck_frames: Array[int] = [0,0,0]
	var walked: Array[float] = [0.0,0.0,0.0]
	var strides: Array[float] = []
	for h in hens.flock: strides.append(h.stride)
	for i in 396:
		await physics_frame
		for h in hens.flock:
			walked[h.index] = maxf(walked[h.index],h.stride-strides[h.index])
			if h.mode==&"forage" and h.peck>.65 and h.rig.head.rotation.x<-.75:
				peck_frames[h.index] += 1
	check("A full unalarmed browse cycle has gait and actual bill dips",
		walked.all(func(span):return span>1.0) and peck_frames.all(func(count):return count>=4),[walked,peck_frames])
	var alarm_count: int=hens.avoidance_steps
	var previous: Vector3=hens.flock[0].at
	var location: Vector3=hens.flock[0].body.global_position
	# Stage the ordinary observer near the hen, then sample the whole retreat.
	# A finished retreat should not be required to continue fleeing at frame 80.
	var intruder := floor_at(location.x-.68,location.z)
	game.player.global_position = intruder
	game.player.reset_motion()
	var retreat_frames := 0
	for i in 82:
		await physics_frame
		if hens.flock[0].mode==&"avoid": retreat_frames += 1
	var final: Vector3 = hens.flock[0].body.global_position
	var moved: float = hens.flock[0].at.distance_to(previous)
	var retreat_gain := Vector2(final.x,final.z).distance_to(Vector2(intruder.x,intruder.z))-.68
	check("Proximity produces sustained observable retreat onset",
		hens.avoidance_steps>alarm_count and retreat_frames>=4,[hens.avoidance_steps-alarm_count,retreat_frames])
	check("Retreat increases real player clearance without leaving the garden",
		moved>.12 and retreat_gain>.16 and Manager.POCKET.has_point(Vector2(hens.flock[0].at.x,hens.flock[0].at.z)),[moved,retreat_gain])
	await put(yard,-PI*.5)
	var recovered := 0
	for i in 42:
		await physics_frame
		if hens.flock[0].mode in [&"browse",&"forage"]: recovered+=1
	check("Settles back to ordinary behavior once the player leaves",recovered>=36,recovered)
	game.climate.elapsed_seconds=(22.0-Climate.START_HOUR)*Climate.SECONDS_PER_HOUR
	await frames(580)
	var perched := 0
	for h in hens.flock:
		if h.mode==&"roost" and h.at.distance_to(hens._perch_point(h.index))<.012: perched+=1
	check("Dusk perch reached, no floating or teleport-only test",perched==3,perched)
	game.climate.elapsed_seconds=0
	await frames(105)
	check("Dawn activity leaves the roost",hens.flock.all(func(h):return h.mode not in [&"roost",&"hop_down",&"seek_roost"]))
	# Repeated A/B in the same loaded scene and pose, active manager vs the
	# same manager disabled. Timings are host observations, not device FPS.
	for enable in [false,true,true,false]:
		await timing(enable)
	# Direct cost of the production controller is a separate host diagnostic
	# (manually called once per native physics frame; no duplicate callback).
	var controller: Array[int] = []
	hens.show()
	for i in 120:
		await physics_frame
		var began := Time.get_ticks_usec()
		hens._physics_process(1.0/60.0)
		controller.append(Time.get_ticks_usec()-began)
	controller.sort()
	var controller_row := {"count":controller.size(),"median_usec":controller[59],"p95_usec":controller[113]}
	print("COURTYARD_CONTROLLER ",controller_row)
	hens._watch.start()
	hens.set_physics_process(true)
	await put(floor_at(0,74),0)
	await frames(38)
	var last: int=hens.simulation_steps
	await frames(58)
	check("Distant release suspends simulation and hides mesh",hens._at_rest and not hens.visible and not hens.is_physics_processing() and hens.simulation_steps==last)
	await put(yard,-PI*.5)
	await frames(34)
	check("Returning wakes same bounded three nodes",hens.visible and not hens._at_rest and get_nodes_in_group("orom_courtyard_hen").size()==3 and hens.simulation_steps>last)
	var result := {"passed":fails==0,"checks":checks,"failures":fails,"measurements":samples,"controller":controller_row,"headless":"Same-world scene proxy; not GPU/device FPS","distance":entered.x-start.x,"birds_seen":seen}
	var output := FileAccess.open("res://build/courtyard-hens.json",FileAccess.WRITE)
	if output!=null:
		output.store_string(JSON.stringify(result,"  "))
		output.close()
	game.queue_free()
	await frames(8)
	print("COURTYARD_HENS ",checks-fails,"/",checks)
	quit(0 if fails==0 else 1)
