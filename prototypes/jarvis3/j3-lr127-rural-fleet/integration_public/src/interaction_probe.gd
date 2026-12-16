extends SceneTree
## Native 60 Hz fixture regression: detached external virtual seat, identity and fuel boundary.
const Adapter:=preload("stage_adapter.gd")
const Gate:=preload("seat_gate.gd")
const Vehicle:=preload("stage_vehicle.gd")
const Visual:=preload("stage_visual.gd")
const Condition:=preload("../../runtime/condition/vehicle_condition.gd")
var faults: Array[String]=[]
var rows: Array=[]
var cars: Array[RigidBody3D]=[]
var adapter:=Adapter.new()
var gate:=Gate.new()

func _initialize() -> void:
 call_deferred("_run")

func _check(ok: bool,which: String) -> void:
 if not ok:
  faults.append(which)

func _box(label: String,at: Vector3,size: Vector3,layer: int) -> StaticBody3D:
 var b:=StaticBody3D.new()
 var c:=CollisionShape3D.new()
 var shape:=BoxShape3D.new()
 shape.size=size
 c.shape=shape
 b.add_child(c)
 b.position=at
 b.name=label
 b.collision_layer=layer
 b.collision_mask=2
 root.add_child(b)
 return b

func _run() -> void:
 var r: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://data/detached_registry.json"))
 if not r is Dictionary or not r.get("instances") is Array or r.instances.size()!=24:
  push_error("fixture registry missing")
  quit(2)
  return
 rows=r.instances
 _box("DetachedSweepRoad",Vector3(0,-.4,0),Vector3(800,.8,460),1)
 var fake: Dictionary=rows[0].duplicate(true)
 fake.model_key=rows[1].model_key if rows[1].model_key!=fake.model_key else "vaz_2107"
 if fake.model_key == rows[0].model_key:
  fake.model_key="toyota_prado_120"
 _check(adapter.spawn(fake)==null,"false model identity accepted")
 fake=rows[0].duplicate(true)
 fake.fictional_plate=rows[1].fictional_plate
 _check(adapter.spawn(fake)==null,"plate remap accepted")
 fake=rows[0].duplicate(true)
 fake["assignment"]={"owner_id":"fabricated"}
 _check(adapter.spawn(fake)==null,"owner remap accepted")
 for i in rows.size():
  var b:=adapter.spawn(rows[i])
  if b==null:
   _check(false,"mount "+rows[i].instance_id)
   continue
  b.position=Vector3((float(i)-11.5)*11.0,adapter.spawn_height(b),0)
  root.add_child(b)
  cars.append(b)
  _check(adapter.spawn(rows[i])==null,"duplicate "+rows[i].instance_id)
 if cars.size()!=24:
  _final({})
  return
 # This disposable one-only, low-fuel vehicle uses the actual source Condition instance,
 # not the live registered roster, a stub store, an unpinned remap or an injected force.
 var low: Dictionary=rows[0].duplicate(true)
 low.instance_id="lr127_depletion_boundary_toy"
 var low_car:=Vehicle.new()
 var depletion_view: Dictionary={}
 var native_depletion: Dictionary={}
 _check(low_car.init_stage(low,Visual.new(),Condition.new(),2),"low fuel fixture binding")
 if not low_car.instance_id.is_empty():
  low_car.position=Vector3(180,low_car.get_spawn_origin_height_m(),0)
  root.add_child(low_car)
 for _i in 130:
  await physics_frame
 var admitted:=0
 var denied_busy:=0
 var scanned: Array[Dictionary]=[]
 for i in cars.size():
  var b:=cars[i]
  var result:=gate.enter(b)
  if result.ok:
   admitted+=1
   if gate.enter(cars[(i+1)%cars.size()]).code=="LOCAL_VIRTUAL_SEAT_ALREADY_HELD":
    denied_busy+=1
   _check(gate.exit(b).ok,"clear exit "+rows[i].instance_id)
  else:
   _check(false,"clear entry "+rows[i].instance_id+" "+result.code)
  scanned.append({"instance_id":rows[i].instance_id,"model_key":rows[i].model_key,"clearance":result,
   "wheel_support":adapter.observe(b).contact_count})
 var first:=cars[0]
 var seat: Vector3=first.seat_marker_local()
 var width: float=first.get_vehicle_spec().dims.x
 var blocker_pos:=first.to_global(Vector3(-width*.5-.77,0,seat.z))
 blocker_pos.y=.92
 var obstruction:=_box("DoorPathOnlyWitness",blocker_pos,Vector3(.20,1.80,.38),4)
 obstruction.collision_mask=0
 for _i in 3:
  await physics_frame
 var obstacle_entry:=gate.enter(first)
 _check(not obstacle_entry.ok and obstacle_entry.code in ["DOOR_APPROACH_OCCUPIED","DOOR_CORRIDOR_OBSTRUCTED","DOOR_ENDPOINT_OCCUPIED"],"obstruction must block clear entry")
 obstruction.queue_free()
 for _i in 3:
  await physics_frame
 _check(gate.enter(first).ok,"unmount obstruction restores only local virtual seat")
 adapter.set_control(first,.87,0,0,false,0)
 if not low_car.instance_id.is_empty():
  low_car.request_control(.86,0,0,false,0)
 var moving_exit: Dictionary={}
 var first_observed_proposal:=false
 for _i in 560:
  await physics_frame
  if moving_exit.is_empty() and absf(float(adapter.observe(first).forward_speed_m_s))>2:
   moving_exit=gate.exit(first)
   adapter.set_control(first,0,1,0,false,0)
  if is_instance_valid(low_car) and low_car.is_inside_tree():
   var o: Dictionary=low_car.observed()
   if o.fuel_ml>0 and absf(o.applied_total_wheel_nm)>1:
    first_observed_proposal=true
   if o.fuel_ml==0 and depletion_view.is_empty():
    depletion_view=o
    native_depletion=low_car.get_telemetry()
  if not moving_exit.is_empty() and not depletion_view.is_empty():
   break
 _check(moving_exit.get("code")=="NOT_GROUNDED_STATIONARY","moving car exit denied")
 var native_torques: Array=Array(native_depletion.get("wheel_torque_nm",PackedFloat64Array()))
 _check(first_observed_proposal and depletion_view.get("fuel_ml")==0 and 
   absf(float(depletion_view.get("proposed_total_wheel_nm",0)))>1 and depletion_view.get("applied_total_wheel_nm")==0 and 
   native_torques==[0.0,0.0,0.0,0.0],"same-sample depletion clears four wheel torques before chassis")
 _check(not adapter.set_control(first,NAN,0,0,false,0),"invalid control must park with zero drive")
 for _i in 230:
  await physics_frame
 var exit_end:=gate.exit(first)
 _check(exit_end.ok,"stopped car can release detached seat")
 _final({"native_space_class":str(first.get_world_3d().direct_space_state.get_class()),
  "actual_outside_door_capsule_seats":admitted,"busy_lease_negative_controls":denied_busy,
  "detached_seat_cases":scanned,"blocked_entry":obstacle_entry,"moving_exit":moving_exit,"exit_after_stop":exit_end,
  "same_sample_fuel_depletion":depletion_view,"actual_chassis_depletion_torques_nm":native_torques,
  "positive_drive_preceded_depletion":first_observed_proposal,"stock_actor_capsule_or_seat_authority":false})

func _final(extra: Dictionary) -> void:
 var result:={"schema":"orom.lr127.detached-seat-interaction/1","engine":Engine.get_version_info().string,
  "native_physics_hz":Engine.physics_ticks_per_second,"errors":faults}
 result.merge(extra)
 print("LR127_INTERACTION "+JSON.stringify(result))
 quit(0 if faults.is_empty() else 2)
