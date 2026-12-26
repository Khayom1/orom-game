extends "res://qa/yozgand_three_lan_peer.gd"
## Use host + guest1 + guest2. guest2 is not the primary friend on either observer.
## Ear exercise uses the real physical pose API, not a fabricated three-member call.
## Headless shutter tests the user action/visible cue, not saving JPEG pixels.
func observers_done(step:String)->bool:
	return has_mark(step+"host") and has_mark(step+"guest1")

func observe(step:String,pre:Callable,ok:Callable)->void:
	if not await wait(pre,18.):verify(false,"sender reached "+step);return
	verify(await wait(ok,8.),"non-primary "+step+" visible on "+role)
	mark(step+role,true)

func scenario()->void:
	if role=="host":
		verify(await tap("FriendButton") and await tap("HostButton"),"create actual LAN room");mark("listen",true)
		if not await wait(func():return game.lan.guest_count()==2,32.):verify(false,"admit real peers");return
		verify(await tap("LobbyStartButton"),"start real game")
	else:
		if not await wait(func():return has_mark("listen") and (role=="guest1" or has_mark("first")),20.):verify(false,"ordered join");return
		verify(await enter_address(),"join actual LAN")
		if role=="guest1":
			verify(await wait(func():return game.lan.phase=="lobby",12.),"admission");mark("first",true)
	if not await wait(func():return joined() and game.lan.room_player_count()==3 and is_instance_valid(game.session.fleet) and game.session.fleet.parking_ready and game.lan._avatars.size()==2,55.):
		verify(false,"three worlds loaded");return
	var s:CanvasLayer=game.session
	if role=="guest2":
		verify(game.lan.local_slot==2,"exercise non-primary guest slot")
		s._action(&"phone");var ph:Node3D=s.handset.phone
		verify(is_instance_valid(ph) and ph.is_open,"local handset drawn")
		mark("hand",true);if not await wait(func():return observers_done("hand"),20.):verify(false,"hand acknowledged");return
		ph.toggle_flashlight()
		mark("torch",true);if not await wait(func():return observers_done("torch"),20.):verify(false,"torch acknowledged");return
		ph.set_call_to_ear(true)
		mark("ear",true);if not await wait(func():return observers_done("ear"),20.):verify(false,"ear acknowledged");return
		ph.set_call_to_ear(false);ph.open_app("camera")
		mark("aim",true);if not await wait(func():return observers_done("aim"),20.):verify(false,"aim acknowledged");return
		ph.shutter()
		mark("shutter",true);if not await wait(func():return observers_done("shutter"),20.):verify(false,"shutter acknowledged");return
		s.handset.pocket()
		mark("pocket",true);if not await wait(func():return observers_done("pocket"),20.):verify(false,"pocket acknowledged");return
	else:
		var row:Dictionary=game.lan._avatars[2]
		await observe("hand",func():return has_mark("hand"),func():return is_instance_valid(row.handset) and row.handset.visible and row.draw>.98 and row.ear<.02)
		verify(row.handset.find_children("*","Viewport",true,false).is_empty() and row.handset.find_children("*","Camera3D",true,false).is_empty() and row.handset.get_node("Screen").material_override.albedo_texture==null,"no remote private screen, image or camera")
		await observe("torch",func():return has_mark("torch"),func():return is_instance_valid(row.get("torch")) and row.torch.is_visible_in_tree() and not row.torch.shadow_enabled)
		await observe("ear",func():return has_mark("ear"),func():return not row.torch.visible and row.ear>=.99 and row.handset.to_global(Vector3(0,.0776,.0041)).distance_to(row.visual.phone_head_frame()*Vector3(.094,-.029,-.115))<.025)
		await observe("aim",func():return has_mark("aim"),func():return row.ear<.03 and row.aim>.96 and row.handset.visible)
		await observe("shutter",func():return has_mark("shutter"),func():return is_instance_valid(row.shutter) and row.shutter.visible and row.handset.visible)
		await observe("pocket",func():return has_mark("pocket"),func():return not row.handset.visible and not row.shutter.visible and not row.torch.visible)
	mark(role+"done",true)
	verify(await wait(func():return has_mark("hostdone") and has_mark("guest1done") and has_mark("guest2done"),10.),"three peers finished")
	await sleep_real(.30)
