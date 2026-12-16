extends SceneTree
## Deferred stock observation witness, v3.4. No position/velocity mutation or input injection.
## The separately approved launcher must provide a fresh disposable profile, local seat, and exact project.
const Rural := preload("res://game/rural_layout.gd")
const Spine := preload("res://game/lr106_travel/travel_spine.gd")
const StockSUV := preload("res://game/vehicle.gd")
const StockBridge := preload("res://game/rural_bridge.gd")
const StockProduct := preload("res://game/product_world.gd")
const StockMain := preload("res://game/main.gd")
const StockPlayer := preload("res://game/player.gd")
const StockLan := preload("res://game/lan_session.gd")
const StockDistrict := preload("res://game/rural_world.gd")
const StockStream := preload("res://game/world_stream.gd")
const StockPhone := preload("res://game/phone.gd")
const StockControls := preload("res://game/touch_controls.gd")
const StockSettings := preload("res://game/settings_panel.gd")
const MAIN := "res://game/main.tscn"
const MODES := ["foot-round-trip-v3.5","suv-round-trip-v3.5"]
const MAIN_GD_SHA := "214dbdb57b1ee9d20f75eaf98da8b532790ecbe9179381c11b075fcf7f7dac28"
const MAIN_SCENE_SHA := "13f463450f5408db93899835898418533a2cd17bf8df976a8098c4fce02fed21"
const MARKER := ".orom-lr106-travel-v35-exclusive-fixture"
const CASE_SECONDS := [2100, 1200]
const MAX_REPORT_ROWS := 32
const FORWARD := [
	["sarband",Vector3(0,6.5,154),7.0],
	["north_join",Vector3(0,6.85,208),2.2],
	["bridge_shore",Vector3(-27.5704225352,9.9154929577,312.077464789),4.0],
	["bridge_lower",Vector3(-83.2352941176,14.3455882353,402.352941176),4.0],
	["bogiston",Vector3(-250,34,800),6.0],
	["chikal_north_enter",Vector3(-251.6,34,789.6),1.9],
	["chikal_north_plot_pass_out",Vector3(-279,34,789.6),1.55],
	["chikal_bend_out",Vector3(-294.1250000000,33.9862133905,794.6982558140),1.7],
	["chikal_orchard_split",Vector3(-308.0000000000,33.5116279070,799.1860465116),1.75],
	["chikal_bend_back",Vector3(-294.1250000000,33.9862133905,794.6982558140),1.7],
	["chikal_north_plot_pass_back",Vector3(-279,34,789.6),1.55],
	["chikal_north_exit",Vector3(-251.6,34,789.6),1.9],
	["bridge_valley",Vector3(-147.7,41.9826086957,999.791304348),4.0],
	["chashmasor",Vector3(280,92,1530),8.0],
	["debland_spur_outer",Vector3(320,92,1533),2.2],
	["debland_spur_return",Vector3(280,92,1530),8.0]
]
const RETURN := [
	["debland_spur_outer",Vector3(320,92,1533),2.2],
	["chashmasor",Vector3(280,92,1530),8.0],
	["bridge_valley",Vector3(-147.7,41.9826086957,999.791304348),4.0],
	["chikal_north_enter",Vector3(-251.6,34,789.6),1.9],
	["chikal_north_plot_pass_out",Vector3(-279,34,789.6),1.55],
	["chikal_bend_out",Vector3(-294.1250000000,33.9862133905,794.6982558140),1.7],
	["chikal_orchard_split",Vector3(-308.0000000000,33.5116279070,799.1860465116),1.75],
	["chikal_bend_back",Vector3(-294.1250000000,33.9862133905,794.6982558140),1.7],
	["chikal_north_plot_pass_back",Vector3(-279,34,789.6),1.55],
	["chikal_north_exit",Vector3(-251.6,34,789.6),1.9],
	["bogiston",Vector3(-250,34,800),6.0],
	["bridge_lower",Vector3(-83.2352941176,14.3455882353,402.352941176),4.0],
	["bridge_shore",Vector3(-27.5704225352,9.9154929577,312.077464789),4.0],
	["north_join",Vector3(0,6.85,208),2.2],
	["sarband",Vector3(0,6.5,154),7.0]
]
var _game: Node3D
var _district: Node3D
var _stream: Node3D
var _lan: Node
var _viewport: Viewport
var _world_3d: World3D
var _space_rid: RID
var _player_rid: RID
var _suv_rid: RID
var _sample: Dictionary = {}
var _controls: Control
var _settings: Control
var _hud_layer: CanvasLayer
var _phone: Node3D
var _pivot: Node3D
var _spring: SpringArm3D
var _foot_camera: Camera3D
var _suv_camera: Camera3D
var _player: CharacterBody3D
var _products: Node
var _designated_suv: RigidBody3D
var _case: int = -1
var _started := false
var _done := false
var _interrupted := false
var _scene_id := 0
var _actor: Node3D
var _boot_frame := 0
var _records: Array[Dictionary] = []
var _waypoint := 0
var _metres := 0.0
var _last_pos := Vector3.ZERO
var _last_frame := -1
var _last_attempt_frame := -1
var _attempt_consumed := true
# An attempted entry that loses evidence cannot mint a replacement during
# its rejected frame. This is scratch provenance, not accepted telemetry.
var _entry_tainted_frame := -1
var _moving := 0
var _supported := 0
var _gravel_samples := 0
var _bridge_samples := 0
var _chikal_strict_motion_frames := 0
var _chikal_strict_support_frames := 0
var _inside_chikal_observation := false
var _maximum_step := 0.0
var _saw_trunk_bridges: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _notification(what: int) -> void:
	if _started and not _done and what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_interrupted = true

func _hex64(s: String) -> bool:
	if s.length() != 64 or s == "0".repeat(64):
		return false
	for i: int in s.length():
		if not "0123456789abcdef".contains(s[i]):
			return false
	return true

func _seat_ok() -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or args[0] not in MODES or DisplayServer.get_name()=="headless" \
			or Engine.get_version_info().string != "4.6.3-stable (official)" or not Engine.get_write_movie_path().is_empty():
		return false
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with("--fixed-fps") or arg.begins_with("--headless"):
			return false
	var home: String = OS.get_environment("OROM_LR106_TRAVEL_FIXTURE_HOME")
	var nonce: String = OS.get_environment("OROM_LR106_TRAVEL_FIXTURE_NONCE")
	if home.is_empty() or not home.begins_with("/") or home.simplify_path()!=home or home!=OS.get_user_data_dir().simplify_path() \
			or not _hex64(nonce) or not _hex64(OS.get_environment("OROM_LR106_TRAVEL_LAUNCHER_RECEIPT")) \
			or OS.get_environment("OROM_LR106_TRAVEL_FIXTURE_MODE")!=args[0]:
		return false
	var d := DirAccess.open("user://")
	if d==null:
		return false
	d.include_hidden=true
	d.include_navigational=false
	if d.get_files()!=PackedStringArray([MARKER]) or not d.get_directories().is_empty() or d.is_link(MARKER):
		return false
	var f := FileAccess.open("user://"+MARKER,FileAccess.READ)
	if f==null or f.get_length()!=64 or f.get_buffer(64).get_string_from_utf8()!=nonce:
		return false
	_case=MODES.find(args[0])
	return FileAccess.get_sha256(MAIN)==MAIN_SCENE_SHA and FileAccess.get_sha256("res://game/main.gd")==MAIN_GD_SHA

func _near(at: Vector3, center: Vector3, radius: float) -> bool:
	return Vector2(at.x,at.z).distance_to(Vector2(center.x,center.z))<=radius and absf(at.y-center.y)<=2.0

func _linked(node: Node, parent_node: Node) -> bool:
	return is_instance_valid(node) and not node.is_queued_for_deletion() and node.is_inside_tree() \
		and node.get_tree()==self and node.get_viewport()==_viewport and node.get_parent()==parent_node

func _in_scene(node: Node3D, parent_node: Node) -> bool:
	return _linked(node,parent_node) and node.get_world_3d()==_world_3d

func _in_space(body: PhysicsBody3D, expected: RID) -> bool:
	return is_instance_valid(body) and expected.is_valid() and body.get_rid()==expected \
		and PhysicsServer3D.body_get_space(expected)==_space_rid \
		and PhysicsServer3D.body_get_object_instance_id(expected)==body.get_instance_id()

func _active_graph(world: Node) -> bool:
	# Never dereference an old/null district, even if its stream is still in use.
	if not is_instance_valid(world) or world!=_district or Engine.get_main_loop()!=self \
			or not is_instance_valid(_viewport) or _viewport!=root or _viewport.is_queued_for_deletion() \
			or not _viewport.is_inside_tree() or _viewport.get_tree()!=self \
			or not is_instance_valid(_world_3d) or _viewport.find_world_3d()!=_world_3d \
			or not _space_rid.is_valid() or _world_3d.space!=_space_rid:
		return false
	if not _in_scene(_game,_viewport) or current_scene!=_game or _game.get_instance_id()!=_scene_id \
			or _game.get_script()!=StockMain or not _in_scene(_district,_game) or not _in_scene(_stream,_game) \
			or _game.get("rural_world")!=_district or _game.get("world_stream")!=_stream \
			or _district.get_script()!=StockDistrict or _stream.get_script()!=StockStream \
			or _district.get("stream")!=_stream or not is_same(_stream.get("_configured"),true) \
			or not is_same(_stream.get("_closing"),false):
		return false
	if not _in_scene(_player,_game) or _game.get("player")!=_player or _district.get("player")!=_player \
			or _player.get_script()!=StockPlayer or not _in_space(_player,_player_rid) \
			or not _linked(_products,_game) or _game.get("products")!=_products \
			or _products.get("game")!=_game or _products.get_script()!=StockProduct \
			or not _linked(_lan,_products) or _products.get("lan")!=_lan or _lan.get_script()!=StockLan:
		return false
	if _case==0:
		return true
	var fleet: Variant = _products.get("fleet")
	return _case==1 and _in_scene(_designated_suv,_game) and _in_space(_designated_suv,_suv_rid) \
		and _designated_suv.get_script()==StockSUV and fleet is Array and not fleet.is_empty() and fleet[0]==_designated_suv

func _offline() -> bool:
	return _active_graph(_district) and not _interrupted and not paused and DisplayServer.window_is_focused() \
		and Engine.time_scale==1.0 and is_same(_game.get("initialized"),true) \
		and _lan.get("state")=="offline" and _lan.get("_enet")==null and is_same(_lan.get("microphone_enabled"),false)

func _stock_input_ready(mover: Node3D) -> bool:
	# Exact scene/readiness and camera eligibility, not input-event or rendered proof.
	if not _linked(_hud_layer,_game) or not _linked(_controls,_hud_layer) or not _linked(_settings,_hud_layer) \
			or _game.get("controls")!=_controls or _player.get("controls")!=_controls or _game.get("settings_panel")!=_settings \
			or _controls.get_script()!=StockControls or _settings.get_script()!=StockSettings or _settings.visible \
			or not _in_scene(_phone,_game) or _products.get("phone")!=_phone or _phone.get_script()!=StockPhone \
			or not is_same(_phone.get("focus_mode"),false) or not is_same(_products.get("_ready_complete"),true) \
			or not is_same(_products.get("_paused"),false) or not is_same(_products.get("_application_paused"),false) \
			or not is_same(_products.get("_application_focused"),true) or not is_same(_products.get("transition"),false) \
			or not is_same(_controls.get("enabled"),true) or not is_same(_controls.get("phone_focus"),false):
		return false
	var ready: Variant = _player.get("terrain_ready")
	if not ready is Callable or not ready.is_valid() or ready!=Callable(_district,&"is_ground_ready") \
			or ready.get_object()!=_district or ready.get_method()!=&"is_ground_ready":
		return false
	var selected: Camera3D
	if _case==0:
		if mover!=_player or not is_same(_controls.get("vehicle_mode"),false) or not is_same(_controls.get("driver_controls"),false) \
				or _products.get("seat")>=0 or not is_same(_player.get("enabled"),true) or not is_same(_player.get("sitting"),false) \
				or not _in_scene(_pivot,_player) or _player.get("pivot")!=_pivot or not _in_scene(_spring,_pivot) \
				or _player.get("spring_arm")!=_spring or not _in_scene(_foot_camera,_spring) or _player.get("camera")!=_foot_camera:
			return false
		selected=_foot_camera
	else:
		if mover!=_designated_suv or not is_same(_controls.get("vehicle_mode"),true) or not is_same(_controls.get("driver_controls"),true) \
				or not is_same(_products.get("seat"),0) or _products.get("vehicle")!=_designated_suv \
				or not _in_scene(_suv_camera,_game) or _products.get("car_camera")!=_suv_camera:
			return false
		selected=_suv_camera
	return selected.is_current() and selected==_game.get("camera") and selected==_viewport.get_camera_3d()

func _cell_key(at: Vector3) -> Vector2i:
	# Same offset and floor rule as #90; do not ask a callback for its own expected key.
	return Vector2i(floori((at.x-Rural.BOUNDS.position.x)/StockStream.CELL_SIZE),
		floori((at.z-Rural.BOUNDS.position.y)/StockStream.CELL_SIZE))

func _registered_shape(body: StaticBody3D, heightmap: bool) -> CollisionShape3D:
	if body.get_child_count(true)!=1 or body.collision_layer!=1 or body.collision_mask!=0 \
			or not _in_space(body,body.get_rid()) or PhysicsServer3D.body_get_shape_count(body.get_rid())!=1 \
			or PhysicsServer3D.body_get_collision_layer(body.get_rid())!=body.collision_layer \
			or PhysicsServer3D.body_get_collision_mask(body.get_rid())!=body.collision_mask:
		return null
	var owners := body.get_shape_owners()
	if owners.size()!=1:
		return null
	var owner_id: int = owners[0]
	if body.shape_owner_get_shape_count(owner_id)!=1 or body.shape_owner_get_shape_index(owner_id,0)!=0 \
			or body.shape_find_owner(0)!=owner_id or body.is_shape_owner_disabled(owner_id):
		return null
	var collider := body.get_child(0,true) as CollisionShape3D
	if not _in_scene(collider,body) or collider.disabled or collider!=body.shape_owner_get_owner(owner_id) \
			or not is_instance_valid(collider.shape) or not collider.shape.get_rid().is_valid() \
			or body.shape_owner_get_shape(owner_id,0)!=collider.shape or body.shape_owner_get_transform(owner_id)!=collider.transform \
			or PhysicsServer3D.body_get_shape(body.get_rid(),0)!=collider.shape.get_rid() \
			or PhysicsServer3D.body_get_shape_transform(body.get_rid(),0)!=collider.transform:
		return null
	if heightmap:
		return collider if collider.shape is HeightMapShape3D else null
	return collider if collider.shape is ConcavePolygonShape3D else null

func _cell_pin(cells: Dictionary, key: Vector2i) -> Dictionary:
	var row: Variant = cells.get(key)
	if not row is Dictionary or not is_same(row.get("physics"),true) or not row.get("heightmap") is bool \
			or not row.get("ready_frame") is int or row["ready_frame"]<0 or row["ready_frame"]>=Engine.get_physics_frames() \
			or not is_instance_valid(row.get("node")) or not is_instance_valid(row.get("body")):
		return {}
	var tile := row.get("node") as Node3D
	var body := row.get("body") as StaticBody3D
	if not _in_scene(tile,_stream) or not _in_scene(body,tile) or tile.name!="Terrain_%d_%d"%[key.x,key.y]:
		return {}
	var registered := _registered_shape(body,row["heightmap"])
	if not is_instance_valid(registered):
		return {}
	# Keep the actual reference and a separate shallow value snapshot; a Dictionary aliases on assignment.
	return {"row":row,"fields":row.duplicate(),"body_rid":body.get_rid(),"owner":body.shape_find_owner(0),
		"registered":registered,"resource":registered.shape,"shape_rid":registered.shape.get_rid(),
		"tile_pose":tile.global_transform,"body_pose":body.global_transform,"shape_pose":registered.global_transform}

func _pin_current(cells: Dictionary, key: Vector2i, pin: Dictionary) -> bool:
	var row: Variant = cells.get(key)
	if not row is Dictionary or not is_same(row,pin["row"]) or row.size()!=pin["fields"].size():
		return false
	for field: String in pin["fields"]:
		if not row.has(field) or not is_same(row[field],pin["fields"][field]):
			return false
	if not is_instance_valid(pin["fields"]["node"]) or not is_instance_valid(pin["fields"]["body"]):
		return false
	var tile: Node3D = pin["fields"]["node"]
	var body: StaticBody3D = pin["fields"]["body"]
	if not _in_scene(tile,_stream) or not _in_scene(body,tile) or tile.name!="Terrain_%d_%d"%[key.x,key.y] \
			or tile.global_transform!=pin["tile_pose"] or body.global_transform!=pin["body_pose"] \
			or body.get_rid()!=pin["body_rid"]:
		return false
	var registered := _registered_shape(body,pin["fields"]["heightmap"])
	return is_instance_valid(registered) and registered==pin["registered"] and registered.shape==pin["resource"] \
		and registered.shape.get_rid()==pin["shape_rid"] and registered.global_transform==pin["shape_pose"] \
		and body.shape_find_owner(0)==pin["owner"]

func _start_sample(gate: Array) -> bool:
	if Engine.get_physics_frames()==_entry_tainted_frame:
		return false
	_sample={}
	if not _offline():
		return false
	var mover: Node3D = _player if _case==0 else _designated_suv
	var at: Vector3 = mover.global_position
	var direct := _world_3d.direct_space_state
	var cells: Variant = _stream.get("_cells")
	if not at.is_finite() or not is_instance_valid(direct) or not cells is Dictionary:
		return false
	var pins: Dictionary = {}
	if _inside_chikal_observation or (gate[0]=="chikal_north_enter" and _near(at,gate[1],gate[2])):
		# Max 2x2 keys. Stock anchor norm <1.78 m, tyre probe 1.10 m; foot limit .39 m.
		var lo := _cell_key(at-Vector3(3,0,3))
		var hi := _cell_key(at+Vector3(3,0,3))
		if hi.x<lo.x or hi.y<lo.y or hi.x-lo.x>1 or hi.y-lo.y>1:
			return false
		for x: int in range(lo.x,hi.x+1):
			for z: int in range(lo.y,hi.y+1):
				var key := Vector2i(x,z)
				var pin := _cell_pin(cells,key)
				if pin.is_empty():
					return false
				pins[key]=pin
	_sample={"frame":Engine.get_physics_frames(),"direct":direct,"cells":cells,"pins":pins,
		"mover":mover,"pose":mover.global_transform,"player_pose":_player.global_transform,
		"enabled":_player.get("enabled"),"sitting":_player.get("sitting"),"seat":_products.get("seat"),
		"transition":_products.get("transition"),"vehicle":_products.get("vehicle")}
	if _case==1:
		var occupants: Variant = _designated_suv.get("occupants")
		if not occupants is Dictionary:
			return false
		_sample["occupants"]=occupants
		_sample["driver"]=occupants.get(0)
		_sample["authority"]=_designated_suv.get("network_authority")
		_sample["allow_input"]=_designated_suv.get("allow_unoccupied_input")
	return _sample_current(_district)

func _sample_current(world: Node) -> bool:
	if _sample.is_empty() or _sample["frame"]==_entry_tainted_frame or not is_instance_valid(world) or world!=_district or not _offline() \
			or Engine.get_physics_frames()!=_sample["frame"] or not is_instance_valid(_sample["direct"]) \
			or _world_3d.direct_space_state!=_sample["direct"] or not is_same(_stream.get("_cells"),_sample["cells"]):
		return false
	var mover: Node3D = _player if _case==0 else _designated_suv
	if mover!=_sample["mover"] or (_started and (_actor!=mover or not _stock_input_ready(mover))) or mover.global_transform!=_sample["pose"] \
			or _player.global_transform!=_sample["player_pose"] or _player.get("enabled")!=_sample["enabled"] \
			or _player.get("sitting")!=_sample["sitting"] or _products.get("seat")!=_sample["seat"] \
			or _products.get("transition")!=_sample["transition"] or _products.get("vehicle")!=_sample["vehicle"]:
		return false
	if _case==1:
		var occupants: Variant = _designated_suv.get("occupants")
		if not is_same(occupants,_sample["occupants"]) or occupants.get(0)!=_sample["driver"] \
				or _designated_suv.get("network_authority")!=_sample["authority"] \
				or _designated_suv.get("allow_unoccupied_input")!=_sample["allow_input"] \
				or _designated_suv.get_meta("vehicle_id","")!="beach" or _designated_suv.get_meta("fleet_index",-1)!=0:
			return false
	for key: Vector2i in _sample["pins"]:
		if not _pin_current(_sample["cells"],key,_sample["pins"][key]):
			return false
	return true

func _observed_ray(query: PhysicsRayQueryParameters3D) -> Dictionary:
	if not _sample_current(_district):
		return {}
	var direct: PhysicsDirectSpaceState3D = _sample["direct"]
	var hit: Dictionary = direct.intersect_ray(query)
	if not _sample_current(_district) or not is_instance_valid(hit.get("collider")):
		return {}
	var body := hit.get("collider") as PhysicsBody3D
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion() \
			or body.get_tree()!=self or body.get_viewport()!=_viewport or body.get_world_3d()!=_world_3d \
			or hit.get("collider_id")!=body.get_instance_id() or not _in_space(body,body.get_rid()) \
			or hit.get("rid")!=body.get_rid():
		return {}
	return hit

func _first_controlled_actor() -> Node3D:
	if not _sample_current(_district):
		return null
	var seat: int = int(_products.get("seat"))
	if _case==0:
		return _player if seat<0 and not bool(_products.get("transition")) and bool(_player.get("enabled")) and not bool(_player.get("sitting")) else null
	var fleet: Array = _products.get("fleet")
	if fleet.is_empty():
		return null
	# Stock seat numbers are per active vehicle. Slot 0 alone is not evidence.
	return _designated_suv if _exact_suv_driver(_designated_suv,fleet[0],_products.get("vehicle"),
		_player,seat,bool(_products.get("transition"))) else null

func _exact_suv_driver(designated: RigidBody3D, slot_zero: Variant, current: Variant, driver: CharacterBody3D,
		seat: int, transitioning: bool) -> bool:
	if seat!=0 or transitioning or not is_instance_valid(driver) or not is_instance_valid(designated) \
			or designated!=slot_zero or slot_zero!=current or not designated.is_inside_tree() \
			or designated.get_script()!=StockSUV or designated.get_meta("vehicle_id","")!="beach" \
			or designated.get_meta("fleet_index",-1)!=0 or not bool(designated.get("network_authority")) \
			or bool(designated.get("allow_unoccupied_input")):
		return false
	var occupants: Variant = designated.get("occupants")
	if not occupants is Dictionary or occupants.get(0)!=driver or not _sample_current(_district):
		return false
	var checked_seat: Variant = designated.call("seat_of",driver)
	return _sample_current(_district) and is_same(checked_seat,0)

func _supported_at(at: Vector3) -> Dictionary:
	if not _sample_current(_district) or at!=_sample["pose"].origin:
		return {}
	var excluded: Array[RID] = [_player.get_rid()]
	if _actor is RigidBody3D:
		excluded.append((_actor as RigidBody3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.35,at-Vector3.UP*2.7,1,excluded)
	return _observed_ray(query)

func _actor_supported() -> bool:
	if not _sample_current(_district) or not _started or _actor!=_sample["mover"]:
		return false
	if _case==0:
		return _actor==_player and is_instance_valid(_player) and _player.is_inside_tree() and not _player.is_queued_for_deletion() and _player.is_physics_processing() and _player.is_on_floor() and not bool(_player.get("in_water")) and not bool(_player.get("swimming"))
	if _actor!=_designated_suv or not is_instance_valid(_designated_suv) or not _designated_suv.is_inside_tree() or _designated_suv.is_queued_for_deletion():
		return false
	var contacts: Array = _actor.get("wheel_contacts")
	return contacts.size()==4 and contacts.all(func(v): return v is bool and v)

func _deck_contact(hit: Dictionary, bridge: String, world: Node) -> CollisionShape3D:
	if not _sample_current(world) or not is_instance_valid(hit.get("collider")):
		return null
	# DirectSpaceState3D's shape index is not its collider/body or an owner ID.
	var body := hit.get("collider") as StaticBody3D
	var shape_index: Variant = hit.get("shape")
	var at: Variant = hit.get("position")
	var normal: Variant = hit.get("normal")
	if not is_instance_valid(body) or body.name!="BridgeDeckAndRails" or not shape_index is int or shape_index<0 \
			or not at is Vector3 or not normal is Vector3 or not at.is_finite() or not normal.is_finite():
		return null
	var structure := body.get_parent() as Node3D
	if not _in_scene(structure,world) or not _in_scene(body,structure) or structure.name!="Bridge_"+bridge \
			or not _in_space(body,body.get_rid()) or hit.get("rid")!=body.get_rid() or shape_index!=0 \
			or structure.get_script()!=StockBridge or body.get_child_count(true)==0:
		return null
	var length: float = 0.0
	for row: Dictionary in Rural.BRIDGES:
		if row["id"]==bridge and structure.get("definition")==row:
			length=float(row["length"])
			break
	if length<=0.0:
		return null
	var owner_id: int = body.shape_find_owner(shape_index)
	var deck := body.shape_owner_get_owner(owner_id) as CollisionShape3D
	# The first collider from exact rural_bridge.gd is the slab, not one of its six siblings.
	if not _in_scene(deck,body) or deck!=body.get_child(0,true) or deck.disabled or body.is_shape_owner_disabled(owner_id) \
			or not deck.shape is BoxShape3D or not deck.position.is_equal_approx(Vector3(0,-.22,0)) \
			or not deck.basis.is_equal_approx(Basis.IDENTITY):
		return null
	var box: BoxShape3D = deck.shape
	var expected := Vector3(7.6,.44,length)
	if not box.size.is_equal_approx(expected):
		return null
	var local: Vector3 = deck.to_local(at)
	if absf(local.y-box.size.y*.5)>.035 or absf(local.x)>box.size.x*.5+.015 \
			or absf(local.z)>box.size.z*.5+.015 or normal.dot(deck.global_basis.y.normalized())<.995:
		return null
	return deck

func _same_deck_floor(deck: CollisionShape3D, bridge: String, world: Node) -> bool:
	# Neither the adjacent rail on this body nor mere floor state elsewhere proves slab support.
	for motion_index: int in _player.get_slide_collision_count():
		var motion: KinematicCollision3D = _player.get_slide_collision(motion_index)
		if not _sample_current(world) or not is_instance_valid(motion):
			return false
		for contact_index: int in motion.get_collision_count():
			var hit := {"collider":motion.get_collider(contact_index),"rid":motion.get_collider_rid(contact_index),
				"shape":motion.get_collider_shape_index(contact_index),
				"normal":motion.get_normal(contact_index),"position":motion.get_position(contact_index)}
			if _deck_contact(hit,bridge,world)==deck:
				return true
	return false

func _stock_recipe_wheel_probes(car: RigidBody3D) -> Array[Dictionary]:
	# #90 sets query.exclude=[car RID], then appends door IDs to the getter's copy.
	# Effective stock exclusion therefore contains only the car itself. The panel layer (16)
	# remains eligible. These independent probes do not read stock per-wheel hit identities.
	var hits: Array[Dictionary] = []
	if car!=_designated_suv or car!=_actor or not is_instance_valid(car) or not car.is_inside_tree() or car.is_queued_for_deletion():
		return hits
	if not _sample_current(_district):
		return hits
	var excluded: Array[RID] = [car.get_rid()]
	var pose: Transform3D = car.global_transform
	var up: Vector3 = pose.basis.orthonormalized().y
	for anchor: Vector3 in StockSUV.ANCHORS:
		var a: Vector3 = pose*anchor
		var q := PhysicsRayQueryParameters3D.create(a,a-up*(StockSUV.SPRING_TRAVEL+StockSUV.WHEEL_RADIUS),1|16,excluded)
		var hit: Dictionary = _observed_ray(q)
		var normal: Variant = hit.get("normal")
		if hit.is_empty() or not normal is Vector3 or not normal.is_finite() or normal.dot(up)<=.18:
			hits.clear()
			return hits
		hits.append(hit)
	return hits

func _bridge_stock_recipe_probe_count(deck: CollisionShape3D, bridge: String, world: Node) -> int:
	var hits: Array[Dictionary] = _stock_recipe_wheel_probes(_designated_suv)
	var corroboration := 0
	for hit: Dictionary in hits:
		if _deck_contact(hit,bridge,world)==deck:
			corroboration+=1
	return corroboration

func _in_chikal_tube(at: Vector3) -> bool:
	if not at.is_finite():
		return false
	var xz := Vector2(at.x,at.z)
	if Spine.chikal_distance(xz)<=2.55:
		return true
	var west: Vector3 = Spine.BOG_SPUR[0]
	var east: Vector3 = Spine.BOG_JOIN
	# World material is armed in the witness. Only the original road sample may admit a junction turn.
	var stock: Vector3 = Rural.prior_road_sample(at.x,at.z)
	if not stock.is_finite() or stock.x<0.0 or stock.z<=0.0 or stock.x>=stock.z:
		return false
	return xz.distance_to(Vector2(west.x,west.z))<=4.6 or xz.distance_to(Vector2(east.x,east.z))<=4.6

func _pinned_hit(hit: Dictionary, world: Node) -> Dictionary:
	# Read-only current registration; never call a stock readiness/provider method here.
	if not _sample_current(world) or hit.is_empty():
		return {}
	var at: Variant = hit.get("position")
	var normal: Variant = hit.get("normal")
	var shape_index: Variant = hit.get("shape")
	if not at is Vector3 or not at.is_finite() or not normal is Vector3 or not normal.is_finite() or normal.y<.93 \
			or not shape_index is int or shape_index!=0 or not is_instance_valid(hit.get("collider")):
		return {}
	var here: Vector3 = _sample["pose"].origin
	if absf(at.x-here.x)>3.0 or absf(at.z-here.z)>3.0:
		return {}
	var key := _cell_key(at)
	var pin: Dictionary = _sample["pins"].get(key,{})
	if pin.is_empty() or hit.get("collider")!=pin["fields"]["body"] or hit.get("rid")!=pin["body_rid"] \
			or hit.get("collider_id")!=pin["fields"]["body"].get_instance_id():
		return {}
	return {"key":key,"collider":hit["collider"],"collider_id":hit["collider_id"],"rid":hit["rid"],"shape":shape_index,
		"position":at,"normal":normal}

func _actual_chikal_terrain(hit: Dictionary, world: Node) -> bool:
	var bound := _pinned_hit(hit,world)
	if bound.is_empty():
		return false
	var at: Vector3 = bound["position"]
	# Revalidate the same row/shape/pose before and after each read.
	var observed: Variant = _stream.call("cell_for",at)
	if _pinned_hit(hit,world)!=bound or not observed is Vector2i or observed!=bound["key"]:
		return false
	var ready: Variant = _stream.call("is_ground_ready",at)
	if _pinned_hit(hit,world)!=bound or not is_same(ready,true):
		return false
	var expected_height: float = Rural.height(at.x,at.z)
	if not is_finite(expected_height) or absf(at.y-expected_height)>.095 or is_finite(Rural.water_height(at.x,at.z)):
		return false
	return _pinned_hit(hit,world)==bound

func _ground_ready(world: Node, at: Vector3) -> bool:
	if not _sample_current(world):
		return false
	var ready: Variant = world.call("is_ground_ready",at)
	return _sample_current(world) and is_same(ready,true)

func _foot_value(motion: KinematicCollision3D, i: int, j: int, slide_count: int, foot_normal: Vector3, world: Node) -> Dictionary:
	if not _sample_current(world) or not is_instance_valid(motion):
		return {}
	var n: int = motion.get_collision_count()
	if n<=0 or n>32 or j<0 or j>=n:
		return {}
	var hit := {"collider":motion.get_collider(j),"collider_id":motion.get_collider_id(j),"rid":motion.get_collider_rid(j),
		"shape":motion.get_collider_shape_index(j),"position":motion.get_position(j),"normal":motion.get_normal(j)}
	var bound := _pinned_hit(hit,world)
	if bound.is_empty():
		return {}
	var here: Vector3 = _sample["pose"].origin
	var at: Vector3 = bound["position"]
	var normal: Vector3 = bound["normal"]
	if absf(at.y-here.y)>.25 or Vector2(at.x-here.x,at.z-here.z).length()>.39 or normal.dot(foot_normal)<.995:
		return {}
	return {"motion_index":i,"contact_index":j,"slide_count":slide_count,"contact_count":n,"floor_normal":foot_normal,"hit":bound}

func _stored_foot_current(foot: Dictionary, world: Node) -> bool:
	# Compare selected values, never wrapper identity; one extra independent read
	# rejects an old wrapper returned by a late context switch. No readiness recursion.
	if foot.is_empty() or not _sample_current(world) or not _actor_supported():
		return false
	var i: int = foot["motion_index"]
	var j: int = foot["contact_index"]
	var n: int = foot["slide_count"]
	var normal: Vector3 = foot["floor_normal"]
	for pass_index: int in range(2):
		if _player.get_slide_collision_count()!=n or i<0 or i>=n or _player.get_floor_normal()!=normal:
			return false
		var motion: KinematicCollision3D = _player.get_slide_collision(i)
		if _foot_value(motion,i,j,n,normal,world)!=foot:
			return false
	return _sample_current(world) and _actor_supported() and _player.get_slide_collision_count()==n and _player.get_floor_normal()==normal

func _choose_chikal_foot(world: Node) -> Dictionary:
	if _actor!=_player or not _actor_supported():
		return {}
	var normal: Vector3 = _player.get_floor_normal()
	var n: int = _player.get_slide_collision_count()
	if not normal.is_finite() or normal.y<.93 or n<=0 or n>24:
		return {}
	for i: int in range(n):
		if _player.get_slide_collision_count()!=n:
			return {}
		var motion: KinematicCollision3D = _player.get_slide_collision(i)
		if not _sample_current(world):
			return {}
		if not is_instance_valid(motion) or motion.get_collision_count()>32:
			continue
		for j: int in range(motion.get_collision_count()):
			var value := _foot_value(motion,i,j,n,normal,world)
			if value.is_empty():
				continue
			# Once a candidate has been selected, never silently replace it inside this sample.
			if not _stored_foot_current(value,world) or not _actual_chikal_terrain(value["hit"],world) \
					or not _stored_foot_current(value,world):
				return {}
			return value
	return {}

func _chikal_proof_current(receipt: Dictionary, world: Node) -> bool:
	if receipt.is_empty() or not _sample_current(world) or not _actor_supported() \
			or not is_same(receipt,_sample.get("chikal_receipt")) or not receipt.is_read_only() \
			or receipt.get("frame",-1)!=_sample["frame"] or receipt!=_sample.get("chikal_receipt_value"):
		return false
	var direct: Dictionary = _sample["chikal_direct"]
	if _pinned_hit(direct,world)!=direct:
		return false
	if _case==0:
		return _stored_foot_current(_sample["chikal_foot"],world)
	var wheels: Array = _sample["chikal_wheels"]
	if wheels.size()!=4:
		return false
	for q: Dictionary in wheels:
		if _pinned_hit(q,world)!=q:
			return false
	return _sample_current(world) and _actor_supported()

func _actual_chikal_support(at: Vector3, world: Node, direct_hit: Dictionary) -> Dictionary:
	if not _sample_current(world) or at!=_sample["pose"].origin or not _actor_supported() \
			or _sample.has("chikal_receipt") or not _actual_chikal_terrain(direct_hit,world):
		return {}
	var direct := _pinned_hit(direct_hit,world)
	if direct.is_empty():
		return {}
	var center: Vector3 = direct["position"]
	if Vector2(center.x-at.x,center.z-at.z).length()>.01 or center.y>at.y+.36 or center.y<at.y-2.71:
		return {}
	var direct_rid: RID = direct["rid"]
	var receipt := {"frame":Engine.get_physics_frames(),"direct_stock_rid":direct_rid.get_id(),
		"direct_stock_shape_index":direct["shape"]}
	if _case==0:
		# Preserve the separate second center registration read before choosing a slide entry.
		if not _actual_chikal_terrain(direct_hit,world) or _pinned_hit(direct_hit,world)!=direct:
			return {}
		var foot := _choose_chikal_foot(world)
		if foot.is_empty():
			return {}
		_sample["chikal_foot"]=foot
		var foot_rid: RID = foot["hit"]["rid"]
		receipt["mode"]="actual_kinematic_floor_and_direct_stock_probe"
		receipt["actual_floor_rid"]=foot_rid.get_id()
		receipt["actual_floor_shape_index"]=foot["hit"]["shape"]
	else:
		var hits: Array[Dictionary] = _stock_recipe_wheel_probes(_designated_suv)
		if hits.size()!=4:
			return {}
		var wheels: Array[Dictionary] = []
		for hit: Dictionary in hits:
			if not _actual_chikal_terrain(hit,world):
				return {}
			var bound := _pinned_hit(hit,world)
			if bound.is_empty():
				return {}
			wheels.append(bound)
		_sample["chikal_wheels"]=wheels
		receipt["mode"]="stock_wheel_booleans_and_independent_recipe_probes"
		receipt["stock_wheel_booleans_all_true"]=true
		receipt["stock_wheel_actual_rid_attributed"]=false
		receipt["independent_stock_recipe_probe_hits"]=wheels.size()
	_sample["chikal_direct"]=direct
	receipt.make_read_only()
	var receipt_value := receipt.duplicate(true)
	receipt_value.make_read_only()
	_sample["chikal_receipt"]=receipt
	_sample["chikal_receipt_value"]=receipt_value
	return receipt if _chikal_proof_current(receipt,world) else {}

func _observe_gate(row: Array, at: Vector3, world: Node, hit: Dictionary, outbound: bool, same_frame_chikal_support: Dictionary, staged_metres: float) -> Dictionary:
	if not _sample_current(world) or at!=_sample["pose"].origin or not _near(at,row[1],row[2]):
		return {}
	var id: String = row[0]
	if hit.is_empty() or not _actor_supported() or not _ground_ready(world,at):
		return {}
	if id in ["bogiston","chashmasor","debland_spur_outer"] or id.begins_with("chikal_"):
		var site_id: String = "bogiston" if id=="bogiston" or id.begins_with("chikal_") else "chashmasor"
		var sites: Dictionary = world.get("sites")
		if not sites.has(site_id) or not is_instance_valid(sites[site_id]) or not _in_scene(sites[site_id],_district) or not bool(sites[site_id].get("is_built")):
			return {}
	var impact: Vector3 = hit["position"]
	var surface: StringName = Rural.surface(impact)
	var deck_shape_index: int = -1
	var deck_recipe_probes: int = 0
	if id.begins_with("bridge_"):
		var bridge: String = id.trim_prefix("bridge_")
		var deck: CollisionShape3D = _deck_contact(hit,bridge,world)
		if not is_instance_valid(deck):
			return {}
		if _case==0:
			if not _same_deck_floor(deck,bridge,world):
				return {}
		else:
			deck_recipe_probes=_bridge_stock_recipe_probe_count(deck,bridge,world)
			if deck_recipe_probes!=4:
				return {}
		deck_shape_index=hit["shape"]
	var chikal_proof: Dictionary = same_frame_chikal_support
	if id.begins_with("chikal_"):
		if not _in_chikal_tube(at):
			return {}
		if chikal_proof.is_empty():
			chikal_proof=_actual_chikal_support(at,world,hit)
		if not _chikal_proof_current(chikal_proof,world):
			return {}
	if id in ["north_join","chikal_north_plot_pass_out","chikal_north_plot_pass_back","debland_spur_outer"]:
		if surface!=&"gravel":
			return {}
		if _case==1:
			var measured: Array = _actor.get("contact_surfaces")
			if measured.size()!=4 or measured.count(&"gravel")<2:
				return {}
	if id=="sarband":
		var land: Node = _game.get("settlement")
		if not is_instance_valid(land) or not _linked(land,_game) or not bool(land.get("is_built")):
			return {}
	if not _sample_current(world) or not _actor_supported() or not is_instance_valid(hit.get("collider")):
		return {}
	return {"district":_district.get_instance_id(),"stream":_stream.get_instance_id(),
		"world_3d":_world_3d.get_instance_id(),"physics_space":_space_rid.get_id(),"pinned_cell_count":_sample["pins"].size(),
		"id":id,"direction":"out" if outbound else "back","frame":Engine.get_physics_frames(),
		"at":[at.x,at.y,at.z],"meter":staged_metres,"support":str(hit["collider"].name),"surface":str(surface),
		"deck_shape_index":deck_shape_index,"deck_independent_stock_recipe_probe_hits":deck_recipe_probes,
		"stock_wheel_actual_rid_attributed":false,"chikal_same_frame_support":chikal_proof.duplicate(true)}

func _commit_gate(record: Dictionary) -> void:
	# Caller commits only after the last no-provider freshness check.
	var id: String = record["id"]
	if id.begins_with("bridge_"):
		_saw_trunk_bridges[record["direction"]+"_"+id.trim_prefix("bridge_")]=true
		_bridge_samples+=1
	if id in ["north_join","chikal_north_plot_pass_out","chikal_north_plot_pass_back","debland_spur_outer"]:
		_gravel_samples+=1
	_records.append(record.duplicate(true))

func _claim_observation_frame(frame: int) -> bool:
	# This attempt fence is not an accepted counter/pose. A stopped observer is
	# terminal, and a hypothetical caller could not retry an already tainted frame.
	if _done or frame<0 or frame<=_last_attempt_frame:
		return false
	_last_attempt_frame=frame
	_attempt_consumed=false
	return true

func _prospective_observation(row: Array, world: Node, outbound: bool, starting: bool, frame: int) -> Dictionary:
	if _done or _attempt_consumed or frame!=_last_attempt_frame or frame!=Engine.get_physics_frames():
		return {"failure":"frame attempt is not current or was already consumed"}
	_attempt_consumed=true
	if not _sample_current(world):
		return {"failure":"active observation frame or control owner changed before calculation"}
	var at: Vector3 = _actor.global_position
	var before: Vector3 = at if starting else _last_pos
	var delta: float = at.distance_to(before)
	if not at.is_finite() or (not starting and frame!=_last_frame+1) or delta>(0.55 if _case==0 else 0.95):
		return {"failure":"noncontinuous physical motion; no teleport or skipped observation allowed"}
	var next_metres: float = _metres+Vector2(at.x-before.x,at.z-before.z).length()
	var next_maximum: float = maxf(_maximum_step,delta)
	var direct_hit: Dictionary = {}
	var current_chikal_support: Dictionary = {}
	var strict := _inside_chikal_observation
	if strict:
		if not _in_chikal_tube(at):
			return {"failure":"left exact Chikal bypass or its original-stock junction"}
		direct_hit=_supported_at(at)
		current_chikal_support=_actual_chikal_support(at,world,direct_hit)
		if not _chikal_proof_current(current_chikal_support,world):
			return {"failure":"Chikal frame lacks fresh exact stock support; no generic flag, cached foot or ray alone"}
	var gate_record: Dictionary = {}
	var attempted_entry := false
	if _near(at,row[1],row[2]):
		if direct_hit.is_empty():
			direct_hit=_supported_at(at)
		if not strict and row[0]=="chikal_north_enter":
			# Being in a radius is not an entry attempt. First bind the
			# original stock centre and an eligible actor using passive reads.
			# Before calling the remaining gate providers, keep this fact:
			# an attributable attempt cannot become ordinary transit on failure.
			var entry_contact: Dictionary = {}
			if _actor_supported():
				entry_contact=_pinned_hit(direct_hit,world)
			attempted_entry=not entry_contact.is_empty()
			if attempted_entry:
				gate_record=_observe_gate(row,at,world,direct_hit,outbound,current_chikal_support,next_metres)
		else:
			gate_record=_observe_gate(row,at,world,direct_hit,outbound,current_chikal_support,next_metres)
	var actor_support := _actor_supported()
	if not _sample_current(world):
		if attempted_entry:
			_entry_tainted_frame=frame
		return {"failure":"world, ownership, input, camera, direct state or support cells changed during sample"}
	if attempted_entry and gate_record.is_empty():
		_entry_tainted_frame=frame
		return {"failure":"attributable Chikal entry attempt lost its gate or support; no ordinary motion accepted"}
	# Providers have returned. The remaining validation reads only current
	# objects and the selected registered measurements, then stages plain values.
	if strict and not _chikal_proof_current(current_chikal_support,world):
		return {"failure":"selected stored foot or support changed after gate callbacks"}
	var entered: bool = not gate_record.is_empty() and row[0]=="chikal_north_enter"
	if not gate_record.is_empty() and row[0].begins_with("chikal_"):
		var retained: Dictionary = _sample.get("chikal_receipt",{})
		if not _chikal_proof_current(retained,world) or gate_record["chikal_same_frame_support"]!=retained:
			if attempted_entry:
				_entry_tainted_frame=frame
			return {"failure":"gate lacks the unchanged private observed contact value"}
	return {"pose":at,"frame":frame,"metres":next_metres,"maximum":next_maximum,
		"moving":int(delta>.02),"supported":int(delta>.02 and actor_support),
		"strict_support":int(strict or entered),"strict_motion":int((strict or entered) and delta>0.0),
		"entered":entered,"left":not gate_record.is_empty() and row[0]=="chikal_north_exit","gate":gate_record}

func _commit_observation(stage: Dictionary) -> void:
	# Immediate callback-free commit. No additional provider, physics solve,
	# stage export or caller transaction is invoked between validation and here.
	_metres=stage["metres"]
	_maximum_step=stage["maximum"]
	_last_pos=stage["pose"]
	_last_frame=stage["frame"]
	_moving+=stage["moving"]
	_supported+=stage["supported"]
	_chikal_strict_support_frames+=stage["strict_support"]
	_chikal_strict_motion_frames+=stage["strict_motion"]
	var record: Dictionary = stage["gate"]
	if record.is_empty():
		return
	_commit_gate(record)
	if stage["entered"]:
		_inside_chikal_observation=true
	elif stage["left"]:
		_inside_chikal_observation=false
	_waypoint+=1

func _finish(ok: bool, why: String) -> void:
	if _done:
		return
	_done=true
	print("LR106_TRAVEL_OBSERVATION " + JSON.stringify({"schema":"orom.lr106.travel-v3.5-deferred-operator-observation/1",
		"scope":"dedicated desktop exact stock physics operator witness, not Galaxy A35",
		"case":MODES[_case] if _case>=0 else "none","passed":ok,"reason":why,"gates":_records,
		"boot_frame":_boot_frame,"continuous_observation_window":"sarband_gate_to_return_sarband","distance_m":_metres,"largest_step_m":_maximum_step,
		"moving_frames":_moving,"supported_moving_frames":_supported,"gravel_gates":_gravel_samples,
		"bridge_gates":_bridge_samples,"chikal_support_verified_frames_including_stationary":_chikal_strict_support_frames,
		"chikal_support_verified_nonzero_motion_frames":_chikal_strict_motion_frames,"input_injected":false,"actor_relocated_by_fixture":false,
		"stock_wheel_actual_rid_attributed":false,"suv_evidence":"stock wheel flags and independent same-recipe scene probes, never stock per-wheel hit identity",
		"synthetic_path_proves_arrival":false,"native_launcher_host_separate":true,
		"witness_gated_stock_input_and_camera_eligibility":true,"captured_actual_manual_input_or_render":false,
		"same_observation_frame_is_stock_solver_generation_id":false,"independent_backend_body_mode_or_global_pose_observed":false}))
	quit(0 if ok else 2)

func _run() -> void:
	if not _seat_ok() or not Spine.arm_before_scene(self,Spine.PROFILE,Spine.CUT,true) \
			or Rural.lr106_surveyed_graph().size()!=Rural.ROADS.size()+2:
		_finish(false,"separately reviewed physical source fixture and authorized exact scratch required")
		return
	var packed: PackedScene = load(MAIN)
	if packed==null:
		_finish(false,"exact ordinary scene unavailable")
		return
	_game=packed.instantiate()
	root.add_child(_game)
	current_scene=_game
	_player=_game.get("player")
	_products=_game.get("products")
	_scene_id=_game.get_instance_id()
	_boot_frame=Engine.get_physics_frames()
	if not is_instance_valid(_player) or not _near(_player.global_position,Vector3(0,Rural.height(0,8)+.1,8),2.0) \
			or not is_instance_valid(_game.get("rural_world")) or not is_instance_valid(_products) \
			or _products.get_script()!=StockProduct:
		_finish(false,"not stock clean new-world entry; this fixture never relocates an actor")
		return
	_district=_game.get("rural_world") as Node3D
	_stream=_game.get("world_stream") as Node3D
	_lan=_products.get("lan") as Node
	_controls=_game.get("controls") as Control
	_settings=_game.get("settings_panel") as Control
	if not is_instance_valid(_controls):
		_finish(false,"exact stock control hierarchy unavailable")
		return
	_hud_layer=_controls.get_parent() as CanvasLayer
	_phone=_products.get("phone") as Node3D
	_pivot=_player.get("pivot") as Node3D
	_spring=_player.get("spring_arm") as SpringArm3D
	_foot_camera=_player.get("camera") as Camera3D
	_suv_camera=_products.get("car_camera") as Camera3D
	_viewport=root
	_world_3d=_viewport.find_world_3d()
	if not is_instance_valid(_world_3d):
		_finish(false,"no effective viewport World3D")
		return
	_space_rid=_world_3d.space
	_player_rid=_player.get_rid()
	var boot_fleet: Array = _products.get("fleet")
	if _case==1:
		if boot_fleet.is_empty() or not boot_fleet[0] is RigidBody3D:
			_finish(false,"exact initial fleet slot absent")
			return
		_designated_suv=boot_fleet[0]
		_suv_rid=_designated_suv.get_rid()
	if not _active_graph(_district):
		_finish(false,"exact ordinary ownership, viewport or physics space unavailable")
		return
	var start_ms: int = Time.get_ticks_msec()
	var steps: Array = FORWARD+RETURN
	print("LR106_OPERATOR: use normal stock controls; reach Ёҳғанд centre from the ordinary entry, then visit printed gates in order.")
	while Time.get_ticks_msec()-start_ms < int(CASE_SECONDS[_case])*1000:
		await physics_frame
		var frame: int = Engine.get_physics_frames()
		if not _claim_observation_frame(frame):
			_finish(false,"repeated or out-of-order observation attempt; no retry in the same frame")
			return
		if not _start_sample(steps[_waypoint]):
			_finish(false,"focus, active stock graph, Chikal cell window or solo state unavailable")
			return
		var world: Node = _district
		var controlled: Node3D = _first_controlled_actor()
		if not _sample_current(world):
			_finish(false,"stock ownership changed during control read")
			return
		var starting := not _started
		if starting:
			if not is_instance_valid(controlled):
				continue
			var initial: Vector3 = controlled.global_position
			if not _near(initial,FORWARD[0][1],FORWARD[0][2]):
				continue
			# The normal actor eligibility checks use this staged binding.
			# A failed first measurement rolls it back before reporting.
			_actor=controlled
			_started=true
		if controlled!=_actor or not _sample_current(world):
			if starting:
				_actor=null
				_started=false
			_finish(false,"physical actor or ordinary control ownership changed after start")
			return
		var staged := _prospective_observation(steps[_waypoint],world,_waypoint<FORWARD.size(),starting,frame)
		if staged.has("failure"):
			if starting:
				_actor=null
				_started=false
			_finish(false,staged["failure"])
			return
		_commit_observation(staged)
		if (staged["gate"] as Dictionary).is_empty():
			continue
		if _waypoint>=steps.size():
			var valid: bool = _sample_current(world) and _metres>2700.0 and _moving>=3000 and _supported*100>=97*_moving \
				and _saw_trunk_bridges.size()==6 and _bridge_samples==6 and _gravel_samples==8 and _chikal_strict_motion_frames>=80 \
				and _chikal_strict_support_frames>=_chikal_strict_motion_frames \
				and _records.size()==steps.size() and _records.size()<=MAX_REPORT_ROWS
			_finish(valid,"complete measured round trip" if valid else "insufficient supported distance or exact gate evidence")
			return
		print("LR106_NEXT_GATE ",steps[_waypoint][0]," ",steps[_waypoint][1])
	_finish(false,"bounded ordinary travel did not complete; no native pass")
