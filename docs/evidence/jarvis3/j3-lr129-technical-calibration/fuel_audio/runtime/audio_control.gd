extends RefCounted
## Detached routing of real prototype engine controls; no sample, synth or mixer.
## Every gain-like value is unitless basis points, not measured acoustic output.

static func _bp(value: float) -> int:
 return roundi(value*10000.0)

static func _valid_f(x: Variant, lo: float, hi: float) -> bool:
 return typeof(x) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(x)) and x>=lo and x<=hi

static func silent(why: String) -> Dictionary:
 return {"ok":false,"reason":why,"master_bp":0,"rpm_bp":0,"load_bp":0,"overrun_bp":0,
  "engine_rpm_milli":0,"four_stroke_event_rate_millihz":0}

static func route(sample: RefCounted, trim: Dictionary, condition_view: Dictionary) -> Dictionary:
 if sample==null or not trim.has("model_id") or not trim.has("trim_id") or not trim.has("cylinder_count")   or typeof(trim.model_id)!=TYPE_STRING or typeof(trim.trim_id)!=TYPE_STRING:
  return silent("identity")
 var cyl: Variant = trim.cylinder_count
 if not _valid_f(cyl,4,6) or int(cyl) not in [4,6] or float(cyl)!=float(int(cyl)) or trim.get("fuel_type")!="petrol":
  return silent("unsupported_engine")
 if condition_view.get("trim_ref")!=trim.model_id+"/"+trim.trim_id or str(sample.get("model_id"))!=trim.model_id:
  return silent("identity")
 if sample.get("ok")!=true or not _valid_f(sample.get("engine_rpm"),0,14000)   or not _valid_f(sample.get("audio_rpm_norm"),0,1) or not _valid_f(sample.get("audio_load"),0,1)   or not _valid_f(sample.get("audio_overrun"),0,1) or typeof(sample.get("engine_running"))!=TYPE_BOOL:
  return silent("bad_readback")
 var fuel: Variant = condition_view.get("condition")
 if not fuel is Dictionary or typeof(fuel.get("fuel_ml"))!=TYPE_INT or fuel.fuel_ml<=0:
  return silent("empty")
 if condition_view.get("audio_allowed")!=true or not sample.engine_running or condition_view.get("mode")!="road"   or condition_view.get("drive_permission") not in ["drive","limp"]:
  return silent("combustion_inhibited")
 return {"ok":true,"reason":"routed_controls_only","master_bp":10000,
  "rpm_bp":_bp(sample.audio_rpm_norm),"load_bp":_bp(sample.audio_load),"overrun_bp":_bp(sample.audio_overrun),
  "engine_rpm_milli":roundi(sample.engine_rpm*1000.0),
  "four_stroke_event_rate_millihz":roundi(sample.engine_rpm*float(cyl)*1000.0/120.0)}
