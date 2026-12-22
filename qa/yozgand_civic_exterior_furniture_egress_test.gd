extends "res://qa/yozgand_sidearm_touch_test.gd"
## Two local outdoor furniture cases, never a claim about all indoor seating.
## One initial public approach placement per site. Subsequent body movement
## and the test jump use only ordinary game controls.
var actor:CharacterBody3D
var utility:Node3D
func ticks(n:int)->void:
	for i in n:await physics_frame
func in_local()->Vector3:return utility.to_local(actor.global_position)
func steer(dest:Vector3,strength:=.83)->bool:
	var w:=utility.to_global(dest)-actor.global_position
	w.y=0.
	if w.length()<.09:c.move_vector=Vector2.ZERO;return true
	actor.yaw=atan2(-w.x,-w.z)
	c.move_vector=Vector2.UP*clampf(w.length()*1.35,.20,strength)
	return false
func walk(dest:Vector3,label:String,frames_limit:=310)->bool:
	var init:=in_local()
	var prev:=init
	var halt:=0
	for i in frames_limit:
		if steer(dest):
			await ticks(5);print("FURNITURE_WALK ",label," from=",init," to=",in_local()," grounds=",actor.is_on_floor());return true
		await physics_frame
		var p:=in_local()
		halt=halt+1 if p.distance_to(prev)<.004 else 0
		if halt>70:break
		prev=p
	c.move_vector=Vector2.ZERO;await ticks(6)
	print("FURNITURE_WALK_HOLD ",label," from=",init," at=",in_local()," target=",dest)
	return false
func leap(dest:Vector3,label:String,strength:=1.0)->Vector3:
	var init:=in_local();var hi:=init.y;var no_floor:=0;var tick_x:=99.
	steer(dest,strength)
	if not touch(&"jump"):return init
	for i in 86:
		await physics_frame
		var p:=in_local()
		hi=maxf(hi,p.y)
		if not actor.is_on_floor():no_floor+=1
		if p.x < -1.29:tick_x=minf(tick_x,float(i))
		steer(dest,strength)
		if no_floor>9 and actor.is_on_floor() and i>=37:break
	c.move_vector=Vector2.ZERO;await ticks(8)
	print("FURNITURE_JUMP ",label," from=",init," to=",in_local()," high_y=",hi," air_ticks=",no_floor," crossed_cage_tick=",tick_x," target=",dest)
	return in_local()
func stage_public(which:String,start:Vector3)->void:
	utility=s.world.get_node("CivicDestinations/"+which)
	var at:=utility.to_global(start);at.y=s.world.visit_floor_at(at.x,at.z)+.065
	actor.reset_motion();actor.global_position=at;actor.last_safe_position=at
	s.world.set_visit_focus(at);await ticks(28)
func probe_gap(case:String,goal:Vector3)->void:
	var original:=in_local();var hulls:Array[String]=[]
	for i in 90:
		steer(goal)
		await physics_frame
		for j in actor.get_slide_collision_count():
			var c0:=actor.get_slide_collision(j).get_collider_shape() as Node
			if is_instance_valid(c0) and not str(c0.get_path()) in hulls:hulls.append(str(c0.get_path()))
	var trapped:=in_local()
	c.move_vector=Vector2.ZERO;await ticks(4)
	var escaped:=await walk(original,case+" reverse through actual public space",180)
	print("FURNITURE_GAP ",case," from=",original," toward=",trapped," blocker=",hulls," reverse_ok=",escaped)
	if case=="bench gap":
		var both:=hulls.any(func(p:String):return p.ends_with("/C13")) and hulls.any(func(p:String):return p.ends_with("/C16"))
		check(both and trapped.z<9.0 and escaped,"paired stock seat solids block the narrow gap but allow reversal")
func run()->void:
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"native stock Solo"):await finish();return
	actor=s.visitor
	await stage_public("bus",Vector3(-33.9,0,4))
	await walk(Vector3(-33.9,0,6),"original pedestrian shelter approach")
	await walk(Vector3(-40.84,0,7.87),"front of the two outdoor benches")
	await probe_gap("bench gap",Vector3(-40.84,0,9.9))
	await walk(Vector3(-42.04,0,8.24),"front of cedar bench")
	var bench:=await leap(Vector3(-42.04,0,9.22),"real bench step/jump test",.83)
	var bench_exit:=await walk(Vector3(-41.9,0,7.4),"exit front of cedar bench",180)
	print("FURNITURE_SUPPORT bus_entry_y=",bench.y," public_exit=",bench_exit)
	check(absf(bench.y-.525)<.03 and bench_exit,"actual cedar seat briefly supports a jump and allows the public exit")
	await stage_public("shop",Vector3(.50,0,15.5))
	await walk(Vector3(.5,0,10.48),"original shop forecourt")
	await walk(Vector3(-4.48,0,5.00),"outside front of original porch display")
	var shelf:=await leap(Vector3(-4.55,0,3.06),"actual jump toward public low display",1.)
	if shelf.y>.52:
		await probe_gap("display/outer facade squeeze",Vector3(-4.55,0,2.35))
	var shelf_exit:=await walk(Vector3(-4.48,0,5.00),"porch display natural exit",210)
	print("FURNITURE_SUPPORT shop_entry_y=",shelf.y," public_exit=",shelf_exit)
	check(shelf_exit,"tested porch display approach permits ordinary public return; no claim of landing on display")
	await finish()
