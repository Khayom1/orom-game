extends "res://qa/yozgand_lan_replica_capsule_peer.gd"
## Reproducible enrollment/time fixture; stock lobby, NPC body, geometry,
## authoritative route, original booking/lease logic and passive guest view.
func pilot()->void:await verify_foot()
func observe_guest()->void:await verify_foot()
func verify_foot()->void:
	if not check(await wait_for(func()->bool:return is_instance_valid(map.get_node_or_null("RoomBookedTransit")),28.),"shared transport mounted"):return
	var ctl=map.get_node("RoomBookedTransit")
	var rank:=Vector3(-183.,map.visit_floor_at(-183.,361.),361.)
	if not check(await stage_legal(rank),"authored native footway near taxi rank"):return
	if role=="host":
		if not check(await wait_for(func()->bool:return ctl.taxis.units.size()==10,36.),"native taxis ready"):return
		var svc=ctl.taxis;var r:RefCounted
		for id:String in svc.d.rows:
			if not svc._eligible(id) or svc._free_queue_place(true,0)<0:continue
			var candidate=svc._new(id,svc.tracks[0],true,0,svc._free_queue_place(true,0))
			if candidate!=null:r=candidate;break
		if not check(is_instance_valid(r),"controlled canonical resident accepted by native taxi booking"):return
		var path:PackedVector3Array=r.paths;var end:Vector3=path[-1]
		if not check(path.size()>=2,"actual house-to-rank path from the native ledger"):return
		var a:Vector3=path[-2];a=end.move_toward(a,minf(15.,a.distance_to(end)))
		r.start(PackedVector3Array([a,end]));svc._go_rank(r,true,0,ctl.clock.now())
		if not check(await wait_for(func()->bool:return is_instance_valid(r.body) and not ctl.walker_rows(actor.global_position).is_empty(),15.),"physical host foot passenger on the measured last approach"):return
		mark("real-walker",r.id)
		check(await wait_for(func()->bool:return seen("seen-by-other"),23.),"guest verifies the same leased real rider")
	else:
		if not check(await wait_for(func()->bool:return seen("real-walker"),42.),"registered host passenger exists"):return
		var id:String=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("real-walker")))
		if not check(await wait_for(func()->bool:return id in ctl.foot_view.visible_ids(),16.),"guest sees original named passenger art from an authoritative walking body"):return
		var f:Node3D=ctl.foot_view.people[id]
		check(not f is CharacterBody3D and f.activity in ["taxi_walk","waiting_taxi"] and not ctl.authority and not is_instance_valid(ctl.taxis),"passive walking or waiting only, no guest AI or cloned booking")
		mark("seen-by-other",true)
