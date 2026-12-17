extends "res://qa/civic_map_test.gd"
## Use the real handset transform, touch controller and published village
## points. These are map tests, not a replacement for world physics tests.

func _from(at: Vector3, hospital: Dictionary) -> Array[Vector3]:
	phone.player.global_position = at
	phone.ui._update_map()
	return map._civic_path(hospital)

func _pan(start: Vector2, finish: Vector2) -> void:
	touch(6,start,true)
	var motion := InputEventScreenDrag.new()
	motion.index = 6
	motion.position = phone.focus_camera.unproject_position(phone.screen_to_global(map.global_position+finish))
	phone.handle_input(motion)
	touch(6,finish,false)

func _mouse(at: Vector2) -> void:
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = phone.focus_camera.unproject_position(phone.screen_to_global(map.global_position+at))
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		phone.handle_input(click)

func run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var body := Player.new()
	stage.add_child(body)
	body.enabled = false
	body.global_position = Vector3(5,1,24)
	var district := DistrictProvider.new()
	stage.add_child(district)
	district.add_to_group("orom_map_provider")
	var herd := GrazingHerd.new()
	stage.add_child(herd)
	herd.add_to_group("orom_fauna_manager")
	phone = Phone.new()
	phone.save_directory = "user://hospital-map-qa-" + str(Time.get_ticks_usec())
	stage.add_child(phone)
	phone.setup(body,Climate.new())
	await process_frame
	phone.toggle()
	phone._update_pose(0.5)
	phone.set_focus(true)
	phone.open_app("maps")
	await process_frame
	map = phone.ui._map
	map.selected.connect(func(id: String): selected.append(id))
	var hospital := map._civic_target("hospital")
	var school := map._school_target()
	var reception := map._civic_target("public_reception")
	var civic_ids := []
	for point in map.points:
		if point.get("kind") in Map.CIVIC_KINDS:
			civic_ids.append(point.id)
	check("one hospital and both distinct original points",civic_ids.size() == Map.CIVIC_KINDS.size() and civic_ids.count("chashmasor_hospital") == 1 and civic_ids.count("chashmasor_school") == 1 and civic_ids.count("chashmasor_public_reception") == 1)
	if hospital.is_empty() or school.is_empty() or reception.is_empty():
		quit(1)
		return
	check("marker references the live hospital",hospital.name == "Беморхона" and hospital.position == Vector3(255,92,1491.5))
	var button := Map.HOSPITAL_BUTTON
	var shortcut := button.get_center()
	check("shortcut avoids other shortcuts and zoom controls",not button.intersects(Map.HERD_BUTTON) and not button.intersects(Map.SCHOOL_BUTTON) and not button.intersects(Map.RECEPTION_BUTTON) and button.end.x < 393 and button.size.y >= 48)
	check("Tajik name fits beside the heart",map._font.get_string_size(hospital.name,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x <= button.size.x-48)
	touch(4,shortcut,true)
	touch(4,shortcut,false,true)
	touch(3,shortcut,true)
	touch(6,shortcut+Vector2(20,0),true)
	touch(3,shortcut,false)
	touch(6,shortcut+Vector2(20,0),false)
	touch(3,shortcut,true)
	touch(3,shortcut+Vector2(30,0),false)
	check("cancel, multitouch and swipe leave route alone",selected.is_empty() and map.destination.is_empty())
	tap(shortcut)
	check("one projected tap from shore frames Chashmasor once",selected == [hospital.id] and map.destination == hospital.id and not map.follow and map.center == Vector2(280,1530) and is_equal_approx(map.zoom,3.5))
	var link: Vector3 = hospital.road_link
	var bend: Vector3 = hospital.approach_turn
	var toe: Vector3 = hospital.entrance
	var door: Vector3 = hospital.doorway
	var route := map._civic_path(hospital)
	check("long route uses the real valley road and rail-safe turn",route.size() > 5 and route.front() == body.global_position and route.has(Vector3(280,92,1482)) and route[-3] == link and route[-2] == bend and route.back() == toe and not route.has(hospital.position))
	_pan(Vector2(240,334),Vector2(268,334))
	check("panning does not append to the cached graph",map.center.distance_to(Vector2(272,1530)) < 0.01 and map._civic_path(hospital) == route and map._route_points.is_read_only() and map._route_points.back() == link)
	_pan(Vector2(268,334),Vector2(240,334))
	var pin := map.world_to_map(Vector2(hospital.position.x,hospital.position.z))
	var label := map._civic_label(pin,hospital.name)
	var bounds := Rect2(Vector2.ZERO,map.size)
	check("pin and title clear the fixed controls and road",bounds.encloses(label) and bounds.has_point(pin) and label.position.y > button.end.y and pin.y > button.end.y+20 and label.end.x < pin.x-20)
	for neighbour in [school,reception]:
		var p := map.world_to_map(Vector2(neighbour.position.x,neighbour.position.z))
		check("hospital keeps " + neighbour.name + " accessible",bounds.has_point(p) and not label.intersects(map._civic_label(p,neighbour.name)) and p.distance_to(pin) > 40)
		tap(p)
		check(neighbour.name + " retains the original tap",map.destination == neighbour.id)
	tap(label.get_center())
	check("Tajik hospital caption selects its own site",map.destination == hospital.id and selected.size() == 4)
	tap(map.world_to_map(Vector2(251,1506)))
	check("northwest home can still be tapped",map.destination == "cha_home_01")
	tap(pin)
	check("hospital pin selects exactly once",map.destination == hospital.id and selected.size() == 6)
	tap(Map.HERD_BUTTON.get_center())
	check("herd shortcut still reaches the live herd",map.destination == "meadow")
	tap(shortcut)
	var village := Vector3(280,92,1530)
	check("village route runs up the spine then turns onto ramp",_from(village,hospital) == [village,link,bend,toe])
	check("distance follows the footway to the toe, not the diagonal",phone.ui._map_distance.text == "Беморхона · 73 м\nЧашмасор · то пандус пиёда.")
	if DisplayServer.get_name() != "headless":
		for i in range(4):
			await process_frame
			await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
		var image := phone.screen_viewport.get_texture().get_image()
		check("real 480x1000 phone render saved",image.get_size() == Vector2i(480,1000) and image.save_png("res://build/hospital-map.png") == OK)
	var plus := Vector2(425,54)
	var minus := Vector2(425,125)
	touch(1,plus,true)
	touch(1,plus,false,true)
	touch(1,plus,true)
	touch(2,minus,true)
	touch(2,minus,false)
	touch(1,plus,false)
	check("canceled and two-finger overlay contacts do not zoom",is_equal_approx(map.zoom,3.5))
	tap(plus)
	var enlarged := map.world_to_map(Vector2(hospital.position.x,hospital.position.z))
	check("touch zoom keeps hospital and its turn clear of controls",is_equal_approx(map.zoom,4.55) and enlarged.y > button.end.y+20 and map.world_to_map(Vector2(bend.x,bend.z)).y > button.end.y and map.destination == hospital.id)
	tap(minus)
	check("touch zoom out restores the village frame",is_equal_approx(map.zoom,3.5) and map.center.distance_to(Vector2(280,1530)) < 0.01)
	_mouse(plus)
	check("mouse zoom still fires once",is_equal_approx(map.zoom,4.55))
	tap(Vector2(75,610))
	check("overview touch retains the hospital destination",is_equal_approx(map.zoom,0.30) and map.center == Vector2(0,1000) and map.destination == hospital.id)
	tap(Vector2(425,610))
	check("follow touch returns to player",map.follow and map.center == Vector2(280,1530))
	tap(shortcut)
	check("from school, use the bazaar aisle instead of hitting the pharmacy",_from(school.entrance,hospital) == [school.entrance,village,link,bend,toe])
	check("from public reception, use the village spine",_from(reception.entrance,hospital) == [reception.entrance,village,link,bend,toe])
	route = _from(Vector3(251,92.14,1530),hospital)
	check("school hall to hospital leaves by the porch",route[1] == Vector3(255,92.14,1530) and route[2] == school.entrance and route.back() == toe)
	route = _from(Vector3(308,92.24,1532),hospital)
	check("public hall to hospital leaves by its ramp",route[1].is_equal_approx(Vector3(305.9,92.24,1530)) and route[2] == reception.entrance and route.back() == toe)
	for x in [280.0,268.0,256.0]:
		var on_path := Vector3(x,92,1483)
		check("no backtracking along the approach x="+str(x),_from(on_path,hospital) == [on_path,bend,toe])
	var beside := Vector3(257,92,1485)
	check("approach beside rail clears it before turning",_from(beside,hospital) == [beside,Vector3(257,92,1483),bend,toe])
	for at in [bend, Vector3(255,92.08,1484.6), door]:
		check("on ramp or at bend, walk directly to toe "+str(at),_from(at,hospital) == [at,toe])
	for side in [-1.0,1.0]:
		var room := Vector3(255+side*1.85,92.18,1493)
		route = _from(room,hospital)
		check("leaving room uses its opening and portal "+str(side),route.size() >= 5 and is_equal_approx(route[1].x,room.x) and route[-2] == door and route.back() == toe)
	check("no extra leg through the marker on arrival",_from(toe,hospital) == [toe] and "Беморхона · 0 м" in phone.ui._map_distance.text)
	phone.put_away()
	stage.queue_free()
	await process_frame
	await process_frame
	print("OROM_HOSPITAL_MAP ",checks-failures,"/",checks)
	quit(0 if failures == 0 else 1)
