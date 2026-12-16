extends RefCounted
## Fixed-priority lanes: saturating splashes cannot steal footprints or ripples.
const KINDS := ["trail", "ring", "splash"]
const CAPS := [20, 10, 8]
const TTL := [210, 94, 26]
var lanes: Array = [[], [], []]
var accepted := [0, 0, 0]
var dropped := [0, 0, 0]
var retired := [0, 0, 0]
var peak := [0, 0, 0]
var prepared := false

func prepare() -> void:
 if prepared:
  return
 prepared = true
 for k in KINDS.size():
  for i in CAPS[k]:
   lanes[k].append({"life":0, "birth":-1, "p":Vector3.ZERO,
    "normal":Vector3.UP, "bearing":0.0, "strength":0.0, "variant":"","side":1})

func put(lane: int, tick: int, at: Vector3, normal: Vector3, bearing: float,
 strength: float, variant: String, side: int = 1) -> bool:
 if not prepared or lane < 0 or lane >= KINDS.size():
  return false
 for row: Dictionary in lanes[lane]:
  if row.life == 0:
   row.life = TTL[lane]
   row.birth = tick
   row.p = at
   row.normal = normal
   row.bearing = bearing
   row.strength = strength
   row.variant = variant
   row.side = side
   accepted[lane] += 1
   peak[lane] = maxi(peak[lane], active(lane))
   return true
 dropped[lane] += 1
 return false

func age() -> void:
 for k in KINDS.size():
  for row: Dictionary in lanes[k]:
   if row.life > 0:
    row.life -= 1
    if row.life == 0:
     retired[k] += 1

func active(k: int) -> int:
 var count := 0
 for row: Dictionary in lanes[k]:
  count += int(row.life > 0)
 return count
