extends "res://qa/yozgand_three_lan_peer.gd"
## Run host, guest1 and guest2. Guest1 drives car 1; guest2 takes its rear-right
## seat. The host has never occupied or reserved either seat in that car.
func scenario()->void:
	if role=="host":
		verify(await tap("FriendButton") and await tap("HostButton"),"host creates a three-person lobby")
		mark("listen",true)
		if not await wait(func()->bool:return game.lan.guest_count()==2,35.):verify(false,"both guests entered");return
		verify(await tap("LobbyStartButton"),"host starts")
	elif role=="guest1":
		if not await wait(func()->bool:return has_mark("listen"),22.):verify(false,"host listening");return
		verify(await enter_address(),"first guest connects")
		verify(await wait(func()->bool:return game.lan.phase=="lobby" or joined(),20.),"first guest admitted")
		mark("first",true)
	else:
		if not await wait(func()->bool:return has_mark("first"),25.):verify(false,"stable second slot");return
		verify(await enter_address(),"second guest connects")
	var loaded:=await wait(func()->bool:return joined() and game.lan.room_player_count()==3 and is_instance_valid(game.session.fleet) and game.session.fleet.parking_ready and game.session.fleet.cars.size()==4 and game.lan.received_car_snapshots>=2,75.)
	verify(loaded,"three live districts reached playing")
	if not loaded:return
	var f:Node3D=game.session.fleet
	var lan:Node=game.lan
	var car:RigidBody3D=f.cars[1]
	mark(role+"-loaded",true)
	if not await wait(func()->bool:return has_mark("host-loaded") and has_mark("guest1-loaded") and has_mark("guest2-loaded"),20.):verify(false,"all districts open");return
	if role=="guest1":
		var hit:Dictionary=f._ground(Vector2(-167.,-53.))
		if hit.is_empty():verify(false,"test clearing");return
		car.global_transform=Transform3D(Basis(Vector3.UP,-PI*.5),hit.position+Vector3.UP*.45)
		car.resume_after_recovery(car.global_position)
		await approach(f,car,0)
		verify(await control_tap(&"context") and f.is_driver(),"guest drives own car")
		mark_position("driver-in",car.global_position)
	if role=="guest2":
		if not await wait(func()->bool:return has_mark("driver-in") and Vector2(car.global_position.x,car.global_position.z).distance_to(Vector2(get_position("driver-in").x,get_position("driver-in").z))<.4 and f._peer_car_can_board(1),18.):verify(false,"owner car delivered");return
		await approach(f,car,3)
		verify(await control_tap(&"context") and await wait(func()->bool:return f.is_friend_passenger() and f.seat_index==3,7.),"guest occupies guest driver's rear-right seat")
		mark("rear-in",true)
	var addresses:=await wait(func()->bool:return has_mark("rear-in") and (role=="guest1" or int(lan._avatars[1].get("seat_code",-1))==4) and (role=="guest2" or int(lan._avatars[2].get("seat_code",-1))==7),14.)
	verify(addresses,"owner and rider slot both match")
	if not addresses:return
	mark(role+"-ready",true)
	if not await wait(func()->bool:return has_mark("host-ready") and has_mark("guest1-ready") and has_mark("guest2-ready"),15.):verify(false,"all ready");return
	var start:=Time.get_ticks_usec()
	var origin:=car.global_position
	var frames_checked:=0
	var inverted:=0
	var drift:=0.
	var angle:=0.
	if role=="guest1":f.set_physics_process(false);car.freeze=true
	while Time.get_ticks_usec()-start<4000000:
		if role=="guest1":
			var t:=float(Time.get_ticks_usec()-start)/1000000.
			car.global_transform=Transform3D(Basis(Vector3.UP,.38)*Basis(Vector3.RIGHT,.17)*Basis(Vector3.BACK,minf(PI,t*PI*.75)),origin+Vector3(.85,0,.52).normalized()*60.*t)
		for slot:int in [1,2]:
			if slot==lan.local_slot:continue
			var expected:Transform3D=car.global_transform*f.seat_local_visual_frame(car,0 if slot==1 else 3)
			var actual:Transform3D=lan._avatars[slot].visual.global_transform
			drift=maxf(drift,actual.origin.distance_to(expected.origin))
			angle=maxf(angle,actual.basis.orthonormalized().get_rotation_quaternion().angle_to(expected.basis.orthonormalized().get_rotation_quaternion()))
			frames_checked+=1
			if car.global_basis.y.y<-.70:inverted+=1
		await process_frame
	verify(frames_checked>=12 and inverted>=4 and drift<.008 and angle<.012,"remote and third-party seat follow moving, upside-down guest chassis")
	print("LAN_THIRD_METRIC role=",role," samples=",frames_checked," inverted=",inverted," max_position_m=",drift," max_rotation_rad=",angle)
	mark(role+"-done",true)
	await wait(func()->bool:return has_mark("host-done") and has_mark("guest1-done") and has_mark("guest2-done"),8.)
