extends "res://qa/hospital_map_test.gd"
## Native Maps test: real phone projection, district POIs and measured
## walking directions. The full-world walk/sweep test checks 3D collision.
const MARKET := Rural.CHASHMASOR_BAZAAR
const SHOP := Rural.CHASHMASOR_SHOP
const PHARMACY := Rural.CHASHMASOR_PHARMACY
const CLINIC := Rural.CHASHMASOR_HOSPITAL
const HUB: Vector3 = MARKET.road_link
const SOUTH: Vector3 = CLINIC.road_link
const PLACES := [MARKET,SHOP,PHARMACY,CLINIC,Rural.CHASHMASOR_SCHOOL,Rural.CHASHMASOR_PUBLIC_RECEPTION]
const Anchors = preload("res://game/rural_anchors.gd")

func _route_matches(route: Array[Vector3], start: Vector3, goal: Dictionary) -> bool:
	if route.is_empty() or route.front() != start or route.back() != goal.entrance:
		return false
	var total := 0.0
	for i in range(1,route.size()):
		var leg := route[i-1].distance_to(route[i])
		if leg < 0.001: return false
		total += leg
	return phone.ui._map_distance.text.begins_with("%s · %.0f м\nЧашмасор · " % [goal.name,total])

func _capture(title: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	var image := phone.screen_viewport.get_texture().get_image()
	check("native handset 480×1000: "+title,image.get_size() == Vector2i(480,1000) and image.save_png("res://build/"+title+".png") == OK)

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
	phone.save_directory = "user://town-map-qa-" + str(Time.get_ticks_usec())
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
	var bounds := Rect2(Vector2.ZERO,map.size)
	var blocked: Array[Rect2] = [Map.HERD_BUTTON]
	for button in map._overlay_buttons:
		blocked.append(Rect2(button.global_position-map.global_position,button.size))
	var pins: Array[Vector2] = []
	var labels: Array[Rect2] = []
	for site in PLACES:
		var point := map._civic_target(site.kind)
		var count := 0
		for place in map.points:
			if place.id == site.id: count += 1
		check("one live point: "+site.name,count == 1 and point == site)
		if point.is_empty():
			quit(1)
			return
		var button: Rect2 = Map.CIVIC_KINDS[site.kind].button
		var clean := button.size.y >= 48 and bounds.encloses(button)
		for other in blocked: clean = clean and not button.intersects(other)
		blocked.append(button)
		var font_size := 19 if button.size.x < 160 else 21
		var width := map._font.get_string_size(site.name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		check("touch area and untruncated text: "+site.name,clean and width <= button.size.x-47)
		var at := button.get_center()
		selected.clear()
		touch(4,at,true)
		touch(4,at,false,true)
		touch(2,at,true)
		touch(3,at+Vector2(20,0),true)
		touch(3,at+Vector2(20,0),false)
		touch(2,at,false)
		touch(3,at,true)
		touch(3,at+Vector2(35,0),false)
		check("cancel, multitouch and swipe suppressed: "+site.name,selected.is_empty())
		tap(at)
		check("one tap from shore: "+site.name,selected == [site.id] and map.destination == site.id and map.center == Vector2(HUB.x,HUB.z) and not map.follow and is_equal_approx(map.zoom,Map.CIVIC_ZOOM))
		var route := map._civic_path(site)
		check("long route uses valley and measured entry: "+site.name,route.has(Vector3(280,92,1482)) and _route_matches(route,body.global_position,site))
		var pin := map.world_to_map(Vector2(site.position.x,site.position.z))
		var label := map._civic_label(pin,site.name)
		pins.append(pin)
		labels.append(label)
	for i in PLACES.size():
		var site: Dictionary = PLACES[i]
		var pin := Rect2(pins[i]-Vector2(19,19),Vector2(38,38))
		var visible := bounds.encloses(pin) and bounds.encloses(labels[i])
		for control in blocked:
			visible = visible and not control.intersects(pin) and not control.intersects(labels[i])
		for j in PLACES.size():
			visible = visible and not pin.intersects(labels[j])
			if i != j: visible = visible and not labels[i].intersects(labels[j]) and pins[i].distance_to(pins[j]) > 38
		check("pin and label clear all other targets: "+site.name,visible)
		selected.clear()
		tap(pins[i])
		tap(labels[i].get_center())
		check("independent projected pin and caption taps: "+site.name,selected == [site.id,site.id])
		for source in PLACES:
			var route := _from(source.entrance,site)
			check(source.name+" → "+site.name+" distance and arrival",_route_matches(route,source.entrance,site) and (site.id != source.id or route.size() == 1))
	tap(Map.HERD_BUTTON.get_center())
	check("herd still available",map.destination == "meadow")
	for site in [MARKET,PHARMACY,SHOP]:
		var button: Rect2 = Map.CIVIC_KINDS[site.kind].button
		tap(button.get_center())
		var via := _from(HUB,site)
		var expected: Array = [HUB,site.entrance] if site == MARKET else [HUB,SOUTH,site.approach_turn,site.entrance]
		var metres := {"bazaar":2,"pharmacy":62,"shop":67}
		check(site.name+" surveyed route from the town centre",via == expected and phone.ui._map_distance.text == "%s · %d м\nЧашмасор · то даромад пиёда." % [site.name,metres[site.kind]])
		await _capture("town-map-"+site.kind)
		tap(Vector2(425,54))
		var pin := map.world_to_map(Vector2(site.position.x,site.position.z))
		check("zoom preserves active target: "+site.name,map.destination == site.id and is_equal_approx(map.zoom,4.55) and pin.y > Map.HOSPITAL_BUTTON.end.y+20)
		tap(Vector2(425,125))
		check("zoom out restores town centre: "+site.name,map.center.distance_to(Vector2(HUB.x,HUB.z)) < 0.01)
		for source in [SHOP,PHARMACY]:
			var route := _from(source.position,site)
			check("leave "+source.name+" by doorway toward "+site.name,route[1] == source.doorway and route[2] == source.entrance and route.back() == site.entrance)
		for x in [264.1,300.4]:
			var at := Vector3(x,92,1491)
			var route := _from(at,site)
			check("side passage "+str(x)+" first, then "+site.name,route[1] == Vector3(x,92,1483) and route.back() == site.entrance)
		for side in [-1,1]:
			var across: Vector3 = MARKET.position+Vector3(7*side,0,0)
			var direct := _from(across,site)
			check("cross-aisle to "+site.name+" side "+str(side),direct[1] == MARKET.position and direct.back() == site.entrance)
			for z in [-4.632,-3.368,3.368,4.632]:
				var vendor: Vector3 = MARKET.position+Vector3(6*side,0,z)
				var lane := _from(vendor,site)
				check("leave service aisle without crossing counter "+str(vendor),lane[1].is_equal_approx(Vector3(HUB.x,HUB.y,vendor.z)) and lane.back() == site.entrance)
		for town in Rural.VILLAGES:
			if town.id != "chashmasor": continue
			var anchors := Anchors.describe(town)
			for plot in town.homes + [{"id":town.id}]:
				var key: String = plot.id
				var house_route := _from(anchors.nodes[key+"_yard"],site)
				check(key+" → gate → lane → "+site.name,house_route.has(anchors.nodes[key+"_gate"]) and house_route.has(anchors.nodes[key+"_lane"]) and house_route.back() == site.entrance)
		var meadow := _from(Vector3(324,92,1530),site)
		check("from pasture via eastern street: "+site.name,meadow.has(Rural.CHASHMASOR_STREETS[2].points[0]) and meadow.back() == site.entrance)
	tap(Map.BAZAAR_BUTTON.get_center())
	_from(CLINIC.entrance,MARKET)
	await _capture("town-map-walk")
	phone.put_away()
	stage.queue_free()
	await process_frame
	await process_frame
	print("OROM_TOWN_MAP ",checks-failures,"/",checks)
	quit(0 if failures == 0 else 1)
