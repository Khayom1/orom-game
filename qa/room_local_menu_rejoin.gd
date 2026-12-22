extends "res://qa/room_civic_peer.gd"
## Private ENet, two stock processes, no broker and no artificial timeout.
## Leave and rejoin twice using the game's controls. Actor/cars/room ownership
## are validated; this is not a phone or public carrier networking test.
func touch_any(key:String)->bool:
	await frames(2)
	var b:=game.find_child(key,true,false) as BaseButton
	if not is_instance_valid(b) or b.disabled or not b.is_visible_in_tree():return false
	var pos:=root.get_final_transform()*b.get_global_rect().get_center()
	for down in [true,false]:
		var ev:=InputEventScreenTouch.new();ev.index=0;ev.position=pos;ev.pressed=down
		Input.parse_input_event(ev);Input.flush_buffered_events();await frames(2)
	return true

func ready_pair()->bool:
	var net:Node=game.lan
	return is_instance_valid(game.session) and net.phase=="playing" and net.room_player_count()==2 and net.phone_ready() and net._avatars.size()==1 and is_instance_valid(net.remote_actor) and net.received_car_snapshots>1 and net.received_snapshots>2

func compare()->void:
	var net:Node=game.lan
	var host_world:=map.get_instance_id()
	var logical:int=net.local_slot
	if not check(await wait_for(ready_pair,30.),"first session has one peer and real player/car snapshots"):return
	for round_id in 2:
		var tag:="round-%d-"%round_id
		var previous_actor:int=net.remote_actor.get_instance_id()
		if role=="host":
			mark(tag+"leave",true)
			if not check(await wait_for(func()->bool:return net._avatars.is_empty() and not is_instance_valid(net.remote_actor) and net.room_player_count()==1,30.),"departed guest and its native replica retired"):return
			check(net.phase=="playing" and map.get_instance_id()==host_world and not net.voice._capturing,"same host world remains live with voice inactive")
			mark(tag+"cleared",true)
		else:
			if not check(await wait_for(func()->bool:return seen(tag+"leave"),15.),"host ready to observe exit"):return
			if not check(await touch_any("VisitMenu") and await touch_any("ReturnDistrictTitle"),"guest leaves through stock menu buttons"):return
			if not check(await wait_for(func()->bool:return not is_instance_valid(game.session) and game.menu.visible and net.role.is_empty(),15.),"ordinary title and prior world unmounted"):return
			if not check(await wait_for(func()->bool:return seen(tag+"cleared"),30.),"host confirmed a clean exit"):return
			if not check(await tap("FriendButton"),"guest reopens local Friends screen"):return
			var field:=game.menu.find_child("HostAddress",true,false) as LineEdit
			if not check(is_instance_valid(field),"guest can enter LAN address"):return
			field.text="127.0.0.1"
			if not check(await tap("JoinButton"),"rejoin same running room using stock button"):return
		if not check(await wait_for(ready_pair,85.),"new counterpart and streams ready"):return
		s=game.session;map=s.world;actor=s.visitor;controls=s.visit_controls
		check(s.fleet.cars.size()==4 and net.local_slot==logical and net.remote_actor.get_instance_id()!=previous_actor,"four original cars, original logical slot and genuinely new remote actor")
		if role=="host":check(map.get_instance_id()==host_world,"host never reset the district")
		mark(tag+role+"-ready",true)
		if not check(await wait_for(func()->bool:return seen(tag+("guest" if role=="host" else "host")+"-ready"),20.),"both independently saw recovered room"):return
