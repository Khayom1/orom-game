extends Node
## Atomic offline world checkpoints. Network guest state never replaces a
## player's own world. Reading Variant bytes never permits Object construction.
const Rural=preload("res://game/rural_layout.gd")
const FleetCheckpoint=preload("res://game/fleet_checkpoint.gd")
const PLAYER_RADIUS:=.33 # leave 4 cm around the standing capsule
const CAR_RADIUS:=2.65 # conservative half diagonal of the longest body
const MAGIC:="OROMWORLD2"
const MAX_BYTES:=2097152
var game: Node3D
var path:="user://OROM-world-v2.save"
var enabled:=true
var last_error:=""
var saves:=0
var restores:=0
var _elapsed:=0.0
var _remote:=false
var _offline: Dictionary={}
var _pending: Dictionary={}
var _pending_stops:Dictionary={}
var _restore_blocked:=false
# Unlike a transient restore failure, a disk block cannot be lifted by LAN
# disconnect or an in-memory restore. Never overwrite an unreadable world.
var _disk_error:=""
var _preserve_primary:=false
var _loading_backup:=false
var _restore_deadline:=0
var _fleet:=FleetCheckpoint.new()

# Register the trusted additive placement catalog BEFORE setup(owner_game).
# Never derive it from currently streamed cars or an untrusted checkpoint.
func register_fleet(definitions:Array,revision:=1) -> bool:
	if game!=null or _fleet.configured():return false
	if _fleet.configure(definitions,revision):return true
	_disk_error="invalid_fleet_catalog"
	return false

func attach_vehicle(car:RigidBody3D) -> bool:
	return _fleet.attach_vehicle(car)

func detach_vehicle(car:RigidBody3D) -> bool:
	return _fleet.detach_vehicle(car)

func saved_vehicle(id:String) -> Dictionary:
	return _fleet.saved_vehicle(id)

func _configure_provider(provider:Object) -> bool:
	if _fleet.configured() or not provider.has_method("additional_fleet_catalog"):return true
	var supplied:Variant=provider.call("additional_fleet_catalog")
	if not supplied is Dictionary or not supplied.get("definitions") is Array or not supplied.get("revision") is int:
		_disk_error="invalid_fleet_catalog"
		return false
	return register_fleet(supplied.definitions,supplied.revision)

func setup(owner_game: Node3D) -> void:
	# ProductWorld has already initialized. Always bind before opening disk.
	_configure_provider(owner_game.products)
	game=owner_game
	if _fleet.configured():
		for car in game.products.fleet:
			if car.get_meta("vehicle_id","")=="bogiston_pickup":_fleet.bind_pickup(car)
	enabled=not game.inspection and not game.smoke_test and not game.android_test
	game.products.lan.status_changed.connect(_session_changed)
	if enabled:
		if _disk_error.is_empty():_load_checkpoint()
		else:last_error=_disk_error
		if not _disk_error.is_empty():
			var message:="Сабти пешина ҳифз шуд. Сабти нав ғайрифаъол аст."
			if _disk_error=="unsupported_world_checkpoint":message="Ин сабт бо бозӣ мувофиқ нест. Сабти нав ғайрифаъол аст."
			game.call_deferred("_show_subtitle",message,"",7.0)

func _unsupported(source:String,value:Dictionary) -> bool:
	# A newer build may change the envelope, version, or terrain revision.
	# Do not silently downgrade either generation of its world.
	if not value.is_empty():
		if value.has("fleet_extension") and _fleet.unsupported(value.fleet_extension):return true
		return not value.get("version") is int or value.version!=2 or (value.has("ridge_revision") and (not value.ridge_revision is int or value.ridge_revision!=1))
	var file:=FileAccess.open(source,FileAccess.READ)
	if file==null:return true
	var header:=file.get_buffer(mini(file.get_length(),MAGIC.length())).get_string_from_ascii()
	file.close()
	return header.length()==MAGIC.length() and header.begins_with("OROMWORLD") and header!=MAGIC

func _load_checkpoint() -> void:
	var primary:=FileAccess.file_exists(path)
	var backup:=FileAccess.file_exists(path+".bak")
	if not primary and not backup:
		if FileAccess.file_exists(path+".tmp"):
			_disk_error="interrupted_world_save"
			last_error=_disk_error
		return
	var stored:=read_file(path) if primary else {}
	var previous:=read_file(path+".bak") if backup else {}
	if (primary and _unsupported(path,stored)) or (backup and _unsupported(path+".bak",previous)):
		_disk_error="unsupported_world_checkpoint"
	elif primary and _valid(stored):
		restore_state(stored)
		return
	elif backup and _valid(previous):
		# A good backup stays in place on the first recovery write. Keep the
		# rejected file byte-for-byte in one bounded, non-overwriting slot.
		_preserve_primary=primary
		if primary and FileAccess.file_exists(path+".rejected"):_disk_error="world_quarantine_occupied"
		_loading_backup=restore_state(previous)
	else:
		_disk_error="no_valid_world_checkpoint"
	last_error=_disk_error

func capture_state() -> Dictionary:
	if game==null or game.products==null:return {}
	var cars: Array=[]
	for car in game.products.fleet:
		var row:={"id":str(car.get_meta("vehicle_id","")),"transform":car.global_transform,"doors":[],"access":game.products.offline_vehicle_access(cars.size())}
		for door in car.doors:row.doors.append(bool(door.is_open))
		if car.has_method("cargo_manifest"):row.cargo=car.cargo_manifest()
		cars.append(row)
	var at: Vector3=game.player.global_position
	if game.products.seat>=0:
		var exit_at: Vector3=game.products.vehicle.safe_exit_position(game.player,game.products.seat,true)
		if exit_at.is_finite():at=exit_at
		else:at=game.player.last_safe_position
	var lodge_doors: Array=[]
	for door in game.lodges.doors:lodge_doors.append(door.is_open)
	var village_doors: Array=[]
	for door in game.settlement.doors:village_doors.append(door.is_open)
	var state:={"version":2,"ridge_revision":1,"time":game.climate.elapsed_seconds,"player":{"position":at,"yaw":game.player.yaw,"first_person":game.player.first_person},"cars":cars,
		"lodge_doors":lodge_doors,"village_doors":village_doors,"rural_world":game.rural_world.capture_state(),
		"rural_life":game.rural_life.save_state() if game.rural_life!=null else {},
		"rural_fauna":game.rural_fauna.capture_state() if game.get("rural_fauna")!=null else {},
		"rural_trip":game.rural_life.capture_trip_state() if game.rural_life.has_method("capture_trip_state") else {},
		"guests":game.life.dialogue.snapshot(),"households":game.village._memory_snapshot()}
	if _fleet.configured():
		state.fleet_extension=_fleet.capture()
		if state.fleet_extension.is_empty():return {}
	return state

func _valid(value: Dictionary) -> bool:
	if not value.get("version") is int or value.version!=2 or not value.get("player") is Dictionary or not value.get("cars") is Array:return false
	if value.has("ridge_revision") and (not value.ridge_revision is int or value.ridge_revision!=1):return false
	if value.has("fleet_extension") and not _fleet.valid(value.fleet_extension):return false
	var p: Dictionary=value.player
	if not p.get("position") is Vector3 or not Rural.contains_position(p.position):return false
	if not p.get("yaw") is float and not p.get("yaw") is int:return false
	if not value.get("time") is float and not value.get("time") is int:return false
	if not is_finite(float(p.yaw)) or not is_finite(float(value.time)) or float(value.time)<0 or float(value.time)>86400000:return false
	if game==null or value.cars.size()!=game.products.fleet.size():return false
	var ids: Dictionary={}
	for i in value.cars.size():
		var row: Variant=value.cars[i]
		if not row is Dictionary or str(row.get("id",""))!=str(game.products.fleet[i].get_meta("vehicle_id","")) or ids.has(row.id):return false
		ids[row.id]=true
		if not row.get("transform") is Transform3D:return false
		var t: Transform3D=row.transform
		if not Rural.contains_position(t.origin) or not t.basis.is_finite() or absf(t.basis.determinant()-1)>.05:return false
		if not row.get("doors") is Array or row.doors.size()!=game.products.fleet[i].doors.size() or not row.get("access") is bool:return false
		for opened in row.doors:
			if not opened is bool:return false
		if row.has("cargo"):
			if not game.products.fleet[i].has_method("_decode_cargo") or not game.products.fleet[i]._decode_cargo(row.cargo).get("ok",false):return false
	for pair in [["lodge_doors",game.lodges.doors.size()],["village_doors",game.settlement.doors.size()]]:
		var data: Variant=value.get(pair[0])
		if not data is Array or data.size()!=pair[1]:return false
		for opened in data:
			if not opened is bool:return false
	for key in ["rural_world","rural_life","guests","households"]:
		if not value.get(key) is Dictionary:return false
	if not value.player.get("first_person",false) is bool:return false
	if not game.rural_world.valid_state(value.rural_world):return false
	if game.rural_life!=null and not game.rural_life._validate_saved(value.rural_life):return false
	if value.has("rural_fauna"):
		if not value.rural_fauna is Dictionary or game.get("rural_fauna")==null or not game.rural_fauna.valid_state(value.rural_fauna):return false
	var trip:Variant=value.get("rural_trip",{})
	if not trip is Dictionary or var_to_bytes(trip).size()>8192:return false
	if game.rural_life.has_method("valid_trip_state") and not game.rural_life.valid_trip_state(trip,value.rural_life,value.cars):return false
	return true

# A v2 save from signed code16 stores absolute poses, before the watershed
# cut/fill and stops existed. Translate only the private restore copy, once.
# Keep clearance (including jumps) rather than projecting all saves to ground.
static func _vertex_change(x:float,z:float) -> float:
	if not Rural.RIDGE_BOUNDS.has_point(Vector2(x,z)):return 0.0
	var channel:=Rural.stream_sample(x,z)
	# Outside the old shore blend and channel incision the original height
	# is exactly _landform. The protected spring bank has no new grade.
	if channel.x<=5.0:return 0.0
	return Rural.height(x,z)-Rural._landform(x,z,channel)

static func _ridge_change(at:Vector3) -> float:
	# Match the physical heightmap, not the continuous road formula. Regular
	# 2 m terrain cells have a diagonal between (+X,0) and (0,+Z).
	const STEP:=2.0
	if not Rural.RIDGE_BOUNDS.grow(STEP).has_point(Vector2(at.x,at.z)):return 0.0
	var x:=floorf(at.x/STEP)*STEP
	var z:=floorf(at.z/STEP)*STEP
	var u:=(at.x-x)/STEP
	var v:=(at.z-z)/STEP
	var east:=_vertex_change(x+STEP,z)
	var south:=_vertex_change(x,z+STEP)
	if u+v<=1.0:
		return (1.0-u-v)*_vertex_change(x,z)+u*east+v*south
	return (u+v-1.0)*_vertex_change(x+STEP,z+STEP)+(1.0-v)*east+(1.0-u)*south

func _queue_ridge_stops(value:Dictionary) -> void:
	_pending_stops.clear()
	if value.has("ridge_revision"):return
	var poses:Array[Vector3]=[value.player.position]
	for car in value.cars:poses.append(car.transform.origin)
	for stop in Rural.RIDGE_STOPS:
		var center:Vector3=stop.position
		for at in poses:
			if Vector2(at.x-center.x,at.z-center.z).length_squared()<64.0:
				_pending_stops[stop.id]=center
				break

func _stop_footprints() -> Array[Rect2]:
	# Read the new posts, walls and benches from the actual loaded shapes.
	# No stale hand-maintained list of furniture coordinates.
	var footprints:Array[Rect2]=[]
	for id in _pending_stops:
		var stop:Node3D=game.rural_world._landmark_nodes[id]
		for body in stop.get_children():
			if not body is StaticBody3D:continue
			for part in body.get_children():
				if not part is CollisionShape3D or part.disabled or not part.shape is BoxShape3D:continue
				var size:Vector3=part.shape.size
				var bounds:AABB=part.global_transform*AABB(-size*.5,size)
				footprints.append(Rect2(bounds.position.x,bounds.position.z,bounds.size.x,bounds.size.z))
	return footprints

static func _clear_of(point:Vector2,footprints:Array[Rect2],radius:float) -> bool:
	for rect in footprints:
		if rect.grow(radius).has_point(point):return false
	return true

static func _migrate_pose(at:Vector3,radius:float,footprints:Array[Rect2],other:Array[Rect2]) -> Vector3:
	var change:=_ridge_change(at)
	if is_zero_approx(change):return at
	var ground:=Rural.height(at.x,at.z)
	# Pre-release ridge saves also lacked a revision. Keep a pose already
	# supported here when that fit is closer than the old surface.
	var gap:=at.y-ground-(.66 if radius==CAR_RADIUS else 0.0)
	if absf(gap)<.18 and absf(gap)<absf(gap+change):change=0.0
	var point:=Vector2(at.x,at.z)
	if _clear_of(point,footprints,radius):
		return at+Vector3.UP*change
	# A previously free point can now be occupied by a new structure. Search
	# only the immediate pad, keeping the saved clearance and avoiding parked cars.
	var adjusted:=at+Vector3.UP*change
	var clearance:=adjusted.y-ground
	for ring in range(1,17):
		for i in 16:
			var p:=point+Vector2.RIGHT.rotated(i*TAU/16.0)*(.5*ring)
			if not _clear_of(p,footprints,radius) or not _clear_of(p,other,radius):continue
			if Rural.normal(p.x,p.y).y<.91:continue
			return Vector3(p.x,Rural.height(p.x,p.y)+clearance,p.y)
	return Vector3.INF # never restore into a blocked pad

static func _buffer_at(at:Vector3,radius:float) -> Rect2:
	return Rect2(Vector2(at.x,at.z),Vector2.ZERO).grow(radius)

func _migrate_ridge(value:Dictionary) -> bool:
	if value.has("ridge_revision"):return true
	var obstacles:=_stop_footprints()
	var poses:Array[Rect2]=[_buffer_at(value.player.position,PLAYER_RADIUS)]
	for car in value.cars:poses.append(_buffer_at(car.transform.origin,CAR_RADIUS))
	for i in value.cars.size():
		var t:Transform3D=value.cars[i].transform
		var others:=poses.duplicate()
		others.remove_at(i+1)
		t.origin=_migrate_pose(t.origin,CAR_RADIUS,obstacles,others)
		if not Rural.contains_position(t.origin):return false
		value.cars[i].transform=t
		poses[i+1]=_buffer_at(t.origin,CAR_RADIUS)
	poses.remove_at(0)
	value.player.position=_migrate_pose(value.player.position,PLAYER_RADIUS,obstacles,poses)
	return _valid(value)

func _abort_restore(reason:String) -> void:
	# Never let pause/autosave replace the private checkpoint with a fresh
	# beach spawn after streaming fails. A successful retry unblocks writes.
	last_error=reason
	_loading_backup=false
	if enabled:game.call_deferred("_show_subtitle","Барқарорсозӣ нашуд. Сабти пешина ҳифз шуд.","",7.0)
	_restore_blocked=true
	_pending={}
	_pending_stops.clear()
	game.player.enabled=true

func restore_state(value: Dictionary) -> bool:
	if not _valid(value):last_error="invalid_world_state";return false
	game.products.prepare_world_restore()
	_pending=value.duplicate(true)
	_queue_ridge_stops(_pending)
	_restore_deadline=Time.get_ticks_msec()+30000
	game.player.enabled=false
	game.controls.reset_input()
	# Prefetch the saved point before installing a physical body there.
	game.world_stream.set_observers([value.player.position])
	game.world_stream.pin_ground(value.player.position,12,5)
	return true

func _finish_restore() -> void:
	var value:=_pending
	if not _migrate_ridge(value):
		_abort_restore("ridge_restore_obstructed")
		return
	if _fleet.configured() and not _fleet.restore(value):
		_abort_restore("fleet_restore_failed")
		return
	_restore_blocked=false
	_pending_stops.clear()
	_pending={}
	game.climate.elapsed_seconds=float(value.time)
	game.player.global_position=value.player.position+Vector3.UP*.06
	game.player.last_safe_position=game.player.global_position
	game.player.yaw=float(value.player.yaw);game.player.first_person=bool(value.player.get("first_person",false))
	game.player.reset_motion();game.player.enabled=true
	for i in value.cars.size():
		var car: RigidBody3D=game.products.fleet[i]
		car.global_transform=value.cars[i].transform;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
		car.reset_controls();car.engine_running=false
		car.freeze=true;car.set_meta("stream_frozen",true)
		if car.has_method("set_guest_access"):car.set_guest_access(value.cars[i].access)
		if value.cars[i].has("cargo"):car.restore_cargo_manifest(value.cars[i].cargo)
		for index in car.doors.size():
			car.doors[index].is_open=value.cars[i].doors[index]
			car.doors[index].fraction=1.0 if value.cars[i].doors[index] else 0.0
	for i in value.lodge_doors.size():game.lodges.doors[i]._set_open(value.lodge_doors[i],1000)
	for i in value.village_doors.size():game.settlement.doors[i]._set_open(value.village_doors[i],1000)
	game.rural_world.receive_state(value.rural_world)
	if game.rural_life!=null:
		game.rural_life.restore_state(value.rural_life)
		if game.rural_life.has_method("restore_trip_state"):game.rural_life.restore_trip_state(value.get("rural_trip",{}))
	if game.get("rural_fauna")!=null:game.rural_fauna.restore_state(value.get("rural_fauna",game.rural_fauna.default_state()))
	game.life.dialogue.restore(value.guests)
	game.village._restore_memory(value.households)
	game._update_climate(0)
	restores+=1
	last_error=_disk_error
	if _loading_backup and _disk_error.is_empty():
		game.call_deferred("_show_subtitle","Бозӣ аз нусхаи эҳтиётӣ барқарор шуд.","",6.0)
	_loading_backup=false

func _process(delta: float) -> void:
	if not _pending.is_empty():
		var locations:Array[Vector3]=[_pending.player.position]
		var driver_ready:=true
		if game.rural_life.has_method("prepare_world_restore"):
			driver_ready=game.rural_life.prepare_world_restore()
			if not driver_ready:
				var driver:Node=game.rural_life.driver
				if driver!=null and is_instance_valid(driver.vehicle):locations.append(driver.vehicle.global_position)
		var ready:=true
		if _pending_stops.is_empty():
			game.world_stream.set_observers(locations)
		else:
			for id in _pending_stops:
				locations.append(_pending_stops[id])
				if not game.rural_world._landmark_nodes.has(id):ready=false
			game.rural_world.set_observers(locations)
		if ready and driver_ready and game.world_stream.is_area_ready(_pending.player.position,6):_finish_restore()
		elif Time.get_ticks_msec()>_restore_deadline:
			_abort_restore("ground_restore_timeout")
		return
	if not enabled or _remote:return
	_elapsed+=delta
	if _elapsed>=45:
		_elapsed=0;save_now()

func save_now() -> Error:
	if not _disk_error.is_empty():last_error=_disk_error;return ERR_UNAVAILABLE
	if not enabled or _remote or _restore_blocked or not _pending.is_empty():return ERR_UNAVAILABLE
	var value:=capture_state()
	if not _valid(value):last_error="invalid_capture";return ERR_INVALID_DATA
	var result:=write_file(path,value,_preserve_primary)
	if result==OK:saves+=1;last_error="";_preserve_primary=false
	else:last_error="write_error_"+str(result)
	return result

static func write_file(destination: String,value: Dictionary,preserve_primary:=false) -> Error:
	var payload:=var_to_bytes(value)
	if payload.size()>MAX_BYTES:return ERR_OUT_OF_MEMORY
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(payload)
	var digest:=hash.finish()
	var file:=FileAccess.open(destination+".tmp",FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_buffer(MAGIC.to_utf8_buffer());file.store_32(payload.size());file.store_buffer(digest);file.store_buffer(payload);file.flush();file.close()
	if read_file(destination+".tmp").is_empty():return ERR_FILE_CORRUPT
	var absolute:=ProjectSettings.globalize_path(destination)
	if FileAccess.file_exists(destination):
		var slot:=".rejected" if preserve_primary else ".bak"
		if preserve_primary and FileAccess.file_exists(destination+slot):return ERR_ALREADY_EXISTS
		var moved:=DirAccess.rename_absolute(absolute,absolute+slot)
		if moved!=OK:return moved
	return DirAccess.rename_absolute(absolute+".tmp",absolute)

static func read_file(source: String) -> Dictionary:
	if not FileAccess.file_exists(source):return {}
	var file:=FileAccess.open(source,FileAccess.READ)
	if file==null or file.get_length()<MAGIC.length()+36 or file.get_length()>MAX_BYTES+MAGIC.length()+36:return {}
	if file.get_buffer(MAGIC.length()).get_string_from_utf8()!=MAGIC:return {}
	var length:=file.get_32()
	if length>MAX_BYTES or length!=file.get_length()-MAGIC.length()-36:return {}
	var expected:=file.get_buffer(32);var payload:=file.get_buffer(length);file.close()
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(payload)
	if hash.finish()!=expected or not payload.has_encoded_var(0,false):return {}
	var value: Variant=payload.decode_var(0,false)
	return value if value is Dictionary else {}

func _session_changed(state:String,_detail:String) -> void:
	var remote:=state in ["connecting","connected"]
	if remote and not _remote:
		_offline={} if _restore_blocked or not _pending.is_empty() else capture_state()
		if _offline.is_empty() and _pending.is_empty():_restore_blocked=true
	elif _remote and not remote and not _offline.is_empty():restore_state(_offline);_offline={}
	if _fleet.configured():_fleet.session_changed(state)
	_remote=remote

func _notification(what:int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST] and enabled:save_now()

func diagnostics() -> Dictionary:
	return {"saves":saves,"restores":restores,"error":last_error,"pending":not _pending.is_empty(),"remote_write_blocked":_remote,"restore_write_blocked":_restore_blocked,"disk_write_blocked":not _disk_error.is_empty(),"backup_recovery":_preserve_primary,"atomic_backup":true}
