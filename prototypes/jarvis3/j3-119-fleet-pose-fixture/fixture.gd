extends SceneTree
# This latch is an instrumented fixture phase only. It is not an authority
# receipt, security primitive, stock dispatcher, or proof of a J2 callback.
const RIGID := PhysicsServer3D.BODY_MODE_RIGID
const LEAF_MODE := PhysicsServer3D.BODY_MODE_KINEMATIC
const WORLD_TRANSFORM := PhysicsServer3D.BODY_STATE_TRANSFORM
const PIVOT := Vector3(1.25,0.5,-0.75)
const TURN := Basis(Vector3(0,0,-1),Vector3.UP,Vector3(1,0,0))
const OFFSET := Vector3(.25,0,0)
const TOY_LAYER := 8

class LateMarker extends Node:
 var runner: SceneTree
 func _physics_process(_dt: float) -> void:
  runner.node_phase()

var car := RigidBody3D.new()
var panel := Node3D.new()
var leaf := AnimatableBody3D.new()
var decoy := AnimatableBody3D.new()
var other := SubViewport.new()
var other_world := World3D.new()
var witness := LateMarker.new()
var box := CollisionShape3D.new()
var fixture_frame := -1
var late_at_frame := -1
var signal_open := false
var local_tick := 0
var results := {}
var failures: Array[String] = []
var settle := Transform3D.IDENTITY

func _initialize() -> void:
 call_deferred("_build")

func _build() -> void:
 var chassis_shape := CollisionShape3D.new()
 var hull := BoxShape3D.new()
 hull.size = Vector3(1.25,.625,1.5)
 chassis_shape.shape = hull
 car.add_child(chassis_shape)
 car.gravity_scale = 0.0
 car.can_sleep = false
 car.collision_layer = 2
 car.collision_mask = 0
 car.transform = Transform3D(TURN,Vector3(3.0,2.0,-2.0))
 panel.position = PIVOT
 leaf.sync_to_physics = false
 leaf.collision_layer = TOY_LAYER
 leaf.collision_mask = 0
 var shape := BoxShape3D.new()
 shape.size = Vector3(.25,.5,.5)
 box.shape = shape
 leaf.add_child(box)
 panel.add_child(leaf)
 car.add_child(panel)
 root.add_child(car)

 # Real registered decoy RID in the same physics space (not an injected label).
 decoy.sync_to_physics = false
 decoy.position = Vector3(20,0,0)
 decoy.collision_layer = 0
 decoy.collision_mask = 0
 root.add_child(decoy)
 other.world_3d = other_world
 root.add_child(other)
 witness.runner = self
 root.add_child(witness)
 physics_frame.connect(_signal_step)

func _pose(body: PhysicsBody3D) -> Transform3D:
 return PhysicsServer3D.body_get_state(body.get_rid(),WORLD_TRANSFORM)

func _offset_transform(delta: Vector3) -> Transform3D:
 var desired := settle
 desired.origin += delta
 return desired

func _set_pose(body: PhysicsBody3D, target: Transform3D) -> void:
 PhysicsServer3D.body_set_state(body.get_rid(),WORLD_TRANSFORM,target)

func _physics_space() -> RID:
 return root.world_3d.space

func _posed(body: PhysicsBody3D, mode: int, want_rid: RID) -> Dictionary:
 if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion():
  return {"status":"NODE_GONE"}
 var rid := body.get_rid()
 if not rid.is_valid() or rid!=want_rid or PhysicsServer3D.body_get_object_instance_id(rid)!=body.get_instance_id():
  return {"status":"RID"}
 if body.get_world_3d()!=root.world_3d or PhysicsServer3D.body_get_space(rid)!=_physics_space():
  return {"status":"WORLD"}
 if PhysicsServer3D.body_get_mode(rid)!=mode:
  return {"status":"MODE"}
 var t: Variant = PhysicsServer3D.body_get_state(rid,WORLD_TRANSFORM)
 if not t is Transform3D or not t.is_finite():
  return {"status":"APPLIED_INVALID"}
 return {"status":"READ","pose":t}

func _seal(frame: int, expected_leaf_rid: RID) -> Dictionary:
 if not signal_open or not Thread.is_main_thread() or not Engine.is_in_physics_frame() or late_at_frame==fixture_frame:
  return {"status":"PHASE"}
 if frame!=fixture_frame or frame!=Engine.get_physics_frames():
  return {"status":"STALE_FRAME"}
 if panel.is_queued_for_deletion() or not panel.is_inside_tree() or leaf.get_parent()!=panel or panel.get_parent()!=car:
  return {"status":"NODE_GONE"}
 var cp := _posed(car,RIGID,car.get_rid())
 if cp.status!="READ":
  return cp
 var lp := _posed(leaf,LEAF_MODE,expected_leaf_rid)
 if lp.status!="READ":
  return lp
 if PhysicsServer3D.body_get_shape_count(expected_leaf_rid)!=1 or PhysicsServer3D.body_get_shape(expected_leaf_rid,0)!=box.shape.get_rid() or PhysicsServer3D.body_get_shape_transform(expected_leaf_rid,0)!=box.transform or box.disabled:
  return {"status":"SHAPE_REG"}
 var closed: Transform3D = cp.pose*Transform3D(Basis.IDENTITY,PIVOT)
 if cp.pose!=car.global_transform or panel.global_transform!=closed or leaf.global_transform!=closed:
  return {"status":"SCENE_POSE"}
 if lp.pose!=closed:
  return {"status":"APPLIED_POSE"}
 return {"status":"MATCH","frame":frame,"space":_physics_space(),"leaf":expected_leaf_rid,"chassis":cp.pose,"closed":closed,"leaf_pose":lp.pose}

func _pair(expected_frame: int, rid: RID, provider := Callable()) -> String:
 var before := _seal(expected_frame,rid)
 if before.status!="MATCH":
  return before.status
 if provider.is_valid():
  provider.call()
 var end := _seal(expected_frame,rid)
 if end.status!="MATCH":
  return "CALLBACK:"+end.status
 return "MATCH" if before==end else "CALLBACK:SEAL_CHANGED"

func _expect(name: String, got, target) -> void:
 results[name] = got
 if got!=target:
  failures.append(name+": expected "+str(target)+", got "+str(got))

func _toy_ray() -> bool:
 # This is only a purpose-built leaf ray; it is not a stock tyre contact.
 var origin := settle.origin
 var q := PhysicsRayQueryParameters3D.create(origin+Vector3.UP,origin-Vector3.UP,TOY_LAYER)
 var hit := root.world_3d.direct_space_state.intersect_ray(q)
 return not hit.is_empty() and hit.rid==leaf.get_rid()

func _sample() -> Dictionary:
 var a := _pose(leaf)
 return {"position_error_m":snappedf(a.origin.distance_to(settle.origin),0.0001),
  "x_axis_error":snappedf(a.basis.x.distance_to(settle.basis.x),0.0001),
  "scene_error_m":snappedf(leaf.global_position.distance_to(settle.origin),0.0001),
  "shape_local_matches":PhysicsServer3D.body_get_shape_transform(leaf.get_rid(),0)==box.transform,
  "rid_and_world_match":PhysicsServer3D.body_get_space(leaf.get_rid())==_physics_space() and PhysicsServer3D.body_get_object_instance_id(leaf.get_rid())==leaf.get_instance_id()}

func node_phase() -> void:
 late_at_frame = Engine.get_physics_frames()
 if local_tick==5:
  _expect("late_engine_physics_flag",Engine.is_in_physics_frame(),true)
  _expect("late_same_frame_number",late_at_frame==fixture_frame,true)
  _expect("late_node_gate",_pair(fixture_frame,leaf.get_rid()),"PHASE")

func _signal_step() -> void:
 local_tick += 1
 fixture_frame = Engine.get_physics_frames()
 signal_open = true
 var rid := leaf.get_rid()
 if local_tick==5:
  settle = _pose(car)*Transform3D(Basis.IDENTITY,PIVOT)
  _expect("signal_engine_physics_flag",Engine.is_in_physics_frame(),true)
  _expect("signal_before_node_marker",late_at_frame!=fixture_frame,true)
  _expect("baseline_nonzero_rotation",settle.basis!=Basis.IDENTITY,true)
  _expect("baseline_gate",_pair(fixture_frame,rid),"MATCH")
  _expect("baseline_toy_leaf_ray",_toy_ray(),true)
  _expect("stale_frame_gate",_pair(fixture_frame-1,rid),"STALE_FRAME")
  _expect("decoy_is_real_same_space",decoy.get_rid()!=rid and PhysicsServer3D.body_get_space(decoy.get_rid())==_physics_space(),true)
  _expect("wrong_rid_gate",_pair(fixture_frame,decoy.get_rid()),"RID")
  var displaced := box.transform.translated(Vector3(0,.125,0))
  PhysicsServer3D.body_set_shape_transform(rid,0,displaced)
  _expect("wrong_shape_local_gate",_pair(fixture_frame,rid),"SHAPE_REG")
  PhysicsServer3D.body_set_shape_transform(rid,0,box.transform)
  _expect("callback_scene_gate",_pair(fixture_frame,rid,func():
   leaf.position.y=.375
   leaf.force_update_transform()
  ),"CALLBACK:SCENE_POSE")
  leaf.position = Vector3.ZERO
  leaf.force_update_transform()
 elif local_tick==8:
  _expect("after_scene_restore",_pair(fixture_frame,rid),"MATCH")
  _expect("other_world_actually_distinct",other_world!=root.world_3d and other_world.space!=_physics_space() and other.find_world_3d()==other_world,true)
  _expect("callback_world_gate",_pair(fixture_frame,rid,func():
   PhysicsServer3D.body_set_space(rid,other_world.space)
  ),"CALLBACK:WORLD")
  PhysicsServer3D.body_set_space(rid,_physics_space())
 elif local_tick==9:
  _expect("restored_inside_callback_gate",_pair(fixture_frame,rid,func():
   leaf.position.z=.25
   leaf.force_update_transform()
   _expect("restored_callback_adverse_midpoint_observed",leaf.global_transform!=settle,true)
   leaf.position=Vector3.ZERO
   leaf.force_update_transform()
  ),"MATCH")
 elif local_tick==11:
  _expect("after_world_restore",_pair(fixture_frame,rid),"MATCH")
  _expect("queued_same_callback_gate",_pair(fixture_frame,rid,func():
   _set_pose(leaf,_offset_transform(OFFSET))
   results["queued_same_callback_sample"]=_sample()
  ),"MATCH")
 elif local_tick==12:
  _expect("queued_next_frame_gate",_pair(fixture_frame,rid),"APPLIED_POSE")
  results["queued_next_frame_sample"]=_sample()
  _set_pose(leaf,settle)
 elif local_tick==16:
  _expect("after_server_restore",_pair(fixture_frame,rid),"MATCH")
  var rotated := settle
  rotated.basis = Basis.IDENTITY
  _set_pose(leaf,rotated)
 elif local_tick==17:
  _expect("pure_rotation_next_frame_gate",_pair(fixture_frame,rid),"APPLIED_POSE")
  results["pure_rotation_sample"]=_sample()
  _set_pose(leaf,settle)
 elif local_tick==21:
  _expect("before_hidden_bit_gate",_pair(fixture_frame,rid),"MATCH")
  _expect("before_hidden_bit_ray",_toy_ray(),true)
  _expect("hidden_bit_read_api_missing",not PhysicsServer3D.has_method("body_get_shape_disabled") and not PhysicsServer3D.has_method("body_is_shape_disabled"),true)
  PhysicsServer3D.body_set_shape_disabled(rid,0,true)
 elif local_tick==22:
  _expect("hidden_bit_gate_hold_demonstration",_pair(fixture_frame,rid),"MATCH")
  _expect("hidden_bit_node_still_enabled",not box.disabled,true)
  _expect("hidden_bit_toy_ray_missing",not _toy_ray(),true)
  PhysicsServer3D.body_set_shape_disabled(rid,0,false)
 elif local_tick==25:
  _expect("after_hidden_bit_restore_gate",_pair(fixture_frame,rid),"MATCH")
  _expect("after_hidden_bit_restore_ray",_toy_ray(),true)
  _expect("queued_free_node_gate",_pair(fixture_frame,rid,func():leaf.queue_free()),"CALLBACK:NODE_GONE")
  signal_open=false
  print("J3_FLEET_POSE_RECEIPT "+JSON.stringify({"engine":Engine.get_version_info().string,
   "scope":"toy synthetic poses only","results":results,"failures":failures,"sim_ticks":local_tick,
   "stock_authorized":false,"j2_phase_or_seat_attested":false,"server_hidden_bit_read":false,
   "pending_target_observable_from_applied_readback":false}))
  quit(0 if failures.is_empty() else 2)
 signal_open=false
