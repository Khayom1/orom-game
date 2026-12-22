extends SceneTree
## Headless: actual Settings visit and a real stock walk only on the test reach.
## Deliberately repositions once to the school approach before walking; no route teleport claim.
var checks := 0
var failures := 0
var run_result := {}

func _initialize() -> void:
	run.call_deferred()

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed: failures += 1
	print("PASS " if passed else "FAIL ", label)

func ticks(n: int) -> void:
	for i in n: await physics_frame

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func vec3(v: Vector3) -> Array[float]:
	return [v.x, v.y, v.z]

func run() -> void:
	if DisplayServer.get_name() != "headless": quit(64);return
	var game: Node3D = load("res://game/main.tscn").instantiate()
	game.inspection = true
	root.add_child(game)
	await ticks(20)
	var v: CanvasLayer = game.yozgand_visit
	var p: CharacterBody3D = game.player
	var prior := p.global_position
	var saves: int = game.world_save.saves
	key(KEY_ESCAPE,true);key(KEY_ESCAPE,false);await ticks(2)
	check("actual Settings in the main scene",game.settings_panel.is_visible_in_tree() and is_instance_valid(v.start_button))
	v.start_button.pressed.emit()
	for i in 240:
		if v.active(): break
		await process_frame
	check("ordinary native visit opens",v.active())
	if not v.active(): quit(1);return
	var w: Node3D = v.world
	var b: CharacterBody3D = v.visitor
	var clock: float = game.clock_seconds
	var school: Dictionary = {}
	for s in (load("res://game/yozgand/civic.json") as JSON).data:
		if s.id == "school":
			school = s
			break
	check("existing school site and scene unchanged",school.get("authenticity") == "approximate_landmark" and is_instance_valid(w.get_node_or_null("CivicDestinations/school")))
	if school.is_empty():quit(1);return
	var join := Vector2(school.join[0],school.join[1])
	var gate := Vector2(school.gate[0],school.gate[1])
	var tangent := (gate - join).normalized()
	var side := Vector2(-tangent.y,tangent.x)
	var threshold: Node3D = w.get_node_or_null("CivicDestinations/SchoolGroundThreshold")
	var art: Dictionary = w.counts.get("school_threshold", {})
	if "--expect-art" in OS.get_cmdline_user_args():
		var mesh: MeshInstance3D = threshold.get_node_or_null("SiltAndConcrete") if is_instance_valid(threshold) else null
		check("one mesh surface, no shadows, no collision subtree",
			is_instance_valid(mesh) and threshold.get_child_count() == 1 and mesh.get_child_count() == 0 and mesh.mesh.get_surface_count() == 1 and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		check("visual starts outside the 5.10m road, render limit at 62m",float(art.get("start_m_from_join",0.))>2.6 and float(art.get("end_visibility_m",0.))==62.0 and int(art.get("triangles",0)) in range(1,121))
	else:
		check("control has no applied threshold",not is_instance_valid(threshold))
	var reposition := Vector3(join.x,w.height_local(join.x,join.y)+.14,join.y)
	b.global_position=reposition
	b.velocity=Vector3.ZERO
	b.last_safe_position=reposition
	b.yaw=atan2(-tangent.x,-tangent.y);b.pitch=-.13
	w.set_visit_focus(reposition)
	await ticks(20)
	check("stock actor standing at the authored join",b.is_on_floor())
	var space:=b.get_world_3d().direct_space_state
	var probes: Array = []
	var max_ray_delta := 0.
	for station in [0.,2.90,3.48,4.32,5.22]:
		for offset in [-.71,0.,.71]:
			var pt := join + tangent*float(station)+side*float(offset)
			var y: float = w.height_local(pt.x,pt.y)
			var ray := PhysicsRayQueryParameters3D.create(Vector3(pt.x,y+1.15,pt.y),Vector3(pt.x,y-1.1,pt.y),1,[b.get_rid()])
			var hit := space.intersect_ray(ray)
			var relative: Variant = null
			if hit.get("position") is Vector3:
				relative = float(hit.position.y)-y
				max_ray_delta = maxf(max_ray_delta,absf(relative))
			probes.append([station,offset,relative,str(hit.collider.name) if hit.has("collider") else "MISS"])
	check("all 15 ground probes resolve without threshold collision",probes.all(func(probe:Array)->bool:return probe[2]!=null and probe[3]!="SiltAndConcrete"))
	var start := b.global_position
	var grounded := 0
	var trace: Array = []
	var n := 0
	key(KEY_W,true)
	for i in range(160):
		await physics_frame
		n+=1
		if b.is_on_floor(): grounded+=1
		if i%5==4: trace.append(vec3(b.global_position))
		if Vector2(b.global_position.x-start.x,b.global_position.z-start.z).dot(tangent)>5.30: break
	key(KEY_W,false)
	var distance := Vector2(b.global_position.x-start.x,b.global_position.z-start.z).dot(tangent)
	check("actual W input walked over the visible threshold",distance>=5.27 and grounded>=n-3)
	check("main clock and original World3D untouched",game.clock_seconds==clock and p.get_world_3d()!=b.get_world_3d())
	v.back_button.pressed.emit()
	await ticks(4)
	check("normal return preserves existing player and save",not v.active() and game.player==p and p.global_position.distance_to(prior)<.20 and game.world_save.saves==saves)
	run_result={"checks":checks,"failures":failures,"ground_probes":probes,"max_probe_delta_m":max_ray_delta,"walk_m":distance,"steps":n,"grounded":grounded,"trace":trace,"art":art}
	print("SCHOOL_THRESHOLD_QA ",JSON.stringify(run_result))
	quit(1 if failures else 0)
