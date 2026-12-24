extends "res://qa/yozgand_world_physics_stress.gd"
## Real title, driver seat and stock controls. One test-only relocation of the
## parked car before measurement; no warps, scripted forces, recovery, focus
## writes, or disabled scenery during the measured drive. Private QA only.
## Default drives 420m across the rural relief corridor; --full-route explicitly tests the
## longer forward branch; a failed short leg never becomes a full-route pass.
const START_M := 3380.0
const SHORT_M := 3800.0
var car: RigidBody3D
var route: Node3D
var fleet: Node
var hud: Control
var seams := PackedFloat64Array()
var crossed := PackedFloat64Array()
var global_cell_ids:=PackedInt32Array()
var seam_supports: Array[Dictionary] = []
var last_s := 0.0
var furthest := 0.0
var driven := 0.0
var peak_step := 0.0
var peak_lane := 0.0
var peak_speed := 0.0
var supported := 0
var samples := 0
var stall := 0
var weak_seams := 0
var first_fault := ""
var next_note := START_M+100.0

func pressed(k:Key,down:bool)->void:
	# The mobile accelerator is an action finger, independent of the steering
	# stick. A simulated keyboard W would override analog steering in movement().
	var slot:=91 if k==KEY_W else 92
	if down: hud.action_fingers[slot]=&"accelerate" if k==KEY_W else &"brake"
	else: hud.action_fingers.erase(slot)

func release_inputs()->void:
	hud.move_vector=Vector2.ZERO
	pressed(KEY_W,false); pressed(KEY_SPACE,false)

func xz(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func position_on_map()->Vector3:return route.nearest(xz(car.global_position))
func horizontal(v:Vector3)->Vector3:return Vector3(v.x,0.,v.z)
func direction(p:float,q:float)->Vector3:
	return horizontal(route.point_at(q)-route.point_at(p)).normalized()

func stage_once()->void:
	var p:Vector3=route.point_at(START_M)
	world.set_visit_focus(p)
	var heading:=direction(START_M,START_M+3.)
	p.y=world.visit_floor_at(p.x,p.z)+car.get_spawn_origin_height_m()+.09
	var pose:=Transform3D(Basis.looking_at(heading,Vector3.UP),p)
	car.freeze=true
	car.global_transform=pose;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	car.resume_after_recovery(p)
	pressed(KEY_SPACE,true)
	await ticks(18); car.freeze=false; car.sleeping=false
	await ticks(45); release_inputs()

func aim_inputs(s:float,v:float)->void:
	# Use the same steer/throttle/brake state the touch controls expose. Look
	# farther on a straight road, slow before an authored map corner.
	var now_dir:=direction(s,s+2.)
	var bend:=0.
	for i in [5.,10.,17.,24.]:
		bend=maxf(bend,now_dir.angle_to(direction(s+i,s+i+2.)))
	var target:=lerpf(11.,3.6,smoothstep(.14,.9,bend))
	if s>route.length_m-18.:target=minf(target,3.2)
	var look:=clampf(3.5+v*.40,4.0,8.)
	var desired:=horizontal(route.point_at(s+look)-car.global_position)
	var forward:Vector3=horizontal(-car.global_basis.z).normalized()
	var angle:=forward.signed_angle_to(desired.normalized(),Vector3.UP)
	hud.move_vector=Vector2(clampf(-angle*1.75,-1.,1.),0.)
	pressed(KEY_W,v<target-.28)
	pressed(KEY_SPACE,v>target+.35)

func same_contiguous_station(previous_s:float,s:float,_step_m:float)->bool:
	return absf(s-previous_s)<=4.
func report(goal:float, stopped:float)->void:
	var contacts:Array=[]
	for b:Node3D in car.get_colliding_bodies():contacts.append(str(b.get_path()))
	print("CONTINUOUS_TRAVEL ",JSON.stringify({"start_setup_station_m":START_M,"requested_station_m":goal,
		"route_length_m":route.length_m,"last_station_m":last_s,"furthest_station_m":furthest,
		"net_station_advance_m":furthest-START_M,"physical_path_m":driven,"native_seams_m":Array(crossed),
		"seam_evidence":seam_supports,"unsupported_seams":weak_seams,"supported_samples":supported,"all_samples":samples,
		"max_frame_m":peak_step,"max_lateral_m":peak_lane,"max_speed_mps":peak_speed,
		"stopped_mps":stopped,"first_fault":first_fault,"blocking_contact_paths":contacts,
		"setup":"one parked-car staging before measurement; driver boarded from title in Solo"}))

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	if not check(await mount_solo(),"native stock Solo title entered"):quit(1);return
	fleet=game.session.fleet; hud=game.session.visit_controls; route=world.corridor; car=fleet.cars[0]
	var door:Vector3=fleet.door_position(car,0)
	door.y=world.visit_floor_at(door.x,door.z)+.07
	place(door); await ticks(16); hud._activate(&"context"); await ticks(15)
	if not check(fleet.is_driver() and fleet.current==car,"real context button boards stock driver"):quit(1);return
	await stage_once()
	var goal:=minf(SHORT_M,route.length_m-1.)
	if "--full-route" in OS.get_cmdline_user_args():goal=route.length_m-2.
	for cell_idx:int in route.cell_ranges.size():
		var row:Vector2i=route.cell_ranges[cell_idx]
		var boundary:float=route.station[row.y]
		if boundary>START_M+.5 and boundary<route.length_m-1.:
			seams.append(boundary);global_cell_ids.append(cell_idx)
	var next:=0
	var previous:=car.global_position
	furthest=position_on_map().x;last_s=furthest
	for i in ceili((goal-START_M)*60./2.8)+1800:
		var p:=car.global_position
		var map:=position_on_map()
		var s:=map.x
		if not map.is_finite():first_fault="left indexed route";break
		var v:=horizontal(car.linear_velocity).length()
		var advance:=p.distance_to(previous)
		if advance>.75: first_fault="discontinuous body step";break
		if not same_contiguous_station(last_s,s,advance): first_fault="station jumped";break
		driven+=advance; peak_step=maxf(peak_step,advance);peak_lane=maxf(peak_lane,map.z);peak_speed=maxf(peak_speed,v)
		previous=p;last_s=s;furthest=maxf(furthest,s)
		if s>=next_note:
			print("CONTINUOUS_PROGRESS station_m=%.2f path_m=%.2f seams=%d"%[s,driven,crossed.size()])
			next_note+=250.
		if map.z>4.2: first_fault="left authored road";break
		if i%6==0:
			samples+=1
			supported+=int(car.observed().contact_count>=3)
		while next<seams.size() and s>=seams[next]:
			crossed.append(seams[next])
			# The road may deliberately share the village ground mesh. Require
			# both real streaming entries and a live world-solid floor instead
			# of assuming each cell must create a duplicate road collider.
			var registered:bool=route.roads.has(global_cell_ids[next]) and route.roads.has(global_cell_ids[next]+1)
			var ground:=car.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(p+Vector3.UP*.1,p-Vector3.UP*2.5,1,[car.get_rid()]))
			var backed:bool=not ground.is_empty() and ground.normal.y>.55
			var wheels:=int(car.observed().contact_count)
			if wheels<3 or not registered or not backed:weak_seams+=1
			seam_supports.append({"before_cell":global_cell_ids[next],"after_cell":global_cell_ids[next]+1,"station_m":seams[next],
				"cells_registered":registered,"wheel_contacts":wheels,
				"floor":"none" if ground.is_empty() else str(ground.collider.get_path())})
			next+=1
		if s>=goal:break
		stall=stall+1 if (i>100 and advance<.004) else 0
		if stall>=180:first_fault="car stopped on route";break
		aim_inputs(s,v)
		await physics_frame
	if first_fault.is_empty() and furthest<goal:first_fault="requested station not reached"
	release_inputs();pressed(KEY_SPACE,true);await ticks(200)
	var stopped:=horizontal(car.linear_velocity).length()
	release_inputs()
	report(goal,stopped)
	check(first_fault.is_empty() and furthest>=goal and driven>=300. and crossed.size()>=2,"uninterrupted path passes requested station and two actual streamed road seams")
	check(peak_step<.75 and peak_lane<=4.2 and samples>100 and supported>=roundi(.95*samples) and weak_seams==0,"native support through all named seams; no body discontinuity")
	check(fleet.is_driver() and stopped<.30,"normal brake stops driver at end of measured path")
	game.return_to_menu(); await ticks(10)
	print("CONTINUOUS_ROUTE ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
