extends SceneTree
const Vehicle = preload("res://vehicle_observer.gd")
const Gate = preload("res://readiness_gate.gd")
const WARMUP := 170
const ENDCUT := 94
const COMMAND := [0,0,0,true]

var body: RigidBody3D
var floor := StaticBody3D.new()
var marker := Node3D.new()
var permit := RefCounted.new()
var writer := RefCounted.new()
var wrong_writer := RefCounted.new()
var previous_input: RefCounted
var previous_support: RefCounted
var gate: RefCounted
var epoch := 1
var samples: Array[Dictionary] = []
var exact := {}
var faults: Array[String] = []
var emitted := false

func _initialize() -> void:
 call_deferred("_build")

func _build() -> void:
 var node := CollisionShape3D.new()
 var shape := BoxShape3D.new()
 shape.size=Vector3(40,.8,40)
 node.shape=shape
 floor.add_child(node)
 floor.position=Vector3(0,-.4,0)
 floor.set_meta("j3_surface","asphalt")
 floor.collision_layer=1
 root.add_child(floor)
 marker.position=Vector3(4,.5,-2)
 root.add_child(marker)
 body=Vehicle.new()
 if not body.configure("farm_pickup"):
  push_error("unavailable exact vehicle")
  quit(3)
  return
 body.harness=self
 body.position=Vector3(0,.94,0)
 root.add_child(body)
 gate=Gate.new(body,floor,marker,permit,writer)
 physics_frame.connect(_frame_boundary)

func _frame_boundary() -> void:
 var next := int(body.calls)-WARMUP
 if next==41:
  floor.collision_layer=0
 elif next==44:
  floor.collision_layer=1

func _mutate_restore(tag: String) -> void:
 var start := marker.global_transform
 var noticed_a: bool=gate.record_local_mutation(permit)
 marker.position.x+=.25
 var actual := marker.global_transform.origin.distance_to(start.origin)
 var noticed_b: bool=gate.record_local_mutation(permit)
 marker.global_transform=start
 exact[tag]={"observed_midpoint_displacement_m":actual,"endpoints_equal":marker.global_transform==start,"both_writes_registered":noticed_a and noticed_b}

func _ground(subject: RigidBody3D,state: PhysicsDirectBodyState3D, frame: int) -> Array[Dictionary]:
 var answer: Array[Dictionary] = []
 for i in range(4):
  var mount: Vector3=state.transform*subject.wheel_stations[i]
  var ray := PhysicsRayQueryParameters3D.create(mount+Vector3.UP*.10,mount-Vector3.UP*.8,1,[subject.get_rid()])
  var hit := state.get_space_state().intersect_ray(ray)
  answer.append({"corner":i,"frame":frame,"epoch":epoch,"rid":hit.get("rid",RID()),
   "space":subject.get_world_3d().space,"point":hit.get("position",Vector3.ZERO),
   "model_load_n":subject.latest_wheels[i].get("load_n",0.0)})
 return answer

func _cut(state: PhysicsDirectBodyState3D, frame: int, observations: Array[Dictionary]) -> Dictionary:
 return {"frame":frame,"epoch":epoch,"speed":state.linear_velocity,"angular":state.angular_velocity,
   "chassis_contacts":state.get_contact_count(),"corners":observations}

func _append(stage: int,frame: int,result: Dictionary,observations: Array[Dictionary],state: PhysicsDirectBodyState3D) -> void:
 var support := 0
 var minimum := 100000.0
 for obs in observations:
  if obs.rid==floor.get_rid():
   support+=1
  minimum = minf(minimum,obs.model_load_n)
 samples.append({"stage":stage,"frame":frame,"status":result.status,"reason":result.reason,
   "clean":result.clean,"epoch":result.epoch,"authorized":result.future_stock_authorized,
   "toy_rid_hits":support,"min_modeled_n":roundi(minimum),"body_height_mm":roundi(state.transform.origin.y*1000.0),
   "speed_mm_s":roundi(state.linear_velocity.length()*1000.0),"angular_mrad_s":roundi(state.angular_velocity.length()*1000.0)})

func capture_current(subject: RigidBody3D,state: PhysicsDirectBodyState3D,calls: int) -> void:
 var stage := calls-WARMUP
 if stage<0 or emitted:
  return
 var frame := Engine.get_physics_frames()
 if stage==20:
  epoch=2
 var input_now := RefCounted.new()
 var proof := {"epoch":epoch,"frame":frame,"command":COMMAND.duplicate(true)}
 var open: Dictionary = gate.open_step(frame,1 if stage==78 else epoch,input_now,COMMAND,null if stage==37 else permit)
 var observations := _ground(subject,state,frame)
 if open.status!="OPEN":
  _append(stage,frame,open,observations,state)
  if stage not in [37,78]:
   faults.append("unexpected open rejection: "+str(stage)+":"+open.reason)
  return
 if stage==82:
  observations[2].frame=frame-1
 var fact := _cut(state,frame-1 if stage==70 else frame,observations)
 var ticket: RefCounted = gate.publish(wrong_writer if stage==66 else writer,fact)
 var carrier := ticket
 if stage==8:
  carrier=previous_support
 elif stage==12:
  carrier=RefCounted.new()
 var actual_input := previous_input if stage==16 else input_now
 if stage==20:
  proof.epoch=1
 if stage==62:
  proof.command[0]=1
 var condition := {}
 if stage==33:
  condition=gate.close_step()
 else:
  var provider:=Callable()
  if stage==4:
   provider=func(): _mutate_restore("within_callback")
  elif stage==74:
   provider=func():
    marker.position.x+=.125  # Controlled undeclared, non-restored pose. Not an arbitrary transient witness.
  elif stage==87:
   provider=func(): floor.collision_layer=0  # Surviving support change, deliberately not journaled.
  var peek: Dictionary = gate.consume(null if stage==24 else permit,actual_input,proof,carrier,provider)
  if stage==28:
   exact["before_late_mutation"]=peek.status
   _mutate_restore("after_preview_before_close")
  if stage==32:
   var duplicate: Dictionary=gate.consume(permit,input_now,proof,carrier)
   exact["duplicate_reason"]=duplicate.reason
   exact["duplicate_kept_count"]=duplicate.clean==peek.clean
  var final: Dictionary=gate.close_step(null if stage==91 else writer,func():
   var now := _ground(subject,state,frame)
   if stage==87:
    var n := 0
    for c in now:
     if c.rid==floor.get_rid():
      n+=1
    exact["surviving_unjournaled_final_hits"]=n
   return _cut(state,frame,now)
  )
  condition=final if peek.status=="PENDING_FINAL_SEAL" else peek
  if stage==87:
   floor.collision_layer=1
  if stage==74:
   marker.position.x-=.125  # Next step uses a newly acquired clean proof.
 previous_input=input_now
 previous_support=ticket
 _append(stage,frame,condition,observations,state)
 if stage>=ENDCUT:
  emitted=true
  call_deferred("_finish")

func _finish() -> void:
 var late: Dictionary=gate.consume(permit,RefCounted.new(),{},RefCounted.new())
 exact["outside_scope_reason"]=late.reason
 print("J3_READINESS_RECEIPT "+JSON.stringify({"scope":"registered toy only","engine":Engine.get_version_info().string,
  "authority":false,"contact_load_attribution":"model output only","samples":samples,"controls":exact,"faults":faults}))
 quit(0 if faults.is_empty() else 2)
