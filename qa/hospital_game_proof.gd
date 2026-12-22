extends SceneTree
## OROM main.tscn, inspection flag only. The starting point, gaze, time of day
## and occasional free-camera photographs are explicitly staged. Every route
## leg below is traversed by the ordinary active player via KEY_W + physics.
## Usage after normal OROM content preparation and Godot 4.6 import:
## godot --path . --audio-driver Dummy --resolution 1920x1080 --fixed-fps 60
##   --script res://qa/hospital_game_proof.gd -- /absolute/output/folder
## --headless runs only the walking/streaming checks and omits phone rendering.
## HOSPITAL_720=1 for 1280x720; HOSPITAL_SHOTS limits PNGs to comma-separated
## shot IDs, never the checks. PNGs are direct framebuffer captures, no edits.
const Scene = preload("res://game/main.tscn")
const Layout = preload("res://game/rural_layout.gd")
const SCHOOL = Layout.CHASHMASOR_SCHOOL
const OFFICE = Layout.CHASHMASOR_PUBLIC_RECEPTION
const SITE = Layout.CHASHMASOR_HOSPITAL
const ORIGIN := Vector3(280,92,1530)
const TURN = SITE.approach_turn
const HOUR := 38.55
var game: Node3D
var site: Node3D
var office: Node3D
var school: Node3D
var out: String
var native: bool
var start: int
var checks: Array[Dictionary] = []
var views: Array[Dictionary] = []
var route: Array[Dictionary] = []
var nav_path: Array = []
var max_tick := 0.0
var min_height := INF
var max_height := -INF
var off_floor_ticks := 0
var walked_m := 0.0
var steps_count := 0
var turning_steps := 0
var ramp_samples := 0
var ramp_offset := 0.0
var wrong_support := 0
var body_id: int
var court_body: StaticBody3D
var court_samples:=0
var court_clearance:=INF
var blocked_contacts:=0
var narrowest_at:=Vector3.ZERO
var entry_distance:=0.0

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

func wanted(title:String) -> bool:
	if not native: return false
	var requested:=OS.get_environment("HOSPITAL_SHOTS")
	return requested.is_empty() or title in requested.split(",")

func shot(title:String, note:String, handset:=false) -> void:
	if not wanted(title): return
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
		check("direct in-game phone screen",map!=null and not map.is_empty() and map.save_png(out.path_join("hospital-map.png"))==OK)
	views.append({"file":title+".png","note":note,"camera":str(cam.get_path()),"eye":cam.global_position,"rotation":cam.global_rotation,"fov":cam.fov,"player":game.player.global_position,"first_person":game.player.first_person,"hud":game.controls.hud_visible,"indoors":game.player.indoors,"time":game.climate.conditions.hour,"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"scale":root.scaling_3d_scale,"hospital_near":site.has_node("HospitalNear"),"weather":game.climate.conditions.description})
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game.process_mode=mode

func overview(label:String, eye:Vector3,target:Vector3,fov:float) -> void:
	if not wanted(label):return
	var cam:=Camera3D.new()
	cam.name="InspectionOverview"
	cam.fov=fov
	cam.near=.075
	cam.far=game.camera.far
	game.add_child(cam)
	cam.global_position=eye
	cam.look_at(target)
	cam.make_current()
	await frames(6)
	await shot(label,"Inspection camera in the same live game world; no HUD or replacement scenery.")
	game.camera.make_current()
	cam.queue_free()
	await frames(2)

func facade(label:String, eye:Vector3,target:Vector3,fov:float) -> void:
	var at:=site.to_global(eye)
	# The true valley shoulder rises behind the photographer to the south.
	at.y=maxf(at.y,Layout.height(at.x,at.z)+1.50)
	await overview(label,at,site.to_global(target),fov)

func phone_tap(phone:Node, map:Control, uv:Vector2, id:String, message:String) -> void:
	var p:Vector2=phone.focus_camera.unproject_position(phone.screen_to_global(map.global_position+uv))
	var handled:=true
	for pressed in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=2
		touch.position=p
		touch.pressed=pressed
		handled=phone.handle_input(touch) and handled
		await process_frame
	await frames(20)
	check(message,handled and map.destination==id,{"map_tap":uv,"screen_tap":p,"handset_label":phone.ui._map_distance.text,"destination":map.destination})

func phone_map() -> void:
	var phone:Node=game.products.phone
	phone.toggle()
	phone.set_focus(true)
	phone.open_app("maps")
	await frames(42)
	var map:Control=phone.ui._map
	await phone_tap(phone,map,Vector2(105,125),SITE.id,"projected touch selects Беморхона in the in-world phone")
	var points:Array=map.points.filter(func(row): return row.get("id","")==SITE.id)
	nav_path=map._civic_path(SITE)
	check("phone route starts at player, takes valley road and bend, reaches the actual ramp",points.size()==1 and points[0].position==site.global_position and nav_path.size()>=4 and nav_path.front().distance_to(game.player.global_position)<.08 and nav_path.has(SITE.road_link) and nav_path.has(TURN) and nav_path.back()==SITE.entrance and "Беморхона" in phone.ui._map_distance.text and "73 м" in phone.ui._map_distance.text,{"poi":points,"route":nav_path,"zoom":map.zoom,"label":phone.ui._map_distance.text})
	await shot("hospital-phone","In-world handset after a touch on the Беморхона shortcut from the central street.",true)
	for target in [SCHOOL,OFFICE,SITE]:
		var p:Vector2=map.world_to_map(Vector2(target.position.x,target.position.z))
		await phone_tap(phone,map,p,target.id,"in-world phone map pin "+str(target.name))
	phone.put_away()
	await frames(30)

func sight(yaw:float,pitch:float,with_hud:bool,first_person:bool,title:String,note:String) -> void:
	if not wanted(title):return
	if game.player.first_person!=first_person:game.player.toggle_camera()
	game.player.yaw=yaw
	game.player.pitch=pitch
	hud(with_hud)
	await frames(46)
	await shot(title,note)

func gaze(title:String,local_target:Vector3,with_hud:=false,first:=true) -> void:
	var eye:Vector3=game.player.global_position+Vector3.UP*1.55
	var aim:=site.to_global(local_target)-eye
	var pitch:=atan2(aim.y,Vector2(aim.x,aim.z).length())
	var person:="first-person" if first else "third-person"
	await sight(atan2(-aim.x,-aim.z),pitch,with_hud,first,title,"Stock "+person+" game camera with HUD "+("on." if with_hud else "off."))

func support_name(at:Vector3) -> String:
	var probe:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.43,at-Vector3.UP*.48,1|4|16)
	var hit:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(probe)
	return str(hit.collider.name) if hit.has("collider") else ""

func inspect_clearance(now: Vector3) -> void:
	# Horizontal distance to the real bench, bollard and wayfinding boxes.
	# Compare with the player's actual capsule, not a point-sized probe.
	if not is_instance_valid(court_body):return
	for index in game.player.get_slide_collision_count():
		var contact:KinematicCollision3D=game.player.get_slide_collision(index)
		var other:=contact.get_collider()
		if (other==court_body or (is_instance_valid(other) and other.get_instance_id()==body_id)) and absf(contact.get_normal().y)<.55:
			blocked_contacts+=1
	var capsule:=game.player.collision_shape.shape as CapsuleShape3D
	if capsule==null:return
	court_samples+=1
	for child in court_body.get_children():
		var proxy:=child as CollisionShape3D
		if proxy==null or proxy.disabled or not (proxy.shape is BoxShape3D):continue
		var extent:Vector3=proxy.shape.size*.5
		var p:=proxy.to_local(now)
		var gap:=Vector2(maxf(0,absf(p.x)-extent.x),maxf(0,absf(p.z)-extent.z)).length()-capsule.radius
		if gap<court_clearance:
			court_clearance=gap
			narrowest_at=now

func record(previous:Vector3, advancing:bool)->Vector3:
	var now:Vector3=game.player.global_position
	if advancing:steps_count+=1
	else:turning_steps+=1
	var moved:=now.distance_to(previous)
	max_tick=maxf(max_tick,moved)
	walked_m+=moved
	if not game.player.is_on_floor():off_floor_ticks+=1
	var local:=site.to_local(now)
	if local.z>=4.4 and local.z<=9.70 and absf(local.x)<7.5:inspect_clearance(now)
	if local.z>5.81 and local.z<7.79 and absf(local.x)<.18:
		ramp_samples+=1
		var y:float=game.rural_world.ground_height(now.x,now.z)
		ramp_offset=maxf(ramp_offset,absf(now.y-y))
		if support_name(now)!="HospitalCollision":wrong_support+=1
	min_height=minf(min_height,now.y)
	max_height=maxf(max_height,now.y)
	if (steps_count+turning_steps)%15==0:
		route.append({"at":now,"floor":game.player.is_on_floor(),"under_roof":game.player.indoors,"near":site.has_node("HospitalNear")})
	return now

func walk(target:Vector3,label:String) -> bool:
	var before:Vector3=game.player.global_position
	var delta:=target-before
	delta.y=0
	var forward:=delta.normalized()
	var length:=delta.length()
	var at:=before
	var used:=0
	if length>.08:
		game.player.yaw=atan2(-delta.x,-delta.z)
		var last:=before
		game._test_key(KEY_W,true)
		for tick in ceili(43.0*length)+130:
			await physics_frame
			used+=1
			at=record(at,true)
			if (at-before).dot(forward)>=length-.19:break
			if tick%48==47:
				if at.distance_to(last)<.015:break
				last=at
		game._test_key(KEY_W,false)
		for i in 26:
			await physics_frame
			at=record(at,false)
	var err:=Vector2(at.x-target.x,at.z-target.z).length()
	var reached:bool=err<.12 and game.player.is_on_floor()
	check(label,reached,{"from":before,"to":at,"ticks":used,"error_xz_m":err,"jump_count":game.player.jump_count})
	return reached

func inside(x:float,z:float,label:String)->bool:
	return await walk(site.to_global(Vector3(x,0,z)),label)

func supported(label:String) -> void:
	var at:Vector3=game.player.global_position
	var support:=support_name(at)
	var expected:float=SITE.position.y+.18
	check(label,support=="HospitalCollision" and game.player.is_on_floor() and game.player.indoors and not game.player.in_water and absf(at.y-expected)<.012 and absf(game.rural_world.ground_height(at.x,at.z)-expected)<.012,{"feet":at,"local":site.to_local(at),"support":support,"indoors":game.player.indoors,"surface":game._foot_surface(at)})

func close_model(node:Node3D,base:String)->bool:
	return node.has_node(base+"Near") and node.get_node(base+"Near").visible and not node.get_node(base+"Far").visible and node.has_node(base+"Collision")

func far_model(node:Node3D,base:String)->bool:
	return not node.has_node(base+"Near") and node.get_node(base+"Far").visible and node.has_node(base+"Collision")

func wait_close(node:Node3D,base:String)->bool:
	var until:=Time.get_ticks_msec()+12000
	while Time.get_ticks_msec()<until and not close_model(node,base):await process_frame
	return close_model(node,base)

func _run() -> void:
	start=Time.get_ticks_msec()
	var args:=OS.get_cmdline_user_args()
	out=ProjectSettings.globalize_path(args[0] if args.size()>0 else "user://hospital-proof")
	if DirAccess.make_dir_recursive_absolute(out)!=OK:
		printerr("Cannot create the requested QA output folder.")
		quit(2)
		return
	native=DisplayServer.get_name()!="headless"
	root.size=Vector2i(1920,1080) if not OS.get_environment("HOSPITAL_720") else Vector2i(1280,720)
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
	game.player.global_position=ORIGIN+Vector3.UP*.045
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
		if game.world_stream.is_area_ready(ORIGIN,59.0) and bool(state.backdrop_ready) and game.rural_world.sites.has("chashmasor") and is_instance_valid(game.rural_world.school) and game.rural_world.school.has_node("SchoolNear") and is_instance_valid(game.rural_world.public_reception) and game.rural_world.public_reception.has_node("ReceptionNear") and is_instance_valid(game.rural_world.hospital):
			ready=true
			break
		await process_frame
	check("district terrain, horizon, school, public reception and hospital all ready",ready)
	if not ready:await finish();return
	school=game.rural_world.school
	office=game.rural_world.public_reception
	site=game.rural_world.hospital
	body_id=site.get_node("HospitalCollision").get_instance_id()
	court_body=site.get_node_or_null("HospitalForecourt/ForecourtFurniture") as StaticBody3D
	check("school on original west street",school.global_position.is_equal_approx(SCHOOL.position) and close_model(school,"School") and school.has_node("SchoolFootpath") and school.get_parent()==game.rural_world.sites.chashmasor,{"site":school.global_position,"path":school.get_path()})
	check("reception on original east street",office.global_position.is_equal_approx(OFFICE.position) and close_model(office,"Reception") and office.has_node("ReceptionFootpath") and office.get_parent()==school.get_parent(),{"site":office.global_position,"path":office.get_path()})
	check("hospital mounted once at surveyed map position facing the valley entrance",site.global_position.is_equal_approx(SITE.position) and site.global_basis.z.is_equal_approx(Vector3.FORWARD) and site.has_node("HospitalFootpath") and site.get_parent()==school.get_parent() and site.get_parent().find_children("ChashmasorHospital*","",false,false).size()==1,{"site":site.global_position,"front":site.global_basis.z,"path":site.get_path(),"school_distance":site.global_position.distance_to(school.global_position),"office_distance":site.global_position.distance_to(office.global_position)})
	game.player.enabled=true
	game.player.set_physics_process(true)
	await frames(65)
	clock(HOUR)
	check("grounded on central street",game.player.is_on_floor() and not game.player.indoors,game.player.global_position)
	check("hospital is distant shell with persistent body at street center",far_model(site,"Hospital"))
	hud(false)
	if native:await phone_map()
	else:nav_path=[ORIGIN,SITE.road_link,TURN,SITE.entrance]
	if nav_path.size()<4:await finish();return
	if not await walk(nav_path[1],"walk from center along valley road to mapped hospital spur"):await finish();return
	check("hospital near loaded before reaching gravel bend",await wait_close(site,"Hospital"))
	check("same collision body after near transition",site.get_node("HospitalCollision").get_instance_id()==body_id)
	hud(false)
	clock(HOUR)
	await overview("hospital-village",Vector3(278.0,128.8,1451.0),Vector3(279,92,1512.0),49.5)
	await overview("hospital-district",Vector3(234,146,1462),Vector3(276.5,92,1515.2),53.0)
	await overview("hospital-aerial",Vector3(277,163,1472),Vector3(277,92,1513.0),50.0)
	await facade("hospital-front",Vector3(0,6.45,20.90),Vector3(0,1.64,4.70),36.5)
	await facade("hospital-facade",Vector3(9.35,7.32,19.50),Vector3(1.76,2.06,4.70),35.8)
	await facade("hospital-east",Vector3(-10.45,4.90,18.95),Vector3(-2.43,2.00,4.70),34.1)
	await facade("hospital-hero",Vector3(-4.78,3.48,14.24),Vector3(-1.86,1.84,4.70),56.9)
	await facade("hospital-sign",Vector3(-3.85,2.57,12.15),Vector3(.04,2.08,5.10),40.0)
	await facade("hospital-approach",Vector3(-13.60,6.45,18.70),Vector3(-3.47,2.12,4.70),32.8)
	await facade("hospital-court",Vector3(-5.40,6.27,16.71),Vector3(-1.47,1.48,4.70),46.9)
	await facade("hospital-wing",Vector3(5.79,3.13,13.79),Vector3(2.32,1.78,4.70),55.5)
	await facade("hospital-entry",Vector3(0,2.66,13.32),Vector3(0,1.90,4.95),47.0)
	await facade("hospital-valley",Vector3(0,3.13,14.05),Vector3(0,1.68,4.70),62.5)
	await facade("hospital-slope",Vector3(-9.3,4.5,16.4),Vector3(-2.76,2.06,4.70),39.0)
	await gaze("hospital-road",Vector3(0,1.9,3.0),true,false)
	if not await inside(-9.4,8.5,"walk west along surveyed approach toward the ramp"):await finish();return
	check("gravel on the hospital footpath",game._foot_surface(game.player.global_position)==&"gravel",game.player.global_position)
	await gaze("hospital-walk",Vector3(-1.55,1.95,4.1),true,false)
	await gaze("hospital-side",Vector3(-1.7,2.04,4.37),false,true)
	if not await inside(-5.75,8.5,"approach the roadside wayfinding board"):await finish();return
	await gaze("hospital-wayfinding",Vector3(-5.75,1.48,6.78))
	var court:=site.get_node_or_null("HospitalForecourt")
	check("forecourt paving, furniture collision and wayfinding on same streamed site",is_instance_valid(court) and court.has_node("LevelPaving") and court.has_node("VillageWayfinding") and court.has_node("ForecourtFurniture"))
	if not await walk(nav_path[2],"reach exact phone-map turn outside the rail ends"):await finish();return
	await gaze("hospital-player",Vector3(0,1.90,4.22),true,false)
	await gaze("hospital-player-clean",Vector3(0,1.82,4.10),false,false)
	await gaze("hospital-ramp",Vector3(0,1.93,4.0))
	if not await walk(nav_path[3],"turn north and reach phone route end at the ramp toe"):await finish();return
	entry_distance=walked_m
	check("73 m phone distance agrees with actual walk to ramp",absf(entry_distance-72.70)<.16,entry_distance)
	check("body physically at mapped ramp toe",game.player.global_position.distance_to(SITE.entrance)<.10 and not game.player.indoors,game.player.global_position)
	await gaze("hospital-ramp-hud",Vector3(0,1.86,4.2),true,false)
	if not await inside(0,6.80,"walk up the center of the hospital ramp"):await finish();return
	var at:Vector3=game.player.global_position
	check("actual player supported on the graded ramp",support_name(at)=="HospitalCollision" and at.y>92.07 and at.y<92.11,{"at":at,"support":support_name(at)})
	await gaze("hospital-porch",Vector3(0,1.8,4.10))
	if not await inside(0,4.30,"cross landing and open doors into the hospital"):await finish();return
	supported("public lobby floor, roof and indoor climate")
	await gaze("hospital-lobby",Vector3(0,1.46,.12))
	await gaze("hospital-lobby-hud",Vector3(0,1.48,.05),true,true)
	if not await inside(0,3.58,"move into the lobby"):await finish();return
	await gaze("hospital-reception",Vector3(-4.70,1.35,1.37))
	await gaze("hospital-waiting",Vector3(4.85,1.20,1.85))
	if not await inside(0,1.63,"cross lobby to the ward corridor"):await finish();return
	if not await inside(1.85,1.63,"align with ward opening"):await finish();return
	if not await inside(1.85,-.82,"walk through right opening into the ward"):await finish();return
	supported("actual ward entry, supported player, dry under roof")
	await gaze("hospital-beds",Vector3(4.87,1.23,-2.56))
	if not await inside(.66,-.82,"move to ward aisle end"):await finish();return
	if not await inside(.66,-.43,"turn beside the ward divider"):await finish();return
	await gaze("hospital-ward",Vector3(3.60,1.18,-2.72))
	await gaze("hospital-ward-hud",Vector3(3.60,1.18,-2.72),true,true)
	if not await inside(.66,-.82,"return to ward aisle"):await finish();return
	if not await inside(3.90,-.82,"walk between beds and partition"):await finish();return
	if not await inside(3.90,-.46,"stand across from the center bed"):await finish();return
	await gaze("hospital-bed",Vector3(3.90,1.10,-3.05))
	if not await inside(3.90,-.82,"move back to center aisle"):await finish();return
	if not await inside(6.33,-.82,"reach far side of ward"):await finish();return
	supported("ward remains traversable to its far end")
	await gaze("hospital-ward-reverse",Vector3(2.86,1.22,-2.46))
	if not await inside(1.85,-.82,"return to ward opening"):await finish();return
	if not await inside(1.85,1.63,"leave ward for lobby"):await finish();return
	if not await inside(-1.85,1.63,"cross lobby to examination room"):await finish();return
	if not await inside(-1.85,-.82,"walk through left opening into examination room"):await finish();return
	supported("examination room supported by the hospital body")
	await gaze("hospital-examination",Vector3(-4.92,1.26,-2.6))
	if not await inside(-.66,-.82,"walk to the examination room partition"):await finish();return
	if not await inside(-.66,-.48,"turn at partition to view examination room"):await finish();return
	await gaze("hospital-exam",Vector3(-4.24,1.19,-2.65))
	if not await inside(-.66,-.82,"back into examination aisle"):await finish();return
	if not await inside(-1.85,-.82,"return to examination opening"):await finish();return
	if not await inside(-1.85,1.63,"return through left opening"):await finish();return
	if not await inside(0,1.63,"center on lobby exit"):await finish();return
	await gaze("hospital-exit",Vector3(0,1.25,5.92))
	if not await walk(TURN,"walk out, down ramp and past the handrails"):await finish();return
	at=game.player.global_position
	check("outdoor climate and level terrain restore on exit",not game.player.indoors and game.player.is_on_floor() and absf(at.y-SITE.position.y)<.012,at)
	check("round-trip ramp floor error under one centimeter",ramp_samples>=90 and ramp_offset<.01 and wrong_support==0,{"samples":ramp_samples,"max_error_m":ramp_offset,"wrong_body_samples":wrong_support})
	for side in [-1,1]:
		if not await inside(2.39*side,8.50,"cross paved forecourt, wing "+str(side)):await finish();return
		if not await inside(2.39*side,6.50,"reach clear space beside bench, wing "+str(side)):await finish();return
		at=game.player.global_position
		check("level outdoor bench access, wing "+str(side),not game.player.indoors and absf(at.y-92.0)<.014 and game.player.is_on_floor(),at)
		if not await inside(2.39*side,8.50,"return from paved wing "+str(side)):await finish();return
	if not await walk(TURN,"return from benches to forecourt center"):await finish();return
	check("real player clears forecourt furniture and access rails",court_samples>400 and is_finite(court_clearance) and court_clearance>.10 and blocked_contacts==0,{"samples":court_samples,"minimum_horizontal_clearance_m":court_clearance,"nearest_at":narrowest_at,"wall_contacts":blocked_contacts})
	# Step back beyond the bend on normal terrain to fit the entire 16 m
	# frontage into the stock 65 degree first-person game camera.
	if not await inside(0,13.45,"step away along the entrance axis for full frontage"):await finish();return
	await gaze("hospital-first-person",Vector3(0,1.76,4.60))
	await gaze("hospital-full-hud",Vector3(0,1.57,4.37),true,false)
	if not await walk(TURN,"return to bend on foot"):await finish();return
	if not await walk(SITE.road_link,"walk along spur to valley road"):await finish();return
	if not await walk(ORIGIN,"return from hospital to central village street"):await finish();return
	# A 3.5 m spring arm facing north from this position can still be
	# inside the 44 m hysteresis band. Use the stock first-person camera.
	if not game.player.first_person: game.player.toggle_camera()
	await frames(54)
	check("distant hospital retains same collision after returning to village center",far_model(site,"Hospital") and site.get_node("HospitalCollision").get_instance_id()==body_id,{"eye_distance":game.camera.global_position.distance_to(site.global_position),"body_distance":game.player.global_position.distance_to(site.global_position)})
	if not await walk(OFFICE.road_link,"cross to the original east street"):await finish();return
	if not await walk(Vector3(298.8,92,1530),"reach original police approach"):await finish();return
	await sight(-PI/2,.040,true,false,"hospital-police","Stock game camera at the existing police reception.")
	if not await walk(Vector3(307.05,92,1530),"walk up through the existing public reception doors"):await finish();return
	at=game.player.global_position
	check("police reception retains collision and indoor flag",support_name(at)=="ReceptionCollision" and game.player.indoors and absf(at.y-92.24)<.012,at)
	if not await walk(OFFICE.road_link,"walk out of police reception"):await finish();return
	if not await walk(SCHOOL.road_link,"walk across road to west school lane"):await finish();return
	if not await walk(Vector3(261.0,92,1530),"reach the existing school entrance"):await finish();return
	await sight(PI/2,.074,true,false,"hospital-school","Stock game camera at the existing school.")
	if not await walk(Vector3(250.0,92,1530),"walk into the original school"):await finish();return
	at=game.player.global_position
	check("school retains walkability and indoor climate",support_name(at)=="SchoolCollision" and game.player.indoors and absf(at.y-92.14)<.012,at)
	if not await walk(SCHOOL.road_link,"walk through school door to west lane"):await finish();return
	if not await walk(ORIGIN,"finish at original village center"):await finish();return
	check("all three interiors reachable in one continuous walk without jumps",max_tick<.10 and game.player.jump_count==0 and off_floor_ticks==0 and not game.player.indoors,{"max_m_per_tick":max_tick,"walked_m":walked_m,"input_ticks":steps_count,"deceleration_ticks":turning_steps,"off_floor_ticks":off_floor_ticks,"min_y":min_height,"max_y":max_height,"jumps":game.player.jump_count})
	await frames(40)
	check("both existing close models return at village center",close_model(school,"School") and close_model(office,"Reception"))
	# Observer cuts solely to test LOD after the continuous walk.
	game.player.set_physics_process(false)
	game.player.global_position=Vector3(280.0,92.04,1584.0)
	game._update_rural_observers()
	await frames(50)
	check("all three far models visible, collision persistent",far_model(school,"School") and far_model(office,"Reception") and far_model(site,"Hospital") and site.get_node("HospitalCollision").get_instance_id()==body_id,game.player.global_position)
	game.player.global_position=SITE.road_link+Vector3.UP*.045
	game._update_rural_observers()
	await frames(40)
	check("hospital reloads close without rebuilding collision",await wait_close(site,"Hospital") and site.get_node("HospitalCollision").get_instance_id()==body_id)
	game.player.global_position=ORIGIN+Vector3.UP*.045
	game._update_rural_observers()
	await frames(40)
	check("all three restore correct center-of-village detail",await wait_close(school,"School") and await wait_close(office,"Reception") and far_model(site,"Hospital"))
	await finish()

func finish() -> void:
	var passed:=checks.all(func(item):return item.passed)
	var report:={"passed":passed,"checks":checks,"views":views,"route":route,"phone_path":nav_path,"stream":game.world_stream.diagnostics(),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"wall_seconds":float(Time.get_ticks_msec()-start)*.001,"scope":"OROM main.tscn in inspection mode. Initial central road spawn, clock, gaze, High preset, optional overview photo camera staged. Continuous ordinary KEY_W gameplay through real collisions. LOD-only observer cuts after walking. No physical Android performance claim."}
	var hashes:={}
	for name in ["assets/hospital/hospital_near.scn","assets/hospital/hospital_far.scn","assets/hospital/hospital_site.gd","assets/reception/reception_near.scn","assets/reception/reception_far.scn","assets/reception/reception_site.gd","assets/school/school_site.gd","game/main.tscn","game/main.gd","game/player.gd","game/rural_world.gd","game/chashmasor_town.gd","game/rural_layout.gd","game/hospital_approach.gd","game/hospital_forecourt.gd","game/school_approach.gd","game/phone_map.gd","game/phone_ui.gd"]:
		hashes[name]=FileAccess.get_sha256("res://"+name)
	report["sha256"]=hashes
	report["physical_android_device"]=false
	var file:=FileAccess.open(out.path_join("hospital-game.json"),FileAccess.WRITE)
	if file==null:
		printerr("Unable to write hospital-game.json")
		quit(2)
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	game.queue_free()
	await frames(10)
	print("OROM_HOSPITAL_VISIT_"+("OK" if passed else "FAIL")+" "+str(checks.size()))
	quit(0 if passed else 1)
