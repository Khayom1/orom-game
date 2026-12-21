extends SceneTree
## Normal native Solo. Only set time and observe from clear hospital floor
## points. No actor is inserted, moved, made visible, or dressed by QA.
const IDs={"shirin": "health_service", "p039_n02": "health_service", "p016_n02": "clinic_admin", "p037_n03": "clinic_admin"}
var game:Node3D
var visit:CanvasLayer
var market:Node3D
var residents:Node3D
var hospital:Node3D
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:
		if is_instance_valid(market):market.clock.elapsed=570.-476.
		await physics_frame
func look_at(feet:Vector3,target:Vector3)->void:
	feet.y=visit.world.visit_floor_at(feet.x,feet.z)+.09
	var b:CharacterBody3D=visit.visitor
	b.reset_motion();b.global_position=feet;b.last_safe_position=feet;visit.world.set_visit_focus(feet)
	var delta:=target-(feet+Vector3.UP*1.55)
	b.yaw=atan2(-delta.x,-delta.z);b.pitch=atan2(delta.y,Vector2(delta.x,delta.z).length())
func test_camera(a:CharacterBody3D)->bool:
	var camera:Camera3D=visit.viewport.get_camera_3d()
	var chest:Vector3=a.global_position+Vector3.UP*1.09
	if not is_instance_valid(camera) or not camera.is_position_in_frustum(chest):return false
	var hit:=hospital.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position,chest,1))
	return hit.is_empty()
func active(role:String)->Array:
	var candidates:=[]
	for id:String in residents.walkers:
		var a:CharacterBody3D=residents.walkers[id]
		if a.site=="panj_hospital" and IDs.get(id,"")==role:
			candidates.append(a)
	return candidates
func photo(role:String)->bool:
	var plates:Array= [
		Vector3(-.92,0.,2.05),Vector3(-1.34,0.,2.17),Vector3(-2.,0.,2.82),Vector3(-2.34,0.,.82)
	] if role=="clinic_admin" else [
		Vector3(.45,0.,.97),Vector3(1.28,0.,.87),Vector3(3.03,0.,1.31),Vector3(2.8,0.,.27)
	]
	for plate:Vector3 in plates:
		var actors:=active(role)
		if actors.is_empty():await frames(26);continue
		var center:Vector3=hospital.to_global(plate)
		actors.sort_custom(func(a:CharacterBody3D,b:CharacterBody3D)->bool:return a.global_position.distance_squared_to(center)<b.global_position.distance_squared_to(center))
		var a:CharacterBody3D=actors[0]
		look_at(center,a.global_position+Vector3.UP*.98);await frames(10)
		if not is_instance_valid(a) or not test_camera(a):continue
		look_at(center,a.global_position+Vector3.UP*.98);await frames(3)
		if not test_camera(a):continue
		var col:=Color.TRANSPARENT;var source_cloths:=0
		for j in a.mesh.get_surface_override_material_count():
			var m:=a.mesh.get_surface_override_material(j) as ShaderMaterial
			if not m:continue
			var tint:Variant=m.get_shader_parameter(&"work_dye")
			if tint is Color and tint.a>.99:col=tint;source_cloths+=1
		if DisplayServer.get_name()!="headless":
			var out:=OS.get_environment("OROM_CAPTURE")
			if not DirAccess.dir_exists_absolute(out):return false
			var v:SubViewport=visit.viewport
			for i in 3:
				v.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
			if not test_camera(a):continue
			var png:=v.get_texture().get_image()
			if png.save_png(out.path_join(role+".png"))!=OK:return false
		print("PANJ_CLINIC_OBSERVED ",role," id=",a.person.id," los=true near=",a.is_near," hue=",col," cloth=",source_cloths," actor_pose=",a.global_position," observer=",visit.visitor.global_position)
		return true
	return false
func finish(ok:bool)->void:
	print("PANJ_CLINIC_LIVE ",ok)
	if is_instance_valid(game):game.queue_free()
	await process_frame;quit(0 if ok else 1)
func run()->void:
	root.size=Vector2i(800,450)
	if DisplayServer.get_name()!="headless":RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame;game=current_scene
	var btn:=game.find_child("SoloButton",true,false) as Button
	if not is_instance_valid(btn):await finish(false);return
	var pt:=root.get_final_transform()*btn.get_global_rect().get_center()
	for press:bool in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=pt;e.pressed=press;Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	for i in 1500:
		await physics_frame;visit=game.session
		if is_instance_valid(visit) and not game._loading and visit.active():break
	if not is_instance_valid(visit) or not visit.active():await finish(false);return
	market=visit.world.get_node_or_null("DistrictMarketLife")
	if not is_instance_valid(market):await finish(false);return
	residents=market.get_node_or_null("DistrictResidents")
	if not is_instance_valid(residents):await finish(false);return
	visit._set_clean_view(true)
	if not visit.visitor.first_person:visit.visitor.toggle_camera()
	var p:Vector3=visit.world.panj.approach_origin
	look_at(p,p+Vector3.FORWARD)
	for i in 500:
		await frames(1)
		hospital=visit.world.panj.art.get("hospital")
		if is_instance_valid(hospital) and residents.landmarks.has("panj_hospital"):break
	if not is_instance_valid(hospital):await finish(false);return
	look_at(hospital.to_global(Vector3(0.,0.,2.)),hospital.to_global(Vector3(0.,1.,-1.)));await frames(180)
	print("PANJ_CLINIC_ACTIVE ",residents.walkers.keys())
	var first:=await photo("clinic_admin")
	var second:=await photo("health_service")
	await finish(first and second)
