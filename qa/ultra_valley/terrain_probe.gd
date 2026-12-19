extends SceneTree
## Tiny software renderer fixture of the *actual* terrain builder/material and crop region.
## Only for shader validation; not the stock gameplay screenshots.
const T=preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
func _initialize()->void:run.call_deferred()
func run()->void:
	var dir:=OS.get_environment("OROM_FIELD_PROOF")
	if not dir.is_absolute_path():quit(2);return
	var view:=SubViewport.new();view.size=Vector2i(256,160);view.world_3d=World3D.new();view.set_meta(&"orom_ultra",true)
	root.add_child(view)
	var soil=T.instantiate();soil.set("make_collision",false);view.add_child(soil)
	var mat:ShaderMaterial=soil._terrain_root.get_child(0).mesh.surface_get_material(0)
	if not mat.get_shader_parameter("ultra_planted") or not mat.get_shader_parameter("plant_relief") is Texture2D:quit(2);return
	var sky:=Environment.new();sky.background_mode=Environment.BG_COLOR;sky.background_color=Color("#8799a5");sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;sky.ambient_light_color=Color.WHITE;sky.ambient_light_energy=.75
	var env:=WorldEnvironment.new();env.environment=sky;view.add_child(env)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-38.,115.,0.);view.add_child(sun)
	var camera:=Camera3D.new();view.add_child(camera);camera.fov=55.;camera.current=true
	camera.position=Vector3(110.,soil.height_local(110.,-242.)+1.55,-242.)
	camera.look_at(Vector3(117.,soil.height_local(117.,-244.),-244.))
	var imgs:Array[Image]=[]
	for tier in [false,true]:
		mat.set_shader_parameter("ultra_planted",tier)
		for n in 3:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame;RenderingServer.force_draw(false)
		var im:=view.get_texture().get_image()
		if im==null or im.is_empty() or im.save_png(dir+("/sprouts.png" if tier else "/no-sprouts.png"))!=OK:quit(2);return
		imgs.append(im)
	var different:=0
	var detailed:=0
	for y in range(60,153):
		for x in range(5,250):
			var a:=imgs[0].get_pixel(x,y);var b:=imgs[1].get_pixel(x,y)
			if absf(a.get_luminance()-b.get_luminance())>.012:different+=1
			if b.get_luminance()>.03 and b.get_luminance()<.89:detailed+=1
	var ok:=different>1200 and detailed>16000
	print("FIELD_SHADER_PROBE ",JSON.stringify({"ok":ok,"renderer":RenderingServer.get_current_rendering_method(),"actual_material":str(mat.shader.resource_path),"size":str(view.size),"detailed_samples":detailed,"changed_over_luma_0.012":different,"geometry":soil.tri_count,"visible_draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)}))
	view.queue_free();await process_frame;quit(0 if ok else 2)
