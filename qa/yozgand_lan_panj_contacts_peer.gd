extends "res://qa/yozgand_lan_replica_capsule_peer.gd"
## Two independent stock Friends/Host/Join sessions using local ENet. Only
## fixture starts are placed; walking/reversing uses the real touch stick.
## Receipt files coordinate assertions, never enter the game or peer protocol.
var town:Node3D
var panj:Node3D
var public_props:StaticBody3D
var t16:=Transform3D.IDENTITY

func ray(a:Vector3,b:Vector3)->Dictionary:
	return actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,[actor.get_rid()]))

func shape_label(hit:Dictionary)->String:
	var b:=hit.get("collider") as StaticBody3D
	if not is_instance_valid(b):return ""
	var node:=b.shape_owner_get_owner(b.shape_find_owner(hit.shape)) as Node
	return str(node.name) if is_instance_valid(node) else ""

func tap_walk(goal:Vector3, limit:=285)->Dictionary:
	var stick:Vector2=controls.stick_rest()
	touch_on(stick,42,true)
	var bark_ticks:=0
	var grounded_ticks:=0
	var start:=actor.global_position
	var maximum_step:=0.
	var previous:=start
	for i in limit:
		var diff:=planar(goal-actor.global_position)
		if diff.length()<.11:break
		var local_want:=Basis(Vector3.UP,-actor.yaw)*diff.normalized()
		var e:=InputEventScreenDrag.new()
		e.index=42
		e.position=root.get_final_transform()*(stick+Vector2(local_want.x,local_want.z)*(controls.STICK_RADIUS*controls.control_scale()*clampf(diff.length()*1.6,.23,.76)))
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await physics_frame
		maximum_step=maxf(maximum_step,previous.distance_to(actor.global_position))
		previous=actor.global_position
		grounded_ticks+=int(actor.is_on_floor())
		for k in actor.get_slide_collision_count():
			var h:=actor.get_slide_collision(k)
			if h.get_collider_shape() is Node and str(h.get_collider_shape().name)==&"BarkCore16":
				bark_ticks+=1
				break
	touch_on(stick,42,false)
	await phys(6)
	var p:=actor.global_position
	return {"met":planar(goal-p).length()<.17 and actor.is_on_floor() and grounded_ticks>0,
		"target":str(goal),"at":str(p),"travel":p.distance_to(start),"max_step":maximum_step,"bark_ticks":bark_ticks}

func layout()->bool:
	panj=map.panj
	map.set_visit_focus.call_deferred(panj.approach_origin)
	if not check(await wait_for(func()->bool:return panj.built,45.),"stock Panj published civic scene staged"):return false
	town=panj.get_node("PanjPublicRealm")
	public_props=town.get_node("FootwayFurniture")
	t16=town.global_transform*Transform3D(Basis.IDENTITY,town._tree_points[16].origin)
	var count:=0
	for n in public_props.get_children():
		if str(n.name).begins_with("BarkCore") and n.shape is ConvexPolygonShape3D:count+=1
	check(count==45 and not panj.solo_arrival_contact_enabled and public_props.get_node_or_null("PanjRaisedCurb")==null,
		"identical fitted 45 trunk cores without enabling Solo curb or footwork")
	var trunk_hit:=ray(t16*Vector3(-.48,.76,.03),t16*Vector3(.10,.76,.03))
	check(shape_label(trunk_hit)=="BarkCore16","T16 has native wood contact in the exact public scene")
	var bench:=town.global_transform*Transform3D(Basis(Vector3.UP,PI),Vector3(5.9,0.,14.92))
	check(ray(bench*Vector3(0.,.55,-.35),bench*Vector3(0.,.55,-.14)).is_empty()
		and ray(bench*Vector3(0.,.636,-.35),bench*Vector3(0.,.636,-.14)).get("collider")==public_props
		and ray(bench*Vector3(0.,.85,0.),bench*Vector3(0.,.30,0.)).get("collider")==public_props,
		"public bench has matching lower air gap, visible solid slat, and seat support")
	return true

func publish_pose(key:String)->void:
	var p:=actor.global_position
	mark(role+"-"+key,[p.x,p.y,p.z])

func peer_pose(other:String,key:String)->bool:
	var p:=directory.path_join(other+"-"+key)
	if not await wait_for(func()->bool:return FileAccess.file_exists(p),46.):return false
	var q:Variant=JSON.parse_string(FileAccess.get_file_as_string(p))
	if not q is Array or q.size()!=3:return false
	var close:=func()->bool:
		return (game.lan.phase=="playing" and is_instance_valid(game.lan.remote_actor)
			and planar(p3(q)-game.lan.remote_actor.global_position).length()<.27)
	return await wait_for(close,12.)

func local_walks()->void:
	# Staging is legal on public ground west of T16, not inside an obstacle.
	if not check(await stage_legal(t16*Vector3(-2.15,0.,.02)),"fixture starts on clear supported ground west of T16"):return
	var impact:=await tap_walk(t16*Vector3(.6,0.,.02),115)
	var stopped:=t16.affine_inverse()*actor.global_position
	print("PANJ_COOP_BARK ",role," local_stop=",stopped," ",JSON.stringify(impact))
	check(not impact.met and impact.bark_ticks>12 and stopped.x>-.6 and stopped.x<-.2 and actor.is_on_floor(),"ordinary joystick stops at the T16 bark")
	publish_pose("blocked")
	check(await wait_for(func()->bool:return seen(role+"-blocked-seen"),18.),"the other client received the exact blocked player pose")
	var rev:=await tap_walk(t16*Vector3(-2.2,0.,.0))
	var a:=await tap_walk(t16*Vector3(-2.2,0.,-1.8))
	var b:=await tap_walk(t16*Vector3(1.19,0.,-1.8))
	var c:=await tap_walk(t16*Vector3(1.19,0.,.70))
	check(rev.met and a.met and b.met and c.met and b.travel>3. and maxf(a.max_step,b.max_step)<.19,
		"reverse then walk around the tree on ground without a reposition")
	publish_pose("around")
	check(await wait_for(func()->bool:return seen(role+"-around-seen"),18.),"other client sees the walk-around endpoint")
	var reception:Node3D=panj.art.public_reception
	if check(await stage_legal(reception.to_global(Vector3(0.,0.,8.45))),"fixture starts outside the real reception"):
		var inside:=await tap_walk(reception.to_global(Vector3(0.,0.,1.6)),390)
		publish_pose("inside")
		var remote_inside:=await wait_for(func()->bool:return seen(role+"-inside-seen"),18.)
		check(inside.met and remote_inside,"walk through actual reception door; peer sees inside")
		var outside:=await tap_walk(reception.to_global(Vector3(0.,0.,8.45)),390)
		check(outside.met and outside.travel>6.1,"walk back out through same door and ramp")
	publish_pose("out")
	check(await wait_for(func()->bool:return seen(role+"-out-seen"),18.),"peer sees the player outside after exit")
	print("PANJ_COOP_WALK_RESULT ",role," ",checks-failures,"/",checks," packets=",game.lan.received_snapshots)
	mark(role+"-walks-finished",true)

func watch(other:String)->bool:
	var good:=true
	for key in ["blocked","around","inside","out"]:
		var seen_pose:=await peer_pose(other,key)
		good=check(seen_pose,"live peer pose verified "+other+" "+key) and good
		mark(other+"-"+key+"-seen",seen_pose)
	return good

func pilot()->void:
	if not await layout():return
	await local_walks()
	await watch("guest")

func observe_guest()->void:
	if not await layout():return
	if await watch("host"):await local_walks()
