extends "../../runtime/chassis/road_chassis_3d.gd"
## Original LR-127 vehicle bridge retained for the in-game district. No ownership or save authority.
const Powertrain := preload("../../runtime/powertrain/powertrain.gd")
const InputFrame := preload("../../runtime/powertrain/powertrain_input.gd")
const ImpactCatalog:=preload("../../../world_contact_catalog.gd")
const PERIOD := 1.0/60.0
const MAX_REVIEWED_CONTACTS:=24
var instance_id := ""
var trim_id := ""
var model_key := ""
var _condition_store: RefCounted
var _power := Powertrain.new()
var _power_input := InputFrame.new()
var _view: Dictionary = {}
var _drivetrain: Dictionary = {}
var _readback: RefCounted
var _driver := Vector4.ZERO # throttle signed, service brake, steer, wetness
var _parking := true
var _rear_brake := 0.0
var _stage_frame := 0
var _previous: Vector3
var _position_initialized := false
var _distance_remainder := 0.0
var _clutch := 0.0
var _shift_dwell := 0.0
var _rolling_radius := 0.0
var _hold := ""
var _last_output_torque := 0.0
var _proposed_torque := 0.0
var _art: Dictionary = {}
var _wheel_roll := PackedFloat64Array([0,0,0,0])
var _visual_cache: RefCounted
var _far_visual := true
var _impact_ticks := {}
var _impact_shape_ticks:Variant=null
var _impact_shape_count:=0
var _impact_event: Dictionary = {}
var _audio_velocity := Vector3.ZERO
var _audio_tick := 0
var solo_ceramic_contacts := false
var show_contact_paint := false
var _paint_impacts := PackedVector4Array()


func init_stage(row: Dictionary, catalog: RefCounted, condition: RefCounted, initial_fuel_ml: int = -1) -> bool:
 var model: String = row.model_key
 var id: String = row.instance_id
 if not _power.configure(StringName(model)):
  return false
 _drivetrain = _power.metadata()
 var trim: String = _drivetrain.get("trim_id","")
 if trim.is_empty() or not configure(model,"model",trim,true):
  return false
 # A failed visual attachment must not reserve a condition-store identity.
 var parts: Dictionary = catalog.attach(self,row)
 if parts.is_empty():
  return false
 var result: Dictionary = condition.create_vehicle_for_trim(id,model,trim,initial_fuel_ml)
 if result.get("ok") != true or result.view.trim_ref != model + "/" + trim:
  return false
 _rolling_radius = get_vehicle_spec().radius
 _power.reset(false)
 _art = parts
 _visual_cache = catalog
 instance_id = id
 model_key = model
 trim_id = trim
 _condition_store = condition
 _view = result.view
 name = id
 return true

# Unmounted stage/physics fixtures retain their signed-pedal interface.
# The actual local driver explicitly selects a range and boards in Park.
var driver_selector_active:=false
var driver_range:=0 # 0=P, 1=D, 2=N, -1=R; neutral maps to 0 internally.
var ignition_requested:=true
var _auto_hold:=false

func begin_driver_range()->void:
 driver_selector_active=true
 driver_range=0
 ignition_requested=true
 _auto_hold=true
 request_control(0.,1.,0.,true,0.)

func _selector_stationary()->bool:
 return Vector2(linear_velocity.x,linear_velocity.z).length()<=.16 and absf(angular_velocity.y)<=.32 and global_basis.y.dot(Vector3.UP)>=.65

func select_driver_range(value:int)->bool:
 if not driver_selector_active or value not in [-1,0,1,2]:return false
 if value==driver_range:return true
 # Neutral safely disconnects drive at speed; no direction/pawl engagement
 # until the total horizontal speed, including side slip, is almost zero.
 if value!=2 and not _selector_stationary():return false
 driver_range=value
 _auto_hold=value!=2
 _refresh_bmw_cluster()
 return true

func set_driver_ignition(on:bool)->bool:
 if not driver_selector_active or not _selector_stationary():return false
 if on and driver_range not in [0,2]:return false
 ignition_requested=on
 _refresh_bmw_cluster()
 return true

func driver_engine_running()->bool:
 return ignition_requested and not freeze and _readback!=null and _readback.engine_running

func request_control(throttle: float, brake: float, steer: float, park: bool, rain: float, rear_brake: float = 0.0) -> bool:
 if not is_finite(throttle) or not is_finite(brake) or not is_finite(steer) or not is_finite(rain) or absf(throttle)>1.0 or brake<0.0 or brake>1.0 or absf(steer)>1.0 or rain<0.0 or rain>1.0 or not is_finite(rear_brake) or rear_brake<0.0 or rear_brake>1.0:
  _driver = Vector4.ZERO
  _parking = true
  _rear_brake = 0.0
  return false
 if driver_selector_active:
  throttle=clampf(throttle,0.,1.) if driver_range in [1,2] else (clampf(throttle,-1.,0.) if driver_range<0 else 0.)
 _driver = Vector4(throttle,brake,steer,rain)
 _parking = park or (driver_selector_active and driver_range==0)
 _rear_brake = rear_brake
 return true

func far_visual(far: bool) -> void:
 if not _art.is_empty() and far!=_far_visual and _visual_cache.set_far(_art,far):
  _far_visual=far
  if not far:_refresh_bmw_cluster()

func service_brake_applied() -> bool:
 return _brake > .04 and (not _auto_hold or _driver.y > .04)

func set_drive_lamps(mode: int, brake: bool) -> void:
 if not _art.is_empty():
  _visual_cache.set_drive_lamps(_art,mode,brake)
  _refresh_bmw_cluster()

func set_corolla_low_beam(enabled: bool) -> void:
 if not _art.is_empty():
  _visual_cache.set_corolla_low_beam(_art, enabled)

func has_near_visual() -> bool:
 return not _art.is_empty() and not _far_visual

func seat_marker_local() -> Vector3:
 if _art.is_empty():
  return Vector3.ZERO
 return get_visual_datum_local_m() + (_art.seat as Marker3D).position

func _safe(reason: String) -> void:
 _hold = reason
 _last_output_torque = 0.0
 set_total_wheel_drive_torque_nm(0.0)
 set_driver_inputs(0.0,1.0,1.0)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
 _observe_contact_audio(state)
 _bridge(state)
 # Chassis distributes input once here; rigid body remains entirely native solver-owned.
 super(state)

# Crank speed can rise with an open clutch and the driven wheels can spin.
# Require the current ratio to support an upshift at actual road speed too.
func _can_upshift(current: int, rpm: float, shaft: float, speed: float) -> bool:
 if _shift_dwell > 0.0 or _clutch < 1.0 or current >= _drivetrain.gear_ratios.size() or speed <= 2.0:
  return false
 var coupled := minf(shaft,speed/_rolling_radius) * _power.ratio_for(current) * Powertrain.TO_RPM
 return minf(rpm,coupled) > float(_drivetrain.limiter_rpm)*.76

func _bridge(state: PhysicsDirectBodyState3D) -> void:
 if not _hold.is_empty():
  return
 if _condition_store == null or absf(state.step-PERIOD)>0.00005:
  _safe("sampling_frequency")
  return
 var origin := state.transform.origin
 var travel_mm := _distance_remainder
 if _position_initialized:
  travel_mm += (origin-_previous).slide(Vector3.UP).length()*1000.0
 _position_initialized = true
 _previous = origin
 if not is_finite(travel_mm) or travel_mm>1250.0:
  _safe("distance_discontinuity")
  return
 var distance := floori(travel_mm)
 _distance_remainder = travel_mm-distance
 if _view.get("vehicle_id") != instance_id or int(_view.get("frame",-1)) != _stage_frame:
  _safe("identity_or_sequence")
  return
 var eligible: bool = _view.get("can_start",false) and _view.drive_permission in ["drive","limp"] and (not driver_selector_active or ignition_requested)
 var active: bool = _view.get("combustion",false) and eligible
 var speed := state.linear_velocity.dot(-state.transform.basis.z)
 var shaft := get_driven_wheel_angular_speed_rad_s()
 var desired := -1 if _driver.x<-.001 else (1 if _driver.x>.001 else 0)
 if driver_selector_active and (driver_range==2 or not ignition_requested):desired=0
 var current: int = _readback.gear if _readback != null else 0
 var current_range: int = _readback.range_selected if _readback != null else 0
 var running: bool = _readback.engine_running if _readback != null else false
 var rpm: float = _readback.engine_rpm if _readback != null else 0.0
 var manual: bool = _drivetrain.gearbox=="manual"
 var brake := float(_driver.y)
 # At a standstill remove converter creep and maintain a tire-contact hold.
 # At driving speed coasting/engine braking remain untouched. External impacts
 # and airborne vehicles are still fully dynamic, never frozen or repositioned.
 var flat_speed:=Vector2(state.linear_velocity.x,state.linear_velocity.z).length()
 if driver_selector_active and driver_range!=2:
  if desired!=0 and brake<.04 and not _parking and ignition_requested:_auto_hold=false
  elif flat_speed<=.16:_auto_hold=true
  elif flat_speed>.55:_auto_hold=false
 else:_auto_hold=false
 stationary_brake_assist=driver_selector_active and (_parking or _auto_hold) and flat_speed<.55
 if _auto_hold:brake=1.
 var wanted := current if manual else current_range
 var asking_wrong_way := desired != 0 and desired * speed < -0.28
 var selector_threshold := absf(speed)<=0.55 and absf(shaft)<=2.8
 var override_starter := active and not running and absf(speed)<0.3
 if not active or not running or _parking or _auto_hold or (driver_selector_active and driver_range==2) or asking_wrong_way:
  wanted = 0
 elif desired != 0 and sign(wanted) != desired:
  if selector_threshold or (desired > 0 and speed >= -0.15 and shaft >= -0.8):
   wanted = desired
  else:
   wanted = 0
 elif manual and wanted>0 and desired>0:
  if _can_upshift(current,rpm,shaft,speed):
   wanted = current+1
  elif current > 1 and rpm < float(_drivetrain.idle_rpm)*1.1:
   wanted = current-1
 if asking_wrong_way or (_parking and absf(speed)>.3):
  brake = maxf(brake,.55)
 if not manual and wanted == -1 and current_range != -1:
  brake = maxf(brake,.22) # Explicit interlock sample; no direct velocity override.
 if manual:
  # The touch HUD has no clutch pedal. Service braking can lock the wheels
  # while the body still slides quickly; shaft speed, not body speed alone,
  # must determine low-RPM decoupling. Full brake immediately opens the pedal.
  var crank_at_wheels := absf(shaft * _power.ratio_for(current)) * Powertrain.TO_RPM
  var protecting_idle := (brake > .04 or desired == 0) and crank_at_wheels < float(_drivetrain.idle_rpm) * 1.18
  var pedal_open: bool = wanted != current or wanted == 0 or brake >= .5 or protecting_idle or override_starter
  if pedal_open:
   _clutch = 0.0
  else:
   # Calibrated toy assisted clutch, open at rest and catch near sensible crank RPM.
   var grip := clampf((rpm-float(_drivetrain.stall_rpm)*1.12)/950.0,.04,1.0)
   if absf(speed)>2.4:
    grip=maxf(grip,.70)
   _clutch=move_toward(_clutch,grip,state.step*4.2)
 else:
  _clutch=0.0
 _power_input.delta_s = state.step
 _power_input.ignition_on = eligible
 _power_input.starter = override_starter
 _power_input.automatic_range = wanted if not manual else 0
 _power_input.manual_gear = wanted if manual else 0
 _power_input.clutch_engagement = _clutch
 _power_input.vehicle_speed_mps = speed
 _power_input.wheel_rad_s = shaft
 _power_input.service_brake = brake
 _power_input.throttle = absf(_driver.x) if active and running and not _parking and brake<.5 and not asking_wrong_way else 0.0
 # BMW factory electronic forward governor; no forced velocity or teleport.
 if model_key=="bmw_m5_cs" and speed>0.:
  _power_input.throttle *= 1.0-smoothstep(300./3.6,305./3.6,speed)
 if model_key=="porsche_911_gt3_rs" and speed>0.:
  _power_input.throttle *= 1.0-smoothstep(292./3.6,296./3.6,speed)
 _power_input.combustion_derate = clampf(float(_view.get("torque_bp",0))/10000.0,0.0,1.0)
 _readback = _power.tick(_power_input)
 if not _readback.ok:
  _safe("powertrain_"+str(_readback.error))
  return
 if manual:
  _shift_dwell = maxf(0.0,_shift_dwell-state.step)
  if _readback.gear != current:
   _shift_dwell = float(_drivetrain.shift_dwell_s)
 _proposed_torque = _readback.drive_torque_nm if active and (not driver_selector_active or (driver_range in [1,-1] and not _auto_hold and not _parking)) else 0.0
 # Combustion idles even when this duty flag is false; "powered" is positive
 # tractive shaft work, or positive commanded launch effort near zero angular speed.
 # A forward/reverse overrun is negative signed power and is never fuel duty here.
 var tractive := _proposed_torque*shaft>.10 if absf(shaft)>.22 else _proposed_torque*signf(float(_readback.gear))>.01
 var powered: bool = active and _readback.engine_running and _power_input.throttle>.05 and _readback.engine_load>.01 and tractive and not _readback.engine_braking
 var next: Dictionary = _condition_store.tick_vehicle(instance_id,{
  "frame":_stage_frame+1,"distance_mm":distance,"ignition":eligible,"powered":powered,
  "hard_brake":brake>.7 and absf(speed)>.35,"load_bp":roundi(clampf(_readback.engine_load,0.0,1.0)*10000.0),
  "roughness_bp":0,"coolant_deci_c":900 if active else 180,"overrev":powered and _readback.limiter,
  "towed":false,"impact_id":0,"impact_delta_v_mm_s":0,"impact_zone":"none"})
 # Rough-road wear is not inferred from tire grip. Coolant is an explicit fixture assumption,
 # not a sensed heat solver. Hull hits are NOT misattributed to the condition impact endpoint.
 if next.get("ok") != true:
  _safe("condition_"+str(next.get("code","unknown")))
  return
 var projected: Dictionary = next.view
 if projected.get("vehicle_id")!=instance_id or int(projected.get("frame",-1))!=_stage_frame+1 or not projected.get("condition") is Dictionary:
  _safe("condition_result_identity_or_sequence")
  return
 var grant: bool = projected.get("combustion",false) and projected.get("torque_bp",0)>0 and projected.drive_permission in ["drive","limp"] and projected.condition.fuel_ml>0
 # Revoke ALL coupling on observed depletion/denial, including engine braking;
 # service braking and mechanical losses remain separately controlled by chassis.
 _last_output_torque = _proposed_torque if grant else 0.0
 if not set_total_wheel_drive_torque_nm(_last_output_torque) or not set_driver_inputs(_driver.z,brake,1.0 if _parking else _rear_brake,"dry_asphalt",_driver.w):
  _safe("chassis_input_rejected")
  return
 _view = projected
 _stage_frame += 1

var _dash_timer:=0.0
func _refresh_bmw_cluster() -> void:
 if _art.is_empty():return
 var running:bool=driver_engine_running()
 var vel:=Vector2(linear_velocity.x,linear_velocity.z).length()
 var shown:int=int(_readback.gear) if running else 0
 if driver_selector_active and running:
  shown=-2 if driver_range==0 else (-1 if driver_range<0 else (0 if driver_range==2 else maxi(1,shown)))
 var rpm:float=float(_readback.engine_rpm) if running else 0.
 var fuel:=clampf(float(_view.get("fuel_gauge_bp",0))/10000.,0.,1.)
 var beam:int=int(_art.get("beam_level",0))
 preload("res://game/yozgand/district_live_instruments.gd").update(_art,vel*3.6,rpm,float(_drivetrain.get("limiter_rpm",6000.)),fuel,ignition_requested and not freeze,running,shown,beam,service_brake_applied(),bool(_view.get("fuel_low",false)))
 if _art.has("bmw_cluster"):_art.bmw_cluster.set_readings(vel,rpm,shown,running,beam,service_brake_applied())

func _process(delta: float) -> void:
 if not freeze and (_art.has("bmw_cluster") or _art.has("live_panels") or _art.has("corolla_needles")):
  _dash_timer+=delta
  if _dash_timer>=.05:
   _dash_timer=fmod(_dash_timer,.05)
   _refresh_bmw_cluster()
 if not freeze and DisplayServer.get_name()!="headless":
  sync_visual_wheels(delta)

func sync_visual_wheels(delta: float) -> void:
 if _art.is_empty() or not is_finite(delta) or delta<0.0:
  return
 var telemetry := get_telemetry()
 if _art.has("instruments"):
  var rpm: float = _readback.engine_rpm if _readback else 0.0
  var gear: int = _readback.gear if _readback else 0
  var fuel := clampf(float(_view.get("fuel_gauge_bp",0))/10000.,0.,1.)
  _visual_cache.update_astra(_art,linear_velocity,telemetry.get("steering_center_rad",0.0),rpm,fuel,gear)
 if model_key=="porsche_911_gt3_rs":_visual_cache.update_porsche_steering(_art,float(telemetry.get("steering_center_rad",0.0)))
 preload("res://game/yozgand/district_source_steering.gd").update(_art,float(telemetry.get("steering_center_rad",0.0)))
 var native: Array = telemetry.get("wheels",[])
 if native.size()!=4:
  return
 for i in 4:
  var hub: Node3D = _art.hubs[i]
  var roll: Node3D = _art.rolls[i]
  var wheel: Dictionary = native[i]
  hub.position=wheel.center_local_m
  hub.rotation.y=-float(wheel.steer_rad)
  _wheel_roll[i]=fposmod(_wheel_roll[i]-float(wheel.omega_rad_s)*delta,TAU)
  roll.rotation.x=_wheel_roll[i]

func observed() -> Dictionary:
 var native := get_telemetry()
 var grounded := 0
 for wheel: Dictionary in native.get("wheels",[]):
  if wheel.grounded:
   grounded+=1
 var out := {"sample":_stage_frame,"instance_id":instance_id,"trim_id":trim_id,"hold":_hold,
  "forward_speed_m_s":float(native.get("speed_forward_mps",0.0)),
  "engine_rpm":float(_readback.engine_rpm) if _readback != null else 0.0,
  "engine_load":float(_readback.engine_load) if _readback != null else 0.0,
  "engine_running":_readback != null and _readback.engine_running,
  "audio_rpm_norm":float(_readback.audio_rpm_norm) if _readback != null else 0.0,
  "audio_load":float(_readback.audio_load) if _readback != null else 0.0,
  "audio_overrun":float(_readback.audio_overrun) if _readback != null else 0.0,
  "gear":int(_readback.gear) if _readback != null else 0,
  "wheel_spin_rad_s":Array(get_wheel_angular_speed_rad_s()),"contact_count":grounded,
  "condition_factors":_view.get("physics_factors",{}).duplicate(true),"fuel_ml":_view.get("condition",{}).get("fuel_ml",-1),
  "condition_revision":int(_view.get("revision",0)), "drive_permission":_view.get("drive_permission",""),
  "fuel_type":_view.get("fuel_type",""), "odometer_mm":int(_view.get("odometer_mm",0)), 
  "hull_contacts":int(native.get("hull_contacts",0)), "proposed_total_wheel_nm":_proposed_torque,"applied_total_wheel_nm":_last_output_torque}
 return out

func restore_condition_checkpoint(bytes:PackedByteArray)->bool:
 if _condition_store==null:return false
 var saved:Dictionary=_condition_store.restore_checkpoint_one(instance_id,bytes)
 if saved.is_empty():return false
 _view=saved
 _stage_frame=int(saved.frame)
 _power.reset(bool(saved.combustion))
 return true

func resume_after_recovery(at:Vector3)->void:
 # Recovery is an explicit district boundary event, not drivetrain travel.
 _previous=at
 _position_initialized=true
 _distance_remainder=0.
 _hold=""
 _impact_ticks.clear()
 _impact_shape_ticks=null
 _impact_shape_count=0
 _impact_event.clear()
 _audio_velocity=Vector3.ZERO

# Sensory readback only. No audio action, impulses or gameplay effects in
# the physics callback. One strongest new hull contact survives a tick.
# At a glancing impact the solver's inward normal belongs to the obstacle;
# it can point mostly along the wheelbase even when it strikes the door.
# Prefer the physically contacted face of the car's owned box when the hit
# is unambiguously away from its corners. For corners/unrecognized hulls,
# use the signed dominant normal exactly as before the face check.
func _paint_hull_face(at:Vector3,inward:Vector3,shape_index:int)->int:
 var normal_face := (0 if inward.z>0. else 1) if absf(inward.z)>=absf(inward.x) else (2 if inward.x>0. else 3)
 if shape_index<0 or shape_index>=2:
  return normal_face
 var owner := shape_find_owner(shape_index)
 var node := shape_owner_get_owner(owner) as CollisionShape3D
 if not is_instance_valid(node) or not node.shape is BoxShape3D:
  return normal_face
 var half:Vector3 = (node.shape as BoxShape3D).size*.5
 var local:Vector3 = node.transform.affine_inverse()*at
 if absf(local.y)>half.y+.15:
  return normal_face
 var from_side := absf(absf(local.x)-half.x)
 var from_bumper := absf(absf(local.z)-half.z)
 if from_side<=.11 and absf(local.z)<half.z-.20:
  return 2 if local.x<0. else 3
 if from_bumper<=.11 and absf(local.x)<half.x-.20:
  return 0 if local.z<0. else 1
 return normal_face

func _observe_contact_audio(state:PhysicsDirectBodyState3D)->void:
 _audio_tick+=1
 var before:=_audio_velocity
 _audio_velocity=state.linear_velocity
 var paint_score := 0.0
 var paint_point := Vector3.ZERO
 var paint_face := -1
 var paint_collider := 0
 var paint_count := 0
 if _audio_tick%60==0:
  for id in _impact_ticks.keys():
   if _audio_tick-int(_impact_ticks[id])>120:_impact_ticks.erase(id)
  if _impact_shape_ticks!=null:
   for id in _impact_shape_ticks.keys():
    var stamps:Dictionary=_impact_shape_ticks[id]
    for shape in stamps.keys():
     if _audio_tick-int(stamps[shape])>120:
      stamps.erase(shape)
      _impact_shape_count-=1
    if stamps.is_empty():_impact_shape_ticks.erase(id)
   if _impact_shape_ticks.is_empty():_impact_shape_ticks=null
 for i in state.get_contact_count():
  var id:=state.get_contact_collider_id(i)
  if id==0:continue
  var receiver:Node=(state.get_contact_collider_object(i) as Node) if solo_ceramic_contacts else null
  # Native shape-specific contact. A pane and its stiles share a collider;
  # a rim contact must neither fracture the glass nor suppress a genuine
  # pane contact in this same manifold. The receiver deduplicates fracture.
  if solo_ceramic_contacts and not freeze and Vector2(before.x,before.z).length_squared()>1.21:
   var glass:=receiver
   if is_instance_valid(glass) and glass.is_in_group(&"orom_solo_window"):
    var n:=state.get_contact_local_normal(i).normalized()
    var relative:=before-state.get_contact_collider_velocity_at_position(i)
    var idx:=state.get_contact_collider_shape(i)
    if n.is_finite() and absf(n.y)<.65 and -relative.dot(n)>1.05 and glass.is_pane_shape(idx):
     glass.call_deferred(&"contact",&"car",idx)
  var reviewed:=solo_ceramic_contacts and is_instance_valid(receiver) and receiver.has_meta(ImpactCatalog.COMPOUND)
  var repeated := false
  if not reviewed:
   var previous:=int(_impact_ticks.get(id,-1000))
   _impact_ticks[id]=_audio_tick
   repeated = _audio_tick-previous<=12
   if repeated and not show_contact_paint:continue
  var up:=state.get_contact_local_normal(i)
  if not up.is_finite() or up.is_zero_approx():continue
  up=up.normalized()
  # Regular wheel support is ray-based; ignore touching a flat floor except
  # for a genuine drop/roll hit by the hull.
  if absf(up.y)>.68 and before.y> -2.25:continue
  var other:=state.get_contact_collider_velocity_at_position(i)
  var at:=state.get_contact_local_velocity_at_position(i)
  var approach:=maxf(absf((before-other).dot(up)),absf((at-other).dot(up)))
  var change:=state.get_contact_impulse(i).length()/maxf(1.,mass)
  if not is_finite(change) or not is_finite(approach):continue
  if approach<.68 and change<.72:continue
  var strength:=maxf(approach*.7,change)
  # Same existing native contact and dedup, without an extra scan or solver change.
  # A resting/slow overlap never breaks scenery. Leave callbacks until after the step.
  if not repeated and solo_ceramic_contacts and not freeze and before.length_squared()>=1.0 and strength>=1.05:
   var object:=receiver
   if is_instance_valid(object) and object.is_in_group(&"orom_curated_breakable") and object.has_method(&"try_break_prop"):
    object.call_deferred(&"try_break_prop")
  # Marks require both approach and solver evidence on a vertical hull hit.
  # Resting contact, slope support, tire braking, and glancing placement
  # cannot manufacture panel damage. Reuse the reported contact, no query.
  if show_contact_paint and not freeze and absf(up.y)<=.35:
   var closing := -(before-other).dot(up)
   # Godot Physics can publish a fresh manifold one step before publishing
   # its accumulated impulses. Signed body response confirms that first hit.
   var response := maxf(change,(_audio_velocity-before).dot(up))
   var impulse_score := minf(closing,response*2.25)
   if closing>=1.6 and response>=.48 and impulse_score>=paint_score-.06 and is_finite(impulse_score):
    var pose := state.transform.affine_inverse()
    var side := pose.basis*up
    var hit := pose*state.get_contact_local_position(i)
    if hit.is_finite():
     var face := _paint_hull_face(hit,side,state.get_contact_local_shape(i))
     if face==paint_face and id==paint_collider:
      # A broad flat wall reports multiple corners; a pole remains a point.
      paint_point+=hit
      paint_count+=1
     elif impulse_score>paint_score:
      paint_face=face
      paint_collider=id
      paint_point=hit
      paint_count=1
     paint_score=maxf(paint_score,impulse_score)
  if repeated:continue
  if strength<.86 or strength<=float(_impact_event.get("speed",0.)):continue
  var hit_shape:=state.get_contact_collider_shape(i)
  if reviewed:
   # Same previously measured normal and speed, never another query or
   # impulse. Reject resting overlap and dedup a qualifying native shape,
   # not all glass/steel/wood sharing a body with a doorway floor or curb.
   if absf((before-other).dot(up))<.68:continue
   if _impact_shape_ticks==null:_impact_shape_ticks={}
   var stamps:Dictionary=_impact_shape_ticks.get(id,{})
   var last:=int(stamps.get(hit_shape,-1000))
   if last==-1000:
    if _impact_shape_count>=MAX_REVIEWED_CONTACTS:continue
    _impact_shape_count+=1
   stamps[hit_shape]=_audio_tick
   _impact_shape_ticks[id]=stamps
   if _audio_tick-last<=12:continue
  _impact_event={"id":id,"shape":hit_shape,"at":state.get_contact_local_position(i),"speed":minf(strength,15.)}
 if paint_face>=0:
  paint_point/=float(paint_count)
  var severity := clampf((paint_score-1.0)/8.5,.09,1.)
  if _paint_impacts.is_empty():
   _paint_impacts.resize(4)
  if severity>_paint_impacts[paint_face].w+.015:
   _paint_impacts[paint_face]=Vector4(paint_point.x,paint_point.y,paint_point.z,severity)
   _sync_contact_finish.call_deferred()

func paint_contact_marks()->PackedVector4Array:
 return _paint_impacts.duplicate()

func _sync_contact_finish()->void:
 if is_instance_valid(_visual_cache) and not _art.is_empty():
  _visual_cache.set_finish_impacts(_art,_paint_impacts)


func take_vehicle_audio_hit()->Dictionary:
 var event:=_impact_event
 _impact_event={}
 return event

func get_vehicle_audio_state()->Dictionary:
 var state:=get_telemetry()
 var grounded:=0
 var slip:=0.0
 for wheel:Dictionary in state.get("wheels",[]):
  if not wheel.grounded:continue
  grounded+=1
  slip=maxf(slip,absf(float(wheel.slip_ratio)))
 var rpm:float=float(_readback.engine_rpm) if _readback!=null else 0.
 return {"rpm":rpm,"engine":_readback!=null and _readback.engine_running,
  "load":float(_readback.audio_load) if _readback!=null else 0.,
  "overrun":float(_readback.audio_overrun) if _readback!=null else 0.,
  "gear":int(_readback.gear) if _readback!=null else 0,
  "speed":linear_velocity.slide(Vector3.UP).length(),"grounded":grounded,
  "slip":slip,"brake":float(_driver.y)}
