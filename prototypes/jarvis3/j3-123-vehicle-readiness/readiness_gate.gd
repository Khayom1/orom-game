extends RefCounted
## Local synthetic proof state only. Object identities are not credentials.
const REQUIRED_CLEAN := 3
const MAX_SPEED_M_S := .12
const MAX_ANGULAR_RAD_S := .12

var _support_rid: RID
var _space_rid: RID
var _body_rid: RID
var _body_id: int
var _marker: Node3D
var _body: RigidBody3D
var _floor: StaticBody3D
var _permit: RefCounted
var _writer: RefCounted
var _frame := -1
var _epoch := -1
var _opened := false
var _consumed := false
var _preview_good := false
var _last_valid_frame := -1
var _clean := 0
var _revision := 0
var _entry_revision := 0
var _marker_at_entry := Transform3D.IDENTITY
var _published: RefCounted
var _facts := {}
var _required_input: RefCounted
var _input_wire := {}

func _init(body: RigidBody3D, floor: StaticBody3D, marker: Node3D, permit: RefCounted, writer: RefCounted) -> void:
 _body=body
 _floor=floor
 _support_rid=floor.get_rid()
 _space_rid=floor.get_world_3d().space
 _body_rid=body.get_rid()
 _body_id=body.get_instance_id()
 _marker=marker
 _permit=permit
 _writer=writer

func _held(reason: String, reset := true) -> Dictionary:
 if reset:
  _clean=0
  _last_valid_frame=-1
 return {"status":"HOLD","reason":reason,"future_stock_authorized":false,"clean":_clean,"frame":_frame,"epoch":_epoch}

func _live() -> bool:
 return _opened and Engine.is_in_physics_frame() and Engine.get_physics_frames()==_frame

func _live_registration() -> bool:
 if not is_instance_valid(_marker) or not is_instance_valid(_body) or not is_instance_valid(_floor):
  return false
 if not _marker.is_inside_tree() or not _body.is_inside_tree() or not _floor.is_inside_tree():
  return false
 if _marker.is_queued_for_deletion() or _body.is_queued_for_deletion() or _floor.is_queued_for_deletion():
  return false
 return _marker.get_world_3d().space==_space_rid and _body.get_rid()==_body_rid and _floor.get_rid()==_support_rid and PhysicsServer3D.body_get_space(_body_rid)==_space_rid and PhysicsServer3D.body_get_object_instance_id(_body_rid)==_body_id and PhysicsServer3D.body_get_space(_support_rid)==_space_rid and PhysicsServer3D.body_get_object_instance_id(_support_rid)==_floor.get_instance_id()

func _parked_command(command: Variant) -> bool:
 return command is Array and command.size()==4 and typeof(command[0])==TYPE_INT and command[0]==0 \
   and typeof(command[1])==TYPE_INT and command[1]==0 and typeof(command[2])==TYPE_INT and command[2]==0 \
   and typeof(command[3])==TYPE_BOOL and command[3]

func _input_current(wire: Dictionary) -> bool:
 return wire.size()==3 and typeof(wire.get("frame"))==TYPE_INT and wire.frame==_frame \
   and typeof(wire.get("epoch"))==TYPE_INT and wire.epoch==_epoch and _parked_command(wire.get("command")) \
   and wire==_input_wire

func open_step(frame: int, epoch: int, input_ticket: RefCounted, command: Array, permit: RefCounted) -> Dictionary:
 if _opened:
  _revision+=1
  return _held("REENTRANT_OPEN")
 if not Engine.is_in_physics_frame() or frame!=Engine.get_physics_frames() or frame<=_frame:
  return _held("STALE_FIXTURE_FRAME")
 if permit==null or permit!=_permit:
  return _held("NO_SYNTHETIC_PERMIT")
 if epoch<1 or (_epoch>=0 and epoch not in [_epoch,_epoch+1]):
  return _held("INVALID_LOCAL_EPOCH")
 if not _live_registration():
  return _held("NO_LOCAL_REGISTRATION")
 if input_ticket==null or not _parked_command(command):
  return _held("INVALID_PARKED_TRAINING_COMMAND")
 if epoch!=_epoch or (_frame>=0 and frame!=_frame+1):
  _clean=0
  _last_valid_frame=-1
 _frame=frame
 _epoch=epoch
 _required_input=input_ticket
 _input_wire={"epoch":epoch,"frame":frame,"command":command.duplicate(true)}
 _entry_revision=_revision
 _marker_at_entry=_marker.global_transform
 _published=null
 _facts.clear()
 _consumed=false
 _preview_good=false
 _opened=true
 return {"status":"OPEN"}

func record_local_mutation(permit: RefCounted) -> bool:
 if not _live() or permit==null or permit!=_permit:
  return false
 _revision+=1
 _clean=0
 _last_valid_frame=-1
 return true

func publish(writer: RefCounted, facts: Dictionary) -> RefCounted:
 if not _live() or writer==null or writer!=_writer or _published!=null:
  return null
 if facts.get("frame")!=_frame or facts.get("epoch")!=_epoch:
  return null
 _published=RefCounted.new()
 _facts=facts.duplicate(true)
 return _published

func _tainted() -> bool:
 return _revision!=_entry_revision or not _live_registration() or _marker.global_transform!=_marker_at_entry

func _support_current(facts: Dictionary) -> bool:
 if not (facts.get("speed") is Vector3 and facts.get("angular") is Vector3    and facts.speed.is_finite() and facts.angular.is_finite()    and facts.speed.length()<=MAX_SPEED_M_S and facts.angular.length()<=MAX_ANGULAR_RAD_S    and facts.get("chassis_contacts")==0):
  return false
 var corners: Variant=facts.get("corners")
 if not corners is Array or corners.size()!=4:
  return false
 for i in range(4):
  var p: Variant=corners[i]
  if not p is Dictionary or p.get("corner")!=i or p.get("frame")!=_frame or p.get("epoch")!=_epoch:
   return false
  if p.get("rid")!=_support_rid or p.get("space")!=_space_rid or not p.get("point") is Vector3     or not p.point.is_finite() or typeof(p.get("model_load_n")) not in [TYPE_FLOAT,TYPE_INT]     or not is_finite(p.model_load_n) or p.model_load_n<=1.0:
   return false
 return true

func consume(permit: RefCounted, input_ticket: RefCounted, input_wire: Dictionary, ticket: RefCounted, provider := Callable()) -> Dictionary:
 if not _live():
  return _held("OUTSIDE_INSTRUMENTED_STEP")
 if _consumed:
  return _held("CONSUMED_FRAME",false)
 _consumed=true
 if permit==null or permit!=_permit:
  return _held("NO_SYNTHETIC_PERMIT")
 if input_ticket==null or input_ticket!=_required_input or not _input_current(input_wire):
  return _held("STALE_OR_MUTATED_INPUT")
 if ticket==null or ticket!=_published:
  return _held("STALE_OR_UNBOUND_PRODUCER")
 if _tainted():
  return _held("TAINTED_OBSERVATION")
 if not _support_current(_facts):
  return _held("SUPPORT_OR_STABILITY_HELD")
 if provider.is_valid():
  provider.call()
 if not _live() or _tainted():
  return _held("TAINTED_PROVIDER")
 _preview_good=true
 return {"status":"PENDING_FINAL_SEAL","future_stock_authorized":false,"clean":_clean}

func close_step(writer: RefCounted = null, final_read := Callable()) -> Dictionary:
 if not _opened:
  return _held("CLOSED_STEP",false)
 # Close is the sole commit path. A preview never gives an admission and
 # state changes between preview and close cannot promote the frame.
 if not _consumed:
  _opened=false
  return _held("UNCONSUMED_SAMPLE")
 if not _preview_good:
  _opened=false
  return _held("NO_LOCAL_PROOF")
 if not _live() or _tainted():
  _opened=false
  return _held("TAINT_AFTER_PREVIEW")
 if writer==null or writer!=_writer or not final_read.is_valid():
  _opened=false
  return _held("NO_FINAL_SUPPORT_WRITER")
 var latest: Variant=final_read.call()
 var final_unchanged := _live() and not _tainted()
 _opened=false
 if not final_unchanged:
  return _held("TAINT_AFTER_PREVIEW")
 if not latest is Dictionary or not _support_current(latest) or latest!=_facts:
  return _held("FINAL_SUPPORT_CUT_CHANGED")
 _clean = mini(REQUIRED_CLEAN,_clean+1) if _last_valid_frame==_frame-1 else 1
 _last_valid_frame=_frame
 return {"status":"SYNTHETIC_READY" if _clean==REQUIRED_CLEAN else "QUARANTINE",
  "reason":"LOCAL_ONLY_EXACT_CONSECUTIVE" if _clean==REQUIRED_CLEAN else "WAIT_FOR_CONSECUTIVE_CLEAR_SUPPORT",
  "future_stock_authorized":false,"clean":_clean,"frame":_frame,"epoch":_epoch}
