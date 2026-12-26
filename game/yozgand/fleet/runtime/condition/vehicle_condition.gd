extends RefCounted
## Authoritative only inside a disposable fixture instance. No I/O or game keys.
const Math = preload("./condition_math.gd")
const Trim = preload("./trim_profiles.gd")
const SNAP_FORMAT := "orom.j3.lr127.condition.toy.v1"
const MAX_CARS := 32
const MAX_SNAPSHOT_BYTES := 65_536
const FRAME_MAX := 10_000_000_000
const MAX_ODOMETER_MM := 10_000_000_000_000
const TICK_KEYS := ["frame","distance_mm","ignition","powered","hard_brake","load_bp",
 "roughness_bp","coolant_deci_c","overrev","towed","impact_id","impact_delta_v_mm_s","impact_zone"]
const BOOL_KEYS := ["ignition","powered","hard_brake","overrev","towed"]
const RECORD_KEYS := ["vehicle_id","profile","trim_ref","revision","frame","impact_serial","damage_zone",
 "odometer_mm","fuel_ml","tank_ml","components","wear_sub","fuel_sub","combustion","ignition",
 "towed","mode","last_move_mm","last_start","last_stop","start_hold","repair"]
const ZONES := ["none","front","side","rear","underbody"]
const MODES := ["road","towing","bay","repair"]
const STOP_CODES := ["none","fuel","battery","tow","starter_wait","service","switched_off"]
var _records := {}
var _store_revision := 0
var _free_drive: bool

func _init(free_drive: bool = false) -> void:
 _free_drive = free_drive

# Policy belongs to the locally authored fleet, not to a remote checkpoint.
# Never change shape/identity validation; only adapt an already-valid record.
func _prepare_fuel(s: Dictionary) -> void:
 if _free_drive:
  s.fuel_ml = s.tank_ml
  s.fuel_sub = 0
  if s.last_stop == "fuel": s.last_stop = "none"

# Internal rollback for a never-accepted, newly created Solo body.
# The caller retains the original detached checkpoint before invoking this.
func discard_unpublished(vehicle_id:String)->void:
 if _records.has(vehicle_id):_records.erase(vehicle_id)

func store_revision() -> int:
 return _store_revision

static func _keys(candidate: Variant, expected: Array) -> bool:
 if typeof(candidate) != TYPE_DICTIONARY or candidate.size()!=expected.size():
  return false
 for k in expected:
  if not candidate.has(k):
   return false
 return true

static func _int(v: Variant, lo: int, hi: int) -> bool:
 return typeof(v)==TYPE_INT and v>=lo and v<=hi

static func _id(c: Variant) -> bool:
 if typeof(c)!=TYPE_STRING or c.is_empty() or c.length()>64:
  return false
 for i in c.length():
  var v: int = c.unicode_at(i)
  var alpha := (v>=65 and v<=90) or (v>=97 and v<=122) or (v>=48 and v<=57)
  if not alpha and (i==0 or v not in [46,95,58,45]):
   return false
 return true

static func _fail(code: String) -> Dictionary:
 return {"ok":false,"code":code}

func _save(value: Dictionary, code: String, delta: Dictionary = {}, gate:Dictionary = {}) -> Dictionary:
 _store_revision += 1
 value.revision = _store_revision
 _records[value.vehicle_id] = value
 return {"ok":true,"code":code,"revision":_store_revision,"view":_view(value,gate),"delta":delta}

func _pack(value: Dictionary) -> Array:
 return Math.PROFILE[value.profile] if value.trim_ref=="" else Trim.profile(value.trim_ref)

func _create(id: Variant, profile: String, trim_ref: String, fuel_ml: Variant) -> Dictionary:
 if not _id(id) or _records.has(id):
  return _fail("ID")
 if _records.size()>=MAX_CARS or _store_revision>=Math.MAX-1:
  return _fail("CAPACITY")
 var data := _pack({"profile":profile,"trim_ref":trim_ref})
 if data.size()!=4 or not _int(fuel_ml,-1,data[0]):
  return _fail("FUEL_LIMIT")
 var c := {}
 var wear := {}
 for k in Math.COMPONENTS:
  c[k] = 10000
  wear[k] = 0
 var start := {"vehicle_id":id,"profile":profile,"trim_ref":trim_ref,"revision":0,"frame":0,
  "impact_serial":0,"damage_zone":"none","odometer_mm":0,"fuel_ml":data[0] if fuel_ml==-1 else fuel_ml,
  "tank_ml":data[0],"components":c,"wear_sub":wear,"fuel_sub":0,"combustion":false,"ignition":false,
  "towed":false,"mode":"road","last_move_mm":0,"last_start":false,"last_stop":"none","start_hold":0,"repair":null}
 _prepare_fuel(start)
 return _save(start,"CREATED")

func create_vehicle(vehicle_id: Variant, profile: Variant, fuel_ml: Variant = -1) -> Dictionary:
 if typeof(profile)!=TYPE_STRING or not Math.PROFILE.has(profile):
  return _fail("PROFILE")
 return _create(vehicle_id,profile,"",fuel_ml)

func create_vehicle_for_trim(vehicle_id: Variant, model_id: Variant, trim_id: Variant, fuel_ml: Variant = -1) -> Dictionary:
 if not _id(model_id) or not _id(trim_id):
  return _fail("TRIM")
 var ref := str(model_id)+"/"+str(trim_id)
 if not Trim.has_trim(ref):
  return _fail("TRIM_UNSUPPORTED")
 return _create(vehicle_id,"calibrated_trim",ref,fuel_ml)

func _view(s: Dictionary, known_gate:Dictionary={}) -> Dictionary:
 var gate := Math.allowed(s.components,s.fuel_ml) if known_gate.is_empty() else known_gate
 var variant := Math.damage_variant(s.components.body)
 var cap := Math.handling(s.components)
 var trim_labels := Trim.labels(s.trim_ref)
 var power_limit := 0
 var engine_ok: bool = s.combustion and s.mode=="road" and gate.drive_permission in ["drive","limp"]
 if engine_ok:
  power_limit = int(cap.engine_power)*(10000 if gate.drive_permission=="drive" else 5500)/10000
 var wear := {}
 for k in Math.COMPONENTS:
  wear[k] = int(s.wear_sub[k])/3000
 var c := {"schema_version":1,"vehicle_id":s.vehicle_id,"profile":s.profile,"components":s.components.duplicate(),
  "odometer_m":int(s.odometer_mm)/1000,"fuel_ml":s.fuel_ml,"tank_ml":s.tank_ml,
  "last_sample_id":s.frame,"wear_remainder":wear,"fuel_remainder":int(s.fuel_sub)/3000}
 return {"vehicle_id":s.vehicle_id,"trim_ref":s.trim_ref,"revision":s.revision,"frame":s.frame,
  "impact_serial":s.impact_serial,"mode":s.mode,"condition":c,"odometer_mm":s.odometer_mm,
  "fuel_kind":trim_labels[0],"fuel_type":"petrol" if trim_labels[0]=="gasoline" else "diesel",
  "calibration_scope":trim_labels[1],
  "drive_permission":gate.drive_permission,"recovery_hint":gate.recovery_hint,"reasons":gate.reasons,
  "can_start":gate.can_start and s.mode=="road","ignition_requested":s.ignition,"combustion":s.combustion,
  "starter_pulse":s.last_start,"cut_reason":s.last_stop,"audio_allowed":s.combustion,
  "torque_bp":power_limit,"fuel_gauge_bp":10000*int(s.fuel_ml)/int(s.tank_ml),
  "fuel_low":int(s.fuel_ml)*10<=int(s.tank_ml),"physics_factors":Math.factors(s.components),
  "handling_bp":cap,"visible_damage":variant,"damage_zone":s.damage_zone,"towed":s.towed,
  "repair":null if s.repair==null else s.repair.duplicate(true)}

func project_vehicle(vehicle_id: Variant) -> Dictionary:
 if not _id(vehicle_id) or not _records.has(vehicle_id):
  return {}
 return _view(_records[vehicle_id])

func _validate_tick(s: Dictionary, r: Variant, gate:Dictionary) -> String:
 if not _keys(r,TICK_KEYS):
  return "SHAPE"
 for k in BOOL_KEYS:
  if typeof(r[k])!=TYPE_BOOL:
   return "FLAG"
 if not _int(r.frame,1,FRAME_MAX) or r.frame!=s.frame+1:
  return "FRAME"
 if not _int(r.distance_mm,0,1250) or not _int(r.load_bp,0,20000)   or not _int(r.roughness_bp,0,10000) or not _int(r.coolant_deci_c,-400,1600):
  return "TELEMETRY"
 if s.odometer_mm+r.distance_mm>MAX_ODOMETER_MM:
  return "ODOMETER"
 if not _int(r.impact_id,0,FRAME_MAX) or not _int(r.impact_delta_v_mm_s,0,50000)   or typeof(r.impact_zone)!=TYPE_STRING or r.impact_zone not in ZONES:
  return "HIT"
 if r.impact_id==0:
  if r.impact_zone!="none" or r.impact_delta_v_mm_s!=0:
   return "HIT"
 elif r.impact_id!=s.impact_serial+1 or r.impact_delta_v_mm_s<=0 or r.impact_zone=="none":
  return "HIT"
 if (r.powered and not r.ignition) or (r.overrev and not r.powered):
  return "COMBUSTION_SIGNAL"
 if r.towed!=(s.mode=="towing") or (r.towed and (r.ignition or r.powered or r.hard_brake or r.overrev)):
  return "TOW_SIGNAL"
 if s.mode in ["bay","repair"] and (r.ignition or r.distance_mm>0 or r.impact_id>0 or r.hard_brake):
  return "SERVICE_LOCK"
 if gate.drive_permission=="tow_only" and r.distance_mm>0 and not r.towed:
  return "TOW_REQUIRED"
 return ""

func tick_vehicle(vehicle_id: Variant, telemetry: Variant) -> Dictionary:
 if not _id(vehicle_id) or not _records.has(vehicle_id):
  return _fail("UNKNOWN")
 if _store_revision>=Math.MAX-1:
  return _fail("CAPACITY")
 var before: Dictionary = _records[vehicle_id]
 var r: Variant = telemetry
 var gate:=Math.allowed(before.components,before.fuel_ml)
 var error := _validate_tick(before,r,gate)
 if not error.is_empty():
  return _fail(error)
 var s := before.duplicate(true)
 var start := false
 var live: bool = s.combustion
 var stop := "none"
 s.start_hold = maxi(0,s.start_hold-1)
 if s.mode!="road":
  live = false
  stop = "tow" if s.mode=="towing" else "service"
 elif gate.drive_permission=="tow_only":
  live = false
  stop = "tow"
 elif gate.drive_permission=="stationary":
  live = false
  stop = "fuel"
 elif not r.ignition:
  stop = "switched_off" if live else "none"
  live = false
 elif not live:
  if not gate.can_start:
   stop = "battery"
  elif s.start_hold>0:
   stop = "starter_wait"
  else:
   live = true
   start = true
   s.start_hold = 15
 var effects := Math.step_with_profile(s,r,live,start,[] if _free_drive else _pack(s),_free_drive)
 if r.impact_id>0:
  s.impact_serial = r.impact_id
  if effects.impact_severity_bp>0:
   s.damage_zone = r.impact_zone
 # Free-drive without impact leaves both fuel and components exactly unchanged.
 var after_gate := gate if _free_drive and r.impact_id==0 else Math.allowed(s.components,s.fuel_ml)
 if after_gate.drive_permission=="tow_only":
  live = false
  stop = "tow"
 elif s.fuel_ml==0:
  live = false
  if s.mode=="road":
   stop = "fuel"
 s.frame = r.frame
 s.ignition = r.ignition
 s.combustion = live
 s.towed = r.towed
 s.last_start = start
 s.last_stop = stop
 s.last_move_mm = r.distance_mm
 return _save(s,"TICKED",effects,after_gate)

func service_vehicle(vehicle_id: Variant, expected_revision: Variant, request: Variant) -> Dictionary:
 if not _id(vehicle_id) or not _records.has(vehicle_id):
  return _fail("UNKNOWN")
 var before: Dictionary = _records[vehicle_id]
 if not _int(expected_revision,1,Math.MAX) or before.revision!=expected_revision:
  return _fail("STALE")
 if _store_revision>=Math.MAX-1:
  return _fail("CAPACITY")
 if typeof(request)!=TYPE_DICTIONARY or typeof(request.get("kind"))!=TYPE_STRING:
  return _fail("SERVICE_SHAPE")
 var kind: String = request.kind
 var expected := ["kind"]
 if kind=="refuel":
  expected.append("amount_ml")
 elif kind=="begin_repair":
  expected.append("job")
 if not _keys(request,expected):
  return _fail("SERVICE_SHAPE")
 if before.combustion or before.last_move_mm!=0 or before.ignition:
  return _fail("PARK_AND_SWITCH_OFF")
 var state := before.duplicate(true)
 match kind:
  "begin_tow":
   var gate := Math.allowed(state.components,state.fuel_ml)
   if state.mode!="road" or gate.drive_permission not in ["tow_only","stationary"]:
    return _fail("TOW_GATE")
   state.mode = "towing"
   state.towed = true
  "end_tow":
   if state.mode!="towing":
    return _fail("TOW_GATE")
   state.mode = "bay"
   state.towed = false
  "check_in":
   if state.mode!="road" or Math.allowed(state.components,state.fuel_ml).drive_permission=="tow_only":
    return _fail("BAY_GATE")
   state.mode = "bay"
  "release_bay":
   if state.mode!="bay" or not Math.allowed(state.components,state.fuel_ml).can_start:
    return _fail("BAY_GATE")
   state.mode = "road"
  "refuel":
   if state.mode!="bay" or not _int(request.amount_ml,1,state.tank_ml-state.fuel_ml):
    return _fail("FUEL_GATE")
   state.fuel_ml += request.amount_ml
  "begin_repair":
   if state.mode!="bay" or typeof(request.job)!=TYPE_STRING or not Math.JOB.has(request.job):
    return _fail("REPAIR_GATE")
   var k: String = Math.JOB[request.job][0]
   var plan := Math.repair_plan(request.job,state.components[k])
   if plan.is_empty() or state.frame+plan.duration_ticks>FRAME_MAX:
    return _fail("REPAIR_GATE")
   plan.job = request.job
   plan.started_frame = state.frame
   plan.due_frame = state.frame+plan.duration_ticks
   state.repair = plan
   state.mode = "repair"
  "finish_repair":
   if state.mode!="repair" or state.frame<state.repair.due_frame:
    return _fail("REPAIR_NOT_READY")
   var component: String = state.repair.component
   if state.components[component]!=state.repair.before:
    return _fail("REPAIR_CONFLICT")
   state.components[component] = state.repair.after
   # Reset only the repaired component's sub-point wear. Odometer/fuel
   # and unrelated component states are not touched by bench work.
   state.wear_sub[component] = 0
   if component=="body" and Math.damage_variant(state.components.body)=="clean":
    state.damage_zone = "none"
   state.repair = null
   state.mode = "bay"
  "cancel_repair":
   if state.mode!="repair":
    return _fail("REPAIR_GATE")
   state.repair = null
   state.mode = "bay"
  _:
   return _fail("SERVICE_UNKNOWN")
 state.last_start = false
 state.last_stop = "none" if state.mode=="road" else ("tow" if state.mode=="towing" else "service")
 return _save(state,kind.to_upper())

# Live LAN rejoin uses one validated vehicle record, never a whole remote
# store. Validate identity / trim against the locally authored reserved Opel.
func checkpoint_one(vehicle_id:String)->PackedByteArray:
 if not _records.has(vehicle_id):return PackedByteArray()
 return JSON.stringify(_records[vehicle_id]).to_utf8_buffer()

func _read_checkpoint_one(vehicle_id:String, raw:PackedByteArray)->Dictionary:
 if not _records.has(vehicle_id) or raw.is_empty() or raw.size()>1200 or not _depth_guard(raw):return {}
 var text:=raw.get_string_from_utf8()
 var row:Variant=_normalize(JSON.parse_string(text))
 if not _valid_record(row,Math.MAX-2) or JSON.stringify(row)!=text or row.vehicle_id!=vehicle_id or row.trim_ref!=_records[vehicle_id].trim_ref:return {}
 return row

func validate_checkpoint_one(vehicle_id:String,raw:PackedByteArray)->bool:
 return not _read_checkpoint_one(vehicle_id,raw).is_empty()

func restore_checkpoint_one(vehicle_id:String,raw:PackedByteArray)->Dictionary:
 var row:=_read_checkpoint_one(vehicle_id,raw)
 if row.is_empty() or _store_revision>=Math.MAX-2:return {}
 _prepare_fuel(row)
 return _save(row,"REJOINED").view

func snapshot() -> PackedByteArray:
 # In-memory only: caller decides whether to retain this detached envelope.
 var vehicles: Array = []
 var ids: Array = _records.keys()
 ids.sort()
 for id in ids:
  vehicles.append(_records[id].duplicate(true))
 var body := {"schema":SNAP_FORMAT,"revision":_store_revision,"vehicles":vehicles}
 var envelope := {"body":body,"sha256":JSON.stringify(body).sha256_text()}
 return JSON.stringify(envelope).to_utf8_buffer()

static func _depth_guard(raw: PackedByteArray) -> bool:
 var depth := 0
 var quoted := false
 var escaped := false
 for b in raw:
  if quoted:
   if escaped:
    escaped = false
   elif b==92:
    escaped = true
   elif b==34:
    quoted = false
  elif b==34:
   quoted = true
  elif b in [123,91]:
   depth += 1
   if depth>10:
    return false
  elif b in [125,93]:
   depth -= 1
   if depth<0:
    return false
 return depth==0 and not quoted

static func _normalize(v: Variant) -> Variant:
 match typeof(v):
  TYPE_FLOAT:
   return int(v) if is_finite(v) and floorf(v)==v and absf(v)<=Math.MAX else null
  TYPE_DICTIONARY:
   var d := {}
   for k in v:
    d[k] = _normalize(v[k])
   return d
  TYPE_ARRAY:
   var a := []
   for entry in v:
    a.append(_normalize(entry))
   return a
  _:
   return v

func _valid_plan(s: Dictionary) -> bool:
 var r: Variant = s.repair
 if s.mode!="repair":
  return r==null
 if not _keys(r,["component","before","after","duration_ticks","job","started_frame","due_frame"])   or typeof(r.job)!=TYPE_STRING or not Math.JOB.has(r.job)   or not _int(r.started_frame,0,s.frame) or not _int(r.due_frame,0,FRAME_MAX):
  return false
 var key: String = Math.JOB[r.job][0]
 var plan := Math.repair_plan(r.job,s.components[key])
 return not plan.is_empty() and r.component==plan.component and r.before==plan.before and r.after==plan.after   and r.duration_ticks==plan.duration_ticks and r.due_frame==r.started_frame+plan.duration_ticks

func _valid_record(v: Variant, greatest: int) -> bool:
 if not _keys(v,RECORD_KEYS) or not _id(v.vehicle_id) or typeof(v.profile)!=TYPE_STRING or typeof(v.trim_ref)!=TYPE_STRING:
  return false
 if v.trim_ref=="":
  if not Math.PROFILE.has(v.profile):
   return false
 elif v.profile!="calibrated_trim" or not Trim.has_trim(v.trim_ref):
  return false
 var profile := _pack(v)
 if profile.is_empty() or not _int(v.revision,1,greatest) or not _int(v.frame,0,FRAME_MAX)   or not _int(v.tank_ml,profile[0],profile[0]) or not _int(v.fuel_ml,0,v.tank_ml)   or not _int(v.odometer_mm,0,MAX_ODOMETER_MM) or v.odometer_mm>v.frame*1250   or not _int(v.fuel_sub,0,0 if v.fuel_ml==0 else Math.FUEL_DEN-1)   or not _int(v.impact_serial,0,v.frame) or not _int(v.last_move_mm,0,1250)   or not _int(v.start_hold,0,15):
  return false
 if v.damage_zone not in ZONES or v.mode not in MODES or v.last_stop not in STOP_CODES:
  return false
 if (v.impact_serial==0 and v.damage_zone!="none") or (v.mode in ["repair","bay"] and v.last_move_mm!=0):
  return false
 for flag in ["combustion","ignition","towed","last_start"]:
  if typeof(v[flag])!=TYPE_BOOL:
   return false
 if v.towed!=(v.mode=="towing") or (v.last_start and not v.ignition):
  return false
 if not _keys(v.components,Math.COMPONENTS) or not _keys(v.wear_sub,Math.COMPONENTS):
  return false
 for k in Math.COMPONENTS:
  if not _int(v.components[k],0,10000) or not _int(v.wear_sub[k],0,0 if v.components[k]==0 else Math.WEAR_DEN-1):
   return false
 if v.combustion and (not v.ignition or v.mode!="road"   or Math.allowed(v.components,v.fuel_ml).drive_permission not in ["drive","limp"]):
  return false
 return _valid_plan(v)

func restore(snapshot_bytes: Variant, expected_store_revision: Variant) -> Dictionary:
 if not _int(expected_store_revision,0,Math.MAX) or expected_store_revision!=_store_revision:
  return _fail("STALE_STORE")
 if typeof(snapshot_bytes)!=TYPE_PACKED_BYTE_ARRAY or snapshot_bytes.size()>MAX_SNAPSHOT_BYTES   or snapshot_bytes.is_empty() or not _depth_guard(snapshot_bytes):
  return _fail("ENVELOPE")
 var source: String = snapshot_bytes.get_string_from_utf8()
 var v: Variant = _normalize(JSON.parse_string(source))
 if not _keys(v,["body","sha256"]) or typeof(v.sha256)!=TYPE_STRING or v.sha256.length()!=64   or JSON.stringify(v)!=source or JSON.stringify(v.body).sha256_text()!=v.sha256:
  return _fail("ENVELOPE")
 var b: Variant = v.body
 if not _keys(b,["schema","revision","vehicles"]) or b.schema!=SNAP_FORMAT   or not _int(b.revision,0,Math.MAX-2) or typeof(b.vehicles)!=TYPE_ARRAY or b.vehicles.size()>MAX_CARS:
  return _fail("FORMAT")
 var next_rev := maxi(_store_revision,b.revision)+1
 if next_rev>=Math.MAX-1:
  return _fail("CAPACITY")
 var candidate := {}
 var last := ""
 for row in b.vehicles:
  if not _valid_record(row,b.revision) or candidate.has(row.vehicle_id) or row.vehicle_id<=last:
   return _fail("RECORD")
  last = row.vehicle_id
  _prepare_fuel(row)
  row.revision = next_rev
  candidate[row.vehicle_id] = row
 # No mutation until every row has passed. Invalidate stale per-vehicle
 # service tokens across rollback/reload (no ABA after a restore).
 _records = candidate
 _store_revision = next_rev
 return {"ok":true,"code":"RESTORED","revision":next_rev,"vehicle_count":candidate.size()}
