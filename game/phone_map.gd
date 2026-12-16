extends Control
## The live OROM terrain coordinate system, rendered at interactive map scale.
signal selected(id: String)
const Shore = preload("res://game/shore.gd")
const Village = preload("res://game/village_layout.gd")
const Rural = preload("res://game/rural_layout.gd")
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
var _moved := false
var _touches := {}
var _pinch := 0.0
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

func _input_map(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		follow = false
		set_zoom(zoom*event.factor,event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: set_zoom(zoom*1.2,event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: set_zoom(zoom/1.2,event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
			if _drag: _last = event.position; _moved = false
			elif not _moved: _select(event.position)
	elif event is InputEventMouseMotion and _drag:
		var delta: Vector2 = event.position-_last
		_moved = _moved or delta.length()>2.0
		follow = false
		center -= delta/zoom
		_last = event.position
		queue_redraw()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			_last = event.position; _moved = false
		else:
			_touches.erase(event.index)
			if not _moved: _select(event.position)
		_pinch = _touch_distance()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		follow = false; _moved = true
		if _touches.size() == 2:
			var distance := _touch_distance()
			if _pinch > 1.0: set_zoom(zoom*distance/_pinch,event.position)
			_pinch = distance
		else: center -= event.relative/zoom
		queue_redraw()
	accept_event()

func _touch_distance() -> float:
	if _touches.size()!=2: return 0.0
	var values := _touches.values()
	return (values[0] as Vector2).distance_to(values[1])

func _select(at: Vector2) -> void:
	var closest:=25.0
	var id:=""
	for point in points:
		var position: Vector3 = point.position
		var distance:=at.distance_to(world_to_map(Vector2(position.x,position.z)))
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
	for point in points:
		if str(point.id)==destination: target=point
	if not target.is_empty():
		var here := world_to_map(Vector2(player_position.x,player_position.z))
		var at: Vector3 = target.position
		var there := world_to_map(Vector2(at.x,at.z))
		if player_position.z>216 or at.z>216:
			var path:=_route_for(at)
			var route:=PackedVector2Array()
			for p in path:route.append(world_to_map(Vector2(p.x,p.z)))
			if route.size()>1:draw_polyline(route,Color("428cd7"),4.0,true)
		else:
			for i in range(0,20,2): draw_line(here.lerp(there,float(i)/20),here.lerp(there,float(i+1)/20),Color("539cd4"),3,true)
	var labels: Array[Rect2]=[]
	for point in points:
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
