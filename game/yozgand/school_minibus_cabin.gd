extends RefCounted
## Measured from the actual mercedes_sprinter_near.scn body mesh, not guessed
## sedan positions. Three pairs behind the cab; actual 0.48m cushions top .99m,
## rear cabin floor .73m, windows and backrest extent independently audited.
const Seat=preload("res://game/people/seated_near.gd")
const Fit=preload("traffic_cabin_fit.gd")
const CENTRES:=[Vector3(-.51,.99,-.04),Vector3(.49,.99,-.04),Vector3(-.51,.99,.90),Vector3(.49,.99,.90),Vector3(-.51,.99,1.84),Vector3(.49,.99,1.84)]
const DRIVER:Vector3=Vector3(-.45,.99,-1.03)
static func allowed(row:Dictionary,slot:int)->bool:
 return slot>=0 and slot<CENTRES.size() and row.get("category","")=="student" and int(row.get("age",0))<18
static func mount(chassis:Node3D,row:Dictionary,source:PackedScene,slot:int)->Node3D:
 if not allowed(row,slot) or source==null:return null
 var seat=Seat.new();chassis.add_child(seat);seat.setup(row,source,false)
 var c:Vector3=CENTRES[slot]
 seat.position=Vector3(c.x,c.y+.085-.075*seat.size_factor,c.z+.045)
 seat.rotation.y=PI;seat.set_meta(&"school_minibus_slot",slot);seat.freeze_cabin_pose()
 var wrist_y:float=c.y+.20
 # Feet in real clear floor strips, hands in own lap. The underlying
 # articulated child mesh and its limb lengths are retained.
 var spread:=.085
 var foot_z:float=c.z-.29
 Fit.limb(chassis,seat.rig,"L Thigh","L Calf","L Foot",Vector3(c.x-spread,.83,foot_z),Vector3(-.10,.85,-.78))
 Fit.limb(chassis,seat.rig,"R Thigh","R Calf","R Foot",Vector3(c.x+spread,.83,foot_z),Vector3(.10,.85,-.78))
 Fit.limb(chassis,seat.rig,"L UpperArm","L Forearm","L Hand",Vector3(c.x-.090,wrist_y,c.z-.13),Vector3(-.45,-.8,.1))
 Fit.limb(chassis,seat.rig,"R UpperArm","R Forearm","R Hand",Vector3(c.x+.090,wrist_y,c.z-.13),Vector3(.45,-.8,.1))
 return seat
