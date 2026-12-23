extends "res://qa/yozgand_continuous_route_drive_test.gd"
## Base fixture is an actual drivable private car, not a path-controlled proxy.
## A regular touch driver must keep to the right and leave headway to the car
## ahead. A competing car is never repositioned or forced out of its lane.
var met:Dictionary={}
var directions:Dictionary={}
var nearest:=INF
var drops:=0
var span_steps:=0
var blocks:=0
var present:Dictionary={}
var local_speed_limit:=99.
func stage_once()->void:
	await super.stage_once()
	# Pick one genuine daytime departure behind the staged driver. Without
	# doing this, the initial calendar may contain only the 15 oncoming cars
	# in view over this particular drive (the outbound cars can stay ahead).
	# Set the QA clock ONCE before measurement. Never install an actor, alter
	# a trip's position, or write the clock during the real drive.
	var reg:Node=world.get_node("PanjMarketTaxi/RegionalRoadTraffic")
	pressed(KEY_SPACE,true)
	for i in 300:
		if reg.route.ready:break
		await physics_frame
	var own:Vector3=car.global_position
	var heading:Vector3=horizontal(-car.global_basis.z).normalized()
	var chosen:=-1.;var selected_id:=-1
	for minute in range(790,1120):
		for row:Dictionary in reg.Times.candidates(float(minute),reg.route):
			if row.direction!=0:continue
			var at:Vector3=reg.route.outbound.point(row.station)
			var gap:=horizontal(at-own)
			if gap.length()>22. and gap.length()<74. and gap.dot(heading)<-12. and not reg._visible(at):
				chosen=float(minute);selected_id=row.id;break
		if chosen>=0.:break
	if chosen>=0.:
		reg.clock.elapsed=chosen-reg.clock.START
		for i in 110:
			await physics_frame
			if reg.live.has(selected_id):break
	var admitted:bool=reg.live.has(selected_id)
	check(chosen>=0. and admitted,"stock daytime departure approaches privately driven car from behind before the ordinary full-route stress")
	if admitted:
		met[selected_id]=true;directions[0]=true
	print("REGIONAL_STRESS_DEPARTURE ",{"minute":chosen,"preexisting_trip":selected_id,"seen":admitted})
	release_inputs()

func aim_inputs(s:float,v:float)->void:
	super.aim_inputs(s,v)
	var reg:Node=world.get_node("PanjMarketTaxi/RegionalRoadTraffic")
	if not reg.route.ready:return
	var look:=clampf(3.5+v*.40,4.,8.)
	var h:=direction(s+look-1.,s+look+1.)
	var r:=Vector3(-h.z,0,h.x)
	var edge:float=smoothstep(route.highway_stations.x-12.,route.highway_stations.x+20.,s)*(1.-smoothstep(route.highway_stations.y-20.,route.highway_stations.y+12.,s))
	var lane:=lerpf(.75,1.40,edge)*(1.-smoothstep(route.length_m-32.,route.length_m-7.,s))
	var desired:=horizontal(route.point_at(s+look)+r*lane-car.global_position)
	var own:=horizontal(-car.global_basis.z).normalized()
	var angle:=own.signed_angle_to(desired.normalized(),Vector3.UP)
	hud.move_vector.x=clampf(-angle*1.75,-1.,1.)
	var same:=INF;var lead:=99.;var now:Dictionary={}
	for id:int in reg.live:
		var other:RefCounted=reg.live[id]
		now[id]=true
		var p:Vector3=other.body.global_position
		var diff:=horizontal(p-car.global_position)
		var along:=diff.dot(own);var lat:=absf(diff.dot(Vector3(-own.z,0,own.x)))
		met[id]=true;directions[other.direction]=true;nearest=minf(nearest,diff.length());span_steps+=1
		if along>0. and along<same and lat<1.38 and other.direction==0:
			same=along;lead=other.speed
	for id:int in present:
		if not now.has(id):drops+=1
	present=now
	local_speed_limit=minf(11.,sqrt(2.*3.3*maxf(0.,same-6.7)) if same<30. else 11.)
	if same<6.+v*.98 and lead<v+.5:
		local_speed_limit=minf(local_speed_limit,maxf(0.,lead-.45))
	if v>local_speed_limit+.1:
		pressed(KEY_W,false);pressed(KEY_SPACE,true);blocks+=1
func same_contiguous_station(previous_s:float,s:float,step_m:float)->bool:
	if super.same_contiguous_station(previous_s,s,step_m):return true
	# The final source polyline reverses for only 2.6 m on the native apron.
	# On the two overlapping edges nearest() can switch forward >4 m while
	# chassis coordinates remain continuous. Accept ONLY that known section,
	# at the measured world endpoint, with independent position + wheel proof.
	var end_s:float=route.length_m
	var physical:=car.global_position.distance_to(route.point_at(end_s))
	var wheels:=int(car.observed().contact_count)
	print("TERMINAL_OVERLAP_CHECK ",{"previous_raw":previous_s,"raw":s,"length":end_s,"xyz_step":step_m,"actual_endpoint_distance":physical,"wheels":wheels})
	return previous_s>end_s-6. and s>=end_s-2.05 and s-previous_s<=6.1 and step_m<.20 and physical<2.25 and wheels>=3
func report(goal:float,stopped:float)->void:
	super.report(goal,stopped)
	var reg:Node=world.get_node("PanjMarketTaxi/RegionalRoadTraffic")
	print("REGIONAL_PLAYER_TRAFFIC ",{"fleet_count":fleet.cars.size(),"trip_ids":met.size(),"directions":directions.keys(),"near_ticks":span_steps,"min_distance":nearest,"retirements":drops,"headway_brakes":blocks,"detail_peak":reg.peak_detail,"hull_peak":reg.peak_live,"matched_station":furthest,"unseen_spawn":not reg.last_spawn_watched})
	check(met.size()>=2 and directions.size()==2 and span_steps>500,"moving player shares streamed road with distinct active traffic in both directions")
	check(reg.peak_live<=2 and reg.peak_detail<=1 and fleet.original_roster_intact() and not reg.last_spawn_watched,"interest cap, off-camera activation and four private vehicles retained")
