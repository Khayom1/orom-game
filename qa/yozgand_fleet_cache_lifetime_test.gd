extends SceneTree
## Real district fleet: leaving one family behind must not pin its detailed art.
func _initialize() -> void:run.call_deferred()

func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo:=current_scene.find_child("SoloButton",true,false) as Button
	if not solo:quit(2);return
	solo.pressed.emit()
	var s:CanvasLayer
	for _i in 1200:
		await physics_frame
		s=current_scene.get("session")
		if is_instance_valid(s) and is_instance_valid(s.fleet) and s.fleet.parking_ready and s.visit_controls.enabled:break
	if not is_instance_valid(s) or not is_instance_valid(s.fleet) or s.fleet.cars.size()!=4:
		printerr("CACHE QA: did not reach four district bays")
		quit(2);return
	for _i in 60:await physics_frame
	var f:Node3D=s.fleet
	var failed:=false
	for car:RigidBody3D in f.cars:
		car.far_visual(false)
		f._detail_until[car]=f._visual_clock+f.DETAIL_HOLD_S
	# Deterministic, condensed clock; production frustum, LOD changes and cache remain active.
	f._update_visible_detail()
	for car:RigidBody3D in f.cars:
		if car.model_key=="toyota_corolla_s_2012":car.global_position+=Vector3(450,0,0)
	s.visitor.global_position=f.cars[0].global_position+Vector3.RIGHT*2.0
	for step:float in [1.5,1.0,2.6,1.0]:
		f._visual_clock+=step
		f._update_visible_detail()
		var cache:Dictionary=f.visual._cache
		var close:=cache.has("opel_astra_g/premium_near")
		var far:=cache.has("toyota_corolla_s_2012/premium_far")
		var inactive:=cache.has("toyota_corolla_s_2012/premium_near")
		if not close or not far:failed=true
		if step==1.5 and not inactive:failed=true
	if f.visual._cache.has("toyota_corolla_s_2012/premium_near"):failed=true
	f.cars[2].far_visual(false)
	if not f.cars[2].has_near_visual() or not f.visual._cache.has("toyota_corolla_s_2012/premium_near"):failed=true
	print("YOZGAND_CACHE_INDEPENDENT ", "FAIL" if failed else "PASS")
	current_scene.queue_free()
	for i in 24:await physics_frame
	await process_frame
	await process_frame
	quit(1 if failed else 0)
