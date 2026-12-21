extends "res://qa/room_local_menu_rejoin.gd"
## A deliberately paused *guest process* on loopback, not Android OS suspend.
## The real host is never paused and timeout policy is never relaxed.
func compare()->void:
	var net:Node=game.lan
	if not check(await wait_for(ready_pair,30.),"original room and both replica streams ready"):return
	var old_world:=map.get_instance_id()
	var old_actor:int=net.remote_actor.get_instance_id()
	var old_slot:int=net.local_slot
	var w=net._civic
	if not check(await wait_for(func()->bool:return w.minutes()>0.,12.),"civilian clock linked before interruption"):return
	mark(role+"-original-ready",true)
	if not check(await wait_for(func()->bool:return seen(("guest" if role=="host" else "host")+"-original-ready"),28.),"both original processes completed world startup before the guest-only interruption"):return
	if role=="guest":
		mark("suspending",true)
		var start:=Time.get_ticks_msec()
		OS.delay_msec(35000)
		var elapsed:=Time.get_ticks_msec()-start
		check(elapsed>=35000,"documented full guest-only suspension occurred")
		print("PRIVATE_GUEST_BLOCK_MS ",elapsed)
		if not check(await wait_for_expiry(net,65.),"expired guest returns to the real title instead of assuming continuity"):return
		if not check(await wait_for(func()->bool:return seen("host-cleared"),30.),"original host removed old slot representation"):return
		var field:=game.menu.find_child("HostAddress",true,false) as LineEdit
		if not is_instance_valid(field) or not field.is_visible_in_tree():
			if not check(await tap("FriendButton"),"guest reopens local Friends screen without a process restart"):return
			field=game.menu.find_child("HostAddress",true,false) as LineEdit
		else:check(true,"guest already sees the genuine local Friends reconnect screen")
		if not check(is_instance_valid(field),"local address entry is usable"):return
		field.text="127.0.0.1"
		if not check(await tap("JoinButton"),"same local room can be joined normally"):return
		mark("guest-joining-again",true)
	else:
		if not check(await wait_for(func()->bool:return seen("suspending"),16.),"other process began a real suspension"):return
		if not check(await wait_for(func()->bool:return net.room_player_count()==1 and net._avatars.is_empty() and w.peers.is_empty(),75.),"old paused peer, interest and rig vanish under existing expiry"):return
		check(net.phase=="playing" and is_instance_valid(game.session) and old_world==map.get_instance_id(),"host stays in original running world")
		mark("host-cleared",true)
		if not check(await wait_for(func()->bool:return seen("guest-joining-again"),95.),"guest initiated a normal rejoin before loading was timed"):return
	if not check(await wait_for(ready_pair,90.),"two real player streams resume with a fresh counterpart"):return
	s=game.session;map=s.world;actor=s.visitor;controls=s.visit_controls
	check(net.local_slot==old_slot and net.remote_actor.get_instance_id()!=old_actor and s.fleet.cars.size()==4,"original logical slot, fresh peer rig, and four private player cars")
	check((old_world==map.get_instance_id())==(role=="host"),"only the disconnected guest's world remounts")
	if not check(await wait_for(func()->bool:return w.minutes()>0.,16.),"civilian clock relinks to the still-running host day"):return
	mark(role+"-pause-done",true)
	if not check(await wait_for(func()->bool:return seen(("guest" if role=="host" else "host")+"-pause-done"),20.),"both processes independently accepted the recovered session"):return

func wait_for_expiry(net:Node,limit:float)->bool:
	var start:=Time.get_ticks_msec();var logged:=0
	while Time.get_ticks_msec()-start<roundi(limit*1000.):
		var now:=Time.get_ticks_msec()
		if not is_instance_valid(game.session) and game.menu.visible and net.role.is_empty():
			print("PAUSE_TITLE_AFTER_MS ",now-start);check(now-start<5000,"already expired guest promptly returns instead of waiting a duplicate idle period");return true
		if now>=logged:
			logged=now+3000
			print("PAUSE_STATE elapsed=",now-start," phase=",net.phase," role=",net.role," until_in_ms=",net._until-now," pairs=",net.room_player_count()," connected=",net._net_connected()," snapshots=",net.received_snapshots," scene=",is_instance_valid(game.session)," menu=",game.menu.visible)
		await sleep_real(.12)
	return false
