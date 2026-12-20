extends SceneTree
## Real hosted Solo scene, scripted observer and schedule time samples only.
## No script moves the workers, selects their post, or fakes their collision.
const Day := preload("res://game/yozgand/market_day.gd")
var passed := 0
var failed := 0
var game: Node3D
var session: CanvasLayer
var director: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, title: String) -> bool:
	if ok: passed += 1
	else:
		printerr("CIVIC_FAIL ",title)
		failed += 1
	return ok

func frames(n: int) -> void:
	for _i in n: await physics_frame

func place(pos: Vector3) -> void:
	var foot := Vector3(pos.x,session.world.visit_floor_at(pos.x,pos.z)+.16,pos.z)
	session.visitor.reset_motion()
	session.visitor.global_position = foot
	session.visitor.last_safe_position = foot
	session.world.set_visit_focus(foot)

func seek(minute: int) -> void:
	director.clock.elapsed = float(minute - Day.START)

func finish() -> void:
	print("CIVIC_WORKDAY ",passed,"/",passed+failed)
	if is_instance_valid(game): game.queue_free()
	await process_frame
	quit(1 if failed else 0)

func station(shift: Dictionary, role: StringName) -> int:
	return Day.post(shift, role)

func first_post_from(role: StringName, tag: StringName, minimum: int) -> int:
	for m in range(maxi(480,minimum),1200):
		var a := Day.at(m)
		var b := Day.at(m+4)
		if a[role] == tag and b[role] == tag: return m
	return -1

func run() -> void:
	for role: StringName in Day.SERVICES:
		var spec: Array = Day.SERVICES[role]
		var evening := Day.at(int(spec[4]))
		var dawn := Day.at(int(spec[3]))
		check(evening[role]==&"off_shift" and dawn[role]==&"handover","scheduled boundaries "+String(role))
	root.size = Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	game = current_scene as Node3D
	var b := game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(b) and b.is_visible_in_tree(),"real title Solo button"): await finish();return
	var point := root.get_final_transform()*b.get_global_rect().get_center()
	for pressed in [true,false]:
		var e := InputEventScreenTouch.new()
		e.index = 0; e.position = point; e.pressed = pressed
		Input.parse_input_event(e); Input.flush_buffered_events()
		await process_frame
	for _i in 1800:
		await process_frame
		session = game.get("session")
		if is_instance_valid(session) and not game._loading and session.active(): break
	if not check(is_instance_valid(session) and session.active(),"real district title mounts Solo"): await finish();return
	director = session.world.get_node_or_null("DistrictMarketLife")
	if not check(is_instance_valid(director),"real director alive"): await finish();return
	await frames(20)
	var home: Vector3 = session.visitor.global_position
	var ids := {}
	var peak := 0
	for role: StringName in Day.SERVICES:
		var spec: Array = Day.SERVICES[role]
		if spec[1] and not director.anchors.has(role):
			place(session.world.panj.approach_origin)
			for _i in 400:
				await physics_frame
				if director.anchors.has(role): break
		if not check(director.anchors.has(role),"real site anchors for "+String(role)): continue
		var posts: PackedVector3Array = director.anchors[role]
		var job_minute := first_post_from(role,&"on_duty",480)
		var round_minute := first_post_from(role,&"inspection",job_minute+4)
		if not check(job_minute>=0 and round_minute>=0,"stable scheduled shifts "+String(role)): continue
		var parallel := (posts[2]-posts[1]).normalized()
		var across := Vector3(parallel.z,0,-parallel.x)
		place(posts[1]+across*2.0)
		seek(job_minute)
		var staff: CharacterBody3D
		for _i in 200:
			await physics_frame
			peak = maxi(peak,director.workers.size())
			staff = director.workers.get(role) as CharacterBody3D
			if is_instance_valid(staff) and staff.is_on_floor(): break
		if not check(is_instance_valid(staff) and staff.is_on_floor(),"supported native body "+String(role)+" posts "+str(posts)): continue
		check(staff.get_meta(&"district_job")==role and not ids.has(staff.actor_id) and staff.avatar.diagnostics().authored_skin,"distinct stable person with authored rig "+String(role))
		ids[staff.actor_id] = true
		var old := staff.global_position
		var last := old
		var largest := 0.0
		var walked := false
		seek(round_minute)
		for _i in 185:
			await physics_frame
			if is_instance_valid(staff):
				var at := staff.global_position
				largest = maxf(largest,at.distance_to(last));last=at
				walked = walked or (staff.avatar.diagnostics().clip in ["walk","stroll"])
		if is_instance_valid(staff):
			var actual := staff.global_position
			var role_ok: bool = staff.get_meta(&"market_duty")==&"inspection" and staff.is_on_floor() and actual.distance_to(posts[1])<.54 and old.distance_to(actual)>.65 and largest<.16 and walked
			check(role_ok,"same %s walks to its service round: gap=%.3f moved=%.3f tick=%.3f gait=%s goal=%s actual=%s"%[role,actual.distance_to(posts[1]),old.distance_to(actual),largest,walked,posts[1],actual])
		else:
			check(false,"missing staff during a near round "+String(role))
		# Leave the site behind; future materialization cannot reuse this body.
		place(session.world.panj.approach_origin if spec[1] else home)
		await frames(25)
		check(not director.workers.has(role),"distant body released "+String(role))
		print("CIVIC_CASE ",role," checks=",passed," failures=",failed," peak_bodies=",peak)
	check(ids.size()==Day.SERVICES.size() and peak<=director.MAX_LOCAL_WORKERS,"all tested residents remain bounded while streamed")
	await finish()
