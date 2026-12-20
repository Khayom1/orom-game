extends "res://qa/yozgand_sidearm_touch_test.gd"
## Same native stock walk as the V6 baseline, never moves the cargo or vehicle
## in the fixture. Each staged player pose is on the actual existing road/pad.
const CargoContact=preload("res://game/yozgand/props/solo_cargo_contact.gd")
const TRAVEL_TICKS:=77
var actor:CharacterBody3D
func ticks(n:int)->void:
	for i in n:await physics_frame
func place(at:Vector3)->void:
	var floor:float=s.world.visit_floor_at(at.x,at.z)
	if is_finite(floor):at.y=floor+.065
	actor.reset_motion();actor.global_position=at;actor.last_safe_position=at
	s.world.set_visit_focus(at);await ticks(27)
func land_market()->Node3D:
	await place(s.world.panj.approach_origin)
	for i in 160:
		await physics_frame
		if s.world.panj.built:break
	await ticks(26)
	return s.world.panj.art.get("bazaar") as Node3D
func brake_body(body:RigidBody3D)->bool:
	for i in 630:
		if body.sleeping:return true
		await physics_frame
	return body.sleeping
func penetration(body:RigidBody3D)->float:
	var shape:=body.get_child(0) as CollisionShape3D
	var box:=shape.shape as BoxShape3D
	var footprint:=shape.to_local(actor.global_position+Vector3.UP*.29)
	var outside:=Vector2(maxf(0.,absf(footprint.x)-box.size.x*.5),maxf(0.,absf(footprint.z)-box.size.z*.5))
	return maxf(0.,.29-outside.length())
func actual_contact(body:RigidBody3D)->bool:
	for j in actor.get_slide_collision_count():
		if actor.get_slide_collision(j).get_collider()==body:return true
	return false
func walked_probe(tag:String,body:RigidBody3D,d:Vector3)->Dictionary:
	await place(body.global_position-d*1.27)
	var begin:=actor.global_position
	var original:=body.global_position
	var contacts:=0;var max_intrusion:=0.;var supported:=0;var native_body_peak:=0.
	actor.yaw=atan2(-d.x,-d.z);c.move_vector=Vector2.UP*.75
	for i in TRAVEL_TICKS:
		await physics_frame
		supported+=int(actor.is_on_floor())
		contacts+=int(actual_contact(body))
		max_intrusion=maxf(max_intrusion,penetration(body))
		native_body_peak=maxf(native_body_peak,body.linear_velocity.slide(Vector3.UP).length())
	c.move_vector=Vector2.ZERO
	var movement:float=body.global_position.distance_to(original)
	var actor_distance:float=(actor.global_position-begin).dot(d)
	var stats:={"place":tag,"actor_m":actor_distance,"cargo_m":movement,"intrusion_m":max_intrusion,
		"grounded_ticks":supported,"actor_package_contact_ticks":contacts,"peak_cargo_planar_m_s":native_body_peak}
	print("CARGO_FOOT_NATIVE ",JSON.stringify(stats))
	check(supported>=74 and contacts>=5,tag+" input holds genuine native package contact on foot")
	check(max_intrusion<.033 and actor_distance<1.90,tag+" no crippling capsule penetration or previous bulldozing")
	check(movement>.045 and movement<1.15 and native_body_peak<1.30,tag+" sustained grounded input nudges crate at bounded speed")
	var cooked:=await brake_body(body)
	var settled:=body.global_transform
	await ticks(24)
	check(cooked and body.sleeping and settled==body.global_transform,tag+" native cargo settles without idle displacement")
	return {"settled":settled,"initial":original}
func run()->void:
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"actual stock Solo title mounts"):await conclude();return
	actor=s.visitor
	var depot:=s.world.get_node("DistrictLooseCargo") as Node3D
	var village:=depot.get_node("GateProduceCrate") as RigidBody3D
	check(actor.collision_mask==(1|4|16|CargoContact.LAYER) and actor.spring_arm.collision_mask==(1|4|16),"only Solo actor mask extended; camera or road ray layers unchanged")
	check(village.collision_layer==(8|CargoContact.LAYER) and village.collision_mask==(1|2|4|8|16),"package keeps original vehicle/door collision membership")
	await walked_probe("Yozgand",village,Vector3.FORWARD)
	var market:=await land_market()
	var crate:=depot.get_node_or_null("PanjMarketProduceCrate") as RigidBody3D
	if not check(market!=null and crate!=null,"actual staged Panj market has original crate"):await conclude();return
	var state:=await walked_probe("Panj",crate,market.global_basis.z)
	await place(s.world.arrival_marker());await land_market()
	var pos:Vector3=crate.global_position
	var settled:Transform3D=state.settled
	var initial:Vector3=state.initial
	check(crate==depot.get_node("PanjMarketProduceCrate") and pos.distance_to(settled.origin)<.002 and pos.distance_to(initial)>.043 and get_nodes_in_group(&"orom_solo_reactive").size()==5,"moved crate retains same native identity and displaced rest after revisit")
	var clear_start:Vector3=crate.global_position+market.global_basis.x*1.02-market.global_basis.z*.95
	await place(clear_start)
	var bypass_origin:=actor.global_position
	var direction:=market.global_basis.z
	actor.yaw=atan2(-direction.x,-direction.z);c.move_vector=Vector2.UP*.72
	var bypass_contact:=false
	for i in 57:
		await physics_frame
		bypass_contact=bypass_contact or actual_contact(crate)
	c.move_vector=Vector2.ZERO;await ticks(6)
	check(not bypass_contact and (actor.global_position-bypass_origin).dot(direction)>1.7 and crate.global_position.distance_to(pos)<.002,"walk around the crate naturally without invisible blocking or idle nudge")
	if "--solo-only" in OS.get_cmdline_user_args():await conclude();return
	await leave()
	game.lan.bind_address="127.0.0.1";game.lan.session_port=27975
	if not check(await title_button("FriendButton") and await title_button("HostButton") and await title_button("LobbyStartButton") and await mount(),"stock LAN host starts without Solo options"):await conclude();return
	actor=s.visitor
	check(actor.collision_mask==(1|4|16) and not is_instance_valid(s.world.get_node_or_null("DistrictLooseCargo")),"LAN actor receives no dedicated package bit or Solo bodies")
	await conclude()
func conclude()->void:
	print("SOLO_CARGO_WALK ",checks-failures,"/",checks)
	await finish()
