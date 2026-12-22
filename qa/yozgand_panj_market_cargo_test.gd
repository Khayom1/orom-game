extends "res://qa/yozgand_sidearm_touch_test.gd"
## Native Solo title, actual staged bazaar, stock hand action and Opel.
## QA starts near the local approaches but never places the cargo itself.
const Contact=preload("res://game/yozgand/world_contact.gd")
const CARGO_GROUP:=&"orom_solo_reactive"
var actor:CharacterBody3D
func ticks(n:int)->void:
	for i in n:await physics_frame
func place_actor(at:Vector3)->void:
	var floor:float=s.world.visit_floor_at(at.x,at.z)
	if is_finite(floor):at.y=floor+.065
	actor.reset_motion();actor.global_position=at;actor.last_safe_position=at
	s.world.set_visit_focus(at)
	await ticks(25)
func mount_market()->Node3D:
	await place_actor(s.world.panj.approach_origin)
	for i in 150:
		await physics_frame
		if s.world.panj.built:break
	await ticks(14)
	return s.world.panj.art.get("bazaar") as Node3D
func ray(a:Vector3,b:Vector3,mask:int=1)->Dictionary:
	return actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,mask,[actor.get_rid()]))
func ground(target:Vector3)->Dictionary:
	return ray(target+Vector3.UP*.9,target-Vector3.UP*.9)
func wait_rest(bodies:Array,label:String)->bool:
	var done:=false
	var frames_at_rest:=0
	for i in 720:
		await physics_frame
		done=bodies.all(func(body:RigidBody3D):return body.sleeping)
		if done:frames_at_rest+=1
		else:frames_at_rest=0
		if frames_at_rest>=8:
			print("PANJ_MARKET_REST ",label," ticks=",i+1," native_sleep=",done)
			return true
	print("PANJ_MARKET_REST ",label," limit native_sleep=",done," motion=",bodies.map(func(b:RigidBody3D):return [b.name,b.linear_velocity,b.angular_velocity,b.global_position]))
	return false
func footprint(body:RigidBody3D,steel:bool)->bool:
	var f:=ground(body.global_position)
	if f.is_empty() or f.collider.name!=&"PadSupport" or f.normal.y<.98:return false
	var game_contact=Contact.for_world(s.world)
	var edge:=Vector2(.255,.255) if steel else Vector2(.355,.275)
	for pt:Vector2 in [Vector2.ZERO,edge,-edge,Vector2(edge.x,-edge.y),Vector2(-edge.x,edge.y)]:
		var world:Vector3=f.position+body.global_basis*Vector3(pt.x,0,pt.y)
		if game_contact.outdoor_material_at(world)!=&"earth":return false
	return true
func walks_clear(market:Node3D)->bool:
	var x:=0.
	var start:=actor.global_position
	var forward:= -market.global_basis.z
	actor.yaw=atan2(-forward.x,-forward.z)
	s.visit_controls.move_vector=Vector2.UP*.85
	var held_on_ground:=0
	for i in 285:
		await physics_frame
		if actor.is_on_floor():held_on_ground+=1
		x=market.to_local(actor.global_position).z
		if x< -1.3:break
	s.visit_controls.move_vector=Vector2.ZERO
	await ticks(4)
	print("PANJ_MARKET_WALK m=",actor.global_position.distance_to(start)," grounded_frames=",held_on_ground," local_end_z=",x)
	return x< -1.3 and held_on_ground>50
func east_lane_clear(market:Node3D)->bool:
	# Existing bypass centred at local x=13.60m, physical two-sided corridor
	# (not merely a clear pin). Test the inner and outer strips a car needs.
	for x:float in [12.65,13.6,14.55]:
		for height:float in [.17,.78,1.45]:
			var a:Vector3=market.to_global(Vector3(x,height,-6.0))
			var b:Vector3=market.to_global(Vector3(x,height,6.0))
			if not ray(a,b,1|8).is_empty():return false
	return true
func run()->void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"stock title mounts Solo"):await conclude();return
	actor=s.visitor
	var depot:=s.world.get_node_or_null("DistrictLooseCargo") as Node3D
	if not check(depot!=null and get_nodes_in_group(CARGO_GROUP).size()==4,"prior four cargo bodies mount before Panj streams"):await conclude();return
	var market:=await mount_market()
	var crate:=depot.get_node_or_null("PanjMarketProduceCrate") as RigidBody3D
	if not check(market!=null and crate!=null and get_nodes_in_group(CARGO_GROUP).size()==5,"Panj native staged market mounts exactly one extra cargo body"):await conclude();return
	check(not depot.is_physics_processing() and await wait_rest([crate],"first_spawn"),"controller stops polling and parcel naturally rests after pad build")
	check(crate.get_child_count()==2 and crate.get_child(0).shape==depot.get_node("YardProduceCrate").get_child(0).shape and crate.get_child(1).mesh==depot.get_node("YardProduceCrate").get_child(1).mesh,"native hull and art are shared with original cargo")
	check(crate.mass>0 and crate.get_meta("impact_material")==&"wood","plank body retains original native material and mass")
	check(footprint(crate,false) and east_lane_clear(market),"full cargo footprint remains on earth and leaves 1.9m-wide existing paved path clear")
	await place_actor(market.to_global(Vector3(0,0,7.5)))
	check(await walks_clear(market),"player can still walk through original bazaar arch and pedestrian aisle")
	var initial_crate:=crate.global_position
	var yard_crate:=depot.get_node("YardProduceCrate") as RigidBody3D
	var initial_other:=yard_crate.global_position
	if not actor.first_person:touch(&"camera")
	var away:=market.global_basis.z
	await place_actor(crate.global_position+away*.57)
	var hand_wakes:=0
	var hand_stride:=0.
	var smallest_nudge:=INF
	for gesture in 3:
		var d:Vector3=(crate.global_position+Vector3.UP*.194+away*.20)-(actor.global_position+Vector3.UP*1.21)
		actor.yaw=atan2(-d.x,-d.z);actor.pitch=atan2(d.y,Vector2(d.x,d.z).length())
		await ticks(24)
		var before:=crate.global_position
		var asleep:=crate.sleeping
		var woke:=false
		var nudge:=0.
		touch(&"solo_punch")
		for tick in 32:
			await physics_frame
			woke=woke or not crate.sleeping
			nudge=maxf(nudge,crate.global_position.distance_to(before))
			hand_stride=maxf(hand_stride,crate.global_position.distance_to(initial_crate))
		if asleep and woke:hand_wakes+=1
		smallest_nudge=minf(smallest_nudge,nudge)
		print("PANJ_MARKET_HAND gesture=",gesture+1," nudge_m=",nudge," total_crate_m=",hand_stride," native_state_transition=",asleep and woke)
	# Each hand gesture must wake a previously still body and advance beyond
	# stock coordinate precision; it needn't move a heavy crate like a car.
	check(hand_wakes==3 and smallest_nudge>.0025 and hand_stride>.01 and yard_crate.global_position.distance_to(initial_other)<.003,"three separate stock hand touches reliably wake and nudge only the market crate")
	var at_rest:=await wait_rest([crate],"after_hand")
	var settled:=crate.global_transform
	check(at_rest and crate.linear_velocity.length()<.02,"moveable crate reaches ordinary native rest")
	await place_actor(s.world.arrival_marker());await ticks(23)
	await mount_market()
	var revisit_delta:=settled.origin.distance_to(crate.global_position)
	var retained:=initial_crate.distance_to(crate.global_position)
	print("PANJ_MARKET_REVISIT shift_since_rest_m=",revisit_delta," retained_hand_displacement_m=",retained)
	check(depot.get_node("PanjMarketProduceCrate")==crate and get_nodes_in_group(CARGO_GROUP).size()==5 and revisit_delta<.0015 and retained>.008 and settled.basis.is_equal_approx(crate.global_basis),"same Solo leave/revisit preserves the displaced crate to millimetre scale, without duplicate cargo")
	await drive_crate(crate,market)
	if "--solo-only" in OS.get_cmdline_user_args():await conclude();return
	await leave()
	if not check(await title_button("SoloButton") and await mount(),"fresh Solo starts through normal title"):await conclude();return
	actor=s.visitor;await mount_market()
	var new_crate:=s.world.get_node_or_null("DistrictLooseCargo/PanjMarketProduceCrate") as RigidBody3D
	check(is_instance_valid(new_crate) and not is_instance_valid(crate) and new_crate.global_position.distance_to(initial_crate)<.02 and await wait_rest([new_crate],"fresh_solo") and get_nodes_in_group(CARGO_GROUP).size()==5,"new Solo installs original resting market parcel once, not prior displaced state")
	await leave()
	game.lan.bind_address="127.0.0.1";game.lan.session_port=27973
	if not check(await title_button("FriendButton") and await title_button("HostButton") and await title_button("LobbyStartButton") and await mount(),"stock LAN host enters without changing the room protocol"):await conclude();return
	actor=s.visitor
	check(is_instance_valid(await mount_market()) and s.lan_role=="host" and s.world.get_node_or_null("DistrictLooseCargo")==null and get_nodes_in_group(CARGO_GROUP).is_empty(),"LAN host at actual bazaar never instantiates Solo cargo")
	await conclude()

func drive_crate(crate:RigidBody3D,market:Node3D)->void:
	var car:RigidBody3D=s.fleet.cars[0]
	await place_actor(s.fleet.door_position(car,0))
	if not check(c.action_centers().has(&"context"),"stock Opel interaction exists"):return
	var tap_pos:=at(&"context")
	screen(tap_pos,true);await frames(2);screen(tap_pos,false)
	await ticks(10)
	if not check(s.fleet.is_driver() and s.fleet.current==car,"stock UI boards the Opel driver seat"):return
	var aperture:=market.to_global(Vector3(10.70,0.,-8.75))
	var support:=ground(aperture)
	if not check(not support.is_empty() and support.normal.y>.98 and support.collider.name==&"PadSupport","real Panj market yard supports the test car"):return
	var pose:=Transform3D(market.global_basis*Basis(Vector3.UP,PI),support.position+Vector3.UP*car.get_spawn_origin_height_m())
	# Once prepare stock car on native ground. The complete contact approach,
	# power, support, bumper manifold and prop displacement use game controls.
	car.global_transform=pose;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,pose)
	car.resume_after_recovery(pose.origin)
	await ticks(62)
	var start:=car.global_position;var prop_start:=crate.global_position
	var contacted:=false;var supported:=0;var forward_distance:=0.;var speed:=0.
	c.keyboard_keys[KEY_W]=true
	for i in 240:
		await physics_frame
		if crate in car.get_colliding_bodies():contacted=true
		if car.observed().contact_count>=3:supported+=1
		forward_distance=maxf(forward_distance,(car.global_position-start).dot(market.global_basis.z))
		speed=maxf(speed,car.linear_velocity.slide(Vector3.UP).length())
		if contacted and crate.global_position.distance_to(prop_start)>.27:break
	c.keyboard_keys.erase(KEY_W);c.keyboard_keys[KEY_SPACE]=true;await ticks(21);c.keyboard_keys.erase(KEY_SPACE)
	var shifted:=crate.global_position.distance_to(prop_start)
	print("PANJ_MARKET_BUMPER m=",forward_distance," support_frames=",supported," speed=",speed," manifold=",contacted," crate_shift_m=",shifted," car_local=",market.to_local(car.global_position))
	check(contacted and supported>55 and forward_distance>2.1 and speed>2.0 and shifted>.27,"real grounded native Opel bumper displaces wooden cargo on the stock delivery edge")

func conclude()->void:
	print("PANJ_MARKET_CARGO ",checks-failures,"/",checks)
	await finish()
