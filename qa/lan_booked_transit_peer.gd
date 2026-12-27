extends "res://qa/yozgand_lan_replica_capsule_peer.gd"
const Book:=preload("res://game/yozgand/school_taxi_register.gd")
func pilot()->void:await examine()
func observe_guest()->void:await examine()
func examine()->void:
	if not check(await wait_for(func()->bool:return is_instance_valid(map.get_node_or_null("RoomBookedTransit")),22.),"room negotiated booked transit"):return
	var ctl:Node=map.get_node("RoomBookedTransit")
	if role=="host":
		if not check(await wait_for(func()->bool:return ctl.taxis.units.size()==10 and ctl.bus.riders.size()==6,32.),"canonical ten cab drivers and six enrolled Sprinter pupils loaded on the one authority"):return
		check(ctl.bus.phase=="class_wait" and ctl.bus.actual_boardings==0,"morning mid-class join credits no invented school pickup")
	else:
		check(not is_instance_valid(ctl.taxis) and not is_instance_valid(ctl.bus) and not is_instance_valid(ctl.d),"no client taxi AI, no second roster/seat authority")
	var at:=Vector3(-183.,map.visit_floor_at(-183.,361.),361.)
	check(await stage_legal(at),"native local ground near Yozgand taxi rank")
	actor.yaw=0.
	if role=="host":
		if not check(await wait_for(func()->bool:return not ctl.rows(actor.global_position).is_empty(),32.),"actual host physical taxi body materialized at rank"):return
		var row:Array=ctl.rows(actor.global_position)[0]
		mark("real-taxi",{"n":row[0],"driver":Book.DRIVERS[row[0]],"phase":ctl.PHASES[row[1]]})
	else:
		if not check(await wait_for(func()->bool:return not ctl.ghosts.is_empty() and seen("real-taxi"),40.),"guest receives and displays an original car on the same rank"):return
		var receipt:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("real-taxi")))
		var id:=int(receipt.n)
		if not check(ctl.ghosts.has(id),"guest shows the same taxi identity chosen by the host"):return
		var car:Node3D=ctl.ghosts[id].node
		check(String(car.get_meta("taxi_driver"))==String(receipt.driver) and car.get_meta("replicated") and car is StaticBody3D and car.collision_mask==0,"same actual named driver and passive contact; no guest driving authority")
		mark("guest-confirmed-taxi",true)
	check(await wait_for(func()->bool:return seen("guest-confirmed-taxi"),45.),"both view the host-dispatched fixed identity")
	# Deliberately split the room: only the guest goes to Panj. The host may
	# NOT require its own camera/player there to publish the 6-seat minibus.
	if role=="guest":
		map.set_visit_focus.call_deferred(map.panj.approach_origin)
		if not check(await wait_for(func()->bool:return map.panj.built,40.),"Panj streamed on the visiting guest"):return
		var bus_side:Vector3=map.panj.to_global(Vector3(-18.,.15,-11.))
		check(await stage_legal(bus_side),"visitor stands on the real Panj bus-side footway")
		if check(await wait_for(func()->bool:return ctl.ghosts.has(10),36.),"guest alone in Panj sees the host-owned Sprinter"):
			var bus:Node3D=ctl.ghosts[10].node
			check(bus.get_meta("taxi_driver")==Book.MINIBUS_DRIVER and bus.get_meta("transit_phase")=="class_wait" and bus.get_meta("passenger_seats").is_empty(),"actual named Sprinter driver, class underway, no invented seated riders")
			var off:Vector3=bus.to_global(Vector3(2.8,0.,0.))
			check(await stage_legal(off),"observer walks the street beside the parked Sprinter")
			check(await wait_for(func()->bool:return bus.collision_layer==16,6.),"nearby full-size guest hull enabled on the original service layer")
			var before:Vector3=actor.global_position
			var across:Vector3=bus.global_position-before;across.y=0.
			var hit:=actor.move_and_collide(across.normalized()*4.8,true,.001)
			check(hit!=null and hit.get_collider()==bus and hit.get_travel().length()<2.8 and before==actor.global_position,"native guest capsule sweep hits the stationary Sprinter; no correction teleports the observer")
			var target:Transform3D=bus.global_transform;target.origin=before
			check(not bus.follow(target,before) and bus.global_position.distance_to(before)>1.8 and actor.global_position==before,"a conflicting network pose is held at last clear position without pushing or writing the walker")
			mark("sprinter-at-school",true)
	else:
		check(await wait_for(func()->bool:return seen("sprinter-at-school"),69.),"remote-only minibus correctly observed with the host still in Yozgand")
