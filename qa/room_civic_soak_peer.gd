extends "res://qa/room_civic_peer.gd"
## Thirteen real minutes; no time-scale or calendar seek. Normal room snapshots
## continue across seat turnover, shift changes, streamed town and natural dusk.
## Run with two real headless clients; asserts logic, not mobile thermal/FPS.
const Rural:=preload("res://game/rural_layout.gd")
func pilot()->void:await soak()
func observe_guest()->void:await soak()
func soak()->void:
	var wire=game.lan._civic
	if not check(await wait_for(func()->bool:return (wire.features()&17)==17 and is_instance_valid(wire.services.folk) and wire.services.light._clock!=null,25.),"calendar, school and sky share negotiated host clock"):return
	var p:Node3D=map.panj
	var goal:Vector3=p._ref(Rural.CHASHMASOR_SCHOOL.entrance.lerp(Rural.CHASHMASOR_SCHOOL.road_link,.45))+p.global_basis*Vector3(-.8 if role=="host" else .8,0,0)
	goal.y=map.visit_floor_at(goal.x,goal.z);map.set_visit_focus.call_deferred(goal)
	if not check(await wait_for(func()->bool:return p.built,30.) and await stage_legal(goal),"both players on real school approach during long session"):return
	var start:=Time.get_ticks_msec();var end:=start+790000
	var observations:=0;var lost:=0;var early:=0;var late:=0;var recess:=0;var night:=0;var bad:=0
	var shadow_periods:={};var high_nodes:=0;var max_local:=0;var world_id:=map.get_instance_id()
	var m0:float=wire.minutes()
	var prior_ms:=start
	var max_gap_ms:=0
	var max_lost_run:=0
	var lost_run:=0
	var last_good_minute:=-1
	var room_lost_at:=-1
	var seat_count:=-1
	while Time.get_ticks_msec()<end:
		var stamp:=Time.get_ticks_msec()
		var lag:=stamp-prior_ms
		max_gap_ms=maxi(max_gap_ms,lag)
		if lag>=3000:
			print("ROOM_SOAK_GAP ",role," gap_ms=",lag," phase=",game.lan.phase," prior_minute=",last_good_minute," prior_seats=",seat_count)
		prior_ms=stamp
		var m:int=floori(wire.minutes())
		if game.lan.phase!="playing" or m<0 or not game.lan.phone_ready() or game.lan.room_player_count()!=2:
			lost+=1;lost_run+=1;max_lost_run=maxi(max_lost_run,lost_run)
			if room_lost_at<0:room_lost_at=stamp-start
		else:
			var seats:Dictionary=wire.services.folk.occupied_seats()
			last_good_minute=m;seat_count=seats.size();lost_run=0
			var mode:int=wire.services.light.mode
			shadow_periods[mode]=true
			if seats.size()==24 and m<730:early+=1
			if seats.size()==24 and m>=750 and m<1015:late+=1
			if seats.is_empty() and m>=730 and m<750:recess+=1
			if seats.is_empty() and mode==2 and m>=1200:night+=1
			if seats.size()>24 or s.fleet.cars.size()!=4 or map.get_instance_id()!=world_id:bad+=1
			if wire.view.workers.size()>max_local:max_local=wire.view.workers.size()
		observations+=1
		high_nodes=maxi(high_nodes,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		if observations%60==0:print("ROOM_SOAK ",role," minute=",m," samples=",observations," lost=",lost," nodes=",high_nodes)
		await sleep_real(1.)
	var measure:={"wall_seconds":(Time.get_ticks_msec()-start)/1000.,"from":m0,"to":wire.minutes(),"samples":observations,
		"lost":lost,"longest_observation_gap_ms":max_gap_ms,"first_loss_ms":room_lost_at,"max_consecutive_lost_samples":max_lost_run,"morning":early,"afternoon":late,"shift_gap":recess,"night":night,"max_nodes":high_nodes,"max_close_civic":max_local,
		"car_snapshots":game.lan.received_car_snapshots,"player_snapshots":game.lan.received_snapshots,"light_modes":shadow_periods.keys()}
	print("ROOM_SOAK_MEASURE ",role," ",JSON.stringify(measure))
	check(lost==0 and bad==0 and observations>640 and game.lan.received_snapshots>3500,"stable honest 13-minute native two-player session")
	check(early>42 and late>40 and recess>5 and night>5 and shadow_periods.size()==3,"normal clock crossed morning, shift turnover, afternoon, sunset and night")
	check(max_local<=4 and is_instance_valid(actor) and actor.is_on_floor(),"municipal crowd budget and supported real player preserved")
	mark(role+"-soak",measure)
	await wait_for(func()->bool:return seen(("guest" if role=="host" else "host")+"-soak"),15.)
