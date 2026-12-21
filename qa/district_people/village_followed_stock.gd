extends SceneTree
## Observer-only full stock test. Seeks the real game clock, then follows
## behind one actual child through the existing route; no actor positions
## or navigation calls injected. The synthetic car exercises one game-side
## safety decision at the 2nd crossing; it is not a real local traffic count.
const Follow=preload("res://game/people/village_route_follower.gd")
var total:=0
var bad:=0
var session:CanvasLayer
var game:Node3D
var d:Node3D
var parent_motion
var market:Node3D
func _initialize()->void:run.call_deferred()
func check(ok:bool,msg:String)->bool:
	total+=1
	if not ok:bad+=1;printerr("FOLLOW_FAIL ",msg)
	return ok
func finish()->void:
	print("VILLAGE_FOLLOW_NATIVE ",total-bad,"/",total)
	if is_instance_valid(game):game.queue_free()
	await process_frame;quit(0 if bad==0 else 1)
func aim(p:Vector3,t:Vector3)->void:
	var b:CharacterBody3D=session.visitor
	p.y=session.world.visit_floor_at(p.x,p.z)+.08
	b.reset_motion();b.global_position=p;b.last_safe_position=p
	var rel:=t-(p+Vector3.UP*1.55)
	b.yaw=atan2(-rel.x,-rel.z);b.pitch=atan2(rel.y,Vector2(rel.x,rel.z).length())
	session.world.set_visit_focus(p)
func start() -> bool:
	root.size=Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame;game=current_scene
	var btn:=game.find_child("SoloButton",true,false) as Button
	if not btn:return false
	var pt:=root.get_final_transform()*btn.get_global_rect().get_center()
	for press:bool in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=pt;e.pressed=press;Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	for i in 1600:
		await physics_frame
		session=game.session
		if is_instance_valid(session) and not game._loading and session.active():break
	if not is_instance_valid(session) or not session.active():return false
	market=session.world.get_node_or_null("DistrictMarketLife")
	if not market:return false
	d=market.get_node_or_null("DistrictResidents")
	if not d:return false
	for i in 180:
		if d.village_school.bound:break
		await physics_frame
	if not d.village_school.bound:return false
	parent_motion=d.village_motion
	if not session.visitor.first_person:session.visitor.toggle_camera()
	return true
func pose_behind(a:CharacterBody3D)->void:
	var at:Vector3=a.global_position;var dest:Vector3=a.road[a.foot_index];var go:=dest-at;go.y=0.
	if go.length_squared()<.04:go=Vector3(sin(a.y_face),0.,cos(a.y_face))
	var eye:=at-go.normalized()*4.0
	aim(eye,at+Vector3.UP*.95)
func obstacle()->StaticBody3D:
	var xz:Vector2=(Follow.ROAD[Follow.WAIT_EDGE]+Follow.ROAD[Follow.CLEAR_EDGE])*.5
	var b:=StaticBody3D.new();b.name="QAStationaryTraffic";b.collision_layer=16;b.collision_mask=0
	var c:=CollisionShape3D.new();var hull:=BoxShape3D.new()
	hull.size=Vector3(4.5,1.35,1.8);c.shape=hull;c.position.y=.79;b.add_child(c)
	b.position=Vector3(xz.x,session.world.visit_floor_at(xz.x,xz.y),xz.y);session.world.add_child(b)
	return b
func run()->void:
	if not check(await start(),"normal stock Solo title and physical native village school"):await finish();return
	var mode:bool="--leave" in OS.get_cmdline_user_args()
	var sc:Node3D=d.village_school.school
	aim(sc.to_global(Vector3(-10.1,0.,2.7)),sc.to_global(Vector3(-8.,1.1,0.)))
	var target:=""
	for i in 19000:
		market.clock.elapsed=719.-476.+float(mini(128,i/60))
		await physics_frame
		if i%14==0:
			if target.is_empty():
				for id:String in parent_motion.trips:
					if parent_motion.trips[id] in ["to_curb","crossing","leaving"] and d.walkers.has(id):target=id;break
			if d.walkers.has(target):pose_behind(d.walkers[target])
		if target in parent_motion.extension.actors:break
		if i%1200==0:print("FOLLOW_PICK ",i," pupil=",target," trips=",parent_motion.trips)
	if not check(not target.is_empty() and parent_motion.extension.actors.has(target),"following a real pupil at old-route end starts optional shoulder"):await finish();return
	var extension=parent_motion.extension
	var a:CharacterBody3D=d.walkers[target]
	var start_distance:float=a.distance_walked;var finish_station:=Vector3(Follow.ROAD[-1].x,0.,Follow.ROAD[-1].y)
	var actor_id:=a.get_instance_id()
	var largest:=0.;var highest:=0.;var grounded:=0;var step_samples:=0;var observed_turns:=0;var max_followed:=0;var max_walkers:=0
	var crossing_ticks:=0;var curb_held:=0;var initial_clock:float=market.clock.elapsed
	var previous:Vector3=a.global_position;var jam:StaticBody3D
	var remove_after_holds:=60
	for i in 36000:
		market.clock.elapsed=initial_clock+float(i)/60.
		await physics_frame
		if not d.walkers.has(target):break
		if i%16==0:
			if mode and i>780:
				var facing_away:=a.global_position+Vector3(14.,0.,-14.)
				aim(facing_away,facing_away+Vector3(7.,1.2,-7.))
			else:pose_behind(a)
		max_followed=maxi(max_followed,extension.actors.size());max_walkers=maxi(max_walkers,d.walkers.size())
		if not extension.actors.has(target):break
		if a.get_instance_id()!=actor_id or d.village_school.room.seated.has(target):
			check(false,"duplicated or replaced body");await finish();return
		var r:Dictionary=extension.actors[target]
		if not mode and jam==null and remove_after_holds>0 and r.edge in [6,7]:
			jam=obstacle()
		if jam!=null and i%4==0 and r.edge==Follow.WAIT_EDGE and a.guided_arrived:
			curb_held+=1
			if curb_held>=remove_after_holds:
				jam.queue_free();jam=null;remove_after_holds=-1
		if r.crossing:
			crossing_ticks+=1
			if jam!=null or not a.crossing_lock:
				check(false,"pupil enters occupied lane or road conversation enabled");await finish();return
		var delta:Vector3=a.global_position-previous;previous=a.global_position
		largest=maxf(largest,Vector2(delta.x,delta.z).length());highest=maxf(highest,absf(delta.y))
		grounded+=int(a.is_on_floor());step_samples+=1
		if a.current_clip=="walk" and delta.length()>.003:observed_turns+=1
		if i%3600==0:print("FOLLOW_CHUNK ",i," pos=",a.global_position," edge=",r.edge," contact=",a.blocked_ticks," held=",curb_held)
		if r.ended:break
	check(max_followed<=Follow.MAX_FOLLOWED and max_walkers<=d.WALKERS,"bounded visible pupil and unchanged district pedestrian budget")
	if mode:
		check(not extension.actors.has(target) and extension.released>0 and extension.finished==0,"lost observer despawns the selected walker offscreen rather than completing remote segment")
		if jam!=null:jam.queue_free()
		await finish();return
	check(d.walkers.has(target) and extension.finished>0,"the original body reaches the public marker shoulder")
	check(Vector2(a.global_position.x-finish_station.x,a.global_position.z-finish_station.z).length()<=.35,"final public point, not a home")
	check(curb_held>=60 and crossing_ticks>=70 and extension.crossings>=1,"real stock pause before occupied second crossing and later motion across it")
	check(largest<.15 and highest<.19 and grounded>step_samples*.96 and observed_turns>14000,"continuous grounded animated body with no warp")
	check(a.distance_walked-start_distance>510. and a.distance_walked-start_distance<535.,"bounded measured second leg completes ~518 m")
	print("FOLLOW_SUMMARY ",target," followed_cap=",max_followed," walkers=",max_walkers," loc=",a.global_position," travel=",a.distance_walked-start_distance," grounded=",grounded,"/",step_samples," step=",largest," rise=",highest," second_cross_ticks=",crossing_ticks," occupied_hold_samples=",curb_held," gait_ticks=",observed_turns)
	if jam!=null:jam.queue_free()
	await finish()
