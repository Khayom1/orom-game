extends SceneTree
const Power = preload("res://runtime/powertrain/powertrain.gd")
const Demand = preload("res://runtime/powertrain/powertrain_input.gd")
const Condition = preload("res://runtime/condition/vehicle_condition.gd")
const Profile = preload("res://runtime/condition/trim_profiles.gd")
const Chassis = preload("res://runtime/chassis/chassis_catalog.gd")
const Audio = preload("res://audio_control.gd")
const HZ := 60
const STABLE_FRAMES := 240
const COUNT_FRAMES := 3600
const WHEEL_MPS := 20.0
const BURN_DEN := 90000000
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
 call_deferred("_run")

func _check(ok: bool, why: String) -> void:
 checks += 1
 if not ok and failures.size()<36:
  failures.append(why)

func _condition_row(i: int, mm: int, crank: RefCounted, firing: bool, pushed: bool) -> Dictionary:
 return {"frame":i,"distance_mm":mm,"ignition":firing,"powered":pushed,"hard_brake":false,
  "load_bp":roundi(10000.0*clampf(crank.engine_load,0.0,1.0)),"roughness_bp":0,
  "coolant_deci_c":900,"overrev":pushed and crank.limiter,"towed":false,
  "impact_id":0,"impact_delta_v_mm_s":0,"impact_zone":"none"}

func _scenario(model: String, trim: Dictionary, case: String, radius: float) -> Dictionary:
 var train := Power.new()
 var states := Condition.new()
 _check(train.configure(StringName(model)),model+" configure")
 train.reset(true)
 var id := "lr129-toy:"+model+":"+case
 _check(states.create_vehicle_for_trim(id,model,trim.trim_id).ok,model+" condition join")
 var drive := case!="idle"
 var coast := case=="coast"
 var boost := case=="loaded"
 var manual: bool = trim.gearbox=="manual"
 var f := Demand.new()
 f.delta_s = 1.0/HZ
 f.vehicle_speed_mps = WHEEL_MPS if drive else 0.0
 f.wheel_rad_s = f.vehicle_speed_mps/radius
 f.manual_gear = 4 if drive and manual else 0
 f.automatic_range = 1 if drive and not manual else 0
 f.service_brake = 0.0
 f.ignition_on = true
 f.crank_parasitic_nm = 0.0
 var start := states.project_vehicle(id)
 var next := start
 var pos := 0
 var start_pos := 0
 var load_sum := 0
 var crank_rpm_sum := 0
 var wheel_work_sum := 0
 var overrun_count := 0
 var powered_count := 0
 var nonpowered_running_ticks := 0
 var power_distance_mm := 0
 var distance_weighted_bp_mm := 0
 var motion_mm := 0
 var model_audio := {"rpm_bp":0,"load_bp":0,"overrun_bp":0,"four_stroke_event_rate_millihz":0}
 var last_control := {}
 var prior_control := {}
 var bad_drums := 0
 var steady_ticks := COUNT_FRAMES if not coast else 300
 for i in range(1,STABLE_FRAMES+steady_ticks+1):
  f.throttle = 0.0 if not drive else (.25 if not boost else .64)
  if coast and i>STABLE_FRAMES:
   f.throttle = 0.0
  f.clutch_engagement = minf(float(i-1)/30.0,1.0) if drive and manual else 0.0
  var output := train.tick(f)
  if not output.ok:
   bad_drums += 1
   continue
  var work_w := output.drive_torque_nm*f.wheel_rad_s
  var active: bool = output.engine_running and (i==1 or next.can_start)
  var powered := bool(active and f.throttle>0.05 and work_w>0.5)
  if drive:
   # 20m/s / 60 = 333⅓ mm each tick; distribute integer carry exactly.
   pos = i * 20000 / HZ
  var mm := pos-motion_mm
  motion_mm = pos
  var row := _condition_row(i,mm,output,active,powered)
  var r: Dictionary = states.tick_vehicle(id,row)
  if not r.ok:
   bad_drums += 1
   continue
  next = r.view
  if i==STABLE_FRAMES:
   start = next
   start_pos = pos
  if i>STABLE_FRAMES:
   var controls := Audio.route(output,trim,next)
   if not controls.ok:
    bad_drums += 1
   wheel_work_sum += roundi(work_w*1000.0)
   crank_rpm_sum += roundi(output.engine_rpm*1000.0)
   load_sum += row.load_bp
   powered_count += int(powered)
   nonpowered_running_ticks += int(active and not powered)
   if powered:
    power_distance_mm += mm
    distance_weighted_bp_mm += mm*(10000+int(row.load_bp)*24/100)
   overrun_count += int(output.engine_braking)
   for k in model_audio:
    model_audio[k] += controls[k]
   if i==STABLE_FRAMES+1:
    prior_control = controls
   last_control = controls
 _check(bad_drums==0,model+" "+case+" invalid native rows: "+str(bad_drums))
 if not drive:
  _check(pos==0 and powered_count==0 and overrun_count==0,model+" idle moved")
 elif not coast:
  _check(pos-start_pos==1200000 and powered_count==steady_ticks and wheel_work_sum>100000000,model+" positive equal drum")
 else:
  _check(overrun_count>210 and powered_count==0 and wheel_work_sum<0 and last_control.overrun_bp>0, model+" negative native overrun")
 var burned: int = (start.condition.fuel_ml-next.condition.fuel_ml)*BURN_DEN   + next.condition.fuel_remainder-start.condition.fuel_remainder
 for k in model_audio:
  model_audio[k] = model_audio[k]/steady_ticks
 return {"ticks":steady_ticks,"speed_mm_s":roundi(f.vehicle_speed_mps*1000.0),"distance_mm":pos-start_pos,
  "fuel_used_q90m_ml":burned,"fuel_denominator":BURN_DEN,"powered_ticks":powered_count,"engine_braking_ticks":overrun_count,
  "nonpowered_running_ticks":nonpowered_running_ticks,"powered_distance_mm":power_distance_mm,
  "distance_weighted_bp_mm":distance_weighted_bp_mm,
  "rpm_milli_mean":crank_rpm_sum/steady_ticks,"engine_load_bp_mean":load_sum/steady_ticks,
  "wheel_power_mw_mean":wheel_work_sum/steady_ticks,"audio_mean":model_audio,
  "audio_initial":prior_control,"audio_final":last_control,"ending_gear":train.snapshot().gear}

func _empty_controls(model: String, trim: Dictionary) -> Dictionary:
 var train := Power.new()
 var states := Condition.new()
 var id := "lr129-toy:"+model+":cut"
 _check(train.configure(StringName(model)) and states.create_vehicle_for_trim(id,model,trim.trim_id,1).ok,"cut setup")
 var f := Demand.new()
 f.delta_s = 1.0/HZ
 var muted := false
 var edge := {}
 var invalid := 0
 var tail_muted_ticks := 0
 for i in range(1,510):
  f.ignition_on = not muted
  var out := train.tick(f)
  var row := _condition_row(i,0,out,bool(out.engine_running and not muted),false)
  var step: Dictionary = states.tick_vehicle(id,row)
  if not step.ok:
   invalid += 1
   continue
  var audio := Audio.route(out,trim,step.view)
  if muted:
   tail_muted_ticks += int(audio.master_bp==0)
  if step.delta.fuel_burned_ml==1:
   var fake := trim.duplicate(true)
   fake.trim_id = "different_test_trim"
   var cross := Audio.route(out,fake,step.view)
   var valid_before: Dictionary = states.project_vehicle(id)
   valid_before.condition.fuel_ml = 1
   valid_before.audio_allowed = true
   valid_before.drive_permission = "drive"
   var og := out.audio_load
   out.audio_load = NAN
   var not_finite := Audio.route(out,trim,valid_before)
   out.audio_load = og
   var refused_fuel_type := trim.duplicate(true)
   refused_fuel_type.fuel_type = "diesel"
   var wrong_fuel := Audio.route(out,refused_fuel_type,valid_before)
   _check(not_finite.master_bp==0 and not_finite.reason=="bad_readback" and wrong_fuel.master_bp==0     and wrong_fuel.reason=="unsupported_engine",model+" non-finite, unconfirmed diesel reject")
   edge = {"tick":i,"raw_rpm_milli":roundi(out.engine_rpm*1000),"raw_rpm_bp":roundi(out.audio_rpm_norm*10000),
    "output":audio,"wrong_trim_output":cross,"bad_readback_output":not_finite,
    "unsupported_engine_output":wrong_fuel,"fuel_ml":step.view.condition.fuel_ml}
   muted = true
 _check(invalid==0 and not edge.is_empty() and edge.raw_rpm_milli>400000 and edge.output.master_bp==0    and edge.output.reason=="empty" and edge.wrong_trim_output.reason=="identity" and tail_muted_ticks>60,
   model+" cut or mismatch did not mute")
 return edge.merged({"tail_muted_ticks":tail_muted_ticks,"calibrated_recording":false})

func _run() -> void:
 var results := {}
 for model in Power.MODELS:
  var m := str(model)
  var p := Power.new()
  _check(p.configure(model),m+" exact solver")
  var spec: Dictionary = p.metadata()
  var c: Dictionary = Chassis.get_spec(m)
  var pack: Array = Profile.profile(m+"/"+spec.trim_id)
  _check(spec.trim_id==c.trim_id and spec.fuel_type=="petrol" and pack.size()==4,m+" exact fuel geometry join")
  var idle := _scenario(m,spec,"idle",c.radius)
  var cruise := _scenario(m,spec,"cruise",c.radius)
  var loaded := _scenario(m,spec,"loaded",c.radius)
  var coast := _scenario(m,spec,"coast",c.radius)
  var controls := _empty_controls(m,spec)
  _check(loaded.wheel_power_mw_mean>cruise.wheel_power_mw_mean and loaded.engine_load_bp_mean>cruise.engine_load_bp_mean     and loaded.audio_mean.load_bp>cruise.audio_mean.load_bp,m+" no positive load distinction")
  _check(loaded.fuel_used_q90m_ml>cruise.fuel_used_q90m_ml and coast.audio_mean.overrun_bp>cruise.audio_mean.overrun_bp,
    m+" fuel/overrun ordering")
  results[m]={"trim_id":spec.trim_id,"fuel_type":spec.fuel_type,"tank_ml":pack[0],
   "toy_moving_ml_km":pack[1],"toy_idle_ml_h":pack[2],"wheel_radius_um":roundi(c.radius*1e6),
   "cylinders":int(spec.cylinder_count),"scenarios":{"idle":idle,"cruise":cruise,"loaded":loaded,"coast":coast},
   "audio_controls":controls}
 if not failures.is_empty():
  for x in failures:
   push_error(x)
  quit(2)
  return
 var report := {"schema":"orom.j3.lr129.native-fuel-audio.v1","hz":HZ,"checks":checks,"models":results,
  "source_kind":"pinned native numerical powertrain and condition solver; virtual roller, no acoustic recording"}
 var file := FileAccess.open("res://native.json",FileAccess.WRITE)
 file.store_line(JSON.stringify(report))
 file.close()
 quit(0)
