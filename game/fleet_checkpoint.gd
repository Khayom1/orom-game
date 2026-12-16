extends RefCounted
## Private state for streamed vehicles. The original four network slots remain
## in WorldSave.cars. Catalog comes from trusted placement code, never a save.
const Layout=preload("res://game/rural_layout.gd")
const BASE_IDS:=["beach","family_01_car","family_03_car","bogiston_pickup"]
const KINDS:=["sedan","hatchback","suv","pass_wagon","utility_pickup","minibus","light_truck"]
const MAX_ADDITIONS:=60
const MAX_ENCODED:=131072
var _revision:=0
var _ids:Array=[]
var _defaults:Dictionary={}
var _records:Dictionary={}
var _live:Dictionary={}
var _network:=false
var _guest:=false
var _decode_cargo:Callable

static func _token(value:Variant) -> bool:
	return value is String and value.length()<=64 and value.is_valid_identifier()

static func _number(value:Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _pose(t:Variant) -> bool:
	if not t is Transform3D or not Layout.contains_position(t.origin):return false
	var rotation:Basis=t.basis
	if not rotation.is_finite() or absf(rotation.determinant()-1.0)>.002:return false
	var axes:Basis=rotation.transposed()*rotation
	for i in 3:
		if axes[i].distance_to(Basis.IDENTITY[i])>.002:return false
	return true

func configured() -> bool:
	return _revision>0

func configure(definitions:Array,revision:int) -> bool:
	if configured() or revision<1 or revision>65535 or definitions.is_empty() or definitions.size()>MAX_ADDITIONS:return false
	var defaults:Dictionary={}
	for spec in definitions:
		if not spec is Dictionary:return false
		for field in ["id","owner","home"]:
			if not _token(spec.get(field)):return false
		if defaults.has(spec.id) or BASE_IDS.has(spec.id) or not KINDS.has(spec.get("kind")):return false
		if not spec.get("at") is Vector2 or not spec.at.is_finite() or not Layout.BOUNDS.has_point(spec.at):return false
		if not _number(spec.get("yaw")) or not _number(spec.get("ground_clearance")):return false
		if spec.ground_clearance<.1 or spec.ground_clearance>2.5:return false
		var count:Variant=spec.get("door_count",6)
		var since:Variant=spec.get("since",1)
		var cargo:Variant=spec.get("cargo",spec.kind=="utility_pickup")
		var access:Variant=spec.get("default_access",false)
		if not access is bool or (access and spec.owner!="fleet_pool"):return false
		if not count is int or count<1 or count>8 or not since is int or since<1 or since>revision:return false
		if not cargo is bool or (cargo and spec.kind not in ["utility_pickup","light_truck"]):return false
		var doors:Array=[]
		doors.resize(count)
		doors.fill(false)
		var at:Vector2=spec.at
		var spawn:=Vector3(at.x,Layout.walk_height(at.x,at.y)+spec.ground_clearance,at.y)
		var pose:=Transform3D(Basis(Vector3.UP,spec.yaw),spawn)
		if not _pose(pose):return false
		var row:={"id":spec.id,"owner":spec.owner,"home":spec.home,"kind":spec.kind,"since":since,"transform":pose,"access":access,"doors":doors}
		if cargo:row.cargo=[]
		defaults[spec.id]=row
	_defaults=defaults
	_records=defaults.duplicate(true)
	_ids=defaults.keys()
	_ids.sort()
	_revision=revision
	return true

func bind_pickup(pickup:Node) -> void:
	# Reuse the production cargo validator; no inactive bodies instantiated.
	if pickup.has_method("_decode_cargo"):_decode_cargo=Callable(pickup,"_decode_cargo")

func unsupported(data:Variant) -> bool:
	return not configured() or not data is Dictionary or not data.get("version") is int or data.version!=1 or not data.get("revision") is int or data.revision>_revision

func _valid_row(row:Dictionary) -> bool:
	if not _token(row.get("id")) or not _defaults.has(row.id):return false
	var spec:Dictionary=_defaults[row.id]
	if row.size()!=spec.size() or not row.get("since") is int or row.since!=spec.since:return false
	for key in ["owner","home","kind"]:
		if not row.get(key) is String or row[key]!=spec[key]:return false
	if not _pose(row.get("transform")) or not row.get("access") is bool:return false
	if not row.get("doors") is Array or row.doors.size()!=spec.doors.size():return false
	for opened in row.doors:
		if not opened is bool:return false
	if spec.has("cargo"):
		if not _decode_cargo.is_valid() or not row.get("cargo") is Array:return false
		var result:Dictionary=_decode_cargo.call(row.cargo)
		if not result.ok or result.items!=row.cargo:return false
	return true

func _decode(data:Variant) -> Dictionary:
	if unsupported(data) or data.size()!=3 or data.revision<1:return {}
	if not data.get("vehicles") is Array or data.vehicles.size()>_ids.size():return {}
	if var_to_bytes(data).size()>MAX_ENCODED:return {}
	var next:Dictionary={}
	for row in data.vehicles:
		if not row is Dictionary or not _valid_row(row) or next.has(row.id) or row.since>data.revision:return {}
		next[row.id]=row.duplicate(true)
	for id in _ids:
		if next.has(id):continue
		# Only vehicles explicitly added after the saved revision get defaults.
		if _defaults[id].since<=data.revision:return {}
		next[id]=_defaults[id].duplicate(true)
	return next

func valid(data:Variant) -> bool:
	return not _decode(data).is_empty()

func _matches(car:RigidBody3D,id:String) -> bool:
	if not is_instance_valid(car) or not car.is_inside_tree() or not car.is_node_ready() or car.is_queued_for_deletion():return false
	if not _defaults.has(id) or car.get_meta("vehicle_id","")!=id:return false
	var spec:Dictionary=_defaults[id]
	if car.get_meta("owner_id","")!=spec.owner or car.get_meta("home_id","")!=spec.home:return false
	if car.get_meta("vehicle_kind","suv")!=spec.kind or not car.has_method("set_guest_access") or not car.has_method("reset_controls"):return false
	if not car.get("doors") is Array or car.doors.size()!=spec.doors.size():return false
	if car.has_method("cargo_manifest")!=spec.has("cargo"):return false
	return not spec.has("cargo") or car.has_method("restore_cargo_manifest") and car.has_method("_decode_cargo")

func _read(id:String) -> Dictionary:
	var row:Dictionary=_records[id].duplicate(true)
	if not _live.has(id) or _guest:return row
	if not is_instance_valid(_live[id]):return {}
	var car:RigidBody3D=_live[id]
	if not _matches(car,id):return {}
	row.transform=car.global_transform
	if not _network:row.access=car.guest_access
	for i in car.doors.size():row.doors[i]=car.doors[i].is_open
	if row.has("cargo"):row.cargo=car.cargo_manifest()
	return row if _valid_row(row) else {}

func saved_vehicle(id:String) -> Dictionary:
	return _read(id) if _records.has(id) else {}

func capture() -> Dictionary:
	var rows:Array=[]
	for id in _ids:
		var row:=_read(id)
		if row.is_empty():return {}
		rows.append(row)
	var data:={"version":1,"revision":_revision,"vehicles":rows}
	return data if var_to_bytes(data).size()<=MAX_ENCODED else {}

func _can_apply(car:RigidBody3D,row:Dictionary) -> bool:
	if not _matches(car,row.id):return false
	return not row.has("cargo") or car._decode_cargo(row.cargo).get("ok",false)

func _apply(car:RigidBody3D,row:Dictionary) -> void:
	car.freeze=true
	car.global_transform=row.transform
	car.linear_velocity=Vector3.ZERO
	car.angular_velocity=Vector3.ZERO
	car.reset_controls()
	car.engine_running=false
	car.set_meta("stream_frozen",true)
	car.set_guest_access(false if _network else row.access)
	for i in row.doors.size():
		car.doors[i].is_open=row.doors[i]
		car.doors[i].fraction=1.0 if row.doors[i] else 0.0
	if row.has("cargo"):
		car.restore_cargo_manifest(row.cargo)
		car.freeze=true # applying cargo may wake a previously hibernated truck

func attach_vehicle(car:RigidBody3D) -> bool:
	if not is_instance_valid(car):return false
	var id:String=car.get_meta("vehicle_id","")
	if _live.has(id) or not _records.has(id) or not _can_apply(car,_records[id]):return false
	_apply(car,_records[id])
	_live[id]=car
	return true

func detach_vehicle(car:RigidBody3D) -> bool:
	if not is_instance_valid(car):return false
	var id:String=car.get_meta("vehicle_id","")
	if _live.get(id)!=car:return false
	var next:=_read(id)
	if next.is_empty():return false
	_records[id]=next
	_live.erase(id)
	return true

func restore(world:Dictionary) -> bool:
	var next:Dictionary=_decode(world.fleet_extension) if world.has("fleet_extension") else _defaults.duplicate(true)
	if next.is_empty():return false
	# Validate every bound body first; do not partially move the fleet.
	for id in _live:
		if not is_instance_valid(_live[id]) or not _can_apply(_live[id],next[id]):return false
	for id in _live:_apply(_live[id],next[id])
	_records=next
	return true

func session_changed(state:String) -> void:
	var active:=state in ["hosting","connecting","connected"]
	if active!=_network:
		for id in _live:
			if not is_instance_valid(_live[id]):continue
			var car:RigidBody3D=_live[id]
			if not _matches(car,id):continue
			if active:_records[id].access=car.guest_access
			car.set_guest_access(false if active else _records[id].access)
	_network=active
	_guest=state in ["connecting","connected"]
