extends "res://qa/room_road_commuter_peer.gd"
## One private stock world per peer. QA stages the guest between public places;
## proves interest re-entry, not that we walked the whole route or simulated
## pupil trajectories. Seat truth comes from each endpoint's actual 3D batches.
func village_signature(f:Node)->Array:
	var result:=[];var occupied:Dictionary=f.occupied_village_seats()
	for key in occupied:
		result.append("%s:%02d:%d"%[String(key),int(occupied[key]),int(f.village.section.get(key,-1))])
	result.sort();return result
func enter_gate()->bool:
	var at:=Vector3(-182.6 if role=="host" else -186.3,0.,352.)
	at.y=map.visit_floor_at(at.x,at.z)
	return await stage_legal(at)
func compare()->void:
	var lan=game.lan;var wire=lan._civic
	if not check(await wait_for(func()->bool:return wire.minutes()>=0. and (wire.features()&65)==65 and is_instance_valid(wire.services.folk) and wire.services.folk.has_method("occupied_village_seats") and is_instance_valid(wire.road_wire.room),35.),"passive village seating and distinct traffic authority coexist in the same real session"):return
	var folk:Node=wire.services.folk;var world_id:=map.get_instance_id()
	if not check(await enter_gate(),"stock player stands on the actual familiar village-school approach"):return
	if not check(await wait_for(func()->bool:return is_instance_valid(folk) and folk.occupied_village_seats().size()==21,30.),"autonomous synchronized host school time populated 21 authored seats"):return
	var mine:=village_signature(folk);var seats:Dictionary=folk.occupied_village_seats()
	var first:=0;var second:=0;var spots:={}
	for key in seats:
		var part:=int(folk.village.section[key]);var slot:=int(seats[key]);spots[slot]=true
		if part==0 and slot>=0 and slot<=10:first+=1
		if part==1 and slot>=12 and slot<=21:second+=1
	if not check(first==11 and second==10 and spots.size()==21 and folk.occupied_seats().is_empty(),"11 younger and 10 older distinct physical places; no far Panj seating duplication"):return
	mark(role+"-rural-signature",mine)
	var other:="guest" if role=="host" else "host"
	if not check(await wait_for(func()->bool:return seen(other+"-rural-signature"),30.) and load_mark(other+"-rural-signature")==mine,"both processes independently see the same 21 named IDs with the same sections and chairs"):return
	await super.compare()
	if failures>0 or not is_instance_valid(folk):return
	if role=="guest":
		if not check(await wait_for(func()->bool:return folk.occupied_village_seats().is_empty(),8.),"distant guest released its village seating while drawing the highway trip"):return
		mark("road-view-released-seats",true)
		if not check(await enter_gate(),"guest returns to supported entrance in original world"):return
		if not check(await wait_for(func()->bool:return village_signature(folk)==mine,30.),"returning guest recovers the same named attendance with no duplicate seats"):return
	else:
		if not check(await wait_for(func()->bool:return seen("road-view-released-seats"),22.),"guest independently reported releasing only its local seat meshes"):return
		if not check(village_signature(folk)==mine,"village host retained its own original 21 while providing the guest's commuter"):return
	if not check(lan.phase=="playing" and lan.room_player_count()==2 and s.fleet.cars.size()==4 and map.get_instance_id()==world_id,"no reconnect, replacement world, added slot or change in private-car authority"):return
	mark(role+"-village-finish",true)
	check(await wait_for(func()->bool:return seen(other+"-village-finish"),27.),"both peers completed the same school→road→school room")
	print("VILLAGE_AND_ROAD ",role," seats=",mine.size()," younger=",first," older=",second," world_preserved=",map.get_instance_id()==world_id)
