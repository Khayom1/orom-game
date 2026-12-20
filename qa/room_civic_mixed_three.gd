extends "res://qa/yozgand_three_lan_peer.gd"
## Two current native clients with an unmodified older Android-shaped runtime
## as a late third client. They must shed enhanced scenery without remounting
## current players/cars and restore it after the old player leaves normally.
func ready_count(n:int)->bool:
	return joined() and game.mount_stage=="ready" and game.lan.room_player_count()==n and game.lan._avatars.size()==n-1 and is_instance_valid(game.session.fleet) and game.session.fleet.parking_ready and game.session.fleet.cars.size()==4 and game.lan.received_snapshots>1
func enhanced()->bool:
	if not joined() or not "_civic" in game.lan:return false
	var w=game.lan._civic
	return w.minutes()>0. and (w.features()&17)==17 and is_instance_valid(w.services.folk) and is_instance_valid(w.services.light) and w.services.light._clock!=null
func retired()->bool:
	if not joined():return false
	var w=game.lan._civic
	return w.minutes()<0. and not is_instance_valid(w.services.folk) and not is_instance_valid(w.services.fleet) and w.view.workers.is_empty() and w.services.light._clock==null and w.services.light.mode_button.visible
func menu_tap(name:String)->bool:
	var b:BaseButton=game.find_child(name,true,false) as BaseButton
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	var pt:=root.get_final_transform()*b.get_global_rect().get_center()
	for down:bool in [true,false]:
		var e:=InputEventScreenTouch.new();e.position=pt;e.index=6;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await frames(3)
	return true
func scenario()->void:
	if role=="host":
		verify(await tap("FriendButton") and await tap("HostButton"),"host opens real lobby")
		mark("open",true)
		if not await wait(func()->bool:return game.lan.guest_count()==1,40.):verify(false,"one current member in lobby");return
		verify(await tap("LobbyStartButton"),"host starts original world")
	elif role=="guest1":
		if not await wait(func()->bool:return has_mark("open"),32.):verify(false,"host lobby found");return
		verify(await enter_address(),"current guest enters native lobby")
	else:
		if not await wait(func()->bool:return has_mark("guest1-enhanced") and has_mark("host-enhanced"),125.):verify(false,"both current clients were enhanced before legacy arrival");return
		verify(await enter_address(),"old game joins active current world through stock controls")
		if not await wait(func()->bool:return ready_count(3),80.):verify(false,"old game joined three actual players");return
		verify(game.lan.local_slot==2 and not "_civic" in game.lan and game.lan._avatars.size()==2,"actual legacy application, two visible friends, third slot")
		var n:int=game.lan.received_snapshots
		await sleep_real(2.)
		verify(game.lan.received_snapshots>n,"legacy visitor receives ordinary continuing movement")
		if not await wait(func()->bool:return has_mark("host-mixed") and has_mark("guest1-mixed"),40.):verify(false,"both peers completed compatibility transition");return
		verify(await menu_tap("VisitMenu") and await menu_tap("ReturnDistrictTitle"),"old guest gracefully leaves through normal menu")
		if not await wait(func()->bool:return not joined() and game.menu.visible,25.):verify(false,"legacy visitor returned to title");return
		mark("legacy-left",true);return
	if not await wait(func()->bool:return ready_count(2) and enhanced(),85.):verify(false,"current pair and common timetable ready");return
	var world:Node3D=game.session.world
	var actor:CharacterBody3D=game.session.visitor
	var cars:Array=game.session.fleet.cars.duplicate()
	var prior:float=game.lan._civic.minutes()
	var id:int=game.lan.local_slot
	verify(game.lan._civic.services.light.mode==0 and not game.lan._civic.services.light.mode_button.visible,"shared morning active; no extra gameplay control")
	mark(role+"-enhanced",true)
	if not await wait(func()->bool:return ready_count(3) and retired(),95.):verify(false,"third legacy peer suppresses shared scenery and restores manual sky");return
	verify(game.lan.local_slot==id and world==game.session.world and actor==game.session.visitor and cars==game.session.fleet.cars,"world, player and original cars retain identity in mixed group")
	var n:int=game.lan.received_snapshots;await sleep_real(1.5)
	verify(game.lan.received_snapshots>n and game.lan._avatars.size()==2,"all three keep ordinary player authority without optional crowd")
	mark(role+"-mixed",true)
	if not await wait(func()->bool:return has_mark("legacy-left") and ready_count(2) and enhanced(),80.):verify(false,"compatible pair resumes its original autonomous day");return
	verify(game.lan._civic.minutes()>prior and game.lan._civic.services.light._clock!=null,"host day advanced while a legacy visitor was present")
	verify(game.lan.local_slot==id and world==game.session.world and actor==game.session.visitor and cars==game.session.fleet.cars,"no teleports, fleet replacements or world resets on departure")
	mark(role+"-restored",true)
	await wait(func()->bool:return has_mark("host-restored") and has_mark("guest1-restored"),24.)
