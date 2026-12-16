extends SceneTree
const W = preload("res://weather.gd")
const View = preload("res://presentation.gd")
const Yard = preload("res://yard.gd")
const Exhibit = preload("res://weather_study.tscn")
var checks := 0
var errors: Array[String] = []

func _initialize() -> void:
 call_deferred("_run")

func _need(condition: bool, error: String) -> void:
 checks += 1
 if not condition and errors.size() < 75:
  errors.append(error)

func _xyz(p: Vector3) -> Array:
 return [roundi(p.x*1e6),roundi(p.y*1e6),roundi(p.z*1e6)]

func _command(name: String, k: int) -> Array:
 match name:
  "wind":
   return [0,9000 if k <= 81 else 0,true]
  "rain":
   return [10000 if k <= 181 else 0,0,true]
  "storm":
   return [10000 if k <= 181 else 0,9500 if k < 80 else (1750 if k <= 102 else (8300 if k <= 181 else 0)),true]
  _:
   if k < 123:
    return [10000,10000,true]
   if k < 138:
    return [10000,10000,false] # no stale wind, rain burst or wake while off
   return [10000 if k < 185 else 0,10000 if k < 185 else 0,true]

func _snapshot(w: Node3D, v: Node3D) -> Dictionary:
 var rain: Array = []
 var pulse: Array = []
 for d: Dictionary in w.drops:
  if d.active:
   rain.append([d.id,_xyz(d.p),roundi(d.v*1e6)])
 for p: Dictionary in w.pulses:
  if p.active:
   pulse.append([p.id,_xyz(p.p),w.tick-p.birth,w.phase_index(p.birth)])
 return {"tick":w.tick,"raindrops":rain,"pulses":pulse,"wind_bp":w.wind_bp,"wet_bp":w.wet_bp,
  "shader_sway_um":roundi(v.readout.amplitude*1e6),"frames":v.readout.frames}

func _case(name: String) -> Dictionary:
 var w := W.new()
 var v := View.new()
 root.add_child(w)
 root.add_child(v)
 _need(v.setup(w),"native visual setup: "+v.error)
 if not v.error.is_empty():
  return {}
 var nodes := v.get_child_count()
 _need(v.plant_triangles == 192,"exact shrub triangle count")
 var ticks: Array = []
 var landings: Array = []
 var stills: Array = []
 var node_peak := 0
 var last_serial := 0
 await physics_frame
 for i in range(1,371):
  await physics_frame
  var cmd := _command(name,i)
  var wind_before: int = w.wind_bp
  _need(w.apply(cmd[0],cmd[1],cmd[2]) and w.advance(),"clock/command")
  v.update(w)
  _need(v.renders[0].visible_instance_count == w.count_slots(w.drops)
   and v.renders[1].visible_instance_count == w.count_slots(w.pulses),"visual active prefix")
  _need(w.tick == i and w.wind_bp >= 0 and w.wind_bp <= 10000 and w.wet_bp >= 0 and w.wet_bp <= 10000,
   "tick and scale")
  _need(w.calls <= W.RAY_CAP and w.issued_now <= 1 and w.credit >= 0 and w.credit < 600000
   and w.serial == last_serial+w.issued_now,"rate or counter bound")
  if w.enabled:
   _need(w.wind_bp >= mini(wind_before,w.gust_target) and w.wind_bp <= maxi(wind_before,w.gust_target)
    and w.wind_bp-wind_before <= 560 and wind_before-w.wind_bp <= 720,"wind snap or overshoot")
  else:
   _need(w.wind_bp == 0 and w.wet_bp == 0 and w.credit == 0 and v.readout.drop_count == 0
    and v.readout.pulse_count == 0 and v.readout.amplitude == 0,"off not silent")
  for e: Dictionary in w.hits:
   _need(absf(e.p.y-(0.012 if e.kind == "puddle" else 0.0)) < 0.000002,"not native contact height")
   if e.kind == "puddle":
    _need(Yard.puddle_metric(Vector2(e.p.x,e.p.z)) < 1.00001,"hit not on disk")
   else:
    _need(e.cue == "none","clay got rain ring")
   landings.append([i,e.id,e.kind,_xyz(e.p),e.cue,e.travel,roundi(e.horizontal_m_s*1e6)])
  ticks.append([i,int(w.enabled),w.rain_target,w.gust_target,w.wind_bp,w.wet_bp,v.readout.drop_count,
   v.readout.pulse_count,w.calls,w.issued_now,w.serial,v.readout.frames])
  last_serial = w.serial
  node_peak = maxi(node_peak,v.get_child_count())
  if i in [55,72,98,122,123,137,138,144,181,222,300,370]:
   _need(absf(float(v.bush.get_shader_parameter("amplitude_m"))-v.readout.amplitude)<0.000001
    and absf(float(v.bush.get_shader_parameter("phase_cycles"))-v.readout.phase)<0.000001
    and absf(float(v.puddle_surface.get_shader_parameter("wetness"))-v.readout.wet)<0.000001
    and absf(float(v.puddle_surface.get_shader_parameter("gust"))-v.readout.gust)<0.000001,"native material readback")
   stills.append(_snapshot(w,v))
 _need(node_peak == nodes,"unstable draw-node allocation")
 _need(w.count_slots(w.drops) == 0 and w.count_slots(w.pulses) == 0 and w.wet_bp == 0 and w.wind_bp == 0,"dry-out or tail leaked")
 _need(w.stats.spawned == w.stats.puddle_hits+w.stats.clay_hits+w.stats.off_retired_drops+
  w.stats.impact_query_skips+w.stats.out_or_expired,"lost or double-counted drops")
 _need(w.stats.pulses_emitted == w.stats.off_retired_pulses + w.stats.pulses_expired,"pulse leak")
 if name == "wind":
  _need(w.stats.spawned == 0 and w.stats.pulses_emitted == 0 and stills[0].shader_sway_um > 0,"wind-only separation")
 else:
  _need(w.stats.puddle_hits > 25 and w.stats.clay_hits > 10 and w.stats.pulses_emitted > 20,"rain-only/combined invalid")
 if name == "rain":
  _need(stills[6].shader_sway_um == 0 and stills[6].wet_bp > 0,"rain-only separation")
 if name == "off":
  _need(w.stats.off_retired_drops > 0 and w.stats.off_retired_pulses > 0,"off control did not clear active cues")
 var result := {"ticks":ticks,"landings":landings,"snapshots":stills,"stats":w.stats.duplicate(),
  "plant_triangles":v.plant_triangles,"visual_nodes":nodes}
 w.queue_free()
 v.queue_free()
 await process_frame
 return result

func _controls() -> Dictionary:
 var w := W.new()
 root.add_child(w)
 await physics_frame
 _need(w.apply(0,0,true),"valid baseline")
 for cmd in [[10001,10,true],[-1,0,true],[false,0,true],[0,0.0,true],[0,0,1],["0",0,true],[0,INF,true]]:
  _need(not w.apply(cmd[0],cmd[1],cmd[2]) and w.enabled and w.rain_target == 0 and w.gust_target == 0,
   "invalid command accepted or partly committed")
 # Force an overloaded helper buffer. This is a direct stress setup, separate
 # from replaying ordinary scheduled rain; six dozen nodes are not allocated.
 for i in 40:
  w._spawn()
 _need(w.count_slots(w.drops) == W.DROP_CAP and w.stats.drop_capacity_skips == 16,"drop overload")
 for d: Dictionary in w.drops:
  d.p = Vector3(-0.21,0.034,0.13)
  d.v = 5.5
 await physics_frame
 w.advance()
 _need(w.calls == 4 and w.stats.puddle_hits == 4 and w.stats.impact_query_skips == 20 and w.count_slots(w.drops) == 0,
  "query overload not refused")
 _need(w.stats.pulse_cell_skips == 3 and w.count_slots(w.pulses) == 1,"same-cell de-dup")
 var ring_pool_counts := [0,0,0]
 for iz in range(-2,3):
  for ix in range(-3,3):
   var x := (ix+0.34)*0.44
   var z := (iz+0.34)*0.44
   var r: String = w._pulse(500+iz*9+ix,Vector3(x,0.012,z))
   if r == "ring":
    ring_pool_counts[0] += 1
   elif r == "full":
    ring_pool_counts[1] += 1
   elif r == "edge":
    ring_pool_counts[2] += 1
 _need(w.count_slots(w.pulses)==12 and ring_pool_counts[1]>0 and ring_pool_counts[2]>0,"pulse overload or edge guard")
 var hits_clear := w.stats.duplicate()
 w.apply(0,0,false)
 var first: int = w.stats.off_retired_pulses
 w.apply(0,0,false)
 _need(w.stats.off_retired_pulses == first and first==12 and w.count_slots(w.pulses)==0,"off not idempotent")
 w.apply(10000,0,true)
 await physics_frame
 w.advance()
 _need(w.issued_now==0 and w.count_slots(w.drops)==0,"retained credit caused resume burst")
 await physics_frame
 w.advance()
 _need(w.issued_now==1 and w.count_slots(w.drops)==1,"recycled drop slot missing")
 var result := {"overload":hits_clear,"ring_admission_counts":ring_pool_counts,
  "off_cleared_pulses":first,"second_resume_tick_spawned":w.issued_now}
 w.queue_free()
 await process_frame
 return result

func _run() -> void:
 if Engine.physics_ticks_per_second != W.HZ:
  quit(2)
  return
 var app := Exhibit.instantiate()
 root.add_child(app)
 await physics_frame
 _need(app.label != null and app.view.renders.size() == 2,"exhibit entry failed")
 app.queue_free()
 await process_frame
 var results := {}
 for name in ["wind","rain","storm","off"]:
  results[name] = await _case(name)
 results["controls"] = await _controls()
 if not errors.is_empty():
  for e in errors:
   push_error(e)
  quit(3)
  return
 var payload := {"schema":"orom.j3.rain-wind.trace.v1","hz":W.HZ,"checks":checks,
  "engine":Engine.get_version_info().string,"renderer":RenderingServer.get_video_adapter_name(),
  "results":results}
 var file := FileAccess.open("res://fixture.json",FileAccess.WRITE)
 file.store_line(JSON.stringify(payload))
 file.close()
 quit()
