extends "res://qa/yozgand_lan_phone_peer.gd"
## Two actual game processes and Godot application notifications. Testing the
## LAN controller must not open the workstation microphone; use a generated tone.
func scenario()->void:
	verify(await tap("FriendButton"),"friends menu")
	if role=="host":
		verify(await tap("HostButton"),"host lobby")
		mark("listening",true)
		if not await wait(func():return game.lan.guest_count()==1,25.):verify(false,"guest admitted");return
		verify(await tap("LobbyStartButton"),"start together")
	else:
		if not await wait(func():return has_mark("listening"),25.):verify(false,"host listening");return
		var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
		input.text=address
		verify(await tap("JoinButton"),"join through title")
	if not await wait(func():return is_instance_valid(game.session) and game.session.active() and not game.menu.visible and game.mount_stage=="ready" and game.lan.phone_ready(),65.):
		verify(false,"both worlds ready");return
	var lan:Node=game.lan
	var s:CanvasLayer=game.session
	verify(lan.voice.install_test_input(make_tone(440. if role=="host" else 660.)),"synthetic audio input only")
	if role=="host":
		# Caller opens the normal handset and dials through the contact.
		verify(await handset_out(s) and await tap_handset(s,"DistrictPhoneHomeApp"),"open caller phone app")
		if not await wait(func():return has_mark("callee-ready"),12.):verify(false,"callee ready");return
		verify(await tap_handset(s,"DistrictPhoneDial"),"dial and ring")
		if not await wait(func():return has_mark("ring"),12.):verify(false,"ring received");return
		# Android may suspend between an outgoing offer and the peer's answer.
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		mark("caller-paused",true)
		if not await wait(func():return has_mark("answer-checked"),8.):verify(false,"answer gate");return
		await sleep_real(.30)
		verify(not lan.voice._capturing,"delayed answer cannot start mic while caller is paused")
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		await sleep_real(.18)
		verify(not lan.voice._capturing,"resume never starts microphone implicitly")
		lan.call_hangup()
		mark("reset",true)
		if not await wait(func():return has_mark("second-ready"),10.):verify(false,"second round");return
		verify(lan.dial(),"normal fresh call starts")
		if not await wait(func():return has_mark("declined") and lan.call_state=="idle",4.):verify(false,"decline reached caller");return
		var started:bool=lan.dial()
		# A throttled rapid retry must either be declined locally or ring its
		# recipient; it must not look like a call while the peer stays idle.
		var known:=not started or await wait(func():return lan.call_state=="idle" or has_mark("redial-received"),3.)
		verify(known,"rapid redial cannot leave a phantom outgoing ring")
		lan.call_hangup()
		mark("done",true)
		if not await wait(func():return has_mark("checked-done"),5.):verify(false,"second peer finished");return
		await sleep_real(1.3)
		verify(lan.dial(),"normal callback after cooldown")
		if not await state_is("active"):verify(false,"foreground call became active");return
		verify(lan.voice._capturing,"foreground answered call has synthetic mic")
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		verify(lan.call_muted and not lan.voice._capturing,"system focus loss silences a live call")
		lan.call_set_muted(false)
		verify(lan.call_muted and not lan.voice._capturing,"mute cannot be lifted behind system overlay")
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		lan.call_set_muted(false)
		verify(lan.call_muted and not lan.voice._capturing,"focus alone cannot bypass a pending pause")
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		verify(lan.call_muted and not lan.voice._capturing,"full resume awaits explicit unmute")
		lan.call_set_muted(false)
		verify(not lan.call_muted and lan.voice._capturing,"foreground explicit unmute works")
		lan.call_hangup()
		verify(not lan.voice._capturing,"hangup stops synthetic capture")
		mark("live-round-done",true)
		verify(await wait(func():return has_mark("peer-done"),6.),"hangup observed at both ends")
	else:
		verify(await handset_out(s) and await tap_handset(s,"DistrictPhoneHomeApp"),"open recipient phone app")
		mark("callee-ready",true)
		if not await state_is("incoming"):verify(false,"phone rang");return
		mark("ring",true)
		if not await wait(func():return has_mark("caller-paused"),5.):verify(false,"caller backgrounded");return
		# The pending offer may already be canceled by a safe implementation.
		verify(lan.call_state=="idle" or (lan.call_state=="incoming" and lan.call_answer(true)),"background cancellation or ordinary gated answer")
		mark("answer-checked",true)
		if not await wait(func():return has_mark("reset") and lan.call_state=="idle",6.):verify(false,"original call ends");return
		await sleep_real(1.25)
		mark("second-ready",true)
		if not await state_is("incoming"):verify(false,"fresh foreground redial");return
		verify(lan.call_answer(false),"decline normal call")
		mark("declined",true)
		var retry_end:=Time.get_ticks_msec()+8500
		while not has_mark("done") and Time.get_ticks_msec()<retry_end:
			if lan.call_state=="incoming" and not has_mark("redial-received"):mark("redial-received",true)
			await sleep_real(.035)
		verify(has_mark("done") and await wait(func():return lan.call_state=="idle",5.),"previous attempt ended at both peers")
		mark("checked-done",true)
		if not await state_is("incoming"):verify(false,"foreground callback rings");return
		if not s.handset.is_out():
			verify(await handset_out(s),"recipient draws handset")
		elif not s.handset.phone.focus_mode:
			await touch_at(s.visit_controls.action_centers()[&"camera"])
		verify(await wait(func():return s.handset.focused_call_recipient(),5.),"focused handset offers answer")
		verify(lan.call_answer(true),"explicit foreground answer succeeds")
		verify(await wait(func():return has_mark("live-round-done") and lan.call_state=="idle",10.),"call ended on both sides")
		mark("peer-done",true)
