extends SceneTree
## Real collisions and activity anchors in the complete authored settlement.
const Settlement = preload("res://game/settlement.gd")
const Layout = preload("res://game/village_layout.gd")
const Climate = preload("res://game/climate.gd")
var checks: Array[Dictionary] = []
var world: Node3D
var settlement: Node3D
var actor: CharacterBody3D

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count: int) -> void:
	for i in count: await physics_frame

func clear_capsule(feet: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.height = 1.76
	shape.radius = .30
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = feet+Vector3.UP*.91
	query.collision_mask = 1|16
	return world.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func supported(feet: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(feet+Vector3.UP*.4,feet-Vector3.UP*.20,1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and absf(hit.position.y-Layout.LEVEL)<.01 and hit.normal.dot(Vector3.UP)>.99

func door_hit(door: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(door.to_global(Vector3(0,1.1,-.7)),door.to_global(Vector3(0,1.1,.7)),16)
	return not world.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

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
	settlement.configure(func(_x:float,_z:float)->float:return Layout.LEVEL,Climate.new())
	world.add_child(settlement)
	actor = CharacterBody3D.new()
	actor.collision_layer = 2
	actor.collision_mask = 1|16
	var capsule := CollisionShape3D.new()
	var volume := CapsuleShape3D.new()
	volume.radius = .30
	volume.height = 1.76
	capsule.shape = volume
	capsule.position.y = .90
	actor.add_child(capsule)
	actor.position = Vector3(0,Layout.LEVEL+.02,110)
	world.add_child(actor)
	await frames(120)
	check("three real homes expose six separately assigned beds",settlement.homes.size()==3 and settlement.diagnostics().beds==6,settlement.diagnostics())
	check("ten independent doors and thirteen community seats",settlement.doors.size()==10 and settlement.community_seats.size()==13)
	check("bounded inland navigation leaves original beach separate",settlement.nav_region==Layout.NAV_REGION and settlement.nav_region.position.y>=108)
	var clear := true
	var support := true
	var indoor := true
	var bed_spacing := true
	var checked_markers := 0
	var blocked: Array = []
	for home in settlement.homes:
		for marker in [home.entry,home.yard]:
			clear = clear and clear_capsule(marker)
			support = support and supported(marker)
			checked_markers += 1
		for seat in home.seats:
			if not clear_capsule(seat.feet):blocked.append(seat.id)
			clear = clear and clear_capsule(seat.feet)
			support = support and supported(seat.feet)
			if seat.inside:indoor = indoor and home.indoor_bounds.has_point(seat.feet) and settlement.under_roof(seat.feet)
			checked_markers += 1
		for bed in home.beds:
			if not clear_capsule(bed.approach):blocked.append(bed.id)
			clear = clear and clear_capsule(bed.approach)
			support = support and supported(bed.approach)
			indoor = indoor and home.indoor_bounds.has_point(bed.approach) and settlement.under_roof(bed.approach)
			var relative: Vector3 = (bed.pose as Transform3D).affine_inverse()*bed.approach
			# The settled seated clip places the pelvis .46m behind its feet.
			# Its projection must reach the actual 2.08m-long mattress edge.
			bed_spacing = bed_spacing and absf(relative.z+.46)<=1.05 and absf(bed.approach.y-Layout.LEVEL-.02)<.005
			checked_markers += 1
	for seat in settlement.community_seats:
		if not clear_capsule(seat.feet):blocked.append(seat.id)
		clear = clear and clear_capsule(seat.feet)
		support = support and supported(seat.feet)
		checked_markers += 1
	check("all thirty-seven activity markers clear real standing capsules",clear and checked_markers==37,{"markers":checked_markers,"blocked":blocked})
	check("activity markers stand on actual supported floor",support)
	check("private bedroom and sofa markers lie inside real roof and rooms",indoor)
	check("bed edge supports the authored seated pelvis without a lying animation claim",bed_spacing)
	check("courtyards are outdoors while porches shelter rain",not settlement.under_roof(settlement.homes[0].yard) and settlement.under_roof(settlement.homes[0].entry))
	var door: Node3D = settlement.doors[0]
	check("closed rotated entrance has solid collision",door_hit(door))
	var contact: Vector3 = door.to_local(door.interaction_point())
	check("rotated door action point follows local handle",absf(contact.x-door.side*door.width*(door.fraction-.35))<.001 and absf(contact.z)<.001,contact)
	actor.global_position = door.to_global(Vector3(0,.02,-1.1))
	var target: Vector3 = door.to_global(Vector3(0,.02,1.5))
	var travelled := 0.0
	for step in 180:
		settlement.passage(actor.global_position,target)
		var before := actor.global_position
		var offset := target-actor.global_position
		offset.y = 0
		actor.velocity = offset.normalized()*1.4 if offset.length()>.05 else Vector3.ZERO
		actor.velocity.y = -.5
		actor.move_and_slide()
		travelled += actor.global_position.distance_to(before)
		await physics_frame
		if actor.global_position.distance_to(target)<.06:break
	check("character walks through a requested real rotating-frame sliding door",actor.global_position.distance_to(target)<.08 and travelled>2.4 and door.slides>0,{"travelled_m":travelled,"final_gap":actor.global_position.distance_to(target),"slides":door.slides})
	door.request_passage()
	await frames(45)
	check("open entrance clears its collision ray",not door_hit(door))
	actor.global_position = door.to_global(Vector3(0,.02,0))
	door.auto_close = .01
	await frames(80)
	check("rotated door will not close onto an occupied passage",door.is_open and door.fraction>.99 and door._passage_busy())
	actor.global_position = Vector3(0,Layout.LEVEL+.02,110)
	await frames(2)
	door.auto_close = .01
	await frames(50)
	check("door closes after the passage is clear",not door.is_open and door.fraction<.01 and door_hit(door))
	settlement.set_observer(settlement.homes[0].seats[0].feet)
	settlement.update_climate(Climate.sample(23))
	await frames(20)
	var active: int = settlement.diagnostics().active_lights
	check("night lamps illuminate occupied neighbourhood with bounded light count",active>0 and active<=7,active)
	settlement.set_observer(Vector3.ZERO)
	await frames(20)
	check("all settlement lights turn off at the distant coast",settlement.diagnostics().active_lights==0)
	var batched := true
	for building in settlement.buildings:
		var meshes: Array = building.find_children("*","MeshInstance3D",true,false)
		batched = batched and meshes.size()<=13
	check("architectural details batch by material and moving assembly",batched,settlement.diagnostics())
	var shared := true
	var leaves: MultiMeshInstance3D = settlement.buildings[0].get_node("VillageTreeLeaves")
	for building in settlement.buildings:
		var other: MultiMeshInstance3D = building.get_node("VillageTreeLeaves")
		shared = shared and other.multimesh.mesh==leaves.multimesh.mesh and other.material_override==leaves.material_override
	check("eight trees share geometry and wind materials across four plots",shared and settlement.diagnostics().tree_instances==8)
	check("phone map describes actual homes and common house",settlement.map_points().size()>=5 and settlement.vehicle_for_owner("navruz")==settlement.vehicles[0] and settlement.vehicle_for_owner("unknown")==null)
	await finish()

func finish() -> void:
	var passed := checks.all(func(row):return row.passed)
	var file := FileAccess.open("res://build/settlement.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"scope":"Actual physics collision/anchors/lights/resource-sharing in complete settlement on a flat fixture; main terrain and household walking have separate gates","geometry":settlement.diagnostics()},"\t"))
	file.close()
	print("OROM_SETTLEMENT_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	world.queue_free()
	await process_frame
	quit(0 if passed else 1)
