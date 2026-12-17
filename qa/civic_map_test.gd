extends "res://qa/school_map_test.gd"
## Exercise both Chashmasor destinations through the physical handset projection.
## Reuse the school's provider and contact helpers; only the terrain is omitted.

class GrazingHerd:
	extends Node
	var records := [{"state":"grazing","position":Vector3(380,79,1380)}]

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
	phone.save_directory = "user://civic-map-qa-" + str(Time.get_ticks_usec())
	stage.add_child(phone)
	phone.setup(body, Climate.new())
	await process_frame
	phone.toggle()
	phone._update_pose(0.5)
	phone.set_focus(true)
	phone.open_app("maps")
	await process_frame
	map = phone.ui._map
	map.selected.connect(func(id: String): selected.append(id))
	var school := map._school_target()
	var reception := map._civic_target("public_reception")
	check("two separate points in the live provider",not school.is_empty() and reception.get("id") == "chashmasor_public_reception" and reception.get("name") == "Милитсия" and reception.get("position") == Vector3(309,92,1530))
	if school.is_empty() or reception.is_empty():
		quit(1)
		return
	var shortcut := Map.RECEPTION_BUTTON.get_center()
	check("quick links avoid herd, school and zoom buttons",not Map.RECEPTION_BUTTON.intersects(Map.HERD_BUTTON) and not Map.RECEPTION_BUTTON.intersects(Map.SCHOOL_BUTTON) and Map.RECEPTION_BUTTON.end.x < 393)
	touch(4,shortcut,true)
	touch(4,shortcut,false,true)
	touch(3,shortcut,true)
	touch(6,shortcut+Vector2(20,0),true)
	touch(3,shortcut,false)
	touch(6,shortcut+Vector2(20,0),false)
	touch(3,shortcut,true)
	touch(3,shortcut+Vector2(30,0),false)
	check("cancellation, pinch and swipe never choose reception",selected.is_empty())
	tap(shortcut)
	check("one touch from shore frames both sites",selected == [reception.id] and map.destination == reception.id and not map.follow and map.center.is_equal_approx(Vector2(280,1530)) and is_equal_approx(map.zoom,3.5))
	var path := map._civic_path(reception)
	check("long route goes to spine, east lane, then the public ramp only",path.size() > 3 and path.front() == body.global_position and path[-3].is_equal_approx(Vector3(280,92,1530)) and path[-2] == Vector3(292,92,1530) and path.back().is_equal_approx(Vector3(301.08,92,1530)) and not path.has(reception.position))
	var west := map.world_to_map(Vector2(school.position.x,school.position.z))
	var east := map.world_to_map(Vector2(reception.position.x,reception.position.z))
	var label := map._civic_label(east,reception.name)
	var bounds := Rect2(Vector2.ZERO,map.size)
	check("both pins and reception label fit without covering each other",bounds.has_point(west) and bounds.has_point(east) and bounds.encloses(label) and not label.intersects(map._civic_label(west,school.name)) and not label.intersects(Map.RECEPTION_BUTTON))
	tap(Map.HERD_BUTTON.get_center())
	check("herd shortcut still activates the live pasture",map.destination == "meadow" and selected.size() == 2)
	tap(Map.SCHOOL_BUTTON.get_center())
	check("school shortcut returns to the shared village frame",map.destination == school.id and selected.size() == 3 and "Мактаб" in phone.ui._map_distance.text and map.center.is_equal_approx(Vector2(280,1530)))
	tap(map.world_to_map(Vector2(309,1506)))
	check("northeast home is still selectable",map.destination == "cha_home_02")
	tap(label.get_center())
	check("Tajik label is a separate touch target",map.destination == reception.id and "Милитсия" in phone.ui._map_distance.text)
	tap(map.world_to_map(Vector2(309,1554)))
	check("workshop remains selectable on the south side",map.destination == "chashmasor_service")
	tap(west)
	check("school pin selects the original west entrance",map.destination == school.id and map._school_path(school).back() == school.entrance)
	tap(east)
	check("east pin selects reception exactly once",map.destination == reception.id and selected.size() == 8)
	body.global_position = Vector3(292,92,1514)
	phone.ui._update_map()
	path = map._civic_path(reception)
	check("visitor on east lane goes straight to the turnoff",path == [body.global_position,reception.road_link,reception.entrance])
	check("distance and pedestrian direction refer to the ramp toe",phone.ui._map_distance.text == "Милитсия · 18 м\nЧашмасор · то пандус пиёда.")
	if DisplayServer.get_name() != "headless":
		for i in range(4):
			await process_frame
			await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
		var image := phone.screen_viewport.get_texture().get_image()
		check("rendered phone viewport saved",image.get_size() == Vector2i(480,1000) and image.save_png("res://build/civic-map.png") == OK)
	for x in [280.0,290.0,295.0,300.0,304.32]:
		body.global_position = Vector3(x,92,1530)
		phone.ui._update_map()
		check("no backtracking on approach at x="+str(x),map._civic_path(reception) == [body.global_position,reception.entrance])
	for z in [1506.0,1554.0]:
		body.global_position = Vector3(302,92,z)
		phone.ui._update_map()
		check("nearby frontage uses east lane at z="+str(z),map._civic_path(reception) == [body.global_position,Vector3(292,92,z),reception.road_link,reception.entrance])
	body.global_position = Vector3(308,92.24,1532)
	phone.ui._update_map()
	path = map._civic_path(reception)
	check("leaving the public hall uses the doorway and ramp",path.size() == 3 and path[1].is_equal_approx(Vector3(305.9,92.24,1530)) and path.back() == reception.entrance)
	body.global_position = Vector3(303,92,1531.4)
	phone.ui._update_map()
	path = map._civic_path(reception)
	check("a visitor beside the rail is not routed across it",path.size() == 4 and path[1].x < reception.entrance.x and path[1].z == body.global_position.z and path.back() == reception.entrance)
	body.global_position = reception.entrance
	phone.ui._update_map()
	check("arrival has no onward leg into building",map._civic_path(reception) == [reception.entrance] and "Милитсия · 0 м" in phone.ui._map_distance.text)
	phone.put_away()
	stage.queue_free()
	await process_frame
	await process_frame
	print("OROM_CIVIC_MAP ", checks-failures, "/",checks)
	quit(0 if failures == 0 else 1)
