extends Control
## The live OROM terrain coordinate system, rendered at interactive map scale.
signal selected(id: String)
const Shore = preload("res://game/shore.gd")
const Village = preload("res://game/village_layout.gd")
const Rural = preload("res://game/rural_layout.gd")
const Anchors = preload("res://game/rural_anchors.gd")
const TownPlan = preload("res://game/chashmasor_plan_map.gd")
const HERD_BUTTON := Rect2(20,23,170,62)
const SCHOOL_BUTTON := Rect2(204,23,170,62)
const HOSPITAL_BUTTON := Rect2(20,94,170,62)
const RECEPTION_BUTTON := Rect2(204,94,170,62)
const PHARMACY_BUTTON := Rect2(10,510,148,56)
const BAZAAR_BUTTON := Rect2(166,510,148,56)
const SHOP_BUTTON := Rect2(322,510,148,56)
const CIVIC_ZOOM := 3.5
const RECEPTION_SIZE := Vector2(6.2,8.64) # X/Z after the west-facing rotation.
# Use the same key for pin, shortcut, drawing and hit testing. Only show a
# shortcut when its point is present in the live district provider.
const CIVIC_KINDS := {
	"school": {"button":SCHOOL_BUTTON, "ink":Color("136462"), "fill":Color("639892"), "size":Vector2(8,14)},
	"public_reception": {"button":RECEPTION_BUTTON, "ink":Color("244f82"), "fill":Color("718ead"), "size":RECEPTION_SIZE},
	"hospital": {"button":HOSPITAL_BUTTON, "ink":Color("a02c54"), "fill":Color("cb899e"), "size":Rural.CHASHMASOR_HOSPITAL.footprint},
	"pharmacy": {"button":PHARMACY_BUTTON, "ink":Color("0a7044"), "fill":Color("8aba96"), "size":Rural.CHASHMASOR_PHARMACY.footprint},
	"bazaar": {"button":BAZAAR_BUTTON, "ink":Color("995018"), "fill":Color("d4a471"), "size":Rural.CHASHMASOR_BAZAAR.footprint},
	"shop": {"button":SHOP_BUTTON, "ink":Color("625096"), "fill":Color("aba0cc"), "size":Rural.CHASHMASOR_SHOP.footprint}
}
const SOUTH_FRONT := [Rural.CHASHMASOR_HOSPITAL, Rural.CHASHMASOR_PHARMACY, Rural.CHASHMASOR_SHOP]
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
var _town_anchors: Dictionary = {}
var plan_mode := false
var plan_selection: Dictionary = {}
var _town_plan: TownPlan
var _plan_restore: Dictionary = {}

func _plan() -> TownPlan:
	if _town_plan == null:
		_town_plan = TownPlan.new()
	return _town_plan

func toggle_town_plan() -> void:
	if plan_mode:
		leave_town_plan()
		return
	_plan_restore={"center":center,"zoom":zoom,"follow":follow}
	plan_mode=true
	plan_selection.clear()
	follow=false
	cancel_gesture()
	var extent:=_plan().bounds()
	zoom=clampf(minf((size.x-74)/extent.size.x,(size.y-226)/extent.size.y),.18,22.0)
	center=extent.get_center()+Vector2(0,-16.0/zoom)
	queue_redraw()

func leave_town_plan() -> void:
	if not plan_mode: return
	plan_mode=false
	plan_selection.clear()
	center=_plan_restore.center
	zoom=_plan_restore.zoom
	follow=_plan_restore.follow
	cancel_gesture()
	queue_redraw()

func is_town_plot(id: String) -> bool:
	if id != "chashmasor_service" and not id.begins_with("cha_home_"):
		return false
	return not _plan().plot_id(id).is_empty()

func planned_gate_route(point: Dictionary) -> Array[Vector3]:
	var plan := _plan()
	var id:=plan.plot_id(str(point.id))
	var path: Array[Vector3]=[player_position]
	if id.is_empty(): return path
	var gate:=plan.plot_node(id,"gate")
	var lane:=plan.plot_node(id,"lane")
	var origin:=plan.containing_plot(player_position)
	if not origin.is_empty():
		for at in plan.plot_route(player_position,origin,"gate"):
			_waypoint(path,at)
		if origin==id:
			_waypoint(path,gate)
			return path
		_waypoint(path,plan.plot_node(origin,"lane"))
	elif absf(player_position.x-lane.x)<=1.1 and player_position.z>=1483 and player_position.z<=1572:
		_waypoint(path,Vector3(lane.x,lane.y,player_position.z))
	elif absf(player_position.x-lane.x)<=38.0 and player_position.z>=1483 and player_position.z<=1579:
		# Reuse the collision-checked civic graph to leave the market,
		# nearby civic rooms and their accessible portals before crossing lanes.
		for at in _civic_path(Rural.CHASHMASOR_BAZAAR):
			_waypoint(path,at)
	else:
		for at in _route_for(lane):
			_waypoint(path,at)
	_waypoint(path,lane)
	_waypoint(path,gate)
	return path

func _axis(delta: Vector2) -> Vector2:
	return Vector2(delta.x,-delta.y) if plan_mode else delta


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
	return size*0.5 + _axis(at-center)*zoom

func map_to_world(at: Vector2) -> Vector2:
	return center + _axis(at-size*0.5)/zoom

func set_zoom(value: float, focus := Vector2(-1,-1)) -> void:
	var where := size*0.5 if focus.x < 0 else focus
	var anchor := map_to_world(where)
	zoom = clampf(value,0.18,22.0)
	center = anchor-_axis(where-size*0.5)/zoom
	queue_redraw()

func zoom_button(factor: float) -> void:
	var value := zoom*factor
	var focus := Vector2(-1,-1)
	# Keep each southern storefront and its approach in frame. Wheel and
	# two-finger gestures retain their own pointer-based anchors.
	if not plan_mode and not follow and maxf(zoom,value) > CIVIC_ZOOM:
		for site in SOUTH_FRONT:
			if destination != site.id: continue
			var turn: Vector3 = site.approach_turn
			var p := world_to_map(Vector2(turn.x,turn.z))
			if Rect2(Vector2.ZERO,size).has_point(p) and p.y > HOSPITAL_BUTTON.end.y:
				focus = p
			break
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
			center -= _axis(delta) / zoom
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
		center -= _axis(delta) / zoom
	else:
		# Move the old midpoint to the new midpoint, then scale there. Anchoring
		# on the moving finger instead slides the map under the stationary one.
		for index in _touches:
			if index == event.index:
				continue
			var other: Vector2 = _touches[index]
			var before := previous.distance_to(other)
			var after := event.position.distance_to(other)
			center -= _axis(delta) * 0.5 / zoom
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
	# Keep the whole township still when switching between its pins.
	center = Vector2(site.x,site.z)
	for village in Rural.VILLAGES:
		if village.region.has_point(Vector2i(center)):
			center = village.center
			break
	set_zoom(CIVIC_ZOOM)
	selected.emit(destination)

func _school_path(school: Dictionary) -> Array[Vector3]:
	return _civic_path(school)

func _hall_path(point: Dictionary) -> Array[Vector3]:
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
	if not east and _inside(point):
		path.assign([player_position,site+Vector3(4.0,0.14,0)])
	elif east and absf(player_position.x-site.x) <= RECEPTION_SIZE.x*0.5 and lateral <= RECEPTION_SIZE.y*0.5:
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
		path.append(player_position)
		for at in _route_for(link):
			_waypoint(path,at)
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

func _inside(site: Dictionary) -> bool:
	var half: Vector2 = CIVIC_KINDS[site.kind].size*0.5
	var p: Vector3 = player_position-site.position
	return absf(p.x) <= half.x and absf(p.z) <= half.y

func _join_frontage(path: Array[Vector3], target: Dictionary) -> bool:
	# All three southern entrances open on the same footway. Join it in
	# front of the rails, never by walking through a neighbouring shop.
	var here := player_position
	var link: Vector3 = Rural.CHASHMASOR_HOSPITAL.road_link
	var hospital := Rural.CHASHMASOR_HOSPITAL
	if here.z < link.z-3.0 or here.z > hospital.position.z+hospital.footprint.y*0.5+0.5 or absf(here.x-link.x) > 38.0:
		return false
	for site in SOUTH_FRONT:
		var entrance: Vector3 = site.entrance
		var door: Vector3 = site.doorway
		var delta: Vector3 = here-site.position
		var in_hall := _inside(site) and here.z >= door.z
		if site.kind != "hospital":
			# A shop's marker includes the canopy; the wall is inset.
			in_hall = in_hall and absf(delta.x) <= 4.0 and delta.z <= site.position.z-door.z
		var on_ramp := absf(here.x-entrance.x) <= 0.86 and here.z >= link.z and here.z <= door.z
		if not in_hall and not on_ramp: continue
		if in_hall and site.kind == "hospital":
			_hospital_exit(path,site.position,door)
		elif in_hall:
			# Clear the display cases on either side of the shop doorway.
			if absf(delta.x) > 0.72:
				_waypoint(path,Vector3(here.x,door.y,site.position.z))
				_waypoint(path,site.position)
			_waypoint(path,door)
		if site.id == target.id or here.z >= entrance.z:
			_waypoint(path,entrance)
		if site.id != target.id:
			_waypoint(path,site.approach_turn)
		return true
	var pharmacy := Rural.CHASHMASOR_PHARMACY
	var shop := Rural.CHASHMASOR_SHOP
	# Feed the pavement from the side passages rather than drawing a
	# horizontal line through a wall. Beyond the rear walls the spine is
	# reachable directly. The parking side uses the eastern passage.
	var west: float = hospital.position.x-hospital.footprint.x*0.5
	var gap: float = hospital.position.x+hospital.footprint.x*0.5
	var between: bool = here.x > gap and here.x < pharmacy.position.x-4.0
	var east: bool = here.x > shop.position.x+4.0
	var storefront: bool = here.x >= gap and here.z <= shop.entrance.z
	if here.z <= hospital.doorway.z or storefront or between or here.x < west or east:
		_waypoint(path,Vector3(here.x,link.y,link.z))
		return true
	return false

func _join_garden(path: Array[Vector3], target: Dictionary) -> bool:
	# Reuse the real homes' room, garden, gate and lane graph. In
	# particular, do not shortcut through the fence of the neighbouring lot.
	var hub: Vector3 = Rural.CHASHMASOR_BAZAAR.road_link
	var delta := player_position-hub
	if absf(delta.x) < 15.0 or absf(delta.z) < 15.0: return false
	for town in Rural.VILLAGES:
		if town.id != "chashmasor": continue
		for plot in town.homes + [{"id":town.id,"center":town.community}]:
			var frame := Anchors.frame(town,plot.center)
			var p := frame.affine_inverse()*player_position
			if absf(p.x) > 8.35 or p.z < -12.8 or p.z > 11.2: continue
			# The open strip between the two front benches leads straight
			# to the east lane. A visitor here need not cross town twice.
			if target.kind == "public_reception" and plot.center.x > hub.x and p.z < -6.6 and absf(p.x) < 0.65:
				return false
			if _town_anchors.is_empty():
				_town_anchors = Anchors.describe(town)
			for at in Anchors.route(_town_anchors,player_position,str(plot.id)+"_lane"):
				_waypoint(path,at)
			return true
	return false

func _join_spine(path: Array[Vector3]) -> void:
	# Local pedestrians use the two through-aisles and the marked crossings.
	# The old straight line south down the west lane now hits the pharmacy.
	var here := player_position
	var market := Rural.CHASHMASOR_BAZAAR
	var middle: Vector3 = market.position
	var hub: Vector3 = market.road_link
	for hall in [Rural.CHASHMASOR_SCHOOL,Rural.CHASHMASOR_PUBLIC_RECEPTION]:
		if _inside(hall):
			path.assign(_hall_path(hall))
			_waypoint(path,hub)
			return
	if absf(here.x-middle.x) <= 1.80:
		_waypoint(path,Vector3(middle.x,hub.y,here.z))
		return
	if absf(here.z-hub.z) < 1.5:
		_waypoint(path,hub)
		return
	var offset := here-middle
	if absf(offset.z) <= market.footprint.y*0.5:
		# Four stall islands leave two broad crossing axes. Follow a
		# stall's service aisle out through its gable before turning.
		if absf(offset.x) >= 10.2 or absf(offset.z) <= 1.52:
			_waypoint(path,Vector3(here.x,hub.y,middle.z))
			_waypoint(path,middle)
		elif absf(offset.z) < 6.52:
			var service_z := middle.z+signf(offset.z)*(3.368 if absf(offset.z)<4 else 4.632)
			_waypoint(path,Vector3(here.x,hub.y,service_z))
			_waypoint(path,Vector3(middle.x,hub.y,service_z))
		else:
			_waypoint(path,Vector3(middle.x,hub.y,here.z))
		return
	# Snap a garden gate to its actual crossing. The same data draws it.
	for walk in Rural.CHASHMASOR_WALKS:
		var start: Vector2 = walk.front()
		var end: Vector2 = walk.back()
		if is_equal_approx(end.x,hub.x) and absf(here.z-start.y) < 1.2 and absf(here.x-start.x) < 2.0:
			_waypoint(path,Vector3(start.x,hub.y,start.y))
			_waypoint(path,Vector3(end.x,hub.y,end.y))
			return
	# Use the clear civic crossing beside the park, not a cut through
	# its fountain, pergola or raised beds.
	if here.z > hub.z and here.z < hub.z+20.0 and absf(offset.x) >= 9.0:
		var side: Vector3 = Rural.CHASHMASOR_SCHOOL.road_link if offset.x < 0 else Rural.CHASHMASOR_PUBLIC_RECEPTION.road_link
		_waypoint(path,Vector3(side.x,side.y,here.z))
		_waypoint(path,side)
		_waypoint(path,hub)
	else:
		_waypoint(path,Vector3(hub.x,hub.y,here.z))

func _civic_path(point: Dictionary) -> Array[Vector3]:
	var path: Array[Vector3] = [player_position]
	var market := Rural.CHASHMASOR_BAZAAR
	var hub: Vector3 = market.road_link
	var link: Vector3 = Rural.CHASHMASOR_HOSPITAL.road_link
	var entry: Vector3 = point.entrance
	var south := point.has("approach_turn")
	var hall: bool = point.kind in ["school","public_reception"]
	var local := absf(player_position.x-hub.x) <= 38.0 and player_position.z >= link.z and player_position.z <= link.z+96.0
	if _join_frontage(path,point):
		var last: Vector3 = path.back()
		if south and Vector2(last.x,last.z).is_equal_approx(Vector2(entry.x,entry.z)):
			return path # No backtracking from a doorway or halfway up a ramp.
		if not south:
			_waypoint(path,link)
	elif not local:
		if hall:
			return _hall_path(point)
		for at in _route_for(link if south else entry):
			_waypoint(path,at)
	else:
		if not _join_garden(path,point):
			if hall and not _inside(market):
				var same_side: bool = (player_position.x-hub.x)*(entry.x-hub.x) >= 0.0
				if same_side and absf(player_position.z-hub.z) <= 26.0:
					return _hall_path(point)
			_join_spine(path)
		if south:
			_waypoint(path,link)
	if south:
		_waypoint(path,point.approach_turn)
	elif hall:
		_waypoint(path,hub)
		_waypoint(path,point.road_link)
	_waypoint(path,entry)
	return path

func _draw_civic_icon(at: Vector2, ink: Color, cutout: Color, kind: String) -> void:
	# Vector strokes keep the icon independent of emoji fonts.
	if kind == "pharmacy":
		draw_rect(Rect2(at-Vector2(3,9),Vector2(6,18)),ink)
		draw_rect(Rect2(at-Vector2(9,3),Vector2(18,6)),ink)
		return
	if kind == "shop":
		draw_arc(at+Vector2(0,-4),4.0,PI,TAU,12,ink,2.0,true)
		draw_rect(Rect2(at-Vector2(8,4),Vector2(16,12)),ink)
		draw_arc(at-Vector2(0,2),4.0,0,PI,12,cutout,1.6,true)
		return
	if kind == "bazaar":
		draw_rect(Rect2(at+Vector2(-8,0),Vector2(16,8)),ink)
		draw_rect(Rect2(at+Vector2(-6,2),Vector2(12,4)),cutout)
		draw_colored_polygon(PackedVector2Array([at+Vector2(-10,-2),at+Vector2(-7,-8),
			at+Vector2(7,-8),at+Vector2(10,-2)]),ink)
		for i in [-1,0,1]:
			draw_line(at+Vector2(i*4,-8),at+Vector2(i*5,-2),cutout,1.3,true)
		return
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
	var inset := title == Rural.CHASHMASOR_PHARMACY.name or title == Rural.CHASHMASOR_BAZAAR.name
	var width := _font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,16 if inset else 17).x
	# The three southern doors are level. Fan captions left, down and
	# right; do not obscure the user's ability to tap the two shop pins.
	if title == Rural.CHASHMASOR_PHARMACY.name:
		return Rect2(p+Vector2(22-width,22),Vector2(width+8,23))
	if title == Rural.CHASHMASOR_SHOP.name:
		return Rect2(p+Vector2(24,-12),Vector2(width+14,25))
	if title == Rural.CHASHMASOR_BAZAAR.name:
		return Rect2(p+Vector2(7,-46),Vector2(width+8,23))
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
		if zoom >= CIVIC_ZOOM-0.01 or active:
			var title := str(point.name)
			var label := _civic_label(p,title)
			draw_style_box(_civic_panel,label)
			var inset: bool = point.kind in ["pharmacy","bazaar"]
			var offset := Vector2(4,17) if inset else Vector2(7,18)
			draw_string(_font,label.position+offset,title,HORIZONTAL_ALIGNMENT_LEFT,-1,16 if inset else 17,ink)
			labels.append(label)
		labels.append(Rect2(p-Vector2(20,20),Vector2(40,40)))
	else:
		draw_circle(p,7,Color.WHITE)
		draw_circle(p,5,ink)

func _draw_civic_shortcut(point: Dictionary) -> void:
	var button: Rect2 = CIVIC_KINDS[point.kind].button
	var ink: Color = CIVIC_KINDS[point.kind].ink
	draw_style_box(_civic_panel,button)
	var middle := button.size.y*0.5
	_draw_civic_icon(button.position+Vector2(23,middle),ink,_civic_panel.bg_color,point.kind)
	draw_string(_font,button.position+Vector2(37,middle+7),str(point.name),HORIZONTAL_ALIGNMENT_CENTER,button.size.x-47,19 if button.size.x < 160 else 21,ink)

func _select(at: Vector2) -> void:
	# The physical phone routes touches over this viewport as raw screen
	# events, so reuse its drag/pinch-safe map tap rather than a mouse button.
	for button in _overlay_buttons:
		if not is_instance_valid(button) or not button.visible or button.disabled: continue
		if button.get_global_rect().has_point(global_position+at):
			button.pressed.emit()
			return
	if plan_mode:
		plan_selection=_plan().hit(self,at)
		selected.emit(destination)
		queue_redraw()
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
		if (zoom >= CIVIC_ZOOM-0.01 or destination == point.id) and point.get("kind") in CIVIC_KINDS and _civic_label(anchor,str(point.name)).has_point(at):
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

func _road_stroke(route: PackedVector2Array, half_width: float) -> void:
	if route.size() < 2: return
	draw_polyline(route,Color("b8aa88"),maxf(3.0,zoom*half_width*2.0),true)
	draw_polyline(route,Color("fbf4de"),maxf(1.5,zoom*half_width*1.4),true)

func _draw_roads() -> void:
	# ROADS still supplies terrain grades and long-distance *pedestrian*
	# routing. End its valley carriageway at the two bypass junctions.
	var first: Vector3 = Rural.CHASHMASOR_STREETS[0].points.front()
	var last: Vector3 = Rural.CHASHMASOR_STREETS[0].points.back()
	for road in Rural.ROADS + Rural.CHASHMASOR_STREETS:
		var line := PackedVector2Array()
		var split := false
		for at: Vector3 in road.points:
			if road.id == "valley" and at.z > first.z:
				if not split:
					line.append(world_to_map(Vector2(first.x,first.z)))
					_road_stroke(line,road.width)
					line = PackedVector2Array([world_to_map(Vector2(last.x,last.z))])
					split = true
				if at.z < last.z: continue
			line.append(world_to_map(Vector2(at.x,at.z)))
		_road_stroke(line,road.width)
	if zoom > 1.0:
		for walk in Rural.CHASHMASOR_WALKS:
			draw_line(world_to_map(walk.front()),world_to_map(walk.back()),Color("f6edd9"),maxf(2,zoom*1.65),true)

func _draw_market(site: Vector3, fill: Color) -> void:
	# Show four stall islands on a walkable plaza, not one solid roof
	# across the two through-aisles.
	var middle := Vector2(site.x,site.z)
	var full: Vector2 = Rural.CHASHMASOR_BAZAAR.footprint
	draw_rect(Rect2(world_to_map(middle-full*0.5),full*zoom),Color("f2e4ca"))
	for x in [-6,6]:
		for z in [-4,4]:
			var corner := world_to_map(middle+Vector2(x,z)-Vector2(4,2.15))
			draw_rect(Rect2(corner,Vector2(8,4.3)*zoom),fill)

func _draw() -> void:
	if plan_mode:
		_plan().draw(self,_font,plan_selection)
		return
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
	_draw_roads()
	for site in Rural.VILLAGES:
		if site.id != "chashmasor":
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
		if point.kind == "bazaar":
			_draw_market(site,CIVIC_KINDS[point.kind].fill)
			continue
		var corner := world_to_map(Vector2(site.x,site.z)-footprint*0.5)
		draw_rect(Rect2(corner,footprint*zoom),CIVIC_KINDS[point.kind].fill)
		var from := world_to_map(Vector2(link_at.x,link_at.z))
		var front := Vector2(site.x + signf(link_at.x-site.x)*footprint.x*0.5,site.z)
		if point.has("approach_turn"):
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
			var path: Array[Vector3]
			if target.get("kind") in CIVIC_KINDS:
				path=_civic_path(target)
			elif is_town_plot(str(target.id)):
				path=planned_gate_route(target)
			else:
				path=_route_for(at)
			var route:=PackedVector2Array()
			for p in path:route.append(world_to_map(Vector2(p.x,p.z)))
			if route.size()>1:
				draw_polyline(route,Color("428cd7"),4.0,true)
				if target.get("kind") in CIVIC_KINDS and zoom > 3.3:
					draw_circle(route[-1],5,Color("428cd7"))
					draw_circle(route[-1],2.5,Color.WHITE)
		else:
			for i in range(0,20,2): draw_line(person.lerp(there,float(i)/20),person.lerp(there,float(i+1)/20),Color("539cd4"),3,true)
	var labels: Array[Rect2]=[Rect2(person-Vector2(21,21),Vector2(42,42))]
	for item in civic:
		labels.append(CIVIC_KINDS[item.kind].button)
	for control in _overlay_buttons:
		if is_instance_valid(control) and control.visible:
			labels.append(Rect2(control.global_position-global_position,control.size))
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
				var overlap:=not Rect2(Vector2.ZERO,size).encloses(bounds)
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
	var scale_x := (size.x-scale_width)*0.5
	draw_line(Vector2(scale_x,size.y-40),Vector2(scale_x+scale_width,size.y-40),Color("41626a"),3)
	draw_string(_font,Vector2(scale_x-20,size.y-50),"%d м"%scale_metres,HORIZONTAL_ALIGNMENT_CENTER,scale_width+40,16,Color("41626a"))
	_draw_herd()
	for point in civic:
		_draw_civic_shortcut(point)
