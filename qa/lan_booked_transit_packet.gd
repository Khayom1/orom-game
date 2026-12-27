extends SceneTree
const Packet:=preload("res://game/yozgand/room_transit_packet.gd")
const People:=preload("res://game/people/district_schedule.gd")
const Walk:=preload("res://game/yozgand/room_transit_walkers.gd")
const Book:=preload("res://game/yozgand/school_taxi_register.gd")
var count:=0
var failed:=0
func ck(v:bool,why:String)->void:
	count+=1
	if not v:failed+=1;printerr(why)
func _initialize()->void:
	var lookup:={};for i in People.PEOPLE.data.size():lookup[People.PEOPLE.data[i].id]=i
	var mask:=PackedByteArray();mask.resize(Packet.mask_bytes())
	var ids:=PackedByteArray();ids.resize(6);ids.fill(255)
	for i in 6:
		var n:int=lookup[Book.MINIBUS_PUPILS[i]];ids[i]=n;mask[n>>3]|=1<<(n%8)
	var pose:=Transform3D(Basis.from_euler(Vector3(.12,-1.9,.07)),Vector3(-105.,11.,360.))
	var wire:=Packet.make([[10,2,pose,11.58,ids]],mask,65535)
	var rx:=Packet.read(wire);ck(not rx.is_empty(),"frame decodes")
	if not rx.is_empty():
		ck(rx.mask==mask and rx.seq==65535 and rx.rows.size()==1,"sequence and same six leased IDs")
		var row:Array=rx.rows[0];ck(row[0]==10 and row[1]==2 and absf(row[3]-11.58)<.01,"real Sprinter service slot, direction, speed")
		ck(row[2].origin.is_equal_approx(pose.origin) and row[2].basis.get_rotation_quaternion().angle_to(pose.basis.get_rotation_quaternion())<.002,"chassis pitch, roll, yaw and position preserved")
		for k in 6:ck(People.PEOPLE.data[row[4][k]].id==Book.MINIBUS_PUPILS[k],"exact named pupil retains original measured slot %s"%k)
	ck(Packet.read(Packet.make([],mask,0)).rows.is_empty(),"empty observation clears stale cars without clearing legitimate leases")
	var adult:=PackedByteArray([lookup[Book.DRIVERS[1]],255,255,255,255,255])
	ck(not Packet.read(Packet.make([[1,0,pose,0.,adult]],mask,1)).is_empty(),"another adult can occupy front taxi seat")
	adult[0]=ids[0]
	ck(Packet.read(Packet.make([[1,0,pose,0.,adult]],mask,2)).is_empty(),"child is never placed in taxi front passenger slot")
	var row:=[lookup[Book.MINIBUS_PUPILS[0]],Vector3(3.25,9.,-203.),1.205,true,2]
	var f:=Walk.make([row],65535);var walk:=Walk.read(f)
	ck(walk.seq==65535 and walk.rows.size()==1,"bounded foot witness frame")
	ck(walk.rows[0][0]==Book.MINIBUS_PUPILS[0] and walk.rows[0][1]==row[1] and absf(walk.rows[0][2]-1.205)<.001 and walk.rows[0][3] and walk.rows[0][4]=="school_walk","footstep identity, pose, facing and activity preserved")
	ck(Walk.read(Walk.make([row,row],2)).is_empty(),"two foot poses for one resident rejected")
	ck(Walk.read(Walk.make([],0)).rows.is_empty(),"empty foot observation clears visible walkers")
	print("ROOM_TRANSIT_PACKET ",count-failed,"/",count);quit(int(failed>0))
