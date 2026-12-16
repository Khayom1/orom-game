extends RefCounted
## Detached toy measurements, no actor, route, motion or disposition authority.
const SUPPORT_LAYER := 1
const OBSTACLE_LAYER := 2
const GLOBAL_QUERY_CAP := 48
const SUPPORT_CAP := 24
const SEGMENT_CAP := 8
const CONTEXT_ORIGIN_DRIFT_M := .055
const SUPPORT_HEIGHT_DRIFT_M := .055
const TOY_DISTANCE_CAP_M := 9.0
const SWEEP_HEIGHT_M := 1.58
const SWEEP_RADIUS_M := .30
const RAISED_CENTER_M := .90

var _floor: RID
var _body: CharacterBody3D
var _world: World3D
var _tree: SceneTree
var _initial_body := Transform3D.IDENTITY
var _shape := CapsuleShape3D.new()
var _frame := -1
var _fixture_signal_frame := -1
var _used := 0
var _local_cap := 48
var _split := {}
var _issued := 0

func _init(floor: StaticBody3D, body: CharacterBody3D) -> void:
 _floor=floor.get_rid()
 _body=body
 _world=body.get_world_3d()
 _tree=body.get_tree()
 _initial_body=body.global_transform
 _shape.height=SWEEP_HEIGHT_M
 _shape.radius=SWEEP_RADIUS_M

func _start(cap: int) -> void:
 var f:=Engine.get_physics_frames()
 if f!=_frame:
  _frame=f
  _used=0
 _issued=0
 _split={"support":0,"origin_overlap":0,"raised":0,"body":0}
 _local_cap=cap

func mark_fixture_signal() -> void:
 # This connection belongs only to the new fixture.
 _fixture_signal_frame=Engine.get_physics_frames()

func _fresh() -> bool:
 return Engine.is_in_physics_frame() and Engine.get_physics_frames()==_frame and _fixture_signal_frame==_frame and is_instance_valid(_body)   and _body.is_inside_tree() and not _body.is_queued_for_deletion() and _body.get_tree()==_tree   and _body.get_world_3d()==_world and _body.global_transform==_initial_body   and PhysicsServer3D.body_get_space(_body.get_rid())==_world.space

func _charge(kind: String) -> bool:
 if not _fresh() or _issued>=_local_cap or _used>=GLOBAL_QUERY_CAP:
  return false
 _issued+=1
 _used+=1
 _split[kind]+=1
 return true

func _support(at: Vector3) -> Dictionary:
 if not _charge("support"):
  return {"hold":"BUDGET_OR_PHASE"}
 var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.55,at-Vector3.UP*.55,SUPPORT_LAYER,[_body.get_rid()])
 var hit:=_world.direct_space_state.intersect_ray(ray)
 if hit.is_empty():
  return {"hold":"NO_TOY_SUPPORT"}
 var hit_rid: RID=hit.rid
 if hit_rid!=_floor:
  return {"hold":"WRONG_SUPPORT_RID"}
 var point: Vector3=hit.position
 var normal: Vector3=hit.normal
 var drift:=absf(point.y-at.y)
 if not point.is_finite() or not normal.is_finite() or normal.y<.72 or drift>SUPPORT_HEIGHT_DRIFT_M:
  return {"hold":"TOY_SUPPORT_OUTSIDE_GRADE_OR_HEIGHT","height_error_mm":roundi(drift*1000.0),"normal_y":snappedf(normal.y,.0001)}
 return {"hold":"","height_error_mm":roundi(drift*1000.0),"normal_y":snappedf(normal.y,.0001)}

func _query(from: Vector3, center: float, motion: Vector3) -> PhysicsShapeQueryParameters3D:
 var q:=PhysicsShapeQueryParameters3D.new()
 q.shape=_shape
 q.transform=Transform3D(Basis.IDENTITY,from+Vector3.UP*center)
 q.motion=motion
 q.collision_mask=OBSTACLE_LAYER
 q.exclude=[_body.get_rid()]
 return q

func _tag(rid: RID) -> String:
 if not rid.is_valid():
  return "none"
 var id:=PhysicsServer3D.body_get_object_instance_id(rid)
 var obj:=instance_from_id(id)
 return str(obj.get_meta("fixture_kind","unknown")) if is_instance_valid(obj) and obj is Node else "unknown"

func _sweep(from: Vector3,to: Vector3) -> Dictionary:
 var answer:={}
 if not _charge("origin_overlap"):
  return {"hold":"BUDGET_OR_PHASE"}
 # Godot cast_motion ignores existing overlap. Guard the physical start pose
 # separately; this also distinguishes an initially occupied prefix.
 var origin:=_world.direct_space_state.intersect_shape(_query(from,SWEEP_HEIGHT_M/2.0,Vector3.ZERO),1)
 if not origin.is_empty():
  return {"hold":"ORIGIN_CAPSULE_OVERLAP","hit":_tag(origin[0].rid)}
 if not _charge("raised"):
  return {"hold":"BUDGET_OR_PHASE"}
 var cast:=_world.direct_space_state.cast_motion(_query(from,RAISED_CENTER_M,to-from))
 if cast.size()!=2 or not is_finite(cast[0]):
  return {"hold":"INVALID_RAISED_SWEEP"}
 answer["raised_safe_fraction"]=snappedf(cast[0],.0001)
 if cast[0]<.9999:
  answer["hold"]="RAISED_CAPSULE_BLOCKED"
  return answer
 answer.merge(_body_motion(from,to),true)
 return answer

func _body_motion(from: Vector3,to: Vector3) -> Dictionary:
 if not _charge("body"):
  return {"hold":"BUDGET_OR_PHASE"}
 # In this toy the full body obstruction query excludes the separately
 # validated slab. No floor slide, movement, actor or production resolver.
 var p:=PhysicsTestMotionParameters3D.new()
 p.from=Transform3D(Basis.IDENTITY,from)
 p.motion=to-from
 p.margin=.001
 p.max_collisions=1
 var r:=PhysicsTestMotionResult3D.new()
 if not PhysicsServer3D.body_test_motion(_body.get_rid(),p,r):
  return {"hold":"","full_safe_fraction":1.0}
 if r.get_collision_count()<1:
  return {"hold":"BODY_COLLISION_WITHOUT_WITNESS"}
 return {"hold":"FULL_BODY_BLOCKED","hit":_tag(r.get_collider_rid()),
  "full_safe_fraction":snappedf(r.get_collision_safe_fraction(),.0001),
  "impact_y_mm":roundi(r.get_collision_point(0).y*1000.0)}

func _record(origin_used: int,status: String, reason: String, extra := {}) -> Dictionary:
 return {"status":status,"reason":reason,"route_authorized":false,"actor_moved":_body.global_transform!=_initial_body,
  "suffix_certified":false,"frame":_frame,"queries":_split.duplicate(),"slice_queries":_issued,
  "frame_queries_before":origin_used,"frame_queries_after":_used,"witness":extra}

func examine(nodes: Array, divisions: PackedInt32Array, nominated_origin: Vector3, cap: int, claims_suffix := false) -> Dictionary:
 _start(cap)
 var origin_used:=_used
 if cap<0 or cap>GLOBAL_QUERY_CAP:
  return _record(origin_used,"HOLD","INVALID_LOCAL_BUDGET")
 if not _fresh():
  return _record(origin_used,"HOLD","OUTSIDE_LOCAL_PHYSICS_PHASE")
 if claims_suffix:
  return _record(origin_used,"HOLD","UNSWEPT_SUFFIX_NOT_A_PREFIX")
 if not nominated_origin.is_finite() or nominated_origin.distance_to(_initial_body.origin)>CONTEXT_ORIGIN_DRIFT_M:
  return _record(origin_used,"HOLD","ORIGIN_HORIZON_EXCEEDED")
 if nodes.size()<2 or nodes.size()-1>SEGMENT_CAP or divisions.size()!=nodes.size()-1:
  return _record(origin_used,"HOLD","SEGMENT_HORIZON_EXCEEDED")
 if nodes[0]!=nominated_origin:
  return _record(origin_used,"HOLD","UNBOUND_START")
 var distance:=0.0
 var samples:=1
 for i in range(divisions.size()):
  if divisions[i]<1 or divisions[i]>SUPPORT_CAP or not nodes[i+1] is Vector3 or not nodes[i+1].is_finite():
   return _record(origin_used,"HOLD","SUPPORT_HORIZON_EXCEEDED")
  samples+=divisions[i]
  var length: float=nodes[i].distance_to(nodes[i+1])
  if length<=.001:
   return _record(origin_used,"HOLD","ZERO_SWEEP_SPAN")
  distance+=length
 if samples>SUPPORT_CAP:
  return _record(origin_used,"HOLD","SUPPORT_HORIZON_EXCEEDED")
 if distance>TOY_DISTANCE_CAP_M:
  return _record(origin_used,"HOLD","TOY_DISTANCE_HORIZON_EXCEEDED")
 var supports: Array[Dictionary]=[]
 for i in range(divisions.size()):
  for j in range(0 if i==0 else 1,divisions[i]+1):
   var hit:=_support(nodes[i].lerp(nodes[i+1],float(j)/divisions[i]))
   supports.append(hit)
   if not hit.hold.is_empty():
    return _record(origin_used,"HOLD",hit.hold,{"support_index":supports.size()-1,"sample":hit})
 var sweeps: Array[Dictionary]=[]
 for i in range(divisions.size()):
  var status := _sweep(nodes[i],nodes[i+1])
  sweeps.append(status)
  if not status.hold.is_empty():
   return _record(origin_used,"HOLD",status.hold,{"segment":i,"support_hits":supports.size(),"sweeps":sweeps})
 if not _fresh():
  return _record(origin_used,"HOLD","TERMINAL_CONTEXT_CHANGED")
 return _record(origin_used,"PREFIX_GEOMETRY_MEASURED_ONLY","PARTIAL_LOCAL_OBSERVATION",
  {"support_hits":supports.size(),"sweeps":sweeps,"path_length_mm":roundi(distance*1000.0)})

func segment_counterexample(from: Vector3,to: Vector3) -> Dictionary:
 _start(GLOBAL_QUERY_CAP)
 var begin:=_used
 if not _fresh() or not from.is_finite() or not to.is_finite() or from.distance_to(to)>TOY_DISTANCE_CAP_M:
  return _record(begin,"HOLD","BAD_DIAGNOSTIC_CONTEXT")
 var measured:=_sweep(from,to)
 return _record(begin,"SEGMENT_COUNTEREXAMPLE_ONLY",measured.hold if not measured.hold.is_empty() else "NO_OBSTACLE_OBSERVED",measured)


func body_only_counterexample(from: Vector3,to: Vector3) -> Dictionary:
 _start(GLOBAL_QUERY_CAP)
 var begin:=_used
 if not _fresh() or not from.is_finite() or not to.is_finite() or from.distance_to(to)>TOY_DISTANCE_CAP_M:
  return _record(begin,"HOLD","BAD_DIAGNOSTIC_CONTEXT")
 var m:=_body_motion(from,to)
 return _record(begin,"BODY_COUNTEREXAMPLE_ONLY",m.hold if not m.hold.is_empty() else "NO_OBSTACLE_OBSERVED",m)
