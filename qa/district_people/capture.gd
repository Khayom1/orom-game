extends SceneTree
## First-person native Solo viewport, existing High preset. No staging model,
## postfilter, invented props, or compositor. Jump observer/clock for evidence.
var game:Node
var s:CanvasLayer
var d:Node3D
var market:Node3D
var view:SubViewport
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await physics_frame
func station(p:Vector3,t:Vector3)->void:
	var b:CharacterBody3D=s.visitor
	b.reset_motion();b.global_position=p;b.last_safe_position=p;s.world.set_visit_focus(p)
	var v:=t-(p+Vector3.UP*1.52)
	b.yaw=atan2(-v.x,-v.z);b.pitch=atan2(v.y,Vector2(v.x,v.z).length())
func photo(directory:String,key:String)->void:
	for i in 5:
		view.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
	var img:=view.get_texture().get_image()
	img.save_png(directory.path_join(key+".png"))
	print("PEOPLE_CAPTURE ",key," ",img.get_size()," seats=",d.classroom.seated_count," walkers=",d.walkers.size()," articulated=",d.classroom.near_seats.size()," draw=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," triangles=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
func run()->void:
	var out:=OS.get_environment("OROM_CAPTURE")
	if not DirAccess.dir_exists_absolute(out):quit(2);return
	root.size=Vector2i(1280,720);RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(6)
	game=current_scene;game.find_child("SoloButton",true,false).pressed.emit()
	for i in 1600:
		await physics_frame
		if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready:break
	if not game.session:quit(3);return
	s=game.session;view=s.viewport;s._set_clean_view(true)
	if not s.visitor.first_person:s.visitor.toggle_camera()
	market=s.world.get_node("DistrictMarketLife");d=market.get_node("DistrictResidents")
	station(s.world.panj.approach_origin+Vector3.UP*.15,s.world.panj.approach_origin+Vector3.FORWARD)
	for i in 400:
		await physics_frame
		if d.classroom:break
	if not d.classroom:quit(4);return
	var sc:Node3D=d.classroom.school
	for shot:Array in [["panj-classroom",Vector3(5.55,.18,2.85),Vector3(-2.,1.12,-.65),483],["schoolyard",Vector3(3.1,.04,14.9),Vector3(-2.35,1.05,7.5),506]]:
		var only:=OS.get_environment("OROM_PEOPLE_SHOT")
		if only!="" and only!=shot[0]:continue
		station(sc.to_global(shot[1]),sc.to_global(shot[2]))
		for i in 1000:
			market.clock.elapsed=float(shot[3]-476)
			await physics_frame
			var ready:bool=shot[0]!="panj-classroom" or (d.classroom.seated_count==24 and d.classroom.near_seats.size()>=1)
			if ready and i>=145:break
		await photo(out,shot[0])
		if only==shot[0]:game.queue_free();await process_frame;quit();return
	# Move to real #121 gate, and face that household's own approach.
	var x:Vector3=d.landmarks.home_121[0];x.y=s.world.visit_floor_at(x.x,x.z)
	var f:Vector3=d.landmarks.home_121[1]-d.landmarks.home_121[0];f.y=0.;f=f.normalized()
	var side:=Vector3(-f.z,0,f.x);station(x+f*4.7+side*1.6+Vector3.UP*.12,x+Vector3.UP*.95)
	for i in 235:
		market.clock.elapsed=1160.-476.
		await physics_frame
	await photo(out,"house-121-family");game.queue_free();await process_frame;quit()
