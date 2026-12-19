extends SceneTree
## Replay the *actual* packaged title and world on an empty, isolated profile:
## --script /absolute/path/to/qa/yozgand_mobile_clarity_test.gd -- --android-safe-profile
## Optional: --baseline (measure only), --low (fresh Low), --capture (software image).
var failures:=0
var checks:=0
var opts:=OS.get_cmdline_user_args()

func _initialize()->void: run.call_deferred()

func check(passed:bool, label:String)->void:
	checks+=1
	if not passed:
		failures+=1
		printerr("CLARITY_FAIL ",label)
	else:print("CLARITY_PASS ",label)

func frames(count:int)->void:
	for i in count:await process_frame

func tap_button(id:String)->void:
	var button:Button=current_scene.find_child(id,true,false)
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		check(false,"title has visible "+id)
		return
	button.pressed.emit()
	await frames(2)

func test_touch(view:SubViewport, controls:Control, original_logical:Vector2)->void:
	var local:Vector2=controls.action_centers()[&"camera"]
	var normalized:=local/original_logical
	var physical:=normalized*Vector2(root.size)
	var player:CharacterBody3D=current_scene.session.visitor
	var before:bool=player.first_person
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=3;e.pressed=down;e.position=physical
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)
	check(before!=player.first_person,"physical touch toggles the stock in-world camera; capture-space="+str(view.size))

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg") or FileAccess.file_exists("user://orom-startup-stage.txt"):
		printerr("Use an empty isolated user profile; existing settings were not touched.")
		quit(2)
		return
	var baseline:bool="--baseline" in opts
	var low:bool="--low" in opts
	var capture:bool="--capture" in opts
	if capture:RenderingServer.set_render_loop_enabled(false)
	root.size=Vector2i(2340,1080)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	var g:=current_scene
	check(g.mobile_startup_profile and g.quality==1,"fresh Android-safe launch keeps Balanced")
	await tap_button("SettingsButton")
	await tap_button("QualityButton") # Balanced -> High
	if low:
		for _i in 3:
			if g.quality==0:break
			await tap_button("QualityButton")
	await tap_button("MenuBack")
	check(g.quality==(0 if low else 2),"explicit profile through actual title setting")
	reload_current_scene()
	await frames(7)
	g=current_scene
	check(g.quality==(0 if low else 2),"explicit profile retained on reload")
	await tap_button("SoloButton")
	for i in 2600:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and g.session.active() and g.session.fleet.parking_ready:break
	if not is_instance_valid(g.session) or g._loading:
		check(false,"loaded real district from title");quit(2);return
	var s:CanvasLayer=g.session
	var view:SubViewport=s.viewport
	var c:Control=s.visit_controls
	var layout:=s.layer_ui as Control
	var expect:=Vector2i(1560,720) if low or baseline else Vector2i(2340,1080)
	check(view.size==expect,"measured district target "+str(view.size)+" expected "+str(expect))
	check(view.msaa_3d==Viewport.MSAA_DISABLED,"mobile MSAA stays disabled")
	check(is_equal_approx(view.scaling_3d_scale,.66 if low else (.88 if baseline else 1.)),"measured viewport render scale "+str(view.scaling_3d_scale))
	check(view.anisotropic_filtering_level==(Viewport.ANISOTROPY_2X if low or baseline else Viewport.ANISOTROPY_8X),"material filtering profile")
	check(view.get_visible_rect().size.distance_to(layout.size)<1.5,"world HUD remains in design units")
	print("CLARITY_SIZE window=",root.size," child=",view.size," logical=",view.get_visible_rect().size," scale=",view.scaling_3d_scale," requested_3d_px=",Vector2i((Vector2(view.size)*view.scaling_3d_scale).round()))
	await test_touch(view,c,view.get_visible_rect().size)
	if capture:
		var a:CharacterBody3D=s.visitor
		if not a.first_person:a.toggle_camera()
		s._set_clean_view(true)
		var pos:=Vector3(-141.,float(s.world.height_local(-141.,-17.8))+.1,-17.8)
		a.global_position=pos;a.last_safe_position=pos;a.velocity=Vector3.ZERO;a.yaw=-PI*.73;a.pitch=-.21
		s.world.set_visit_focus(pos)
		for i in 80:await physics_frame
		for i in 4:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame
			RenderingServer.force_draw(false)
			await process_frame
		var img:=root.get_texture().get_image()
		check(img.get_size()==root.size,"real framebuffer readback at window size")
		check(img.save_png(OS.get_environment("OROM_CAPTURE").path_join("district.png"))==OK,"gameplay PNG saved")
		print("CLARITY_CAMERA ",view.get_camera_3d().global_transform," crop source=",img.get_size()," grounded=",a.is_on_floor())
	else:
		for surface in [Vector2i(3120,1440),Vector2i(960,540),Vector2i(3600,1080)]:
			root.size=surface
			await frames(5)
			if not low and not baseline:
				check(view.size.x*view.size.y<=2592000 and mini(view.size.x,view.size.y)<=1080 and view.size.x<=surface.x and view.size.y<=surface.y,"bounded non-supersampled resize "+str(surface)+" => "+str(view.size))
				check(absf(float(view.size.x)/view.size.y-float(surface.x)/surface.y)<.004,"preserves aspect after resize")
			check(view.get_visible_rect().size.distance_to(layout.size)<1.5,"resized controls stay aligned")
	print("MOBILE_CLARITY ",checks-failures,"/",checks)
	g.queue_free()
	await frames(3)
	quit(1 if failures else 0)
