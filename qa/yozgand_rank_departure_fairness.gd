extends "res://qa/yozgand_world_physics_stress.gd"
## Passive stock Solo observation of a waiting passenger rank and the normal
## next scheduled public commuter. Does not force a car spawn, move an actor
## mid-trip, modify a candidate/trip timetable, or bypass any collision layer.
const Times:=preload("res://game/yozgand/regional_traffic_day.gd")

func run()->void:
	if not check(await mount_solo(),"normal title touch mounts Solo"):quit(1);return
	var town:Node=world.get_node("PanjMarketTaxi")
	var shuttle:Node=town.get_node("RegionalSharedShuttle")
	var road:Node=town.get_node("RegionalRoadTraffic")
	await ticks(200)
	var track:RefCounted=road.route.outbound
	if not check(road.route.ready,"actual outbound and inbound mapped tracks are ready"):quit(1);return
	var pose:Transform3D=shuttle.leg(0).pose(0.)
	var feet:=pose*Vector3(1.84,0.,5.4)
	feet.y=world.visit_floor_at(feet.x,feet.z)+.07
	place(feet)
	var away:=pose.basis.z
	actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
	actor.first_person=true;actor.avatar.set_first_person(true)
	var depart:int=Times.FIRST+Times.CADENCE
	town.clock.elapsed=float(depart-7-town.clock.START)
	for _i in 305:
		if shuttle.at_stop(true):break
		await physics_frame
	if not check(shuttle.at_stop(true) and road.live.size()<=Times.MAX_ACTIVE,"actual optional cab waiting unattended beside the public through route"):quit(1);return
	var parked:AnimatableBody3D=shuttle.vehicle()
	var rid:=parked.get_rid()
	# The second outbound departure is stock schedule preset 1 (Corolla).
	var footprint:=BoxShape3D.new()
	footprint.size=Vector3(1.77,1.29,4.55) if Times.PRESETS[1].model=="toyota_corolla_s_2012" else Vector3(1.73,1.29,4.14)
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=footprint;q.collision_mask=16;q.margin=.075
	var first_clear:=-1.;var masked_slice:=0
	for i in 45:
		var p:Transform3D=track.pose(.25*i)
		q.transform=Transform3D(p.basis,p*Vector3(0,.83,0))
		var found:=false
		for hit:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(q,8):
			if hit.rid==rid:found=true;break
		if found:masked_slice+=1
		elif first_clear<0.:first_clear=.25*i
	var before_id:int=-1;var admitted_id:int=-1;var slot_free_ticks:=0
	var parked_visible:=false;var initial_blocked:=false;var initial_true_station:=INF;var admission_age:=INF
	for _i in 1220:
		await physics_frame
		for row:Dictionary in Times.candidates(road._now,road.route,road._delays):
			if row.direction!=0 or row.depart!=depart:continue
			before_id=row.id
			var p:Transform3D=track.pose(row.station)
			if row.station<3.5 and not road._visible(p.origin) and road.live.size()<Times.MAX_ACTIVE:
				slot_free_ticks+=1
				q.transform=Transform3D(p.basis,p*Vector3(0,.83,0))
				for hi:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(q,8):
					initial_blocked=initial_blocked or hi.rid==rid
			parked_visible=parked_visible or road._visible(parked.global_position)
			if road.live.has(row.id):
				admitted_id=row.id;initial_true_station=road.live[row.id].s;admission_age=road._now-float(depart)
		if admitted_id>=0:break
	print("RANK_FAIRNESS ",{"parked_id":parked.get_instance_id(),"masked_quarter_m_samples":masked_slice,
		"first_clear_at_m":first_clear,"scheduled_id":before_id,"admitted_id":admitted_id,
		"admitted_station_m":initial_true_station,"schedule_age_seconds":admission_age,"unwatched_eligible_ticks":slot_free_ticks,
		"eligible_footprint_occupied":initial_blocked,"parking_ever_watched":parked_visible})
	check(parked==shuttle.vehicle() and not game.session.taxi_ride.aboard,"same cab remained waiting, no user boarded and no forced spawn was used")
	check(masked_slice>0 and first_clear>0. and before_id>=0,"ordinary scheduled departure was observed against a real occupied rank footprint")
	check(admitted_id<0 or admitted_id==before_id,"any admitted car is exactly the observed scheduled trip")
	game.return_to_menu();await ticks(12)
	print("SHUTTLE_FAIRNESS_AUDIT ",checks-failures,"/",checks)
	quit(1 if failures else 0)
