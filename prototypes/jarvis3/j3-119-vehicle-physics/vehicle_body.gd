extends RigidBody3D
## Four independent ray wheels with angular state and per-wheel contact data.
## This file owns force integration for this model, not stock vehicles.
const Spec = preload("res://vehicle_spec.gd")
const HEALTHY := {"tires":1.0,"brakes":1.0,"suspension":1.0,"steering":1.0,"engine":1.0,"transmission":1.0}

var configuration: Dictionary
var wheel_stations: Array[Vector3] = []
var angular_speed := PackedFloat64Array([0.0,0.0,0.0,0.0])
var abs_pressure := PackedFloat64Array([1.0,1.0,1.0,1.0])
var latest_wheels: Array[Dictionary] = []
var contact_count := 0
var collision_count := 0
var engine_rpm := 900.0
var selected_gear := 1
var rpm_target := 900.0
var forward_speed := 0.0
var abs_enabled := true
var health := HEALTHY.duplicate()
var gas_pedal := 0.0
var brake_pedal := 0.0
var steering_input := 0.0
var handbrake := false
var wetness := 0.0
var steer_angle := 0.0
var gear_hold_s := 0.0

func configure(class_id: String) -> bool:
 if is_inside_tree() or not Spec.FIRST_PARTY_CLASSES.has(class_id):
  return false
 configuration = Spec.FIRST_PARTY_CLASSES[class_id].duplicate(true)
 mass = configuration.mass_kg
 center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
 center_of_mass = configuration.com_m
 var size: Vector3 = configuration.size_m
 inertia = mass / 12.0 * Vector3(size.y*size.y+size.z*size.z, size.x*size.x+size.z*size.z, size.x*size.x+size.y*size.y)
 var shape := CollisionShape3D.new()
 var box := BoxShape3D.new()
 box.size = size
 shape.shape = box
 shape.position.y = 0.13
 add_child(shape)
 can_sleep = false  # Even parked, the ray suspension must continue to supply forces.
 continuous_cd = true
 collision_layer = 2
 collision_mask = 1
 max_contacts_reported = 6
 linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 linear_damp = 0.0
 angular_damp = 0.22
 var chassis_friction := PhysicsMaterial.new()
 chassis_friction.friction = 0.40
 chassis_friction.bounce = 0.03
 physics_material_override = chassis_friction
 for i in range(4):
  wheel_stations.append(Vector3((-0.5 if i%2==0 else 0.5)*configuration.track_m,
    0.0,(-0.5 if i<2 else 0.5)*configuration.wheelbase_m))
 return true

func set_driver(throttle: float, brake: float, steer: float, park: bool, rain: float) -> bool:
 if not (is_finite(throttle) and is_finite(brake) and is_finite(steer) and is_finite(rain)):
  return false
 gas_pedal = clampf(throttle,-1.0,1.0)
 brake_pedal = clampf(brake,0.0,1.0)
 steering_input = clampf(steer,-1.0,1.0)
 handbrake = park
 wetness = clampf(rain,0.0,1.0)
 return true

func set_condition_factors(next: Dictionary) -> bool:
 # Atomic, trusted scalar interface. Values 0..1 are condition factors, not saves.
 for key in next:
  if not HEALTHY.has(key) or typeof(next[key]) not in [TYPE_FLOAT,TYPE_INT]:
   return false
  var value := float(next[key])
  if not is_finite(value) or value < 0.0 or value > 1.0:
   return false
 var clean := HEALTHY.duplicate()
 clean.merge(next,true)
 health = clean
 return true

func _gear_ratio(speed: float, radius: float, dt: float) -> float:
 var ratios: Array = configuration.gears
 gear_hold_s = maxf(0.0, gear_hold_s - dt)
 if absf(speed) < 1.2:
  if gas_pedal < -0.05:
   selected_gear = -1
  elif gas_pedal > 0.05:
   selected_gear = 1
  elif selected_gear > 1:
   selected_gear = 1
 var wheel_rpm := absf(speed) / radius * 60.0 / TAU
 var ratio := float(ratios[maxi(selected_gear-1,0)]) if selected_gear > 0 else float(configuration.reverse)
 if selected_gear > 0 and gear_hold_s == 0.0:
  var shaft_rpm := wheel_rpm*ratio*float(configuration.final_drive)
  if shaft_rpm > 3900.0 and selected_gear < ratios.size():
   selected_gear += 1
   gear_hold_s = 0.30
  elif selected_gear > 1 and shaft_rpm < 1550.0:
   selected_gear -= 1
   gear_hold_s = 0.35
  ratio = float(ratios[selected_gear-1])
 rpm_target = maxf(900.0, wheel_rpm*ratio*float(configuration.final_drive))
 engine_rpm = move_toward(engine_rpm, minf(rpm_target,5400.0), dt*6200.0)
 return ratio * float(configuration.final_drive)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
 if configuration.is_empty():
  return
 var dt := state.step
 var pose := state.transform
 var body_up := pose.basis.y.normalized()
 var body_forward := -pose.basis.z.normalized()
 var velocity := state.linear_velocity
 var com_global: Vector3 = pose * state.center_of_mass_local
 forward_speed = velocity.dot(body_forward)
 contact_count = 0
 collision_count = state.get_contact_count()
 latest_wheels.clear()
 var radius := float(configuration.wheel_radius_m)
 var ratio := _gear_ratio(forward_speed,radius,dt)
 var engine_curve := clampf(1.0-0.36*pow((engine_rpm-2850.0)/2400.0,2),0.46,1.0)
 var limiter := clampf((5600.0-rpm_target)/550.0,0.0,1.0)
 var applies_drive := not handbrake and ((selected_gear > 0 and gas_pedal >= 0.0) or (selected_gear < 0 and gas_pedal < 0.0))
 var delivered_torque := (float(configuration.peak_torque_nm)*engine_curve*limiter*gas_pedal*
   float(health.engine)*float(health.transmission)*ratio*0.87) if applies_drive else 0.0
 var steering_cap := deg_to_rad(float(configuration.steer_deg)) / (1.0+absf(forward_speed)/10.0)
 steer_angle = move_toward(steer_angle,steering_input*steering_cap*float(health.steering),dt*1.9)
 var drive_share := float(configuration.front_drive_share)
 var inertia_w := float(configuration.wheel_inertia)
 var max_travel := float(configuration.travel_m)
 var spring := float(configuration.spring_n_m)*lerpf(0.57,1.0,float(health.suspension))
 var damper := float(configuration.damper_n_s_m)*lerpf(0.46,1.0,float(health.suspension))
 var gravity: Vector3 = state.total_gravity
 state.apply_central_force(-float(configuration.drag_force_factor)*velocity.length()*velocity)
 for i in range(4):
  var front := i < 2
  var motor_torque := delivered_torque * (drive_share if front else 1.0-drive_share) * 0.5
  var base_brake := float(configuration.front_brake_nm if front else configuration.rear_brake_nm)
  var service_brake := base_brake*brake_pedal*float(health.brakes)
  var park_torque := float(configuration.parking_brake_nm) if handbrake and not front else 0.0
  var mount := pose * wheel_stations[i]
  var query := PhysicsRayQueryParameters3D.create(mount,mount-body_up*(max_travel+radius),1,[get_rid()])
  var hit := state.get_space_state().intersect_ray(query)
  if hit.is_empty() or body_up.dot(hit.normal)<0.55:
   var spin := angular_speed[i]+motor_torque*dt/inertia_w
   angular_speed[i] = clampf(move_toward(spin,0.0,(service_brake+park_torque)*dt/inertia_w),-220,220)
   latest_wheels.append({"load_n":0.0,"surface":"air","slip":0.0,"compression_m":0.0,"abs_pressure":abs_pressure[i],"fx_n":0.0,"fy_n":0.0})
   continue
  var p: Vector3 = hit.position
  var normal: Vector3 = hit.normal
  var hub_vel := velocity + state.angular_velocity.cross(mount - com_global)
  var contact_vel := velocity + state.angular_velocity.cross(p - com_global)
  var compression := clampf(max_travel+radius-mount.distance_to(p),0.0,max_travel)
  var load_n := clampf(compression*spring - hub_vel.dot(normal)*damper,0.0,mass*9.81*0.9)
  if load_n <= 1.0:
   var spin := angular_speed[i]+motor_torque*dt/inertia_w
   angular_speed[i] = clampf(move_toward(spin,0.0,(service_brake+park_torque)*dt/inertia_w),-220,220)
   latest_wheels.append({"load_n":0.0,"surface":"unloaded","slip":0.0,"compression_m":compression,"abs_pressure":abs_pressure[i],"fx_n":0.0,"fy_n":0.0})
   continue
  contact_count += 1
  var surface: String = str(hit.collider.get_meta("j3_surface","unclassified")) if is_instance_valid(hit.collider) else "unclassified"
  var grip: Vector3 = Spec.SURFACES.get(surface,Spec.SURFACES.gravel)
  var angle := 0.0
  if front and absf(steer_angle)>0.0001:
   var turn_radius := float(configuration.wheelbase_m)/tan(absf(steer_angle))
   var inside := (i%2==1)==(steer_angle>0.0)
   var offset := float(configuration.track_m)*(0.5 if not inside else -0.5)
   angle = signf(steer_angle)*atan(float(configuration.wheelbase_m)/(turn_radius+offset))
  var wheel_heading := body_forward.rotated(body_up,-angle)
  var tangent := wheel_heading.slide(normal).normalized()
  var lateral := tangent.cross(normal)
  var v_long := contact_vel.dot(tangent)
  var v_lat := contact_vel.dot(lateral)
  var slip := (angular_speed[i]*radius-v_long)/maxf(1.25,absf(v_long))
  var target_abs := 1.0
  if abs_enabled and brake_pedal > 0.02 and absf(v_long)>2.5 and signf(v_long)*slip < -0.18:
   target_abs = 0.39
  abs_pressure[i] = move_toward(abs_pressure[i],target_abs,dt*(19.0 if target_abs < 0.5 else 7.0))
  var mu := lerpf(grip.x,grip.y,wetness)*lerpf(0.28,1.0,float(health.tires))
  var spin_free := angular_speed[i]+motor_torque*dt/inertia_w
  var brake_torque := service_brake*abs_pressure[i]+park_torque
  var spin_braked := move_toward(spin_free,0.0,brake_torque*dt/inertia_w)
  var request_x := (spin_braked*radius-v_long)/(dt*(4.0/mass+radius*radius/inertia_w)+1.0/3900.0)
  # Locked parking tires are a static-friction approximation, bounded by actual
  # load and brake torque. No transforms, velocities or freeze flags are set.
  var parked_wheel := park_torque > 0.0 and absf(v_long)<0.72
  var service_locked := service_brake > 0.0 and absf(v_long)<1.24 and absf(spin_braked)<0.32
  if parked_wheel or service_locked:
   var share := .5 if parked_wheel else .25
   var hold_force := -share*mass*(gravity.dot(tangent)+v_long*9.0)
   var torque_limit := (park_torque + service_brake*abs_pressure[i])/radius
   request_x = clampf(hold_force,-torque_limit,torque_limit)
  var request_y := -v_lat * (mass*1.02)
  if (handbrake or service_locked) and absf(v_lat)<0.72 and absf(v_long)<0.72:
   request_y -= .25*mass*gravity.dot(lateral)
  var fx := request_x - grip.z*load_n*clampf(v_long/0.45,-1.0,1.0)
  var fy := request_y
  var cap := mu*load_n
  var requested_mag := Vector2(fx,fy).length()
  if requested_mag > cap and requested_mag > 0.0:
   fx *= cap/requested_mag
   fy *= cap/requested_mag
  # Clamp final angular speed, not chassis motion. A locked wheel's free shaft
  # state may be zero if the park brake is already supporting the reaction.
  angular_speed[i] = 0.0 if parked_wheel or service_locked else clampf(spin_braked - fx*radius*dt/inertia_w,-220.0,220.0)
  state.apply_force(normal*load_n+tangent*fx+lateral*fy,p-pose.origin)
  latest_wheels.append({"load_n":load_n,"surface":surface,"slip":slip,"compression_m":compression,"abs_pressure":abs_pressure[i],"fx_n":fx,"fy_n":fy,"friction_n":cap})
