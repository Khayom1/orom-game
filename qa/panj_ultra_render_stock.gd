extends SceneTree
## Stock title → Ultra → actual Yozgand/Panj scene. No rendered-image or
## physical-phone claims: headless resource/lifecycle checks only.
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checks+=1
	if ok:print("ULTRA_STOCK_PASS ",label)
	else:failures+=1;printerr("ULTRA_STOCK_FAIL ",label)
	return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func tap(g:Node,label:String)->void:
	var button:=g.find_child(label,true,false) as Button
	if is_instance_valid(button):button.pressed.emit()
	await ticks(3)

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg") or FileAccess.file_exists("user://orom-startup-stage.txt"):
		printerr("Use a fresh test profile");quit(2);return
	root.size=Vector2i(2340,1080)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await ticks(5)
	var g:=current_scene
	await tap(g,"SettingsButton")
	for i in 4:
		if g.quality==3:break
		await tap(g,"QualityButton")
	if not ck(g.quality==3,"actual Ultra title quality"):quit(2);return
	await tap(g,"MenuBack");await tap(g,"SoloButton")
	for i in 1800:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and g.session.active() and g.session.fleet.parking_ready:break
	var s:CanvasLayer=g.session
	if not ck(is_instance_valid(s) and s.active(),"real Solo district mounted"):quit(2);return
	var v:SubViewport=s.viewport
	var lighting:Node=s.layer_ui.get_node("DistrictLightingPreview")
	var sun:DirectionalLight3D=s._frame_guard_sun()
	ck(s._ultra_visual_policy.atlas_pixels==4096 and sun.directional_shadow_blend_splits and sun.directional_shadow_max_distance==80.,"actual native shadow upgrade")
	ck(v.size==Vector2i(2340,1080) and v.scaling_3d_scale==1. and v.msaa_3d==Viewport.MSAA_4X,"stock native A35-shaped main viewport")
	ck(lighting._env.sky.radiance_size==Sky.RADIANCE_SIZE_256 and lighting._env.sky.process_mode==Sky.PROCESS_MODE_INCREMENTAL,"actual 256-pixel filtered radiance environment")
	for i in 220:
		await physics_frame
		if s._reflection_bank.probe!=null:break
	var bank:Node3D=s._reflection_bank
	ck(is_instance_valid(bank.probe) and bank.probe.update_mode==ReflectionProbe.UPDATE_ONCE and bank.tagged_count>5,"actual authored village meshes captured by one native probe")
	var prior:Vector3=bank.probe.global_position if bank.probe!=null else Vector3.INF
	var site:Node3D=s.world.panj
	var target:Vector3=site.to_global(Vector3(29.25,0.,-86.2))
	target.y=s.world.visit_floor_at(target.x,target.z)+.15
	s.visitor.reset_motion();s.visitor.global_position=target;s.visitor.last_safe_position=target
	s.world.set_visit_focus(target)
	for i in 1200:
		await physics_frame
		if site.built and bank._region=="panj" and is_instance_valid(bank.probe):break
	ck(site.built and bank._region=="panj" and is_instance_valid(bank.probe) and bank.probe.global_position.distance_to(prior)>100.,"one distinct probe for actual Panj public parking after stream")
	ck(s.world.build_ok and s.world.family_layer.houses.size()==20 and s.fleet.original_roster_intact(),"physics/game roster remains owned by the original world")
	var captured:int=bank.tagged_count
	var life:WeakRef=weakref(bank)
	var policy:RefCounted=s._ultra_visual_policy
	g.return_to_menu()
	await ticks(25)
	ck(life.get_ref()==null and policy.atlas_pixels==0,"return to title destroys local probe, releases global Ultra policy")
	print("PANJ_ULTRA_STOCK ",checks-failures,"/",checks," capture_meshes=",captured," model=",Engine.get_version_info().string)
	quit(1 if failures else 0)
