extends SceneTree
## The real Android-profile title owns tier selection. Not a detached car viewer.
var failures:=0
var checks:=0
func _initialize():run.call_deferred()
func test(ok:bool,text:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",text)
	else:print("PASS ",text)
func frames(n:int):
	for i in n:await process_frame
func tap(id:String):
	current_scene.find_child(id,true,false).pressed.emit()
	await frames(2)
func coat_count(car:Node3D, check_day:bool=false, day:bool=true)->int:
	var n:=0
	for mesh:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			var m:=mesh.get_active_material(i) as ShaderMaterial
			if m!=null and m.resource_name=="LaneEnamel":
				n+=1
				if check_day:test(bool(m.get_shader_parameter("local_day"))==day,"daylight toggle reached "+str(mesh.name))
	return n
func run():
	var low:bool="--low" in OS.get_cmdline_user_args()
	RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(6)
	await tap("SettingsButton")
	var tier:int=0 if low else 2
	for i in 3:
		if current_scene.menu._values.quality==tier:break
		await tap("QualityButton")
	await tap("MenuBack");await tap("SoloButton")
	for i in 2200:
		await physics_frame
		if is_instance_valid(current_scene.session) and not current_scene._loading and current_scene.session.active() and current_scene.session.fleet.parking_ready:break
	var s=current_scene.session
	if not is_instance_valid(s) or not s.active() or s.fleet.cars.size()!=4:printerr("FAIL load from Solo");quit(2);return
	test(current_scene.quality==tier,"actual title tier")
	var art=s.fleet.visual
	test(art.allow_lane_coat==not low,"High only")
	var lights=s.layer_ui.get_node_or_null("DistrictLightingPreview")
	test(is_instance_valid(lights),"actual scene lighting")
	for i in 4:
		var car=s.fleet.cars[i];car.far_visual(false)
		test(car.has_near_visual(),"near model "+str(i))
		var count:=coat_count(car)
		test((count>0)==(not low and i<2),"only near Astra gets local reflection "+str(i))
		car.far_visual(true)
		test(coat_count(car)==0,"far original "+str(i))
	var opel=s.fleet.cars[0];opel.far_visual(false)
	if not low:
		test(art._coat_atlas.get_size()==Vector2(264,132),"two actual authored radiance islands")
		for mode in [2,1,0]:
			lights.set_mode(mode)
			test(art.lane_coat_day==(mode==0),"stock lighting signal "+str(mode))
			test(coat_count(opel,true,mode==0)>0,"inspected actual Opel surfaces")
	else:test(art._coat_atlas==null and art._coat_cache.is_empty(),"Low allocates no local atlas/material")
	print("PARKED_REFLECTION ",checks-failures,"/",checks)
	current_scene.queue_free();await frames(4);quit(1 if failures else 0)
