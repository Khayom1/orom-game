extends Control
## Read-only OROM vehicle finder. Navigation grants neither a loan nor a seat.
## Lives in the handset Maps subpage; no separate process, GPS or LAN message.
const OWNER_NAMES := {"navruz":"Наврӯз", "bahrom":"Баҳром", "bog_aziz":"Азиз"}
const OWNER_PREFIX := "fleet-owner:"
const BLUE := Color("e3eef8")
const GREEN := Color("d9efe7")
var _ui: Control
var _previous: Dictionary
var _rows: Array[Dictionary] = []

static func title(car: RigidBody3D) -> String:
	match str(car.get_meta("vehicle_kind","")):
		"pass_wagon": return "«Гузар» · боми баланд"
		"utility_pickup": return "«Деҳқон» · пикап"
	return "«Сарбанд» · 4×4"

static func vehicle_pin(car: RigidBody3D) -> String:
	var id := str(car.get_meta("vehicle_id",""))
	return "vehicle" if id=="beach" else "vehicle:"+id

static func _owner_position(products: Node, owner_id: String) -> Vector3:
	# Match actual nearby actors first. Distant Aziz can be simulated by his
	# location record, without instantiating a village or waking the pickup.
	if not OWNER_NAMES.has(owner_id): return Vector3.INF
	var person: Node3D = products._owner_by_id(owner_id)
	if is_instance_valid(person) and person.is_inside_tree(): return person.global_position
	var life: Node = products.game.get("rural_life")
	if is_instance_valid(life):
		var state: Dictionary = life.records.get(owner_id,{})
		return state.get("position",Vector3.INF)
	return Vector3.INF

static func _fit(map: Control, start: Vector3, target: Vector3) -> void:
	var a := Vector2(start.x,start.z)
	var b := Vector2(target.x,target.z)
	var delta := (b-a).abs()
	map.follow = false
	map.center = (a+b)*0.5
	# Keep both markers inside, clear of the top/bottom bands of map controls.
	map.set_zoom(minf(10.0,minf((map.size.x-172)/maxf(delta.x,1.0),
		(map.size.y-234)/maxf(delta.y,1.0))))

static func resolve_owner(phone: Node, map: Control, places: Array[Dictionary]) -> void:
	# Only one selected NPC is tracked. Never turn a peer ID or shared
	# position into a resident. Ordinary map refresh does no fleet scanning.
	var destination: String = map.destination
	if not destination.begins_with(OWNER_PREFIX) or not is_instance_valid(phone.products): return
	var owner_id := destination.trim_prefix(OWNER_PREFIX)
	if not OWNER_NAMES.has(owner_id): return
	for car in phone.products.fleet:
		if str(car.get_meta("owner_id",""))!=owner_id: continue
		if car.guest_access:
			# Permission came from the normal authoritative loan flow.
			map.destination = vehicle_pin(car)
			_fit(map,phone.player.global_position,car.global_position)
		else:
			var at := _owner_position(phone.products,owner_id)
			if at.is_finite():
				places.append({"id":destination,"position":at,"name":OWNER_NAMES[owner_id]})
		return

func open(ui: Control) -> void:
	_ui = ui
	_previous = {"center":ui._map.center,"zoom":ui._map.zoom,
		"follow":ui._map.follow,"destination":ui._map.destination}
	# Reuse the phone's app lifecycle. With no MapView on this subpage,
	# physical touches are ordinary buttons, not pan/pinch contacts.
	ui._app_base("maps")
	ui.content.add_child(self)
	ui._fleet_page = self
	size = ui.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui._button(self,"‹  Ба харита",Rect2(211,61,174,56),restore,GREEN,20)
	ui._label(self,"Мошинҳо",Rect2(25,127,425,51),30)
	ui._label(self,"Барои мошини шахсӣ иҷозатро\nаз соҳиби он рӯ ба рӯ пурсед.",Rect2(26,179,424,64),20)
	for car in ui.phone.products.fleet:
		var y := 256+165*_rows.size()
		var owner_id := str(car.get_meta("owner_id",""))
		var owner_name := str(OWNER_NAMES.get(owner_id,""))
		ui._panel(self,Rect2(20,y,440,152),Color.WHITE,22)
		ui._label(self,title(car),Rect2(36,y+6,400,37),23)
		var status: Label = ui._label(self,"",Rect2(36,y+43,400,30),18,Color("476071"))
		var driver: Button
		if not owner_name.is_empty():
			driver = ui._button(self,"",Rect2(240,y+82,205,55),_route.bind(car,true),GREEN,18)
		var vehicle: Button = ui._button(self,"",Rect2(35,y+82,194 if driver else 410,55),
			_route.bind(car,false),BLUE,18)
		_rows.append({"car":car,"vehicle":vehicle,"driver":driver,"status":status,
			"owner_id":owner_id,"owner_name":owner_name})
	refresh()

func refresh() -> void:
	var start: Vector3 = _ui.phone.player.global_position
	for row in _rows:
		var car: RigidBody3D = row.car
		row.vehicle.text = "Мошин · %.0f м"%start.distance_to(car.global_position)
		var state := "Соҳил · бе иҷозати пешакӣ"
		if row.driver:
			var at := _owner_position(_ui.phone.products,row.owner_id)
			row.driver.disabled = not at.is_finite()
			row.driver.text = ("%s · %.0f м"%[row.owner_name,start.distance_to(at)]
				if at.is_finite() else row.owner_name+" · —")
			state = "Иҷозат доред" if car.guest_access else "Иҷозат лозим аст"
			row.driver.visible = not car.guest_access
			row.vehicle.size.x = 410 if car.guest_access else 194
		if is_instance_valid(car.occupants.get(0)) or car.movement_speed()>1.2:
			state = "Ҳоло дар истифода"
		row.status.text = state

func restore() -> void:
	_ui.open_app("maps")
	var map: Control = _ui._map
	map.follow = _previous.follow
	map.center = _previous.center
	map.set_zoom(_previous.zoom)
	map.destination = _previous.destination
	_ui._update_map()

func _route(car: RigidBody3D, owner: bool) -> void:
	var id := str(car.get_meta("owner_id",""))
	if car not in _ui.phone.products.fleet: return
	var at := _owner_position(_ui.phone.products,id) if owner else car.global_position
	if not at.is_finite():
		refresh()
		return
	_ui.open_app("maps")
	_ui._map.destination = OWNER_PREFIX+id if owner else vehicle_pin(car)
	_fit(_ui._map,_ui.phone.player.global_position,at)
	_ui._update_map()
