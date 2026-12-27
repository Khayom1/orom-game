extends "res://qa/yozgand_lan_replica_capsule_peer.gd"
## Stock title -> native ENet peers on one district map. Compare static world,
## native ground/water and clock-owned staff identity on independent clients.
func pilot()->void:await compare_world()
func observe_guest()->void:await compare_world()
func compare_world()->void:
	check(actor.district_ground_motion and actor.footing_surface_at.is_valid(),"same native surface movement resolver as Solo")
	check(map.panj.solo_arrival_contact_enabled,"same Panj curb and ramp contacts")
	check(is_instance_valid(map.get_node_or_null("CivicDestinations/water/Static/DryUtilityReturnFoothold")),"authored way out of the dry trough")
	var water:Node3D=map.get_node("DocumentedWaterPoints")
	if check(is_instance_valid(water.solo_basin) and actor.swim_motion.dive_enabled,"matching model and depth sampling for the actual irrigation basin"):
		var center:Vector2=water.solo_basin.center
		var h:float=actor.water_surface_at(center.x,center.y)
		var bed:float=actor.water_bed_height.call(center.x,center.y)
		check(is_finite(h) and is_finite(bed) and h-bed>1.5,"gameplay water at basin centre is deep enough; not a painted surface")
		check(not is_finite(actor.water_surface_at(actor.global_position.x,actor.global_position.z)),"outside authored water stays dry")
	var clinic=map.get_node_or_null("CivicDestinations/clinic")
	if not check(is_instance_valid(clinic),"actual stock clinic mounted"):return
	var at:Vector3=clinic.to_global(Vector3(-1.38,.10,-11.36))
	# Local observation point only. Staff authority comes from the network-attached
	# time, and native geometry must support a body at the chosen clinic site.
	var p:Vector3=map.get_node("CivicDestinations/clinic").global_position
	check(await stage_legal(p+Vector3(0.,.1,0.)),"observer has native ground near the village clinic")
	if not check(await wait_for(func()->bool:
		var n:=map.get_node_or_null("SharedSchoolSchedule/ScheduledWorkplaces")
		return n!=null and n.view.visible_ids().has("p010_n01"),18.),"real shared room clock brings the canonical on-shift doctor to the clinic"):return
	var staff:Node3D=map.get_node("SharedSchoolSchedule/ScheduledWorkplaces")
	var doctor:Node3D=staff.view.people["p010_n01"]
	check(doctor.person.id=="p010_n01" and doctor.activity=="health_service" and doctor.global_position.distance_squared_to(at)<3.*3.,"correct named doctor in native consulting aisle")
	check(staff.find_children("*","CharacterBody3D",true,false).is_empty(),"no second doctor physics or independently simulated AI")
	# Snapshot the verified live actor and connection now. Room teardown
	# frees the visual actor; never dereference it after waiting on a peer.
	var observation:Dictionary={"id":doctor.person.id,"position":str(doctor.global_position),"duty":doctor.activity,"snapshots":game.lan.received_snapshots,"playing":game.lan.phase=="playing"}
	mark(role+"-work.json",observation)
	var other:="guest" if role=="host" else "host"
	if not check(await wait_for(func()->bool:return seen(other+"-work.json"),25.),"both clients observed the real clinic shift"):return
	var proof:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(other+"-work.json")))
	var same_shift:bool=proof.id==observation.id and proof.duty==observation.duty and observation.snapshots>2 and proof.snapshots>2 and observation.playing and proof.playing
	# Both must finish the real two-peer comparison before either one can
	# return to the test runner, which quits its own ENet connection.
	mark(role+"-work-checked",true)
	var other_checked:bool=await wait_for(func()->bool:return seen(other+"-work-checked"),25.)
	# Use the title menu's normal room-close path before the runner quits.
	# Let scene/resource disposal finish rather than abandoning live clocks.
	game.return_to_menu()
	var closed:bool=await wait_for(func()->bool:return not is_instance_valid(game.session),7.)
	check(same_shift and other_checked and closed,"host and guest agree on identity/duty during a real ENet session")
	game.queue_free()
	await frames(8)
