extends SceneTree
# Physical A35 display timing is not measured in a native renderer.
var n:=0
var bad:=0
func ck(ok:bool,label:String)->void:
	n+=1
	if not ok:bad+=1
	print("LIGHT37 ", "PASS " if ok else "FAIL ",label)
func tap(b:Button)->void:
	var pt:=b.get_global_rect().get_center()
	for down:bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=0;touch.position=pt;touch.pressed=down
		Input.parse_input_event(touch);Input.flush_buffered_events()
		await process_frame;await process_frame
func _initialize()->void:run.call_deferred()
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:
		ck(false,"main scene loads");quit(1);return
	for _i in 120:
		await process_frame
		if is_instance_valid(current_scene):break
	var g:=current_scene
	if not is_instance_valid(g):ck(false,"actual main scene available");quit(1);return
	var yz:= "--test-village" in OS.get_cmdline_user_args()
	if yz:await tap(g.find_child("SpawnYozgand",true,false))
	ck(g.menu.solo_start==(&"yozgand" if yz else &"panj"),"requested spawn via stock menu")
	await tap(g.find_child("SoloButton",true,false))
	for i in 4000:
		await physics_frame
		if g.mount_stage=="ready" and not g._loading:break
	if not is_instance_valid(g.session) or g.mount_stage!="ready":ck(false,"real Solo mount");quit(1);return
	var s:CanvasLayer=g.session
	var light:Node=s.layer_ui.get_node("DistrictLightingPreview")
	var sun:=s._frame_guard_sun() as DirectionalLight3D
	var sky:Sky=light._env.sky
	var mat:ShaderMaterial=sky.sky_material
	var dir:Vector3=sun.global_basis.z.normalized()
	var dist:=sun.directional_shadow_max_distance
	var cascades:=sun.directional_shadow_mode
	var scale_3d:float=s.viewport.scaling_3d_scale
	ck(absf(rad_to_deg(asin(dir.y))-24.)<.01 and dir.x<-.85,"western sun at 24deg elevation")
	ck(s.world.get_meta(&"district_display_minute",-1)==1020,"district presentation at 17:00")
	ck(not light.mode_button.visible,"no contrary manual night selector")
	var capture_path:=OS.get_environment("OROM_LIGHT37_CAPTURE")
	if not capture_path.is_empty() and DisplayServer.get_name()!="headless":
		for _frame in 12:await RenderingServer.frame_post_draw
		var pixels:=s.viewport.get_texture().get_image() as Image
		ck(pixels!=null and not pixels.is_empty() and pixels.save_png(capture_path)==OK,"capture real unmodified Solo camera")
	var clock=s.world.get_node("DistrictMarketLife").clock
	var old_minute:int=clock.now()
	for minute in [1140,1210,1439,1441,1745,2150,3900]:
		clock.elapsed=maxi(0,minute-clock.START)
		light.bind_district_clock(clock)
		light._physics_process(1.)
		light.set_mode(2)
		await physics_frame
		ck(sun.global_basis.z.normalized().distance_to(dir)<.000001 and light.mode==0 and sun.shadow_enabled,"no solar drift/off across schedule minute %d"%minute)
	ck(int(clock.now())>old_minute and light.reflection_period()==0,"civic schedule advances, reflection anchor stays daylight")
	var phone=preload("res://game/phone.gd").new()
	phone.district_world=s.world
	ck(phone.world_time()=="17:00","handset and captured-media clock use fixed time")
	phone.free()
	if s._frame_guard!=null:
		for k in 900:s._frame_guard.observe(1_000_000+k*120_000)
		ck(is_equal_approx(dist,sun.directional_shadow_max_distance) and cascades==sun.directional_shadow_mode and s._frame_guard.level==0,"sustained slow frames never shorten or switch shadow cascades")
	ck(is_equal_approx(s.viewport.scaling_3d_scale,scale_3d) and is_equal_approx(scale_3d,1.),"native scale retained")
	light.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var holder:Sky=Sky.new()
	light._env.sky=holder
	sun.shadow_enabled=false
	sun.rotation_degrees=Vector3.ZERO
	light.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	ck(light._env.sky==sky and sky.sky_material==mat,"resume restores original compiled sky/shader")
	ck(sun.shadow_enabled and sun.global_basis.z.normalized().distance_to(dir)<.000001 and is_equal_approx(sun.directional_shadow_max_distance,dist),"resume restores original sun and shadow range")
	ck((mat.get_shader_parameter("sun_position") as Vector3).distance_to(dir)<.000001 and mat.get_shader_parameter("clear_day")==true,"visible sky and reflection cube match casting sun")
	# Exercise the real world/streaming owner, but keep the avatar in the
	# loaded area to avoid confusing the native floor/unstick logic.
	var original:Vector3=s.visitor.global_position
	var target:Vector3=(s.world.panj.to_global(Vector3(29.25,.14,-89.)) if yz else s.world.arrival_marker())
	s.world.set_visit_focus(target)
	for i in 80:await physics_frame
	s.world.set_visit_focus(original)
	for i in 15:await physics_frame
	ck(light._env.sky==sky and sky.sky_material==mat and sun.shadow_enabled and sun.global_basis.z.normalized().distance_to(dir)<.000001,"same sky/material/sun through streaming focus change and return")
	print("LIGHT37 ",n-bad,"/",n)
	quit(1 if bad else 0)
