extends RefCounted
## Schedules only optional support telemetry reads on a toy that has permanent
## rigid-body collision support. No physics commands or Node dependencies.
const AUDITS_PER_TICK := 4
const ENTER_TICKS := 18
const MAX_PROOF_AGE := 26
const SPEED_M_S := 0.035
const ANGULAR_RAD_S := 0.04

var states: Array[Dictionary] = []
var cursor := 0
var previous_frame := -1

func _init(count: int) -> void:
 for _i in range(count):
  states.append({"streak":0,"support_frame":-1,"support_epoch":-1})

func _finite_tiny(v: Variant, threshold: float) -> bool:
 return typeof(v)==TYPE_VECTOR3 and v.is_finite() and v.length_squared()<=threshold*threshold

func candidate(f: Dictionary) -> bool:
 # Unknown is full, never deferred. Type-check Boolean fields rather than
 # coercing 0, null or a wrong-kind lease into a useful negative.
 for key in ["occupied","near","visible","unstable","pending","sleeping","falling","shape_ok","role_known","world_known"]:
  if typeof(f.get(key))!=TYPE_BOOL:
   return false
 if typeof(f.get("epoch"))!=TYPE_INT or f.epoch<0:
  return false
 return not (f.occupied or f.near or f.visible or f.unstable or f.pending or f.falling) and f.sleeping and f.shape_ok and f.role_known and f.world_known and _finite_tiny(f.get("v"),SPEED_M_S) and _finite_tiny(f.get("w"),ANGULAR_RAD_S)

func plan(frame: int, facts: Array[Dictionary]) -> Dictionary:
 var want_full := PackedByteArray()
 var audit := PackedByteArray()
 want_full.resize(states.size())
 audit.resize(states.size())
 # Frame discontinuity clears cached proofs; no stale lease can recover into
 # the reduced tier on this request, even on an apparently sleeping subject.
 if frame!=previous_frame+1 or facts.size()!=states.size():
  for i in range(states.size()):
   states[i]={"streak":0,"support_frame":-1,"support_epoch":-1}
  want_full.fill(1)
  previous_frame=frame
  return {"full":want_full,"audit":audit}
 previous_frame=frame
 for i in range(states.size()):
  var s := states[i]
  var f := facts[i]
  if not candidate(f):
   s.streak=0
   want_full[i]=1
   continue
  var lease_valid: bool = s.support_epoch==f.epoch and s.support_frame>=0 and frame-s.support_frame<=MAX_PROOF_AGE and s.support_frame<=frame
  s.streak=mini(ENTER_TICKS,s.streak+1) if lease_valid else 0
  if not lease_valid or s.streak<ENTER_TICKS:
   want_full[i]=1
 var issued := 0
 if not states.is_empty():
  var evaluated := 0
  while evaluated<states.size() and issued<AUDITS_PER_TICK:
   var i := cursor
   cursor=(cursor+1)%states.size()
   evaluated+=1
   if want_full[i]==0:
    audit[i]=1
    issued+=1
 return {"full":want_full,"audit":audit}

func note_support(index: int, frame: int, epoch: int, good: bool) -> void:
 if index<0 or index>=states.size() or frame!=previous_frame:
  return
 if good:
  states[index].support_frame=frame
  states[index].support_epoch=epoch
 else:
  states[index]={"streak":0,"support_frame":-1,"support_epoch":-1}
