extends SceneTree
const Probe=preload("res://probe.gd")
const START:=Vector3.ZERO
const BYPASS:=Vector3(.55,0,1.65)
const CORNER:=Vector3(5.7,0,1.65)
const END:=Vector3(6.45,0,0)
const DESK_TAIL:=Vector3(8.9,0,0)
const LOW_LAST:=Vector3(6.04,.04,.72)
const PROXY_CENTER:=Vector3(3.10,.75,0)
const PROXY_SIZE:=Vector3(4.1,1.5,1.72)
const REST:=Vector3(21,.04,-4)

var slab: StaticBody3D
var proxy: StaticBody3D
var low: StaticBody3D
var tail: StaticBody3D
var false_floor: StaticBody3D
var probe_body: CharacterBody3D
var probe: RefCounted
var results: Dictionary={}
var context: Dictionary={}

func _initialize() -> void:
 call_deferred("_run")

func _box(kind: String, center: Vector3, size: Vector3, layer: int) -> StaticBody3D:
 var box:=BoxShape3D.new()
 box.size=size
 var shape:=CollisionShape3D.new()
 shape.shape=box
 var b:=StaticBody3D.new()
 b.add_child(shape)
 b.position=center
 b.collision_layer=layer
 b.collision_mask=0
 b.set_meta("fixture_kind",kind)
 root.add_child(b)
 return b

func _make_probe() -> CharacterBody3D:
 var body:=CharacterBody3D.new()
 var node:=CollisionShape3D.new()
 var model:=CapsuleShape3D.new()
 model.height=Probe.SWEEP_HEIGHT_M
 model.radius=Probe.SWEEP_RADIUS_M
 node.shape=model
 node.position.y=model.height/2.0
 body.add_child(node)
 body.position=START
 body.collision_mask=Probe.OBSTACLE_LAYER
 body.collision_layer=4
 root.add_child(body)
 return body

func _place_fixture_box(b: StaticBody3D,at: Vector3) -> void:
 b.position=at
 b.force_update_transform()

func _prefix(cap:=48) -> Dictionary:
 return probe.examine([START,BYPASS,CORNER,END],PackedInt32Array([4,8,4]),START,cap)

func _run() -> void:
 slab=_box("toy_ground",Vector3(4,-.4,0),Vector3(34,.8,18),Probe.SUPPORT_LAYER)
 proxy=_box("parked_OBox",PROXY_CENTER,PROXY_SIZE,Probe.OBSTACLE_LAYER)
 low=_box("ankle_block",REST,Vector3(.46,.08,.75),Probe.OBSTACLE_LAYER)
 tail=_box("unswept_tail_block",Vector3(22,.65,-5),Vector3(.40,1.3,.8),Probe.OBSTACLE_LAYER)
 false_floor=_box("foreign_raised_tile",Vector3(23,0,0),Vector3(.42,.10,.42),0)
 probe_body=_make_probe()
 probe=Probe.new(slab,probe_body)
 physics_frame.connect(probe.mark_fixture_signal)
 var pose:=probe_body.global_transform
 var body_token:=probe_body.get_rid()
 var car_token:=proxy.get_rid()
 var ground_token:=slab.get_rid()
 var low_token:=low.get_rid()
 var world_token:=root.world_3d.space
 context["engine_flag_before_fixture_signal"]=Engine.is_in_physics_frame()
 results["outside_physics_phase"]=_prefix()
 await physics_frame
 results["direct_centerline_vs_parked_proxy"]=probe.examine([START,END],PackedInt32Array([4]),START,48)
 results["direct_body_hits_parked_identity"]=probe.body_only_counterexample(START,END)
 await physics_frame
 results["short_supported_bypass"]=_prefix()
 _place_fixture_box(low,LOW_LAST)
 await physics_frame
 results["same_context_terminal_low_block"]=_prefix()
 context["same_world_probe_proxy_ground_and_blocker"]=root.world_3d.space==world_token and body_token==probe_body.get_rid() and car_token==proxy.get_rid() and ground_token==slab.get_rid() and low_token==low.get_rid()
 context["same_probe_pose"]=pose==probe_body.global_transform
 _place_fixture_box(low,REST)
 await physics_frame
 results["budget_short_by_one"]=_prefix(25)
 _place_fixture_box(low,LOW_LAST)
 await physics_frame
 results["after_short_budget_new_terminal_block"]=_prefix()
 _place_fixture_box(low,REST)
 await physics_frame
 results["same_tick_shared_first"]=_prefix()
 results["same_tick_shared_second"]=_prefix()
 await physics_frame
 results["next_tick_query_counter_reset"]=_prefix()
 _place_fixture_box(tail,Vector3(7.8,.65,0))
 await physics_frame
 results["prefix_before_an_actually_blocked_suffix"]=_prefix()
 results["suffix_admission_refused"]=probe.examine([START,BYPASS,CORNER,END,DESK_TAIL],PackedInt32Array([4,8,4,4]),START,48,true)
 results["isolated_unswept_tail_witness"]=probe.segment_counterexample(END,DESK_TAIL)
 results["isolated_unswept_tail_body_identity"]=probe.body_only_counterexample(END,DESK_TAIL)
 await physics_frame
 var too_many: Array[Vector3]=[]
 var divisions:=PackedInt32Array()
 for i in range(10):
  too_many.append(Vector3(i*.25,0,2))
  if i>0:
   divisions.append(1)
 too_many[0]=START
 results["invalid_budget_refused"]=_prefix(-1)
 results["segment_count_horizon"]=probe.examine(too_many,divisions,START,48)
 results["support_point_horizon"]=probe.examine([START,BYPASS,CORNER,END],PackedInt32Array([8,8,8]),START,48)
 var far_origin:=Vector3(.056,0,0)
 results["origin_drift_horizon"]=probe.examine([far_origin,BYPASS,CORNER,END],PackedInt32Array([4,8,4]),far_origin,48)
 results["toy_distance_horizon"]=probe.examine([START,Vector3(9.1,0,0)],PackedInt32Array([4]),START,48)
 results["off_height_support_refusal"]=probe.examine([START,BYPASS+Vector3.UP*.08,CORNER,END],PackedInt32Array([4,8,4]),START,48)
 _place_fixture_box(false_floor,Vector3(5.7,.05,1.65))
 false_floor.collision_layer=Probe.SUPPORT_LAYER
 await physics_frame
 results["same_space_wrong_support_rid"]=_prefix()
 false_floor.collision_layer=0
 slab.collision_layer=0
 await physics_frame
 results["missing_support"]=_prefix()
 slab.collision_layer=Probe.SUPPORT_LAYER
 _place_fixture_box(low,Vector3(0,.04,0))
 await physics_frame
 results["existing_capsule_overlap"]=_prefix()
 _place_fixture_box(low,REST)
 await physics_frame
 results["untouched_probe_after_restore"]=_prefix()
 context["no_chassis_or_route_motion"]=pose==probe_body.global_transform
 context["terminal_changed_next_tick"]=int(results.same_context_terminal_low_block.frame)>int(results.short_supported_bypass.frame)
 context["no_budget_inheritance"]=int(results.after_short_budget_new_terminal_block.frame)>int(results.budget_short_by_one.frame)
 # Coordinate receipts describe only the constructed toy, useful for an
 # evidence diagram; there is no map handle or actor state here.
 print("J3_OBSTACLE_RECEIPT "+JSON.stringify({"engine":Engine.get_version_info().string,
  "scope":"detached toy query geometry only","stock_or_route_authority":false,
  "context":context,"cases":results,
  "toy_plan_xz_mm":{"prefix":[[0,0],[550,1650],[5700,1650],[6450,0]],"suffix":[[6450,0],[8900,0]],
   "parked_center":[3100,0],"parked_size":[4100,1720],
   "terminal_low_center":[6040,720],"terminal_low_size":[460,750],"tail_block_center":[7800,0],"tail_block_size":[400,800]}}))
 quit()
