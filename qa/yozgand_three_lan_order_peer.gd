extends "res://qa/yozgand_three_lan_peer.gd"
## Actual three-player ENet room, actual handset app/button, three independent
## owner slot replacements, verified on both observer devices and sender.
const ModelWire:=preload("res://game/yozgand/lan_vehicle_catalog.gd")
const PLAYERS:=["host","guest1","guest2"]
const MODELS:=["porsche_911_gt3_rs","mercedes_sprinter","bmw_m5_cs"]
func scenario()->void:
	if not _joiners_valid():verify(false,"three-client test only");return
	if role=="host":
		verify(await tap("FriendButton") and await tap("HostButton"),"host starts real room")
		mark("host-listening",true)
		if not await wait(func():return game.lan.guest_count()==2,38.):verify(false,"two native guests admitted");return
		verify(await tap("LobbyStartButton"),"host starts three independent worlds")
	elif role=="guest1":
		if not await wait(func():return has_mark("host-listening"),24.):verify(false,"host prepared room");return
		verify(await enter_address(),"first guest joins real room")
		if not await wait(func():return game.lan.phase=="lobby" or joined(),30.):verify(false,"first guest admitted");return
		mark("first-in-lobby",true)
	else:
		if not await wait(func():return has_mark("first-in-lobby"),32.):verify(false,"guest1 entered");return
		verify(await enter_address(),"second guest joins real room")
	var ready:=await wait(func():
		return joined() and game.mount_stage=="ready" and not game._loading and not game.menu.visible and game.lan.room_player_count()==3 and game.lan._avatars.size()==2 and is_instance_valid(game.session.fleet) and game.session.fleet.parking_ready and game.session.fleet.cars.size()==4 and game.lan.received_car_snapshots>=2,100.)
	verify(ready,"independent playable world sees both peers and physical roster")
	if not ready:return
	var s:CanvasLayer=game.session
	var f:Node=s.fleet
	var expected:=PLAYERS.find(role)
	verify(game.lan.local_slot==expected and f.lan_order_slot()==expected,"stable owner slot "+str(expected))
	var spare:RigidBody3D=f.cars[3]
	var spare_id:String=spare.instance_id
	mark(role+"-ready",true)
	if not await wait(func():return _all_have("-ready"),15.):verify(false,"all worlds ready");return
	for slot:int in 3:
		var owner:String=PLAYERS[slot]
		var model:String=MODELS[slot]
		var car:RigidBody3D=f.cars[slot]
		var others:Array=f.cars.duplicate()
		if slot==expected:
			var a:CharacterBody3D=s.visitor
			var base:=a.global_position
			var found:=false
			var row:Dictionary=f.orders._row_for(model)
			var dims:Vector3=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd").get_stage_spec(model).dims
			# Controlled test-only actor relocation. Never bypass the live
			# delivery search, collision checks, phone button or ENet wire.
			for ring:float in [0.,20.,40.,65.,105.]:
				if found:break
				for ang:float in [0.,60.,120.,180.,240.,300.]:
					var point:=base+Basis(Vector3.UP,deg_to_rad(ang+float(slot)*20.)).z*ring
					point.y=s.world.visit_floor_at(point.x,point.z)+.07
					if not s.world.valid_visit_position(point):continue
					a.global_position=point;a.last_safe_position=point;a.reset_motion()
					for i in 4:await physics_frame
					if not f.orders.find_delivery(a.global_position,a.yaw,dims,car,model).is_empty():found=true;break
			verify(found,"native accessible off-road delivery space for "+model)
			s.handset.toggle();await frames(8)
			var phone:Node=s.handset.phone
			if not is_instance_valid(phone):verify(false,"actual handset visible");return
			phone.ui.open_app("cars")
			var buttons:Array=phone.ui.content.find_children("*","Button",true,false).filter(func(b:Button):return b.text=="Фармоиш" and not b.disabled)
			var rows:Array=f.orders.rows()
			var index:=rows.find_custom(func(r:Dictionary):return r.model_key==model)
			verify(buttons.size()==11 and rows.size()==11 and index>=0,"eleven enabled order choices on actual phone")
			if index<0 or buttons.size()!=rows.size():return
			buttons[index].pressed.emit()
			verify(await wait(func():return f.orders.pending.is_empty() and "омад" in f.orders.status and f.cars[slot].model_key==model,8.),"actual phone delivers "+model)
			var actual:RigidBody3D=f.cars[slot]
			verify(actual!=car and int(actual.get_meta("initial_slot",-1))==slot and actual.freeze,"owner still authoritative for replacement")
			mark_position(owner+"-position",actual.global_position)
			mark(owner+"-ordered",actual.get_meta("room_tag",-1))
			s.handset.toggle()
		else:
			if not await wait(func():return has_mark(owner+"-ordered"),30.):verify(false,"owner ordered "+model);return
			var expected_tag:=int(JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(owner+"-ordered"))))
			var endpoint:=get_position(owner+"-position")
			verify(ModelWire.valid(expected_tag),"wire tag in fixed 11-model catalog")
			verify(await wait(func():return f.cars[slot].model_key==model and int(f.cars[slot].get_meta("room_tag",-1))==expected_tag and f.cars[slot].global_position.distance_to(endpoint)<.12,12.),"observer sees actual "+owner+" "+model+" and delivery position")
			verify(f.cars[slot]!=car and f.cars[slot].freeze,"observer owns only frozen proxy")
		var intact:bool=f.cars.size()==4 and f.cars[3]==spare and spare.instance_id==spare_id
		for n in 3:
			if n!=slot:intact=intact and f.cars[n]==others[n]
		verify(intact,"other two owner slots and original spare unchanged after "+model)
		mark(role+"-seen-"+owner,true)
		if not await wait(func():return _all_have("-seen-"+owner),15.):verify(false,"all clients observed "+model);return
	var final:=true
	for i in 3:final=final and f.cars[i].model_key==MODELS[i] and int(f.cars[i].get_meta("initial_slot",-1))==i
	verify(final and f.cars.size()==4,"simultaneous unique Porsche/Sprinter/BMW room fleet")
	mark(role+"-done",true)
	verify(await wait(func():return _all_have("-done"),10.),"all three finish; no task-induced disconnect")
func _joiners_valid()->bool:return PLAYERS.has(role)
func _all_have(suffix:String)->bool:
	for player:String in PLAYERS:
		if not has_mark(player+suffix):return false
	return true
