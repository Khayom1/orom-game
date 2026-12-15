extends SceneTree
## Household consent, physical departure, resource sharing and distant idle LOD.
const Settlement = preload("res://game/settlement.gd")
const Layout = preload("res://game/village_layout.gd")
var checks: Array[Dictionary] = []
var world: Node3D
var settlement: Node3D

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count: int) -> void:
	for i in count: await physics_frame

func _run() -> void:
	Engine.max_fps = 0
	world = Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var plane := BoxShape3D.new()
	plane.size = Vector3(130,1,140)
	shape.shape = plane
	floor_body.position = Vector3(0,Layout.LEVEL-.5,154)
	floor_body.add_child(shape)
	world.add_child(floor_body)
	settlement = Settlement.new()
	settlement.configure(func(_x:float,_z:float)->float:return Layout.LEVEL)
	world.add_child(settlement)
	for car in settlement.vehicles:car.audio_enabled=false
	var car: RigidBody3D = settlement.vehicles[0]
	var other: RigidBody3D = settlement.vehicles[1]
	await frames(240)
	check("two household cars retain stable owner and home identities",car.vehicle_id=="family_01_car" and car.owner_id=="navruz" and car.home_id=="home_01" and other.vehicle_id=="family_03_car" and other.owner_id=="bahrom",[car.ownership_info(),other.ownership_info()])
	var supported := true
	for vehicle in settlement.vehicles:supported = supported and vehicle.wheel_contacts==[true,true,true,true] and vehicle.movement_speed()<.08 and vehicle.global_basis.y.dot(Vector3.UP)>.99
	check("both parked SUVs settle on four physical springs without drift",supported,[car.telemetry(),other.telemetry()])
	check("distant unoccupied closed cars suspend ray physics after settling",car._hibernating and other._hibernating and car.freeze and other.freeze)
	settlement.set_observer(Vector3.ZERO)
	check("distant owned-car panels skip directional shadow submissions",car._shadow_nodes.all(func(mesh):return mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
	var shared := true
	var authored_meshes := 0
	for mesh in car.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null or mesh.mesh.resource_path.is_empty():continue
		var counterpart: MeshInstance3D = other.get_node_or_null(car.get_path_to(mesh))
		shared = shared and counterpart!=null and counterpart.mesh==mesh.mesh
		authored_meshes += 1
	check("owned SUVs share authored mesh resources instead of copying geometry",shared and authored_meshes>=16,authored_meshes)
	check("paint differs with one independent material per household",car._paint_material!=null and other._paint_material!=null and car._paint_material!=other._paint_material and car._paint_material.albedo_color!=other._paint_material.albedo_color)
	settlement.set_observer(car.global_position+Vector3(0,0,3))
	await frames(2)
	check("approaching wakes real suspension before interaction",not car._hibernating and not car.freeze)
	var restored := true
	for i in car._shadow_nodes.size():restored = restored and car._shadow_nodes[i].cast_shadow==car._shadow_modes[i]
	check("nearby owned car restores original per-part shadow flags",restored and car._shadow_modes.has(GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
	var guest := CharacterBody3D.new()
	world.add_child(guest)
	guest.global_position = car.global_transform*Vector3(-1.85,-.6,0)
	check("household cars deny guest boarding until the owner grants access",not car.guest_access and not car.can_guest_board(guest) and not car.board(guest,0) and car.occupants.is_empty())
	var owner := Node3D.new()
	owner.set_meta("home_id","home_01")
	world.add_child(owner)
	owner.global_position = guest.global_position
	check("member of the actual household can use its own car",car.can_guest_board(owner) and car.board(owner,1) and car.seat_of(owner)==1)
	check("another household's car stays private",not other.can_guest_board(owner))
	car.leave(owner)
	car.set_guest_access(true)
	check("explicit granted loan permits a reachable guest driver",car.guest_access and car.can_guest_board(guest) and car.board(guest,0) and car.engine_running)
	check("ownership is honest about absence of autonomous traffic",car.ownership_info().autonomous_driving==false)
	await frames(160)
	var start := car.global_position
	car.set_drive_input(.75,0,0)
	await frames(180)
	var departure := car.global_position-start
	var speed: float = car.movement_speed()
	check("borrowed vehicle physically drives through its real courtyard opening",departure.x>5.0 and absf(departure.z)<1.0 and speed>2.5 and car.global_basis.y.dot(Vector3.UP)>.94,{"distance":departure,"speed":speed,"contacts":car.wheel_contacts})
	check("moving household car retains the common safe-exit guard",not car.safe_exit_position(guest,0).is_finite() and not car.leave(guest))
	car.set_drive_input(0,0,1)
	await frames(180)
	var exit: Vector3 = car.safe_exit_position(guest,0)
	check("borrowed car brakes and provides a ground-supported exit",car.movement_speed()<.2 and exit.is_finite() and absf(exit.y-Layout.LEVEL-.045)<.02,{"exit":exit,"speed":car.movement_speed()})
	car.set_guest_access(false)
	check("revoking loan preserves safe departure of an existing occupant",car.seat_of(guest)==0 and car.leave(guest) and not car.can_guest_board(guest))
	other.set_observer(Vector3.ZERO)
	await frames(150)
	other.set_network_authority(false)
	check("authority transfer clears idle LOD and leaves replica physics frozen",not other._hibernating and other.freeze and not other.network_authority)
	other.set_network_authority(true)
	check("host authority restores physical simulation",not other.freeze and other.network_authority)
	settlement.update_climate({"daylight":.5,"cloud":.9,"rain":.8,"wind":.6,"wetness":.9})
	check("owned cars receive the same actual rain and wet grip conditions",car.wipers_on and other.wipers_on and is_equal_approx(car.wetness,.9) and is_equal_approx(other.rain,.8))
	await finish()

func finish() -> void:
	var passed := checks.all(func(row):return row.passed)
	var file := FileAccess.open("res://build/village-vehicle.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"scope":"Two actual force-driven household SUVs with real settlement fence/door/furniture collision. Explicit lending grant API; multiplayer owner validation has a separate gate. No autonomous traffic claim."},"\t"))
	file.close()
	print("OROM_VILLAGE_VEHICLE_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	world.queue_free()
	await process_frame
	quit(0 if passed else 1)
