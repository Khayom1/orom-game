extends RefCounted
## Standalone crank/gearbox. The caller owns wheel speed, brakes, traction and body motion.
const Frame = preload("powertrain_input.gd")
const Readback = preload("powertrain_output.gd")
const TO_RPM := 60.0 / TAU
const SUBSTEP_MAX := 1.0 / 480.0
const STOP_RPM := 24.0
const RPM_HARD := 14000.0
const MODELS := [&"opel_astra_g",&"toyota_corolla_s_2012",&"mercedes_s_class_1999",&"lada_niva_4x4",&"toyota_prado_120",
    &"vaz_2107",&"vaz_2110",&"vaz_2106",&"daewoo_nexia",&"bmw_m5_cs",&"porsche_911_gt3_rs",&"mercedes_c_class_w202",&"mercedes_sprinter",&"uaz_452",&"izh_2715"]

var _model_id: StringName = &""
var _spec: Dictionary = {}
static var _catalog: Dictionary = {}
var _omega := 0.0
var _gear := 0
var _range := 0
var _running := false
var _stalled := false
var _limiter := false
var _stall_clock := 0.0
var _shift_clock := 0.0
var _shift_goal := 0
var _cooldown := 0.0
var _last_pedal := 0.0
var _kickdown_window := 0.0
var _lockup := 0.0
var _engine_load := 0.0
var _audio_rpm := 0.0
var _audio_load := 0.0
var _audio_overrun := 0.0

func configure(model_id: StringName) -> bool:
    if model_id not in MODELS:
        return false
    if _catalog.is_empty():
        var path: String = get_script().resource_path.get_base_dir().path_join("powertrain_specs.json")
        var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
        if not raw is Dictionary or raw.get("schema") != "orom.lr127.powertrain/1" or not raw.get("models") is Dictionary:
            return false
        _catalog = raw.models
    var s = _catalog.get(str(model_id))
    if not s is Dictionary or not valid_spec(s):
        return false
    _model_id = model_id
    _spec = s.duplicate(true)
    reset(true)
    return true

func metadata() -> Dictionary:
    return _spec.duplicate(true)

func reset(start_running := true) -> void:
    _omega = float(_spec.get("idle_rpm",0.0))/TO_RPM if start_running else 0.0
    _gear = 0
    _range = 0
    _running = start_running and not _spec.is_empty()
    _stalled = false
    _limiter = false
    _stall_clock = 0.0
    _shift_clock = 0.0
    _shift_goal = 0
    _cooldown = 0.0
    _last_pedal = 0.0
    _kickdown_window = 0.0
    _lockup = 0.0
    _engine_load = 0.0
    _audio_rpm = 0.0
    _audio_load = 0.0
    _audio_overrun = 0.0

func valid_spec(s: Dictionary) -> bool:
    if s.get("gearbox") not in ["manual","automatic"] or s.get("drive_layout") not in ["FWD","RWD","AWD"]         or not s.get("gear_ratios") is Array or s.gear_ratios.size() < 4 or s.gear_ratios.size() > 8         or not s.get("net_torque_curve_nm") is Array or s.net_torque_curve_nm.size() < 5:
        return false
    for key in ["idle_rpm","stall_rpm","limiter_rpm","peak_torque_nm","peak_torque_rpm","power_kw",
            "power_rpm","inertia_kgm2","reverse_ratio","final_drive","transfer_high","efficiency","drag_idle_nm",
            "drag_slope","clutch_capacity_nm","clutch_damping","converter_stall_rpm","converter_ratio",
            "shift_duration_s","shift_dwell_s","lockup_min_gear","lockup_min_kmh"]:
        if not s.has(key) or not range_ok(s[key],0.001,20000.0):
            return false
    if s.stall_rpm >= s.idle_rpm or s.power_rpm >= s.limiter_rpm or s.efficiency > 1.0:
        return false
    var last := 30.0
    for gear in s.gear_ratios:
        if not range_ok(gear,0.1,last-0.001):
            return false
        last = float(gear)
    last = -1.0
    for pair in s.net_torque_curve_nm:
        if not pair is Array or pair.size()!=2 or not range_ok(pair[0],last+0.001,RPM_HARD)             or not range_ok(pair[1],0.0,s.peak_torque_nm+0.05):
            return false
        last = float(pair[0])
    return last >= s.limiter_rpm

func range_ok(value: Variant, lo: float, hi: float) -> bool:
    return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)>=lo and float(value)<=hi

func net_torque_at(rpm: float) -> float:
    ## Calibrated WOT net crank torque, not a measured dyno trace.
    if _spec.is_empty() or not is_finite(rpm):
        return 0.0
    var knots := _spec.net_torque_curve_nm as Array
    var p := knots[0] as Array
    if rpm <= p[0]:
        return float(p[1])
    for i in range(1,knots.size()):
        var q := knots[i] as Array
        if rpm <= q[0]:
            return minf(lerpf(float(p[1]),float(q[1]),(rpm-float(p[0]))/(float(q[0])-float(p[0]))),float(_spec.power_kw)*1000.0*TO_RPM/maxf(rpm,1.0))
        p = q
    return 0.0

func ratio_for(gear: int) -> float:
    if _spec.is_empty() or gear == 0 or gear < -1 or gear > _spec.gear_ratios.size():
        return 0.0
    var internal_ratio := -float(_spec.reverse_ratio) if gear == -1 else float(_spec.gear_ratios[gear-1])
    return internal_ratio * float(_spec.final_drive) * float(_spec.transfer_high)

func safe_direction(requested: int, f: Frame) -> bool:
    if requested == -1:
        return absf(f.vehicle_speed_mps) <= 0.65 and absf(f.wheel_rad_s) <= 3.2
    return f.vehicle_speed_mps >= -0.65 and f.wheel_rad_s >= -3.2

func select(f: Frame) -> StringName:
    if _spec.gearbox == "manual":
        if f.manual_gear == _gear:
            return &""
        if f.manual_gear == 0:
            _gear = 0
            return &""
        if f.clutch_engagement > 0.22:
            return &"open_clutch"
        if not safe_direction(f.manual_gear,f):
            return &"direction_interlock"
        if absf(f.wheel_rad_s*ratio_for(f.manual_gear))*TO_RPM > _spec.limiter_rpm+130.0:
            return &"downshift_overspeed"
        _gear = f.manual_gear
        return &""
    if f.automatic_range == _range:
        return &""
    if f.automatic_range != 0 and not safe_direction(f.automatic_range,f):
        return &"direction_interlock"
    if f.automatic_range == -1 and f.service_brake < 0.20:
        return &"reverse_requires_brake"
    _range = f.automatic_range
    _gear = _range
    _shift_goal = 0
    _shift_clock = 0.0
    _cooldown = 0.12
    _lockup = 0.0
    return &""

func shift_automatic(f: Frame, h: float) -> float:
    if _range != 1 or _gear <= 0:
        return 1.0
    _cooldown = maxf(0,_cooldown-h)
    _kickdown_window = maxf(0.0,_kickdown_window-h)
    var duration: float = _spec.shift_duration_s
    var red: float = _spec.limiter_rpm
    if _shift_goal == 0 and _cooldown <= 0.0:
        var speed_rpm := maxf(0,f.wheel_rad_s*ratio_for(_gear)*TO_RPM)
        var throttle := f.throttle
        var up_rpm := lerpf(float(_spec.power_rpm)*0.34,red-330.0,pow(throttle,1.35))
        var down_rpm := lerpf(float(_spec.idle_rpm)+310.0,float(_spec.power_rpm)*0.72,smoothstep(0.30,0.96,throttle))
        var max_gear: int = _spec.gear_ratios.size()
        var rpm := _omega*TO_RPM
        var quick_up := rpm > up_rpm and speed_rpm > up_rpm*0.70
        if (_gear < max_gear and (speed_rpm > up_rpm or quick_up)
                and f.wheel_rad_s*ratio_for(_gear+1)*TO_RPM > float(_spec.idle_rpm)+230.0):
            _shift_goal = _gear+1
        elif _gear > 1:
            var lower_rpm := f.wheel_rad_s*ratio_for(_gear-1)*TO_RPM
            var slow_down := speed_rpm < down_rpm and lower_rpm < up_rpm-610.0
            var kick_down: bool = _kickdown_window > 0.0 and rpm < float(_spec.power_rpm)*0.83
            if (slow_down or kick_down) and lower_rpm < red-420.0:
                _shift_goal = _gear-1
                _kickdown_window = 0.0
    if _shift_goal == 0:
        return 1.0
    _shift_clock = minf(duration,_shift_clock+h)
    var x := _shift_clock/duration
    if x >= 0.5:
        _gear = _shift_goal
    var factor := 0.23+0.77*smoothstep(0.0,0.5,absf(x-0.5))
    if _shift_clock >= duration:
        _shift_clock = 0.0
        _shift_goal = 0
        _cooldown = _spec.shift_dwell_s
    return factor

func snapshot(error: StringName = &"") -> Readback:
    var o := Readback.new()
    o.ok = error == &""
    o.error = error
    o.model_id = _model_id
    o.gearbox = StringName(_spec.get("gearbox",""))
    o.engine_rpm = _omega*TO_RPM
    o.gear = _gear
    o.range_selected = _range
    o.engine_running = _running
    o.stalled = _stalled
    o.limiter = _limiter
    o.shift_in_progress = _shift_goal != 0
    o.converter_lock = _lockup
    o.engine_load = _engine_load
    o.audio_rpm_norm = _audio_rpm
    o.audio_load = _audio_load
    o.audio_overrun = _audio_overrun
    return o

func tick(f: Frame) -> Readback:
    if _spec.is_empty():
        return snapshot(&"not_configured")
    if f == null:
        return snapshot(&"missing_input")
    if not range_ok(f.delta_s,0.00001,0.05) or not range_ok(f.throttle,0,1)         or not range_ok(f.service_brake,0,1) or not range_ok(f.clutch_engagement,0,1)         or not range_ok(f.wheel_rad_s,-350,350) or not range_ok(f.vehicle_speed_mps,-120,120)         or not range_ok(f.crank_parasitic_nm,0,280) or not range_ok(f.combustion_derate,0,1):
        return snapshot(&"invalid_sample")
    if (_spec.gearbox=="manual" and (f.manual_gear < -1 or f.manual_gear > _spec.gear_ratios.size()))         or (_spec.gearbox=="automatic" and (f.automatic_range < -1 or f.automatic_range > 1)):
        return snapshot(&"invalid_selector")
    var request_guard := select(f)
    if _range==1 and f.throttle>0.83 and _last_pedal<=0.83 and _gear>1:
        _kickdown_window=0.46
    _last_pedal=f.throttle
    var steps := ceili(f.delta_s/SUBSTEP_MAX)
    var h := f.delta_s/steps
    var sum_nm := 0.0
    var braking_samples := 0
    var crank_net := 0.0
    var shaft := 0.0
    var slip := 0.0
    var automatic: bool = _spec.gearbox == "automatic"
    var inertia: float = _spec.inertia_kgm2
    var limiter_rpm: float = _spec.limiter_rpm
    var idle: float = _spec.idle_rpm
    var peak: float = _spec.peak_torque_nm
    var shift_gain := 1.0
    var crank_reaction := 0.0
    var converter_factor := 1.0
    for _step in steps:
        if not f.ignition_on:
            _running = false
            _stalled = false
            _limiter = false
        var starter_safe := _gear == 0 or (not automatic and f.clutch_engagement <= 0.06)
        var cranking := (not _running and f.ignition_on and f.starter and starter_safe
            and absf(f.vehicle_speed_mps) < 1.5)
        if not _running and f.ignition_on and f.starter and not cranking and request_guard == &"":
            request_guard = &"starter_interlock"
        var rpm := _omega*TO_RPM
        var drag := (float(_spec.drag_idle_nm) + float(_spec.drag_slope)*rpm)*clampf(rpm/550.0,0.0,1.0)
        var available := 0.0
        if _running:
            if rpm >= limiter_rpm:
                _limiter = true
            elif rpm < limiter_rpm-190.0:
                _limiter = false
            if not _limiter:
                # Published WOT TORQUE is net of drag. At WOT this reduces
                # exactly to the calibrated map, before auxiliary demand.
                var idle_feed := clampf((idle-rpm)*0.24 + drag,0.0,peak*0.46)*(1.0-f.throttle)
                available = f.throttle*(net_torque_at(rpm)+drag)+idle_feed
        elif cranking:
            var no_load_starter_rpm := maxf(750.0,idle*0.94)
            available = (18.0+0.23*peak)*maxf(0.0,1.0-pow(rpm/no_load_starter_rpm,2.0))
        var crank := available*(f.combustion_derate if _running else 1.0)-drag-f.crank_parasitic_nm
        if automatic:
            shift_gain = shift_automatic(f,h)
        var ratio := ratio_for(_gear)
        shaft = f.wheel_rad_s*ratio
        slip = _omega-shaft
        var trial := maxf(0.0,_omega+crank*h/inertia)
        var reaction := 0.0
        var gearbox_torque := 0.0
        converter_factor = 1.0
        if ratio != 0.0:
            if automatic:
                var cruise: bool = _gear >= int(_spec.lockup_min_gear) and _shift_goal == 0                     and absf(f.vehicle_speed_mps)*3.6 >= _spec.lockup_min_kmh                     and (absf(slip)<132.0 or _lockup>0.10) and f.throttle < 0.72 and f.service_brake < 0.10
                _lockup = move_toward(_lockup,1.0 if cruise else 0.0,h*(4.2 if cruise else 8.5))
                var lock_fraction := _lockup*smoothstep(0.30,0.97,shift_gain)
                var slip_trial := trial-shaft
                var ref := float(_spec.converter_stall_rpm)/TO_RPM
                var flow := peak/maxf(ref*ref,1.0)
                var circuit_speed := 0.20*absf(slip_trial)+0.80*maxf(absf(trial),absf(shaft))
                var pump := signf(slip_trial)*minf(peak*1.32,flow*absf(slip_trial)*circuit_speed)*shift_gain
                if pump < 0.0:
                    pump *= 0.68
                # Torque multiplication at stall, fading with turbine/pump
                # speed ratio. Enforce passive pump power at positive speeds.
                var speed_ratio := clampf(shaft/maxf(trial,1.0),0.0,1.0)
                var factor := 1.0+(float(_spec.converter_ratio)-1.0)*pow(1.0-speed_ratio,1.65)
                if speed_ratio > 0.0:
                    factor = minf(factor,1.0/speed_ratio)
                var lock := elastic(trial,shaft,h,inertia,float(_spec.clutch_capacity_nm),float(_spec.clutch_damping))
                reaction = lerpf(pump,lock,lock_fraction)
                gearbox_torque = lerpf(pump*(factor if pump>0.0 else 1.0),lock,lock_fraction)
                if reaction > 0.001 and gearbox_torque > 0:
                    converter_factor = gearbox_torque/reaction
            else:
                var engagement := f.clutch_engagement
                reaction = elastic(trial,shaft,h,inertia,float(_spec.clutch_capacity_nm)*engagement*engagement,
                    float(_spec.clutch_damping)*engagement)
                gearbox_torque = reaction
        else:
            _lockup = 0.0
        _omega = clampf(trial-reaction*h/inertia,0.0,RPM_HARD/TO_RPM)
        if cranking and f.combustion_derate > 0.05 and _omega*TO_RPM >= maxf(420.0,float(_spec.stall_rpm)+80.0):
            _running = true
            _stalled = false
            _stall_clock = 0.0
        elif _running and _omega*TO_RPM < _spec.stall_rpm:
            _stall_clock += h
            if _stall_clock >= 0.066:
                _running = false
                _stalled = true
                _limiter = false
        else:
            _stall_clock = 0.0
        if not _running and ratio == 0.0 and not cranking and _omega*TO_RPM < STOP_RPM:
            _omega = 0.0
        var wheel_nm := gearbox_torque*ratio
        var wheel_work := wheel_nm*f.wheel_rad_s
        var overrun := wheel_work < -0.5 and f.throttle < 0.18
        # Loss reduces delivered power or increases crank load presented to rolling wheels.
        wheel_nm = wheel_nm*float(_spec.efficiency) if wheel_work >= 0.0 else wheel_nm/float(_spec.efficiency)
        sum_nm += wheel_nm*h
        braking_samples += int(overrun)
        var fired_load := clampf((maxf(reaction,0.0)+f.crank_parasitic_nm)/peak,0.0,1.0) if _running else 0.0
        _engine_load = lerpf(_engine_load,fired_load,1.0-exp(-h/0.078))
        _audio_load = lerpf(_audio_load,_engine_load if _running else 0.0,1.0-exp(-h/0.105))
        _audio_rpm = lerpf(_audio_rpm,clampf(_omega*TO_RPM/limiter_rpm,0.0,1.0),1.0-exp(-h/0.056))
        _audio_overrun = lerpf(_audio_overrun,clampf(-reaction/peak,0.0,1.0) if overrun else 0.0,1.0-exp(-h/0.116))
        crank_net = crank
        crank_reaction = reaction
    var result := snapshot()
    result.guard = request_guard
    result.drive_torque_nm = sum_nm/f.delta_s
    result.crank_torque_nm = crank_net
    result.coupling_torque_nm = crank_reaction
    result.converter_torque_ratio = converter_factor
    result.shaft_rpm = shaft*TO_RPM
    result.clutch_slip = slip
    result.engine_braking = braking_samples*2 >= steps
    return result

func elastic(trial: float, shaft: float, h: float, inertia: float, capacity: float, damping: float) -> float:
    # Exact first-order relative speed damping over the discrete substep,
    # saturated by clutch capacity. This cannot overshoot the target speed
    # in the unconstrained branch of the externally held speed step.
    var fraction := 1.0-exp(-damping*h/inertia)
    return clampf((trial-shaft)*inertia*fraction/h,-capacity,capacity)
