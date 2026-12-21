extends SceneTree
var game:Node
var s:CanvasLayer
func _initialize()->void:go.call_deferred()
func frames(n:int)->void:
	for _i in n:await physics_frame
func place(p:Vector3)->void:
	p.y=s.world.visit_floor_at(p.x,p.z)+.13
	s.visitor.reset_motion();s.visitor.global_position=p;s.visitor.last_safe_position=p;s.world.set_visit_focus(p)
func err(m:String)->void:printerr("MARKET_PHOTO_ERR ",m);quit(2)
func go()->void:
	var out:=OS.get_environment("OROM_MARKET_OUT")
	if not out.is_absolute_path():err("No directory");return
	root.size=Vector2i(800,450);RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(6)
	game=current_scene
	game.find_child("SettingsButton",true,false).pressed.emit();await frames(2)
	for i in 4:
		if game.quality==2:break
		game.find_child("QualityButton",true,false).pressed.emit();await frames(2)
	game.find_child("MenuBack",true,false).pressed.emit();await frames(2);game.find_child("SoloButton",true,false).pressed.emit()
	for _i in 2200:
		await physics_frame
		if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready:break
	if not is_instance_valid(game.session) or game._loading:err("Solo not ready");return
	s=game.session;var view:SubViewport=s.viewport;s._set_clean_view(true)
	print("MARKET_PHOTO stock ready")
	var m=s.world.get_node("DistrictMarketLife");place(s.world.panj.approach_origin)
	for i in 480:
		await physics_frame
		if m.anchors.has(&"seller"):break
	if not m.anchors.has(&"seller"):err("bazaar not streamed");return
	var baz=s.world.panj.art.get("bazaar") as Node3D
	if not baz:err("no bazaar");return
	place(baz.to_global(Vector3(0,0,-4.8)))
	var director=m.get_node("DistrictResidents")
	for i in 160:
		m.clock.elapsed=574.-476.
		await physics_frame
		if i>48 and is_instance_valid(m.workers.get(&"seller")) and director.walkers.size()>=3:break
	print("MARKET_PHOTO selling=",m.state.seller," clock=",m.clock.now()," workers=",m.workers.keys()," active_residents=",director.walkers.keys())
	var cam:=Camera3D.new();cam.fov=65.;view.add_child(cam);cam.make_current()
	for row in [["aisle",Vector3(.15,1.66,-4.1),Vector3(.50,1.18,4.65)]]:
		var pos:Vector3=baz.to_global(row[1]);cam.global_position=pos;cam.look_at(baz.to_global(row[2]));cam.make_current()
		for i in 1:view.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
		var im:=view.get_texture().get_image();if im.is_empty() or im.save_png(out.path_join(row[0]+".png"))!=OK:err("failed photo");return
		var present=[]
		for name in m.workers:
			var b=m.workers[name]
			if is_instance_valid(b) and b is Node3D and b.global_position.distance_to(pos)<21 and cam.is_position_in_frustum(b.global_position+Vector3.UP):present.append([str(name),str(baz.to_local(b.global_position))])
		for name in director.walkers:
			var b=director.walkers[name]
			if is_instance_valid(b) and b is Node3D and b.global_position.distance_to(pos)<21 and cam.is_position_in_frustum(b.global_position+Vector3.UP):present.append([str(name),str(baz.to_local(b.global_position))])
		print("MARKET_PHOTO_CAPTURE ",row[0]," ",im.get_size()," scale=",view.scaling_3d_scale," native_actors_in_frustum=",present)
	game.queue_free();await frames(3);quit()
