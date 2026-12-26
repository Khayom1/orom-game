extends RigidBody3D
## Physical chassis. Signed torque at the wheels is the only power input.
## Road +Y up, -Z forward, +X right. Wheel slots FL, FR, RL, RR.

const Catalog := preload("chassis_catalog.gd")
const WHEELS := ["front_left", "front_right", "rear_left", "rear_right"]
const MOUNT_Y := 0.075
const G := 9.81
const AIR_DENSITY := 1.225
const MAX_INPUT_PER_WHEEL_NM := 16000.0
const MAX_ANGULAR_SPEED := 550.0

@export_flags_3d_physics var road_query_mask: int = 1
@export var configured_vehicle_key: String = ""

var _spec: Dictionary = {}
var _shares := PackedFloat64Array()
var _mount := PackedVector3Array()
var _corner_mass := PackedFloat64Array()
var _k := PackedFloat64Array()
var _c := PackedFloat64Array()
var _bump := PackedFloat64Array()
var _droop := PackedFloat64Array()
var _wheel_torque := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var _omega := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var _steer_request := 0.0
var _steer_now := 0.0
var _brake := 0.0
var _handbrake := 0.0
# Enabled only by the player's explicit parking/auto-hold range selector.
var stationary_brake_assist := false
# Native collider tags have priority. A district may supply an authored material
# at the existing ray contact point when a single terrain collider spans roads
# and fields. Each wheel has ONE cached contact, no grid of visited positions.
var ground_surface_at: Callable
var _sampled_material := PackedStringArray(["","","",""])
var _sampled_at := PackedVector3Array([Vector3.INF,Vector3.INF,Vector3.INF,Vector3.INF])
var _sampled_body: Array[RID] = [RID(),RID(),RID(),RID()]
var _surface := "dry_asphalt"
var _wetness := 0.0
var _telemetry: Dictionary = {}
# Off for LAN, parked cars, other modes and physics-only clients.
var ground_trace_capture := false
var _no_trace_wheels:Array[Dictionary]=[]
var _physics_sample := 0
# A synchronous native ray is reused by all four wheel contacts.
var _wheel_ray:=PhysicsRayQueryParameters3D.new()
var _wheel_ray_rid:=RID()

func _init() -> void:
	_no_trace_wheels.make_read_only()
	freeze = true
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8
	collision_layer = 2
	collision_mask = 3
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.10
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO

func _ready() -> void:
	# Explicit configure() before add_child is the integration path. For authored scenes a
	# declared model can also be configured during ready, never after the first physics tick.
	if _spec.is_empty() and not configured_vehicle_key.is_empty():
		configure(configured_vehicle_key)

func configure(vehicle_id: String, driven_axle: String = "model", expected_trim_id: String = "", stage_geometry := false) -> bool:
	if not _spec.is_empty() or _physics_sample != 0:
		return false
	var row := Catalog.get_stage_spec(vehicle_id) if stage_geometry else Catalog.get_spec(vehicle_id)
	if row.is_empty() or (driven_axle != "model" and driven_axle != row["drive"]) \
			or (not expected_trim_id.is_empty() and expected_trim_id != row["trim_id"]):
		return false
	var shares := Catalog.drive_shares(row["drive"])
	if shares.size() != 4:
		return false
	_spec = row
	_shares = shares
	configured_vehicle_key = vehicle_id
	mass = row["mass"]
	var dims: Vector3 = row["dims"]
	var front_fraction: float = row["front_share"]
	var wheelbase: float = row["wb"]
	var track: Vector2 = row["track"]
	var axle_freq: Vector2 = row["freq"]
	var axle_damp: Vector2 = row["damp"]
	var bump_travel: Vector2 = row["bump"]
	var droop_travel: Vector2 = row["droop"]
	var front_z := -wheelbase * (1.0 - front_fraction)
	var rear_z := wheelbase * front_fraction
	for i in range(4):
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var corner := mass * (front_fraction if front else 1.0 - front_fraction) * 0.5
		var angular_rate := TAU * (axle_freq.x if front else axle_freq.y)
		_mount.append(Vector3(side * (track.x if front else track.y) * 0.5,
			MOUNT_Y, front_z if front else rear_z))
		_corner_mass.append(corner)
		_k.append(corner * angular_rate * angular_rate)
		_c.append(2.0 * corner * angular_rate * (axle_damp.x if front else axle_damp.y))
		_bump.append(bump_travel.x if front else bump_travel.y)
		_droop.append(droop_travel.x if front else droop_travel.y)

	var height_above_floor := dims.y - float(row["clearance"])
	var mean_track := (track.x + track.y) * 0.5
	inertia = Vector3(
		mass * (wheelbase * wheelbase + height_above_floor * height_above_floor) / 12.0,
		mass * (dims.x * dims.x + dims.z * dims.z) * float(row["yaw_factor"]) / 12.0,
		mass * (mean_track * mean_track + height_above_floor * height_above_floor) / 12.0)
	var hull_mat := PhysicsMaterial.new()
	hull_mat.friction = 0.12
	hull_mat.bounce = 0.025
	physics_material_override = hull_mat
	var bottom_local_y := float(row["clearance"]) - float(row["cg"])
	var hull_z := front_z - float(row["front_overhang"]) + dims.z * 0.5
	var lower_height := height_above_floor * 0.56
	_add_hull("LowerCollision", Vector3(dims.x * 0.97, lower_height, dims.z * 0.985),
		Vector3(0.0, bottom_local_y + lower_height * 0.5, hull_z))
	_add_hull("UpperCollision", Vector3(dims.x * 0.82, height_above_floor * 0.44, dims.z * 0.52),
		Vector3(0.0, bottom_local_y + lower_height + height_above_floor * 0.22, hull_z + 0.12))
	freeze = false
	return true

func _add_hull(label: String, size: Vector3, local_position: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.name = label
	collider.shape = shape
	collider.position = local_position
	add_child(collider)

func get_vehicle_spec() -> Dictionary:
	return _spec.duplicate(true)

# Only explicitly staggered cars opt in; existing scalar-radius vehicles unchanged.
func get_wheel_radius_m(slot:int) -> float:
	var uniform_radius:float=float(_spec.get("radius",0.0))
	if _spec.has("axle_radii_m"):
		var radii:Vector2=_spec["axle_radii_m"]
		return radii.x if slot<2 else radii.y
	return uniform_radius

func get_spawn_origin_height_m() -> float:
	return _spec.get("cg", 0.0)

func get_visual_datum_local_m() -> Vector3:
	if _spec.is_empty():
		return Vector3.ZERO
	return Vector3(0.0, -float(_spec["cg"]), (_mount[0].z + _mount[2].z) * 0.5)

func get_wheel_mounts_local_m() -> PackedVector3Array:
	return _mount.duplicate()

func get_driven_wheel_shares() -> PackedFloat64Array:
	return _shares.duplicate()

func get_wheel_angular_speed_rad_s() -> PackedFloat64Array:
	return _omega.duplicate()

func get_driven_wheel_angular_speed_rad_s() -> float:
	var omega := 0.0
	for i in range(_shares.size()):
		omega += _shares[i] * _omega[i]
	return omega

func get_longitudinal_speed_mps() -> float:
	return linear_velocity.dot(-global_transform.basis.z)

# All snapshots exposed here are read-only; consumers can't mutate solver state.
# Vehicle rain is a disqualifier independently of local mapped soil moisture.
func ground_trace_wheels() -> Array[Dictionary]:
	if ground_trace_capture and float(_telemetry.get("wetness",1.))<=.08 and _telemetry.has("wheels"):
		return _telemetry["wheels"]
	return _no_trace_wheels

func get_telemetry() -> Dictionary:
	return _telemetry.duplicate(true)

func get_grounded_wheel_count()->int:
	var count:=0
	for wheel:Dictionary in _telemetry.get("wheels",[]):
		if bool(wheel.get("grounded",false)):count+=1
	return count

func get_steering_center_rad()->float:
	return _steer_now

func set_driver_inputs(steer: float, brake: float, handbrake: float,
		surface_id: String = "dry_asphalt", wetness: float = 0.0) -> bool:
	if not is_finite(steer) or not is_finite(brake) or not is_finite(handbrake) 			or not is_finite(wetness) or not Catalog.has_surface(surface_id):
		_steer_request = 0.0
		_brake = 0.0
		_handbrake = 0.0
		_wheel_torque.fill(0.0)
		return false
	_steer_request = clampf(steer, -1.0, 1.0)
	_brake = clampf(brake, 0.0, 1.0)
	_handbrake = clampf(handbrake, 0.0, 1.0)
	_surface = surface_id
	_wetness = clampf(wetness, 0.0, 1.0)
	return true

func set_total_wheel_drive_torque_nm(total_nm: float) -> bool:
	if not is_finite(total_nm) or _shares.size() != 4:
		_wheel_torque.fill(0.0)
		return false
	var torques := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	for i in range(4):
		torques[i] = total_nm * _shares[i]
	return set_wheel_drive_torque_nm(torques)

func set_wheel_drive_torque_nm(torques: PackedFloat64Array) -> bool:
	if torques.size() != 4 or _shares.size() != 4:
		_wheel_torque.fill(0.0)
		return false
	for i in range(4):
		if not is_finite(torques[i]) or absf(torques[i]) > MAX_INPUT_PER_WHEEL_NM 				or (_shares[i] == 0.0 and torques[i] != 0.0):
			_wheel_torque.fill(0.0)
			return false
	_wheel_torque = torques.duplicate()
	return true

func _steering_angles(forward_speed: float, dt: float) -> PackedFloat64Array:
	var limit := deg_to_rad(float(_spec["steer_deg"]))
	var speed_factor := lerpf(1.0, 0.40, smoothstep(7.0, 29.0, absf(forward_speed)))
	_steer_now = move_toward(_steer_now, _steer_request * limit * speed_factor,
		float(_spec["steer_rate"]) * dt)
	if absf(_steer_now) < 0.00001:
		return PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	var wheelbase: float = _spec["wb"]
	var tracks: Vector2 = _spec["track"]
	var radius := wheelbase / tan(absf(_steer_now))
	var inside := atan2(wheelbase, maxf(radius - tracks.x * 0.5, 0.05))
	var outside := atan2(wheelbase, radius + tracks.x * 0.5)
	if _steer_now > 0.0:
		return PackedFloat64Array([outside, inside, 0.0, 0.0])
	return PackedFloat64Array([-inside, -outside, 0.0, 0.0])

func _relative_velocity_at(state: PhysicsDirectBodyState3D, world_point: Vector3,
		collider: Object) -> Vector3:
	var world_vel := state.linear_velocity + state.angular_velocity.cross(world_point - state.transform.origin)
	if collider is RigidBody3D:
		var other := collider as RigidBody3D
		var other_com: Vector3 = other.global_transform * other.center_of_mass
		world_vel -= other.linear_velocity + other.angular_velocity.cross(world_point - other_com)
	elif collider is StaticBody3D:
		var road := collider as StaticBody3D
		world_vel -= road.constant_linear_velocity + road.constant_angular_velocity.cross(
			world_point - road.global_transform.origin)
	return world_vel

func _find_contact(state: PhysicsDirectBodyState3D, slot: int, up: Vector3) -> Dictionary:
	var ground_distance := get_spawn_origin_height_m() + MOUNT_Y
	var mount_pos: Vector3 = state.transform * _mount[slot]
	var to := mount_pos - up * (ground_distance + _droop[slot])
	var rid:=get_rid()
	if _wheel_ray_rid!=rid:
		_wheel_ray_rid=rid;_wheel_ray.exclude=[rid]
	_wheel_ray.from=mount_pos;_wheel_ray.to=to;_wheel_ray.collision_mask=road_query_mask
	var hit := state.get_space_state().intersect_ray(_wheel_ray)
	if hit.is_empty():
		return {}
	var wpos: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var cos_normal := normal.dot(up)
	if cos_normal < 0.40:
		return {} # Vertical walls and underside contacts are always the hull's job.
	var collider: Object = hit["collider"]
	var deflection := ground_distance - (mount_pos - wpos).dot(up)
	var compression_speed := -_relative_velocity_at(state, mount_pos, collider).dot(normal) / cos_normal
	var base_load := _corner_mass[slot] * G
	var hard_stop := maxf(0.0, deflection - _bump[slot])
	var droop_weight := smoothstep(-_droop[slot], -_droop[slot] + 0.026, deflection)
	var normal_force := clampf((base_load + _k[slot] * (deflection + 4.5 * hard_stop)
		+ _c[slot] * compression_speed) * droop_weight, 0.0, base_load * 4.5)
	var surface_id := _contact_material(slot,wpos,hit["rid"],collider)
	return {
		"world_pos": wpos, "normal": normal, "collider": collider, "surface": surface_id,
		"deflection": deflection, "normal_force": normal_force,
	}

func _contact_material(slot: int, point: Vector3, body: RID, collider: Object) -> String:
	if collider != null and collider.has_meta(&"road_surface"):
		var tagged: Variant = collider.get_meta(&"road_surface")
		if (tagged is String or tagged is StringName) and Catalog.has_surface(str(tagged)):
			return str(tagged)
	if not ground_surface_at.is_valid():
		return _surface
	# First contact or changed supporting body resolves immediately. Afterwards
	# stagger FL/FR/RL/RR: one dirty query per tick, none while stationary.
	# Maximum moving-wheel latency on continuous support: 3 physics frames.
	if _sampled_body[slot] != body or _sampled_material[slot].is_empty() or (
			(_physics_sample % 4) == slot and point.distance_squared_to(_sampled_at[slot]) > 0.04):
		var mapped := str(ground_surface_at.call(point))
		_sampled_at[slot] = point
		_sampled_body[slot] = body
		_sampled_material[slot] = mapped if Catalog.has_surface(mapped) else _surface
	return _sampled_material[slot]

func _integrate_wheel(slot: int, long_speed: float, f_limit: float, normal_force: float,
		resistance_coefficient: float, dt: float) -> float:
	# Monotonic implicit slip/omega step on the (bounded) longitudinal tire spring.
	# A brake may statically lock a wheel, but can never add energy by crossing zero.
	var radius: float = get_wheel_radius_m(slot)
	var inertia_wheel: float = _spec["wheel_inertia"]
	var stiffness := float(_spec["slip_stiffness"]) / maxf(absf(long_speed), 1.65)
	var brake_share: float = _spec["front_brake_share"]
	var brake_torque := (_brake * float(_spec["max_service_brake"]) * 0.5
		* (brake_share if slot < 2 else 1.0 - brake_share))
	if slot >= 2:
		brake_torque += _handbrake * float(_spec["max_handbrake"]) * 0.5
	var rr_torque := resistance_coefficient * normal_force * radius * clampf(
		long_speed / 0.65, -1.0, 1.0)
	var free_omega := _omega[slot] + (_wheel_torque[slot] - rr_torque) * dt / inertia_wheel
	var force_at_locked_wheel := clampf(-stiffness * long_speed, -f_limit, f_limit)
	var hold_torque := free_omega * inertia_wheel / dt - radius * force_at_locked_wheel
	if absf(hold_torque) <= brake_torque:
		_omega[slot] = 0.0
		return force_at_locked_wheel
	free_omega -= signf(hold_torque) * brake_torque * dt / inertia_wheel
	var candidate_force := stiffness * (radius * free_omega - long_speed) / (
		1.0 + stiffness * radius * radius * dt / inertia_wheel)
	var force := clampf(candidate_force, -f_limit, f_limit)
	_omega[slot] = clampf(free_omega - radius * force * dt / inertia_wheel,
		-MAX_ANGULAR_SPEED, MAX_ANGULAR_SPEED)
	return force

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _spec.is_empty():
		return
	_physics_sample += 1
	var dt := state.step
	var basis := state.transform.basis
	var up := basis.y.normalized()
	var fwd := -basis.z.normalized()
	var steer := _steering_angles(state.linear_velocity.dot(fwd), dt)
	var contacts: Array[Dictionary] = []
	for i in range(4):
		contacts.append(_find_contact(state, i, up))
	# Brake friction has a static branch at (nearly) zero tire slip; purely
	# viscous slip alone cannot oppose gravity on an incline until it rolls.
	if stationary_brake_assist:
		var normals:=Vector3.ZERO
		var load_total:=0.
		var count:=0
		for h:Dictionary in contacts:
			if h.is_empty() or float(h.normal_force)<=0. or not (h.collider is StaticBody3D):continue
			var n:Vector3=h.normal
			normals+=n*float(h.normal_force)
			load_total+=float(h.normal_force);count+=1
		if count>=3 and normals.length_squared()>1.:
			var normal:=normals.normalized()
			if normal.y>.65:
				var slope_reaction:Vector3=-state.total_gravity.slide(normal)*mass
				state.apply_central_force(slope_reaction.limit_length(load_total*.72))
	var antiroll: Vector2 = _spec["antiroll"]
	for axle in range(2):
		var l := axle * 2
		var r := l + 1
		if contacts[l].is_empty() or contacts[r].is_empty():
			continue
		var delta: float = contacts[l]["deflection"] - contacts[r]["deflection"]
		var bias := clampf(delta * (antiroll.x if axle == 0 else antiroll.y),
			-float(contacts[l]["normal_force"]), float(contacts[r]["normal_force"]))
		contacts[l]["normal_force"] += bias
		contacts[r]["normal_force"] -= bias

	var reports: Array[Dictionary] = []
	for i in range(4):
		var h := contacts[i]
		var offset := _mount[i]
		offset.y = get_wheel_radius_m(i) - float(_spec["cg"])
		if h.is_empty():
			_integrate_wheel(i, 0.0, 0.0, 0.0, 0.0, dt)
			offset.y -= _droop[i]
			reports.append(_wheel_report(i, false, offset, steer[i], "", 0.0, 0.0,
				-_droop[i], 0.0, 0.0, 0.0))
			continue
		var normal: Vector3 = h["normal"]
		var at: Vector3 = h["world_pos"]
		var nload: float = h["normal_force"]
		var deflection: float = h["deflection"]
		offset.y += clampf(deflection, -_droop[i], _bump[i])
		var plane_fwd := fwd.slide(normal).normalized()
		var plane_right := plane_fwd.cross(normal).normalized()
		var tire_fwd := plane_fwd * cos(steer[i]) + plane_right * sin(steer[i])
		var tire_right := tire_fwd.cross(normal)
		var v := _relative_velocity_at(state, at, h["collider"])
		var v_long := v.dot(tire_fwd)
		var v_lat := v.dot(tire_right)
		var surface: Vector2 = Catalog.surface_properties(h["surface"], _wetness, _spec)
		var grip := surface.x * nload
		var corner_stiff: float = _spec["corner_front"] if i < 2 else _spec["corner_rear"]
		var slip_speed := maxf(absf(v_long), 1.6)
		var lateral := -corner_stiff * atan2(v_lat, slip_speed) / (
			1.0 + corner_stiff * dt / (slip_speed * _corner_mass[i]))
		# Reserve at least a small part of the friction circle for longitudinal control.
		lateral = clampf(lateral, -grip * 0.96, grip * 0.96)
		var remaining := sqrt(maxf(0.0, grip * grip - lateral * lateral))
		var longitudinal := _integrate_wheel(i, v_long, remaining, nload, surface.y, dt)
		state.apply_force(normal * nload + tire_fwd * longitudinal + tire_right * lateral,
			at - state.transform.origin)
		reports.append(_wheel_report(i, nload > 0.0, offset, steer[i], h["surface"],
			nload, surface.x, deflection, longitudinal, lateral, v_long))
		# Read-only snapshot of the ray the solver already consumed, never a second ray.
		if ground_trace_capture:
			reports[-1]["support_at"] = at
			reports[-1]["support_normal"] = normal
			reports[-1]["support_object_id"] = h["collider"].get_instance_id()
	if ground_trace_capture:
		for row in reports:row.make_read_only()
		reports.make_read_only()

	var horizontal := state.linear_velocity.slide(Vector3.UP)
	state.apply_central_force(-0.5 * AIR_DENSITY * float(_spec["cda"]) * horizontal.length() * horizontal)
	_telemetry = {
		"vehicle_id": _spec["id"], "trim_id": _spec["trim_id"], "physics_sample": _physics_sample,
		"speed_forward_mps": state.linear_velocity.dot(fwd), "angular_velocity_rad_s": state.angular_velocity,
		"steering_center_rad": _steer_now, "wetness": _wetness, "wheels": reports,
		"wheel_torque_nm": _wheel_torque.duplicate(), "driven_wheel_shares": _shares.duplicate(),
		"driven_wheel_angular_speed_rad_s": get_driven_wheel_angular_speed_rad_s(),
		"hull_contacts": state.get_contact_count(),
	}

func _wheel_report(slot: int, grounded: bool, center_local: Vector3, steer_angle: float,
		surface_id: String, load_n: float, mu: float, deflection: float,
		f_long: float, f_lat: float, speed: float) -> Dictionary:
	return {
		"id": WHEELS[slot], "grounded": grounded, "center_local_m": center_local,
		"steer_rad": steer_angle, "surface_id": surface_id, "load_n": load_n, "mu": mu,
		"compression_m": deflection, "longitudinal_force_n": f_long,
		"lateral_force_n": f_lat, "omega_rad_s": _omega[slot],
		"slip_ratio": (_omega[slot] * get_wheel_radius_m(slot) - speed) / maxf(absf(speed), 1.65)
			if grounded else 0.0,
	}
