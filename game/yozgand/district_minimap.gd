extends Control
## North-up, read-only X/Z chart: both views use the same authored geometry.
## No camera, GPS, second world, collision query or writes to the visitor.
signal map_open_changed(open: bool)

const SWALE = preload("res://assets/yozgand_real/field_swale.gd")
const QUARTER=preload("res://game/yozgand/panj-quarter.json")
const WEST = preload("res://game/yozgand/west_neighborhood.gd")
const Village = preload("res://game/yozgand/yozgand.json")
const Sites = preload("res://game/yozgand/civic.json")
const DehbalandHomes = preload("res://world/dehbaland/house_sites.json")
const HOMESTEAD_OUTLINE_ZOOM:=0.85
const HOMESTEAD_NUMBER_ZOOM:=2.75
const Homes = preload("res://world/yozgand/family_sites.json")
const Roadside = preload("res://game/yozgand/corridor-context.json")
const Fits = preload("res://game/yozgand/route_play_clearance.json")
const LowerHomes = preload("res://game/yozgand/panj_lower_homes.gd")
const Rural = preload("res://game/rural_layout.gd")
const INK := Color("#dfece0")
const BASE := Color("#233b35")
const MUTED := Color("#90aca0")
const AQUA := Color("#4fe3ca")
const INVOICE_GOLD := Color("#ffd485")
const COLORS := [Color("#49715c"),Color("#587f87"),Color("#71877c"),Color("#9ab49c"),Color("#d0d6b2"),Color("#f6cd76")]
enum Layer {FIELD, WATER, BUILDING, WALK, STREET, ROUTE}
const MINI_SCALE := 0.48
const MAX_SCALE := 9.0
const SITE_LABEL_SCALE := 2.10
const SITE_LABEL_SIZE := 19
const SITE_LABEL_LIMIT := 14
const MOUSE := -99
# In world metres. The moving round map usually queries only a few cells.
const MAP_CELL := 192.0
const INDEX_MAX_CELLS := 32
const QUERY_MAX_CELLS := 64
var land: Node3D
var visitor: Node3D
var lines: Array[Dictionary] = []
var pins: Array[Dictionary] = []
# Authored game plots only; never merge them into OSM features or the moving public minimap.
var _home_chart:Array[Dictionary]=[]
var route_points := PackedVector2Array()
var extent := Rect2()
var map_center := Vector2.ZERO
var zoom := 1.0
var large := false
var close_button := Button.new()
var locate_button := Button.new()
var fingers := {}   # Only pointers acquired by this view, keyed by device finger index.
var swallowed := {} # Tails of active gestures after modal close.
var last_player := Vector2.INF
var last_facing := Vector2.ZERO
var elapsed := 0.0
var _map_cells: Dictionary = {}
var _map_overflow: Array[int] = []
var _map_all_ids: Array[int] = []
# One immutable candidate list for the last queried cell span. Polygon/line
# visibility and clipping still use the exact floating-point area every draw.
var _candidate_span := Rect2i()
var _candidate_valid := false
var _candidate_ids: Array[int] = []
var _mini_marker: Node2D
var _invoice_clock: RefCounted
var _invoice_pin := Vector2.INF

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A heading-only change does not invalidate any north-up cartography.
	# A separate CanvasItem lets Godot retain the terrain and road draw list
	# while preserving the marker's original 20 Hz sampling and exact pixels.
	_mini_marker = Node2D.new()
	_mini_marker.name = "MinimapHeading"
	add_child(_mini_marker)
	_mini_marker.draw.connect(_draw_mini_marker)
	_make_button(close_button, "CloseMap", "×", "Бастани харита", close_map)
	_make_button(locate_button, "LocatePlayer", "◎", "Ҷойи ман", locate_player)
	resized.connect(_layout)
	_layout()

func _make_button(btn: Button, id: String, caption: String, tip: String, action: Callable) -> void:
	btn.name = id
	btn.text = caption
	btn.tooltip_text = tip
	btn.accessibility_name = tip
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 36)
	btn.add_theme_color_override("font_color", INK)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#213c35")
	bg.border_color = Color("#6a897b")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(16)
	btn.add_theme_stylebox_override("normal", bg)
	btn.pressed.connect(action)
	add_child(btn)
	btn.hide()

func _layout() -> void:
	if is_instance_valid(_mini_marker): _mini_marker.queue_redraw()
	close_button.size = Vector2(62,62)
	close_button.position = Vector2(maxf(0,size.x-76),14)
	locate_button.size = Vector2(62,62)
	locate_button.position = Vector2(maxf(0,size.x-76),maxf(84,size.y-78))
	if large:
		zoom = maxf(zoom, _fit_zoom())
		_clamp_center()
	queue_redraw()

func setup(world: Node3D, actor: Node3D) -> void:
	land = world
	visitor = actor
	lines.clear()
	pins.clear()
	_home_chart.clear()
	if is_instance_valid(land) and is_instance_valid(land.get_node_or_null("DehbalandHouseholds")):
		for row:Dictionary in DehbalandHomes.data.sites:
			var ring:=_pairs(row.corners)
			if ring.size()!=4:continue
			ring.append(ring[0])
			var box:=Rect2(ring[0],Vector2.ZERO)
			for v:Vector2 in ring:box=box.expand(v)
			var apron:=_pairs([row.gate_xz,row.road_edge_xz])
			_home_chart.append({"number":int(row.address),"ring":ring,"walk":apron,"box":box.expand(apron[1]),"center":_pairs([row.pad_center_xz])[0]})
	_invoice_pin = Vector2.INF
	route_points.clear()
	var data: Dictionary = Village.data
	var hidden := {}
	var fits := {}
	for record in Fits.data.shells:
		fits[record.id] = record.outline
	for home in Homes.data.placements:
		hidden[home.source_id] = true
		_add(_pairs(home.lot_corners), Layer.BUILDING, 1, true)
		_add(_pairs([home.gate_xz,home.road_join_xz]), Layer.WALK,1.45)
	for site in Sites.data:
		for id in site.removed_ids:
			hidden[id] = true
		_add(_pairs(site.polygon), Layer.BUILDING, 1.2, true)
		_add(_pairs([site.gate,site.join]), Layer.WALK,1.7)
		pins.append({"p":_pairs([site.gate])[0], "label":site.label})
	for field in data.fields:
		_add(_pairs(field.polygon),Layer.FIELD,1,true)
	# Seasonal game drains, not a permanent open river or an administrative edge.
	for run in SWALE.LINES:_add(_pairs(run),Layer.FIELD,1.)
	for record in data.buildings:
		if not hidden.has(record.id):
			_add(_pairs(fits.get(record.id,record.footprint)),Layer.BUILDING,1,true)
	for row in WEST.DATA.data.buildings+QUARTER.data.buildings:
		_add(_pairs(row.footprint),Layer.BUILDING,1,true)
	var access_roads:Array=preload("res://game/yozgand/panj_access_decks.gd").district_roads(QUARTER.data.game_access)
	for road in WEST.combined_roads(data.roads)+QUARTER.data.roads+access_roads:
		_add(_pairs(road.points),Layer.STREET,road.width_m)
	if is_instance_valid(land) and is_instance_valid(land.get("corridor")):
		var c: Node3D = land.get("corridor")
		for v in c.frames:
			route_points.append(_xz(c.to_global(v)))
		for i in range(0,route_points.size()-1,28):
			_add(route_points.slice(i,mini(i+29,route_points.size())),Layer.ROUTE,5.8)
	# Reuse only background shells admitted by the gameplay corridor. Not every
	# candidate in the original GIS file is part of the mounted district.
	if is_instance_valid(land) and is_instance_valid(land.get("route_context")):
		var context: Node3D = land.get("route_context")
		for bin in context.bins.values():
			for house in bin.buildings:
				_add(_pairs(house.footprint),Layer.BUILDING,1,true)
		for feature in Roadside.data.polygon_features:
			if feature.kind=="farmland" and not feature.rings.is_empty():
				_add(_pairs(feature.rings[0]),Layer.FIELD,1,true)
	if is_instance_valid(land) and is_instance_valid(land.get("panj")):
		_add_panj(land.get("panj"))
	lines.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.layer<b.layer)
	_index_map_lines()
	if not lines.is_empty():
		extent = lines[0].box
		for line in lines:
			extent = extent.merge(line.box)
		extent = extent.grow(75)
	queue_redraw()

func _pair(v: Array) -> Vector2:
	return Vector2(v[0],v[1])

func _pairs(values: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for v in values:
		var q := _pair(v)
		result.append(_xz(land.to_global(Vector3(q.x,0,q.y))) if is_instance_valid(land) else q)
	return result

func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x,v.z)

func _add(points: PackedVector2Array, kind: int, width: float, closed:=false) -> void:
	if points.size()<2:
		return
	if closed and points[-1] != points[0]:
		points.append(points[0])
	var box := Rect2(points[0],Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	lines.append({"points":points,"box":box.grow(1),"layer":kind,"width":width})

func _town_point(town: Node3D,v: Vector3) -> Vector2:
	return _xz(town.to_global(v - town.LEGACY_ARRIVAL))

func _town_local_points(town:Node3D, ring:PackedVector2Array)->PackedVector2Array:
	var out:=PackedVector2Array()
	for p in ring:out.append(_xz(town.to_global(Vector3(p.x,0,p.y))))
	return out

func _add_panj(town: Node3D) -> void:
	if town.lower_homes_enabled:
		for i in LowerHomes.LOTS.size():
			_add(_town_local_points(town,LowerHomes.footprint(i)),Layer.BUILDING,1.0,true)
		var z:float=LowerHomes.STREET_Z
		_add(_town_local_points(town,PackedVector2Array([Vector2(LowerHomes.ENDS.x,z),Vector2(LowerHomes.ENDS.y,z)])),Layer.WALK,1.35)
		_add(_town_local_points(town,PackedVector2Array([LowerHomes.START,Vector2(0,z)])),Layer.WALK,1.12)
	for street in Rural.CHASHMASOR_STREETS:
		var points := PackedVector2Array()
		for p in street.points:
			points.append(_town_point(town,p))
		_add(points,Layer.STREET,street.width)
	for walk in Rural.CHASHMASOR_WALKS:
		var points := PackedVector2Array()
		for p in walk:
			points.append(_town_point(town,Vector3(p.x,92,p.y)))
		_add(points,Layer.WALK,1.5)
	_invoice_pin = _town_point(town, Rural.CHASHMASOR_BAZAAR.entrance)
	for site in [Rural.CHASHMASOR_SCHOOL,Rural.CHASHMASOR_PUBLIC_RECEPTION,Rural.CHASHMASOR_HOSPITAL,Rural.CHASHMASOR_BAZAAR,Rural.CHASHMASOR_PHARMACY,Rural.CHASHMASOR_SHOP]:
		# Some public destinations define only an entrance; do not infer a shell.
		pins.append({"p":_town_point(town,site.entrance),"label":site.name})
		if site.has("footprint"):
			var dim: Vector2 = site.footprint * .5
			var points := PackedVector2Array()
			for sign2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				var d: Vector2 = dim*sign2
				points.append(_town_point(town, site.position+Vector3(d.x,0,d.y).rotated(Vector3.UP,site.yaw)))
			_add(points,Layer.BUILDING,1.2,true)

# The optional errand is displayed only on the already-open full map.
# Market state remains authoritative; the map never changes, tracks or accepts work.
func bind_market_invoice(clock: RefCounted) -> void:
	_invoice_clock = clock
	queue_redraw()

func invoice_destination() -> Vector2:
	if not large or not is_instance_valid(_invoice_clock) or _invoice_clock.docket_day < 0:
		return Vector2.INF
	return _invoice_pin

func invoice_pin_pixel() -> Vector2:
	var destination:=invoice_destination()
	if not destination.is_finite(): return Vector2.INF
	var pin:=size*.5+(destination-map_center)*zoom
	var content:=Rect2(14,98,maxf(0.,size.x-28.),maxf(0.,size.y-153.))
	if not content.has_point(pin) or locate_button.get_rect().grow(9).has_point(pin):
		return Vector2.INF
	return pin

func player_point() -> Vector2:
	return _xz(visitor.global_position) if is_instance_valid(visitor) else Vector2.ZERO

func _facing() -> Vector2:
	if not is_instance_valid(visitor):
		return Vector2.UP
	var yaw: Variant = visitor.get("yaw")
	if yaw is float or yaw is int:
		return Vector2(-sin(yaw),-cos(yaw))
	return _xz(-visitor.global_transform.basis.z).normalized()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	elapsed += delta
	if elapsed < .05:
		return
	elapsed = 0
	var p := player_point()
	var f := _facing()
	var moved := p.distance_squared_to(last_player) > .09
	var turned := f.distance_squared_to(last_facing) > .001
	if moved or turned:
		# Preserve sub-threshold translation on frames that a turn already
		# invalidated. Only truly stationary north-up geometry is retained.
		if p != last_player or large: queue_redraw()
		last_player = p
		last_facing = f
		if not large: _mini_marker.queue_redraw()

func mini_radius() -> float:
	return clampf(minf(size.x,size.y)*.093,52,74)

func mini_center() -> Vector2:
	return Vector2.ONE*(mini_radius()+16)

func _fit_zoom() -> float:
	var space := Vector2(maxf(50,size.x-140),maxf(50,size.y-196))
	return clampf(minf(space.x/maxf(1,extent.size.x),space.y/maxf(1,extent.size.y)),.003,MAX_SCALE)

func is_large_open() -> bool:
	return large

func open_map() -> void:
	if large:
		return
	large = true
	_mini_marker.hide()
	map_center = extent.get_center() if extent.has_area() else player_point()
	zoom = _fit_zoom()
	mouse_filter = Control.MOUSE_FILTER_STOP
	close_button.show()
	locate_button.show()
	map_open_changed.emit(true)
	queue_redraw()

func close_map() -> void:
	if not large:
		return
	for id in fingers:
		swallowed[id]=true
	fingers.clear()
	large = false
	_mini_marker.show()
	_mini_marker.queue_redraw()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	close_button.hide()
	locate_button.hide()
	map_open_changed.emit(false)
	queue_redraw()

func locate_player() -> void:
	map_center=player_point()
	zoom=maxf(MINI_SCALE,zoom)
	queue_redraw()

func _clamp_center() -> void:
	if not extent.has_area():
		return
	# A half-view of margin permits inspecting the ends of the route.
	var extra := size*.4/maxf(.001,zoom)
	map_center=map_center.clamp(extent.position-extra,extent.end+extra)

func world_at(pixel: Vector2) -> Vector2:
	return map_center+(pixel-size*.5)/zoom

func _zoom_from(old_mid: Vector2,new_mid: Vector2,ratio: float) -> void:
	var anchor := world_at(old_mid)
	zoom = clampf(zoom*ratio,_fit_zoom(),maxf(MAX_SCALE,_fit_zoom()))
	map_center=anchor-(new_mid-size*.5)/zoom
	_clamp_center()
	queue_redraw()

func _pointer(id: int,phase: int,p: Vector2) -> bool:
	if swallowed.has(id):
		if phase==0:
			swallowed.erase(id)
		else:
			if phase==2 or phase==3:
				swallowed.erase(id)
			return true
	if phase==0:
		if not large and p.distance_to(mini_center())>mini_radius():
			return false
		var op := "map" if large else "mini"
		if large and close_button.get_rect().has_point(p):
			op="close"
		elif large and locate_button.get_rect().has_point(p):
			op="locate"
		fingers[id]={"p":p,"start":p,"op":op,"dragged":false}
		return true
	if not fingers.has(id):
		return large
	var s: Dictionary=fingers[id]
	var before: Vector2=s.p
	if phase==3:
		fingers.erase(id)
		return true
	if p.distance_to(s.start)>14:
		s.dragged=true
	if phase==2:
		fingers.erase(id)
		if not s.dragged:
			if s.op=="mini" and not large and p.distance_to(mini_center())<=mini_radius():
				open_map()
			elif s.op=="close" and large and close_button.get_rect().has_point(p):
				close_button.pressed.emit()
			elif s.op=="locate" and large and locate_button.get_rect().has_point(p):
				locate_button.pressed.emit()
		return true
	s.p=p
	if s.op!="map" or not large:
		return true
	var ids: Array=[]
	for key in fingers:
		if fingers[key].op=="map":
			ids.append(key)
	if ids.size()==1:
		map_center-=(p-before)/zoom
		_clamp_center()
		queue_redraw()
	elif ids.size()>=2 and (id==ids[0] or id==ids[1]):
		var other: Vector2=fingers[ids[1] if id==ids[0] else ids[0]].p
		var old_dist:=before.distance_to(other)
		if old_dist>2 and p.distance_to(other)>2:
			_zoom_from((before+other)*.5,(p+other)*.5,p.distance_to(other)/old_dist)
	return true

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var consumed := false
	if event is InputEventScreenTouch:
		var e := make_input_local(event) as InputEventScreenTouch
		consumed=_pointer(e.index,3 if e.canceled else (0 if e.pressed else 2),e.position)
	elif event is InputEventScreenDrag:
		var e := make_input_local(event) as InputEventScreenDrag
		consumed=_pointer(e.index,1,e.position)
	elif event is InputEventMouse:
		var e := make_input_local(event) as InputEventMouse
		# Android may synthesize both touch and mouse events for one finger.
		if e.device==InputEvent.DEVICE_ID_EMULATION:
			consumed=large or not fingers.is_empty() or e.position.distance_to(mini_center())<=mini_radius()
		elif e is InputEventMouseButton:
			if e.button_index==MOUSE_BUTTON_LEFT:
				consumed=_pointer(MOUSE,0 if e.pressed else 2,e.position)
			elif large and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				_zoom_from(e.position,e.position,1.3 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.3)
				consumed=true
			else:
				consumed=large
		elif e is InputEventMouseMotion:
			consumed=_pointer(MOUSE,1,e.position)
	elif large and event is InputEventKey and event.is_action_pressed("ui_cancel"):
		close_map()
		consumed=true
	if consumed:
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT or (what==NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		fingers.clear()
		swallowed.clear()

func _map_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / MAP_CELL), floori(p.y / MAP_CELL))

func _index_map_lines() -> void:
	_candidate_valid = false
	_candidate_ids = []
	_map_cells.clear()
	_map_overflow.clear()
	_map_all_ids.clear()
	for i in lines.size():
		_map_all_ids.append(i)
		var box: Rect2 = lines[i].box
		var lo := _map_cell(box.position)
		var hi := _map_cell(box.end)
		if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) > INDEX_MAX_CELLS:
			_map_overflow.append(i)
			continue
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var cell := Vector2i(x, y)
				if not _map_cells.has(cell):
					_map_cells[cell] = []
				var bucket: Array = _map_cells[cell]
				bucket.append(i)

func _map_line_ids(area: Rect2) -> Array[int]:
	# Include the end bucket: the final test uses intersects(include_borders=true).
	var lo := _map_cell(area.position)
	var hi := _map_cell(area.end)
	if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) > QUERY_MAX_CELLS:
		return _map_all_ids
	var span := Rect2i(lo, hi - lo + Vector2i.ONE)
	if _candidate_valid and span == _candidate_span: return _candidate_ids
	var selected: Array[int] = []
	var seen := {}
	for i in _map_overflow:
		seen[i] = true
		selected.append(i)
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var cell := Vector2i(x, y)
			if not _map_cells.has(cell):
				continue
			for i: int in _map_cells[cell]:
				if not seen.has(i):
					seen[i] = true
					selected.append(i)
	selected.sort() # Original layer/draw order, including equal-layer entries.
	_candidate_ids = selected
	_candidate_span = span
	_candidate_valid = true
	return selected

func _draw() -> void:
	if not is_instance_valid(visitor) or size.x<1:
		return
	var centre:=size*.5 if large else mini_center()
	var origin:=map_center if large else player_point()
	var scale_m:=zoom if large else MINI_SCALE
	var r:=mini_radius()
	if large:
		draw_rect(Rect2(Vector2.ZERO,size),BASE)
	else:
		draw_circle(centre+Vector2(0,3),r+3,Color("#10231ecf"),true,-1,true)
		draw_circle(centre,r,BASE,true,-1,true)
	var halfview: Vector2=(size*.5 if large else Vector2.ONE*r)/scale_m
	var area:=Rect2(origin-halfview,halfview*2)
	# Keep painter order; batch only adjacent strokes with the exact same finish.
	var mini_strokes := PackedVector2Array()
	var previous_kind := -1
	var previous_width := 0.0
	for line_id in _map_line_ids(area):
		var line: Dictionary = lines[line_id]
		var kind: int=line.layer
		if not area.intersects(line.box,true) or ((kind == Layer.BUILDING or kind == Layer.WALK) and scale_m < .15):
			continue
		var raw: PackedVector2Array=line.points
		var width:=clampf(line.width*scale_m,2.8 if kind==Layer.ROUTE else 1.,8.0 if kind>=Layer.STREET else 3.)
		if large:
			var translated:=PackedVector2Array()
			translated.resize(raw.size())
			for i in raw.size():
				translated[i]=centre+(raw[i]-origin)*scale_m
			draw_polyline(translated,COLORS[kind],width,true)
		else:
			var box: Rect2 = line.box
			# Rects enclose each original point with a one-metre guard. A gap means
			# the old centreline-circle clipping could not have emitted a stroke.
			var radius := r-3.
			var closest := origin.clamp(box.position,box.end)
			if (closest-origin).length_squared()*scale_m*scale_m > (radius+.1)*(radius+.1):
				continue
			if previous_kind!=kind or previous_width!=width:
				if not mini_strokes.is_empty():
					draw_multiline(mini_strokes,COLORS[previous_kind],previous_width,true)
					mini_strokes.clear()
				previous_kind=kind
				previous_width=width
			var farthest := (box.position-origin).abs().max((box.end-origin).abs())*scale_m
			var enclosed := farthest.length_squared() < (radius-.1)*(radius-.1)
			var a := (raw[0]-origin)*scale_m
			for i in range(1,raw.size()):
				var b := (raw[i]-origin)*scale_m
				if enclosed:
					# A disk is convex: all segments of this polyline are inside.
					# Retain the stock endpoint operation order and its tiny-line guard.
					var d := b-a
					if d.length_squared()>=.000001:
						mini_strokes.append(centre+a)
						mini_strokes.append(centre+a+d)
				else:
					_append_circle_line(mini_strokes,centre,a,b,radius)
				a=b
	if not mini_strokes.is_empty():
		draw_multiline(mini_strokes,COLORS[previous_kind],previous_width,true)
	var font := get_theme_default_font()
	if large:
		var homes:=_visible_home_plots(area,scale_m)
		for plot:Dictionary in homes:
			var outline:=PackedVector2Array()
			for point:Vector2 in plot.ring:outline.append(centre+(point-origin)*scale_m)
			draw_polyline(outline,COLORS[Layer.BUILDING],clampf(scale_m,.9,2.),true)
			draw_line(centre+(plot.walk[0]-origin)*scale_m,centre+(plot.walk[1]-origin)*scale_m,COLORS[Layer.WALK],clampf(1.1*scale_m,1.,2.5),true)
		if zoom>=1.15:
			for pin in pins:
				var v: Vector2=centre+(pin.p-origin)*scale_m
				if Rect2(16,90,maxf(0,size.x-44),maxf(0,size.y-176)).has_point(v):
					draw_circle(v,3,Color("#d3dcba"),true,-1,true)
		var town_bounds:Array[Rect2]=[]
		if route_points.size()>1:
			for town:Array in [[route_points[0],"Ёзғанд"],[route_points[-1],"Панҷ"]]:
				var point:=centre+(Vector2(town[0])-origin)*scale_m
				_town_name(font,point,town[1])
				town_bounds.append(Rect2(point+Vector2(-7,-32),Vector2(115,42)))
		var civic_labels:=_site_labels(font,centre,origin,scale_m,town_bounds)
		for row:Dictionary in civic_labels:
			draw_rect(row.box,Color("#172622ed"))
			draw_string(font,row.at,row.label,HORIZONTAL_ALIGNMENT_LEFT,-1,SITE_LABEL_SIZE,Color("#fff5d8"))
		var blocked:Array[Rect2]=town_bounds.duplicate()
		for row:Dictionary in civic_labels:blocked.append(row.box)
		blocked.append(Rect2(centre+(player_point()-origin)*scale_m-Vector2(14,14),Vector2(28,28)))
		var inv:=invoice_pin_pixel()
		if inv.is_finite():blocked.append(Rect2(inv-Vector2(15,15),Vector2(30,30)))
		for label:Dictionary in _home_numbers(homes,font,centre,origin,scale_m,blocked):
			draw_string_outline(font,label.at,label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,15,3,BASE)
			draw_string(font,label.at,label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,15,INK)
	var invoice:=invoice_pin_pixel()
	if invoice.is_finite():
		draw_circle(invoice,13.,BASE,true,-1.,true)
		draw_colored_polygon(PackedVector2Array([invoice+Vector2(0,-10),invoice+Vector2(9,0),
			invoice+Vector2(0,10),invoice+Vector2(-9,0)]),INVOICE_GOLD)
		draw_line(invoice+Vector2(-4,-2),invoice+Vector2(0,2),BASE,1.8,true)
		draw_line(invoice+Vector2(0,2),invoice+Vector2(4,-2),BASE,1.8,true)
	var marker:=centre+(player_point()-origin)*scale_m
	if large and Rect2(Vector2.ZERO,size).has_point(marker):
		_marker(self,marker)
	if large:
		draw_rect(Rect2(0,0,size.x,82),Color("#172e29f3"))
		draw_string(font,Vector2(22,34),"Харитаи ноҳия",HORIZONTAL_ALIGNMENT_LEFT,maxf(20,size.x-112),25,INK)
		var has_invoice:=invoice_destination().is_finite()
		var subtitle:="♦ Варақаи бор: бозори Панҷ" if has_invoice else "ЁЗҒАНД   /   ПАНҶ"
		draw_string(font,Vector2(23,61),subtitle,HORIZONTAL_ALIGNMENT_LEFT,maxf(20,size.x-112),16,INVOICE_GOLD if has_invoice else MUTED)
		var legend: String="●  Шумо     ━  Роҳи асосӣ"
		draw_string_outline(font,Vector2(20,size.y-23),legend,HORIZONTAL_ALIGNMENT_LEFT,-1,17,4,BASE)
		draw_string(font,Vector2(20,size.y-23),legend,HORIZONTAL_ALIGNMENT_LEFT,-1,17,INK)
		var credit:="© OpenStreetMap contributors · Microsoft"
		var credit_pos:=Vector2(20,size.y-5)
		draw_string_outline(font,credit_pos,credit,HORIZONTAL_ALIGNMENT_LEFT,maxf(size.x-110,60),12,3,BASE)
		draw_string(font,credit_pos,credit,HORIZONTAL_ALIGNMENT_LEFT,maxf(size.x-110,60),12,MUTED)
	else:
		draw_arc(centre,r,0,TAU,100,Color("#a8c2af"),2.2,true)
		draw_string_outline(font,centre+Vector2(-6,-r+18),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,15,3,BASE)
		draw_string(font,centre+Vector2(-6,-r+18),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,15,INK)

# Read-only overlay, drawn only on the open map at neighborhood zoom.
# Rings correspond to the fictional plotted yard, not a surveyed building or title.
func _visible_home_plots(area:Rect2,scale_m:float)->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	if not large or scale_m<HOMESTEAD_OUTLINE_ZOOM:return out
	for plot:Dictionary in _home_chart:
		if area.intersects(plot.box,true):out.append(plot)
	return out

func _home_numbers(plots:Array[Dictionary],font:Font,centre:Vector2,origin:Vector2,scale_m:float,blocked:Array[Rect2])->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	if not large or scale_m<HOMESTEAD_NUMBER_ZOOM:return out
	var area:=Rect2(12,89,maxf(0.,size.x-24.),maxf(0.,size.y-144.))
	var used:Array[Rect2]=blocked.duplicate();used.append(locate_button.get_rect().grow(6));used.append(close_button.get_rect().grow(6))
	for p:Dictionary in plots:
		var text:="№"+str(p.number)
		var mid:Vector2=centre+(p.center-origin)*scale_m
		var w:=ceilf(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x)+4.
		var box:=Rect2(mid-Vector2(w*.5,10.),Vector2(w,20.))
		if not area.encloses(box) or used.any(func(r:Rect2)->bool:return r.intersects(box)):continue
		used.append(box.grow(3))
		out.append({"text":text,"box":box,"at":box.position+Vector2(2,15)})
	return out

# Fit labels in native 2D canvas space, not in the world render target.
# Protect map chrome and already-visible labels; the tiny minimap stays quiet.
func _site_labels(font:Font,centre:Vector2,origin:Vector2,scale_m:float,blocked:Array[Rect2])->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	if scale_m<SITE_LABEL_SCALE:return result
	var area:=Rect2(10,89,maxf(0,size.x-24),maxf(0,size.y-141))
	var taken:Array[Rect2]=blocked.duplicate()
	taken.append(locate_button.get_rect().grow(7))
	var possible:Array[Dictionary]=[]
	for pin in pins:
		var p:Vector2=centre+(pin.p-origin)*scale_m
		if area.has_point(p):possible.append({"p":p,"label":pin.label,"distance":p.distance_squared_to(centre)})
	possible.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.distance<b.distance)
	for pin in possible:
		if result.size()>=SITE_LABEL_LIMIT:break
		var p:Vector2=pin.p
		var width:=ceilf(font.get_string_size(pin.label,HORIZONTAL_ALIGNMENT_LEFT,-1,SITE_LABEL_SIZE).x)+14.0
		for at:Vector2 in [p+Vector2(7,-29),p+Vector2(7,6),p+Vector2(-width-7,-29),p+Vector2(-width-7,6)]:
			var box:=Rect2(at,Vector2(width,28))
			if not area.encloses(box) or taken.any(func(r:Rect2)->bool:return r.intersects(box)):
				continue
			taken.append(box.grow(3))
			result.append({"box":box,"at":at+Vector2(7,20),"label":pin.label})
			break
	return result

func _town_name(font: Font,p: Vector2,label: String) -> void:
	if not Rect2(-6,83,size.x+12,maxf(0,size.y-105)).has_point(p):
		return
	draw_circle(p,4,Color("#f6cd76"),true,-1,true)
	var x:=clampf(p.x+12,8,maxf(8,size.x-85))
	var where:=Vector2(x,p.y-9)
	draw_string_outline(font,where,label,HORIZONTAL_ALIGNMENT_LEFT,-1,19,4,BASE)
	draw_string(font,where,label,HORIZONTAL_ALIGNMENT_LEFT,-1,19,INK)

func _draw_mini_marker() -> void:
	if not large and is_instance_valid(visitor) and size.x >= 1: _marker(_mini_marker,mini_center())

func _marker(target: CanvasItem,p: Vector2) -> void:
	var forward:=_facing()
	if forward.is_zero_approx():
		forward=Vector2.UP
	var right:=Vector2(-forward.y,forward.x)
	target.draw_circle(p,12,Color("#102821df"),true,-1,true)
	target.draw_circle(p,9.3,Color("#eaf9e9"),true,-1,true)
	target.draw_circle(p,6.6,AQUA,true,-1,true)
	target.draw_colored_polygon(PackedVector2Array([p+forward*17,p+forward*6-right*5,p+forward*6+right*5]),AQUA)

func _append_circle_line(strokes: PackedVector2Array,center: Vector2,a: Vector2,b: Vector2,r: float) -> void:
	# Clip both endpoints, including a segment passing through with BOTH ends outside.
	var d:=b-a
	var dd:=d.length_squared()
	if dd<.000001:
		return
	var u:=-a.dot(d)/dd
	var across:=r*r-(a+d*u).length_squared()
	if across<=0:
		return
	var span:=sqrt(across/dd)
	var lo:=maxf(0,u-span)
	var hi:=minf(1,u+span)
	if hi>lo:
		strokes.append(center+a+d*lo)
		strokes.append(center+a+d*hi)
