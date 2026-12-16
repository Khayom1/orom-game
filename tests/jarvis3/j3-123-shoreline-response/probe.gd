extends SceneTree
const Profile = preload("res://profile.gd")
const Response = preload("res://response.gd")
const Visuals = preload("res://visuals.gd")
const Sequence = preload("res://sequence.gd")
const Pool = preload("res://cue_pool.gd")
const EXHIBIT = preload("res://shoreline.tscn")
var failures: Array[String] = []
var tests := 0

func _initialize() -> void:
 call_deferred("_run")

func _ok(test: bool, reason: String) -> void:
 tests += 1
 if not test:
  failures.append(reason)

func _q(v: Variant) -> Variant:
 match typeof(v):
  TYPE_FLOAT:
   return roundi(v*1000000)
  TYPE_VECTOR3:
   return [roundi(v.x*1000000),roundi(v.y*1000000),roundi(v.z*1000000)]
  TYPE_ARRAY:
   var a: Array = []
   for vv in v:
    a.append(_q(vv))
   return a
  TYPE_DICTIONARY:
   var d := {}
   for key in v:
    d[key] = _q(v[key])
   return d
  _:
   return v

func _cue_snapshot(sim: Node3D, view: Node3D) -> Dictionary:
 var snapshot := {"tick":sim.tick, "lanes":[[],[],[]]}
 for k in 3:
  var mm: MultiMesh = view.lanes[k]
  var idx := 0
  for row: Dictionary in sim.pool.lanes[k]:
   if row.life == 0:
    continue
   var bir := 1.0-float(row.life)/float(Pool.TTL[k])
   var r := {"p":row.p, "age":bir, "variant":row.variant,"side":row.side,
    "strength":row.strength,"birth":row.birth,"bearing":row.bearing}
   # Server getter is not a pixel check. Keep source-authored params as the
   # canonical offline view input, and check the native count separately.
   snapshot.lanes[k].append(r)
   idx += 1
  _ok(idx == mm.visible_instance_count, "draw prefix diverges from live instances")
 return _q(snapshot)

func _case(level: float) -> Dictionary:
 var sim := Response.new()
 var view := Visuals.new()
 root.add_child(sim)
 root.add_child(view)
 _ok(sim.setup(level), "physics setup")
 _ok(view.setup(sim), "graphics/asset setup")
 if not view.error.is_empty():
  return {}
 await physics_frame
 var stone: Array = []
 var walking: Array = []
 var history: Array = []
 var galleries: Array = []
 var by_material := {"dry":0,"wet":0,"water":0,"guard":0}
 var max_ray_error := 0.0
 var max_ray_step := 0
 var nodes := view.get_child_count()
 var rock_phase := ""
 for step in range(1,386):
  await physics_frame
  var rays_before := sim.query_count
  _ok(sim.advance(), "fixed-step progress")
  var e := Sequence.run(sim,step)
  if e.has("p"):
   by_material[e.kind] += 1
   walking.append(_q(e))
   var p: Vector3 = e.p
   max_ray_error = maxf(max_ray_error,absf(p.y-Profile.bank(p.x,p.z)))
   _ok(sim.foot(Vector2(p.x,p.z),e.side,0.1,2.5).kind == "duplicate","repeat foot")
  elif e.has("ok"):
   _ok(e.ok,"throw accepted")
   _ok(not sim.launch(sim.stone_p,sim.stone_v),"active stone replacement blocked")
   rock_phase = e.kind
  if not sim.last_event.is_empty():
   var h: Dictionary = sim.last_event.duplicate()
   h.phase = rock_phase
   stone.append(_q(h))
   if h.kind in ["skip","sink"]:
    _ok(absf(h.p.y - level) < 0.000001 and h.segment_fraction >= 0.0 and h.segment_fraction <= 1.0,
     "swept water-plane crossing")
    _ok(h.depth >= Profile.GUARD_M,"water response too close to uncertain shoreline")
  view.update(sim)
  max_ray_step = maxi(max_ray_step,sim.query_count-rays_before)
  for k in 3:
   _ok(sim.pool.active(k) <= Pool.CAPS[k],"pool overflow")
  if step in [127,161,187,384]:
   galleries.append(_cue_snapshot(sim,view))
  if step in [1,26,95,127,146,161,187,300,384]:
   history.append([step,sim.pool.active(0),sim.pool.active(1),sim.pool.active(2)])
 _ok(by_material.dry > 0 and by_material.wet > 0 and by_material.water > 0 and by_material.guard > 0, "missing walking class")
 _ok(max_ray_error < 0.003, "mesh vs signed bank disagreement")
 _ok(max_ray_step <= 4, "unexpected contact query load")
 _ok(nodes == view.get_child_count(),"allocated nodes during updates")
 _ok(sim.pool.accepted == sim.pool.retired, "leaking or unretired cues")
 _ok(sim.stone_mode == "idle","leaking active stone")
 var glancing: Array = []
 var steep: Array = []
 for e: Dictionary in stone:
  if e.phase == "launch_glancing":
   glancing.append(e.kind)
  else:
   steep.append(e.kind)
 _ok(glancing == ["skip","skip","sink"] and steep == ["sink"],"wrong skip/sink sequence")
 var budgets := {"pool_capacity":Pool.CAPS,"peak":sim.pool.peak.duplicate(),
  "accepted":sim.pool.accepted.duplicate(),"drops":sim.pool.dropped.duplicate(),
  "retired":sim.pool.retired.duplicate(),"draw_nodes":nodes,
  "mesh_triangles_per_cue":view.triangles.duplicate(),
  "cue_triangles_upper_bound":view.triangles[0]*Pool.CAPS[0]+view.triangles[1]*Pool.CAPS[1]+view.triangles[2]*Pool.CAPS[2],
  "ground_triangles":(Profile.N-1)*(Profile.N-1)*2,"queries":sim.query_count,"max_queries_per_tick":max_ray_step}
 var artifact := {"water_level":roundi(level*1000000),"by_material":by_material,
  "max_ray_mesh_error_um":roundi(max_ray_error*1000000),"walking":walking,
  "stone":stone,"budgets":budgets,"history":history,"gallery":galleries}
 sim.queue_free()
 view.queue_free()
 await process_frame
 return artifact

func _controls() -> Dictionary:
 var sim := Response.new()
 root.add_child(sim)
 _ok(not sim.setup(NAN) and not sim.setup(INF) and not sim.setup(0.17) and sim.setup(0.0) and not sim.setup(0.0), "level validation")
 await physics_frame
 _ok(sim.advance(),"control clock")
 _ok(sim.foot(Vector2(INF,0),-1,0,1).kind == "reject" and sim.foot(Vector2(6,0),1,0,1).kind == "reject"
  and sim.foot(Vector2.ZERO,0,0,1).kind == "reject" and sim.foot(Vector2.ZERO,1,INF,1).kind == "reject"
  and sim.foot(Vector2.ZERO,1,0,NAN).kind == "reject","invalid footprint coordinates or inputs")
 _ok(not sim.launch(Vector3(0,0,-2),Vector3.FORWARD) and not sim.launch(Vector3(NAN,1,-2),Vector3.FORWARD)
  and not sim.launch(Vector3(0,1,-2),Vector3(13,0,0))
  and not sim.launch(Vector3(0,0.11,4.8),Vector3.ZERO),"invalid or ground-interior launch")
 _ok(sim.launch(Vector3(5.91,0.15,-3),Vector3(10,0,0)),"edge trajectory launch")
 await physics_frame
 sim.advance()
 _ok(sim.last_event.kind == "out" and sim.pool.accepted == [0,0,0],"outside trajectory emitted water cue")
 _ok(sim.launch(Vector3(0.0,0.65,3.55),Vector3(0,-3.5,0)),"bank control launch")
 for i in 25:
  await physics_frame
  sim.advance()
  if not sim.last_event.is_empty():
   break
 _ok(sim.last_event.kind == "bank" and sim.pool.accepted == [0,0,0],"bank contact emitted water cue")
 _ok(sim.launch(Vector3(0.0,0.20,1.03),Vector3(0,-2.0,0)),"guard control launch")
 for i in 25:
  await physics_frame
  sim.advance()
  if not sim.last_event.is_empty():
   break
 _ok(sim.last_event.kind == "bank_or_guard" and sim.pool.accepted == [0,0,0],"guard threw water cue")
 var pool := Pool.new()
 pool.prepare()
 pool.prepare()
 for k in 3:
  for i in range(Pool.CAPS[k]+153):
   pool.put(k,2,Vector3.ZERO,Vector3.UP,0.0,1.0,"control")
  _ok(pool.active(k) == Pool.CAPS[k],"bad full count or cross-priority eviction")
 var pool_setup := {"accepted":pool.accepted.duplicate(),"dropped":pool.dropped.duplicate(),"peak":pool.peak.duplicate()}
 for i in 210:
  pool.age()
 _ok(pool.retired == Pool.CAPS and pool.active(0)+pool.active(1)+pool.active(2) == 0,"pool did not return to baseline")
 for k in 3:
  _ok(pool.put(k,213,Vector3(1,2,3),Vector3.UP,0.0,0.50,"reused"),"slot not recycled")
  _ok(pool.lanes[k].size() == Pool.CAPS[k] and pool.lanes[k][0].p == Vector3(1,2,3),"stale reused slot")
 pool_setup.recycled = pool.active(0)+pool.active(1)+pool.active(2)
 pool_setup.retired_before_reuse = pool.retired
 sim.queue_free()
 await process_frame
 return pool_setup

func _run() -> void:
 if Engine.physics_ticks_per_second != Profile.TICK_HZ:
  quit(2)
  return
 # Parse and instantiate the user-facing entry scene too, independent of the probe.
 var app := EXHIBIT.instantiate()
 root.add_child(app)
 await physics_frame
 _ok(app.status != null and app.visuals.lanes.size() == 3,"exhibit failed to initialize")
 app.queue_free()
 await process_frame
 var calm := await _case(0.0)
 var raised := await _case(0.12)
 var controls := await _controls()
 if failures.size() > 0:
  for f in failures:
   push_error(f)
  quit(3)
  return
 var data := {"schema":"orom.j3.shoreline.trace.v1","engine":Engine.get_version_info().string,
  "renderer":RenderingServer.get_video_adapter_name(),"sim_hz":Profile.TICK_HZ,
  "checks":tests,"calm":calm,"raised":raised,"controls":controls}
 var file := FileAccess.open("res://fixture.json",FileAccess.WRITE)
 if file == null:
  quit(4)
  return
 file.store_line(JSON.stringify(data))
 file.close()
 quit()
