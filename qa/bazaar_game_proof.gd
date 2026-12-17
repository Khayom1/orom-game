extends "res://qa/hospital_game_proof.gd"
## Native Chashmasor acceptance. Inherits the existing main-scene harness for
## ordinary KEY_W movement, HUD, phone-screen projection and physical support.
##   godot --path . --audio-driver Dummy --resolution 1920x1080 --fixed-fps 60
##     --script res://qa/bazaar_game_proof.gd -- /fresh/output/folder
## Use --headless for a route-only pass; no 3D framebuffer or touch projection
## is claimed for that pass. BAZAAR_SHOTS filters native PNGs, not play tests.
const PhoneMap = preload("res://game/phone_map.gd")
var bazaar: Node3D
var town: Node3D
var market: Dictionary
var shop: Dictionary
var pharmacy: Dictionary
var market_ticks := 0
var contact_ticks := 0
var exposed_ticks := 0
var max_market_y := 0.0
var contacts: Dictionary = {}
var phone_paths: Dictionary = {}
var walks: Dictionary = {}
var budgets: Dictionary = {}

func wanted(title:String) -> bool:
	var requested:=OS.get_environment("BAZAAR_SHOTS")
	return native and (requested.is_empty() or title in requested.split(","))

func shot(title:String,note:String,handset:=false) -> void:
	if not wanted(title):return
	var cam:=root.get_camera_3d()
	var mode:int=game.process_mode
	game.process_mode=Node.PROCESS_MODE_DISABLED
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	for i in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check("native frame "+title,img!=null and not img.is_empty() and img.save_png(out.path_join(title+".png"))==OK)
	if handset:
		var panel:Image=game.products.phone.screen_viewport.get_texture().get_image()
		check("direct phone screen "+title,panel!=null and not panel.is_empty() and panel.save_png(out.path_join(title+"-map.png"))==OK)
	views.append({"file":title+".png","note":note,"camera":str(cam.get_path()),
		"eye":cam.global_position,"rotation":cam.global_rotation,"fov":cam.fov,
		"player":game.player.global_position,"first_person":game.player.first_person,
		"hud":game.controls.hud_visible,"indoors":game.player.indoors,
		"time":game.climate.conditions.hour,"weather":game.climate.conditions.description,
		"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"scale":root.scaling_3d_scale,"bazaar_near":bazaar.has_node("BazaarNear")})
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game.process_mode=mode

func record(previous:Vector3,advancing:bool)->Vector3:
	var now:=super.record(previous,advancing)
	var local:=bazaar.to_local(now)
	if absf(local.x)<11.0 and absf(local.z)<8.0:
		market_ticks+=1
		var y:float=game.rural_world.ground_height(now.x,now.z)
		max_market_y=maxf(max_market_y,absf(now.y-y))
	if game.player.in_water:exposed_ticks+=1
	for i in game.player.get_slide_collision_count():
		var collision:KinematicCollision3D=game.player.get_slide_collision(i)
		if absf(collision.get_normal().y)>.55:continue
		contact_ticks+=1
		var other:=collision.get_collider() as Node
		if other:
			var key:=str(other.get_path())
			if not contacts.has(key):contacts[key]=[0,now]
			contacts[key][0]+=1
	return now

func view(label:String,target:Vector3,with_hud:=false,first:=true) -> void:
	if not wanted(label):return
	var eye:Vector3=game.player.global_position+Vector3.UP*1.55
	var aim:=target-eye
	var pitch:=atan2(aim.y,Vector2(aim.x,aim.z).length())
	var person:="first-person" if first else "third-person"
	await sight(atan2(-aim.x,-aim.z),pitch,with_hud,first,label,"Stock "+person+" game camera with HUD "+("on." if with_hud else "off."))

func drone(label:String,eye:Vector3,target:Vector3,fov:float) -> void:
	if not wanted(label):return
	eye.y=maxf(eye.y,Layout.height(eye.x,eye.z)+1.45)
	await overview(label,eye,target,fov)

func feature(kind:String) -> Dictionary:
	for row in Layout.points():
		if row.get("kind","")==kind:return row
	return {}

func household_checks() -> void:
	var world:Node=game.rural_world
	var state:Dictionary=world.capture_state()
	var previous:=["cha_home_01","cha_home_02","cha_home_03"]
	var addressable:=true
	for i in town.doors.size():
		var address:Vector2i=world.door_address(town.doors[i])
		addressable=addressable and address==Vector2i(1,i) and world.door_at(address.x,address.y)==town.doors[i]
	check("all 10 settlement door addresses still resolve and serialize",town.doors.size()==10 and addressable and world.valid_state(state) and state.doors.chashmasor.size()==10,state.doors.chashmasor)
	check("three households and the existing tea-house service",town.homes.size()==3 and town.service_kind=="workshop" and town.community_seats.size()>=9,town.diagnostics())
	var space:=game.get_world_3d().direct_space_state
	for i in 4:
		var house:Node3D=town.buildings[i]
		var dst:=house.to_global(Vector3(-3.6,.02,-8.9))
		if i<3:
			var home:Dictionary=town.homes[i]
			dst=home.yard
			var marker:=false
			for point in Layout.points():
				if point.id==home.id:marker=point.position.distance_to(house.global_position)<.02
			check("household beds, seats, identity and map "+str(i+1),home.id==previous[i] and home.household=="cha_family_0"+str(i+1) and home.seats.size()>=4 and home.beds.size()==2 and marker,{"house":house.global_position,"yard":dst})
		var start_x:=ORIGIN.x
		# Sweep the standing stock capsule above the level ground, stopping
		# in the yard rather than forcing private doors open.
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=game.player.collision_shape.shape
		query.collision_mask=1
		var at:=Vector3(start_x,dst.y,dst.z)
		query.transform=Transform3D(Basis.IDENTITY,at+game.player.collision_shape.position+Vector3.UP*.04)
		query.motion=dst-at
		var fraction:=space.cast_motion(query)
		check("standing capsule to residential or service yard "+str(i+1),fraction.size()==2 and fraction[0]>.998 and space.intersect_shape(query,1).is_empty(),{"start":at,"end":dst,"fraction":fraction})

func audit_model(building:Node3D,title:String) -> void:
	var row:Dictionary={"near":{},"far":{}}
	for detail in ["Near","Far"]:
		var model:=building.get_node_or_null(title+detail)
		var triangles:=0
		var surfaces:=0
		if model:
			for n in model.find_children("*","MeshInstance3D",true,false):
				var mesh:Mesh=n.mesh
				if mesh==null:continue
				surfaces+=mesh.get_surface_count()
				for j in mesh.get_surface_count():
					if mesh.surface_get_primitive_type(j)!=Mesh.PRIMITIVE_TRIANGLES:continue
					var arrays:=mesh.surface_get_arrays(j)
					var indices:Variant=arrays[Mesh.ARRAY_INDEX]
					var points:int=indices.size() if indices!=null and indices.size()>0 else arrays[Mesh.ARRAY_VERTEX].size()
					triangles+=floori(points/3.0)
		row[detail.to_lower()]={"base_triangles":triangles,"surfaces":surfaces}
	row["shape_count"]=building.get_node(title+"Collision").get_child_count()
	budgets[title]=row
	check(title+" rendered geometry, LOD reduction and separate physics",row.near.base_triangles>row.far.base_triangles and row.far.base_triangles>0 and row.shape_count>0,row)

func map_clearance() -> void:
	# Independent, static clearance check for all pairwise entrance paths.
	# Lift a standing capsule above paving and low ramp surfaces. The stock
	# walk below separately verifies actual grade, footing and player height.
	var map:=PhoneMap.new()
	var sites:=[market,pharmacy,shop,SITE,OFFICE,SCHOOL]
	var starts:={"center":ORIGIN,"crossing":market.position}
	for place in sites:starts[place.kind]=place.entrance
	starts["medical_gap"]=Vector3(264.1,92,1491)
	starts["shop_side"]=Vector3(300.4,92,1492)
	starts["crosswalk"]=Vector3(280,92,1485.8)
	for home in town.homes:starts[str(home.id)+"_yard"]=home.yard
	starts["tea_yard"]=town.buildings[3].to_global(Vector3(-3.6,.02,-8.9))
	var space:=game.get_world_3d().direct_space_state
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=game.player.collision_shape.shape
	query.collision_mask=1
	var blocked:={}
	var legs:=0
	var pairs:=0
	for key in starts:
		map.player_position=starts[key]
		for dest in sites:
			if key==dest.kind:continue
			pairs+=1
			var path:=map._civic_path(dest)
			var pair:=str(key)+"->"+str(dest.kind)
			if path.size()<2 or path.back().distance_to(dest.entrance)>.07:
				blocked[pair]={"bad_route":path}
				continue
			for index in range(1,path.size()):
				var p:Vector3=path[index-1]
				var q:Vector3=path[index]
				p.y=92.265
				q.y=92.265
				query.transform=Transform3D(Basis.IDENTITY,p+game.player.collision_shape.position)
				query.motion=q-p
				legs+=1
				var fraction:=space.cast_motion(query)
				if fraction.size()!=2 or fraction[0]<.998 or not space.intersect_shape(query,1).is_empty():
					blocked[pair]={"from":p,"to":q,"fraction":fraction}
					break
	map.free()
	check("mapped routes clear fixed obstacles",blocked.is_empty() and pairs==84 and legs>=84,{"pairs":pairs,"legs":legs,"blocked":blocked})

func phone_open() -> Control:
	var phone:Node=game.products.phone
	phone.toggle()
	phone.set_focus(true)
	phone.open_app("maps")
	await frames(48)
	return phone.ui._map

func phone_choose(map:Control,target:Dictionary,label:String) -> Array:
	var phone:Node=game.products.phone
	var button:Rect2=PhoneMap.CIVIC_KINDS[target.kind].button
	await phone_tap(phone,map,button.get_center(),target.id,"phone shortcut "+label)
	var poi:Dictionary=map._civic_target(target.kind)
	var points:Array=map._civic_path(target)
	var distance:=0.0
	for j in range(1,points.size()):distance+=points[j-1].distance_to(points[j])
	var caption:String=phone.ui._map_distance.text
	check("live pin, waypoint and measured label "+label,not poi.is_empty() and poi.position==target.position and points.size()>=2 and points.front().distance_to(game.player.global_position)<.09 and points.back().distance_to(target.entrance)<.06 and str(target.name) in caption and (str(roundi(distance))+" м") in caption,{"route":points,"metres":distance,"caption":caption})
	phone_paths[label]={"points":points,"metres":distance,"caption":caption}
	return points

func all_pins() -> void:
	var map:Control=await phone_open()
	for target in [SCHOOL,OFFICE,SITE,pharmacy,shop,market]:
		var id:=str(target.kind)
		var path:=await phone_choose(map,target,"center-"+id)
		if target==market:nav_path=path
	# Switch to a different destination before every pin; a no-op does not pass.
	for target in [SCHOOL,OFFICE,SITE,pharmacy,shop,market]:
		var id:=str(target.kind)
		var p:Vector2=map.world_to_map(Vector2(target.position.x,target.position.z))
		await phone_tap(game.products.phone,map,p,target.id,"projected pin "+id)
	await shot("bazaar-phone","Real in-world phone at the town center with Бозорча selected.",true)
	game.products.phone.put_away()
	await frames(36)

func arrive(points:Array,label:String)->bool:
	var before:=walked_m
	var metres:=0.0
	for j in range(1,points.size()):
		metres+=points[j-1].distance_to(points[j])
		if not await walk(points[j],label+" leg "+str(j)):return false
	var distance:=walked_m-before
	walks[label]={"measured_m":distance,"path_m":metres}
	check("physical walk matches "+label,absf(distance-metres)<.25,walks[label])
	return true
func square_photos() -> void:
	hud(false)
	clock(HOUR)
	await drone("town-district",Vector3(235.0,153.5,1465.0),Vector3(278,92,1519),53.0)
	await drone("town-south",Vector3(281,139.2,1439),Vector3(279,92,1515),50.0)
	await drone("town-north",Vector3(311,148.5,1584),Vector3(278,92,1517.5),51)
	await drone("town-overhead",Vector3(279,177.7,1547.5),Vector3(279,92,1520),63.7)
	await drone("town-quarter",Vector3(246.4,125.8,1562),Vector3(278,92,1523),48)
	await drone("town-center",Vector3(262,115,1548),Vector3(280,92,1522),46.0)
	await drone("town-green",Vector3(298,109.8,1554),Vector3(280,92,1532),49.0)
	await drone("town-angle",Vector3(291.2,120.5,1541.8),Vector3(278,92,1512.35),56.5)
	await drone("town-workshop",Vector3(298.2,99.6,1548.3),Vector3(269,93.4,1527),51)
	await drone("town-shelter",Vector3(290.0,94.2,1546.4),Vector3(298.5,93.5,1541.25),39)
	await drone("town-loggia",Vector3(281.0,94.8,1544.7),Vector3(274.7,93.4,1541.0),42)
	await drone("town-fountain",Vector3(281.0,94.5,1544.1),Vector3(285.7,93.0,1540.4),47)
	await drone("town-promenade",Vector3(271.8,96.3,1546.8),Vector3(280,93.85,1528),44.5)
	await drone("bazaar-front",Vector3(280,96.7,1540.8),Vector3(280,94.05,1523),44.5)
	await drone("bazaar-terrace",Vector3(281.2,97.6,1537.8),Vector3(280,94.75,1523),46.2)
	await drone("bazaar-plaza",Vector3(282.5,94.25,1538.1),Vector3(280,94.6,1524),46.3)
	await drone("bazaar-symmetry",Vector3(280,95,1538.5),Vector3(280,94.65,1523.25),45.4)
	await drone("bazaar-hero",Vector3(280,95.45,1537.1),Vector3(280,94.46,1522.7),56.25)
	await drone("bazaar-canopy",Vector3(291.5,99.3,1537),Vector3(280,94.2,1522.9),42.3)
	await drone("bazaar-east",Vector3(297.8,95.5,1533.9),Vector3(282.8,94.4,1523.5),42.0)
	await drone("bazaar-sun",Vector3(272.5,96.2,1500.2),Vector3(280,94.2,1515.25),45.5)
	await drone("bazaar-west",Vector3(264.8,97.8,1536.9),Vector3(277.5,94.4,1522),44)
	await drone("bazaar-arcade",Vector3(278.65,94.12,1534.3),Vector3(280,94.25,1525),47)
	await drone("bazaar-crossing",Vector3(280.45,94.15,1545),Vector3(280,94.1,1523),37.5)
	await view("bazaar-player",market.position+Vector3(0,2.35,4.4),true,false)
	await view("bazaar-close",market.position+Vector3(0,2.35,4.4))

func market_visit() -> bool:
	var c:Vector3=market.position
	if not await arrive(nav_path,"town center to Бозорча"):return false
	if not await walk(c+Vector3(0,0,7.37),"arrival at the front stalls"):return false
	for side in [-1,1]:
		var label:="west" if side<0 else "east"
		if not await walk(c+Vector3(side*5.0,0,7.37),"approach the front "+label+" counters"):return false
		await view("bazaar-"+label+"-produce",c+Vector3(side*3.75,1.14,5.62))
		await view("bazaar-"+label+"-counter",c+Vector3(side*6.45,1.2,5.44))
		if not await walk(c+Vector3(0,0,7.37),"return from front "+label+" counters"):return false
	if not await walk(c+Vector3(0,0,4.75),"north entrance to covered market"):return false
	await view("bazaar-aisle",c+Vector3(0,1.63,-4.2))
	await view("bazaar-inner",c+Vector3(3.75,1.38,2.28))
	if not await walk(c,"walk to the center crossing"):return false
	await view("bazaar-street",c+Vector3(-7.9,1.53,0))
	await view("bazaar-gallery",c+Vector3(7.0,1.44,.18))
	await view("bazaar-gameplay",c+Vector3(7.35,1.42,.0),true,false)
	for side in [-1,1]:
		var label:="left" if side<0 else "right"
		if not await walk(c+Vector3(side*5.2,0,0),"cross-aisle at the "+label+" inner stalls"):return false
		await view("bazaar-"+label+"-wares",c+Vector3(side*3.85,1.22,2.51))
		await view("bazaar-"+label+"-craft",c+Vector3(side*6.59,1.23,-2.43))
		if not await walk(c+Vector3(side*11.15,0,0),"side gate "+label+" to town"):return false
		await view("bazaar-"+label+"-lane",c+Vector3(side*4.0,1.56,.0))
		if not await walk(c,label+" gate back through the arcade"):return false
	if not await walk(c+Vector3(0,0,-8.7),"south exit through the longitudinal aisle"):return false
	check("level, traversable N/S and E/W market routes",market_ticks>900 and max_market_y<.024 and contact_ticks==0,{"ticks":market_ticks,"max_floor_error_m":max_market_y,"contacts":contacts})
	return true

func storefront(target:Dictionary) -> bool:
	var key:=str(target.kind)
	var c:Vector3=target.position
	var turn:Vector3=target.approach_turn
	var model:Node3D=game.rural_world.get(key)
	var title:="Grocery" if key=="shop" else "Pharmacy"
	check(key+" close LOD by the shopping street",await wait_close(model,title))
	audit_model(model,title)
	if not await walk(turn,"reach "+key+" from the south street"):return false
	clock(HOUR)
	hud(false)
	await drone(key+"-facade",Vector3(c.x-3.75,94.45,1479.4),c+Vector3(.0,1.88,-2.55),43)
	await drone(key+"-front",Vector3(c.x+3.4,95.57,1479.7),c+Vector3(.0,1.86,-2.74),39.8)
	await view(key+"-outside",c+Vector3(0,1.92,-3))
	await view(key+"-outside-hud",c+Vector3(0,1.94,-2.9),true,false)
	if not await walk(target.entrance,key+" mapped entrance"):return false
	if not await walk(Vector3(c.x,c.y,1489.21),key+" cross threshold"):return false
	await view(key+"-inside",c+Vector3(0,1.38,1.95))
	await view(key+"-side",c+Vector3(2.95,1.27,1.33))
	await view(key+"-shelves",c+Vector3(-2.95,1.30,1.25))
	if not await walk(c,key+" interior middle aisle"):return false
	var at:Vector3=game.player.global_position
	check(key+" physically entered, on floor under roof",game.player.indoors and game.player.is_on_floor() and not game.player.in_water and support_name(at)==title+"Collision" and absf(at.y-game.rural_world.ground_height(at.x,at.z))<.015,{"feet":at,"support":support_name(at),"indoors":game.player.indoors})
	await view(key+"-stock",c+Vector3(0,1.4,2.68))
	if not await walk(turn,key+" back to south street"):return false
	check(key+" outdoor after egress",not game.player.indoors and game.player.is_on_floor(),game.player.global_position)
	if not await walk(target.road_link,"return to junction from "+key):return false
	return true

func visit_south() -> bool:
	if not await walk(SITE.road_link,"market to the new commercial street"):return false
	clock(HOUR)
	hud(false)
	await drone("town-parking",Vector3(318.2,102.4,1479.4),Vector3(306,92,1491),42.5)
	await drone("town-shops",Vector3(282,105.9,1459),Vector3(276,92.95,1491.85),48.4)
	await drone("town-medical",Vector3(270.3,98.1,1472),Vector3(263.42,93.84,1489.25),44.5)
	await drone("town-commercial",Vector3(305,101.7,1469.5),Vector3(276,94,1489),40.5)
	await drone("town-lanes",Vector3(288.1,100.6,1480.4),Vector3(280,93,1518),48)
	if not await storefront(shop):return false
	if not await storefront(pharmacy):return false
	if not await walk(TURN,"pharmacy to the existing hospital forecourt"):return false
	if not await walk(SITE.entrance,"old hospital ramp"):return false
	if not await inside(0,3.70,"hospital lobby still accessible"):return false
	supported("existing reception and ramp")
	await gaze("town-hospital",Vector3(0,1.42,.12))
	if not await walk(TURN,"return from hospital lobby"):return false
	if not await walk(SITE.entrance,"reference journey starts at mapped hospital entrance"):return false
	var return_path:Array=[SITE.entrance,TURN,SITE.road_link,market.entrance]
	if native:
		var map:=await phone_open()
		return_path=await phone_choose(map,market,"hospital-to-bazaar")
		await shot("town-route","Projected native touch: hospital entrance to the bazaar.",true)
		game.products.phone.put_away()
		await frames(36)
	if not await arrive(return_path,"hospital to Бозорча"):return false
	if not await walk(ORIGIN,"finish market round trip"):return false
	check("steady ramp support retained",ramp_samples>=90 and ramp_offset<.01 and wrong_support==0,{"samples":ramp_samples,"max_error_m":ramp_offset,"wrong_body_samples":wrong_support})
	return true

func civic_walk() -> bool:
	if not await walk(OFFICE.road_link,"east street from the market"):return false
	if not await walk(Vector3(298.8,92,1530),"police forecourt"):return false
	await view("town-police",OFFICE.position+Vector3(0,1.86,0),true,false)
	if not await walk(Vector3(307.05,92,1530),"existing public reception doors"):return false
	var at:Vector3=game.player.global_position
	check("police reception still supported",support_name(at)=="ReceptionCollision" and game.player.indoors and absf(at.y-92.24)<.012,at)
	if not await walk(OFFICE.road_link,"walk out of police reception"):return false
	if not await walk(SCHOOL.road_link,"east to west across civic square"):return false
	if not await walk(Vector3(261,92,1530),"school forecourt"):return false
	await view("town-school",SCHOOL.position+Vector3(0,1.94,0),true,false)
	if not await walk(Vector3(250,92,1530),"original classroom"):return false
	at=game.player.global_position
	check("school still supported",support_name(at)=="SchoolCollision" and game.player.indoors and absf(at.y-92.14)<.012,at)
	if not await walk(SCHOOL.road_link,"walk through school door to west lane"):return false
	if not await walk(ORIGIN,"return to the civic plaza"):return false
	if not await walk(Vector3(280,92,1538.5),"promenade to the garden"):return false
	clock(HOUR)
	await view("town-player",market.position+Vector3(0,2.6,4.25),true,false)
	await view("town-first-person",market.position+Vector3(0,2.75,4.25))
	await view("town-fountain-player",Vector3(285.7,93.04,1540.4))
	await view("town-loggia-player",Vector3(274.7,93.34,1541))
	if not await walk(Vector3(280,92,1550.40),"north to residential crossing"):return false
	await view("town-residential",Vector3(251,93.5,1552))
	if not await walk(ORIGIN,"finish on the original town center axis"):return false
	return true
func _run() -> void:
	start=Time.get_ticks_msec()
	var args:=OS.get_cmdline_user_args()
	out=ProjectSettings.globalize_path(args[0] if args.size()>0 else "user://bazaar-proof")
	if DirAccess.make_dir_recursive_absolute(out)!=OK:
		printerr("Cannot create the requested QA output folder.")
		quit(2)
		return
	native=DisplayServer.get_name()!="headless"
	root.size=Vector2i(1920,1080) if not OS.get_environment("BAZAAR_720") else Vector2i(1280,720)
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
	var until:=Time.get_ticks_msec()+185000
	var trail:=Time.get_ticks_msec()
	while Time.get_ticks_msec()<until:
		var state:Dictionary=game.world_stream.diagnostics()
		if Time.get_ticks_msec()-trail>7000:
			print("stream warmup ",[state.resident_cells,state.queued_cells,state.backdrop_ready,game.rural_world.sites.keys(),game.rural_world._decor.size()])
			trail=Time.get_ticks_msec()
		if game.world_stream.is_area_ready(ORIGIN,59.0) and bool(state.backdrop_ready) and game.rural_world.sites.has("chashmasor") and is_instance_valid(game.rural_world.school) and is_instance_valid(game.rural_world.public_reception) and is_instance_valid(game.rural_world.hospital):
			ready=true
			break
		await process_frame
	check("terrain, horizon, school, public reception and hospital ready",ready)
	if not ready:await finish();return
	town=game.rural_world.sites.chashmasor
	school=game.rural_world.school
	office=game.rural_world.public_reception
	site=game.rural_world.hospital
	body_id=site.get_node("HospitalCollision").get_instance_id()
	court_body=site.get_node_or_null("HospitalForecourt/ForecourtFurniture") as StaticBody3D
	game.player.enabled=true
	game.player.set_physics_process(true)
	await frames(72)
	check("grounded on central square",game.player.is_on_floor() and not game.player.indoors,game.player.global_position)
	household_checks()
	check("school and police originals retained",school.global_position.is_equal_approx(SCHOOL.position) and office.global_position.is_equal_approx(OFFICE.position) and await wait_close(school,"School") and await wait_close(office,"Reception"))
	check("hospital far shell and persistent body at the town center",site.global_position.is_equal_approx(SITE.position) and far_model(site,"Hospital"))
	market=feature("bazaar")
	shop=feature("shop")
	pharmacy=feature("pharmacy")
	bazaar=game.rural_world.get("bazaar") as Node3D
	check("live district exposes all three new public sites",not market.is_empty() and not shop.is_empty() and not pharmacy.is_empty() and is_instance_valid(bazaar) and is_instance_valid(game.rural_world.get("shop")) and is_instance_valid(game.rural_world.get("pharmacy")))
	if not checks.back().passed:await finish();return
	check("one market in the same live settlement",bazaar.global_position.is_equal_approx(market.position) and bazaar.global_basis.z.is_equal_approx(Vector3.BACK) and bazaar.get_parent()==town and town.find_children("ChashmasorBazaar*","",false,false).size()==1 and await wait_close(bazaar,"Bazaar"),{"position":bazaar.global_position,"front":bazaar.global_basis.z})
	var basket:=bazaar.get_node("BazaarCollision").get_instance_id()
	audit_model(bazaar,"Bazaar")
	check("bazaar roof keeps both pedestrian gateways covered but crossing open",game.rural_world.under_roof(market.position+Vector3(0,1,4.4)) and game.rural_world.under_roof(market.position+Vector3(0,1,-4.4)) and not game.rural_world.under_roof(market.position+Vector3(0,1,0)))
	for target in [shop,pharmacy]:
		var node:Node3D=game.rural_world.get(target.kind)
		check("installed "+target.kind+" at surveyed coordinates",node.get_parent()==town and node.global_position.is_equal_approx(target.position) and node.global_basis.z.is_equal_approx(Vector3.FORWARD),{"node":node.get_path(),"at":node.global_position})
	hud(false)
	clock(HOUR)
	map_clearance()
	if native:await all_pins()
	else:nav_path=[ORIGIN,market.entrance]
	await square_photos()
	if not await market_visit():await finish();return
	if not await visit_south():await finish();return
	if not await civic_walk():await finish();return
	check("six public sites in one uninterrupted walk without jump, wall, water or floor loss",max_tick<.1 and game.player.jump_count==0 and off_floor_ticks==0 and exposed_ticks==0 and contact_ticks==0 and not game.player.indoors,{"max_m_per_tick":max_tick,"walked_m":walked_m,"input_ticks":steps_count,"deceleration_ticks":turning_steps,"off_floor_ticks":off_floor_ticks,"min_y":min_height,"max_y":max_height,"jumps":game.player.jump_count,"wall_contacts":contacts,"water":exposed_ticks})
	if not game.player.first_person:game.player.toggle_camera()
	await frames(50)
	check("physical market survived round trip",close_model(bazaar,"Bazaar") and bazaar.get_node("BazaarCollision").get_instance_id()==basket and site.get_node("HospitalCollision").get_instance_id()==body_id)
	# Only now do the two LOD-only observer cuts, never while walking.
	game.player.set_physics_process(false)
	game.player.global_position=Vector3(280.0,92.04,1584.0)
	game._update_rural_observers()
	await frames(72)
	check("bazaar, hospital, school, police all use their far shells and persistent bodies",far_model(bazaar,"Bazaar") and bazaar.get_node("BazaarCollision").get_instance_id()==basket and far_model(school,"School") and far_model(office,"Reception") and far_model(site,"Hospital"),game.player.global_position)
	check("storefronts release their near models",far_model(game.rural_world.shop,"Grocery") and far_model(game.rural_world.pharmacy,"Pharmacy"))
	game.player.global_position=ORIGIN+Vector3.UP*.045
	game._update_rural_observers()
	await frames(45)
	check("market and civic sites stream back, no physical rebuild",await wait_close(bazaar,"Bazaar") and bazaar.get_node("BazaarCollision").get_instance_id()==basket and await wait_close(school,"School") and await wait_close(office,"Reception") and far_model(site,"Hospital"))
	await finish()

func finish() -> void:
	var passed:=checks.all(func(item):return item.passed)
	var report:={"passed":passed,"checks":checks,"views":views,"route":route,"budgets":budgets,
		"phone_paths":phone_paths,"walks":walks,"walked_m":walked_m,
		"contact_ticks":contact_ticks,"contact_labels":contacts,"airborne_ticks":off_floor_ticks,
		"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(),"native":native,"physical_android_device":false,
		"wall_seconds":float(Time.get_ticks_msec()-start)*.001,
		"scope":"OROM main.tscn inspection mode; spawn, daylight, gaze, High preset and some flyover cameras staged. Movement uses stock player controls with physics. Final observer cuts test LOD. No claim about actual handset frame rate."}
	var file:=FileAccess.open(out.path_join("bazaar-game.json"),FileAccess.WRITE)
	if file==null:
		printerr("Unable to write bazaar-game.json")
		quit(2)
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	game.queue_free()
	await frames(10)
	print("OROM_BAZAAR_VISIT_"+("OK" if passed else "FAIL")+" "+str(checks.size()))
	quit(0 if passed else 1)

