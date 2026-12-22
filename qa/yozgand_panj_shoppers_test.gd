extends "res://qa/yozgand_market_day_test.gd"
func run()->void:
	root.size=Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame
	game=current_scene as Node3D
	var b:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(b),"stock Solo button"):await end();return
	var at:=root.get_final_transform()*b.get_global_rect().get_center()
	for down in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=at;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	for j in 1600:
		await process_frame
		session=game.get("session")
		if is_instance_valid(session) and not game._loading and session.active():break
	if not check(is_instance_valid(session) and session.active(),"stock Solo world"):await end();return
	director=session.world.get_node_or_null("DistrictMarketLife")
	if not check(is_instance_valid(director),"director active"):await end();return
	place(session.world.panj.approach_origin);seek(545)
	for j in 450:
		await physics_frame
		if director.anchors.has(&"seller"):break
	var site:Node3D=session.world.panj.art["bazaar"]
	var crowd:RefCounted=director.market_customers
	place(site.to_global(Vector3(-4.2,0,-.76)))
	var phases:=[{},{}];var moved:=[0.,0.];var grounded:=[0,0];var sampled:=[0,0]
	var old:=[Vector3.INF,Vector3.INF];var last_id:=[0,0];var peak_step:=0.;var peak_count:=0
	var skins:={};var upright:=true;var wrist_alignment:=0.0;var max_queue:=0;var min_space:=INF;var service_seen:=false;var parcels:=[false,false];var exits:=[false,false]
	for j in 5200:
		await physics_frame
		var n:int=crowd.shoppers.size();peak_count=maxi(peak_count,n);max_queue=maxi(max_queue,crowd.fifo.size())
		var positions:=PackedVector3Array()
		for i:int in crowd.shoppers:
			var row:Dictionary=crowd.shoppers[i];var actor:CharacterBody3D=row.body
			positions.append(actor.global_position)
			skins[actor.model_index]=true
			if last_id[i]!=actor.get_instance_id():old[i]=Vector3.INF;last_id[i]=actor.get_instance_id()
			if old[i].is_finite():
				var step:=actor.global_position.distance_to(old[i]);peak_step=maxf(peak_step,step);moved[i]+=step
			old[i]=actor.global_position;sampled[i]+=1
			grounded[i]+=int(actor.is_on_floor())
			phases[i][row.phase]=true
			if row.bought and is_instance_valid(row.parcel):
				var marker: BoneAttachment3D=row.parcel
				var bag: MeshInstance3D=marker.get_child(0)
				var rig: Skeleton3D=marker.get_parent()
				var hand:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone(marker.bone_name)).origin
				upright=upright and bag.global_basis.y.dot(Vector3.UP)>.999
				wrist_alignment=maxf(wrist_alignment,bag.global_position.distance_to(hand))
				parcels[i]=parcels[i] or row.parcel is BoneAttachment3D and row.parcel.bone_name=="Bip01 L Hand"
			exits[i]=exits[i] or row.phase==&"gone" and row.bought and site.to_local(actor.global_position).z>8.
		if n==2:min_space=minf(min_space,positions[0].distance_to(positions[1]))
		var seller:CharacterBody3D=director.workers.get(&"seller")
		service_seen=service_seen or is_instance_valid(seller) and seller.get_meta(&"market_phase",&"")==&"serve"
		if j%360==0:
			var notes:=[]
			for i:int in crowd.shoppers:
				var row:Dictionary=crowd.shoppers[i];notes.append([i,row.phase,site.to_local(row.body.global_position),site.to_local(row.body.destination),row.body.route.size()])
			print("PANJ_CUSTOMERS ",j, " ",notes," fifo ",crowd.fifo," sales ",crowd.sales)
		if exits[0] and exits[1]:break
	print("PANJ_TRADES ",[phases,moved,peak_step,peak_count,min_space,grounded,sampled,max_queue,crowd.sales,parcels,exits])
	check(peak_count==2 and max_queue==2,"two bounded customers form the physical queue")
	check(crowd.sold[0]>=1 and crowd.sold[1]>=1 and service_seen,"same staffed counter serves both shoppers")
	for i in 2:
		check(phases[i].has(&"study") and phases[i].has(&"line") and phases[i].has(&"exchange") and exits[i],"shopper %d browsed, queued, exchanged, exited the gate on foot"%i)
		check(parcels[i] and moved[i]>18.0 and grounded[i]>=int(.97*sampled[i]),"shopper %d paid-for bag follows actual supported walk"%i)
	check(skins.has(0) and skins.has(4),"two different existing authored skins")
	print("SHOPPER_WRIST_ALIGNMENT ",wrist_alignment)
	check(upright and wrist_alignment<.20,"grocery bag hangs below the moving hand without wrist roll")
	check(min_space>.55 and peak_step<.24,"physical shoppers do not stack or warp")
	check(director.clock.earned_somoni==0 and director.clock.docket_day<0,"NPC shopping never pays player")
	seek(1030);await frames(30)
	var finished:int=crowd.sales
	await frames(180)
	check(not director.state.stall_open and crowd.sales==finished,"closed bazaar stops sales")
	place(session.world.panj.approach_origin+Vector3(0,0,145));await frames(60)
	check(crowd.shoppers.is_empty(),"far market releases shopper rigs")
	await end()
