extends SceneTree
## Use a fresh Android-profile user data directory with the exported district pack.
## Wall-time samples below are deliberately synthetic, not measured handset FPS.
var count:=0
var errors:=0
var tick:=1100000
func _initialize()->void: run.call_deferred()
func need(ok:bool,label:String)->void:
	count+=1
	if not ok:
		errors+=1
		printerr("ULTRA_FAIL ",label)
func frames(n:int)->void:
	for i in n:await process_frame
func tap(id:String)->void:
	var b:=current_scene.find_child(id,true,false) as Button
	if not is_instance_valid(b) or not b.is_visible_in_tree():need(false,id);return
	b.pressed.emit()
	await frames(2)
func feed(guard:RefCounted,dt:int,n:int)->void:
	for i in n:
		tick+=dt;guard.observe(tick)
func run()->void:
	if FileAccess.file_exists("user://district-start.cfg") or FileAccess.file_exists("user://orom-startup-stage.txt"):
		printerr("Refusing to overwrite existing settings");quit(2);return
	root.size=Vector2i(2340,1080)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	var g:=current_scene
	need(g.mobile_startup_profile and g.quality==1,"no automatic upgrade")
	await tap("SettingsButton")
	await tap("QualityButton")
	need(g.quality==2,"old High is still first after Balanced")
	await tap("QualityButton")
	var button:Button=g.find_child("QualityButton",true,false)
	need(g.quality==3 and "Ултра" in button.text,"Ultra must be explicit and named")
	var hint:Label=g.find_child("MenuStatus",true,false)
	need(hint.visible and "пурқувват" in hint.text,"load warning is confined to title settings")
	await tap("MenuBack")
	reload_current_scene();await frames(5);g=current_scene
	need(g.quality==3,"saved Ultra retained after relaunch")
	await tap("SoloButton")
	for i in 2800:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and g.session.active() and g.session.fleet.parking_ready:break
	if not is_instance_valid(g.session) or g._loading or not g.session.fleet.parking_ready:
		need(false,"complete stock Solo");quit(2);return
	var s:CanvasLayer=g.session
	var v:SubViewport=s.viewport
	var sun:DirectionalLight3D=s._frame_guard_sun()
	var guard:RefCounted=s._frame_guard
	need(v.get_meta(&"orom_ultra",false),"art receives actual Ultra flag")
	need(s.world.build_ok and s.fleet.orders_enabled() and s.fleet.cars.is_empty() and s.fleet.orders.rows().size()==11 and s.world.family_layer.houses.size()==20,"whole district active")
	need(s.fleet.visual.allow_lane_coat,"Ultra preserves existing High parking radiance")
	s.set_process(false)
	need(v.size==Vector2i(2340,1080) and is_equal_approx(v.scaling_3d_scale,1.),"1080p native, no supersampling")
	need(v.msaa_3d==Viewport.MSAA_4X and v.anisotropic_filtering_level==Viewport.ANISOTROPY_16X,"4x MSAA at 1080p, 16x filtering")
	# Explicit alternate AA only: use same live viewport and exactly same world.
	if RenderingServer.get_current_rendering_method()!="gl_compatibility":
		g.ultra_smaa=true;s._fit_native_surface(v.get_parent())
		need(v.msaa_3d==Viewport.MSAA_DISABLED and v.screen_space_aa==Viewport.SCREEN_SPACE_AA_SMAA and v.size==Vector2i(2340,1080) and is_equal_approx(v.scaling_3d_scale,1.),"explicit spatial AA preserves native render target")
		need(v.anisotropic_filtering_level==Viewport.ANISOTROPY_16X and is_equal_approx(v.mesh_lod_threshold,.65) and is_equal_approx(sun.directional_shadow_max_distance,80.),"AA option leaves world detail and shadow distance unchanged")
		g.ultra_smaa=false;s._fit_native_surface(v.get_parent())
		need(v.msaa_3d==Viewport.MSAA_4X and v.screen_space_aa==Viewport.SCREEN_SPACE_AA_DISABLED,"original 4x option restored without resolution change")
	need(is_equal_approx(v.mesh_lod_threshold,.65),"closer silhouette error tolerance")
	need(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance,80.),"80 m directional shadows")
	for size in [Vector2i(3120,1440), Vector2i(2560,1440), Vector2i(960,540), Vector2i(2340,1080)]:
		root.size=size;await frames(5)
		need(v.size==size and is_equal_approx(v.scaling_3d_scale,1.0),"exact native dimensions "+str(size))
		need(v.get_visible_rect().size.distance_to(s.layer_ui.size)<1.5,"HUD coordinates preserved "+str(size))
		var area := v.size.x*v.size.y
		var aa := Viewport.MSAA_4X if area<=2_592_000 else (Viewport.MSAA_2X if area<=3_686_400 else Viewport.MSAA_DISABLED)
		need(v.msaa_3d==aa,"MSAA is bounded independently of native pixels")
		print("ULTRA_SIZE ",size," -> ",v.size, " MSAA=",1<<int(v.msaa_3d)," mesh=",v.mesh_lod_threshold)
	var centers:Dictionary=s.visit_controls.action_centers()
	var screenpoint:Vector2=Vector2(centers[&"camera"])/Vector2(s.visit_controls.viewport_size())*Vector2(root.size)
	var before:bool=s.visitor.first_person
	for pressed in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=2;e.pressed=pressed;e.position=screenpoint
		Input.parse_input_event(e);Input.flush_buffered_events();await frames(3)
	need(s.visitor.first_person!=before,"real touch still toggles camera")
	var prior:=FileAccess.get_sha256("user://district-start.cfg")
	guard.interrupt();guard.observe(tick);feed(guard,33333,360)
	need(guard.level==0 and v.msaa_3d==Viewport.MSAA_4X,"stable 30 Hz leaves Ultra on")
	feed(guard,50000,300)
	need(guard.level==0 and v.msaa_3d==Viewport.MSAA_4X,"explicit Ultra retains MSAA even under sustained pressure")
	need(is_equal_approx(sun.directional_shadow_max_distance,80.) and is_equal_approx(v.mesh_lod_threshold,.65),"Ultra preserves the authored shadow range and mesh fidelity")
	need(v.size==Vector2i(2340,1080) and is_equal_approx(v.scaling_3d_scale,1.),"native image retained under load")
	root.size=Vector2i(3120,1440);await frames(5)
	need(v.msaa_3d==Viewport.MSAA_DISABLED,"oversized render target uses its existing MSAA safety limit")
	feed(guard,16667,1800)
	need(guard.level==0 and v.size==root.size and v.msaa_3d==Viewport.MSAA_DISABLED,"resized 4.49MP surface retains pixels and never resumes costly MSAA")
	root.size=Vector2i(2340,1080);await frames(5)
	need(guard.level==0 and v.msaa_3d==Viewport.MSAA_4X and is_equal_approx(sun.directional_shadow_max_distance,80.),"full Ultra restored on sustained headroom")
	need(FileAccess.get_sha256("user://district-start.cfg")==prior and g.quality==3,"no permanent config mutations")
	s._show_options(true);await tap("ReturnDistrictTitle")
	need(not is_instance_valid(g.session) and g.menu.visible,"clean title return")
	# Code37 reports interrupted presentation and retains the explicit quality choice.
	var marker:=FileAccess.open("user://orom-startup-stage.txt",FileAccess.WRITE)
	marker.store_string("view");marker.close()
	reload_current_scene();await frames(5);g=current_scene
	need(g.quality==3 and g.menu.recovering_startup,"interrupted startup retains saved Ultra")
	await tap("SettingsButton")
	await tap("QualityButton")
	need(g.quality==0,"Ultra cycles to Low")
	hint=g.find_child("MenuStatus",true,false)
	need(not hint.visible,"warning not shown on Low")
	for i in 3:await tap("QualityButton")
	need(g.quality==3,"explicit Ultra can be reselected")
	if RenderingServer.get_current_rendering_method()!="gl_compatibility":
		var aa:Button=g.find_child("UltraAaButton",true,false)
		need(is_instance_valid(aa) and aa.visible and "MSAA" in aa.text and not g.ultra_smaa,"default is explicitly original MSAA")
		await tap("UltraAaButton")
		need(g.ultra_smaa and "SMAA" in aa.text,"explicit title AA toggle")
		await tap("MenuBack")
		reload_current_scene();await frames(5);g=current_scene
		need(g.quality==3 and g.ultra_smaa,"opt-in persisted through relaunch")
		await tap("SettingsButton")
		await tap("UltraAaButton")
		need(not g.ultra_smaa,"original AA can be restored")
	await tap("MenuBack")
	# The local guard holds a RefCounted script resource. Release it before
	# quitting, after the finished scenario has returned from its coroutine.
	guard=null;marker=null
	_finish_after_release.call_deferred()

func _finish_after_release()->void:
	if is_instance_valid(current_scene):
		var scene:=current_scene
		current_scene=null
		scene.queue_free()
		await process_frame
		if is_instance_valid(scene):
			push_error("Ultra fixture scene did not release")
			errors+=1
	await frames(12)
	print("ULTRA_PROFILE ",count-errors,"/",count)
	quit(1 if errors else 0)
