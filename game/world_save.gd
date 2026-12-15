extends Node
## Atomic offline world checkpoints. Network guest state never replaces a
## player's own world. Reading Variant bytes never permits Object construction.
const Rural=preload("res://game/rural_layout.gd")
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
var _restore_deadline:=0

func setup(owner_game: Node3D) -> void:
	game=owner_game
	enabled=not game.inspection and not game.smoke_test and not game.android_test
	game.products.lan.status_changed.connect(_session_changed)
	if enabled:
		var stored:=read_file(path)
		if stored.is_empty():stored=read_file(path+".bak")
		if not stored.is_empty():restore_state(stored)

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
	return {"version":2,"time":game.climate.elapsed_seconds,"player":{"position":at,"yaw":game.player.yaw,"first_person":game.player.first_person},"cars":cars,
		"lodge_doors":lodge_doors,"village_doors":village_doors,"rural_world":game.rural_world.capture_state(),
		"rural_life":game.rural_life.save_state() if game.rural_life!=null else {},
		"rural_fauna":game.rural_fauna.capture_state() if game.get("rural_fauna")!=null else {},
		"rural_trip":game.rural_life.capture_trip_state() if game.rural_life.has_method("capture_trip_state") else {},
		"guests":game.life.dialogue.snapshot(),"households":game.village._memory_snapshot()}

func _valid(value: Dictionary) -> bool:
	if int(value.get("version",0))!=2 or not value.get("player") is Dictionary or not value.get("cars") is Array:return false
	var p: Dictionary=value.player
	if not p.get("position") is Vector3 or not Rural.contains_position(p.position):return false
	if not p.get("yaw") is float and not p.get("yaw") is int:return false
	if not is_finite(float(p.yaw)) or not is_finite(float(value.get("time",NAN))) or float(value.time)<0 or float(value.time)>86400000:return false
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

func restore_state(value: Dictionary) -> bool:
	if not _valid(value):last_error="invalid_world_state";return false
	game.products.prepare_world_restore()
	_pending=value.duplicate(true)
	_restore_deadline=Time.get_ticks_msec()+30000
	game.player.enabled=false
	game.controls.reset_input()
	# Prefetch the saved point before installing a physical body there.
	game.world_stream.set_observers([value.player.position])
	game.world_stream.pin_ground(value.player.position,12,5)
	return true

func _finish_restore() -> void:
	var value:=_pending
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
	last_error=""

func _process(delta: float) -> void:
	if not _pending.is_empty():
		var locations:Array[Vector3]=[_pending.player.position]
		var driver_ready:=true
		if game.rural_life.has_method("prepare_world_restore"):
			driver_ready=game.rural_life.prepare_world_restore()
			if not driver_ready:
				var driver:Node=game.rural_life.driver
				if driver!=null and is_instance_valid(driver.vehicle):locations.append(driver.vehicle.global_position)
		game.world_stream.set_observers(locations)
		if driver_ready and game.world_stream.is_area_ready(_pending.player.position,6):_finish_restore()
		elif Time.get_ticks_msec()>_restore_deadline:
			last_error="ground_restore_timeout";_pending={};game.player.enabled=true
		return
	if not enabled or _remote:return
	_elapsed+=delta
	if _elapsed>=45:
		_elapsed=0;save_now()

func save_now() -> Error:
	if not enabled or _remote or not _pending.is_empty():return ERR_UNAVAILABLE
	var value:=capture_state()
	if not _valid(value):last_error="invalid_capture";return ERR_INVALID_DATA
	var result:=write_file(path,value)
	if result==OK:saves+=1;last_error=""
	else:last_error="write_error_"+str(result)
	return result

static func write_file(destination: String,value: Dictionary) -> Error:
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
		if FileAccess.file_exists(destination+".bak"):DirAccess.remove_absolute(absolute+".bak")
		var moved:=DirAccess.rename_absolute(absolute,absolute+".bak")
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
	if remote and not _remote:_offline=capture_state()
	elif _remote and not remote and not _offline.is_empty():restore_state(_offline);_offline={}
	_remote=remote

func _notification(what:int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST] and enabled:save_now()

func diagnostics() -> Dictionary:
	return {"saves":saves,"restores":restores,"error":last_error,"pending":not _pending.is_empty(),"remote_write_blocked":_remote,"atomic_backup":true}
