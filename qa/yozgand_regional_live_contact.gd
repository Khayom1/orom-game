extends "res://qa/yozgand_world_physics_stress.gd"
## Timetable initiates the native car itself, no free-spawn or forced driving.
## Observer is staged for watch, yield and stream-out situations; a second
## test fixture is one of four original, unmodified physical private vehicles.
const Times:=preload("res://game/yozgand/regional_traffic_day.gd")
var reg:Node
var tr:RefCounted
var step_peak:=0.
func look_along(delta:Vector3)->void:
	actor.yaw=atan2(-delta.x,-delta.z);actor.pivot.rotation.y=actor.yaw
func put(p:Vector3)->void:
	place(p+Vector3.UP*.06)
func curb(pose:Transform3D)->Vector3:return pose*Vector3(4.8,.0,0)
func run()->void:
	if not check(await mount_solo(),"ordinary title/touch reaches original four-car Solo scene"):quit(1);return
	reg=world.get_node("PanjMarketTaxi/RegionalRoadTraffic");await ticks(150)
	if not check(reg.route.ready,"through schedule and both tracks prepared"):quit(1);return
	var minute:=850.;var candidate:Dictionary
	for r:Dictionary in Times.candidates(minute,reg.route):
		if r.direction==0 and r.station>2500. and r.station<4600.:
			candidate=r;break
	if not check(not candidate.is_empty(),"independent logical commuter already halfway between distant settlements"):quit(1);return
	var orig:Array=[]
	for v:Node in game.session.fleet.cars:orig.append(v.get_instance_id())
	tr=reg.route.outbound
	var pos:Vector3=tr.point(candidate.station);var camera_p:=curb(tr.pose(candidate.station-40.))
	reg.clock.elapsed=200.-reg.clock.START;put(camera_p);look_along(pos-camera_p);await ticks(84)
	check(reg.live.is_empty() and reg._visible(pos),"no car is installed during dark off-duty time; camera actually sees chosen lane")
	reg.clock.elapsed=minute-reg.clock.START
	var missed:int=reg.rejected_visibility;await ticks(60)
	check(not reg.live.has(candidate.id) and reg.rejected_visibility>missed,"watched street does not receive a popping-in timetable actor")
	look_along(camera_p-pos)
	for k in 200:
		await physics_frame
		if reg.live.has(candidate.id):break
	if not check(reg.live.has(candidate.id) and not reg.last_spawn_watched,"unwatched real commuter materializes after turning the camera away"):quit(1);return
	var car:RefCounted=reg.live[candidate.id];var id:int=car.body.get_instance_id();var last:Vector3=car.body.global_position
	for k in 270:
		await physics_frame
		step_peak=maxf(step_peak,last.distance_to(car.body.global_position));last=car.body.global_position
		if car.speed>=7.4:break
	check(car.speed>=7.4 and car.wheel_travel>2. and car.casts>5,"unforced through car reaches ordinary road speed")
	var who:Vector3=tr.point(car.s+19.);put(who);await ticks(9)
	var frozen:=actor.global_position;var stopped:=false;var min_dist:=INF
	for k in 540:
		await physics_frame
		min_dist=minf(min_dist,actor.global_position.distance_to(car.body.global_position))
		if car.speed<.035 and car.mode==&"yielding" and car.s>candidate.station+2.:stopped=true;break
	var floor_motion:=Vector2(actor.global_position.x-frozen.x,actor.global_position.z-frozen.z).length()
	check(stopped and min_dist>2.20 and min_dist<5.6 and floor_motion<.15,"physical foot traveller causes a full advance yield with no displacement")
	print("REGIONAL_PERSON_GAP ",min_dist," no_push_m=",floor_motion," speed_at_hold=",car.speed)
	var stop_s:float=car.s;put(curb(tr.pose(car.s+14.)));await ticks(244)
	check(car.s>stop_s+5. and car.speed>2.2,"through driver resumes after the pedestrian leaves")
	var private_car:RigidBody3D=game.session.fleet.cars[2];var prior:=private_car.global_transform
	var ahead:Transform3D=tr.pose(car.s+20.)
	private_car.freeze=true;private_car.global_transform=Transform3D(ahead.basis,ahead.origin+Vector3.UP*private_car.get_spawn_origin_height_m())
	var rest:=private_car.global_position;var near:=INF;var yielding:=false
	for k in 600:
		await physics_frame
		near=minf(near,rest.distance_to(car.body.global_position))
		if car.speed<.035 and car.mode==&"yielding":yielding=true;break
	check(yielding and near>4.0 and near<8.0 and private_car.global_position.distance_to(rest)<.02,"full private Corolla-size chassis holds traffic without overlapping either body")
	private_car.global_transform=prior;private_car.freeze=false
	put(curb(tr.pose(car.s+14.)));await ticks(170)
	check(car.speed>.8 and car.body.get_instance_id()==id,"same streamed body resumes a second time")
	var low_s:float=car.s
	var render_vehicle:MeshInstance3D=car.skin.shell.find_children("*","MeshInstance3D",true,false)[0]
	check(render_vehicle.visibility_range_end<=175. and render_vehicle.visibility_range_end_margin>=8.,"fully distant painted body has explicit far visibility edge")
	put(tr.point(car.s+274.)+Vector3.UP*.04);await ticks(65)
	check(not reg.live.has(candidate.id) and reg._delays.has(candidate.id),"far collider retired while route keeps the measured delay")
	var later:=Times.candidates(reg._now,reg.route,reg._delays);var res:=INF
	for r:Dictionary in later:
		if r.id==candidate.id:res=absf(r.station-low_s)
	check(res<38.,"rerender estimate near last drive rather than skipping stopped traffic")
	var own:Array=[]
	for v:Node in game.session.fleet.cars:own.append(v.get_instance_id())
	check(orig==own and reg.peak_live<=2 and reg.peak_detail<=1,"all private fleet ownership and near limits retained")
	print("REGIONAL_CONTACT ",{"trip":candidate.id,"physical_body":id,"stop_m":min_dist,"CarCarGap":near,"pops_refused":reg.rejected_visibility,"profile_max_jump":step_peak,"casts":car.casts,"player_delta_xz":floor_motion,"max_near":reg.peak_detail,"delay_regain_m":res})
	game.return_to_menu();await ticks(8)
	print("REGIONAL_LIVE ",checks-failures,"/",checks);quit(0 if failures==0 else 1)
