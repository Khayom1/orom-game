extends "res://qa/yozgand_lan_passenger_brake_peer.gd"
## Mixed-version network smoke. Launch one process per checkout; the baseline
## must be the original unmodified district_lan.gd, then swap host and guest.
func car_round(owner:String,_seat:int)->void:
	if owner!="host":return
	var net:Node=game.lan
	var remote:=1 if role=="host" else 0
	var original:=not "_seat_wire_host" in net
	var before:int=net.received_car_snapshots
	verify(await wait(func()->bool:return net.received_car_snapshots>=before+2 and int(net._avatars[remote].seq)>5,9.),"actual v12 frames continue in both directions")
	var capability:=false
	if not original:
		if role=="host":capability=bool(net._links[net._link_for(remote)].get("seat_wire",false))
		else:capability=net._seat_wire_host
	verify(not capability,"baseline peer never negotiated extension")
	print("LAN_MIXED_METRIC role=",role," original=",original," car_frames=",net.received_car_snapshots," pose_seq=",net._avatars[remote].seq," extension=",capability)
	mark(role+"-mixed",true)
	await wait(func()->bool:return has_mark(other()+"-mixed"),12.)

func disconnect_round()->void:
	pass
