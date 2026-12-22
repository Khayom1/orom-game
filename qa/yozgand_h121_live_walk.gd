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
	if not ok:failures.append(msg);printerr("H01_QA_FAIL ",msg)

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
	home=w.family_layer.houses.get(121)
	check(is_instance_valid(home) and home.has_node("Anchors/BedNoziya") and home.has_node("Anchors/BedIkrom"),"actual family #121 and distinct room markers")
	if not is_instance_valid(home):quit(5);return
	var trim:=home.get_node_or_null("H01AuthoredRoomFinish") as MeshInstance3D
	var shader:=home.get_node("Visuals/inside").get_surface_override_material(0) as ShaderMaterial
	var baseline:bool="--baseline" in OS.get_cmdline_user_args()
	check(baseline or (trim!=null and shader!=null),"H01 visual treatment mounted")
	check(home.get_node("Visuals/shell").get_surface_override_material(0)==null and home.get_node("Visuals/yard").get_surface_override_material(0)==null,"outer shell/yard material unchanged")
	var extra_tris:=0
	var extra_surfaces:=0
	if trim!=null:
		var mesh_arrays:=trim.mesh.surface_get_arrays(0)
		var vertex_count:int=mesh_arrays[Mesh.ARRAY_VERTEX].size()
		extra_tris=(mesh_arrays[Mesh.ARRAY_INDEX].size() if mesh_arrays[Mesh.ARRAY_INDEX]!=null and not mesh_arrays[Mesh.ARRAY_INDEX].is_empty() else vertex_count)/3
		extra_surfaces=trim.mesh.get_surface_count()
		check(extra_tris<850 and extra_surfaces==1 and absf(trim.visibility_range_end-24)<.01,"single bounded near decoration mesh")
		check(trim.find_children("*","CollisionShape3D",true,false).is_empty(),"no extra collider")
	var digest: Array[String]=[]
	for hull in home.get_node("Static").get_children():
		if hull is CollisionShape3D and hull.shape is BoxShape3D:
			digest.append(str(hull.name)+" "+str(hull.position)+" "+str(hull.shape.size))
	var target := home.to_global(Vector3(-1.8,.20,18.57))
	w.set_visit_focus(target);visitor.global_position=target;visitor.last_safe_position=target;visitor.velocity=Vector3.ZERO
	for i in 20:await physics_frame
	check(visitor.is_on_floor(),"supported initial gate")
	var route: Array[Vector2]=[
		Vector2(-1.8,13),Vector2(0,7.7),Vector2(0,5.4),Vector2(0,3.73),Vector2(-1.4,3.73),Vector2(0,3.73),Vector2(1.45,3.73),Vector2(0,3.73),
		Vector2(0,.68),Vector2(1.35,.68),Vector2(0,.68),Vector2(0,-.85),Vector2(0,-2.18),Vector2(0,-.85),Vector2(-3.15,-.85),Vector2(-3.15,-2.12),
		Vector2(-3.15,-.85),Vector2(3.12,-.85),Vector2(3.12,-2.18),Vector2(3.12,-.85),Vector2(4.09,-.85),Vector2(4.09,.45),Vector2(4.09,-.85),Vector2(0,-.85),
		Vector2(0,5.4),Vector2(0,7.7),Vector2(-5.8,8),Vector2(-6.5,4.66),Vector2(-8.65,4),Vector2(-8.65,2.57)]
	for p in route:
		var end := home.to_global(Vector3(p.x,0,p.y))
		if not await step_to(end):
			check(false,"cannot reach local "+str(p))
			break
		reports.append({"local_xz":[p.x,p.y],"floor":visitor.is_on_floor()})
	visitor.controls.move_vector=Vector2.ZERO
	check(reports.size()==route.size(),"all 30 waypoints including every room and orchard")
	check(farthest_tick<.21 and meters>45,"continuous native actor ticks (no teleport after start)")
	var report:={"passed":checks-failures.size(),"checks":checks,"failures":failures,"is_stock_settings_visit":true,"owner_address":121,"baseline":baseline,"colliders":digest.size(),"collider_signature":JSON.stringify(digest).sha256_text(),"waypoints":reports.size(),"meters":meters,"physics_ticks":ticks,"grounded_ticks":num_grounded,"max_horizontal_tick_m":farthest_tick,"triangles_added":extra_tris,"render_surfaces_added":extra_surfaces,"handset":false}
	visit.back_button.pressed.emit()
	await process_frame
	g.queue_free();await process_frame
	print("OROM_H01_LIVE_WALK ",JSON.stringify(report))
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
