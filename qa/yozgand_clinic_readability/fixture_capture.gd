extends SceneTree
var out:=OS.get_environment("OROM_CLINIC_OUT")
func _initialize()->void:go.call_deferred()
func go()->void:
	if DisplayServer.get_name()=="headless" or not out.is_absolute_path():quit(2);return
	RenderingServer.set_render_loop_enabled(false)
	var v:=SubViewport.new();v.own_world_3d=true;v.size=Vector2i(832,468);v.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(v)
	var site=(load("res://assets/panj_yozgand/first_aid/first_aid.tscn") as PackedScene).instantiate();v.add_child(site)
	var env:=Environment.new();env.background_mode=Environment.BG_SKY;env.sky=Sky.new()
	var sky:=ProceduralSkyMaterial.new();sky.sky_top_color=Color("#4a749e");sky.sky_horizon_color=Color("#d1d9d5");sky.ground_bottom_color=Color("#857966");sky.ground_horizon_color=Color("#c1b8a3");env.sky.sky_material=sky;env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	var en:=WorldEnvironment.new();en.environment=env;v.add_child(en);var sun:=DirectionalLight3D.new();sun.light_energy=1.13;sun.light_color=Color("#fff1dc");sun.shadow_enabled=true;v.add_child(sun);sun.rotation_degrees=Vector3(-48.,-27.,0.)
	var cam:=Camera3D.new();cam.fov=59.;cam.far=120.;v.add_child(cam);cam.make_current()
	for row in [["arrival",Vector3(2.9,1.65,3.0),Vector3(1.53,1.82,-6.45)],["fascia",Vector3(1.42,1.65,-1.42),Vector3(.75,2.35,-6.50)],["notice",Vector3(2.20,1.75,-8.88),Vector3(4.25,1.8,-8.50)]]:
		cam.position=row[1];cam.look_at(row[2])
		for i in 2:v.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
		var im:=v.get_texture().get_image();if im.is_empty() or im.save_png(out.path_join(row[0]+".png"))!=OK:quit(1);return
		print("CLINIC_FIXTURE ",row[0]," ",v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," ",v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	v.queue_free();await process_frame;await process_frame;quit()
