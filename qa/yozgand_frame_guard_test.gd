extends SceneTree
## Run under Godot 4.6.3 against the exported runtime, empty QA user profile.
## Real title and Solo; synthetic monotonic samples exercise deterministic
## overload paths, not handset performance. --render-counters for GPU backend.
var checks:=0
var failures:=0
var stamp:=1_000_000
var guard:RefCounted
var samples_to_render:=false

func _initialize()->void: run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("GUARD_FAIL ",what)
	else: print("GUARD_PASS ",what)

func frames(n:int)->void:
	for i in n: await process_frame

func tap(n:String)->void:
	var b:Button=current_scene.find_child(n,true,false)
	if not is_instance_valid(b) or not b.is_visible_in_tree():
		check(false,"visible "+n)
		return
	b.pressed.emit()
	await frames(2)

func feed(dt:int,n:int)->void:
	for i in n:
		stamp+=dt
		guard.observe(stamp)

func run()->void:
	samples_to_render="--render-counters" in OS.get_cmdline_user_args()
	if samples_to_render: RenderingServer.set_render_loop_enabled(false)
	if FileAccess.file_exists("user://district-start.cfg"):
		printerr("Use a fresh user data directory");quit(2);return
	root.size=Vector2i(960,540) if samples_to_render else Vector2i(2340,1080)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	var g:=current_scene
	await tap("SettingsButton")
	await tap("QualityButton")
	await tap("MenuBack")
	await tap("SoloButton")
	for i in 2600:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and g.session.active() and g.session.fleet.parking_ready: break
	if not is_instance_valid(g.session) or g._loading:
		check(false,"stock title → Solo, real district ready");quit(2);return
	var s:CanvasLayer=g.session
	var v:SubViewport=s.viewport
	var sun:DirectionalLight3D=s._frame_guard_sun()
	guard=s._frame_guard
	check(g.mobile_startup_profile and g.quality==2 and is_instance_valid(guard) and is_instance_valid(sun),"real Android-safe High Solo has guard and directional light")
	if not is_instance_valid(guard) or not is_instance_valid(sun): quit(2);return
	check(s.is_processing(),"session samples real process frames in production")
	# Freeze only the guard's real-time sampler so replay is deterministic.
	s.set_process(false)
	var size_before:=v.size
	var base_lod:=v.mesh_lod_threshold
	var base_dist:=sun.directional_shadow_max_distance
	var base_mode:=sun.directional_shadow_mode
	var cap_before:=Engine.max_fps
	var settings_before:=FileAccess.get_sha256("user://district-start.cfg")
	var bodies:int=s.world.find_children("*","CollisionObject3D",true,false).size()
	check(is_equal_approx(v.scaling_3d_scale,1.) and v.msaa_3d==Viewport.MSAA_DISABLED and is_equal_approx(base_dist,64.),"native High image, stock 64 m shadow radius")
	if samples_to_render:
		var actor:CharacterBody3D=s.visitor
		if not actor.first_person:actor.toggle_camera()
		var p:=Vector3(-141.,float(s.world.height_local(-141.,-17.8))+.1,-17.8)
		actor.global_position=p;actor.last_safe_position=p;actor.velocity=Vector3.ZERO
		actor.yaw=-PI*.73;actor.pitch=-.21;s.world.set_visit_focus(p)
		for i in 75: await physics_frame
		await counters(v,0)
	guard.interrupt()
	guard.observe(stamp)
	feed(33_333,360)
	check(guard.level==0,"stable 30 Hz does not drop detail")
	feed(220_000,1);feed(16_667,250)
	check(guard.level==0,"isolated stall does not lower detail")
	guard.interrupt();guard.observe(stamp)
	feed(50_000,110)
	check(guard.level==0,"load and resume grace, no reaction to a single short window")
	feed(50_000,60)
	check(guard.level==1 and v.mesh_lod_threshold>base_lod and sun.directional_shadow_max_distance<base_dist,"sustained pressure lowers only distant LOD/shadow budget")
	check(sun.directional_shadow_mode==DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS and sun.shadow_enabled,"fallback retains daylight shadows with two cascades")
	if samples_to_render:await counters(v,1)
	feed(50_000,140)
	check(guard.level==2 and is_equal_approx(sun.directional_shadow_max_distance,base_dist*.6),"second budget stage is bounded")
	check(v.size==size_before and is_equal_approx(v.scaling_3d_scale,1.) and v.anisotropic_filtering_level==Viewport.ANISOTROPY_8X,"strongest fallback retains native High pixels and 8× filtering")
	if samples_to_render:await counters(v,2)
	var lighting:Node=s.layer_ui.get_node("DistrictLightingPreview")
	lighting.set_mode(2)
	check(not sun.shadow_enabled,"night remains shadow-free under pressure")
	feed(30_000,600)
	check(guard.level==2,"at 33 FPS, previous level is stable; no oscillation")
	s.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(guard._prev==-1,"actual application pause clears sampling history")
	# A suspended ten seconds are not 10 seconds of sustained performance.
	stamp+=10_000_000
	s.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	guard.observe(stamp)
	feed(16_667,700)
	check(guard.level==2,"no early recovery on foregrounding")
	feed(16_667,320)
	check(guard.level==1,"restores a single step after sustained headroom")
	feed(16_667,900)
	check(guard.level==0 and is_equal_approx(v.mesh_lod_threshold,base_lod) and is_equal_approx(sun.directional_shadow_max_distance,base_dist) and sun.directional_shadow_mode==base_mode,"restores exact original High LOD and sun")
	check(not sun.shadow_enabled,"budget recovery does not force daylight shadows at night")
	lighting.set_mode(0)
	check(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance,base_dist),"normal day toggle restores original daylight shadows")
	s._show_options(true)
	s._process(.016)
	check(guard._prev==-1,"paused options don't influence gameplay budget")
	s._show_options(false)
	check(g.quality==2 and FileAccess.get_sha256("user://district-start.cfg")==settings_before,"saved High setting unchanged")
	check(v.size==size_before and is_equal_approx(v.scaling_3d_scale,1.) and v.anisotropic_filtering_level==Viewport.ANISOTROPY_8X,"no loss of native pixels, UI sizing or filtering at any level")
	check(Engine.max_fps==cap_before and Engine.physics_ticks_per_second==60 and s.world.find_children("*","CollisionObject3D",true,false).size()==bodies,"frame cap, physics and collision untouched")
	s._show_options(true);await tap("ReturnDistrictTitle")
	check(not is_instance_valid(g.session) and g.menu.visible and g.quality==2,"normal return to title, guard lifetime and High preserved")
	print("MOBILE_FRAME_GUARD ",checks-failures,"/",checks," headless=",DisplayServer.get_name()=="headless"," synthetic_timing=true")
	guard=null
	g.queue_free();await frames(3);quit(1 if failures else 0)

func counters(view:SubViewport,level:int)->void:
	for i in 3:
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		await process_frame
		RenderingServer.force_draw(false)
		await process_frame
	var row:={}
	for pair in [["visible",Viewport.RENDER_INFO_TYPE_VISIBLE],["shadow",Viewport.RENDER_INFO_TYPE_SHADOW]]:
		row[pair[0]]=[view.get_render_info(pair[1],Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),view.get_render_info(pair[1],Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)]
	print("GUARD_GPU_COUNTERS level=",level," ",row," backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name())
