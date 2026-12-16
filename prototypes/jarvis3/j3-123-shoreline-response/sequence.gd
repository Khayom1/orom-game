extends RefCounted
## The same short choreographed route drives the local exhibit and replay.
const Profile = preload("res://profile.gd")
const FIRST := 26
const EVERY := 12
const STOPS := [3.05,2.72,2.47,2.01,1.61,1.20,0.73,0.22,-0.15,-0.70,-1.03,-1.39]
const SHALLOW_THROW := 95
const STEEP_THROW := 147

static func run(response: Node3D, frame: int) -> Dictionary:
 var event := {}
 var j := (frame-FIRST)/float(EVERY)
 if j >= 0 and j < STOPS.size() and j == floorf(j):
  var i := int(j)
  var side := 1 if i%2 == 1 else -1
  var x := 2.36+side*0.125
  var z := Profile.coast(x) + float(STOPS[i])
  event = response.foot(Vector2(x,z),side,0.10+side*0.06,2.52)
 elif frame == SHALLOW_THROW:
  event = {"kind":"launch_glancing","ok":response.launch(Vector3(-4.95,response.water_y+0.18,-2.23),
   Vector3(7.32,0.08,0.48))}
 elif frame == STEEP_THROW:
  event = {"kind":"launch_steep","ok":response.launch(Vector3(-0.83,response.water_y+0.44,-3.58),
   Vector3(0.69,-2.15,0.30))}
 return event
