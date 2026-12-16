extends SceneTree
## Command-line measurement fixture. Physics runs at 60 simulated ticks/s.
const Vehicle = preload("res://vehicle_body.gd")
var failure := ""
var car: RigidBody3D
var floor_basis := Basis.IDENTITY
var tick_count := 0
var name_to_run := ""
var road := "asphalt"
var rain := 0.0
var slope_deg := 0.0
var vehicle_class := "farm_pickup"
var record := {}
var motion_origin := Vector3.ZERO
var contact_sum := 0.0
var min_contact := 4
var abs_sample_count := 0
var lock_samples := 0
var capacity_violations := 0
var metrics_samples := 0
var has_fixture_fault := false

func _initialize() -> void:
 call_deferred("_run")

func _box(at: Vector3, size: Vector3, basis: Basis, surface: String) -> StaticBody3D:
 var b := StaticBody3D.new()
 var cs := CollisionShape3D.new()
 var shape := BoxShape3D.new()
 shape.size = size
 cs.shape = shape
 b.add_child(cs)
 b.position = at
 b.basis = basis
 b.set_meta("j3_surface",surface)
 b.collision_layer = 1
 root.add_child(b)
 return b

func _ticks(n: int, capture := false) -> void:
 for _i in range(n):
  await physics_frame
  tick_count += 1
  if capture:
   _measure_grip()

func _measure_grip() -> void:
 metrics_samples += 1
 min_contact = mini(car.contact_count,min_contact)
 contact_sum += car.contact_count
 for wheel in car.latest_wheels:
  if absf(wheel.slip)>.73 and absf(_speed())>3.0:
   lock_samples += 1
  if wheel.abs_pressure < .90:
   abs_sample_count += 1
  if wheel.has("friction_n") and Vector2(wheel.fx_n,wheel.fy_n).length()>wheel.friction_n+0.01:
   capacity_violations += 1
  if wheel.load_n < 0 or not is_finite(wheel.load_n):
   has_fixture_fault = true

func _long_pos() -> float:
 return (car.position-motion_origin).dot(-floor_basis.z)

func _speed() -> float:
 return car.linear_velocity.dot(-floor_basis.z)

func _r(value: float) -> float:
 return snappedf(value,0.0001)

func _driver(throttle: float, brakes: float, steer: float, park: bool) -> void:
 if not car.set_driver(throttle,brakes,steer,park,rain):
  failure = "driver rejected finite fixture inputs"

func _test_interface() -> bool:
 if not car.set_condition_factors({"brakes":.36}):
  return false
 if car.set_condition_factors({"brakes":.8,"engine":NAN}):
  return false
 if not is_equal_approx(float(car.health.brakes),.36):
  return false
 if car.set_condition_factors({"bogus":.4}) or car.set_condition_factors({"tires":1.1}) or car.set_condition_factors({"tires":"0.5"}):
  return false
 if not car.set_condition_factors({}):
  return false
 return car.health==Vehicle.HEALTHY and not car.set_driver(INF,0,0,false,0)

func _record_state() -> void:
 record["finish_speed_m_s"] = _r(_speed())
 record["finish_displacement_m"] = _r(_long_pos())
 record["finish_lateral_m"] = _r((car.position-motion_origin).dot(floor_basis.x))
 record["avg_contact_count"] = _r(contact_sum / maxi(1,metrics_samples))
 record["min_contact_count"] = min_contact if metrics_samples>0 else -1
 record["abs_reductions"] = abs_sample_count
 record["high_slip_samples"] = lock_samples
 record["friction_cap_violations"] = capacity_violations
 record["invalid_load"] = has_fixture_fault
 record["tick_count"] = tick_count

func _run() -> void:
 var args := OS.get_cmdline_user_args()
 name_to_run = args[0] if args.size() == 1 else ""
 if name_to_run not in ["dry_brake","wet_brake","sand_brake","gravel_brake","worn_brakes",
  "worn_tires","uphill","downhill","parking","unparked","parking_wet","parking_weak_grip","reverse","steer","collision","utility_brake",
  "no_abs","wet_no_abs","suspension","rough","cross_slope_park","cross_slope_unpark","weak_engine","worn_steering","wet_sand","repeat_brake","no_contact","no_drive"]:
  push_error("expected fixture name")
  quit(3)
  return
 road = "sand" if name_to_run in ["sand_brake","wet_sand"] else ("gravel" if name_to_run in ["gravel_brake","rough"] else "asphalt")
 rain = 1.0 if name_to_run in ["wet_brake","wet_no_abs","wet_sand","parking_wet","parking_weak_grip"] else 0.0
 slope_deg = 8.0 if name_to_run=="uphill" else (-8.0 if name_to_run in ["downhill","parking","unparked","parking_wet","parking_weak_grip"] else 0.0)
 vehicle_class = "small_utility" if name_to_run in ["utility_brake","reverse"] else "farm_pickup"
 var cross_deg := 7.0 if name_to_run in ["cross_slope_park","cross_slope_unpark"] else 0.0
 floor_basis = Basis(Vector3.RIGHT,deg_to_rad(slope_deg))*Basis(Vector3.FORWARD,deg_to_rad(cross_deg))
 if name_to_run!="no_contact":
  _box(-floor_basis.y*.45,Vector3(150,0.9,240),floor_basis,road)
 if name_to_run=="collision":
  _box(Vector3(0,1.0,-18),Vector3(14,2,1),Basis.IDENTITY,"asphalt")
 if name_to_run=="rough":
  for j in range(6):
   _box(Vector3(0,0.018,-8.2-j*2.1),Vector3(6,0.14,0.92),Basis(Vector3.RIGHT,-0.045 if j%2==0 else 0.045),"gravel")
 car=Vehicle.new()
 if not car.configure(vehicle_class) or not _test_interface():
  push_error("configuration or driver/health validation failed")
  quit(3)
  return
 if name_to_run=="worn_brakes":
  car.set_condition_factors({"brakes":.30})
 if name_to_run=="worn_tires":
  car.set_condition_factors({"tires":.48})
 if name_to_run=="parking_weak_grip":
  car.set_condition_factors({"tires":.02})
 if name_to_run=="suspension":
  car.set_condition_factors({"suspension":.38})
 if name_to_run=="no_drive":
  car.set_condition_factors({"engine":0.0})
 if name_to_run=="weak_engine":
  car.set_condition_factors({"engine":.49,"transmission":.82})
 if name_to_run=="worn_steering":
  car.set_condition_factors({"steering":.48})
 if name_to_run in ["no_abs","wet_no_abs"]:
  car.abs_enabled = false
 car.position = floor_basis.y * 0.98
 car.basis = floor_basis
 _driver(0,0,0,true)
 root.add_child(car)
 await _ticks(150)
 var loads: Array[float] = []
 var compressions: Array[float] = []
 for wheel in car.latest_wheels:
  loads.append(_r(wheel.load_n))
  compressions.append(_r(wheel.compression_m))
 record = {"schema":1,"fixture":name_to_run,"surface":road,"wetness":rain,"slope_deg":slope_deg,"cross_slope_deg":cross_deg,
   "vehicle":vehicle_class,"mass_kg":car.mass,"startup_contacts":car.contact_count,
   "startup_loads_n":loads,"startup_compression_m":compressions,"startup_height_m":_r(car.position.dot(floor_basis.y)),
   "startup_speed_m_s":_r(_speed()),"abs_enabled":car.abs_enabled,"condition_factors":car.health,
   "engine":Engine.get_version_info().string,"sim_ticks_per_second":Engine.physics_ticks_per_second}
 if car.contact_count != 4 or absf(_speed()) > .18 or loads.min() < 100.0:
  if name_to_run!="parking_weak_grip":
   failure = "invalid startup: not settled on four loaded contacts"
 motion_origin = car.position
 if failure.is_empty():
  if name_to_run in ["parking","unparked","parking_wet","parking_weak_grip","cross_slope_park","cross_slope_unpark"]:
   _driver(0,0,0,name_to_run not in ["unparked","cross_slope_unpark"])
   await _ticks(330,true)
  elif name_to_run=="reverse":
   _driver(-0.72,0,0,false)
   await _ticks(145,true)
   record["selected_gear"] = car.selected_gear
  elif name_to_run=="suspension":
   _driver(0,0,0,true)
   await _ticks(90,true)
  elif name_to_run=="collision":
   _driver(.92,0,0,false)
   var hit_tick := -1
   var highest_speed := 0.0
   var impact_exit_speed := 0.0
   for j in range(450):
    await _ticks(1,true)
    if car.collision_count>0:
     hit_tick = j
     _driver(0,1,0,false)
     await _ticks(25,true)
     impact_exit_speed = _speed()
     break
    highest_speed=maxf(highest_speed,_speed())
   record["hit_tick"] = hit_tick
   record["pre_impact_peak_speed_m_s"] = _r(highest_speed)
   record["impact_exit_speed_m_s"] = _r(impact_exit_speed)
  elif name_to_run=="rough":
   _driver(.52,0,0,false)
   var max_pitch := 0.0
   var max_vert_speed := 0.0
   for _j in range(230):
    await _ticks(1,true)
    max_pitch=maxf(max_pitch,absf(car.rotation.x))
    max_vert_speed=maxf(max_vert_speed,absf(car.linear_velocity.y))
   record["max_abs_pitch_deg"] = _r(rad_to_deg(max_pitch))
   record["max_vertical_speed_m_s"] = _r(max_vert_speed)
  else:
   await _accelerate_and_run()
   if name_to_run=="repeat_brake" and failure.is_empty():
    record["first_stop_distance_m"] = record.brake_distance_m
    record["first_entry_speed_m_s"] = record.brake_entry_speed_m_s
    _driver(0,1,0,false)
    await _ticks(55)
    await _accelerate_and_run()
 _record_state()
 record["failure"] = failure
 print("J3_VEHICLE_RECEIPT "+JSON.stringify(record))
 quit(0 if failure.is_empty() else 2)

func _accelerate_and_run() -> void:
 _driver(0.96,0,0,false)
 var hi_gear := 0
 var launch_ticks := 0
 for j in range(950):
  await _ticks(1)
  hi_gear = maxi(car.selected_gear,hi_gear)
  if _speed() >= 11.8:
   launch_ticks=j+1
   break
 var entry := _speed()
 record["launch_ticks"] = launch_ticks
 record["brake_entry_speed_m_s"] = _r(entry)
 record["top_launch_gear"] = hi_gear
 record["entry_contact_count"] = car.contact_count
 record["entry_engine_rpm"] = _r(car.engine_rpm)
 if launch_ticks == 0 or entry<11.8 or entry>12.25 or car.contact_count<3:
  failure = "invalid entry: did not acquire common speed on at least three loaded contacts"
  return
 motion_origin = car.position
 if name_to_run in ["steer","worn_steering"]:
  var original := -car.basis.z
  _driver(.33,0,.76,false)
  await _ticks(130,true)
  record["yaw_delta_deg"] = _r(rad_to_deg(original.signed_angle_to(-car.basis.z,Vector3.UP)))
  record["lateral_displacement_m"] = _r((car.position-motion_origin).dot(floor_basis.x))
  return
 _driver(0,1,0,false)
 var stoppage := 0
 var candidate_distance := -1.0
 var candidate_tick := -1
 var max_brake_load := 0.0
 for j in range(840):
  await _ticks(1,true)
  for wheel in car.latest_wheels:
   max_brake_load=maxf(max_brake_load,wheel.load_n)
  if absf(_speed()) < .16:
   if stoppage == 0:
    candidate_tick = j+1
    candidate_distance = _long_pos()
   stoppage += 1
   if stoppage >= 12:
    break
  else:
   stoppage = 0
 if stoppage < 12:
  failure = "no sustained threshold stop"
  return
 record["brake_ticks_to_threshold"] = candidate_tick
 record["brake_distance_m"] = _r(candidate_distance)
 record["peak_brake_wheel_load_n"] = _r(max_brake_load)
