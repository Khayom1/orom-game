extends SceneTree
## Through the actual Settings visit and stock motion. Only initial test placement is synthetic.
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func verify(label: String, ok: bool) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)
func tick(n:int) -> void:
	for i in n: await physics_frame
func key(code:Key, down:bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
func xyz(p:Vector3) -> Array[float]: return [p.x,p.y,p.z]
func run() -> void:
	var game:Node3D = load("res://game/main.tscn").instantiate()
	game.inspection = true
	root.add_child(game)
	await tick(20)
	var v: CanvasLayer = game.yozgand_visit
	var original: CharacterBody3D=game.player
	var old_pos:=original.global_position
	var saves: int=game.world_save.saves
	key(KEY_ESCAPE,true);key(KEY_ESCAPE,false);await tick(3)
	verify("actual Settings opens",game.settings_panel.is_visible_in_tree() and is_instance_valid(v.start_button))
	v.start_button.pressed.emit()
	for i in 330:
		if v.active(): break
		await process_frame
	verify("native district opens",v.active() and v.world.build_ok)
	if not v.active(): quit(1);return
	var school:Node3D=v.world.get_node_or_null("CivicDestinations/school")
	verify("stock school gate and bench package still mounted",is_instance_valid(school) and is_instance_valid(school.get_node_or_null("Anchors/Gate")) and is_instance_valid(school.get_node_or_null("Anchors/FrontEntrance")))
	if not is_instance_valid(school): quit(1);return
	var vis:MeshInstance3D=school.get_node_or_null("CourtyardArrivalSurface")
	var expected := "--expect-art" in OS.get_cmdline_user_args()
	var culled_at := 0.
	var triangles := 0
	if expected:
		verify("exact art-only child present",is_instance_valid(vis))
		if not is_instance_valid(vis): quit(1);return
		culled_at=vis.visibility_range_end
		triangles=vis.mesh.surface_get_array_index_len(0)/3
		verify("one no-shadow surface, 36 triangles, no colliders",vis.mesh.get_surface_count()==1 and triangles==36 and culled_at==56.0 and vis.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and vis.get_child_count()==0)
	else:
		verify("original school has no art-only overlay",not is_instance_valid(vis))
	var shell := school.get_node("Visuals/shell") as MeshInstance3D
	var index_count: int = shell.mesh.surface_get_array_index_len(0)
	verify("only the targeted render-only index count differs",
		index_count == (17496 if expected else 17502) and shell.mesh.surface_get_array_index_len(1)==132)
	var b:CharacterBody3D=v.visitor
	var clock:float=game.clock_seconds
	var start:=school.to_global(Vector3(.88,0.,0.))
	start.y=float(v.world.height_local(start.x,start.z))+.13
	var raw_dir:=school.global_transform.basis*Vector3.LEFT
	b.global_position=start
	b.velocity=Vector3.ZERO
	b.last_safe_position=start
	b.yaw=atan2(-raw_dir.x,-raw_dir.z)
	b.pitch=-.13
	v.world.set_visit_focus(start)
	await tick(18)
	verify("stock actor is grounded just outside the existing open gate",b.is_on_floor())
	var world:=b.get_world_3d().direct_space_state
	var sample := []
	for along in [.85,-.45,-1.86,-3.60,-5.28,-7.38,-8.12]:
		for side in [-.73,0.,.73]:
			var r:=school.to_global(Vector3(float(along),0.,float(side)))
			var q:=PhysicsRayQueryParameters3D.create(r+Vector3.UP*1.1,r-Vector3.UP*1.3,1,[b.get_rid()])
			var hit:=world.intersect_ray(q)
			sample.append([along,side,hit.position.y if not hit.is_empty() else null,str(hit.collider.name) if not hit.is_empty() else "MISS"])
	verify("21 real floor rays hit unchanged physical support",sample.all(func(x:Array)->bool:return x[2]!=null and x[3]!="CourtyardArrivalSurface"))
	var trace := []
	var n:=0
	var grounded:=0
	var valid_pos:=true
	var ahead:=school.to_local(b.global_position)
	key(KEY_W,true)
	for i in range(270):
		await physics_frame
		n+=1
		if b.is_on_floor(): grounded+=1
		ahead=school.to_local(b.global_position)
		if i%5==4: trace.append(xyz(ahead))
		valid_pos=valid_pos and absf(ahead.z)<.15 and v.world.valid_visit_position(b.global_position)
		if ahead.x <= -8.06: break
	key(KEY_W,false)
	var reached := ahead.x <= -8.02 and grounded==n and valid_pos
	verify("stock W passes open gate and original apron without waypoint teleport",reached)
	verify("main world and clock unchanged during school walk",game.clock_seconds==clock and original.get_world_3d()!=b.get_world_3d())
	var real_hulls:=school.get_node("Static").get_child_count()
	v.back_button.pressed.emit()
	await tick(4)
	verify("stock return does not write or replace old game",not v.active() and game.player==original and original.global_position.distance_to(old_pos)<.20 and saves==game.world_save.saves)
	print("SCHOOL_ARRIVAL_QA ",JSON.stringify({"checks":checks,"failures":failures,"art_visible_range_m":culled_at,
		"art_triangles":triangles,"shell_visual_indices":index_count,"school_collision_children":real_hulls,"real_floor_rays":sample,
		"last_local_position":xyz(ahead),"initial_outside_m":.88,"steps":n,"grounded":grounded,"trace":trace}))
	quit(1 if failures else 0)
