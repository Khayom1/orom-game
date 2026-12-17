extends SceneTree
## Project touches through the in-game phone screen. The rural POI provider
## avoids requiring the entire streamed district in this focused UI test.

const Rural = preload("res://game/rural_layout.gd")
const Phone = preload("res://game/phone.gd")
const Player = preload("res://game/player.gd")
const Climate = preload("res://game/climate.gd")
const Map = preload("res://game/phone_map.gd")
var phone: Phone
var map: Map
var selected: Array[String] = []
var checks := 0
var failures := 0

class DistrictProvider:
	extends Node
	func map_points() -> Array[Dictionary]:
		return Rural.points()

func _initialize() -> void:
	run.call_deferred()

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed: failures += 1
	print("PASS " if passed else "FAIL ", label)

func touch(id: int, at: Vector2, pressed: bool, canceled := false) -> void:
	var contact := InputEventScreenTouch.new()
	contact.index = id
	contact.position = phone.focus_camera.unproject_position(phone.screen_to_global(map.global_position + at))
	contact.pressed = pressed
	contact.canceled = canceled
	phone.handle_input(contact)

func tap(at: Vector2) -> void:
	touch(3,at,true)
	touch(3,at,false)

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
	phone = Phone.new()
	phone.save_directory = "user://school-map-qa-" + str(Time.get_ticks_usec())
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
	check("projected phone uses school position from rural provider", school.get("position") == Vector3(251,92,1530))
	if school.is_empty():
		quit(1)
		return
	var shortcut := Map.SCHOOL_BUTTON.get_center()
	touch(5,shortcut,true)
	touch(5,shortcut,false,true)
	check("canceling the shortcut leaves current route unchanged",selected.is_empty())
	touch(6,shortcut,true)
	touch(8,shortcut+Vector2(25,0),true)
	touch(8,shortcut+Vector2(25,0),false)
	touch(6,shortcut,false)
	check("two fingers never activate the school shortcut",selected.is_empty())
	tap(shortcut)
	check("touching school from shore focuses Chashmasor and emits once",map.destination == "chashmasor_school" and selected == [map.destination] and not map.follow and map.center.distance_to(Vector2(280,1530))<0.01 and "Мактаб" in phone.ui._map_distance.text)
	var path := map._school_path(school)
	check("district route ends on road, west lane, and entrance",path.size() > 3 and path[0] == body.global_position and path[-3].is_equal_approx(Vector3(280,92,1530)) and path[-2] == school.road_link and path[-1] == school.entrance)
	body.global_position = Vector3(268,92,1542)
	phone.ui._update_map()
	var at := map.world_to_map(Vector2(251,1530))
	check("visible school marker avoids herd and map shortcut",Rect2(Vector2.ZERO,map.size).has_point(at) and not Map.HERD_BUTTON.has_point(at) and not Map.SCHOOL_BUTTON.has_point(at))
	tap(map.world_to_map(Vector2(251,1506)))
	check("neighbouring home remains selectable",map.destination == "cha_home_01")
	tap(at-Vector2(0,37))
	check("label tap selects the same school",map.destination==school.id)
	tap(map.world_to_map(Vector2(251,1506)))
	tap(at)
	check("tapping school on map switches back to entrance", map.destination == school.id and "Мактаб" in phone.ui._map_distance.text)
	check("distance refers to the doorstep, not building centre", "Мактаб · 16 м" in phone.ui._map_distance.text and "Чашмасор" in phone.ui._map_distance.text)
	path = map._school_path(school)
	check("west street does not backtrack to the valley",path.size() == 3 and path[1] == school.road_link and path.back() == school.entrance)
	if DisplayServer.get_name() != "headless":
		for i in range(4):
			await process_frame
			await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
		var image := phone.screen_viewport.get_texture().get_image()
		check("native phone image saved",image.save_png("res://build/school-map.png")==OK)
	body.global_position = Vector3(260,92,1530)
	phone.ui._update_map()
	path = map._school_path(school)
	check("on the footpath route goes directly to front step",path.size()==2 and path[0]==body.global_position and path[1]==school.entrance)
	body.global_position = Vector3(266,92,1530)
	phone.ui._update_map()
	check("near lane edge never backtracks",map._school_path(school).size()==2)
	phone.put_away()
	stage.queue_free()
	await process_frame
	await process_frame
	print("OROM_SCHOOL_MAP ", checks-failures, "/",checks)
	quit(0 if failures==0 else 1)
