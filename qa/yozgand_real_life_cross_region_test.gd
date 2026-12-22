extends SceneTree
## One stock Solo session. Stage only between labelled samples; all within-leg movement is native input.
var checks:=0
var failures:=0
var game:Node
var visit:CanvasLayer
var world:Node3D
var actor:CharacterBody3D
var controls:Control
var result:Dictionary={}
var placements:int=0
func _initialize()->void:run.call_deferred()
func tick(n:int=1)->void:
	for i in n:await physics_frame
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("LIFE_CROSS_FAIL ",label)
	else:print("LIFE_CROSS_PASS ",label)
	return ok
func key(code:Key,pressed:bool)->void:
	var k:=InputEventKey.new()
	k.keycode=code;k.physical_keycode=code;k.pressed=pressed
	Input.parse_input_event(k);Input.flush_buffered_events()
func tap_at(at:Vector2)->void:
	for down:bool in [true,false]:
		var t:=InputEventScreenTouch.new()
		t.index=4;t.position=at;t.pressed=down
		Input.parse_input_event(t);Input.flush_buffered_events()
		await tick(2)
func tap_action(action:StringName)->bool:
	var centers:Dictionary=controls.action_centers()
	if not centers.has(action):return false
	await tap_at(Vector2(centers[action])*Vector2(root.size)/controls.viewport_size())
	return true
func ground(at:Vector3,offset:float=.14)->Vector3:
	return Vector3(at.x,world.visit_floor_at(at.x,at.z)+offset,at.z)
func place(at:Vector3)->void:
	placements+=1
	actor.reset_motion()
	actor.global_position=at
	actor.last_safe_position=at
	world.set_visit_focus(at)
	await tick(35)
func face(d:Vector3)->void:
	actor.yaw=atan2(-d.x,-d.z)
func along(to:Vector3,tolerance:float=.16,cap:int=400)->Dictionary:
	var stats:={"start":str(actor.global_position),"ticks":0,"grounded":0,"peak_dx":0.,"peak_dy":0.,"distance":0.,"arrived":false,"discontinuous":false}
	var was:=actor.global_position
	key(KEY_W,true)
	for i in cap:
		var d:Vector3=(to-actor.global_position).slide(Vector3.UP)
		if d.length()<=tolerance:
			stats.arrived=true;break
		face(d);await tick()
		var at:=actor.global_position
		var moved:float=at.slide(Vector3.UP).distance_to(was.slide(Vector3.UP))
		stats.peak_dx=maxf(stats.peak_dx,moved);stats.peak_dy=maxf(stats.peak_dy,absf(at.y-was.y));stats.distance+=moved
		stats.ticks+=1;stats.grounded+=int(actor.is_on_floor())
		if moved>.25 or absf(at.y-was.y)>.50:stats.discontinuous=true
		was=at
	key(KEY_W,false)
	await tick(23)
	stats.end=str(actor.global_position)
	stats.target_error=actor.global_position.slide(Vector3.UP).distance_to(to.slide(Vector3.UP))
	return stats
func native_maneuver()->void:
	await place(ground(Vector3(-520,0,-534)))
	actor.yaw=PI
	var start:=actor.global_position
	key(KEY_W,true);key(KEY_SHIFT,true)
	var peak:=0.;var rise_ticks:=-1;var ground_ticks:=0;var max_tick:=0.;var early:Array[float]=[];var late:Array[float]=[]
	var prev:=actor.global_position
	for i in 780:
		await tick()
		var now:=actor.global_position
		var dx:=now.slide(Vector3.UP).distance_to(prev.slide(Vector3.UP))
		prev=now
		max_tick=maxf(max_tick,dx)
		var speed:=dx*60.
		peak=maxf(peak,speed)
		ground_ticks+=int(actor.is_on_floor())
		if speed>=4.23 and rise_ticks<0:rise_ticks=i+1
		if i>=90 and i<190:early.append(speed)
		if i>=595 and i<695:late.append(speed)
	var pos_reverse:=actor.global_position
	key(KEY_W,false);key(KEY_S,true)
	var turn_ticks:=-1;var motion_reverse_ticks:=-1;var overrun:=0.;var max_yaw:=0.
	var prior_yaw:float=actor.avatar.rotation.y
	for m in 85:
		await tick()
		var d:=actor.global_position.z-prev.z
		prev=actor.global_position
		if turn_ticks<0 and d<-.005:turn_ticks=m+1
		if motion_reverse_ticks<0 and d*60. < -4.23:motion_reverse_ticks=m+1
		overrun=maxf(overrun,actor.global_position.z-pos_reverse.z)
		max_yaw=maxf(max_yaw,absf(rad_to_deg(angle_difference(prior_yaw,actor.avatar.rotation.y))))
		prior_yaw=actor.avatar.rotation.y
	var stop_at:=actor.global_position
	key(KEY_S,false);key(KEY_SHIFT,false)
	var stop_ticks:=-1
	for m in 70:
		await tick()
		var d:=actor.global_position.distance_to(prev)
		prev=actor.global_position
		if stop_ticks<0 and d<.001:stop_ticks=m+1
	early.sort();late.sort()
	result["yozgand_maneuver"]={"rise_90pct_s":float(rise_ticks)/60.,"max_speed_mps":peak,"sprint_m":(pos_reverse-start).slide(Vector3.UP).length(),"sprint_grounded_frames":ground_ticks,
		"steady_early_mps":early[50],"steady_late_mps":late[50],"max_horizontal_tick_m":max_tick,"reverse_first_back_s":float(turn_ticks)/60.,
		"reverse_90pct_s":float(motion_reverse_ticks)/60.,"reverse_overrun_m":overrun,"reverse_skin_yaw_peak_deg_per_tick":max_yaw,
		"release_stop_s":float(stop_ticks)/60.,"release_stop_distance_m":actor.global_position.slide(Vector3.UP).distance_to(stop_at.slide(Vector3.UP))}
	check(rise_ticks>1 and rise_ticks<50 and peak>=4.23 and max_tick<.12,"native bounded sustained sprint and acceleration")
	check(ground_ticks>=760 and absf(early[50]-late[50])<.15,"ground support, no fatigue slowdown")
	check(turn_ticks>1 and turn_ticks<60 and motion_reverse_ticks>turn_ticks and overrun<2. and stop_ticks>1 and stop_ticks<55,"real inertia and reversal, releases to a stop")
func door_h122()->void:
	var opens:Node=visit.solo_openings
	var row:Dictionary=opens.leaves[3]
	var door:AnimatableBody3D=row.body
	var house:=door.get_parent_node_3d()
	var z:=-5.12
	var outer:=house.to_global(Vector3(0,.10,z-1.3))
	var inner:=house.to_global(Vector3(0,.10,z+1.60))
	await place(outer)
	var closed:=await along(inner,.16,75)
	check(not closed.arrived and house.to_local(actor.global_position).z<z-.1 and actor.is_on_floor(),"H122 real closed door rejects normal walking")
	var prompt:bool=int(opens.candidate)==3 and controls.context_action==opens.ACTION
	check(prompt and await tap_action(&"context"),"H122 visible prompt receives real touch")
	await tick(65)
	var opened:bool=row.goal_open and not row.blocked and absf(door.rotation.y-float(row.opened))<.01
	var near_sample:={"x":house.to_local(actor.global_position).x,"offset_m":z-house.to_local(actor.global_position).z,"angle_deg":rad_to_deg(door.rotation.y),"blocked":bool(row.blocked),"goal_open":bool(row.goal_open),"opened":opened}
	print("LIFE_H122_NEAR ",JSON.stringify(near_sample))
	var backed:Dictionary={}
	if not opened:
		backed=await along(outer,.15,85)
		for tries in 2:
			if await tap_action(&"context"):await tick(68)
			opened=row.goal_open and not row.blocked and absf(door.rotation.y-float(row.opened))<.01
			if opened:break
	check(opened,"H122 physical hinge opens directly or after backing off using real input")
	var enter:=await along(inner,.15,130)
	var leave:=await along(outer,.15,130)
	check(enter.arrived and leave.arrived and not enter.discontinuous and not leave.discontinuous,"H122 native entry/exit over threshold without a rescue")
	result["h122"]={"closed":closed,"open_ok":opened,"close_range_attempt":near_sample,"back_off":backed,"entered":enter,"left":leave}
func chorsu()->void:
	var data:Array=world.get_node("DocumentedWaterPoints").placements
	var coords:Array=data[0].coordinates
	var a:=Vector2(coords[1][0],coords[1][1]);var b:=Vector2(coords[2][0],coords[2][1])
	var d:=(b-a).normalized();var start:=a.lerp(b,.54)
	await place(ground(Vector3(start.x,0,start.y)))
	face(Vector3(-d.x,0,-d.y))
	var began_dry:bool=actor.is_on_floor() and not actor.in_water
	var active:=false;var toggles:=0;var wet:=0;var ground_ticks:=0;var deep:=false;var max_depth:=0.;var i_end:=0
	key(KEY_S,true)
	for i in 220:
		await tick();i_end=i+1
		var wet_now:bool=actor.in_water
		if wet_now!=active:toggles+=1;active=wet_now
		if wet_now:wet+=1;max_depth=maxf(max_depth,actor.swim_motion.depth)
		ground_ticks+=int(actor.is_on_floor());deep=deep or actor.swimming
		if (Vector2(actor.global_position.x,actor.global_position.z)-start).dot(d)>=4.9:break
	key(KEY_S,false);await tick(25)
	var ended_dry:bool=actor.is_on_floor() and not actor.in_water
	result["chorsu_wade"]={"started_dry":began_dry,"ended_dry":ended_dry,"depth_m":max_depth,"supported":ground_ticks,"ticks":i_end,"wet_ticks":wet,"state_changes":toggles,"swim":deep}
	check(began_dry and ended_dry and toggles==2 and wet>40 and ground_ticks==i_end and not deep,"Chorsu actual native dry→ankle wade→dry on supported floor")
func route_leg(station_before:float,station_after:float,label:String)->void:
	var route:Node3D=world.corridor
	await place(ground(route.point_at(station_before)))
	var goal:Vector3=route.point_at(clampf(station_after,0.,route.length_m))
	if station_after>route.length_m:
		goal=world.panj.to_global(Vector3(0.,0.,-(station_after-route.length_m)))
	var leg:=await along(goal,.22,450)
	var q:=actor.global_position
	leg["end_station"]=route.nearest(Vector2(q.x,q.z)).x
	leg["panj_local_z"]=world.panj.to_local(q).z
	result[label]=leg
	check(leg.arrived and not leg.discontinuous and leg.grounded>=leg.ticks-5 and leg.distance>=4.,label+" native foot travel continuously supported")
	if station_after>route.length_m:
		var h:=actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*.22,q-Vector3.UP*.20,1,[actor.get_rid()]))
		var support:Node=h.get("collider") as Node
		leg["end_support"]=str(support.name) if is_instance_valid(support) else ""
		check(leg.panj_local_z<-5. and world.panj.contains_ground(q.x,q.z) and (leg.end_support=="PadSupport"),"walk physically reaches authored Panj pad beyond corridor end")
func bench_panj()->void:
	var site:Node3D=world.panj.art.get("pharmacy") as Node3D
	if not check(is_instance_valid(site),"Panj real pharmacy streamed"):return
	var xs:=-2.427;var zs:=2.288
	var entry:=site.to_global(Vector3(0,.08,4.65))
	await place(entry)
	var through:=await along(site.to_global(Vector3(0,.06,1.08)),.16,170)
	var before_bench:=await along(site.to_global(Vector3(xs,.06,1.10)),.14,165)
	var sp:=actor.get_world_3d().direct_space_state
	var down:=sp.intersect_ray(PhysicsRayQueryParameters3D.create(site.to_global(Vector3(xs,1.2,zs)),site.to_global(Vector3(xs,.15,zs)),1,[actor.get_rid()]))
	var top:Vector3=site.to_local(down.get("position",Vector3.INF))
	var waist:=sp.intersect_ray(PhysicsRayQueryParameters3D.create(site.to_global(Vector3(xs,.75,1.55)),site.to_global(Vector3(xs,.75,2.37)),1,[actor.get_rid()]))
	check(through.arrived and before_bench.arrived and not through.discontinuous and not before_bench.discontinuous,"Panj ordinary entry through authored doorway and to waiting bench")
	check(top.is_finite() and top.y>.46 and top.y<.54 and waist.is_empty(),"bench real seat and empty waist space; no invisible tall box")
	face(site.global_basis.z)
	key(KEY_W,true);key(KEY_SPACE,true)
	var airborne:=0;var landing:=-999.;var reached:=false;var h:=-INF
	for i in 110:
		await tick()
		if i==4:key(KEY_SPACE,false)
		var q:=site.to_local(actor.global_position)
		h=maxf(h,q.y);airborne+=int(not actor.is_on_floor())
		if q.z>=2.03 and not reached:key(KEY_W,false);reached=true
		if actor.is_on_floor() and absf(q.y-top.y)<.055 and q.z>1.95 and q.z<2.60:landing=q.y;break
	key(KEY_W,false);key(KEY_SPACE,false)
	check(airborne>9 and is_finite(top.y) and absf(landing-top.y)<.055,"real native jump lands physically on bench seat")
	var clear:=await along(site.to_global(Vector3(xs,.06,1.1)),.16,170)
	var center:=await along(site.to_global(Vector3(0,.06,1.08)),.15,170)
	var exit:=await along(entry,.17,180)
	check(clear.arrived and center.arrived and exit.arrived and not exit.discontinuous,"native feet leave bench and exit pharmacy without reposition")
	result["panj_pharmacy"]={"entry":through,"walk_to_bench":before_bench,"support_height_m":top.y,"waist_is_empty":waist.is_empty(),"airborne_ticks":airborne,"peak_y_m":h,"native_land_y_m":landing,"left_bench":clear,"exit":exit}
func run()->void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await tick(5);game=current_scene
	var button:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(button) and button.is_visible_in_tree(),"stock title"):await finish();return
	await tap_at(root.get_final_transform()*button.get_global_rect().get_center())
	for i in 2500:
		await tick()
		visit=game.get("session")
		if is_instance_valid(visit) and visit.active() and not game._loading and visit.fleet.parking_ready:break
	if not check(is_instance_valid(visit) and visit.active(),"stock touch opens Solo district"):await finish();return
	world=visit.world;actor=visit.visitor;controls=visit.visit_controls
	await native_maneuver()
	await door_h122()
	await chorsu()
	var route:Node3D=world.corridor
	var seam:float=route.station[route.cell_ranges[18].y]
	await route_leg(seam-4.5,seam+5.5,"stream_seam")
	await route_leg(route.length_m-5.2,route.length_m+7.2,"panj_arrival")
	await bench_panj()
	await finish()
func finish()->void:
	print("LIFE_CROSS_REPORT ",JSON.stringify({"checks":checks,"failed":failures,"setup_placements":placements,"samples":result}))
	if is_instance_valid(game):game.queue_free()
	await tick(3)
	quit(0 if failures==0 else 1)
