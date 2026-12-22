extends SceneTree
## Native stock Solo. Diagnostic teleports for the contact matrix; a separate
## single approach uses only the game's normal pedestrian movement after placement.
var game: Node
var session: Node
var ctx: Node3D
var actor: CharacterBody3D
var failures := 0
var checks := 0
var hits := 0
var blocked_centres := 0
var baseline := false
func _initialize()->void: run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok: failures+=1;printerr("FAIL ",msg)
	else:print("PASS ",msg)
func ticks(n:int)->void:
	for i in n: await physics_frame
func close_run()->void:
	if is_instance_valid(game): game.queue_free()
	await ticks(3)
	print("ROUTE_TREE_RESULT ",checks-failures,"/",checks," bark_hits=",hits," blocked_by_any_body=",blocked_centres)
	quit(1 if failures else 0)
func point_hit(from:Vector3,to:Vector3,at_centre:bool=false)->bool:
	var q := PhysicsRayQueryParameters3D.create(from,to,1,[actor.get_rid()])
	var result := actor.get_world_3d().direct_space_state.intersect_ray(q)
	if at_centre and not result.is_empty():blocked_centres+=1
	var body := result.get("collider") as StaticBody3D
	return is_instance_valid(body) and body.get_parent().name==&"NearRoadTreeCores"
func walk(dir:Vector2,n:int)->int:
	actor.yaw=atan2(-dir.x,-dir.y)
	session.visit_controls.move_vector=Vector2.UP*.78
	var stops:=0
	for i in n:
		await physics_frame
		for j in actor.get_slide_collision_count():
			var b:=actor.get_slide_collision(j).get_collider() as Node
			if b and b.get_parent().name==&"NearRoadTreeCores":stops+=1;break
	session.visit_controls.move_vector=Vector2.ZERO
	return stops
func run()->void:
	baseline=OS.get_cmdline_user_args().has("--baseline")
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await ticks(5);game=current_scene
	var b:=game.find_child("SoloButton",true,false) as Button
	if b==null:check(false,"stock title");await close_run();return
	for down in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.pressed=down;e.position=root.get_final_transform()*b.get_global_rect().get_center()
		Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)
	for i in 1800:
		await physics_frame
		if is_instance_valid(game.session) and not game._loading and game.session.fleet.parking_ready:break
	session=game.session
	if not is_instance_valid(session) or not is_instance_valid(session.world):
		check(false,"stock Solo mounted");await close_run();return
	check(session.lan_role.is_empty(),"stock Solo")
	ctx=session.world.route_context;actor=session.visitor
	var landscape:Node3D=ctx.landscape
	var cores:Node3D=ctx.get_node_or_null("NearRoadTreeCores")
	var samples:=0;var air:=0;var max_cells:=0;var selected:=Vector3.INF
	var selected_gap:=INF;var selected_road:=INF;var plants:=0
	for cell:Vector2i in landscape.spots:
		var center:Vector2=landscape._center(cell)
		for kind in 2:
			var rows:Array=landscape.spots[cell][kind]
			if rows.is_empty():continue
			var pack:Dictionary=landscape._instance_payload(cell,kind,rows)
			for pos:Transform3D in pack.transforms:
				pos.origin+=Vector3(center.x,0.,center.y)
				var floor_at:Vector3=pos*Vector3(.07,0,.08)
				var probe:Vector3=pos*Vector3(.09,(.72 if kind==0 else 1.616),.015)
				var gap:float=ctx.route.nearest(Vector2(probe.x,probe.z)).z
				var physical_floor:float=session.world.visit_floor_at(probe.x,probe.z)
				if gap<31. and gap>15. and absf(physical_floor-floor_at.y)<.3 and gap<selected_gap:
					selected=floor_at;selected_gap=gap;selected_road=physical_floor
				ctx.update_focus(floor_at)
				await ticks(2)
				if point_hit(probe-Vector3.RIGHT*.43,probe+Vector3.RIGHT*.43,true):hits+=1
				if not point_hit(probe-Vector3.RIGHT*.43+Vector3.BACK*.7,probe+Vector3.RIGHT*.43+Vector3.BACK*.7):air+=1
				if is_instance_valid(cores):max_cells=maxi(max_cells,cores.get_child_count())
				samples+=1
		for kind in range(2,5):plants+=landscape.spots[cell][kind].size()
	check(samples==88 and plants==1699,"88 authored trees / 1699 soft clumps are distinguished")
	check(hits==(0 if baseline else samples),"same mid-trunk rays hit only the new tree cores")
	check(air==samples,"off-axis air remains passable at all tested trees")
	if not baseline:
		if not is_instance_valid(cores):check(false,"nearby corridor index present");await close_run();return
		check(max_cells<=9 and max_cells>0,"native body ceiling <=9 cells")
		check(cores.stem_count==samples,"no clump, double registration or near/far twin in contact index")
	ctx.update_focus(Vector3(-800.,0,-800.));await ticks(4)
	if not baseline:check(cores.get_child_count()==0,"far cell bodies release")
	if selected.is_finite():
		var at:=selected+Vector3.BACK*2.3
		at.y=session.world.visit_floor_at(at.x,at.z)+.2
		actor.reset_motion();actor.global_position=at;actor.last_safe_position=at;session.world.set_visit_focus(at)
		await ticks(32)
		var start:=actor.global_position
		var stops:=await walk(Vector2.UP,85)
		var blocked:=actor.global_position
		await walk(Vector2.RIGHT,32);await walk(Vector2.UP,64)
		var end:=actor.global_position
		print("WALK root=",selected," lateral=",selected_gap," ground=",selected_road," start=",start," near=",blocked," stops=",stops," exit=",end)
		if baseline:check(stops==0 and blocked.z<selected.z-.5,"baseline capsule passes through the authored trunk")
		else:check(stops>0 and blocked.z>selected.z and blocked.z<selected.z+1.,"ordinary capsule walk stops at bark")
		check(end.z<selected.z-.35 and end.x>selected.x+.4 and actor.is_on_floor(),"ordinary side-step, pass and remain grounded")
	else: check(false,"reachable route tree available")
	if baseline:
		await close_run();return
	var before:int=cores.transitions
	for i in 90:ctx.update_focus(actor.global_position)
	check(before==cores.transitions,"idle focus does no new tile work")
	ctx.set_landscape_dressed(false,actor.global_position);await ticks(3)
	check(not is_instance_valid(cores),"hidden authored trees leave no invisible bark")
	ctx.set_landscape_dressed(true,actor.global_position);await ticks(3)
	var fresh:=ctx.get_node_or_null("NearRoadTreeCores")
	check(is_instance_valid(fresh) and fresh.get_child_count()>0,"re-enabling authored mesh restores nearby contact")
	print("ROUTE_TREE_BUDGET measured=",samples," air=",air," standing_bodies_peak=",max_cells)
	await close_run()
