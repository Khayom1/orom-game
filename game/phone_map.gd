extends Control
## The live OROM terrain coordinate system, rendered at interactive map scale.
signal selected(id: String)
const Shore = preload("res://game/shore.gd")
const Village = preload("res://game/village_layout.gd")
const Rural = preload("res://game/rural_layout.gd")
const HERD_BUTTON := Rect2(20,23,170,62)
const SCHOOL_BUTTON := Rect2(204,23,170,62)
const HOSPITAL_BUTTON := Rect2(20,94,170,62)
const RECEPTION_BUTTON := Rect2(204,94,170,62)
const CIVIC_ZOOM := 3.5
const RECEPTION_SIZE := Vector2(6.2,8.64) # X/Z after the west-facing rotation.
# Use the same key for pin, shortcut, drawing and hit testing. Only show a
# shortcut when its point is present in the live district provider.
const CIVIC_KINDS := {
	"school": {"button":SCHOOL_BUTTON, "ink":Color("136462"), "fill":Color("639892"), "size":Vector2(8,14)},
	"public_reception": {"button":RECEPTION_BUTTON, "ink":Color("244f82"), "fill":Color("718ead"), "size":RECEPTION_SIZE},
	"hospital": {"button":HOSPITAL_BUTTON, "ink":Color("a02c54"), "fill":Color("cb899e"), "size":Rural.CHASHMASOR_HOSPITAL.footprint}
}
var _civic_panel: StyleBoxFlat
var _pasture: Node
var _herd_panel: StyleBoxFlat
const _TAP_RADIUS := 2.0 # Logical handset pixels, independent of the Android display.
const _TILE_METRES := 96
const _FIRST_COLUMN := floori(Rural.BOUNDS.position.x / _TILE_METRES)
const _FIRST_ROW := floori(Rural.BOUNDS.position.y / _TILE_METRES)
const _TILE_COLUMNS := ceili(Rural.BOUNDS.end.x / _TILE_METRES) - _FIRST_COLUMN
const _TILE_ROWS := ceili(Rural.BOUNDS.end.y / _TILE_METRES) - _FIRST_ROW
var player_position := Vector3.ZERO
var heading := 0.0
var center := Vector2(-1,24)
var zoom := CIVIC_ZOOM
var follow := true
var points: Array[Dictionary] = []
var destination := ""
var _drag := false
var _mouse_tap := false
var _touch_tap := false
var _touches := {}
var _overlay_buttons: Array[Button] = []
var _last := Vector2.ZERO
var _font: Font
var _tile_colors := PackedColorArray()
var _route_from := Vector3.ZERO
var _route_to := Vector3.ZERO
var _route_points: Array[Vector3] = []
var _route_ready := false

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	_tile_colors.resize(_TILE_COLUMNS * _TILE_ROWS)
	_tile_colors.fill(Color.TRANSPARENT)
	gui_input.connect(_input_map)
	_civic_panel = StyleBoxFlat.new()
	_civic_panel.set_corner_radius_all(20)
	_civic_panel.bg_color = Color("f4fffb")
	_pasture = get_tree().get_first_node_in_group("orom_fauna_manager")
	if is_instance_valid(_pasture):
		_herd_panel = StyleBoxFlat.new()
		_herd_panel.set_corner_radius_all(20)
		_herd_panel.bg_color = Color("fff9ed")

func world_to_map(at: Vector2) -> Vector2:
	return size*0.5 + (at-center)*zoom

func map_to_world(at: Vector2) -> Vector2:
	return center + (at-size*0.5)/zoom

func set_zoom(value: float, focus := Vector2(-1,-1)) -> void:
	var where := size*0.5 if focus.x < 0 else focus
	var anchor := map_to_world(where)
	zoom = clampf(value,0.18,22.0)
	center = anchor-(where-size*0.5)/zoom
	queue_redraw()

func zoom_button(factor: float) -> void:
	var value := zoom*factor
	var focus := Vector2(-1,-1)
	# Keep both the hospital and its ramp in frame when zooming in. Wheel
	# and two-finger gestures retain their own pointer-based anchors.
	if not follow and destination == Rural.CHASHMASOR_HOSPITAL.id and maxf(zoom,value) > CIVIC_ZOOM:
		var turn: Vector3 = Rural.CHASHMASOR_HOSPITAL.approach_turn
		var p := world_to_map(Vector2(turn.x,turn.z))
		if Rect2(Vector2.ZERO,size).has_point(p) and p.y > HOSPITAL_BUTTON.end.y:
			focus = p
	set_zoom(value,focus)

func bind_overlay(button: Button) -> void:
	# Phone.handle_input forwards raw contacts over the entire map rectangle.
	# Standard buttons use mouse clicks; route their touch contacts through
	# the same tap/drag/pinch and cancellation checks as the pins underneath.
	_overlay_buttons.append(button)
	button.gui_input.connect(_overlay_contact.bind(button))

func _overlay_contact(event: InputEvent, button: Button) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_input_map(event.xformed_by(Transform2D(0.0,button.global_position-global_position)))

func update_world(at: Vector3, yaw: float, places: Array[Dictionary]) -> void:
	player_position = at
	heading = yaw
	points = places
	if follow: center = Vector2(at.x,at.z)
	queue_redraw()

func cancel_gesture() -> void:
	# Phone focus can be lost without a corresponding release in this viewport.
	_drag = false
	_mouse_tap = false
	_touch_tap = false
	_touches.clear()

func _input_map(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		_touch_tap = false
		_mouse_tap = false
		follow = false
		set_zoom(zoom*event.factor,event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: set_zoom(zoom*1.2,event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: set_zoom(zoom/1.2,event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_touch_tap = false
				_mouse_tap = _touches.is_empty()
				_last = event.position
			elif _drag and _mouse_tap and not event.canceled and _valid_tap(_last, event.position):
				_select(event.position)
			_drag = event.pressed
	elif event is InputEventMouseMotion and _drag:
		var delta: Vector2 = event.position - _last
		if not _mouse_tap or delta.length() > _TAP_RADIUS:
			_mouse_tap = false
			follow = false
			center -= delta / zoom
			_last = event.position
			queue_redraw()
	elif event is InputEventScreenTouch:
		if event.pressed:
			# A second finger disqualifies the entire sequence, in either lift order.
			_mouse_tap = false
			_touch_tap = _touches.is_empty() and not _drag
			_touches[event.index] = event.position
		elif _touches.has(event.index):
			var start: Vector2 = _touches[event.index]
			_touches.erase(event.index)
			if _touch_tap and not event.canceled and _valid_tap(start, event.position):
				_select(event.position)
			_touch_tap = false
	elif event is InputEventScreenDrag and _touches.has(event.index):
		_drag_touch(event)
	accept_event()

func _valid_tap(start: Vector2, at: Vector2) -> bool:
	return start.distance_to(at) <= _TAP_RADIUS and Rect2(Vector2.ZERO, size).has_point(at)

func _drag_touch(event: InputEventScreenDrag) -> void:
	var previous: Vector2 = _touches[event.index]
	var delta := event.position - previous
	# Leave the press origin intact until accumulated motion clears tap slop.
	if _touch_tap and delta.length() <= _TAP_RADIUS:
		return
	_touch_tap = false
	_touches[event.index] = event.position
	if _touches.size() > 2:
		return
	follow = false
	if _touches.size() == 1:
		center -= delta / zoom
	else:
		# Move the old midpoint to the new midpoint, then scale there. Anchoring
		# on the moving finger instead slides the map under the stationary one.
		for index in _touches:
			if index == event.index:
				continue
			var other: Vector2 = _touches[index]
			var before := previous.distance_to(other)
			var after := event.position.distance_to(other)
			center -= delta * 0.5 / zoom
			if before > 1.0 and after > 1.0:
				set_zoom(zoom * after / before, (event.position + other) * 0.5)
				return
	queue_redraw()

func _herd_target() -> Dictionary:
	if not is_instance_valid(_pasture) or _pasture.records.is_empty():
		return {}
	var id := "pasture_refuge" if _pasture.records[0].state == "shelter" else "meadow"
	for point in points:
		if point.id == id:
			return point
	return {}

func _show_herd(target: Dictionary) -> void:
	# Fit the existing surveyed road, not just the two endpoints. Keep
	# markers clear of zoom and handset controls even at overview scale.
	destination = target.id
	var goal: Vector3 = target.position
	var bounds := Rect2(Vector2(player_position.x,player_position.z),Vector2.ZERO)
	if player_position.distance_to(goal) >= 86.0:
		for p in _route_for(goal):
			bounds = bounds.expand(Vector2(p.x,p.z))
	else:
		for row in _pasture.records:
			bounds = bounds.expand(Vector2(row.position.x,row.position.z))
	bounds = bounds.expand(Vector2(goal.x,goal.z))
	follow = false
	center = bounds.get_center()
	var scale_fit := (size-Vector2(130,210))/bounds.size.max(Vector2.ONE)
	set_zoom(minf(10.0,minf(scale_fit.x,scale_fit.y)))
	selected.emit(destination)

func _draw_herd() -> void:
	var target := _herd_target()
	if target.is_empty(): return
	if destination in ["meadow","pasture_refuge"]:
		var p: Vector3 = target.position
		var anchor := world_to_map(Vector2(p.x,p.z))
		draw_arc(anchor,14,0,TAU,24,Color("914919"),3,true)
		if zoom > 1.5:
			for row in _pasture.records:
				var at := world_to_map(Vector2(row.position.x,row.position.z))
				draw_circle(at,6,Color.WHITE)
				draw_circle(at,4,Color("914919"))
	draw_style_box(_herd_panel,HERD_BUTTON)
	draw_string(_font, HERD_BUTTON.position+Vector2(0,39), "Бузҳо",
		HORIZONTAL_ALIGNMENT_CENTER,HERD_BUTTON.size.x,22,Color("613410"))

func _civic_target(kind: String) -> Dictionary:
	# Use the same point as the streamed building, even while it is unloaded.
	for point in points:
		if point.get("kind") == kind:
			return point
	return {}

func _school_target() -> Dictionary:
	return _civic_target("school")

func _show_civic(point: Dictionary) -> void:
	var site: Vector3 = point.position
	destination = point.id
	follow = false
	# Keep the village loop still when switching between the three pins.
	center = Vector2(site.x,site.z)
	for village in Rural.VILLAGES:
		if village.region.has_point(Vector2i(center)):
			center = village.center
			break
	set_zoom(CIVIC_ZOOM)
	selected.emit(destination)

func _school_path(school: Dictionary) -> Array[Vector3]:
	return _civic_path(school)

func _civic_path(point: Dictionary) -> Array[Vector3]:
	if point.kind == "hospital":
		return _hospital_path(point)
	var link: Vector3 = point.road_link
	var entry: Vector3 = point.entrance
	var site: Vector3 = point.position
	var path: Array[Vector3] = []
	# Measure outwards from either side of the loop. Don't route a visitor
	# already on the lane or pedestrian approach back to the valley road.
	var outward := signf(entry.x-link.x) * (player_position.x-link.x)
	var lateral := absf(player_position.z-entry.z)
	var east: bool = point.kind == "public_reception"
	var front := site.x - RECEPTION_SIZE.x*0.5
	if east and absf(player_position.x-site.x) <= RECEPTION_SIZE.x*0.5 and lateral <= RECEPTION_SIZE.y*0.5:
		# From inside, leave through the centred doorway, never the side wall.
		path.assign([player_position,Vector3(front,site.y+0.24,site.z)])
	elif east and player_position.x > entry.x and player_position.x < front and lateral <= 0.86:
		path.append(player_position) # Already on the ramp between the rails.
	elif lateral <= 1.5 and outward >= -12.0 and outward <= absf(entry.x-link.x)+(0.0 if east else 1.0):
		path.append(player_position)
	elif absf(outward) <= 3.0 and lateral <= 26.0:
		path.assign([player_position, link])
	elif east and outward > 3.0 and lateral <= 26.0 and (player_position.x < front or (player_position.x <= site.x and lateral > RECEPTION_SIZE.y*0.5)):
		# Walk from the neighbouring frontages to the lane, not via the
		# distant pasture road that happens to end behind the building.
		path.assign([player_position,Vector3(link.x,link.y,player_position.z),link])
	else:
		path.assign(_route_for(link))
	# The waypoint is the level ramp toe, never the building marker.
	if not Vector2(path.back().x,path.back().z).is_equal_approx(Vector2(entry.x,entry.z)):
		path.append(entry)
	return path

func _waypoint(path: Array[Vector3], at: Vector3) -> void:
	# Suppress repeated road-graph endpoints and zero-length legs at arrival.
	var last: Vector3 = path.back()
	if not Vector2(last.x,last.z).is_equal_approx(Vector2(at.x,at.z)):
		path.append(at)

func _hospital_exit(path: Array[Vector3], site: Vector3, door: Vector3) -> void:
	# The building is rotated by PI. Use the two interior openings and the
	# centre of the accessible portal, not a diagonal through a partition.
	var local := Vector2(site.x-player_position.x,site.z-player_position.z)
	if local.y < 0.70:
		var aisle := site.z + (0.82 if local.x > 0 else 0.52)
		var opening := site.x - (1.85 if local.x > 0 else -1.85)
		if local.y < -0.35 and absf(player_position.x-opening) > 0.45:
			_waypoint(path,Vector3(player_position.x,door.y,aisle))
			_waypoint(path,Vector3(opening,door.y,aisle))
		_waypoint(path,Vector3(opening,door.y,site.z-1.63))
		_waypoint(path,Vector3(site.x,door.y,site.z-1.63))
	elif absf(local.x) > 2.5:
		# Use opposite sides of the counter for staff and visitors.
		var aisle := site.z - (1.05 if local.x < 0 and local.y < 1.65 else 2.97)
		_waypoint(path,Vector3(player_position.x,door.y,aisle))
		_waypoint(path,Vector3(site.x,door.y,aisle))
	_waypoint(path,door)

func _hospital_path(point: Dictionary) -> Array[Vector3]:
	var site: Vector3 = point.position
	var half: Vector2 = point.footprint * 0.5
	var link: Vector3 = point.road_link
	var turn: Vector3 = point.approach_turn
	var entry: Vector3 = point.entrance
	var door: Vector3 = point.doorway
	var here := player_position
	var path: Array[Vector3] = [here]
	# A route may be requested before leaving one of the existing halls.
	# Join its real doorway and footpath first, not an exterior wall.
	var school := Rural.CHASHMASOR_SCHOOL
	var reception := Rural.CHASHMASOR_PUBLIC_RECEPTION
	if absf(here.x-school.position.x) <= 4.0 and absf(here.z-school.position.z) <= 7.0:
		_waypoint(path,school.position+Vector3(4.0,0.14,0))
		_waypoint(path,school.entrance)
		here = school.entrance
	elif absf(here.x-reception.position.x) <= RECEPTION_SIZE.x*0.5 and absf(here.z-reception.position.z) <= RECEPTION_SIZE.y*0.5:
		path = _civic_path(reception)
		here = reception.entrance
	if absf(here.x-site.x) <= half.x and absf(here.z-site.z) <= half.y:
		_hospital_exit(path,site,door)
	elif absf(here.x-entry.x) <= 0.86 and here.z >= turn.z and here.z <= door.z:
		pass # Already between the rails. Don't turn back beyond the ramp.
	else:
		# The surveyed bend is 70 cm outside the rail ends. Keep it even
		# when the visitor joins the footway partway along its length.
		if here.z >= link.z-3.0 and here.z <= door.z and here.x >= site.x-half.x-3.0 and here.x <= link.x:
			_waypoint(path,Vector3(here.x,turn.y,turn.z))
		elif here.x < site.x-half.x and here.x >= site.x-half.x-3.0 and absf(here.z-site.z) <= half.y+1.0:
			_waypoint(path,Vector3(here.x,turn.y,turn.z))
		elif absf(here.x-link.x) <= 38.0 and here.z > door.z and here.z <= link.z+96.0:
			# Leaving school uses the west lane, not a straight line through
			# the hospital. From the east side rejoin the valley spine.
			if here.x < link.x-Rural.ROAD_HALF_WIDTH:
				var lane_x := maxf(here.x,school.road_link.x)
				_waypoint(path,Vector3(lane_x,link.y,here.z))
				_waypoint(path,Vector3(lane_x,link.y,link.z))
			else:
				if here.x > link.x+Rural.ROAD_HALF_WIDTH:
					_waypoint(path,Vector3(link.x,link.y,here.z))
				_waypoint(path,link)
		else:
			for at in _route_for(link):
				_waypoint(path,at)
		_waypoint(path,turn)
	_waypoint(path,entry)
	return path

func _draw_civic_icon(at: Vector2, ink: Color, cutout: Color, kind: String) -> void:
	# Vector strokes keep the icon independent of emoji fonts.
	if kind == "hospital":
		draw_colored_polygon(PackedVector2Array([at+Vector2(0,-5),at+Vector2(3,-8),
			at+Vector2(7,-8),at+Vector2(10,-5),at+Vector2(10,-1),at+Vector2(8,2),
			at+Vector2(0,9),at+Vector2(-8,2),at+Vector2(-10,-1),at+Vector2(-10,-5),
			at+Vector2(-7,-8),at+Vector2(-3,-8)]),ink)
		draw_polyline(PackedVector2Array([at+Vector2(-8,-1),at+Vector2(-4,-1),
			at+Vector2(-2,-4),at+Vector2(1,3),at+Vector2(3,-1),at+Vector2(8,-1)]),cutout,1.6,true)
		return
	if kind == "public_reception":
		draw_colored_polygon(PackedVector2Array([at+Vector2(-8,-6),at+Vector2(0,-9),
			at+Vector2(8,-6),at+Vector2(7,2),at+Vector2(4,6),at+Vector2(0,9),
			at+Vector2(-4,6),at+Vector2(-7,2)]),ink)
		draw_colored_polygon(PackedVector2Array([at+Vector2(0,-5),at+Vector2(3,0),
			at+Vector2(0,4),at+Vector2(-3,0)]),cutout)
		return
	for side in [-1, 1]:
		var edge := Vector2(side * 9, 0)
		draw_colored_polygon(PackedVector2Array([at+Vector2(0,-5),at+edge+Vector2(0,-8),
			at+edge+Vector2(0,5),at+Vector2(0,8)]), ink)
	draw_line(at+Vector2(0,-5),at+Vector2(0,8),cutout,1.5,true)

func _civic_label(p: Vector2, title: String) -> Rect2:
	var width := _font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
	# At the village scale the hospital is just below the shortcuts. Put
	# its label to the side so neither the controls nor ramp path cover it.
	if p.y < HOSPITAL_BUTTON.end.y+94:
		var left := p.x-width-38
		return Rect2(Vector2(left if left >= 0 else p.x+24,p.y-12),Vector2(width+14,25))
	return Rect2(p-Vector2(width*0.5+7,49),Vector2(width+14,25))

func _draw_civic(point: Dictionary, labels: Array[Rect2]) -> void:
	var site: Vector3 = point.position
	var p := world_to_map(Vector2(site.x,site.z))
	var active: bool = destination == point.id
	var ink: Color = CIVIC_KINDS[point.kind].ink
	if zoom > 1.0 or active:
		draw_circle(p+Vector2(0,2),18,Color(0.08,0.2,0.22,0.18))
		draw_circle(p,17,Color.WHITE)
		draw_circle(p,15,ink)
		_draw_civic_icon(p,Color.WHITE,ink,point.kind)
		if active:
			draw_arc(p,20,0,TAU,32,Color("428cd7"),2.5,true)
		if zoom > 2.4 or active:
			var title := str(point.name)
			var label := _civic_label(p,title)
			draw_style_box(_civic_panel,label)
			draw_string(_font,label.position+Vector2(7,18),title,HORIZONTAL_ALIGNMENT_LEFT,-1,17,ink)
			labels.append(label)
		labels.append(Rect2(p-Vector2(20,20),Vector2(40,40)))
	else:
		draw_circle(p,7,Color.WHITE)
		draw_circle(p,5,ink)

func _draw_civic_shortcut(point: Dictionary) -> void:
	var button: Rect2 = CIVIC_KINDS[point.kind].button
	var ink: Color = CIVIC_KINDS[point.kind].ink
	draw_style_box(_civic_panel,button)
	_draw_civic_icon(button.position+Vector2(24,31),ink,_civic_panel.bg_color,point.kind)
	draw_string(_font,button.position+Vector2(38,39),str(point.name),HORIZONTAL_ALIGNMENT_CENTER,122,21,ink)

func _select(at: Vector2) -> void:
	# The physical phone routes touches over this viewport as raw screen
	# events, so reuse its drag/pinch-safe map tap rather than a mouse button.
	for button in _overlay_buttons:
		if not is_instance_valid(button) or not button.visible or button.disabled: continue
		if button.get_global_rect().has_point(global_position+at):
			button.pressed.emit()
			return
	if HERD_BUTTON.has_point(at):
		var herd := _herd_target()
		if not herd.is_empty():
			_show_herd(herd)
			return
	for kind in CIVIC_KINDS:
		if not CIVIC_KINDS[kind].button.has_point(at): continue
		var target := _civic_target(kind)
		if not target.is_empty():
			_show_civic(target)
			return
	var closest:=25.0
	var id:=""
	for point in points:
		var position: Vector3 = point.position
		var anchor := world_to_map(Vector2(position.x,position.z))
		if (zoom > 2.4 or destination == point.id) and point.get("kind") in CIVIC_KINDS and _civic_label(anchor,str(point.name)).has_point(at):
			id = str(point.id)
			break
		var distance:=at.distance_to(anchor)
		if distance<closest:closest=distance;id=str(point.id)
	if not id.is_empty():
		destination=id
		selected.emit(destination)
		queue_redraw()

func _tile_color(column: int, row: int) -> Color:
	# A 96 m tile samples immutable district data. Retain at most one
	# Color per tile for this map only; transparent marks uncomputed tiles.
	var index := (row - _FIRST_ROW) * _TILE_COLUMNS + column - _FIRST_COLUMN
	var pigment := _tile_colors[index]
	if pigment.a != 0.0:
		return pigment
	var x := column * _TILE_METRES + _TILE_METRES / 2.0
	var z := row * _TILE_METRES + _TILE_METRES / 2.0
	var height := Rural.height(x, z)
	pigment = Color("e8efdf").lerp(Color("b2b9a5"), clampf(height / 210.0, 0, 1))
	if Rural.biome(x,z) == &"orchard":
		pigment = Color("bfd4a2")
	_tile_colors[index] = pigment
	return pigment

func _route_for(target: Vector3) -> Array[Vector3]:
	# Panning, zoom and a live refresh don't alter the surveyed route.
	# Include both exact endpoints, not the ID (a same-ID peer can move).
	if not _route_ready or _route_from != player_position or _route_to != target:
		_route_from = player_position
		_route_to = target
		_route_points = Rural.road_path(_route_from, _route_to)
		_route_points.make_read_only()
		_route_ready = true
	return _route_points

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("d9e2d3"))
	var extent_a:=map_to_world(Vector2.ZERO)
	var extent_b:=map_to_world(size)
	var first_row := floori(maxf(extent_a.y, Rural.BOUNDS.position.y) / _TILE_METRES)
	var end_row := ceili(minf(extent_b.y, Rural.BOUNDS.end.y) / _TILE_METRES)
	var first_column := floori(maxf(extent_a.x, Rural.BOUNDS.position.x) / _TILE_METRES)
	var end_column := ceili(minf(extent_b.x, Rural.BOUNDS.end.x) / _TILE_METRES)
	var tile_size := Vector2.ONE * _TILE_METRES * zoom + Vector2.ONE
	for row in range(first_row, end_row):
		for column in range(first_column, end_column):
			var corner := world_to_map(Vector2(column * _TILE_METRES, row * _TILE_METRES))
			draw_rect(Rect2(corner, tile_size), _tile_color(column, row))
	var river:=PackedVector2Array()
	for at: Vector3 in Rural.STREAM:river.append(world_to_map(Vector2(at.x,at.z)))
	draw_polyline(river,Color("78bbc7"),maxf(2.0,zoom*3.3),true)
	for road in Rural.ROADS:
		var route:=PackedVector2Array()
		for at: Vector3 in road.points:route.append(world_to_map(Vector2(at.x,at.z)))
		draw_polyline(route,Color("b8aa88"),maxf(3.0,zoom*float(road.width)*2.0),true)
		draw_polyline(route,Color("fbf4de"),maxf(1.5,zoom*float(road.width)*1.4),true)
	for site in Rural.VILLAGES:
		var road:=PackedVector2Array()
		for i in 65:
			var angle:=TAU*i/64.0
			road.append(world_to_map(site.center+Vector2(sin(angle)*12,(26 if cos(angle)>=0 else -26)+cos(angle)*12)))
		draw_polyline(road,Color("eee5cb"),maxf(2.5,zoom*5.6),true)
		for home in site.homes:
			draw_rect(Rect2(world_to_map(home.center-Vector2(5,6)),Vector2(10,12)*zoom),Color("b59c82"))
		draw_rect(Rect2(world_to_map(site.community-Vector2(5,6)),Vector2(10,12)*zoom),Color("af9476"))
	var water := PackedVector2Array([world_to_map(Vector2(-500,-500)),world_to_map(Vector2(500,-500))])
	for x in range(500,-501,-3): water.append(world_to_map(Vector2(x,Shore.waterline(x))))
	draw_colored_polygon(water,Color("a1dbe7"))
	var coast := PackedVector2Array()
	for x in range(-140,141,2): coast.append(world_to_map(Vector2(x,Shore.waterline(x)+2.5)))
	draw_polyline(coast,Color("e7d5a6"),maxf(5.0,zoom*5.0),true)
	var track := PackedVector2Array()
	for i in 97:
		var angle := TAU*float(i)/96.0
		track.append(world_to_map(Vector2(Shore.TRACK_END * (1.0 if cos(angle)>0 else -1.0),Shore.TRACK_Z)+Vector2(cos(angle),sin(angle))*Shore.TRACK_RADIUS))
	draw_polyline(track,Color("c8be9c"),maxf(4.0,zoom*6.0),true)
	draw_polyline(track,Color("fffcf1"),maxf(2.0,zoom*3.6),true)
	var village_loop := PackedVector2Array()
	for i in 73:
		var angle := TAU*float(i)/72.0
		var world_at := Village.CENTER+Vector2(sin(angle)*Village.ROAD_RADIUS,(Village.ROAD_END if cos(angle)>=0.0 else -Village.ROAD_END)+cos(angle)*Village.ROAD_RADIUS)
		village_loop.append(world_to_map(world_at))
	var link := PackedVector2Array([world_to_map(Vector2(0,76)),world_to_map(Vector2(0,116))])
	for road in [village_loop,link]:
		draw_polyline(road,Color("c8be9c"),maxf(4.0,zoom*Village.ROAD_HALF_WIDTH*2.0),true)
		draw_polyline(road,Color("fffcf1"),maxf(2.0,zoom*3.4),true)
	for home in Village.HOMES:
		var corner := world_to_map(home.center-Vector2(4.7,5.0))
		draw_rect(Rect2(corner,Vector2(9.4,10.0)*zoom),Color("cbb59f"))
	var tea_corner := world_to_map(Village.COMMUNITY-Vector2(4.7,5.0))
	draw_rect(Rect2(tea_corner,Vector2(9.4,10.0)*zoom),Color("c4b08d"))
	for x in Shore.CABIN_X:
		var a := world_to_map(Vector2(x-4,Shore.CABIN_Z-3.4))
		draw_rect(Rect2(a,Vector2(8,6.8)*zoom),Color("cbb59f"))
		var b := world_to_map(Vector2(x-4,Shore.CABIN_Z-5.4))
		draw_rect(Rect2(b,Vector2(8,1.8)*zoom),Color("dfd3ba"))
	var target: Dictionary = {}
	var civic: Array[Dictionary] = []
	for point in points:
		if str(point.id)==destination: target=point
		if point.get("kind") not in CIVIC_KINDS: continue
		civic.append(point)
		if zoom <= 1.0: continue
		var site: Vector3 = point.position
		var link_at: Vector3 = point.road_link
		var footprint: Vector2 = CIVIC_KINDS[point.kind].size
		var corner := world_to_map(Vector2(site.x,site.z)-footprint*0.5)
		draw_rect(Rect2(corner,footprint*zoom),CIVIC_KINDS[point.kind].fill)
		var from := world_to_map(Vector2(link_at.x,link_at.z))
		var front := Vector2(site.x + signf(link_at.x-site.x)*footprint.x*0.5,site.z)
		if point.kind == "hospital":
			var turn: Vector3 = point.approach_turn
			var bend := world_to_map(Vector2(turn.x,turn.z))
			draw_line(from,bend,Color("fbf4de"),maxf(2,zoom*1.7),true)
			from = bend
			front = Vector2(point.doorway.x,point.doorway.z)
		draw_line(from,world_to_map(front),Color("fbf4de"),maxf(2,zoom*1.7),true)
	var person := world_to_map(Vector2(player_position.x,player_position.z))
	if not target.is_empty():
		var at: Vector3 = target.position
		var there := world_to_map(Vector2(at.x,at.z))
		if player_position.z>216 or at.z>216:
			var path:=_civic_path(target) if target.get("kind") in CIVIC_KINDS else _route_for(at)
			var route:=PackedVector2Array()
			for p in path:route.append(world_to_map(Vector2(p.x,p.z)))
			if route.size()>1:
				draw_polyline(route,Color("428cd7"),4.0,true)
				if target.get("kind") == "hospital" and zoom > 3.3:
					draw_circle(route[-1],5,Color("428cd7"))
					draw_circle(route[-1],2.5,Color.WHITE)
		else:
			for i in range(0,20,2): draw_line(person.lerp(there,float(i)/20),person.lerp(there,float(i+1)/20),Color("539cd4"),3,true)
	var labels: Array[Rect2]=[Rect2(person-Vector2(21,21),Vector2(42,42))]
	for point in civic:
		_draw_civic(point,labels)
	for point in points:
		if point.get("kind") in CIVIC_KINDS: continue
		var at: Vector3 = point.position
		var p := world_to_map(Vector2(at.x,at.z))
		draw_circle(p+Vector2(0,2),13 if zoom>1.0 else 7,Color(0.08,0.20,0.22,0.17))
		draw_circle(p,11 if zoom>1.0 else 6,Color("4b83a8") if str(point.id).begins_with("peer") else Color("b87b44"))
		draw_circle(p,4 if zoom>1.0 else 2,Color.WHITE)
		if zoom>2.4 and p.y>28 and p.x>0 and p.x<size.x:
			var title := str(point.get("name",""))
			var width := _font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
			for offset in [-19,31,38,-40,52,29]:
				var baseline:=p+Vector2(-width*0.5,offset)
				var bounds:=Rect2(baseline-Vector2(3,16),Vector2(width+6,21))
				var overlap:=false
				for previous in labels:
					if previous.intersects(bounds):overlap=true;break
				if not overlap:
					draw_string(_font,baseline,title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("354a4d"))
					labels.append(bounds);break
	draw_circle(person,18,Color(0.13,0.48,0.90,0.14))
	draw_circle(person,10,Color.WHITE)
	draw_circle(person,7,Color("2289e8"))
	var ahead := Vector2(-sin(heading),-cos(heading))
	var right := ahead.orthogonal()
	draw_colored_polygon(PackedVector2Array([person+ahead*21,person+ahead*9+right*5,person+ahead*9-right*5]),Color("147cd3"))
	var scale_metres := 200.0 if zoom<.7 else (100.0 if zoom<1.5 else (20.0 if zoom<5.0 else 5.0))
	var scale_width := scale_metres*zoom
	draw_line(Vector2(22,size.y-30),Vector2(22+scale_width,size.y-30),Color("41626a"),3)
	draw_string(_font,Vector2(22,size.y-40),"%d м"%scale_metres,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("41626a"))
	_draw_herd()
	for point in civic:
		_draw_civic_shortcut(point)
