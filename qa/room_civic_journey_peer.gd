extends "res://qa/room_civic_code_peer.gd"
## Two dense civic zones, role-specific pre-baked speech, actual room-code
## connection and interest-managed service vehicles. Explicitly staged travel
## between distant sites, not a 7.2 km walk or handset FPS test.
const Rural := preload("res://game/rural_layout.gd")
func compare()->void:
	var wire=game.lan._civic
	if not check(await wait_for(func()->bool:return wire.minutes()>=0. and (wire.features()&15)==15 and is_instance_valid(wire.services.folk) and is_instance_valid(wire.services.fleet),15.),
		"same room advertises compatible classroom, service cars, voice and interaction"):return
	var life:Node3D=wire.view
	var a:=Vector3(-182.6 if role=="host" else -186.3,0.,352.)
	a.y=map.visit_floor_at(a.x,a.z)
	if not check(await stage_legal(a),"supported school approach, separate on-foot players"):return
	if not check(await wait_for(func()->bool:return life.workers.has(&"school_keeper"),7.),"the existing shared worker is ready"):return
	mark(role+"-approach",true)
	var other:="guest" if role=="host" else "host"
	if not check(await wait_for(func()->bool:return seen(other+"-approach"),15.),"friend in same street"):return
	if role=="guest":
		if not check(await wait_for(func()->bool:return controls.context_action==&"talk" and life.talk_near==life.KEYS.find(&"school_keeper"),9.),"single contextual conversation icon appears only when in reach"):return
		if not check(control_press(&"context",64,true),"guest touches real conversation icon"):return
		await phys(3)
		check(life.last_greeting.is_empty(),"no dialogue triggered on finger-down")
		control_press(&"context",64,false)
	if not check(await wait_for(func()->bool:return not life.last_greeting.is_empty(),12.),"both players received the host-approved reply"):return
	var h:Dictionary=life.last_greeting
	var b=life.workers[&"school_keeper"]
	var voice:AudioStreamPlayer3D=b.get_node_or_null("DistrictReply")
	check(h.role==2 and h.slot==1 and h.order==1 and h.clip.ends_with("work_1.res") and is_instance_valid(voice) and is_instance_valid(voice.stream) and voice.stream.get_length()>.6,
		"same role, authenticated guest, Tajik audio resource and corresponding response")
	mark(role+"-reply",true)
	await wait_for(func()->bool:return seen(other+"-reply"),10.)
	var p:Node3D=map.panj
	if role=="guest":
		if not check(await move_to_school(p),"guest enters streamed Panj district while host remains at village"):return
		mark("guest-town",true)
		if not check(await wait_for(func()->bool:return wire.services.folk.occupied_seats().size()==24,28.),"guest sees 24 rostered Panj pupils from the shared shift"):return
		if not check(await wait_for(func()->bool:return wire.services.receipts>1 and wire.services.fleet.ghosts.size()>0,28.),"guest receives real service vehicle from distant host"):return
		var n:Node=wire.services.fleet
		var clear:=true
		for row:Dictionary in n.ghosts.values():
			var ghost:Node3D=row.node
			if ghost is CollisionObject3D or not ghost.find_children("*","CollisionObject3D",true,false).is_empty():clear=false
		check(clear and s.fleet.cars.size()==4,"service visuals have no guest-side authority or extra player-car slot")
		mark("guest-got-fleet",true)
	else:
		if not check(await wait_for(func()->bool:return seen("guest-town"),28.),"friend reached town independently"):return
		if not check(await wait_for(func()->bool:return wire.services.publications>1 and not wire.services.fleet.capture_service_frame().is_empty(),26.),"host supplies district service from remote interest without teleporting host"):return
		check(actor.global_position.distance_to(p.approach_origin)>3000. and wire.services.folk.occupied_seats().is_empty(),"village host does not load the guest's classroom seats")
		if not check(await wait_for(func()->bool:return seen("guest-got-fleet"),30.),"guest has actually drawn the service"):return
		if not check(await move_to_school(p),"host joins observer at Panj school"):return
	var school:Node=wire.services.folk
	if not check(await wait_for(func()->bool:return school.occupied_seats().size()==24,24.),"same native school has 24 rostered pupils"):return
	var ids:Array=school.occupied_seats().keys();ids.sort()
	mark(role+"-seats",ids)
	if not check(await wait_for(func()->bool:return seen(other+"-seats"),22.),"other peer's actual classroom roster is ready"):return
	var ids2:Array=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(other+"-seats")))
	check(ids==ids2,"same 24 identities on same shift on both peers")
	print("ROOM_JOURNEY_METRICS ",role," seats=",ids.size()," cars_packets=",wire.services.publications," cars_read=",wire.services.receipts," reply=",h.clip)
	mark(role+"-journey",true);await wait_for(func()->bool:return seen(other+"-journey"),10.)

func move_to_school(p:Node3D)->bool:
	# Staging transfers between the two distant districts; ordinary room, street
	# collision, school streaming and player snapshots stay untouched.
	var goal:Vector3=p._ref(Rural.CHASHMASOR_SCHOOL.entrance.lerp(Rural.CHASHMASOR_SCHOOL.road_link,.55))
	goal+=p.global_basis*Vector3(-.7 if role=="host" else .7,0,0)
	goal.y=map.visit_floor_at(goal.x,goal.z)
	map.set_visit_focus.call_deferred(goal)
	if not await wait_for(func()->bool:return p.built,25.):return false
	return await stage_legal(goal)
