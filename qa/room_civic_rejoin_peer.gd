extends "res://qa/room_civic_code_peer.gd"
## Deliberately close only the QA guest's local WSS transport while two ordinary
## rooms are live. Rejoin via the same invite/Android profile, not a game reload
## on the host. This is a controlled-link functional lifecycle check.
func compare()->void:
	var net:Node=game.lan;var old_world:=map.get_instance_id();var me:int=net.local_slot
	var wire=net._civic
	if not check(await wait_for(func()->bool:return wire.minutes()>=0. and (wire.features()&15)==15,15.),"first session negotiated compatible civilian content"):return
	var old_clock:float=wire.minutes()
	if role=="host":
		if not check(await wait_for(func()->bool:return net._invites.has(1) and net._invites[1].checkpoint.size()>0,14.),"host received real guest checkpoint before signal loss"):return
		mark("drop-ok",true)
		if not check(await wait_for(func()->bool:return net.room_player_count()==1 and net._avatars.is_empty() and wire.peers.is_empty(),26.),"lost guest, visual actor, capabilities and interest are removed from live room"):return
		check(map.get_instance_id()==old_world and net.phase=="playing" and not net.voice._capturing,"host stays in original world without activating a mic")
		mark("host-ready-again",true)
		if not check(await wait_for(func()->bool:return net.room_player_count()==2 and net.phone_ready() and wire.peers.size()==1 and net._avatars.size()==1,65.),"returning guest reclaims a single authority and civilian feed"):return
	else:
		if not check(await wait_for(func()->bool:return seen("drop-ok"),15.),"checkpoint safely reached host"):return
		var before:=actor.global_position
		var invite:String=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("qa-private-invite")))
		net._rtc_room.signaling.close(1000,"QA local disconnect")
		if not check(await wait_for(func()->bool:return game.session==null and game.menu.visible and net.role.is_empty() and wire.minutes()<0.,25.),"connection loss returns to usable Internet menu; previous civic clock revoked"):return
		var status:=game.menu.find_child("MenuStatus",true,false) as Label
		check(is_instance_valid(status) and not status.text.is_empty(),"user gets a visible reconnect reason")
		if not check(await wait_for(func()->bool:return seen("host-ready-again"),22.),"same host kept the room reservation"):return
		var field:=game.menu.find_child("CodeJoinField",true,false) as LineEdit
		if not is_instance_valid(field):
			if not check(await tap("CodeFriendButton"),"reopen Internet join screen"):return
			field=game.menu.find_child("CodeJoinField",true,false) as LineEdit
		field.text=invite
		if not check(await tap("CodeJoinButton"),"rejoin using the same full room code from the actual menu"):return
		if not check(await wait_for(func()->bool:return game.session and game.session.active() and net.phase=="playing" and net.received_snapshots>2 and wire.minutes()>=0.,65.),"new world mounts, receives real peer poses and synchronizes current host time"):return
		s=game.session;actor=s.visitor;map=s.world
		check(net.local_slot==me and map.get_instance_id()!=old_world and actor.global_position.distance_to(before)<2.2,"same logical guest and restored supported position after abrupt loss")
	check(net.phase=="playing" and wire.minutes()>old_clock and net.room_player_count()==2 and s.fleet.cars.size()==4,"same continuous host day, two distinct players and intact original four-car fleet")
	mark(role+"-rejoin-pass",true)
	await wait_for(func()->bool:return seen(("guest" if role=="host" else "host")+"-rejoin-pass"),15.)
