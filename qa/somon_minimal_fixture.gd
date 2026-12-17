extends SceneTree
const Settlement=preload("res://game/settlement.gd")
const Climate=preload("res://game/climate.gd")
const Rural=preload("res://game/rural_layout.gd")
const Target=Vector3(251,92,1506)
var main:Node3D
var camera:Camera3D
func _initialize()->void:_run.call_deferred()
func _run()->void:
	root.size=Vector2i(640,360)
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	main=Node3D.new();root.add_child(main)
	var env:=WorldEnvironment.new();env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("aec7d7")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("f0e7d4")
	env.environment.ambient_light_energy=.69
	main.add_child(env)
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-48,63,0);light.shadow_enabled=false;light.light_energy=1.21;light.light_color=Color("f7ebd8")
	main.add_child(light)
	var ground:=MeshInstance3D.new();ground.mesh=PlaneMesh.new();ground.mesh.size=Vector2(95,95)
	var soil:=StandardMaterial3D.new();soil.albedo_color=Color("898468")
	ground.mesh.material=soil;ground.position=Vector3(280,92,1510);main.add_child(ground)
	camera=Camera3D.new();main.add_child(camera)
	camera.position=Vector3(262.30,94.32,1508.26);camera.look_at(Vector3(256,93.62,1506.18))
	camera.fov=64.0;camera.make_current()
	var site:=Settlement.new()
	site.configure(Rural.height,Climate.new())
	site.configure_site(Rural.VILLAGES[1])
	main.add_child(site)
	var home:Node3D=site.get_node("cha_home_01")
	assert(home.global_position.is_equal_approx(Target))
	assert(site.homes[0].yard.is_equal_approx(Vector3(260,92.02,1502.4)))
	assert(site.doors.size()==10)
	for item in site.get_children():
		if item is Node3D and item!=home:item.hide()
	assert(site.get_node("cha_home_02").get_node_or_null("SomonStreetJoinery")==null)
	var parts:={}
	for name in ["Пойдевор девор айвон ва бом", "Мебел ва ҷиҳози хона", "Тирезаҳои шишагӣ", "Боғча деворча ва сангфарш"]:
		var node:=home.get_node(name) as MeshInstance3D
		var triangles:=0
		for surface in node.mesh.get_surface_count():triangles+=node.mesh.surface_get_array_index_len(surface)/3
		parts[name]={"resource":node.mesh.resource_path,"c01_bake_tag":node.mesh.has_meta("somon_c06"),"triangles":triangles,"draw_surfaces":node.mesh.get_surface_count(),"cutoff_m":node.visibility_range_end}
	if FileAccess.file_exists("res://assets/rural/baked/chashmasor_00.res"):
		for i in 4:
			var name: String=parts.keys()[i]
			var expect: String="res://assets/rural/baked/chashmasor_%02d.res"%i
			assert(parts[name].resource==expect)
			if ResourceLoader.exists("res://game/somon_joinery.gd"):
				assert(parts[name].c01_bake_tag)
	var body:=home.find_children("*","CollisionShape3D",true,false).size()
	assert(body==58)
	print("SOMON ",{"house":home.global_position,"yard":site.homes[0].yard,"doors":site.doors.size(),"collision_shapes":body,"parts":parts})
	if DisplayServer.get_name()!="headless":
		var target:=OS.get_cmdline_user_args()[0]
		for i in 2:await process_frame
		main.process_mode=Node.PROCESS_MODE_DISABLED
		for row in [
				["facade",Vector3(265.6,94.25,1504.1),Vector3(256.2,93.3,1505.5),59.0],
				["shutter",Vector3(261.35,94.03,1508.28),Vector3(256.1,93.57,1507.83),56.0]]:
			camera.global_position=row[1]
			camera.look_at(row[2])
			camera.fov=row[3]
			camera.force_update_transform()
			await process_frame
			RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
			RenderingServer.force_draw(true,0.0)
			print("SOMON_DRAW_COMPLETE ",row[0]," ",camera.global_position)
			assert(root.get_texture().get_image().save_png(target.get_base_dir().path_join(row[0]+".png"))==OK)
			RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	quit()
