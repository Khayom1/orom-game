extends "res://qa/yozgand_world_physics_stress.gd"
## Read-only traffic observer. Stock title -> Solo -> original parked Opel driver seat.
## Only one staging pose and a timetable setup; once following starts neither
## vehicle, the camera, the clock, nor the road is moved by the fixture.
const Times=preload("res://game/yozgand/regional_traffic_day.gd")
var tr:RefCounted
var regional
var mgr
var fleet
var hud
var owned:RigidBody3D
var start_ids:Array=[]
var zone:="trunk"
var fault:=""
var rows_meta:Dictionary={}
func flat(v:Vector3)->Vector3:return Vector3(v.x,0.,v.z)
func roster()->Array:
	var r:=[]
	for n:Node in fleet.cars.slice(0,4):r.append(n.get_instance_id())
	return r
func visible(p:Vector3)->bool:return regional._visible(p)
func pedal(slot:int, action:StringName, down:bool)->void:
	if down:hud.action_fingers[slot]=action
	else:hud.action_fingers.erase(slot)
func cap_pitch(v:float)->void:
	# Feed ordinary look deltas. Fleet consumes and applies its own view limits.
	hud.look_delta.x=v
func forward_at(s:float)->Vector3:
	return flat(tr.point(s+1.)-tr.point(s-1.)).normalized()
func pick_trunk()->Dictionary:
	# Deterministic daytime scenario on the real public road with a visible bend.
	for minute in range(540,1060):
		for row:Dictionary in Times.candidates(float(minute),regional.route):
			if row.direction!=0 or row.station<240. or row.station>2200.:continue
			tr=regional.route.outbound
			var start:float=row.station
			var a:=forward_at(start)
			for delta:float in [28.,38.,50.,64.,82.]:
				if absf(a.signed_angle_to(forward_at(start+delta),Vector3.UP))>=deg_to_rad(22.):
					return {"id":row.id,"s":start,"minute":float(minute),"track":tr}
	return {}
func pick_local()->Dictionary:
	# Read the actual scheduled trip/track. Never call mount or modify live cars.
	for minute in range(520,1040):
		for key:int in mgr.registry:
			var row:Dictionary=mgr.registry[key]
			if String(row.zone)!=zone or (zone=="panj" and posmod(key,3)==0):continue
			tr=row.track
			var s:float=mgr._virtual(key,float(minute))
			if s<50. or s>tr.limit_m-118.:continue
			var a:=forward_at(s)
			for delta:float in [20.,30.,45.,64.,78.]:
				var turn:=absf(a.signed_angle_to(forward_at(s+delta),Vector3.UP))
				if turn<deg_to_rad(24.) or turn>deg_to_rad(88.):continue
				var p:Vector2=tr.flat(s-38.)
				# Start facing a visible natural trip, not inside another traffic cluster.
				# This is a continuity test; separate coverage/density tests visit the busier cases.
				var single:=true
				for other:int in mgr.registry:
					if other==key:continue
					var t=mgr.registry[other].track
					for m in [183.,float(minute)+1.]:
						var os:float=mgr._virtual(other,m)
						if zone=="panj" and m<200. and posmod(other,3)!=0:continue
						if os>=0. and t.flat(os).distance_to(p)<(40. if zone=="panj" else 112.):single=false;break
					if not single:break
				if single:return {"id":key,"s":s,"minute":float(minute),"track":tr}

	return {}
func closest_local(previous:float,p:Vector3)->float:
	# Traffic paths can cross themselves. Nearest coordinate is sought only in
	# this contiguous branch, never snapped to a coincident later leg.
	var best:=previous
	var err:=INF
	for n in range(-20,25):
		var s:=clampf(previous+float(n)*.20,0.,tr.limit_m)
		var d:=flat(tr.point(s)-p).length_squared()
		if d<err:err=d;best=s
	return best
func drive(s:float,leader_s:float,v:float,lead_speed:float)->void:
	var a:=forward_at(s)
	var bend:=0.
	for off:float in [5.,9.,18.,23.]:
		bend=maxf(bend,a.angle_to(forward_at(s+off)))
	var vmax:=lerpf(12.6,3.5,smoothstep(.15,.94,bend))
	var target:=clampf(lead_speed+(leader_s-s-18.)*.29,0.,vmax)
	var look:=clampf(2.85+v*.38,3.20,7.2)
	var aim:=flat(tr.point(s+look)-owned.global_position).normalized()
	var h:=flat(-owned.global_basis.z).normalized()
	hud.move_vector=Vector2(clampf(-h.signed_angle_to(aim,Vector3.UP)*1.72,-1.,1.),0.)
	pedal(91,&"accelerate",v<target-.18);pedal(92,&"brake",v>target+.37 or (target<.08 and v>.10))
func finish_qa() -> void:
	hud.move_vector=Vector2.ZERO
	pedal(91,&"accelerate",false);pedal(92,&"brake",false)
	game.return_to_menu();await ticks(10)
	print("WORLD_FOLLOW ",JSON.stringify(rows_meta)," ",checks-failures,"/",checks)
	quit(int(failures>0))
func run()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--zone="):zone=arg.trim_prefix("--zone=")
	if not check(await mount_solo(),"stock title/touch enters actual Solo"):quit(1);return
	fleet=game.session.fleet;hud=game.session.visit_controls
	regional=world.get_node_or_null("PanjMarketTaxi/RegionalRoadTraffic")
	if not check(is_instance_valid(regional),"production road traffic registered"):quit(1);return
	for i in 1200:
		if regional.route.ready:break
		await physics_frame
	mgr=regional if zone=="trunk" else world.find_child("LocalRoadTraffic",true,false)
	if not check(is_instance_valid(mgr),"requested zone has a real traffic manager, not a demo fixture"):quit(1);return
	if zone!="trunk":
		for i in 1800:
			if mgr.routes_ready():break
			await physics_frame
	var scenario:=pick_trunk() if zone=="trunk" else pick_local()
	if not check(not scenario.is_empty(),"found a scheduled route with an upcoming mapped turn"):quit(1);return
	tr=scenario.track
	print("FOLLOW_FIXTURE ",zone," ",scenario.id," minute ",scenario.minute," station ",scenario.s)
	var trip:int=scenario.id
	var station:float=scenario.s-(20. if zone=="trunk" else 38.)
	regional.clock.elapsed=180.-regional.clock.START
	owned=fleet.cars[0];start_ids=roster()
	var door:Vector3=fleet.door_position(owned,0)
	door.y=world.visit_floor_at(door.x,door.z)+.075;place(door);await ticks(20)
	hud._activate(&"context");await ticks(18)
	if not check(fleet.is_driver() and fleet.current==owned,"player actually boards the owner-car by its door"):await finish_qa();return
	var p:Vector3=tr.point(station);world.set_visit_focus(p)
	var floor_y:float=world.visit_floor_at(p.x,p.z)
	if not check(is_finite(floor_y),"test start belongs to playable world"):await finish_qa();return
	p.y=floor_y+owned.get_spawn_origin_height_m()+.09
	owned.freeze=true;owned.global_transform=Transform3D(Basis.looking_at(forward_at(station),Vector3.UP),p)
	owned.linear_velocity=Vector3.ZERO;owned.angular_velocity=Vector3.ZERO;owned.resume_after_recovery(p)
	pedal(92,&"brake",true);await ticks(24);owned.freeze=false;owned.sleeping=false;await ticks(35)
	if not check(visible(tr.point(scenario.s)),"driver is watching the actual scheduled approach"):await finish_qa();return
	regional.clock.elapsed=scenario.minute-regional.clock.START
	await ticks(36)
	if not check(not mgr.live.has(trip),"watched car does not materialize in front of driver"):await finish_qa();return
	cap_pitch(1100.)
	for i in 210:
		await physics_frame
		if mgr.live.has(trip):break
	if not check(mgr.live.has(trip),"looking away allowed genuine offscreen activation"):await finish_qa();return
	var lead:RefCounted=mgr.live[trip]
	var id:int=lead.body.get_instance_id()
	var was_unseen:=not visible(lead.body.global_position)
	cap_pitch(-1.18/.0022/maxf(.01,actor.sensitivity));await ticks(6)
	check(was_unseen and visible(lead.body.global_position),"same car was admitted offscreen then seen ahead")
	var prev:=owned.global_position;var prev_n:Vector3=lead.body.global_position
	var s0:=station;var lead0:float=lead.s;var h0:=forward_at(lead0)
	var peak_turn:=0.;var peak_step:=0.;var peak_nstep:=0.;var distance:=0.;var min_gap:=INF;var max_gap:=0.;var max_dev:=0.;var peak:=0
	var wheels:=0;var supported:=0;var looked_off:=0;var reacquired:=false;var looked_back:=false
	pedal(92,&"brake",false)
	for i in 3000:
		if not mgr.live.has(trip) or mgr.live[trip]!=lead or not is_instance_valid(lead.body) or lead.body.get_instance_id()!=id:
			fault="watched trip/body disappeared or changed";break
		var lp:Vector3=lead.body.global_position
		var now:=owned.global_position
		var step:=now.distance_to(prev);var nstep:=lp.distance_to(prev_n)
		peak_step=maxf(peak_step,step);peak_nstep=maxf(peak_nstep,nstep);distance+=step
		if step>.85 or nstep>.85:fault="discontinuous player or traffic transform";break
		prev=now;prev_n=lp
		station=closest_local(station,now)
		max_dev=maxf(max_dev,flat(now-tr.point(station)).length())
		var gap:=flat(now-lp).length();min_gap=minf(min_gap,gap);max_gap=maxf(max_gap,gap)
		peak_turn=maxf(peak_turn,absf(h0.signed_angle_to(forward_at(lead.s),Vector3.UP)))
		peak=maxi(peak,mgr.live.size())
		if i%6==0:
			wheels+=1;supported+=int(owned.observed().contact_count>=3)
		if i==160:cap_pitch(1100.)
		if i>162 and i<204 and not visible(lp):looked_off+=1
		if i==204:cap_pitch(-1.18/.0022/maxf(.01,actor.sensitivity));looked_back=true
		if looked_back and visible(lp):reacquired=true
		if lead.s-lead0>=92. and station-s0>=66. and peak_turn>=deg_to_rad(16.) and i>=216:break
		drive(station,lead.s,flat(owned.linear_velocity).length(),lead.speed)
		await physics_frame
	rows_meta={"zone":zone,"id":trip,"scheduled_game_min":scenario.minute,"body_id":id,"traffic_m":lead.s-lead0,"player_station_m":station-s0,"player_path_m":distance,"turn_deg":rad_to_deg(peak_turn),"min_center_gap":min_gap,"max_center_gap":max_gap,"worst_player_step_m":peak_step,"worst_traffic_step_m":peak_nstep,"max_lane_m":max_dev,"offscreen_ticks":looked_off,"camera_reacquired":reacquired,"supported":supported,"wheel_samples":wheels,"peak_local_hulls":peak,"fault":fault}
	check(fault.is_empty() and lead.s-lead0>=72. and station-s0>=52. and peak_turn>=deg_to_rad(16.),"real player car follows same physical trip around a mapped bend")
	check(looked_off>=12 and reacquired,"turning the camera away and back does not replace the followed car")
	check(max_gap<65. and min_gap>4.6 and max_dev<4.4 and distance>=52.,"player advances on driveable lane at safe following distance without pushes")
	check(wheels>25 and supported>=wheels*.94 and roster()==start_ids and start_ids.size()==4 and fleet.original_roster_intact() and fleet.current==owned,"native tyres stay supported and all four owner cars keep their identities")
	check(peak>0 and peak<=({"panj":4,"village":3,"trunk":4}[zone]),"bounded number of local traffic hulls")
	await finish_qa()
