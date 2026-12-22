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

	var all_roles:Array[StringName]=[&"seller",&"panj_pharmacy_assistant",&"panj_grocery_clerk",&"panj_hospital_orderly"]
	place(session.world.panj.approach_origin)
	for _i in 700:
		await physics_frame
		if director.anchors.has(&"seller"):break
	var outfits:Dictionary={}
	for role in all_roles:
		var posts:PackedVector3Array=director.anchors[role]
		var along:Vector3=(posts[2]-posts[1]).normalized()
		var across:=Vector3(-along.z,0.,along.x)
		place(posts[1]+across*3.6)
		var m:=first_post_from(role,&"inspection",500) if role!=&"seller" else 570
		seek(m)
		var staff:CharacterBody3D
		for _i in 210:
			await physics_frame
			staff=director.workers.get(role)
			if is_instance_valid(staff) and staff.is_on_floor():break
		if not check(is_instance_valid(staff),"actual near duty "+String(role)):continue
		var worn:StandardMaterial3D
		var preserved:=0;var changed:=0
		for ob:MeshInstance3D in staff.avatar.body.find_children("*","MeshInstance3D",true,false):
			for i in ob.mesh.get_surface_count():
				var override:=ob.get_surface_override_material(i) as StandardMaterial3D
				var original:=ob.mesh.surface_get_material(i) as StandardMaterial3D
				if override:
					changed+=1
					worn=override
					check(original!=override and original.normal_texture==override.normal_texture and original.roughness_texture==override.roughness_texture,"retains fabric relief on rig")
				else:preserved+=1
		if not check(changed==1 and preserved>=2 and is_instance_valid(worn) and worn.resource_name=="PanjWorkwear_"+String(role),"one body override, face and opacity untouched "+String(role)):continue
		var t:=worn.albedo_texture
		check(t.get_width()==1024 and t.get_height()==1024 and t.get_image().has_mipmaps() and not outfits.has(t.resource_path),"unique 1024 textured work clothes with mips")
		outfits[t.resource_path]=true
		var kit:=staff.get_node_or_null("PanjShiftKit")
		if role==&"seller":
			check(kit==null,"seller hands remain free for shopper exchanges")
		else:
			if not check(is_instance_valid(kit) and is_instance_valid(kit.item) and kit.item.mesh.get_surface_count()==1,"actual one-surface work prop"):continue
			var lo:=9999.;var hi:=0.;var max_palm:=0.;var support:=0
			for _i in 190:
				await physics_frame
				var wrist:Node3D=kit.item.get_parent()
				var h:float=wrist.global_position.y-staff.global_position.y
				if kit.inspection>.9:
					lo=minf(lo,h);hi=maxf(hi,h)
					max_palm=maxf(max_palm,kit.item.global_position.distance_to(staff.avatar.hand_transform().origin));support+=1
			print("WORKWEAR ",role," lifted_ticks=",support," wrist_height=",lo,"..",hi," palm_gap=",max_palm)
			check(support>=15 and lo>.95 and hi<1.55 and max_palm<.11,"work hand raises real item to inspect and remains attached "+String(role))
			var first:=staff.global_position
			seek(first_post_from(role,&"on_duty",m+6))
			await frames(160)
			var distance:=first.distance_to(staff.global_position)
			var gap:=staff.global_position.distance_to(posts[2])
			print("WORKWEAR_RETURN ",role," reach=",kit.inspection," on_floor=",staff.is_on_floor()," movement=",distance," gap_to_counter=",gap)
			check(kit.inspection<.01 and distance>.75 and gap<.55 and staff.is_on_floor(),"lowers item and walks back to counter safely")
	check(outfits.size()==4,"all four Panj roles distinguishable")
	await finish()
