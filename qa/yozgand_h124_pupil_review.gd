extends SceneTree
## Solo QA camera inside the real district; comparison of a fixed pupil room, not handset evidence.
func _initialize()->void:
	run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func run()->void:
	RenderingServer.render_loop_enabled=false
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	var game=current_scene
	var b=game.find_child("SoloButton",true,false)
	if not is_instance_valid(b):quit(2);return
	b.pressed.emit()
	var end=Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<end and not (is_instance_valid(game.session) and game.mount_stage=="ready"):
		await process_frame
	if game.mount_stage!="ready":quit(3);return
	var s=game.session
	var h:Node3D=s.world.family_layer.houses[124]
	var view:SubViewport=s.viewport
	var sun:DirectionalLight3D=null
	for n in view.get_children():
		if n is DirectionalLight3D:sun=n
	print("H124 matched profile quality=",game.quality," scale=",view.scaling_3d_scale," viewport=",view.size," sun=",sun.light_energy," shadow=",sun.shadow_enabled)
	var pos:Vector3=h.to_global(Vector3(-2.95,3.34,2.57))
	s.world.set_visit_focus(pos)
	s.visitor.global_position=pos;s.visitor.last_safe_position=pos;s.visitor.velocity=Vector3.ZERO
	for i in 12:await physics_frame
	print("H124 floor=",h.to_local(s.visitor.global_position)," supported=",s.visitor.is_on_floor()," houses=",s.world.family_layer.houses.size())
	var coll:PackedStringArray=[]
	for n in h.find_children("*","CollisionShape3D",true,false):
		coll.append(str(n.name,n.transform,n.shape.size if n.shape is BoxShape3D else n.shape.get_class()))
	print("H124 collision_count=",coll.size()," digest=","|".join(coll).sha256_text())
	if "--route-only" in OS.get_cmdline_user_args():
		var steps:=0
		var path_length:=0.0
		var floor_ticks:=0
		for p in [Vector3(-3.28,3.18,2.85),Vector3(-3.35,3.18,3.40),Vector3(-3.35,3.18,2.80),Vector3(-3.0,3.18,2.52)]:
			var target=h.to_global(p)
			var arrived:=false
			for i in 160:
				var foot:Vector3=s.visitor.global_position
				var d:=Vector2(target.x-foot.x,target.z-foot.z)
				if d.length()<.09:arrived=true;break
				s.visitor.yaw=atan2(-d.x,-d.y)
				s.visitor.controls.move_vector=Vector2.UP*.34
				await physics_frame
				steps+=1;path_length+=foot.distance_to(s.visitor.global_position)
				floor_ticks+=int(s.visitor.is_on_floor())
			s.visitor.controls.move_vector=Vector2.ZERO
			if not arrived:printerr("H124 traversal failed ",p);quit(8);return
		print("H124 pupil desk and return: 4/4 checkpoints, ticks=",steps," grounded=",floor_ticks," metres=",path_length)
		game.return_to_menu();await frames(2);quit(0 if floor_ticks==steps else 9);return
	s.visitor.visible=false
	for c in view.get_children():
		if c is CanvasLayer:c.visible=false
	var cam=Camera3D.new();view.add_child(cam);cam.fov=72.;cam.make_current();cam.far=4000.0
	var out=OS.get_environment("H124_OUT")
	for shot in [
		["study",Vector3(-3.06,4.64,2.40),Vector3(-3.80,3.96,4.71)],
		["upper-nw",Vector3(-1.1,4.68,1.4),Vector3(-4.62,4.1,4.8)],
		["upper-rev",Vector3(-4.85,4.65,4.45),Vector3(-1.34,4.10,1.25)],
		["upper-east",Vector3(1.25,4.60,2.04),Vector3(4.62,4.0,4.56)],
		["elder",Vector3(2.42,1.61,1.45),Vector3(5.04,1.08,4.15)]
	]:
		if "--study-only" in OS.get_cmdline_user_args() and shot[0]!="study":continue
		cam.global_position=h.to_global(shot[1]);cam.look_at(h.to_global(shot[2]))
		view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		RenderingServer.render_loop_enabled=true
		for i in 3:
			await process_frame
			await RenderingServer.frame_post_draw
		if view.get_texture().get_image().save_png(out.path_join(str(shot[0])+".png"))!=OK:quit(4);return
		print("H124 captured ",shot[0])
	game.return_to_menu();await frames(2)
	quit()
