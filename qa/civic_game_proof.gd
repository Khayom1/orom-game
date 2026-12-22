extends SceneTree
## Runs the unmodified assembled OROM main scene. Initial spawn, player gaze
## and afternoon clock are staged. Moving thereafter uses normal game input;
## overview cuts use an explicitly identified inspection camera.
const Scene = preload("res://game/main.tscn")
const Layout = preload("res://game/rural_layout.gd")
const SCHOOL = Layout.CHASHMASOR_SCHOOL
const SITE = Layout.CHASHMASOR_PUBLIC_RECEPTION
const HOUR = 39.65
var off_floor_ticks:=0
var walked_m:=0.0
var steps_count:=0
var turning_steps:=0
var ramp_samples:=0
var ramp_offset:=0.0
var game: Node3D
var checks: Array[Dictionary] = []
var views: Array[Dictionary] = []
var out: String
var native: bool
var max_tick:=0.0
var min_height:=INF
var max_height:=-INF
var route: Array[Dictionary] = []
var start: int

func _initialize() -> void:
	_run.call_deferred()

func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(n:int) -> void:
	for i in n: await physics_frame

func hud(on: bool) -> void:
	game.controls.hud_visible=on
	game.controls.queue_redraw()

func clock(hour: float) -> void:
	game.frame_sampling_active=false
	game.climate.elapsed_seconds=(hour-game.Climate.START_HOUR)*60.0
	game._update_climate(0.0)

func shot(title:String, note:String, handset:=false) -> void:
	if not native: return
	var requested:=OS.get_environment("CIVIC_SHOTS")
	if not requested.is_empty() and title not in requested.split(","): return
	var cam:=root.get_camera_3d()
	var mode:int=game.process_mode
	game.process_mode=Node.PROCESS_MODE_DISABLED
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	for i in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	var photo:=root.get_texture().get_image()
	var saved:=photo!=null and not photo.is_empty() and photo.save_png(out.path_join(title+".png"))==OK
	check("native frame "+title,saved)
	if handset:
		var map:Image=game.products.phone.screen_viewport.get_texture().get_image()
		check("direct in-game phone screen",map!=null and not map.is_empty() and map.save_png(out.path_join("civic-map.png"))==OK)
	views.append({"file":title+".png","note":note,"camera":str(cam.get_path()),"eye":cam.global_position,"rotation":cam.global_rotation,"fov":cam.fov,"player":game.player.global_position,"first_person":game.player.first_person,"hud":game.controls.hud_visible,"indoors":game.player.indoors,"time":game.climate.conditions.hour,"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"scale":root.scaling_3d_scale})
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game.process_mode=mode

func overhead(label:String, eye:Vector3,target:Vector3,fov:float) -> void:
	if not native: return
	var cam:=Camera3D.new()
	cam.name="InspectionOverview"
	cam.fov=fov
	cam.near=.075
	cam.far=game.camera.far
	game.add_child(cam)
	cam.global_position=eye
	cam.look_at(target)
	cam.make_current()
	await frames(3)
	await shot(label,"Elevated inspection camera over the same playable game world.")
	game.camera.make_current()
	cam.queue_free()
	await frames(2)

func phone_map() -> void:
	var phone:Node=game.products.phone
	phone.toggle()
	phone.set_focus(true)
	phone.open_app("maps")
	await frames(42)
	var map:Control=phone.ui._map
	var p:Vector2=phone.focus_camera.unproject_position(phone.screen_to_global(map.global_position+Vector2(265,125)))
	var handled:=true
	for pressed in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=2
		touch.position=p
		touch.pressed=pressed
		handled=phone.handle_input(touch) and handled
		await process_frame
	await frames(25)
	var points:Array=map.points.filter(func(row): return row.get("id","")==SITE.id)
	var path:Array=map._civic_path(SITE)
	check("physical phone tap selects reception on the east side",handled and map.destination==SITE.id and points.size()==1 and points[0].position==game.rural_world.public_reception.global_position and not path.is_empty() and path.back()==SITE.entrance,{"screen_tap":p,"handset_label":phone.ui._map_distance.text,"poi":points,"destination":map.destination,"route":path,"zoom":map.zoom})
	await shot("civic-phone","Focused in-world handset after pressing the Милитсия shortcut.",true)
	phone.put_away()
	await frames(30)

func sight(yaw:float,pitch:float,with_hud:bool,first_person:bool,title:String,note:String) -> void:
	if game.player.first_person!=first_person:game.player.toggle_camera()
	game.player.yaw=yaw
	game.player.pitch=pitch
	hud(with_hud)
	await frames(48)
	await shot(title,note)

func support_name(at:Vector3) -> String:
	var probe:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.43,at-Vector3.UP*.48,1|4|16)
	var hit:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(probe)
	return str(hit.collider.name) if hit.has("collider") else ""

func walk(axis:int, target:float, facing:float, label:String) -> bool:
	game.player.yaw=facing
	var before:Vector3=game.player.global_position
	var signv:=signf(target-before[axis])
	var reached:=false
	var at:=before
	var used:=0
	game._test_key(KEY_W,true)
	for tick in 700:
		await physics_frame
		used+=1
		var now:Vector3=game.player.global_position
		max_tick=maxf(max_tick,now.distance_to(at))
		steps_count+=1
		walked_m+=now.distance_to(at)
		if not game.player.is_on_floor():off_floor_ticks+=1
		if now.x>301.2 and now.x<304.2 and absf(now.z-1530.0)<.15:
			ramp_samples+=1
			ramp_offset=maxf(ramp_offset,absf(now.y-game.rural_world.ground_height(now.x,now.z)))
		min_height=minf(min_height,now.y)
		max_height=maxf(max_height,now.y)
		at=now
		if tick%15==0:route.append({"at":now,"floor":game.player.is_on_floor(),"under_roof":game.player.indoors})
		if (at[axis]-target)*signv>=-.19:
			reached=true
			break
		if tick>60 and now.distance_to(before)<.02:break
	game._test_key(KEY_W,false)
	for i in 26:
		await physics_frame
		var now:Vector3=game.player.global_position
		turning_steps+=1
		walked_m+=now.distance_to(at)
		max_tick=maxf(max_tick,now.distance_to(at))
		if not game.player.is_on_floor():off_floor_ticks+=1
		at=now
	at=game.player.global_position
	reached=reached and absf(at[axis]-target)<.12 and game.player.is_on_floor()
	check(label,reached,{"from":before,"to":at,"ticks":used,"jump_count":game.player.jump_count})
	return reached

func _run() -> void:
	start=Time.get_ticks_msec()
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("Provide an output directory.")
		quit(2)
		return
	out=ProjectSettings.globalize_path(args[0])
	if DirAccess.make_dir_recursive_absolute(out)!=OK:
		printerr("Cannot create output directory: "+out)
		quit(2)
		return
	native=DisplayServer.get_name()!="headless"
	root.size=Vector2i(1920,1080) if not OS.get_environment("CIVIC_720") else Vector2i(1280,720)
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	check("actual OROM main scene ready",game.initialized)
	game.settings.adaptive=false
	game.settings.quality=2
	game._apply_settings()
	Engine.max_fps=0
	clock(HOUR)
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.global_position=Vector3(280.0,92.045,1530.0)
	game.player.reset_motion()
	game.player.yaw=0.0
	game.player.pitch=-.025
	game._update_rural_observers()
	var ready:=false
	var until:=Time.get_ticks_msec()+250000
	var trail:=Time.get_ticks_msec()
	while Time.get_ticks_msec()<until:
		var state:Dictionary=game.world_stream.diagnostics()
		if Time.get_ticks_msec()-trail>7000:
			print("stream warmup ",[state.resident_cells,state.queued_cells,state.backdrop_ready,game.rural_world.sites.keys(),game.rural_world._decor.size()])
			trail=Time.get_ticks_msec()
		if game.world_stream.is_area_ready(Vector3(280,92,1530),34.0) and bool(state.backdrop_ready) and game.rural_world.sites.has("chashmasor") and is_instance_valid(game.rural_world.school) and game.rural_world.school.has_node("SchoolNear") and is_instance_valid(game.rural_world.public_reception) and game.rural_world.public_reception.has_node("ReceptionNear"):
			ready=true
			break
		await process_frame
	check("streamed district, terrain, horizon, school, and public reception all ready",ready)
	if not ready:await finish();return
	var school:Node3D=game.rural_world.school
	var reception:Node3D=game.rural_world.public_reception
	check("one near school on original west street",school.global_position.is_equal_approx(SCHOOL.position) and school.get_node("SchoolNear").visible and not school.get_node("SchoolFar").visible and school.has_node("SchoolFootpath") and school.get_parent()==game.rural_world.sites.chashmasor,{"site":school.global_position,"faces":school.global_basis.z,"path":school.get_path()})
	check("reception on east street, facing the school, with gravel path",reception.global_position.is_equal_approx(SITE.position) and reception.global_basis.z.is_equal_approx(-school.global_basis.z) and reception.get_node("ReceptionNear").visible and not reception.get_node("ReceptionFar").visible and reception.has_node("ReceptionFootpath") and reception.get_parent()==school.get_parent(),{"site":reception.global_position,"faces":reception.global_basis.z,"path":reception.get_path(),"separation_m":school.global_position.distance_to(reception.global_position)})
	game.player.enabled=true
	game.player.set_physics_process(true)
	await frames(65)
	clock(HOUR)
	check("grounded on central street",game.player.is_on_floor() and not game.player.indoors,game.player.global_position)
	hud(false)
	await overhead("civic-village",Vector3(279.6,119.5,1571.5),Vector3(279.0,92.8,1530.0),53.7)
	await overhead("civic-loop",Vector3(279.0,112.7,1485.0),Vector3(279.0,92.5,1530),54.2)
	await overhead("civic-aerial",Vector3(281,135,1554),Vector3(279.0,92,1530.0),51.0)
	await overhead("civic-approach",Vector3(295.1,94.5,1537.1),Vector3(307.3,93.8,1530.0),35.0)
	await overhead("civic-facade",Vector3(294.6,95.82,1521.7),Vector3(307.76,93.48,1530),31.4)
	await overhead("civic-street",Vector3(296.3,95.8,1523.0),Vector3(307.15,93.6,1530.0),37.5)
	if not await walk(0,292.0,-PI/2.0,"walk from the central road to the east lane"):await finish();return
	if native and not OS.get_environment("CIVIC_SKIP_MAP"):await phone_map()
	await sight(-PI/2.0,.025,true,false,"civic-road","Stock third-person game camera and HUD on the east lane.")
	if not await walk(0,298.8,-PI/2.0,"walk the gravel approach"):await finish();return
	check("gravel sound on the approach",game._foot_surface(game.player.global_position)==&"gravel")
	await sight(-PI/2.0,.042,true,false,"civic-player","Stock third-person player camera on the footpath with HUD.")
	await sight(-PI/2.0,.036,false,true,"civic-front","Stock first-person view from the approach with HUD off.")
	if not await walk(2,1535.5,PI,"walk to the side of the footpath"):await finish();return
	await sight(atan2(-9.0,5.15),.04,false,true,"civic-side","Stock first-person view from the grass beside the path.")
	await sight(atan2(-8.84,5.08),.037,true,false,"civic-side-hud","Stock third-person view beside the path with HUD on.")
	if not await walk(2,1530.0,0.0,"return to footpath center"):await finish();return
	if not await walk(0,300.85,-PI/2.0,"reach the ramp approach"):await finish();return
	await sight(-PI/2.0,.054,true,false,"civic-ramp-hud","Stock third-person view of the ramp with HUD on.")
	await sight(-PI/2.0,.052,false,true,"civic-ramp","Stock first-person view at the ramp with HUD off.")
	if not await walk(0,302.96,-PI/2.0,"walk up the middle of the access ramp"):await finish();return
	check("ramp supports actual player",support_name(game.player.global_position)=="ReceptionCollision" and game.player.global_position.y>92.10 and game.player.global_position.y<92.20,game.player.global_position)
	await sight(-PI/2.0,.11,false,true,"civic-porch","Stock first-person view of the open door walking up the ramp.")
	if not await walk(0,306.85,-PI/2.0,"walk up landing and through the open door"):await finish();return
	var at:Vector3=game.player.global_position
	check("reception supports body; climate indoors; wood steps inside",support_name(at)=="ReceptionCollision" and game.player.is_on_floor() and game.player.indoors and not game.player.in_water and absf(at.y-(SITE.position.y+.24))<.012 and game._foot_surface(at)==&"wood",{"feet":at,"support":support_name(at),"indoors":game.player.indoors,"surface":game._foot_surface(at)})
	await sight(-PI/2.0,-.112,false,true,"civic-room","Stock first-person view in the public reception room.")
	if not await walk(2,1528.38,0.0,"walk to the visitor side of the room"):await finish();return
	await sight(atan2(-3.99,-2.5),-.106,false,true,"civic-reception","Stock first-person view looking across the counter and waiting seats.")
	hud(true)
	await frames(2)
	await shot("civic-reception-hud","Same stock first-person view with normal HUD on.")
	if not await walk(2,1530.0,PI,"return across the threshold area"):await finish();return
	if not await walk(0,308.48,-PI/2.0,"approach the counter in the public room"):await finish();return
	await sight(-PI/2.0,-.10,false,true,"civic-counter","Stock first-person view from the public counter.")
	await sight(PI/2.0,-.075,false,true,"civic-exit","Stock first-person view out through the open doors.")
	if not await walk(0,292.0,PI/2.0,"walk out the door, down the ramp to the east lane"):await finish();return
	check("exit clears indoor flag",not game.player.indoors and game.player.is_on_floor() and absf(game.player.global_position.y-SITE.position.y)<.01,game.player.global_position)
	check("round trip ramp height error below 1 cm",ramp_samples>140 and ramp_offset<.01,{"samples":ramp_samples,"max_error_m":ramp_offset})
	if not await walk(0,280.0,PI/2.0,"walk back to the central road"):await finish();return
	if not await walk(0,268.0,PI/2.0,"walk to west lane facing original school"):await finish();return
	if not await walk(0,261.0,PI/2.0,"reach original school approach"):await finish();return
	await sight(PI/2.0,.074,true,false,"civic-school","Stock third-person camera after walking across to the original school.")
	if not await walk(0,250.0,PI/2.0,"walk into the original school"):await finish();return
	check("school walkability and indoor climate retained",support_name(game.player.global_position)=="SchoolCollision" and game.player.indoors and absf(game.player.global_position.y-92.14)<.012,game.player.global_position)
	check("reception near unloaded at opposite school with collision preserved",reception.get_node("ReceptionFar").visible and not reception.has_node("ReceptionNear") and reception.has_node("ReceptionCollision"))
	if not await walk(0,268.0,-PI/2.0,"walk back through school door to west lane"):await finish();return
	if not await walk(0,280.0,-PI/2.0,"return to the starting street"):await finish();return
	check("both buildings accessible without jumps or teleporting",max_tick<.10 and game.player.jump_count==0 and off_floor_ticks==0 and not game.player.indoors,{"max_m_per_tick":max_tick,"walked_m":walked_m,"input_ticks":steps_count,"deceleration_ticks":turning_steps,"off_floor_ticks":off_floor_ticks,"min_y":min_height,"max_y":max_height,"jumps":game.player.jump_count})
	await frames(36)
	check("both close models returned at village center",school.has_node("SchoolNear") and reception.has_node("ReceptionNear") and not school.get_node("SchoolFar").visible and not reception.get_node("ReceptionFar").visible)
	# Observer cuts solely for LOD; all walking above used the real player.
	game.player.set_physics_process(false)
	game.player.global_position=Vector3(280.0,92.04,1479.0)
	game._update_rural_observers()
	await frames(46)
	check("both far models visible with persistent collision",is_instance_valid(school) and is_instance_valid(reception) and school.get_node("SchoolFar").visible and reception.get_node("ReceptionFar").visible and not school.has_node("SchoolNear") and not reception.has_node("ReceptionNear") and school.has_node("SchoolCollision") and reception.has_node("ReceptionCollision"),game.player.global_position)
	game.player.global_position=Vector3(280.0,92.04,1530.0)
	game._update_rural_observers()
	until=Time.get_ticks_msec()+12000
	while Time.get_ticks_msec()<until and (not school.has_node("SchoolNear") or not reception.has_node("ReceptionNear")):await process_frame
	check("both close models return after far cut",school.has_node("SchoolNear") and not school.get_node("SchoolFar").visible and reception.has_node("ReceptionNear") and not reception.get_node("ReceptionFar").visible)
	await finish()

func finish() -> void:
	var passed:=checks.all(func(item):return item.passed)
	var report:={"passed":passed,"checks":checks,"views":views,"route":route,"stream":game.world_stream.diagnostics(),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"wall_seconds":float(Time.get_ticks_msec()-start)*.001,"scope":"Unmodified OROM main.tscn inspection mode. Initial road spawn, clear afternoon clock, gaze and optional elevated camera cuts staged. Gameplay KEY_W through real collisions. LOD-only observer cuts after walk. Not physical Android performance."}
	var hashes:={}
	for name in ["assets/reception/reception_near.scn","assets/reception/reception_far.scn","assets/reception/reception_site.gd","game/main.tscn","game/rural_world.gd","game/rural_layout.gd","game/school_approach.gd","game/phone_map.gd","game/phone_ui.gd"]:
		hashes[name]=FileAccess.get_sha256("res://"+name)
	report["sha256"]=hashes
	report["physical_android_device"]=false
	var file:=FileAccess.open(out.path_join("civic-game.json"),FileAccess.WRITE)
	if file==null:
		printerr("Cannot write civic proof report: "+out)
		quit(2)
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	game.queue_free()
	await frames(10)
	print("OROM_CIVIC_VISIT_"+("OK" if passed else "FAIL")+" "+str(checks.size()))
	quit(0 if passed else 1)
