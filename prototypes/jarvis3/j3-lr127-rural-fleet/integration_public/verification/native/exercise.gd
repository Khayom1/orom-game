extends SceneTree
const PREFIX := "LR127_NATIVE "
const LIMIT := 64
const BATCH := 2
var mode := ""
var conf := {}
var bodies: Array[RigidBody3D] = []
var instances: Array = []
var states: Array[Dictionary] = []
var adapter: RefCounted
var faults: Array[String] = []
var rate := 60
var first_positions: Array[Vector3] = []
var brake_positions: Array[Vector3] = []
var reverse_positions: Array[Vector3] = []
var mount_times: Array[int] = []
var simulated_frames := 0
var setup_wall_us := 0
var signal_intervals: Array[int] = []

func _initialize() -> void:
 call_deferred("_run")

func _check(test: bool, why: String) -> void:
 if not test:
  faults.append(why)

func _box() -> void:
 var b:=StaticBody3D.new()
 var n:=CollisionShape3D.new()
 var shape:=BoxShape3D.new()
 shape.size=Vector3(1400,.8,650)
 n.shape=shape
 b.add_child(n)
 b.position.y=-.4
 b.collision_layer=1
 b.collision_mask=2
 b.set_meta("j3_surface","asphalt")
 root.add_child(b)

func _run() -> void:
 var args:=OS.get_cmdline_user_args()
 mode=args[0] if args.size()==1 else ""
 if mode not in ["solo","eager","bounded"]:
  quit(2)
  return
 var x: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://verification-config.json"))
 if not x is Dictionary or not x.get("instances") is Array or x.instances.size()<21 or x.instances.size()>LIMIT:
  push_error("bad local configuration")
  quit(2)
  return
 conf=x
 rate=Engine.physics_ticks_per_second
 instances=conf.instances
 var setup_begin:=Time.get_ticks_usec()
 var script: Resource=load(conf.adapter)
 if not script is Script:
  push_error("missing reviewed native adapter")
  quit(2)
  return
 adapter=script.new()
 if not adapter.has_method("spawn") or not adapter.has_method("set_control") or not adapter.has_method("observe"):
  push_error("adapter methods")
  quit(2)
  return
 _box()
 setup_wall_us=Time.get_ticks_usec()-setup_begin
 for _i in range(4):
  await physics_frame
 if mode!="solo":
  var count := BATCH if mode=="bounded" else instances.size()
  var j:=0
  var last_wall:=Time.get_ticks_usec()
  while j<instances.size():
   await physics_frame
   var t:=Time.get_ticks_usec()
   signal_intervals.append(t-last_wall)
   last_wall=t
   var stop:=mini(j+count,instances.size())
   while j<stop:
    _spawn_one(j)
    j+=1
   mount_times.append(Time.get_ticks_usec()-t)
  await physics_frame
  signal_intervals.append(Time.get_ticks_usec()-last_wall)
  var drive := {}
  if bodies.size()==instances.size():
   _controls(0.0,0.0,0.0,true)
   await _wait(rate*3,false)
   var active_start:=Time.get_ticks_usec()
   _controls(.87,0.0,0.0,false)
   var moved:=PackedByteArray()
   moved.resize(bodies.size())
   var first_tick:=0
   var all_tick:=0
   var first_wall_us:=0
   for tick in range(1,2*rate+1):
    await physics_frame
    for i in range(bodies.size()):
     if moved[i]==0 and float(_observed(i).forward_speed_m_s)>.4:
      moved[i]=1
      if first_tick==0:
       first_tick=tick
       first_wall_us=Time.get_ticks_usec()-active_start
    if moved.count(1)==bodies.size():
     all_tick=tick
     break
   drive={"first_above_point4_sim_tick":first_tick,"all_above_point4_sim_tick":all_tick,
    "first_drive_host_wall_us":first_wall_us,"all_drive_host_wall_us":Time.get_ticks_usec()-active_start,
    "actual_moving_bodies":moved.count(1),"explicit_separate_settle_ticks":rate*3}
  _emit({"bodies_created":bodies.size(),"batches":mount_times.size(),"max_per_batch":count,
   "per_batch_wall_us":mount_times,"peak_batch_wall_us":mount_times.max() if not mount_times.is_empty() else -1,
   "sum_mount_wall_us":_sum(mount_times),"adapter_floor_setup_wall_us":setup_wall_us,
   "main_thread_physics_signal_gaps_us":signal_intervals,"highest_main_thread_tick_wall_us":signal_intervals.max(),
   "first_active_drive":drive,
   "timing_scope":"fresh Linux headless process, imported cache when candidate; spawn/attach callbacks and physics-signal wall gaps on fixed simulated steps; no render FPS"})
  return
 for j in range(instances.size()):
  _spawn_one(j)
 if bodies.size()!=instances.size():
  _emit({"bodies_created":bodies.size(),"handles":[]})
  return
 # Use actual native controls from parked rest, not written velocities.
 _controls(0.0,0.0,0.0,true)
 await _wait(rate*3,false)
 for i in range(bodies.size()):
  var o: Dictionary=_observed(i)
  first_positions.append(bodies[i].global_position)
  states.append({"id":instances[i].instance_id,"model_key":instances[i].model_key,
   "start_speed_m_s":_rounded(float(o.forward_speed_m_s)),"start_contacts":o.contact_count,
   "max_forward_speed_m_s":0.0,"max_rpm":0.0,"max_gear":0,
   "witnessed_nonzero_spin":false})
 _controls(.87,0.0,0.0,false)
 await _wait(rate*4,true)
 for i in range(bodies.size()):
  var o: Dictionary=_observed(i)
  var st:=states[i]
  st["brake_entry_speed_m_s"]=_rounded(float(o.forward_speed_m_s))
  brake_positions.append(bodies[i].global_position)
  st["forward_launch_displacement_m"]=_rounded(first_positions[i].z-bodies[i].global_position.z)
 _controls(0.0,1.0,0.0,false)
 await _wait(rate*4,false)
 for i in range(bodies.size()):
  var o: Dictionary=_observed(i)
  states[i]["end_brake_speed_m_s"]=_rounded(float(o.forward_speed_m_s))
  states[i]["braking_displacement_m"]=_rounded(brake_positions[i].z-bodies[i].global_position.z)
  reverse_positions.append(bodies[i].global_position)
 _controls(-.72,0.0,0.0,false)
 await _wait(rate*3,false)
 for i in range(bodies.size()):
  var o: Dictionary=_observed(i)
  var st:=states[i]
  st["reverse_speed_m_s"]=_rounded(float(o.forward_speed_m_s))
  st["reverse_displacement_m"]=_rounded(bodies[i].global_position.z-reverse_positions[i].z)
  st["reverse_gear"]=o.gear
  st["terminal_contact_count"]=o.contact_count
  st["terminal_engine_load"]=o.engine_load
  st["terminal_fuel_ml"]=o.fuel_ml
  if conf.scope=="detached_isolated_candidate":
   st["terminal_trim"]=o.get("trim_id","")
   st["terminal_condition_revision"]=o.get("condition_revision",0)
   st["hold"]=o.get("hold","")
   _check(st.terminal_condition_revision>0 and not st.terminal_trim.is_empty() and st.hold=="","condition/trim linkage "+st.id)
  st["terminal_condition_factors"]=o.condition_factors
  _check(float(st.start_speed_m_s)<.25 and float(st.start_speed_m_s)>-.25 and st.start_contacts>=3,"unsettled "+st.id)
  _check(st.brake_entry_speed_m_s>4 and st.forward_launch_displacement_m>6,"no actual forward drive "+st.id)
  _check(absf(float(st.end_brake_speed_m_s))<1.1 and st.braking_displacement_m>=0,"no actual brake "+st.id)
  _check(st.reverse_speed_m_s<-.85 and st.reverse_displacement_m>1.0 and st.reverse_gear<0,"no actual reverse "+st.id)
  _check(st.max_rpm>950 and st.max_gear>=1 and st.witnessed_nonzero_spin,"no native drivetrain observation "+st.id)
 _emit({"bodies_created":bodies.size(),"handles":states,"elapsed_simulated_ticks":simulated_frames,
  "distinct_body_handles":_distinct(),"oracle":"broad isolated motion, not production trim calibration, input latency, or stock/device evidence"})

func _sum(values: Array[int]) -> int:
 var result := 0
 for v in values:
  result+=v
 return result

func _spawn_one(i: int) -> void:
 var b: RigidBody3D=adapter.spawn(instances[i].duplicate(true))
 if b==null or b.is_inside_tree():
  faults.append("adapter spawn "+str(instances[i].instance_id))
  return
 var y:=.98
 if adapter.has_method("spawn_height"):
  y=float(adapter.spawn_height(b))
 elif b.has_method("get_spawn_origin_height_m"):
  y=float(b.get_spawn_origin_height_m())
 if not is_finite(y) or y<.25 or y>3.0:
  faults.append("fixture spawn height "+str(instances[i].instance_id))
  b.free()
  return
 b.position=Vector3((i-float(instances.size()-1)*.5)*12.0,y,0.0)
 root.add_child(b)
 bodies.append(b)

func _controls(throttle: float,brake: float,steer: float,park: bool) -> void:
 for b in bodies:
  if adapter.set_control(b,throttle,brake,steer,park,0.0)!=true:
   if "invalid native adapter control" not in faults:
    faults.append("invalid native adapter control")

func _wait(n: int, monitor: bool) -> void:
 for _i in range(n):
  await physics_frame
  simulated_frames+=1
  if monitor and _i%4==0:
   for i in range(bodies.size()):
    var o:=_observed(i)
    var st:=states[i]
    st["max_forward_speed_m_s"]=_rounded(maxf(float(st.max_forward_speed_m_s),float(o.forward_speed_m_s)))
    st["max_rpm"]=_rounded(maxf(float(st.max_rpm),float(o.engine_rpm)))
    st["max_gear"]=maxi(int(st.max_gear),int(o.gear))
    for spin in o.wheel_spin_rad_s:
     if absf(float(spin))>3.0:
      st["witnessed_nonzero_spin"]=true

func _rounded(v: float) -> float:
 return snappedf(v,.0001)

func _num(v: Variant) -> bool:
 return typeof(v) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(v))

func _observed(i: int) -> Dictionary:
 var k: Variant=adapter.observe(bodies[i])
 var fail={"forward_speed_m_s":0.0,"engine_rpm":0.0,"gear":0,"contact_count":0,
  "engine_load":null,"wheel_spin_rad_s":[0,0,0,0],"condition_factors":{},"fuel_ml":null}
 if not k is Dictionary or not _num(k.get("forward_speed_m_s")) or not _num(k.get("engine_rpm"))    or typeof(k.get("contact_count"))!=TYPE_INT or typeof(k.get("gear"))!=TYPE_INT    or not k.get("wheel_spin_rad_s") is Array or k.wheel_spin_rad_s.size()!=4    or not k.get("condition_factors") is Dictionary:
  if "native telemetry shape" not in faults:
   faults.append("native telemetry shape")
  return fail
 for w in k.wheel_spin_rad_s:
  if not _num(w):
   if "native wheel telemetry" not in faults:
    faults.append("native wheel telemetry")
   return fail
 if conf.scope=="detached_isolated_candidate":
  if not _num(k.get("engine_load")) or not 0<=k.engine_load or k.engine_load>1 or not _num(k.get("fuel_ml")) or k.fuel_ml<0 or k.condition_factors.is_empty():
   if "candidate missing real engine load, fuel or condition" not in faults:
    faults.append("candidate missing real engine load, fuel or condition")
  for factor in k.condition_factors.values():
   if not _num(factor) or factor<0 or factor>1:
    if "candidate condition range" not in faults:
     faults.append("candidate condition range")
 return k

func _distinct() -> int:
 var seen: Dictionary={}
 for b in bodies:
  seen[b.get_rid()]=true
 return seen.size()

func _emit(extra: Dictionary) -> void:
 var result={"scope":conf.scope,"mode":mode,"engine":Engine.get_version_info().string,
  "physics_hz":rate,"cases":instances.size(),"errors":faults,"stock_device_or_reference_trim_claim":false,
  "native_space_class":str(bodies[0].get_world_3d().direct_space_state.get_class()) if not bodies.is_empty() else ""}
 result.merge(extra)
 print(PREFIX+JSON.stringify(result))
 quit(0 if faults.is_empty() else 2)
