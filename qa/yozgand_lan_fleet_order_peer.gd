extends "res://qa/yozgand_lan_passenger_brake_peer.gd"
## Actual phone UI, native off-road delivery, and two ENet processes. Host
## cycles every model; guest then orders a different model back to the host.
const RC:=preload("res://game/yozgand/lan_vehicle_catalog.gd")
func car_round(owner:String,_seat:int)->void:
	if not await wait(func():return game.mount_stage=="ready" and not game._loading and not game.menu.visible,12.):verify(false,"actual menu-to-game handoff completed");return
	var s:CanvasLayer=game.session
	var f:Node=s.fleet
	var slot:=0 if owner=="host" else 1
	var models:Array=RC.MODELS if owner=="host" else ["bmw_m5_cs"]
	var other_slot:=1-slot
	var original_other:RigidBody3D=f.cars[other_slot]
	var buttons:Dictionary={}
	if role==owner:
		var a:CharacterBody3D=s.visitor
		var base:=a.global_position
		# Find a real accessible field, using the same production search; test
		# relocation of actor only avoids making human testers walk between cars.
		var found:=false
		for ring:float in [0.,12.,35.,65.,105.]:
			if found:break
			for ang:float in [0.,60.,120.,180.,240.,300.]:
				var point:=base+Basis(Vector3.UP,deg_to_rad(ang)).z*ring
				point.y=s.world.visit_floor_at(point.x,point.z)+.07
				if not s.world.valid_visit_position(point):continue
				a.global_position=point;a.last_safe_position=point;a.reset_motion()
				for i in 4:await physics_frame
				if not f.orders.find_delivery(a.global_position,a.yaw,Vector3(2.43,2.9,6.4),f.cars[slot],"mercedes_sprinter").is_empty():found=true;break
		verify(found,"actual accessible delivery ground")
		s.handset.toggle();await frames(8)
		var phone:Node=s.handset.phone
		if not is_instance_valid(phone):verify(false,"actual handset");return
		phone.ui.open_app("cars")
		var ready:Array=phone.ui.content.find_children("*","Button",true,false).filter(func(b:Button):return b.text=="Фармоиш" and not b.disabled)
		var rows:Array=f.orders.rows()
		verify(ready.size()==11 and rows.size()==11,"eleven enabled real phone buttons in LAN")
		if ready.size()!=rows.size():return
		for i in rows.size():buttons[rows[i].model_key]=ready[i]
	for model:String in models:
		var key:="%s-%s"%[owner,model]
		if role==owner:
			if not buttons.has(model):verify(false,"button "+model);return
			if role=="guest":await sleep_real(5.1)
			# Host burst is local; test clears the handset debounce, never creation
			# validation or a network sender's server-side model-rate limits.
			f.orders.next_request=0
			buttons[model].pressed.emit()
			if not await wait(func():return f.orders.pending.is_empty() and "омад" in f.orders.status and f.cars[slot].model_key==model,6.):
				verify(false,key+" delivery: "+f.orders.status);return
			var car:RigidBody3D=f.cars[slot]
			var tag:int=car.get_meta("room_tag",-1)
			verify(RC.valid(tag) and f.cars.size()==4 and int(car.get_meta("initial_slot"))==slot,key+" one owner body, no clone")
			mark(key+"-ordered",tag)
			if not await wait(func():return has_mark(key+"-seen"),16.):verify(false,"remote saw "+key);return
		else:
			if not await wait(func():return has_mark(key+"-ordered"),32.):verify(false,"owner placed "+key);return
			var expected:=int(JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(key+"-ordered"))))
			var synced:=await wait(func():return f.cars[slot].model_key==model and int(f.cars[slot].get_meta("room_tag",-1))==expected,10.)
			verify(synced and f.cars.size()==4 and f.cars[other_slot]==original_other and f.cars[slot].freeze,key+" actual frozen peer car, other owner's slot unchanged")
			mark(key+"-seen",synced)
	if role==owner:s.handset.toggle();await frames(3)
func disconnect_round()->void:
	var f:Node=game.session.fleet
	var original:RigidBody3D=f.cars[1]
	var expected:int=original.get_meta("room_tag",-1)
	var pos:=original.global_position
	if role=="host":
		verify(await wait(func():return has_mark("guest-returning") and not game.lan.phone_ready(),15.),"previous guest left host world")
		mark("host-rejoin",true)
		verify(await wait(func():return game.lan.phone_ready() and has_mark("guest-restored"),90.),"same authorized guest returned")
		verify(f.cars.size()==4 and f.cars[1].model_key=="bmw_m5_cs" and f.cars[1].get_meta("room_tag")==expected,"no phantom car after guest rejoined")
		mark("host-done",true)
		await wait(func():return has_mark("guest-done"),10.)
	else:
		mark("guest-returning",true)
		game.return_to_menu()
		if not await wait(func():return game.menu.visible and has_mark("host-rejoin"),22.):verify(false,"guest returned to title");return
		verify(await tap("FriendButton"),"guest reopens actual friends menu")
		var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
		input.text=address
		verify(await tap("JoinButton"),"guest reconnects using original ticket")
		var mounted:=await wait(func():return is_instance_valid(game.session) and game.session.active() and game.lan.phase=="playing" and game.lan.phone_ready() and game.mount_stage=="ready" and not game._loading and not game.menu.visible,70.)
		verify(mounted,"guest remounted actual room")
		if mounted:
			var restored:RigidBody3D=game.session.fleet.cars[1]
			verify(restored.model_key=="bmw_m5_cs" and int(restored.get_meta("room_tag",-1))==expected and restored.global_position.distance_to(pos)<.3,"rejoined owner restored selected BMW at its actual delivery location")
		mark("guest-restored",mounted)
		await wait(func():return has_mark("host-done"),10.)
		mark("guest-done",true)
