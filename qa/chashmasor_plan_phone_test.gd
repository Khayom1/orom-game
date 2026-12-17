extends SceneTree
## Tests the actual in-game handset, with the real district provider.
const Rural = preload("res://game/rural_layout.gd")
const Plan = preload("res://game/chashmasor_plan_map.gd")
const Map = preload("res://game/phone_map.gd")
const Phone = preload("res://game/phone.gd")
const Player = preload("res://game/player.gd")
const Climate = preload("res://game/climate.gd")
var phone: Phone
var map: Map
var n := 0
var failures := 0

class DistrictProvider:
	extends Node
	func map_points() -> Array[Dictionary]:
		return Rural.points()

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool) -> void:
	n+=1
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",label)

func touch(at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index=3
	e.position=phone.focus_camera.unproject_position(phone.screen_to_global(map.global_position+at))
	e.pressed=pressed
	phone.handle_input(e)

func tap(at: Vector2) -> void:
	touch(at,true)
	touch(at,false)

func snapshot(folder: String, name: String) -> void:
	for i in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
	var image:=phone.screen_viewport.get_texture().get_image()
	check("native phone screenshot "+name,image!=null and not image.is_empty() and image.save_png(folder.path_join(name+".png"))==OK)

func run() -> void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var player:=Player.new()
	stage.add_child(player)
	player.enabled=false
	player.global_position=Vector3(280,92,1530)
	var district:=DistrictProvider.new()
	stage.add_child(district)
	district.add_to_group("orom_map_provider")
	phone=Phone.new()
	phone.save_directory="user://chashmasor-plan-qa-"+str(Time.get_ticks_usec())
	stage.add_child(phone)
	phone.setup(player,Climate.new())
	await process_frame
	phone.toggle()
	phone._update_pose(0.5)
	phone.set_focus(true)
	phone.open_app("maps")
	await process_frame
	map=phone.ui._map
	var plan:=Plan.new()
	var view:=Vector2(239,610)
	var initial_center:=map.center
	var initial_zoom:=map.zoom
	var gate_ids:=["cha_home_01","cha_home_02","cha_home_03","chashmasor_service"]
	var points:Dictionary={}
	for row in phone.map_points(): points[row.id]=row
	for id in gate_ids:
		var path:=map.planned_gate_route(points[id])
		var plot:=plan.plot_id(id)
		check(id+" route ends at real gate",
			path.size()>=2 and path[0]==player.global_position and path[-1]==plan.plot_node(plot,"gate") and path[-1]!=points[id].position)
		if path.size()>=2:
			check(id+" horizontal approach via site lane",path[-2]==plan.plot_node(plot,"lane"))
	var market_before:=map._civic_path(Rural.CHASHMASOR_BAZAAR)
	var initial_id:=map.destination
	tap(view)
	check("real handset opens the plan",map.plan_mode and map.destination==initial_id and not map.follow)
	check("plan is north-up (+z is up)",map.world_to_map(Vector2(280,1550)).y<map.world_to_map(Vector2(280,1500)).y)
	var anchor:=Vector2(261.3,1522.8)
	check("screen / world coordinates roundtrip",map.map_to_world(map.world_to_map(anchor)).is_equal_approx(anchor))
	check("current civic route unaffected underneath the plan",map._civic_path(Rural.CHASHMASOR_BAZAAR)==market_before)
	check("plan exposes reserves and at least four supporting sites",plan.parcels().size()>=2 and plan.supports().size()>=4)
	for lot in plan.parcels():
		check("no live point / route for "+lot.id,not points.has(lot.id))
		tap(map.world_to_map(lot.bounds.get_center()))
		check(lot.id+" labels a non-built reserve",map.plan_selection.get("id")==lot.id and map.plan_selection.get("status")=="reserved" and map.destination==initial_id and "Ҳоло бино нест." in phone.ui._map_distance.text)
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" and not args.is_empty():
		var folder:=ProjectSettings.globalize_path(args[0])
		DirAccess.make_dir_recursive_absolute(folder)
		await snapshot(folder,"chashmasor-reserve-selected")
		tap(map.world_to_map(Vector2(241,1570)))
		check("plan clears selected information on empty plan ground",map.plan_selection.is_empty())
		await snapshot(folder,"chashmasor-north-up-plan")
		var schools:=Rural.CHASHMASOR_SCHOOL.position as Vector3
		tap(map.world_to_map(Vector2(schools.x,schools.z)))
		check("plan displays live school status",map.plan_selection.get("id")=="chashmasor_school" and "мавҷуд" in phone.ui._map_distance.text)
		await snapshot(folder,"chashmasor-existing-school")
	tap(view)
	check("leaving review returns prior center, zoom and follow",not map.plan_mode and map.center==initial_center and is_equal_approx(initial_zoom,map.zoom) and map.follow)
	tap(Map.HOSPITAL_BUTTON.get_center())
	check("regular civic shortcuts still function",map.destination==Rural.CHASHMASOR_HOSPITAL.id and map._civic_path(Rural.CHASHMASOR_HOSPITAL)[-1]==Rural.CHASHMASOR_HOSPITAL.entrance)
	for option in [[88,"beach"],[242,"lodge0"],[388,"vehicle"]]:
		tap(view)
		check("enter plan before "+option[1],map.plan_mode)
		tap(Vector2(option[0],780))
		check("footer leaves plan and selects "+option[1],not map.plan_mode and map.destination==option[1])
	phone.put_away()
	stage.queue_free()
	await process_frame
	await process_frame
	print("OROM_TOWN_PLAN_PHONE ",n-failures,"/",n)
	quit(0 if failures==0 else 1)
