extends SceneTree
func _initialize()->void:go.call_deferred()
func go()->void:
	var out:=OS.get_environment("OROM_CLINIC_OUT")
	if DisplayServer.get_name()=="headless" or not out.is_absolute_path():quit(2);return
	RenderingServer.set_render_loop_enabled(false);var v:=SubViewport.new();v.own_world_3d=true;v.size=Vector2i(832,468);v.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(v)
	var env:=Environment.new();env.background_mode=Environment.BG_SKY;env.sky=Sky.new();var sky:=ProceduralSkyMaterial.new()
	sky.sky_top_color=Color("#4a749e");sky.sky_horizon_color=Color("#d1d9d5");sky.ground_bottom_color=Color("#857966");sky.ground_horizon_color=Color("#c1b8a3")
	env.sky.sky_material=sky;env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY;var e:=WorldEnvironment.new();e.environment=env;v.add_child(e)
	var sun:=DirectionalLight3D.new();sun.light_energy=1.13;sun.light_color=Color("#fff1dc");sun.shadow_enabled=true;v.add_child(sun);sun.rotation_degrees=Vector3(-48.,-27.,0.)
	var cam:=Camera3D.new();cam.fov=59.;cam.far=100.;v.add_child(cam);cam.make_current()
	for k in ["grocery","pharmacy"]:
		for edition in ["original","revised"]:
			for lev in ["near","far"]:
				var source="res://qa-"+edition+"/"+k+"_"+lev+".scn"
				var scene=(load(source) as PackedScene).instantiate();v.add_child(scene)
				var views:=[["street",Vector3(7.45,1.65,4.38),Vector3(2.23,1.92,2.95)],["reverse",Vector3(.15,1.65,4.12),Vector3(3.32,2.23,3.05)],["entry",Vector3(0,1.65,8.4),Vector3(0,1.84,2.70)]] if lev=="near" else [["distant",Vector3(35.3,1.65,11.3),Vector3(2.50,1.93,2.86)]]
				for row in views:
					cam.position=row[1];cam.look_at(row[2])
					for i in 2:v.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
					var im:=v.get_texture().get_image();var name=k+"-"+edition+"-"+row[0]
					if im.is_empty() or im.save_png(out.path_join(name+".png"))!=OK:quit(2);return
					print("SHOP_FRAME ",name," ",v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," ",v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
				scene.queue_free();await process_frame
	v.queue_free();await process_frame;await process_frame;quit()
