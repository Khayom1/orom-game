extends SceneTree
const Steering:=preload("res://game/yozgand/district_peer_steering.gd")
const Net:=preload("res://game/yozgand/district_lan.gd")
const Dock:=preload("res://game/yozgand/district_mountable_phone.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(label)
func _initialize()->void:
	var n:=Net.new()
	var land:=Node3D.new();n._world=land
	for flags in 32:
		if not Net.valid_car_flags(flags,true):continue
		for tick in [-1000,-500,-1,0,64,737,1000]:
			var wheel:=float(tick)/1000.
			var packet:=Steering.pack_angle(flags,wheel)
			check(n._car_valid(Vector3.ZERO,.1,Vector3.ZERO,packet,2300.,.2,true,true),"capable peers accept steady driver")
			check((packet&31)==flags,"headlights/brakes/ignition/active unchanged")
			check(Steering.wire_flags(packet,true,false)==flags,"no high steering bits sent to lamp-only peer")
			check(Steering.wire_flags(packet,false,true)==Net.legacy_car_flags(flags),"legacy lamp packet retained")
			if flags&1:
				check(absf(Steering.decode_angle(packet)-wheel)<=.5/127.+.00001,"half-step angle error bound")
				check(not n._car_valid(Vector3.ZERO,.1,Vector3.ZERO,packet,2300.,.2,true,false),"unnegotiated high bits rejected")
			else:check(packet==flags,"parked cadence and payload unchanged")
	for bad in [-1,32,64,8192,16353,16384,65535]:
		check(not Steering.valid(bad,true),"impossible flags rejected")
	var phone:=Dock.new();var glass:=MeshInstance3D.new()
	phone.is_open=true;phone.cabin_glass=glass
	check(phone.public_handset_pose()==Dock.PUBLIC_POCKET,"mounted BMW screen never advertises a second handheld phone")
	phone.cabin_glass=null
	check(phone.public_handset_pose()==Dock.PUBLIC_HAND,"hand gesture visible outside dock")
	for weight in 16:
		check(n._pose_valid(Vector3.ZERO,0.,Vector3.ZERO,4|(weight<<Net.CROUCH_SHIFT)),"valid crouch weight")
	for illegal in [1,2,8,16,24]:
		check(not n._pose_valid(Vector3.ZERO,0.,Vector3.ZERO,illegal|Net.CROUCH_MASK),"incompatible crouch posture")
	check(not n._pose_valid(Vector3.ZERO,0.,Vector3.ZERO,1<<18),"unknown pose bits rejected")
	phone.free();glass.free();n.free();land.free()
	print("LAN_DRIVER_POSE_CODEC ",checks-failures,"/",checks)
	quit(1 if failures else 0)
