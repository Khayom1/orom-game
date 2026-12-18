extends Node3D
## Original OROM civic art reused in an isolated, read-only district visit.
## Not a surveyed copy of actual Panj building placements or a save destination.
const Rural = preload("res://game/rural_layout.gd")
const Town = preload("res://game/chashmasor_town.gd")
const School = preload("res://assets/school/school_site.gd")
const Reception = preload("res://assets/reception/reception_site.gd")
const Hospital = preload("res://assets/hospital/hospital_site.gd")
const Bazaar = preload("res://assets/bazaar/bazaar_site.gd")
const Storefront = preload("res://assets/storefronts/storefront_site.gd")
const SchoolApproach = preload("res://game/school_approach.gd")
const HospitalApproach = preload("res://game/hospital_approach.gd")
const LEGACY_ARRIVAL := Vector3(280.0, 92.0, 1572.0)
const STREET_HALF_WIDTH := 4.15
const SCHOOL_GATE_SIZE := 0.95
var built := false
var _requested := false
var prepared := false
var approach_origin := Vector3.ZERO
var art := {}
var buildings: Array[Node3D] = [] # Optional legacy house proxies are absent in the isolated civic court.
var gates := {}
var arrival_surface_min := -0.005

func prepare(endpoint: Vector3, previous: Vector3) -> bool:
	if prepared or not endpoint.is_finite() or not previous.is_finite():
		return false
	var heading := Vector3(endpoint.x - previous.x, 0.0, endpoint.z - previous.z)
	if heading.length_squared() < 0.01:
		return false
	heading = heading.normalized()
	approach_origin = endpoint
	position = endpoint
	rotation.y = atan2(-heading.x, -heading.z)
	prepared = true
	return true

func contains_position(at: Vector3) -> bool:
	if not prepared or not at.is_finite() or not is_inside_tree():
		return false
	var p := to_local(at)
	return p.z <= 1.4 and p.z >= -117.0 and absf(p.x) <= _half_width(maxf(0.0, -p.z)) - 0.2

func contains_ground(x: float, z: float) -> bool:
	return contains_position(Vector3(x, approach_origin.y, z))

func height_at(x: float, z: float) -> float:
	return approach_origin.y if contains_ground(x, z) else NAN

func update_focus(at: Vector3) -> void:
	if not prepared or not is_inside_tree() or not at.is_finite():
		return
	var r := Vector2(at.x - approach_origin.x, at.z - approach_origin.z).length()
	if not built and not _requested and r < 290.0:
		_requested = true
		_build_in_stages.call_deferred()
	if built and r < 235.0:
		for building in art.values():
			building.set_camera_sources(_current_cameras())
			building.update_for_observer(at)

func _current_cameras() -> Array[Camera3D]:
	var list: Array[Camera3D] = []
	var c: Camera3D = get_viewport().get_camera_3d()
	if is_instance_valid(c):
		list.append(c)
	return list

func build_now() -> bool:
	if not prepared or built or not is_inside_tree() or _requested:
		return false
	_requested = true
	_build_floor()
	_build_realm()
	_build_schools()
	_build_hospital()
	_build_shops()
	built = true
	return true

func _build_in_stages() -> void:
	if not is_inside_tree():
		return
	_build_floor()
	await get_tree().process_frame
	if not is_inside_tree(): return
	_build_realm()
	await get_tree().process_frame
	if not is_inside_tree(): return
	_build_schools()
	await get_tree().process_frame
	if not is_inside_tree(): return
	_build_hospital()
	await get_tree().process_frame
	if not is_inside_tree(): return
	_build_shops()
	built = true

func _build_realm() -> void:
	var town: Node3D = Town.new()
	town.name = "PanjPublicRealm"
	town.position = Vector3(280.0, 92.0, 1530.0) - LEGACY_ARRIVAL
	add_child(town)
	town.build(_current_cameras)

func _build_schools() -> void:
	var school := _place(School.new(), Rural.CHASHMASOR_SCHOOL)
	school.add_child(SchoolApproach.build())
	var police := _place(Reception.new(), Rural.CHASHMASOR_PUBLIC_RECEPTION)
	police.add_child(SchoolApproach.build(7.84, 17.0, SCHOOL_GATE_SIZE, "ReceptionFootpath"))

func _build_hospital() -> void:
	var hospital := _place(Hospital.new(), Rural.CHASHMASOR_HOSPITAL)
	var d: Dictionary = Rural.CHASHMASOR_HOSPITAL
	var hospital_path: Array[Vector3] = [_ref(d.road_link), _ref(d.approach_turn), _ref(d.entrance)]
	var grade := func(_x: float, _z: float) -> float: return approach_origin.y
	hospital.add_child(HospitalApproach.build(hospital_path, hospital, grade))

func _build_shops() -> void:
	_place(Bazaar.new(), Rural.CHASHMASOR_BAZAAR)
	_place(Storefront.new("pharmacy"), Rural.CHASHMASOR_PHARMACY)
	_place(Storefront.new("grocery"), Rural.CHASHMASOR_SHOP)

func _ref(p: Vector3) -> Vector3:
	return to_global(p - LEGACY_ARRIVAL)

func _place(building: Node3D, d: Dictionary) -> Node3D:
	building.name = str(d.kind).capitalize().replace(" ", "")
	building.position = d.position - LEGACY_ARRIVAL
	building.rotation.y = float(d.yaw)
	building.set_camera_sources(_current_cameras())
	add_child(building)
	building.update_for_observer(approach_origin)
	art[str(d.kind)] = building
	gates[str(d.kind)] = _ref(d.entrance)
	return building

func _half_width(s: float) -> float:
	# Full civic pad beyond first metres; small landing seam does not block either lane.
	return lerpf(STREET_HALF_WIDTH, 69.0, smoothstep(0.0, 3.0, s))

func _build_floor() -> void:
	var base := StandardMaterial3D.new()
	base.albedo_color = Color("#8a8068")
	base.roughness = 0.97
	var road := StandardMaterial3D.new()
	road.albedo_color = Color("#555957")
	road.roughness = 0.92
	var pad := SurfaceTool.new()
	var strips := [-0.08, 0.0, 1.5, 3.0, 118.0]
	pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(strips.size() - 1):
		var a: float = strips[i]
		var b: float = strips[i+1]
		_strip(pad, a, b, _half_width(maxf(0.0, a)), _half_width(maxf(0.0, b)), arrival_surface_min)
	pad.generate_normals()
	var ground := MeshInstance3D.new()
	ground.name = "CivicPad"
	ground.mesh = pad.commit()
	ground.material_override = base
	add_child(ground)
	var body := StaticBody3D.new()
	body.name = "PadSupport"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var col := CollisionShape3D.new()
	col.shape = ground.mesh.create_trimesh_shape()
	body.add_child(col)
	var approach := SurfaceTool.new()
	approach.begin(Mesh.PRIMITIVE_TRIANGLES)
	_strip(approach,0.02,12.0,STREET_HALF_WIDTH,3.2,0.002)
	approach.generate_normals()
	var line := MeshInstance3D.new()
	line.name = "ArrivalPaving"
	line.mesh = approach.commit()
	line.material_override = road
	add_child(line)

func _strip(out: SurfaceTool, a: float, b: float, wa: float, wb: float, y: float) -> void:
	var p := Vector3(-wa,y,-a)
	var q := Vector3(wa,y,-a)
	var u := Vector3(-wb,y,-b)
	var v := Vector3(wb,y,-b)
	for e: Vector3 in [p,u,v,p,v,q]:
		out.set_uv(Vector2(e.x,e.z)*.125)
		out.add_vertex(e)


func shape_underlay(x: float, z: float, current: float) -> float:
	var p := to_local(Vector3(x, approach_origin.y, z))
	# 15 m source terrain triangles must stay below the whole game-realm pad.
	# Leave the last road sections unchanged. Blend beyond the developed area.
	var lateral := smoothstep(73.0, 105.0, absf(p.x))
	var long_edge := maxf(smoothstep(122.0, 153.0, -p.z), smoothstep(4.0, 17.0, p.z))
	var t := 1.0 - maxf(lateral, long_edge)
	return lerpf(current, minf(current, approach_origin.y - 0.30), t)
