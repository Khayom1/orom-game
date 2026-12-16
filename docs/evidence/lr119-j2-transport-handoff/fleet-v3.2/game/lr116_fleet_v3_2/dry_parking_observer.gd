extends RefCounted
## Only samples existing isolated stock actors. This revision has NO native enrollment or writer.
const Policy := preload("res://game/lr116_fleet_v3_2/dry_policy.gd")
const Rural := preload("res://game/rural_layout.gd")
const NATIVE_RECEIPT_SHA256 := ""
const OWNER_LR116 := "daa731521d09ec7943ef410076bf3375649bfed5"
const MOUNT_DOMAIN := "orom.lr113.stock-registered-shapes-and-phase/3.2"
const PHASE_CONTRACT := "godotphysics3d_scene_tree_pre_nodes_after_sync_exact_closed_pose_v1"
const ENGINE_SOURCE_TAG := "35e80b3a8822a9df9be390814b62f44c0a9c69e8"
const PROJECT_SHA256 := "6f8f99ac1eefe74376b7a4028d3c80fa36153d45e609c417357b8970bed64549"
const TREE := "c22088d6472efbd1a9651ac522fd330dc6aa524b"
const PROFILE := "isolated_offline_dry_observer"
const MAIN := "res://game/main.tscn"
const WORLD := "res://game/main.gd"
const PRODUCT := "res://game/product_world.gd"
const SAVE := "res://game/world_save.gd"
const LAN := "res://game/lan_session.gd"
const STREAM := "res://game/world_stream.gd"
const PLAYER := "res://game/player.gd"
const SETTLEMENT := "res://game/settlement.gd"
const BASE_PANEL := "res://game/vehicle_door.gd"
const PICKUP_PANEL := "res://game/pickup_tailgate.gd"
const PANEL_NAMES := [&"DoorFLHinge",&"DoorFRHinge",&"DoorRLHinge",&"DoorRRHinge",&"HoodHinge",&"TailgateHinge"]
const PANEL_KINDS := [&"door",&"door",&"door",&"door",&"hood",&"tailgate"]
const SUV_PANEL_PIVOTS := [Vector3(-.988,.47,-.88),Vector3(.988,.47,-.88),
	Vector3(-.988,.47,.31),Vector3(.988,.47,.31),Vector3(0,.65,-.92),Vector3(0,1.23,2.18)]
const PICKUP_PANEL_PIVOTS := [Vector3(-.943,.47,-.88),Vector3(.943,.47,-.88),
	Vector3(-.943,.47,.31),Vector3(.943,.47,.31),Vector3(0,.65,-.92),Vector3(0,.10,3.12)]
# Original closed panel boxes, not replacement fixtures. Last index is pickup-only.
const BOX_SIZES := [Vector3(.095,1.12,1.11), Vector3(1.80,.09,1.38),
	Vector3(1.82,1.06,.08), Vector3(1.82,.49,.075)]
const BOX_CENTERS := [Vector3(.015,.04,.55), Vector3(0,-.09,-.68),
	Vector3(0,-.53,.10), Vector3(0,.245,0)]
const CAR_SCRIPTS := ["res://game/vehicle.gd","res://game/village_vehicle.gd","res://game/village_vehicle.gd","res://game/rural_pickup.gd"]
const STOCK_PINS := {
	"res://game/main.tscn":"13f463450f5408db93899835898418533a2cd17bf8df976a8098c4fce02fed21",
	"res://game/main.gd":"214dbdb57b1ee9d20f75eaf98da8b532790ecbe9179381c11b075fcf7f7dac28",
	"res://game/product_world.gd":"bffc10df8d7a75fbb9783ae477474ee06bea4a3a835357f30ccdb841edfe5511",
	"res://game/world_save.gd":"4bccf272b1a3bea2b40e0cee00a00019d6815b88b7610f69716a004f2aafabeb",
	"res://game/lan_session.gd":"acdc80e81e65ab1c29f8165fd4f6d51b57650984b707b241a540a5c8b522a0d1",
	"res://game/world_stream.gd":"2a56e325dcd5108c51394f37bce8a72851a43f61dcdec29d5cfdc6d98c9b1351",
	"res://game/player.gd":"096dfe55d867cbbefb54879f371ed8e13a445897679c29d84d5009f0262a80ed",
	"res://game/shore.gd":"56ba88eaa2a106af18b1810e0207807dc58512fa4ebf579ca6c022f8f117b1bb",
	"res://game/rural_layout.gd":"f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9",
	"res://game/village_layout.gd":"6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce",
	"res://game/vehicle.gd":"339fad507e693c240a6dfc076146dfd279883ed848db6626f15f255a9cf552a5",
	"res://game/village_vehicle.gd":"2be4c4838554f1f0cdf17277d0c67665021daaeb3d6b067b1d03b7e9d6357c02",
	"res://game/rural_pickup.gd":"89a290b43310b499085d367f939acbfcfda1d4cfcfe084e272a382bd4946d615",
	"res://game/pass_wagon.gd":"5c0b84f0665d01290a869d8c0ac4f6539984f8a60303e5f01b36e6c2a20f0c9c",
	"res://game/vehicle_door.gd":"42c6592a222c3e4a04fc4d281c1cdbad07b3cac1d3d31398f71100eb034c1c6c",
	"res://game/pickup_tailgate.gd":"c58b5e29624898f71e88611ee8adf1f8f3e1f2af6c3e84975b9d40828d98555f",
	"res://game/settlement.gd":"faeb661ac85296ef1e3f7035eb840c26ceb6009da3b09bfffae92ce59e6c5f03",
}
var _game: Node3D
var _products: Node
var _save: Node
var _lan: Node
var _stream: Node3D
var _player: CharacterBody3D
var _fleet: Array[RigidBody3D] = []
var _scope := 0
var _high_scope := 0
var _issued_ms := 0
var _limit_ms := 0
var _lease_role := ""
var _vehicle := ""
var _expected_mount := ""
var _mounted: Dictionary = {}
var _frames := 0
var _last_frame := -1
var _last_physics_stamp: Dictionary = {}
var _support_identity := 0
var _shape_identity := 0
var _resource_identity := 0
var _stage_ready_frame := -2
var _support_frame := Transform3D.IDENTITY
var _panel_signature: Dictionary = {}
var _anchor_pose := Transform3D.IDENTITY

func _result(state: String, why: String, id: String = "") -> Dictionary:
	return {"state":state,"reason":why,"vehicle_id":id,"consecutive_frames":_frames,
		"classification":"nominal_original_ground_rays_with_positive_spring_model_only",
		"native_phase_admitted":false,"hidden_server_shape_disabled_read":false,
		"native_tyre_load_measured":false,"may_save":false,"may_load_assets":false,
		"may_change_access":false,"may_play_or_activate":false}

func _script_is(node: Node, resource_path: String) -> bool:
	if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion():
		return false
	var script: Variant = node.get_script()
	return script is Script and script.resource_path==resource_path

func _matching_source() -> bool:
	for p: String in STOCK_PINS:
		if FileAccess.get_sha256(p)!=STOCK_PINS[p]:
			return false
	return FileAccess.get_sha256("res://project.godot")==PROJECT_SHA256

func _approved_record(raw: String, epoch: int, id: String) -> Dictionary:
	# The frozen cut cannot nominate its own supervisor. An independently reviewed future
	# version must pin one trusted exact receipt; the caller does not supply its digest.
	if NATIVE_RECEIPT_SHA256.is_empty() or raw.length()<30 or raw.length()>2048 or raw.sha256_text()!=NATIVE_RECEIPT_SHA256:
		return {}
	var r: Variant = JSON.parse_string(raw)
	if not r is Dictionary or r.size()!=14 or r.get("schema")!="orom.lr113.independent-dry-stock-observer/3.2" \
			or r.get("phase_contract")!=PHASE_CONTRACT or r.get("engine_source_tag")!=ENGINE_SOURCE_TAG \
			or r.get("project_sha256")!=PROJECT_SHA256 \
			or r.get("base")!=Policy.BASE or r.get("tree")!=TREE or r.get("owner")!=Policy.OWNER \
			or r.get("stage")!=Policy.STAGE or r.get("role")!=PROFILE or r.get("vehicle_id")!=id \
			or r.get("epoch")!=epoch or r.get("dedicated_offline_readonly_profile")!=true:
		return {}
	var expected: Variant = r.get("mount_sha256")
	if not expected is String or expected.length()!=64 or expected!=expected.to_lower() or not expected.is_valid_hex_number(false):
		return {}
	var age: Variant = r.get("age_limit_ms")
	if not (age is int or age is float) or not is_finite(float(age)) or float(age)!=floorf(float(age)) \
			or not Policy.lease_window(0,int(age),0):
		return {}
	return r

func arm(game: Node3D, epoch: int, id: String, external_record: String) -> bool:
	if NATIVE_RECEIPT_SHA256.is_empty() or not Thread.is_main_thread() or not Engine.is_in_physics_frame() or _scope!=0 or epoch<=_high_scope or epoch>2147483647:
		return false
	var frame := Engine.get_physics_frames()
	if not _phase_current(frame):
		return false
	var approved := _approved_record(external_record,epoch,id)
	var lane := Policy.bay(id)
	if approved.is_empty() or lane.is_empty() or lane["owner"]=="" or not _script_is(game,WORLD) \
			or game.scene_file_path!=MAIN or game.get_tree().current_scene!=game or not _matching_source():
		return false
	_game=game
	_products=game.get("products") as Node
	_save=game.get("world_save") as Node
	_stream=game.get("world_stream") as Node3D
	_player=game.get("player") as CharacterBody3D
	if not _script_is(_products,PRODUCT):
		_clear()
		return false
	_lan=_products.get("lan") as Node
	if not _bound_offline():
		_clear()
		return false
	var found: Array = _products.get("fleet")
	if found.size()!=Policy.IDS.size():
		_clear()
		return false
	for i: int in found.size():
		if not found[i] is RigidBody3D or not _stock_car(found[i],i) or _fleet.has(found[i]):
			_clear()
			return false
		_fleet.append(found[i])
	# The supervisor must already have precommitted the original registration.
	# Never nominate a digest from whichever object happens to be here at arm.
	var selected: RigidBody3D = _fleet[lane["slot"]]
	var stamp := _mount_snapshot(lane,selected,frame)
	var expected: String = approved["mount_sha256"]
	if not _matches_expected(stamp,expected,epoch) or not _bound_offline() or not _current_fleet() or not _phase_current(frame):
		_clear()
		return false
	if _panel_physics_stamp(lane,selected,frame,stamp["panel_signature"]).is_empty() \
			or not _bound_offline() or not _current_fleet() or not _phase_current(frame):
		_clear()
		return false
	_expected_mount=expected
	_mounted=stamp.duplicate(true)
	# There is no I/O after the scope is bound. A supervisor must also revoke synchronously
	# on its own role/scene transition; this source cannot start or reserve that supervisor.
	_scope=epoch
	_high_scope=epoch
	_issued_ms=Time.get_ticks_msec()
	_limit_ms=int(approved["age_limit_ms"])
	_lease_role=PROFILE
	_vehicle=id
	return true

func _reset_interval() -> void:
	_frames=0
	_last_frame=-1
	_last_physics_stamp={}
	_support_identity=0
	_shape_identity=0
	_resource_identity=0
	_stage_ready_frame=-2
	_support_frame=Transform3D.IDENTITY
	_panel_signature={}

func _clear() -> void:
	_scope=0
	_issued_ms=0
	_limit_ms=0
	_lease_role=""
	_vehicle=""
	_expected_mount=""
	_mounted={}
	_fleet.clear()
	_game=null
	_products=null
	_save=null
	_lan=null
	_stream=null
	_player=null
	_reset_interval()

func revoke(epoch: int) -> bool:
	if epoch<=0 or _scope!=epoch or not Thread.is_main_thread():
		return false
	_clear()
	return true


func _same_mount(node: Node, parent: Node) -> bool:
	if not is_instance_valid(_game) or not _game.is_inside_tree() or _game.is_queued_for_deletion() \
			or not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion() \
			or not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() \
			or node.get_parent()!=parent:
		return false
	var tree := _game.get_tree()
	if tree == null or node.get_tree()!=tree or node.get_viewport()!=tree.root:
		return false
	if node is Node3D:
		var space := _game.get_world_3d()
		return space!=null and node.get_world_3d()==space
	return true

func _bound_offline() -> bool:
	if not _script_is(_game,WORLD):
		return false
	var tree := _game.get_tree()
	if tree==null or tree.current_scene!=_game or _game.scene_file_path!=MAIN \
			or not _same_mount(_game,tree.root) or tree.paused or Engine.time_scale!=1.0 \
			or not bool(_game.get("initialized")) or not _game.is_visible_in_tree() \
			or not _script_is(_products,PRODUCT) or not _script_is(_save,SAVE) or not _script_is(_stream,STREAM) \
			or not _script_is(_player,PLAYER) or not _script_is(_lan,LAN):
		return false
	if _game.get("products")!=_products or _game.get("world_save")!=_save or _game.get("world_stream")!=_stream \
			or _game.get("player")!=_player or _products.get("lan")!=_lan or _products.get("game")!=_game or _save.get("game")!=_game \
			or not _same_mount(_products,_game) or not _same_mount(_save,_game) or not _same_mount(_stream,_game) \
			or not _same_mount(_player,_game) or not _same_mount(_lan,_products) or _stream.global_transform!=Transform3D.IDENTITY:
		return false
	var provider: Callable = Rural.water_height
	var local_api := _game.multiplayer
	if _player.get("water_height")!=provider or local_api==null or local_api!=_lan.multiplayer \
			or _stream.multiplayer!=local_api or _player.multiplayer!=local_api:
		return false
	var main_peer: MultiplayerPeer = local_api.multiplayer_peer
	var lan_peer: MultiplayerPeer = _lan.multiplayer.multiplayer_peer
	if not main_peer is OfflineMultiplayerPeer or not lan_peer is OfflineMultiplayerPeer or main_peer!=lan_peer:
		return false
	var peers: Variant = _lan.get("peers")
	var occupied: Variant = _lan.get("seat_owners")
	var pending: Variant = _save.get("_pending")
	return _lan.get("state")=="offline" and _lan.get("_enet")==null and peers is Dictionary and peers.is_empty() \
			and occupied is Dictionary and occupied.is_empty() and _products.get("_loan_session_active")==false \
			and _products.get("_paused")==false and _products.get("_application_paused")==false \
			and _products.get("_application_focused")==true \
			and _save.get("enabled")==false and _save.get("_remote")==false and _save.get("_restore_blocked")==false \
			and _save.get("_disk_error")=="" and pending is Dictionary and pending.is_empty()


func _stock_car(car: RigidBody3D, slot: int) -> bool:
	if slot<0 or slot>=Policy.IDS.size() or not _script_is(car,CAR_SCRIPTS[slot]) \
			or car.get_meta("vehicle_id","")!=Policy.IDS[slot] or car.get_meta("fleet_index",-1)!=slot \
			or car.get("network_authority")!=true:
		return false
	if slot==1 or slot==2:
		var settlement := _game.get("settlement") as Node3D
		if not _script_is(settlement,SETTLEMENT) or not _same_mount(settlement,_game) or not _same_mount(car,settlement):
			return false
		var original: Variant = settlement.get("vehicles")
		if not original is Array or original.size()!=2 or original[slot-1]!=car:
			return false
	elif not _same_mount(car,_game):
		return false
	if slot==0:
		return not car.has_meta("owner_id") and not car.has_meta("home_id")
	var row := Policy.bay(Policy.IDS[slot])
	if car.get("vehicle_id")!=Policy.IDS[slot] or car.get("owner_id")!=row["owner"] or car.get("home_id")!=row["home"] \
			or car.get_meta("owner_id","")!=row["owner"] or car.get_meta("home_id","")!=row["home"]:
		return false
	if slot==2:
		return car.get("_pass_wagon")==true and car.get_meta("vehicle_kind","")=="pass_wagon"
	if slot==3:
		return car.get_meta("vehicle_kind","")=="utility_pickup"
	return car.get("_pass_wagon")==false

func _current_fleet() -> bool:
	var live: Array = _products.get("fleet")
	if live.size()!=Policy.IDS.size() or _fleet.size()!=live.size():
		return false
	for i: int in live.size():
		if live[i]!=_fleet[i] or not _stock_car(_fleet[i],i):
			return false
	return true

func _local_safe(car: RigidBody3D) -> bool:
	if _products.get("seat")!=-1 or _products.get("transition")!=false or not bool(_player.get("enabled")) \
			or bool(_player.get("sitting")) or not _player.is_on_floor() or not _player.global_position.is_finite() \
			or not car.global_position.is_finite() or _player.global_position.distance_to(car.global_position)>24.0 \
			or car.freeze or car.sleeping or car.can_sleep or bool(car.get_meta("stream_frozen",false)) or bool(car.get("_hibernating")) \
			or not is_finite(float(car.get("wetness"))) or float(car.get("wetness"))>.035 \
			or not is_finite(float(car.get("rain"))) or float(car.get("rain"))>.01 \
			or car.get("streaming_blocked")!=false or car.get("engine_running")!=false or car.get("allow_unoccupied_input")!=false \
			or not car.linear_velocity.is_finite() or not car.angular_velocity.is_finite() \
			or car.linear_velocity.length()>.035 or car.angular_velocity.length()>.035:
		return false
	var occupants: Variant = car.get("occupants")
	var wheels: Variant = car.get("wheel_contacts")
	return occupants is Dictionary and occupants.is_empty() and wheels is Array and wheels.size()==4 \
		and wheels.all(func(v):return v is bool and v)


func _anchor_ground(row: Dictionary, frame: int) -> Dictionary:
	# Only direct, callback-free registration reads here. The actual source
	# readiness/cell callbacks are bracketed separately in _area_current.
	if _stream.get("_configured")!=true or _stream.get("_closing")!=false:
		return {}
	if row["shore_child"]>=0:
		var land := _game.get_node_or_null("Соҳил") as Node3D
		if not _same_mount(land,_game) or land.get_meta("orom_shore_terrain",false)!=true or land.get_child_count(true)!=100:
			return {}
		var tile := land.get_child(row["shore_child"],true) as MeshInstance3D
		if not _same_mount(tile,land) or tile.get_child_count(true)!=1 or not tile.mesh is ArrayMesh:
			return {}
		var body := tile.get_child(0,true) as StaticBody3D
		return {"body":body,"heightmap":false,"stage_ready_frame":-1} if _same_mount(body,tile) else {}
	var key: Vector2i = row["cell"]
	var cells: Variant = _stream.get("_cells")
	if not cells is Dictionary:
		return {}
	var entry: Variant = cells.get(key)
	if not entry is Dictionary or entry.get("physics")!=true or not entry.get("ready_frame") is int \
			or frame<=entry["ready_frame"] or not entry.get("heightmap") is bool:
		return {}
	var tile := entry.get("node") as Node3D
	var body := entry.get("body") as StaticBody3D
	if not _same_mount(tile,_stream) or not _same_mount(body,tile):
		return {}
	return {"body":body,"heightmap":entry["heightmap"],"stage_ready_frame":entry["ready_frame"]}

func _registered_ground(body: StaticBody3D, absolute_index: int, heightmap: bool) -> CollisionShape3D:
	# Find the physical subshape owner, then compare the actual registered
	# resource/transform, not just its similarly named child or nominal Y.
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion() \
			or body.collision_layer!=1 or absolute_index!=0 or body.get_child_count(true)!=1 or not body.get_rid().is_valid():
		return null
	var node := body.get_child(0,true) as CollisionShape3D
	if not _same_mount(node,body) or node.disabled or node.shape==null or not node.shape.get_rid().is_valid():
		return null
	var owners := body.get_shape_owners()
	if owners.size()!=1:
		return null
	var id: int = owners[0]
	if body.shape_owner_get_owner(id)!=node or body.is_shape_owner_disabled(id) \
			or body.shape_owner_get_shape_count(id)!=1 or body.shape_owner_get_shape_index(id,0)!=absolute_index \
			or body.shape_find_owner(absolute_index)!=id or body.shape_owner_get_shape(id,0)!=node.shape \
			or body.shape_owner_get_transform(id)!=node.transform:
		return null
	if heightmap:
		return node if node.shape is HeightMapShape3D else null
	return node if node.shape is ConcavePolygonShape3D else null

func _ground_stamp(exact: Dictionary) -> Dictionary:
	if exact.is_empty():
		return {}
	var body := exact.get("body") as StaticBody3D
	var shape := _registered_ground(body,0,exact["heightmap"])
	if not is_instance_valid(shape) or shape.top_level or not shape.global_transform.is_finite():
		return {}
	var server := _registered_server_shape(body,shape)
	if server.is_empty():
		return {}
	return {"server":server,"tile":body.get_parent().get_instance_id(),"body":body.get_instance_id(),"body_rid":body.get_rid(),"shape":shape.get_instance_id(),
		"resource":shape.shape.get_instance_id(),"resource_rid":shape.shape.get_rid(),
		"shape_frame":shape.global_transform,"ready_frame":exact["stage_ready_frame"]}

func _registered_server_shape(body: PhysicsBody3D, node: CollisionShape3D) -> Dictionary:
	# Body-registration ordinals and owner IDs are different namespaces.
	if not _same_mount(node,body) or node.disabled or node.top_level or node.shape==null:
		return {}
	var owners := body.get_shape_owners()
	if owners.size()!=1:
		return {}
	var owner: int = owners[0]
	if body.shape_owner_get_owner(owner)!=node or body.is_shape_owner_disabled(owner) or body.shape_owner_get_shape_count(owner)!=1:
		return {}
	var absolute := body.shape_owner_get_shape_index(owner,0)
	if absolute!=0 or body.shape_find_owner(absolute)!=owner or body.shape_owner_get_shape(owner,0)!=node.shape:
		return {}
	if not node.transform.is_finite() or body.shape_owner_get_transform(owner)!=node.transform:
		return {}
	var body_rid := body.get_rid()
	var shape_rid := node.shape.get_rid()
	var space := _game.get_world_3d().space
	if not space.is_valid() or not body_rid.is_valid() or not shape_rid.is_valid():
		return {}
	if PhysicsServer3D.body_get_space(body_rid)!=space or PhysicsServer3D.body_get_object_instance_id(body_rid)!=body.get_instance_id():
		return {}
	if PhysicsServer3D.body_get_collision_layer(body_rid)!=body.collision_layer or PhysicsServer3D.body_get_collision_mask(body_rid)!=body.collision_mask:
		return {}
	if PhysicsServer3D.body_get_shape_count(body_rid)!=1:
		return {}
	var registered := PhysicsServer3D.body_get_shape(body_rid,absolute)
	if registered!=shape_rid or PhysicsServer3D.body_get_shape_transform(body_rid,absolute)!=node.transform:
		return {}
	# The server exposes no per-body shape-disabled getter in the pinned tag.
	# Node and owner must be enabled; no hidden server-state claim is made.
	return {"owner":owner,"index":absolute,"rid":registered,"frame":node.transform}

func _panel_box(panel: Node3D, leaf: AnimatableBody3D, collider: CollisionShape3D, slot: int, i: int) -> Dictionary:
	var kind_index := 0 if i<4 else (1 if i==4 else (3 if slot==3 else 2))
	var size: Vector3 = BOX_SIZES[kind_index]
	var center: Vector3 = BOX_CENTERS[kind_index]
	var box := collider.shape as BoxShape3D
	if not is_instance_valid(box) or box.size!=size or panel.get("panel_size")!=size or panel.get("panel_center")!=center:
		return {}
	if collider.position!=center or collider.transform!=Transform3D(Basis.IDENTITY,center) or collider.top_level:
		return {}
	var server := _registered_server_shape(leaf,collider)
	if server.is_empty():
		return {}
	var shape_rid: RID = server["rid"]
	if PhysicsServer3D.shape_get_type(shape_rid)!=PhysicsServer3D.SHAPE_BOX:
		return {}
	var data: Variant = PhysicsServer3D.shape_get_data(shape_rid)
	if not data is Vector3 or data!=size*0.5:
		return {}
	return {"resource":box.get_instance_id(),"rid":box.get_rid(),"size":size,"server":server}

func _panel_set(car: RigidBody3D, slot: int) -> Dictionary:
	if not is_instance_valid(car) or not car.get_rid().is_valid():
		return {}
	var doors: Variant = car.get("doors")
	if not doors is Array or doors.size()!=6:
		return {}
	var panel_script := PICKUP_PANEL if slot==3 else BASE_PANEL
	var pivots := PICKUP_PANEL_PIVOTS if slot==3 else SUV_PANEL_PIVOTS
	var rids: Array[RID] = [car.get_rid()]
	var panel_ids: Array[int] = []
	var leaf_ids: Array[int] = []
	var collider_ids: Array[int] = []
	var resource_ids: Array[int] = []
	var shape_rids: Array[RID] = []
	var boxes: Array[Dictionary] = []
	for i: int in range(PANEL_NAMES.size()):
		var panel := doors[i] as Node3D
		if not _script_is(panel,panel_script) or not _same_mount(panel,car) or panel.get("vehicle")!=car \
				or panel.name!=PANEL_NAMES[i] or panel.get("kind")!=PANEL_KINDS[i] or panel.position!=pivots[i] \
				or panel.get("seat_index")!=(i if i<4 else -1) or panel.get("is_open")!=false \
				or not is_finite(float(panel.get("fraction"))) or float(panel.get("fraction"))!=0.0 or panel.get_instance_id() in panel_ids:
			return {}
		var leaf := panel.get("leaf") as AnimatableBody3D
		if not _same_mount(leaf,panel) or leaf.name!=&"MovingPanel" or leaf.collision_layer!=16 \
				or leaf.collision_mask!=(2|4|8) or leaf.sync_to_physics or leaf.position!=Vector3.ZERO or not leaf.get_rid().is_valid() \
				or leaf.get_rid() in rids or leaf.get_instance_id() in leaf_ids:
			return {}
		var collider := panel.get("collider") as CollisionShape3D
		if not _same_mount(collider,leaf) or collider.disabled or not collider.shape is BoxShape3D \
				or collider.get_instance_id() in collider_ids:
			return {}
		if panel.top_level or panel.transform!=Transform3D(Basis.IDENTITY,pivots[i]):
			return {}
		if leaf.top_level or leaf.transform!=Transform3D.IDENTITY or leaf.get_child_count(true)<1 or leaf.get_child(0,true)!=collider:
			return {}
		var box := _panel_box(panel,leaf,collider,slot,i)
		if box.is_empty() or box["resource"] in resource_ids or box["rid"] in shape_rids:
			return {}
		resource_ids.append(box["resource"])
		shape_rids.append(box["rid"])
		boxes.append(box)
		rids.append(leaf.get_rid())
		panel_ids.append(panel.get_instance_id())
		leaf_ids.append(leaf.get_instance_id())
		collider_ids.append(collider.get_instance_id())
	return {"rids":rids,"panels":panel_ids,"leaves":leaf_ids,"colliders":collider_ids,"boxes":boxes}

func _independent_phase_attested(_frame: int) -> bool:
	# No approved dispatcher or native receipt can bind a caller to the tagged
	# SceneTree.physics_frame signal here. In particular Engine's flag alone includes
	# node callbacks and cannot certify post-sync / pre-node timing. Fail closed.
	return false

func _phase_current(frame: int) -> bool:
	return not NATIVE_RECEIPT_SHA256.is_empty() and Thread.is_main_thread() \
		and frame>0 and Engine.is_in_physics_frame() and Engine.get_physics_frames()==frame \
		and Engine.physics_ticks_per_second==60 and Engine.time_scale==1.0 \
		and ProjectSettings.get_setting("physics/3d/physics_engine")=="GodotPhysics3D" \
		and _independent_phase_attested(frame)

func _pose_owner(body: PhysicsBody3D, world: World3D, space: RID, rid: RID, identity: int, mode: int, frame: int) -> bool:
	if not _phase_current(frame) or not is_instance_valid(body) or not is_instance_valid(world) \
			or not is_instance_valid(_game) or not body.is_inside_tree() or body.is_queued_for_deletion() \
			or _game.get_world_3d()!=world or body.get_world_3d()!=world or world.space!=space \
			or not space.is_valid() or not rid.is_valid() or body.get_rid()!=rid or body.get_instance_id()!=identity:
		return false
	return PhysicsServer3D.body_get_space(rid)==space and PhysicsServer3D.body_get_object_instance_id(rid)==identity \
		and PhysicsServer3D.body_get_mode(rid)==mode

func _body_world_pose(body: PhysicsBody3D, world: World3D, space: RID, mode: int, frame: int) -> Variant:
	if not _phase_current(frame) or not is_instance_valid(body):
		return null
	var rid := body.get_rid()
	var identity := body.get_instance_id()
	if not _pose_owner(body,world,space,rid,identity,mode,frame):
		return null
	# This is the applied GLOBAL body frame, not its shape-relative frame, and
	# not a pending kinematic target. It is not sourced from leaf.global_transform.
	var value: Variant = PhysicsServer3D.body_get_state(rid,PhysicsServer3D.BODY_STATE_TRANSFORM)
	if not _pose_owner(body,world,space,rid,identity,mode,frame) or not value is Transform3D or not value.is_finite():
		return null
	return value

func _panel_physics_stamp(row: Dictionary, car: RigidBody3D, frame: int, panels: Dictionary) -> Dictionary:
	if not _phase_current(frame) or not is_instance_valid(_game) or not is_instance_valid(car) or panels.is_empty():
		return {}
	var world := _game.get_world_3d()
	if world==null or not world.space.is_valid() or car.get_world_3d()!=world:
		return {}
	var space := world.space
	var slot: int = row["slot"]
	var rids: Variant = panels.get("rids")
	var registered: Variant = panels.get("panels")
	var leaves: Variant = panels.get("leaves")
	var doors: Variant = car.get("doors")
	if slot<1 or slot>3 or not rids is Array or rids.size()!=7 or rids[0]!=car.get_rid() \
			or not registered is Array or registered.size()!=6 or not leaves is Array or leaves.size()!=6 \
			or not doors is Array or doors.size()!=6:
		return {}
	var chassis_native: Variant = _body_world_pose(car,world,space,PhysicsServer3D.BODY_MODE_RIGID,frame)
	if not chassis_native is Transform3D or chassis_native!=car.global_transform:
		return {}
	var chassis: Transform3D = chassis_native
	# No subject leaf may nominate its own expected pose. Use the applied
	# chassis state, independently agreed phase and pinned authored closed pivots.
	var pivots := PICKUP_PANEL_PIVOTS if slot==3 else SUV_PANEL_PIVOTS
	var applied: Array = []
	for i: int in range(PANEL_NAMES.size()):
		var panel := doors[i] as Node3D
		if not _same_mount(panel,car) or panel.get_instance_id()!=registered[i]:
			return {}
		var leaf := panel.get("leaf") as AnimatableBody3D
		if not _same_mount(leaf,panel) or leaf.get_instance_id()!=leaves[i] or leaf.get_rid()!=rids[i+1]:
			return {}
		var expected := chassis*Transform3D(Basis.IDENTITY,pivots[i])
		if not expected.is_finite() or panel.global_transform!=expected or leaf.global_transform!=expected:
			return {}
		var physical: Variant = _body_world_pose(leaf,world,space,PhysicsServer3D.BODY_MODE_KINEMATIC,frame)
		if not physical is Transform3D or physical!=expected or not _same_mount(leaf,panel) \
				or leaf.global_transform!=expected or panel.global_transform!=expected:
			return {}
		applied.append([i,leaves[i],rids[i+1],physical])
	if not _phase_current(frame) or not is_instance_valid(car) or car.global_transform!=chassis \
			or _body_world_pose(car,world,space,PhysicsServer3D.BODY_MODE_RIGID,frame)!=chassis:
		return {}
	return {"contract":PHASE_CONTRACT,"frame":frame,"world":world.get_instance_id(),"space":space,
		"vehicle":car.get_instance_id(),"chassis_rid":rids[0],"chassis":chassis,"leaves":applied}


func _mount_snapshot(row: Dictionary, car: RigidBody3D, frame: int) -> Dictionary:
	# This reads only the current registrations. No terrain provider or ray.
	var slot: int = row["slot"]
	if slot<1 or slot>3 or _fleet.size()!=4 or _fleet[slot]!=car:
		return {}
	var scene := _game.get_world_3d()
	if scene==null or not scene.space.is_valid() or car.get_world_3d()!=scene or _stream.get_world_3d()!=scene or _player.get_world_3d()!=scene:
		return {}
	var chassis := car.get_rid()
	if not chassis.is_valid() or PhysicsServer3D.body_get_space(chassis)!=scene.space or PhysicsServer3D.body_get_object_instance_id(chassis)!=car.get_instance_id():
		return {}
	var panels := _panel_set(car,slot)
	if panels.is_empty():
		return {}
	var ground := _ground_stamp(_anchor_ground(row,frame))
	if ground.is_empty() or ground["body_rid"] in panels["rids"]:
		return {}
	var actors: Array = [_game.get_instance_id(),_game.get_tree().get_instance_id(),_game.get_viewport().get_instance_id(),
		scene.get_instance_id(),scene.space.get_id(),_products.get_instance_id(),_save.get_instance_id(),
		_lan.get_instance_id(),_stream.get_instance_id(),_player.get_instance_id(),car.get_parent().get_instance_id(),
		car.get_instance_id(),chassis.get_id()]
	return {"slot":slot,"actors":actors,"panel_signature":panels,"ground":ground}

func _mount_digest(stamp: Dictionary, epoch: int) -> String:
	# Closed, ordered, primitive array. Never hash Dictionary iteration order,
	# object display strings, truncated floats, or raw RID/Object serialization.
	var p: Dictionary = stamp["panel_signature"]
	var g: Dictionary = stamp["ground"]
	var s: Dictionary = g["server"]
	var values: Array = [MOUNT_DOMAIN,Policy.BASE,TREE,Policy.OWNER,OWNER_LR116,Policy.STAGE,
		PHASE_CONTRACT,ENGINE_SOURCE_TAG,PROJECT_SHA256,epoch,stamp["slot"],stamp["actors"],
		g["tile"],g["body"],g["body_rid"].get_id(),g["shape"],g["resource"],g["resource_rid"].get_id(),
		g["ready_frame"],g["shape_frame"],s["owner"],s["index"],s["rid"].get_id(),s["frame"]]
	for i: int in range(6):
		var b: Dictionary = p["boxes"][i]
		var r: Dictionary = b["server"]
		values.append([i,p["panels"][i],p["leaves"][i],p["rids"][i+1].get_id(),p["colliders"][i],
			b["resource"],b["rid"].get_id(),b["size"],r["owner"],r["index"],r["rid"].get_id(),r["frame"]])
	return var_to_bytes(values).hex_encode().sha256_text()

func _matches_expected(stamp: Dictionary, expected: String, epoch: int) -> bool:
	return epoch>0 and not expected.is_empty() and not stamp.is_empty() and _mount_digest(stamp,epoch)==expected

func _mount_current(row: Dictionary, car: RigidBody3D, frame: int, scope: int) -> bool:
	if _expected_mount.is_empty() or _mounted.is_empty() or row!=Policy.bay(_vehicle):
		return false
	var current := _mount_snapshot(row,car,frame)
	return not current.is_empty() and current==_mounted and _matches_expected(current,_expected_mount,scope)

func _read_scope(row: Dictionary, scope: int, frame: int, stamp: int, car: RigidBody3D, pose: Transform3D, phase: Dictionary) -> bool:
	if NATIVE_RECEIPT_SHA256.is_empty() or _scope!=scope or not is_instance_valid(car) or not Engine.is_in_physics_frame() \
			or phase.is_empty() or phase.get("frame")!=frame or not _phase_current(frame):
		return false
	var now := Time.get_ticks_msec()
	if not Policy.same_sample(scope,_scope,_live_role(scope,now),_lease_role,stamp,now):
		return false
	if car.global_transform!=pose or not _local_safe(car) or not _mount_current(row,car,frame,scope):
		return false
	if _panel_physics_stamp(row,car,frame,_mounted["panel_signature"])!=phase:
		return false
	var after := Time.get_ticks_msec()
	return _phase_current(frame) and Policy.same_sample(scope,_scope,_live_role(scope,after),_lease_role,stamp,after) \
		and is_instance_valid(car) and car.global_transform==pose and _local_safe(car)

func _area_current(row: Dictionary, car: RigidBody3D, scope: int, frame: int, stamp: int, pose: Transform3D, phase: Dictionary) -> bool:
	if not _read_scope(row,scope,frame,stamp,car,pose,phase):
		return false
	var landmark: Vector2 = row["center"]
	var at := Vector3(landmark.x,row["ground_y"],landmark.y)
	var ready: Variant = _stream.call("is_area_ready",pose.origin,4.25)
	if not _read_scope(row,scope,frame,stamp,car,pose,phase) or not ready is bool or not ready:
		return false
	ready=_stream.call("is_area_ready",at,4.25)
	if not _read_scope(row,scope,frame,stamp,car,pose,phase) or not ready is bool or not ready:
		return false
	if row["shore_child"]<0:
		var cell: Variant = _stream.call("cell_for",at)
		if not _read_scope(row,scope,frame,stamp,car,pose,phase) or cell!=row["cell"]:
			return false
	return true

func _read_dry_tyre_support(row: Dictionary, car: RigidBody3D, scope: int, frame: int,
		stamp: int, pose: Transform3D, phase: Dictionary) -> Dictionary:
	if not _read_scope(row,scope,frame,stamp,car,pose,phase):
		return {}
	if not _area_current(row,car,scope,frame,stamp,pose,phase):
		return {}
	var first_ground: Dictionary = _mounted["ground"]
	var panels: Dictionary = _mounted["panel_signature"]
	var slot: int = row["slot"]
	var live_game: Node3D = _game
	var live_stream: Node3D = _stream
	var live_player: CharacterBody3D = _player
	var space := live_game.get_world_3d()
	if space==null or space.direct_space_state==null or car.get_world_3d()!=space or live_stream.get_world_3d()!=space or live_player.get_world_3d()!=space:
		return {}
	var scene_space := space.direct_space_state
	if not _read_scope(row,scope,frame,stamp,car,pose,phase):
		return {}
	var rids: Array[RID] = panels["rids"]
	var up := pose.basis.orthonormalized().y
	var points: Array = Policy.PICKUP_ANCHORS if slot==3 else Policy.SUV_ANCHORS
	var ray_length: float = Policy.PICKUP_RAY_M if slot==3 else Policy.SUV_RAY_M
	var accepted_models: Array[float] = []
	for i: int in range(points.size()):
		if not _read_scope(row,scope,frame,stamp,car,pose,phase):
			return {}
		var origin: Vector3 = pose*points[i]
		var ray := PhysicsRayQueryParameters3D.create(origin,origin-up*ray_length,1|16,rids)
		var hit := scene_space.intersect_ray(ray)
		if not _read_scope(row,scope,frame,stamp,car,pose,phase):
			return {}
		var body := hit.get("collider") as StaticBody3D
		var index: Variant = hit.get("shape")
		if not is_instance_valid(body) or body.get_instance_id()!=first_ground["body"] or not index is int or index!=0 \
				or hit.get("rid")!=first_ground["body_rid"] or hit.get("collider_id")!=first_ground["body"]:
			return {}
		if not hit.get("position") is Vector3 or not hit.get("normal") is Vector3:
			return {}
		var contact: Vector3 = hit["position"]
		var normal: Vector3 = hit["normal"]
		if not contact.is_finite() or not _read_scope(row,scope,frame,stamp,car,pose,phase):
			return {}
		var ready: Variant = live_stream.call("is_ground_ready",contact)
		if not _read_scope(row,scope,frame,stamp,car,pose,phase) or not ready is bool or not ready:
			return {}
		var surveyed: Variant = live_game.call("_shore_height",contact.x,contact.z)
		if not _read_scope(row,scope,frame,stamp,car,pose,phase) or not (surveyed is float or surveyed is int):
			return {}
		var water: Variant = live_player.call("water_surface_at",contact.x,contact.z)
		# No previously captured object or physics state is read after the
		# provider until the current epoch, world, role, frame and pose pass.
		if not _read_scope(row,scope,frame,stamp,car,pose,phase):
			return {}
		if _game!=live_game or _stream!=live_stream or _player!=live_player or _game.get_world_3d()!=space:
			return {}
		if not (water is float or water is int) or not Policy.support_fits(row,contact,normal,float(surveyed),float(water)):
			return {}
		var original_compression: Variant = car.get("compression")
		if not original_compression is Array or original_compression.size()!=4:
			return {}
		var modeled := Policy.positive_spring_model(slot,origin.distance_to(contact),original_compression[i])
		if modeled<=0.0:
			return {}
		accepted_models.append(modeled)
	if accepted_models.size()!=4 or not _read_scope(row,scope,frame,stamp,car,pose,phase):
		return {}
	return {"ground":first_ground.duplicate(true),"panel_signature":panels.duplicate(true),"count":accepted_models.size(),
		"min_modeled_compression_m":accepted_models.min(),"panel_world_pose":phase.duplicate(true)}

func _ground_still_current(row: Dictionary, frame: int, car: RigidBody3D, evidence: Dictionary, phase: Dictionary) -> bool:
	return not evidence.is_empty() and evidence.get("count")==4 and evidence.get("panel_world_pose")==phase \
		and _panel_set(car,row["slot"])==evidence.get("panel_signature") \
		and _ground_stamp(_anchor_ground(row,frame))==evidence.get("ground")

func _live_role(scope: int, now_ms: int) -> bool:
	return _scope==scope and scope>0 and _lease_role==PROFILE and Policy.lease_window(_issued_ms,_limit_ms,now_ms) \
		and _bound_offline() and _current_fleet()

func observe(scope: int, id: String) -> Dictionary:
	if NATIVE_RECEIPT_SHA256.is_empty() or scope<=0 or scope!=_scope or id!=_vehicle \
			or not Thread.is_main_thread() or not Engine.is_in_physics_frame():
		return _result("hold","no_exact_local_observer_or_wrong_physics_scope",id)
	var frame: int = Engine.get_physics_frames()
	if not _phase_current(frame):
		_reset_interval()
		return _result("hold","no_independent_pre_node_solver_phase",id)
	var stamp: int = Time.get_ticks_msec()
	if not _live_role(scope,stamp):
		revoke(scope)
		return _result("hold","stale_owned_offline_role_or_expired_lease",id)
	var row := Policy.bay(id)
	var car: RigidBody3D = _fleet[row["slot"]]
	var pose := car.global_transform
	var phase := _panel_physics_stamp(row,car,frame,_mounted.get("panel_signature",{}))
	if phase.is_empty():
		_reset_interval()
		return _result("hold","applied_chassis_or_panel_pose_unmatched",id)
	if not _read_scope(row,scope,frame,stamp,car,pose,phase):
		if _scope==scope:
			_reset_interval()
		return _result("hold","original_mount_or_local_occupancy_changed",id)
	if frame==_last_frame:
		if _last_physics_stamp!=phase:
			_reset_interval()
			return _result("hold","same_frame_applied_panel_pose_changed",id)
		return _result("observe","repeated_physics_frame_not_counted",id)
	var at := pose.origin
	var stock_height: Variant = _game.call("_shore_height",at.x,at.z)
	if not _read_scope(row,scope,frame,stamp,car,pose,phase) or not (stock_height is float or stock_height is int) or not Policy.pose_fits(row,pose,float(stock_height)):
		if _scope==scope:
			_reset_interval()
		return _result("hold","not_unoccupied_stationary_inside_dry_stock_bay_pose",id)
	var evidence := _read_dry_tyre_support(row,car,scope,frame,stamp,pose,phase)
	if not _read_scope(row,scope,frame,stamp,car,pose,phase):
		if _scope==scope:
			revoke(scope)
		return _result("hold","binding_changed_during_read_no_park_evidence",id)
	var still_supported := _ground_still_current(row,frame,car,evidence,phase)
	if not _read_scope(row,scope,frame,stamp,car,pose,phase):
		if _scope==scope:
			revoke(scope)
		return _result("hold","binding_changed_at_final_support_read",id)
	if not still_supported:
		_reset_interval()
		return _result("hold","all_four_current_original_ground_shapes_required",id)
	var ground: Dictionary = evidence["ground"]
	if _support_identity!=ground["body"] or _shape_identity!=ground["shape"] \
			or _stage_ready_frame!=ground["ready_frame"] or _resource_identity!=ground["resource"] \
			or _support_frame!=ground["shape_frame"] or _panel_signature!=evidence["panel_signature"] \
			or frame!=_last_frame+1 or _anchor_pose.origin.distance_to(at)>.045 or _anchor_pose.basis.z.dot(pose.basis.z)<.9996:
		_frames=0
		_anchor_pose=pose
		_support_identity=ground["body"]
		_shape_identity=ground["shape"]
		_resource_identity=ground["resource"]
		_stage_ready_frame=ground["ready_frame"]
		_support_frame=ground["shape_frame"]
		_panel_signature=evidence["panel_signature"]
	_last_frame=frame
	_last_physics_stamp=phase.duplicate(true)
	_frames=mini(Policy.REQUIRED_FRAMES,_frames+1)
	return _result("source_sample","four_original_ground_rays_with_positive_nominal_spring_model_only",id) \
		if _frames==Policy.REQUIRED_FRAMES else _result("observe","await_uninterrupted_original_support_window",id)
