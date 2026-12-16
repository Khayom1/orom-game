extends SceneTree
const Policy = preload("res://probe_budget.gd")
const WARM := 215
const SAMPLES := 160
const BODIES := 96
const RAYS := [
 Vector3(-.53,0,-.88),Vector3(.53,0,-.88),Vector3(-.53,0,.88),Vector3(.53,0,.88),
 Vector3(-.63,0,0),Vector3(.63,0,0),Vector3(0,0,-1.02),Vector3(0,0,1.02),
]

var mode := ""
var tick := -1
var epoch := 1
var bodies: Array[RigidBody3D] = []
var facts: Array[Dictionary] = []
var strict := {}
var planner: RefCounted
var body_count := BODIES
var special_support: StaticBody3D
var measuring_time: Array[int] = []
var original_positions: Array[Vector3] = []
var max_audit_gap := 0
var last_audits := PackedInt32Array()
var max_optional_audits := 0
var no_active_skip := true
var work_rays := 0
var full_sum := 0
var audit_sum := 0
var probe_failures := 0
var moved_index_two := 0.0
var canaries : Dictionary = {}
var failure: Array[String] = []
var stop_at := WARM+SAMPLES-1

func _initialize() -> void:
 var args := OS.get_cmdline_user_args()
 mode = args[0] if args.size()==1 else ""
 if mode not in ["baseline","bounded","controls"]:
  push_error("expected baseline, bounded or controls")
  quit(3)
  return
 call_deferred("_build")

func _box_body(body: PhysicsBody3D, size: Vector3, where: Vector3, mask: int, layer: int) -> void:
 var node := CollisionShape3D.new()
 var shape := BoxShape3D.new()
 shape.size=size
 node.shape=shape
 body.add_child(node)
 body.collision_mask=mask
 body.collision_layer=layer
 body.position=where
 root.add_child(body)

func _build() -> void:
 if mode=="controls":
  body_count=18
  stop_at=WARM+115
 _box_body(StaticBody3D.new(),Vector3(270,.8,270),Vector3(0,-.4,0),2,1)
 if mode=="controls":
  special_support=StaticBody3D.new()
  _box_body(special_support,Vector3(4,.8,4),Vector3(170,-.4,0),2,1)
 planner = Policy.new(body_count)
 last_audits.resize(body_count)
 last_audits.fill(-1)
 for i in range(body_count):
  var b := RigidBody3D.new()
  b.mass=25
  b.can_sleep=true
  b.linear_damp=0.72
  b.max_contacts_reported=0
  var p := Vector3((i%12)*4.5,.66,float(i/12)*5.5)
  if mode=="controls" and i==8:
   p=Vector3(170,.66,0)
  _box_body(b,Vector3(1.37,.7,2.2),p,1,2)
  bodies.append(b)
  original_positions.append(Vector3.ZERO)
  facts.append({})
 strict={"controls_mark":Vector3.ZERO,"impulse_mark":Vector3.ZERO,"support_lost_frame":-1}
 physics_frame.connect(_step)

func _collect(i: int) -> Dictionary:
 var b := bodies[i]
 var f := {
  "occupied":i==1, "near":i==5, "visible":i==0, "unstable":i==3, "pending":false,
  "falling":absf(b.linear_velocity.y)>.08, "shape_ok":b.get_shape_owners().size()==1,
  "role_known":false if i==4 else true, "world_known":b.get_world_3d()==root.world_3d,
  "epoch":epoch,"sleeping":b.sleeping,"v":b.linear_velocity,"w":b.angular_velocity,
 }
 if mode=="controls":
  if i==7:
   f.occupied=tick>=WARM+3 and tick<=WARM+7
   f.visible=tick>=WARM+8 and tick<=WARM+12
   f.pending=tick==WARM+48
   if tick==WARM+46:
    # Ambiguous source state must not be cast to an absent occupant.
    f.occupied=0
  if tick==WARM+16:
   f.unstable=true
 return f

func _probe(b: RigidBody3D) -> bool:
 var space := root.world_3d.direct_space_state
 var all_good := true
 for point in RAYS:
  var at: Vector3 = b.global_transform*point
  var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.25,at-Vector3.UP*1.2,1)
  var hit := space.intersect_ray(ray)
  if hit.is_empty() or hit.normal.dot(Vector3.UP)<.9:
   all_good=false
 return all_good

func _expect(key: String, value, expected) -> void:
 canaries[key]=value
 if value!=expected:
  failure.append(key+": got "+str(value)+" expected "+str(expected))

func _controls_before() -> void:
 if tick==WARM:
  strict.controls_mark=bodies[7].position
  _expect("stable_proxy_initially_sleeping",bodies[7].sleeping,true)
 if tick==WARM+17:
  epoch+=1
 if tick==WARM+48:
  strict.impulse_mark=bodies[7].position
  _expect("before_impulse_still_sleeping",bodies[7].sleeping,true)
  # This is the *real* disturbance. No synthetic velocity, sleep or freeze
  # write is used to leave the optional scheduling tier.
  bodies[7].apply_central_impulse(Vector3(54,0,0))

func _controls_after(allocation: Dictionary, hits_missing_i8: bool) -> void:
 var full: PackedByteArray = allocation.full
 if tick==WARM:
  _expect("stable_proxy_optional_not_full",full[7],0)
 if tick==WARM+3:
  _expect("occupancy_forces_full",full[7],1)
 if tick==WARM+8:
  _expect("visibility_forces_full",full[7],1)
 if tick==WARM+16:
  _expect("all_unstable_kept_full",full.count(1)==body_count,true)
  _expect("active_work_never_charged_to_optional_budget",allocation.audit.count(1)==0,true)
 if tick==WARM+17:
  _expect("epoch_change_discards_proofs",full.count(1)==body_count,true)
 if tick==WARM+42:
  _expect("stable_reenters_after_lease_and_window",full[7],0)
  canaries["unforced_transition_drift_m"]=snappedf(bodies[7].position.distance_to(strict.controls_mark),.0001)
  if canaries.unforced_transition_drift_m>.001:
   failure.append("physical idle drift")
 if tick==WARM+46:
  _expect("non_boolean_occupancy_forces_full",full[7],1)
 if tick==WARM+48:
  _expect("pending_input_forces_full",full[7],1)
 if tick==WARM+51:
  _expect("native_impulse_wakes_body",not bodies[7].sleeping and bodies[7].linear_velocity.x>.60,true)
  _expect("moving_after_wake_stays_full",full[7],1)
 if tick==WARM+63:
  canaries["native_impulse_displacement_m"]=snappedf(bodies[7].position.distance_to(strict.impulse_mark),.0001)
  if canaries.native_impulse_displacement_m<.12:
   failure.append("no physical impulse response")
 if tick>=WARM+66 and tick<=WARM+85 and strict.support_lost_frame<0 and allocation.audit[8]==1 and not hits_missing_i8:
  # Lose a real collision layer *after* its normal clean audit, without an
  # explicit policy epoch. This is a native response or later-read test.
  special_support.collision_layer=0
  strict.support_lost_frame=tick
  canaries["tile_lost_after_clean_audit"]=true
 if strict.support_lost_frame>=0 and tick>strict.support_lost_frame and hits_missing_i8 and not canaries.has("support_miss_observed_in_ticks"):
  canaries["support_miss_observed_in_ticks"]=tick-int(strict.support_lost_frame)
 if strict.support_lost_frame>=0 and tick>strict.support_lost_frame and full[8]==1 and not canaries.has("support_loss_forced_full_in_ticks"):
  canaries["support_loss_forced_full_in_ticks"]=tick-int(strict.support_lost_frame)
 if tick==stop_at:
  if not canaries.has("support_miss_observed_in_ticks") or not canaries.has("support_loss_forced_full_in_ticks") or canaries.support_loss_forced_full_in_ticks>Policy.MAX_PROOF_AGE+1:
   failure.append("support loss not bounded")
  _expect("unclassified_role_kept_full",full[4],1)
  _expect("toy_body_engine_sleep_eligible",bodies[7].can_sleep,true)
  _policy_controls()

func _policy_controls() -> void:
 var trial = Policy.new(1)
 var f := _collect(7)
 f.sleeping=true
 f.occupied=false
 f.near=false
 f.visible=false
 f.pending=false
 f.unstable=false
 f.falling=false
 f.v=Vector3.ZERO
 f.w=Vector3.ZERO
 var typed: Array[Dictionary] = [f]
 for i in range(28):
  trial.plan(i,typed)
  trial.note_support(0,i,epoch,true)
 _expect("fixture_policy_stable_control",trial.plan(28,typed).full[0],0)
 _expect("stale_frame_fails_closed",trial.plan(46,typed).full[0],1)
 _expect("wrong_population_fails_closed",trial.plan(47,[]).full[0],1)
 f.v=Vector3(NAN,0,0)
 _expect("nonfinite_velocity_rejected_from_optional",not trial.candidate(f),true)
 f.v=Vector3.ZERO
 f.epoch=-1
 _expect("invalid_epoch_rejected_from_optional",not trial.candidate(f),true)
 f.epoch=epoch
 var extra: Array[Dictionary] = []
 for _i in range(136):
  extra.append(f.duplicate(true))
 var over = Policy.new(extra.size())
 var peak_audits:=0
 var stale_fallback:=0
 for n in range(76):
  var batch: Dictionary=over.plan(n,extra)
  peak_audits=maxi(peak_audits,batch.audit.count(1))
  if n>=44:
   stale_fallback=maxi(stale_fallback,batch.full.count(1))
  for j in range(extra.size()):
   if batch.full[j]!=0 or batch.audit[j]!=0:
    over.note_support(j,n,epoch,true)
 _expect("overcapacity_optional_cap_intact",peak_audits,Policy.AUDITS_PER_TICK)
 _expect("overcapacity_expiry_promotes_to_full",stale_fallback>0,true)

func _step() -> void:
 tick+=1
 if tick>stop_at:
  return
 if tick==50:
  bodies[2].apply_central_impulse(Vector3(33,0,0))
 if tick>=50:
  bodies[2].apply_central_force(Vector3(280,0,0))
 if mode=="controls":
  _controls_before()
 var started := Time.get_ticks_usec()
 for i in range(body_count):
  facts[i]=_collect(i)
 var allocation: Dictionary = planner.plan(tick,facts)
 var full: PackedByteArray = allocation.full
 var audit: PackedByteArray = allocation.audit
 var measurement := tick>=WARM and mode!="controls"
 var reads := 0
 var hits_missing_i8 := false
 var misses := 0
 for i in range(body_count):
  if (i<6 or not planner.candidate(facts[i])) and full[i]!=1:
   no_active_skip=false
  if audit[i]==1:
   if last_audits[i]>=0 and measurement:
    max_audit_gap=maxi(max_audit_gap,tick-last_audits[i])
   last_audits[i]=tick
  if full[i]==1 or audit[i]==1 or mode=="baseline":
   var ok := _probe(bodies[i])
   reads+=RAYS.size()
   if not ok:
    misses+=1
    if i==8:
     hits_missing_i8=true
   # The powered chassis is never a candidate; no support or setting changes
   # used by this bookkeeping feed physics or actual force application.
   planner.note_support(i,tick,epoch,ok)
 var elapsed := Time.get_ticks_usec()-started
 if measurement:
  if tick==WARM:
   for i in range(body_count):
    original_positions[i]=bodies[i].position
  measuring_time.append(elapsed)
  full_sum+=full.count(1)
  audit_sum+=audit.count(1)
  work_rays+=reads
  probe_failures+=misses
  max_optional_audits=maxi(max_optional_audits,audit.count(1))
 if mode=="controls":
  _controls_after(allocation,hits_missing_i8)
 if tick==stop_at:
  _emit()

func _at(values: Array[int], q: float) -> int:
 return values[mini(values.size()-1,int(ceil(q*values.size()))-1)]

func _emit() -> void:
 var output := {"mode":mode,"engine":Engine.get_version_info().string,"body_count":body_count,
  "scope":"optional current-support diagnostics only; native rigid bodies unchanged",
  "no_mandatory_full_skip":no_active_skip,"failures":failure}
 if mode=="controls":
  output["checks"]=canaries
 else:
  var max_idle_drift := 0.0
  for i in range(6,body_count):
   max_idle_drift=maxf(max_idle_drift,bodies[i].position.distance_to(original_positions[i]))
  var last_moving := bodies[2].position-original_positions[2]
  measuring_time.sort()
  output.merge({"start_tick":WARM,"end_tick":stop_at,"sample_ticks":measuring_time.size(),
   "p50_us":_at(measuring_time,.5),"p95_us":_at(measuring_time,.95),"p99_us":_at(measuring_time,.99),
   "total_probing_rays":work_rays,"full_vehicle_ticks":full_sum,"audit_vehicle_ticks":audit_sum,
   "max_audits_per_tick":max_optional_audits,"max_audit_gap_ticks":max_audit_gap,
   "probe_misses":probe_failures,"parked_drift_max_m":snappedf(max_idle_drift,.0001),
   "moving_slot_displacement_m":snappedf(last_moving.length(),.0001),
   "moving_slot_final_speed_m_s":snappedf(bodies[2].linear_velocity.length(),.0001)})
 print("J3_SCALING_RECEIPT "+JSON.stringify(output))
 quit(0 if failure.is_empty() and no_active_skip else 2)
