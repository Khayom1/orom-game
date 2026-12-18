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
var reports:Array[Dictionary]=[]

func _initialize()->void:
	run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures.append(msg);printerr("H18_QA_FAIL ",msg)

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
	home=w.family_layer.houses.get(134)
	check(is_instance_valid(home) and home.has_node("Markers/Bedroom3") and home.has_node("Markers/StairLanding"),"actual family #134 and distinct room markers")
	if not is_instance_valid(home):quit(5);return
	var trim:=home.get_node_or_null("H18FittedReceptionAndLanding") as MeshInstance3D
	var baseline:bool="--baseline" in OS.get_cmdline_user_args()
	check((trim==null) if baseline else (is_instance_valid(trim) and trim.material_override is ShaderMaterial),"correct H18 base/candidate runtime")
	var extra_tris:=0
	var extra_surfaces:=0
	if trim!=null:
		var mesh_arrays:=trim.mesh.surface_get_arrays(0)
		extra_tris=mesh_arrays[Mesh.ARRAY_INDEX].size()/3
		extra_surfaces=trim.mesh.get_surface_count()
		check(extra_tris<=1400 and extra_surfaces==1 and absf(trim.visibility_range_end-34)<.01,"single bounded near decoration mesh")
		check(trim.find_children("*","CollisionShape3D",true,false).is_empty(),"no extra collider")
	var shell := home.find_child("H18_shell",true,false) as MeshInstance3D
	var patch_absent := "--before-glazing" in OS.get_cmdline_user_args()
	var window_pass:Dictionary = shell.get_meta("H18WindowPass",{}) if shell != null else {}
	check(shell != null and (window_pass.is_empty() == patch_absent),"correct original/candidate shell")
	if not patch_absent and not window_pass.is_empty():
		var original_surface_total := shell.mesh.get_surface_count()
		var overridden := 0
		for slot in original_surface_total:
			if shell.get_surface_override_material(slot) != null:
				overridden += 1
		check(overridden==2 and original_surface_total==6
			and shell.get_surface_override_material(window_pass.glass) is ShaderMaterial
			and shell.get_surface_override_material(window_pass.plaster) is ShaderMaterial,
			"only the two existing named shell materials overridden")
		check(home.find_children("*","Light3D",true,false).is_empty(),"no injected house lights")
	var digest: Array[String]=[]
	for hull in home.get_node("Collision").get_children():
		if hull is CollisionShape3D and hull.shape is BoxShape3D:
			digest.append(str(hull.name)+" "+str(hull.transform)+" "+str(hull.shape.size))
	var target := home.to_global(Vector3(0,.21,-20.4))
	w.set_visit_focus(target);visitor.global_position=target;visitor.last_safe_position=target;visitor.velocity=Vector3.ZERO
	for i in 20:await physics_frame
	check(visitor.is_on_floor(),"supported initial gate")
	# Gate to guest room, accessible ground-floor and a genuine ascent and descent,
	# covering all family suites, upstairs balcony, pantry and kitchen garden.
	var route:Array[Vector3]=[
		Vector3(0,-19,0),Vector3(0,-8.1,.09),Vector3(0,-5.3,.09),
		Vector3(0,-3.80,.09),Vector3(-2.0,-3.80,.09),Vector3(0,-3.80,.09),Vector3(2.29,-3.80,.09),Vector3(0,-3.80,.09),
		Vector3(0,.14,.09),Vector3(-3.55,.14,.09),Vector3(-3.55,2.28,.09),Vector3(-3.55,.14,.09),
		Vector3(.25,.14,.09),Vector3(.25,2.35,.09),Vector3(.25,.14,.09),Vector3(4.35,.14,.09),Vector3(4.35,2.2,.09),Vector3(4.35,.25,.09),
		Vector3(5.85,.40,.09),Vector3(5.85,-5.78,3.30),Vector3(4.18,-5.78,3.30),Vector3(4.18,.35,3.30),
		Vector3(-3.55,.35,3.30),Vector3(-3.55,2.36,3.30),Vector3(-3.55,.35,3.30),Vector3(.25,.35,3.30),Vector3(.25,2.50,3.30),Vector3(.25,.35,3.30),
		Vector3(4.35,.35,3.30),Vector3(4.35,2.54,3.30),Vector3(4.35,.35,3.30),Vector3(4.18,-2.8,3.30),Vector3(-5.1,-2.8,3.30),Vector3(-5.1,-4.40,3.30),
		Vector3(-5.1,-2.8,3.30),Vector3(0,-2.8,3.30),Vector3(0,-8.0,3.30),Vector3(0,-2.8,3.30),Vector3(4.18,-2.8,3.30),
		Vector3(4.18,-5.78,3.30),Vector3(5.85,-5.78,3.30),Vector3(5.85,.43,.09),Vector3(0,.13,.09),Vector3(0,-8.2,.09),
		Vector3(0,-10.8,0),Vector3(5.2,-10.8,0),Vector3(7.70,-13,0),Vector3(10.5,-12,0),Vector3(10.5,-8.1,0),
		Vector3(8.3,-10.45,0),Vector3(7.48,-10.45,0),Vector3(7.48,1.25,0)]
	for p in route:
		var end:=home.to_global(Vector3(p.x,p.z,p.y))
		if not await step_to(end):
			check(false,"cannot reach local "+str(p)+" from "+str(home.to_local(visitor.global_position)))
			break
		var height_error:=absf(visitor.global_position.y-end.y)
		if height_error>.19:
			check(false,"wrong storey height at "+str(p)+" got "+str(home.to_local(visitor.global_position)))
			break
		reports.append({"local_xz":[p.x,p.y],"local_floor_y":home.to_local(visitor.global_position).y,"grounded":visitor.is_on_floor()})
	visitor.controls.move_vector=Vector2.ZERO
	check(reports.size()==route.size(),"all "+str(route.size())+" waypoints, floor heights and two-way stairs")
	check(farthest_tick<.21 and meters>90,"continuous native actor ticks (no teleport after start)")
	var report:={"passed":checks-failures.size(),"checks":checks,"failures":failures,"is_stock_settings_visit":true,"owner_address":134,"baseline":baseline,"base_glass":patch_absent,"window_pass":window_pass,"colliders":digest.size(),"collider_signature":JSON.stringify(digest).sha256_text(),"waypoints":reports.size(),"route":reports,"meters":meters,"physics_ticks":ticks,"grounded_ticks":num_grounded,"max_horizontal_tick_m":farthest_tick,"triangles_added":extra_tris,"render_surfaces_added":extra_surfaces,"handset":false}
	visit.back_button.pressed.emit()
	await process_frame
	g.queue_free();await process_frame
	print("OROM_H18_LIVE_WALK ",JSON.stringify(report))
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
		ticks+=1;num_grounded+=int(visitor.is_on_floor())
		seen=0 if moved>.0016 else seen+1
		if seen>140:return false
	return false
