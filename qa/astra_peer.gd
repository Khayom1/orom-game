extends "res://qa/yozgand_three_lan_peer.gd"
## Three native processes. Use fresh per-run directory and separate user data.
## -- host DIR [127.0.0.1|code] PORT   and -- guest1 / guest2 DIR [same] PORT
func scenario()->void:
	var code:=address=="code"
	var host:=role=="host"
	if host:
		if code:
			verify(await tap("CodeFriendButton") and await tap("CodeHostButton"),"room creation")
			if not await wait(func():return is_instance_valid(button("LobbyStartButton")),18.):
				verify(false,"WSS lobby")
				return
			var field:LineEdit=game.menu.find_child("CodeLobbyInvite",true,false)
			mark("invite",field.text)
		else:
			verify(await tap("FriendButton") and await tap("HostButton"),"LAN lobby")
			mark("listen",true)
	else:
		if role=="guest2":
			await wait(func():return has_mark("first"),55.)
		if code:
			if not await wait(func():return has_mark("invite"),22.):
				verify(false,"room invite")
				return
			verify(await tap("CodeFriendButton"),"open join menu")
			var field:LineEdit=game.menu.find_child("CodeJoinField",true,false)
			field.text=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("invite")))
			verify(await tap("CodeJoinButton"),"join by code")
		else:
			await wait(func():return has_mark("listen"),10.)
			verify(await enter_address(),"LAN join")
	if role=="guest1":
		if await wait(func():return game.lan.phase=="lobby",42.):mark("first",true)
	if host:
		if not await wait(func():return game.lan.guest_count()==2,75.):
			verify(false,"guest admission")
			return
		verify(await tap("LobbyStartButton"),"start")
	if not await wait(func():return joined() and is_instance_valid(game.session.fleet) and game.session.fleet.parking_ready and game.lan.received_car_snapshots>2,65.):
		verify(false,"district peers ready")
		return
	var f:Node3D=game.session.fleet
	var slot:=["host","guest1","guest2"].find(role)
	verify(game.lan.room_mode==code and f._own_lan_car()==slot,"expected transport and distinct car owners")
	verify(f.cars.size()==4, "three player seats coexist with four physical vehicles")
	if f.cars.size()!=4:return
	var spare:RigidBody3D=f.cars[3]
	verify(spare.model_key=="toyota_corolla_s_2012" and spare.freeze,"fourth bay is the parked spare Corolla")
	await approach(f,spare,0)
	verify(f.selected!=spare and f.current!=spare and not f.is_driver(),"the spare does not grant unsynchronized driver authority")
	for i in 3:
		var car:RigidBody3D=f.cars[i]
		var tag:=str(i)
		if slot==i:
			await approach(f,car,0)
			verify(await control_tap(&"context") and f.is_driver() and f.current==car,"driver seated "+tag)
			if not f.is_driver():return
			mark_position("seated"+tag,car.global_position)
			verify(await wait(func():return has_mark("denied"+tag+str((i+1)%3)) and has_mark("denied"+tag+str((i+2)%3)),18.) and f.is_driver() and f.current==car,"original driver retained "+tag)
			await control_tap(&"exit_vehicle")
			verify(not f.aboard,"owner exits "+tag)
			mark("left"+tag,true)
		else:
			if not await wait(func():return has_mark("seated"+tag) and car.global_position.distance_to(get_position("seated"+tag))<.45,15.):
				verify(false,"seated owner snapshot "+tag)
				return
			await approach(f,car,0)
			verify(f._peer_car_can_board(i) and f._can_reach_handle(car,0,game.session.visitor.global_position),"stationary peer car and reachable driver handle "+tag)
			verify(f.selected!=car or f.selected_seat!=0,"no occupied driver prompt "+tag)
			await control_tap(&"context")
			await sleep_real(.35)
			verify(not f.is_driver() and not f.aboard and car.freeze,"second driver excluded "+tag)
			mark("denied"+tag+str(slot),true)
			await wait(func():return has_mark("left"+tag),10.)
	mark(role+"done",true)
	verify(await wait(func():return has_mark("hostdone") and has_mark("guest1done") and has_mark("guest2done"),8.),"three clients finished")
	await sleep_real(.35)
