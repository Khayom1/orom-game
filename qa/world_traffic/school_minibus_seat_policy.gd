extends SceneTree
const Book=preload("res://game/yozgand/school_taxi_register.gd")
const Bus=preload("res://game/yozgand/school_minibus_cabin.gd")
const Data=preload("res://game/people/roster.json")
var checks:=0
var fails:=0
func _initialize():run.call_deferred()
func ck(ok:bool,msg:String)->void:
 checks+=1
 if not ok:fails+=1;printerr("FAIL ",msg)
func run():
 for row:Dictionary in Data.data:
  var child:bool=int(row.age)<18 or row.category in ["student","pre_school"]
  ck(Book.allowed_seat(row,0)==not child,"sedan front "+String(row.id))
  for i in [1,2,3]:ck(Book.allowed_seat(row,i),"sedan rear "+String(row.id))
  ck(not Book.allowed_seat(row,-1) and not Book.allowed_seat(row,4),"invalid sedan slot")
  for i in 6:ck(Bus.allowed(row,i)==(row.category=="student" and int(row.age)<18),"actual bus slots only pupil")
  ck(not Bus.allowed(row,-1) and not Bus.allowed(row,6),"invalid bus slot")
 var shape=load("res://assets/traffic_fleet/mercedes_sprinter_near.scn").instantiate() as Node3D
 root.add_child(shape);await process_frame
 var kids=[]
 for p in Data.data:
  if p.category=="student" and p.age<13:kids.append(p)
  if kids.size()==6:break
 var made=[]
 for i in 6:
  var row:Dictionary=kids[i]
  var source=load("res://game/people/rigs/"+String(row.art)+"_LOD1.scn") as PackedScene
  var seat=Bus.mount(shape,row,source,i)
  if seat==null:ck(false,"bus pupil seat null");continue
  made.append(seat)
  var head:int=seat.rig.find_bone("Bip01 Head")
  var hip:int=seat.rig.find_bone("Bip01 Pelvis")
  var h:Vector3=shape.to_local(seat.rig.to_global(seat.rig.get_bone_global_pose(head).origin))
  var p:Vector3=shape.to_local(seat.rig.to_global(seat.rig.get_bone_global_pose(hip).origin))
  var l:Vector3=shape.to_local(seat.rig.to_global(seat.rig.get_bone_global_pose(seat.rig.find_bone("Bip01 L Foot")).origin))
  var r:Vector3=shape.to_local(seat.rig.to_global(seat.rig.get_bone_global_pose(seat.rig.find_bone("Bip01 R Foot")).origin))
  print("BUS SEAT ",i," id=",row.id," hip=",p," head=",h," feet=",l," ",r," scale=",seat.size_factor)
  ck(p.z>-.3 and p.y>=.99 and p.y<1.18,"pelvis over actual rear cushion")
  ck(h.y<2.35 and h.y>1.10 and absf(h.x)<.82,"head within rear cabin")
  ck(l.y>.72 and r.y>.72 and l.y<1.10 and r.y<1.10,"feet above actual .73m floor")
  ck(seat.get_parent()==shape and seat.get_meta(&"school_minibus_slot")==i and seat.settled,"named articulated rear occupant rigid parent")
 # Chassis transform includes roll, translation. Every local seat remains
 # rigidly attached; there is no independently upright NPC.
 shape.position=Vector3(20,3,-15);shape.rotation.z=PI
 await process_frame
 for j in made.size():
  var s:Node3D=made[j]
  ck(s.global_position.distance_to(shape.to_global(s.position))<.00001,"roll/translation attachment")
 print("BUS_SEAT_POLICY ",checks-fails,"/",checks," roster=",Data.data.size()," actual rear passengers=",made.size())
 quit(1 if fails else 0)
