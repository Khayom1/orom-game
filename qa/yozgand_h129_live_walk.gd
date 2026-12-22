extends SceneTree
## Stock visitor enters from Settings. One safe start reposition at the authored
## gate, followed only by walking input for all room/yard waypoints.
var checks := 0
var failures: Array[String]=[]
var home:Node3D
var visitor:CharacterBody3D
var visit:CanvasLayer
var ticks:=0
var num_grounded:=0
var meters:=0.0
var farthest_tick:=0.0
var tallest_step:=0.0
var reports:Array[Dictionary]=[]

func _initialize()->void:
	run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures.append(msg);printerr("H13_QA_FAIL ",msg)

func run()->void:
	var g:Node3D=load("res://game/main.tscn").instantiate()
	g.inspection=true;root.add_child(g);await process_frame
	g._toggle_settings()
	if not g.settings_panel.visible:quit(2);return
	visit=g.yozgand_visit
	if visit.start_button==null:quit(3);return
	visit.start_button.pressed.emit()
	for i in 800:
		if visit.active():break
		await process_frame
	if not visit.active():quit(4);return
	visitor=visit.visitor
	var w:Node3D=visit.world
	home=w.family_layer.houses.get(129)
	check(is_instance_valid(home) and home.has_node("Anchors/Study13") and home.has_node("Anchors/Study8"),"actual family #129 and distinct room markers")
	if not is_instance_valid(home):quit(5);return
	var trim:=home.get_node_or_null("H13StudyAndTailorFinish") as MeshInstance3D
	var baseline:bool="--baseline" in OS.get_cmdline_user_args()
	check((trim==null) if baseline else (is_instance_valid(trim) and trim.material_override is ShaderMaterial),"correct H13 base/candidate runtime")
	var extra_tris:=0
	var extra_surfaces:=0
	if trim!=null:
		var mesh_arrays:=trim.mesh.surface_get_arrays(0)
		extra_tris=mesh_arrays[Mesh.ARRAY_INDEX].size()/3
		extra_surfaces=trim.mesh.get_surface_count()
		check(extra_tris<=950 and extra_surfaces==1 and absf(trim.visibility_range_end-24)<.01,"single bounded near decoration mesh")
		check(trim.find_children("*","CollisionShape3D",true,false).is_empty(),"no extra collider")
	var digest: Array[String]=[]
	for hull in home.find_children("*","CollisionShape3D",true,false):
		if hull is CollisionShape3D and hull.shape is BoxShape3D:
			digest.append(str(hull.name)+" "+str(home.global_transform.affine_inverse()*hull.global_transform)+" "+str(hull.shape.size))
	var target := home.to_global(Vector3(-1.8,.238,17.33))
	w.set_visit_focus(target);visitor.global_position=target;visitor.last_safe_position=target;visitor.velocity=Vector3.ZERO
	for i in 20:await physics_frame
	check(visitor.is_on_floor(),"supported initial gate")
	# Actual stock character uses the original gate, tailoring area and
	# individual study room portals, with the walk stopping beside each desk
	# rather than moving through furniture that is only visual in the stock asset.
	var route:Array[Vector2]=[
		Vector2(-1.71,14.75),Vector2(-1.43,10.8),Vector2(-1.16,7.56),Vector2(-1.18,5.93),
		Vector2(-1.16,4.16),Vector2(-1.14,3.02),Vector2(-2.73,2.63),Vector2(-2.76,1.75),Vector2(-1.17,1.68),
		Vector2(-1.15,2.81),Vector2(.14,2.82),Vector2(.14,3.49),Vector2(.14,2.82),Vector2(3.53,2.57),
		Vector2(.92,2.67),Vector2(-1.05,2.69),Vector2(-1.02,1.22),Vector2(-1.02,-.62),
		Vector2(-3.58,-.62),Vector2(-3.55,-2.0),Vector2(-3.12,-2.13),Vector2(-3.12,-3.53),Vector2(-3.12,-2.11),
		Vector2(-3.54,-2.0),Vector2(-3.58,-.62),Vector2(-.23,-.62),Vector2(-.22,-2.02),
		Vector2(-.21,-2.85),Vector2(-.30,-3.64),Vector2(-.21,-2.85),Vector2(-.21,-2.01),Vector2(-.21,-.62),
		Vector2(3.46,-.62),Vector2(3.46,-2.11),Vector2(2.91,-2.77),Vector2(2.93,-3.64),Vector2(2.91,-2.77),
		Vector2(3.44,-2.09),Vector2(3.46,-.60),Vector2(3.87,-.62),Vector2(3.88,1.09),Vector2(3.87,-.62),
		Vector2(1.16,-.62),Vector2(1.17,1.04),Vector2(1.16,-.62),Vector2(-1.03,-.62),Vector2(-1.05,1.45),
		Vector2(-1.17,4.04),Vector2(-1.17,5.95),Vector2(-1.19,7.22),Vector2(-5.77,7.69),Vector2(-6.05,5.55)]
	for p in route:
		var end:=home.to_global(Vector3(p.x,.118,p.y))
		if not await step_to(end):
			check(false,"cannot reach H13 local "+str(p)+" from "+str(home.to_local(visitor.global_position)))
			break
		var height_error:=absf(visitor.global_position.y-end.y)
		if height_error>.08:
			check(false,"lost level footing at "+str(p)+" got "+str(home.to_local(visitor.global_position)))
			break
		reports.append({"local_xz":[p.x,p.y],"local_floor_y":home.to_local(visitor.global_position).y,"grounded":visitor.is_on_floor()})
	visitor.controls.move_vector=Vector2.ZERO
	check(reports.size()==route.size(),"all "+str(route.size())+" room/approach waypoints with stock level support")
	check(farthest_tick<.21 and meters>40,"continuous native actor ticks (no teleport after start)")
	var report:={"passed":checks-failures.size(),"checks":checks,"failures":failures,"is_stock_settings_visit":true,"owner_address":129,"baseline":baseline,"colliders":digest.size(),"collider_signature":JSON.stringify(digest).sha256_text(),"waypoints":reports.size(),"route":reports,"meters":meters,"physics_ticks":ticks,"grounded_ticks":num_grounded,"max_ground_vertical_tick_m":tallest_step,"max_horizontal_tick_m":farthest_tick,"triangles_added":extra_tris,"render_surfaces_added":extra_surfaces,"handset":false}
	visit.back_button.pressed.emit()
	await process_frame
	g.queue_free();await process_frame
	print("OROM_H13_LIVE_WALK ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func step_to(p:Vector3)->bool:
	var seen:=0
	for i in 1100:
		var a:=visitor.global_position
		var d:=Vector2(p.x-a.x,p.z-a.z)
		if d.length()<.105:
			visitor.controls.move_vector=Vector2.ZERO
			# Native protagonist deceleration at the marked door turning point.
			for m in 3:await physics_frame
			return true
		visitor.yaw=atan2(-d.x,-d.y)
		visitor.controls.move_vector=Vector2.UP * (0.37 if d.length()<.28 else .57)
		await physics_frame
		var b:=visitor.global_position
		var moved:=Vector2(b.x-a.x,b.z-a.z).length()
		farthest_tick=maxf(farthest_tick,moved);meters+=moved
		if visitor.is_on_floor(): tallest_step=maxf(tallest_step,absf(b.y-a.y))
		ticks+=1;num_grounded+=int(visitor.is_on_floor())
		seen=0 if moved>.0016 else seen+1
		if seen>140:return false
	return false
