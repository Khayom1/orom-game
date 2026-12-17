extends Control
## The live OROM terrain coordinate system, rendered at interactive map scale.
signal selected(id: String)
const Shore = preload("res://game/shore.gd")
const Village = preload("res://game/village_layout.gd")
const Rural = preload("res://game/rural_layout.gd")
const HERD_BUTTON := Rect2(20,23,146,62)
const SCHOOL_BUTTON := Rect2(180,23,170,62)
const RECEPTION_BUTTON := Rect2(180,94,170,62)
const SCHOOL_INK := Color("136462")
const RECEPTION_INK := Color("244f82")
const CIVIC_KINDS := ["school", "public_reception"]
const RECEPTION_SIZE := Vector2(6.2,8.64) # X/Z after the west-facing rotation.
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
var zoom := 3.5
var follow := true
var points: Array[Dictionary] = []
var destination := ""
var _drag := false
var _mouse_tap := false
var _touch_tap := false
var _touches := {}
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
	var link: Vector3 = point.road_link
	destination = point.id
	follow = false
	# Both shortcuts frame the same village loop, on opposite sides of it.
	center = Vector2(link.x + signf(link.x-site.x)*12.0, site.z)
	set_zoom(3.5)
	selected.emit(destination)

func _school_path(school: Dictionary) -> Array[Vector3]:
	return _civic_path(school)

func _civic_path(point: Dictionary) -> Array[Vector3]:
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

func _draw_civic_icon(at: Vector2, ink: Color, cutout: Color, is_school: bool) -> void:
	# Vector strokes keep the icon independent of emoji fonts.
	if not is_school:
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
	return Rect2(p-Vector2(width*0.5+7,49),Vector2(width+14,25))

func _draw_civic(point: Dictionary, labels: Array[Rect2]) -> void:
	var site: Vector3 = point.position
	var p := world_to_map(Vector2(site.x,site.z))
	var active: bool = destination == point.id
	var is_school: bool = point.kind == "school"
	var ink := SCHOOL_INK if is_school else RECEPTION_INK
	if zoom > 1.0 or active:
		draw_circle(p+Vector2(0,2),18,Color(0.08,0.2,0.22,0.18))
		draw_circle(p,17,Color.WHITE)
		draw_circle(p,15,ink)
		_draw_civic_icon(p,Color.WHITE,ink,is_school)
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
	var is_school: bool = point.kind == "school"
	var button := SCHOOL_BUTTON if is_school else RECEPTION_BUTTON
	var ink := SCHOOL_INK if is_school else RECEPTION_INK
	draw_style_box(_civic_panel,button)
	_draw_civic_icon(button.position+Vector2(24,31),ink,_civic_panel.bg_color,is_school)
	draw_string(_font,button.position+Vector2(38,39),str(point.name),HORIZONTAL_ALIGNMENT_CENTER,122,22,ink)

func _select(at: Vector2) -> void:
	# The physical phone routes touches over this viewport as raw screen
	# events, so reuse its drag/pinch-safe map tap rather than a mouse button.
	if HERD_BUTTON.has_point(at):
		var herd := _herd_target()
		if not herd.is_empty():
			_show_herd(herd)
			return
	if SCHOOL_BUTTON.has_point(at) or RECEPTION_BUTTON.has_point(at):
		var target := _school_target() if SCHOOL_BUTTON.has_point(at) else _civic_target("public_reception")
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
		var is_school: bool = point.kind == "school"
		var footprint := Vector2(8,14) if is_school else RECEPTION_SIZE
		var corner := world_to_map(Vector2(site.x,site.z)-footprint*0.5)
		var front := site.x + signf(link_at.x-site.x)*footprint.x*0.5
		draw_rect(Rect2(corner,footprint*zoom),Color("639892") if is_school else Color("718ead"))
		draw_line(world_to_map(Vector2(link_at.x,link_at.z)),world_to_map(Vector2(front,site.z)),Color("fbf4de"),maxf(2,zoom*1.7),true)
	if not target.is_empty():
		var here := world_to_map(Vector2(player_position.x,player_position.z))
		var at: Vector3 = target.position
		var there := world_to_map(Vector2(at.x,at.z))
		if player_position.z>216 or at.z>216:
			var path:=_civic_path(target) if target.get("kind") in CIVIC_KINDS else _route_for(at)
			var route:=PackedVector2Array()
			for p in path:route.append(world_to_map(Vector2(p.x,p.z)))
			if route.size()>1:draw_polyline(route,Color("428cd7"),4.0,true)
		else:
			for i in range(0,20,2): draw_line(here.lerp(there,float(i)/20),here.lerp(there,float(i+1)/20),Color("539cd4"),3,true)
	var labels: Array[Rect2]=[]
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
			for offset in [-19,31,-40,52]:
				var baseline:=p+Vector2(-width*0.5,offset)
				var bounds:=Rect2(baseline-Vector2(3,16),Vector2(width+6,21))
				var overlap:=false
				for previous in labels:
					if previous.intersects(bounds):overlap=true;break
				if not overlap:
					draw_string(_font,baseline,title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("354a4d"))
					labels.append(bounds);break
	var person := world_to_map(Vector2(player_position.x,player_position.z))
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
