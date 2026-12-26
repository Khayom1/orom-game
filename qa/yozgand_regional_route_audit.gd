extends "res://qa/yozgand_world_physics_stress.gd"
## Source-route and native geometry test. Only the observer is transported
## between tiles; no vehicle positions or collision shapes are modified.
const Day:=preload("res://game/yozgand/regional_traffic_day.gd")
func run()->void:
	if not check(await mount_solo(),"title touch enters native district"):quit(1);return
	var mgr:Node=world.get_node("PanjMarketTaxi/RegionalRoadTraffic")
	var initial_private_ids:=[]
	for car:RigidBody3D in game.session.fleet.cars:initial_private_ids.append(car.get_instance_id())
	await ticks(150)
	if not check(mgr.route.ready,"both directed paths built incrementally"):quit(1);return
	var count:=0;var misses:=0;var solid:=0;var bad:Array=[];var residual:=0.;var off:=0.;var peak_step:=0.
	var space:=world.get_world_3d().direct_space_state
	var query:=PhysicsShapeQueryParameters3D.new();var shape:=BoxShape3D.new()
	shape.size=Vector3(1.77,1.29,4.55);query.shape=shape;query.collision_mask=1;query.margin=.075
	var lens:=[]
	for tr:RefCounted in [mgr.route.outbound,mgr.route.inbound]:
		lens.append(tr.limit_m)
		for chunk in ceili(tr.limit_m/116.):
			var midst:Vector3=tr.point(minf(chunk*116.+58.,tr.limit_m))
			place(midst+Vector3.UP*.06);await ticks(9)
			var s:=chunk*116.
			while s<=minf(tr.limit_m,(chunk+1)*116.):
				var pose:Transform3D=tr.pose(s)
				query.transform=Transform3D(pose.basis,pose*Vector3(0,.83,0))
				var hit:=space.intersect_shape(query,1)
				if not hit.is_empty():
					solid+=1
					if bad.size()<15:bad.append([snappedf(s,.01),"hit",str(hit[0].collider.get_path()),pose.origin])
				for x:float in [-.70,.70]:
					var foot:Vector3=pose*Vector3(x,0,0)
					var g:=space.intersect_ray(PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.7,foot-Vector3.UP*.58,1))
					if g.is_empty() or g.normal.y<.76 or absf(g.position.y-foot.y)>.41:
						misses+=1
						if bad.size()<15:bad.append([snappedf(s,.01),"wheel",foot,str(g)])
					if not g.is_empty():residual=maxf(residual,absf(g.position.y-foot.y))
					count+=1
				s+=1. if s<160. or s>tr.limit_m-160. else 4.
		check(tr.limit_m>7200. and tr.limit_m<7550. and tr.seconds>590. and tr.seconds<1100.,"track crosses full native district into real terminal")
		for i in range(1,tr.pts.size()):peak_step=maxf(peak_step,tr.pts[i-1].distance_to(tr.pts[i]))
	print("REGIONAL_TILES ",{"distance":lens,"wheel_tests":count,"missing":misses,"solid":solid,"max_gap":residual,"max_vertex_span":peak_step,"bad":bad,"build_ticks":mgr.route.build_ticks,"peak_build_us":mgr.route.max_build_us})
	check(misses==0 and solid==0 and residual<.41,"both wheel strips supported; actual Corolla-size body clears static native collision")
	check(peak_step<8.5 and mgr.route.build_ticks>=65,"no geographic teleport or single-frame bulk assembly")
	var counts:=[{},{}];var active:=0;var peak_day:=0
	for m in range(0,2300,3):
		var batch:Array=Day.candidates(float(m),mgr.route)
		active=maxi(active,batch.size())
		for row:Dictionary in batch:
			if row.depart<1440 and row.depart>=0:counts[row.direction][row.id]=true
	print("REGIONAL_SCHEDULE unique_out_in=",[counts[0].size(),counts[1].size()]," max_simultaneous_logical=",active)
	check(counts[0].size()>=15 and counts[1].size()>=15 and active>10,"regular two-way finite journeys, not a pair of parked examples")
	var final_private_ids:=[]
	for car:RigidBody3D in game.session.fleet.cars:final_private_ids.append(car.get_instance_id())
	var private_ok:bool=initial_private_ids==final_private_ids if game.session.fleet.orders_enabled() else game.session.fleet.original_roster_intact()
	print("FLEET_GUARD order_mode=",game.session.fleet.orders_enabled()," private_before=",initial_private_ids.size()," after=",final_private_ids.size()," live_peak=",mgr.peak_live," max=",Day.MAX_ACTIVE," detail_peak=",mgr.peak_detail)
	check(mgr.peak_live<=Day.MAX_ACTIVE and mgr.peak_detail<=1 and private_ok,"existing private roster stays distinct, detail and documented live caps bounded")
	game.return_to_menu();await ticks(8)
	print("REGIONAL_ROUTE_AUDIT ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
