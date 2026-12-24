extends "res://qa/yozgand_lan_passenger_brake_peer.gd"
## Native two-process ENet verification of both skin transforms under an authored
## repeatable 60 m/s roll trajectory. This is a replication test, not a crash simulation.
func car_round(owner:String,seat:int)->void:
	if owner!="host":return
	var f:Node3D=game.session.fleet
	var lan:Node=game.lan
	var auto:RigidBody3D=f.cars[0]
	if role=="host":
		var hit:Dictionary=f._ground(Vector2(-167.,-53.))
		if hit.is_empty():verify(false,"test clearing has ground");return
		var initial:=Transform3D(Basis(Vector3.UP,-PI*.5),hit.position+Vector3.UP*.45)
		auto.global_transform=initial
		auto.resume_after_recovery(initial.origin)
		await approach(f,auto,0)
		verify(await control_tap(&"context") and f.is_driver(),"live host occupies driver door")
		mark("owner-ready",[auto.global_position.x,auto.global_position.z])
	else:
		if not await wait(func()->bool:return has_mark("owner-ready"),15.):verify(false,"driver waiting");return
		var goal:Array=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("owner-ready")))
		if not await wait(func()->bool:return Vector2(auto.global_position.x,auto.global_position.z).distance_to(Vector2(goal[0],goal[1]))<.40 and f._peer_car_can_board(0),10.):verify(false,"actual host location reached");return
		await approach(f,auto,seat)
		verify(await control_tap(&"context"),"guest taps actual car door")
		verify(await wait(func()->bool:return f.is_friend_passenger() and f.seat_index==seat,7.),"host-authorized cabin seat")
		mark("rider-ready",true)
	var remote_slot:=1 if role=="host" else 0
	var remote_seat:=seat if role=="host" else 0
	var full_address:=await wait(func()->bool:return has_mark("rider-ready") and int(lan._avatars[remote_slot].get("seat_code",-1))==remote_seat,10.)
	verify(full_address,"full seat address crossed the real transport")
	if not full_address:return
	mark(role+"-armed",true)
	if not await wait(func()->bool:return has_mark(other()+"-armed"),8.):verify(false,"both sampler processes ready");return
	if role=="host":
		# Freeze real physics purely to inject a repeatable rolled chassis pose;
		# normal LAN send, reservation, animation and remote interpolation run.
		f.set_physics_process(false);auto.freeze=true
		var origin:=auto.global_position
		var forward:=Vector3(.85,0,.52).normalized()
		var started:=Time.get_ticks_usec()
		while Time.get_ticks_usec()-started<3600000:
			var t:=float(Time.get_ticks_usec()-started)/1000000.
			var roll:=minf(PI,t*PI*.75)
			var tilt:=Basis(Vector3.UP,.38)*Basis(Vector3.RIGHT,.17)*Basis(Vector3.BACK,roll)
			auto.global_transform=Transform3D(tilt,origin+forward*(60.*t))
			measure(lan,f,auto,remote_slot,remote_seat)
			await process_frame
		mark("sweep-complete",true)
		await wait(func()->bool:return has_mark("guest-measured"),6.)
	else:
		var started:=Time.get_ticks_msec()
		while Time.get_ticks_msec()-started<7000 and not has_mark("sweep-complete"):
			measure(lan,f,auto,remote_slot,remote_seat)
			await process_frame
		await sleep_real(.15)
		measure(lan,f,auto,remote_slot,remote_seat)
		mark("guest-measured",true)
	verify(samples>=12,"sampled real mounted peer visual on moving chassis")
	verify(inverted>=4,"remote measured upside-down seat")
	verify(max_offset<.008 and max_angle<.012,"remote skin stayed fixed to displayed seat, no second interpolation")
	print("LAN_CABIN_METRIC role=",role," samples=",samples," inverted=",inverted," max_position_m=",max_offset," max_rotation_rad=",max_angle," car_frames=",lan.received_car_snapshots)
	mark(role+"-measured",true)
	await wait(func()->bool:return has_mark(other()+"-measured"),4.)

var max_offset:=0.
var max_angle:=0.
var samples:=0
var inverted:=0
func measure(lan:Node,f:Node3D,car:RigidBody3D,remote_slot:int,seat:int)->void:
	var row:Dictionary=lan._avatars[remote_slot]
	var expected:Transform3D=car.global_transform*f.seat_local_visual_frame(car,seat)
	var actual:Transform3D=row.visual.global_transform
	max_offset=maxf(max_offset,actual.origin.distance_to(expected.origin))
	max_angle=maxf(max_angle,actual.basis.orthonormalized().get_rotation_quaternion().angle_to(expected.basis.orthonormalized().get_rotation_quaternion()))
	samples+=1
	if car.global_basis.y.y<-.70:inverted+=1

func disconnect_round()->void:
	pass
