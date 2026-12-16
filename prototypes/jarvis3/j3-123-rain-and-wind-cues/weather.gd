extends Node3D
## Fixed-tick, deterministic *visual* transport only. No weather model.
const Yard = preload("res://yard.gd")
const HZ := 60
const FRAME_LIMIT := 1_000_000
const DROP_CAP := 24
const PULSE_CAP := 12
const PULSE_FRAMES := 24
const RAY_CAP := 4
const RAIN_SCALE := 10_000
const MAX_RATE_HZ := 54
const WET_GAIN := 62
const DRY_RATE := 76
const TILE_STEP := 0.44
const DIRECTION := Vector2(0.8,0.6)
const MAX_DRIFT_M_S := 1.55
const MAX_RING_METRIC := 0.78
var yard: Node3D
var drops: Array = []
var pulses: Array = []
var enabled := true
var rain_target := 0
var gust_target := 0
var wind_bp := 0
var wet_bp := 0
var tick := 0
var credit := 0
var serial := 0
var hits: Array = []
var calls := 0
var issued_now := 0
var stats := {
 "spawned":0,"drop_capacity_skips":0,"impact_query_skips":0,"off_retired_drops":0,
 "off_retired_pulses":0,"clay_hits":0,"puddle_hits":0,"out_or_expired":0,
 "pulses_emitted":0,"pulse_capacity_skips":0,"pulse_cell_skips":0,
 "ring_guard_skips":0,"pulses_expired":0,"ray_queries":0,"peak_drops":0,"peak_pulses":0,
 "max_query_tick":0,"max_emit_tick":0
}

func _ready() -> void:
 yard = Yard.new()
 add_child(yard)
 for i in DROP_CAP:
  drops.append({"active":false,"id":0,"p":Vector3.ZERO,"v":0.0,"birth":0})
 for i in PULSE_CAP:
  pulses.append({"active":false,"id":0,"p":Vector3.ZERO,"cell":Vector2i.ZERO,"birth":0})

func apply(rain: Variant, gust: Variant, effect_enabled: Variant) -> bool:
 if typeof(rain) != TYPE_INT or typeof(gust) != TYPE_INT or typeof(effect_enabled) != TYPE_BOOL \
   or rain < 0 or rain > RAIN_SCALE or gust < 0 or gust > RAIN_SCALE:
  return false
 enabled = effect_enabled
 rain_target = rain if enabled else 0
 gust_target = gust if enabled else 0
 if not enabled:
  # Clear immediately; silent while disabled; do not accumulate catch-up credit.
  credit = 0
  wind_bp = 0
  wet_bp = 0
  hits.clear()
  for d: Dictionary in drops:
   stats.off_retired_drops += int(d.active)
   d.active = false
  for p: Dictionary in pulses:
   stats.off_retired_pulses += int(p.active)
   p.active = false
 return true

func count_slots(items: Array) -> int:
 var n := 0
 for slot in items:
  n += int(slot.active)
 return n

func phase_index(birth: int) -> int:
 return clampi((tick-birth)/8,0,2)

func wind_step(current: int, wanted: int) -> int:
 var gap := wanted-current
 if gap == 0:
  return current
 # Fixed integer low-pass approach with a no-overshoot slew cap. Fast enough
 # to read on a toy strip while avoiding threshold popping.
 var n := mini(560 if gap > 0 else 720,ceili(absf(gap)*0.105))
 return current + n*(1 if gap > 0 else -1)

func _spawn() -> void:
 serial += 1
 for slot: Dictionary in drops:
  if slot.active:
   continue
  # Co-prime sequences in the finite pad. The two alternating scales cover
  # the puddle and surrounding clay without random global state.
  var u := float(posmod(serial*137,521))/520.0
  var v := float(posmod(serial*223+19,541))/540.0
  var sx := 1.57 if serial%3 != 0 else 2.76
  var sz := 1.04 if serial%3 != 0 else 1.91
  slot.id = serial
  slot.active = true
  slot.birth = tick
  slot.p = Vector3((u*2-1)*sx-0.24,1.14+0.31*float(serial%7)/6.0,(v*2-1)*sz+0.05)
  slot.v = 3.6+0.26*float(serial%6)
  stats.spawned += 1
  stats.peak_drops = maxi(stats.peak_drops,count_slots(drops))
  return
 stats.drop_capacity_skips += 1

func _pulse(drop_id: int, p: Vector3) -> String:
 var xz := Vector2(p.x,p.z)
 if Yard.puddle_metric(xz) > MAX_RING_METRIC:
  stats.ring_guard_skips += 1
  return "edge"
 var cell := Vector2i(floori(xz.x/TILE_STEP),floori(xz.y/TILE_STEP))
 for slot: Dictionary in pulses:
  if slot.active and slot.cell == cell:
   stats.pulse_cell_skips += 1
   return "cell"
 for slot: Dictionary in pulses:
  if slot.active:
   continue
  slot.active = true
  slot.id = drop_id
  slot.cell = cell
  slot.birth = tick
  slot.p = p
  stats.pulses_emitted += 1
  stats.peak_pulses = maxi(stats.peak_pulses,count_slots(pulses))
  return "ring"
 stats.pulse_capacity_skips += 1
 return "full"

func advance() -> bool:
 if yard == null or tick >= FRAME_LIMIT:
  return false
 tick += 1
 calls = 0
 issued_now = 0
 hits.clear()
 if not enabled:
  return true
 wind_bp = wind_step(wind_bp,gust_target)
 wet_bp = mini(wet_bp+WET_GAIN,rain_target) if rain_target > wet_bp else maxi(wet_bp-DRY_RATE,rain_target)
 for slot: Dictionary in pulses:
  if slot.active and tick - slot.birth >= PULSE_FRAMES:
   slot.active = false
   stats.pulses_expired += 1
 var drift := float(wind_bp)/RAIN_SCALE*MAX_DRIFT_M_S*DIRECTION
 for slot: Dictionary in drops:
  if not slot.active:
   continue
  var from: Vector3 = slot.p
  var at := from+Vector3(drift.x,-float(slot.v),drift.y)/HZ
  if not Yard.inside(Vector2(at.x,at.z)) or tick-slot.birth > 45:
   slot.active = false
   stats.out_or_expired += 1
   continue
  if at.y <= Yard.DISK_Y+0.0001:
   if calls >= RAY_CAP:
    slot.active = false
    stats.impact_query_skips += 1
    continue
   calls += 1
   stats.ray_queries += 1
   var contact: Dictionary = yard.contact(from,at)
   if not contact.is_empty():
    slot.active = false
    var p: Vector3 = contact.position
    var kind: String = contact.kind
    var cue := "none"
    if kind == "puddle":
     stats.puddle_hits += 1
     cue = _pulse(slot.id,p)
    else:
     stats.clay_hits += 1
    hits.append({"kind":kind,"id":slot.id,"p":p,"cue":cue,
     "travel":tick-slot.birth,"horizontal_m_s":drift.length()})
    continue
   if at.y < -0.001:
    slot.active = false
    stats.out_or_expired += 1
    continue
  slot.p = at
 credit += rain_target*MAX_RATE_HZ
 if credit >= RAIN_SCALE*HZ:
  credit -= RAIN_SCALE*HZ
  issued_now = 1
  _spawn()
 stats.max_query_tick = maxi(stats.max_query_tick,calls)
 stats.max_emit_tick = maxi(stats.max_emit_tick,issued_now)
 return true
