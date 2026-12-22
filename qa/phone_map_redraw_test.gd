extends SceneTree
## The same real MapView redraw observer runs unchanged on base and candidate.
## Headless validates native CPU submission and control state, never pixels.
const Rural = preload("res://game/rural_layout.gd")
const SOURCES := ["game/phone_map.gd", "game/rural_layout.gd", "game/shore.gd",
	"game/village_layout.gd", "qa/phone_map_redraw_test.gd"]

class TimedMap:
	extends "res://game/phone_map.gd"
	var submitted: Array[int] = []
	func _draw() -> void:
		var start := Time.get_ticks_usec()
		super._draw()
		submitted.append(Time.get_ticks_usec() - start)

var map: TimedMap
var checks: Array[Dictionary] = []
var images := {}
var view_states := {}
var timings := {}
var placed := PackedStringArray()
var visuals := false

func _initialize() -> void:
	run.call_deferred()

func check(label: String, value: bool, detail: Variant = null) -> bool:
	checks.append({"test": label, "passed": value, "detail": detail})
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func hashes() -> Dictionary:
	var result := {}
	for path in SOURCES:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result

func wait_submission(previous: int) -> bool:
	for i in 20:
		await process_frame
		if map.submitted.size() > previous:
			return true
	return check("real CanvasItem draw completed", false, previous)

func tapped(at: Vector2, pressed: bool) -> void:
	var tap := InputEventScreenTouch.new()
	tap.index = 0
	tap.position = at
	tap.pressed = pressed
	map._input_map(tap)

func pan(from: Vector2, by: Vector2) -> void:
	tapped(from, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = from + by
	drag.relative = by
	map._input_map(drag)
	tapped(drag.position, false)

func capture(label: String) -> void:
	var screen_points := {}
	for place in map.points:
		var at: Vector3 = place.position
		screen_points[place.id] = str(map.world_to_map(Vector2(at.x, at.z)))
	view_states[label] = {"player": str(map.player_position), "center": str(map.center),
		"zoom": map.zoom, "heading": map.heading, "destination": map.destination, "markers": screen_points}
	if not visuals:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if not check(label + " captured actual handset-size map pixels", image != null and image.get_size() == Vector2i(480,668)):
		return
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(image.get_data())
	images[label] = digest.finish().hex_encode()
	check(label + " saved native map image", image.save_png("res://build/map-" + label + ".png") == OK)

func expected_color(column: int, row: int) -> Color:
	var x := column * 96 + 48
	var z := row * 96 + 48
	var ground := Rural.height(x, z)
	var pigment := Color("e8efdf").lerp(Color("b2b9a5"), clampf(ground / 210.0, 0, 1))
	return Color("bfd4a2") if Rural.biome(x, z) == &"orchard" else pigment

func candidate_contract(at: Vector3, first: Vector3, second: Vector3) -> void:
	# Deliberately independent reference math for retaining every reachable tile.
	var mismatches := 0
	for row in range(-1, 22):
		for column in range(-8, 8):
			if map.call("_tile_color", column, row) != expected_color(column, row):
				mismatches += 1
	var colors: PackedColorArray = map.get("_tile_colors")
	check("every district tile matches its original pigment, including the coast and orchard",
		mismatches == 0 and colors.size() == 368 and not colors.has(Color.TRANSPARENT), colors.size())
	var route: Array = map.call("_route_for", first)
	check("stationary route returns the same immutable array",
		route == Rural.road_path(at, first) and route.is_read_only() and is_same(route, map.call("_route_for", first)))
	var moved: Array = map.call("_route_for", second)
	check("a moved destination invalidates the exact route despite its unchanged identifier",
		not is_same(route, moved) and moved == Rural.road_path(at, second) and moved[-1] == second)
	var next := at + Vector3(0.01, 0, 0.02)
	map.update_world(next, map.heading, map.points)
	var resumed: Array = map.call("_route_for", second)
	check("small changes in actual player position invalidate the route",
		not is_same(moved, resumed) and resumed == Rural.road_path(next, second) and resumed[0] == next)

func run() -> void:
	var sources := hashes()
	visuals = DisplayServer.get_name() != "headless"
	var candidate := "--candidate" in OS.get_cmdline_user_args()
	root.size = Vector2i(480,668)
	map = TimedMap.new()
	map.size = Vector2(480,668)
	root.add_child(map)
	map.selected.connect(func(id: String) -> void: placed.append(id))
	var at := Vector3(-249,34,775)
	var places := Rural.points()
	var first: Vector3 = places[7].position
	# Explicit district view equivalent to the shipped phone's «Ҳама» button.
	map.follow = false
	map.center = Vector2(0,1000)
	map.set_zoom(0.30)
	map.update_world(at, 0.0, places)
	if not await wait_submission(0):
		finish(sources)
		return
	timings.cold_district_usec = map.submitted[-1]
	await capture("district")
	var id := str(places[7].id)
	var target_xy := map.world_to_map(Vector2(first.x, first.z))
	var before := map.submitted.size()
	tapped(target_xy, true)
	tapped(target_xy, false)
	check("real touch selects the inland home", map.destination == id and placed.size() == 1 and placed[0] == id, map.destination)
	await wait_submission(before)
	await capture("district-route")
	var warm: Array[int] = []
	var movement: Array[int] = []
	for block in 4:
		for sample in 12:
			before = map.submitted.size()
			# Same contents rebuilt, as the phone's 4 Hz live data refresh does.
			map.update_world(at, 0.0, places.duplicate(true))
			if not await wait_submission(before):
				finish(sources)
				return
			warm.append(map.submitted[-1])
	for i in 24:
		before = map.submitted.size()
		pan(Vector2(236,320), Vector2(3 if i % 2 == 0 else -3,2 if i % 2 == 0 else -2))
		map.update_world(at + Vector3(i*0.25,0,i*0.5), 0.1*i, places.duplicate(true))
		if not await wait_submission(before):
			finish(sources)
			return
		movement.append(map.submitted[-1])
	timings.warm_district_usec = warm
	timings.moving_pan_usec = movement
	check("panning changes map center without selecting a different destination",
		placed.size() == 1 and map.destination == id and not map.follow)
	await capture("pan-and-movement")
	var zoom_anchor := Vector2(111,214)
	var fixed_point := map.map_to_world(zoom_anchor)
	before = map.submitted.size()
	map.set_zoom(2.5, zoom_anchor)
	await wait_submission(before)
	check("zoom keeps the touched world coordinate fixed", map.map_to_world(zoom_anchor).distance_to(fixed_point) < 0.001)
	map.follow = true
	var moved := places.duplicate(true)
	var second := first + Vector3(9,0,6)
	moved[7].position = second
	before = map.submitted.size()
	map.update_world(at, 0.13, moved)
	await wait_submission(before)
	check("new live positions and follow mode still reach MapView", map.center == Vector2(at.x,at.z) and map.destination == id and map.points[7].position == second)
	await capture("local-follow")
	if candidate:
		candidate_contract(at, first, second)
	finish(sources)

func finish(sources: Dictionary) -> void:
	check("observer and production source bytes stayed unchanged", sources == hashes())
	var passed := checks.all(func(row): return row.passed)
	var output := FileAccess.open("res://build/phone-map-redraw.json", FileAccess.WRITE)
	if output == null:
		push_error("Could not save map redraw evidence")
		quit(2)
		return
	var report := {"passed": passed, "checks": checks, "timings": timings, "pixels_sha256": images, "view_states": view_states,
		"display": DisplayServer.get_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"engine": Engine.get_version_info().string, "sources": sources,
		"scope": "Production Control._draw CPU submission: native exact fixture. No Android/on-device FPS or frame-time claim."}
	output.store_string(JSON.stringify(report, "\t", true, true))
	output.close()
	print("OROM_PHONE_MAP_REDRAW_OK" if passed else "OROM_PHONE_MAP_REDRAW_FAILED")
	quit(0 if passed else 1)
