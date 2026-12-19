extends SceneTree
## Three neighboring native shells, none of the two canopy showcase houses;; isolated visual/geometry QA on the Mobile renderer.
## Stock Solo proof remains street_capture.gd, never present these as phone frames.
func _initialize() -> void: run.call_deferred()

func fingerprint(values:Variant) -> String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(values))
	return h.finish().hex_encode()

func run() -> void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile":
		printerr("Forward Mobile Vulkan and a display are required");quit(2);return
	var shells:=(load("res://game/yozgand/yozgand.json") as JSON).data.buildings as Array
	var selected:=shells.filter(func(r):return str(r.id) in ["17de4db45965b1","2bc751e42d6858","3eef72e04b411d"])
	if selected.size()!=3:quit(2);return
	var view:=SubViewport.new();view.size=Vector2i(768,432);view.own_world_3d=true;root.add_child(view)
	var background:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR
	e.background_color=Color("97b3cb");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("cbd6e0");e.ambient_light_energy=.68;background.environment=e;view.add_child(background)
	var sun:=DirectionalLight3D.new();view.add_child(sun);sun.rotation_degrees=Vector3(-54.,115.,0.)
	var cam:=Camera3D.new();view.add_child(cam);cam.fov=65.;cam.global_position=Vector3(-192.22,1.82,-20.86)
	cam.look_at(Vector3(-189.955,1.62,-27.02));cam.current=true
	var kit:Node3D=load("res://assets/yozgand_real/exterior_kit.gd").new();view.add_child(kit)
	var snapshots:=[];var photos:Array[Image]=[]
	for on in [false,true,false]:
		view.set_meta(&"orom_ultra",on)
		var stats:Dictionary=await kit.build(selected)
		var physics:={};var far_meshes:={};var near_meshes:={};var near_count:=0
		for cell in kit.get_children():
			for c in cell.get_children():
				if c is StaticBody3D:physics[str(cell.name)]=c.get_child(0).shape.get_faces()
				elif c is MeshInstance3D:
					if c.name==&"Envelopes":far_meshes[str(cell.name)]=c.mesh.surface_get_arrays(0)
					else:
						near_meshes[str(cell.name)]=c.mesh.surface_get_arrays(0)
						if c.visibility_range_end>0. and c.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:near_count+=1
		for i in 3:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;await RenderingServer.frame_post_draw
		var pic:=view.get_texture().get_image()
		if pic==null or pic.is_empty():quit(2);return
		photos.append(pic)
		snapshots.append({"high":not on,"panes":stats.get("ultra_window_panes",0),"doors":stats.get("ultra_seated_thresholds",0),"detail":stats.detail_triangles,"phys":fingerprint(physics),
			"base":fingerprint(far_meshes),"close":fingerprint(near_meshes),"near_batches":near_count,
			"draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)})
	var different:=0
	for y in photos[0].get_height():
		for x in photos[0].get_width():
			var a:=photos[0].get_pixel(x,y);var b:=photos[1].get_pixel(x,y)
			if maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>6./255.:different+=1
	var high=snapshots[0];var ultra=snapshots[1];var delta:int=ultra.detail-high.detail
	var ok:bool=high==snapshots[2] and photos[0].get_data()==photos[2].get_data() and high.phys==ultra.phys and high.base==ultra.base and high.close!=ultra.close and high.draws==ultra.draws and high.near_batches==ultra.near_batches and delta==14*selected.size() and ultra.doors==3 and ultra.panes>=12 and different>500
	print("ULTRA_OPENINGS_FIXTURE ",JSON.stringify({"snapshots":snapshots,"delta_tris":delta,"pixels_gt6":different,"matched_high_frame_restored":photos[0].get_data()==photos[2].get_data(),"ok":ok,"driver":RenderingServer.get_video_adapter_name()}))
	view.queue_free();await process_frame;await process_frame;quit(0 if ok else 1)
