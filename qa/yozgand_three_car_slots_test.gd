extends SceneTree
## Real district/trim/slot test. Network transport is covered by the separate three-peer QA.
class LocalLink extends Node:
	var releases: Array = []
	func player_ready(slot: int) -> bool: return slot in [0, 1, 2]
	func release_passenger(ticket: int, slot: int) -> void: releases.append([ticket, slot])
var _passed := 0
var _failed := 0
func _initialize() -> void: run.call_deferred()
func expect(value: bool, title: String) -> void:
	if value: _passed += 1
	else:
		_failed += 1
		push_error("THREE_CAR_SLOTS " + title)
func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	current_scene.call("_solo")
	var session: CanvasLayer
	for _tick in 400:
		await physics_frame
		session=current_scene.get("session")
		if is_instance_valid(session) and is_instance_valid(session.get("fleet")) and session.fleet.parking_ready:break
	var fleet: Node3D=session.get("fleet") if is_instance_valid(session) else null
	if not is_instance_valid(fleet) or fleet.cars.size()!=4:
		printerr("THREE_CAR_SLOTS park failure ", fleet.failures if is_instance_valid(fleet) else "fleet unavailable")
		quit(1)
		return
	var units: Array[RigidBody3D]=fleet.cars
	var distances: Array[float]=[]
	var floor_is_clear:=true
	for i in units.size():
		var car:=units[i]
		var xf:Transform3D=car.get_meta("parked_transform")
		expect(car.freeze and car.visible and car.collision_layer==16 and car.get_meta("initial_slot")==i and car.model_key==("opel_astra_g" if i<2 else "toyota_corolla_s_2012"), "frozen independently in slot "+str(i))
		expect(xf.is_equal_approx(car.global_transform),"parked transform "+str(i))
		for j in range(i+1,units.size()):
			var other:=units[j]
			var bounds:Vector3=car.get_meta("hull_dims")
			var box:=BoxShape3D.new()
			box.size=Vector3(bounds.x-.05,bounds.y-.15,bounds.z-.05)
			var trace:=PhysicsShapeQueryParameters3D.new()
			trace.shape=box
			trace.transform=Transform3D(car.global_basis,car.global_transform*car.get_visual_datum_local_m()+car.global_basis.y*bounds.y*.56)
			trace.collision_mask=16
			trace.exclude=[car.get_rid()]
			var hits:=car.get_world_3d().direct_space_state.intersect_shape(trace,32)
			expect(hits.all(func(x: Dictionary)->bool:return x.rid!=other.get_rid()),"parking no overlap "+str(i)+"/"+str(j))
			distances.append(Vector2(car.global_position.x,car.global_position.z).distance_to(Vector2(other.global_position.x,other.global_position.z)))
			floor_is_clear=floor_is_clear and not hits.any(func(x:Dictionary)->bool:return x.rid==other.get_rid())
	expect(fleet.failures.is_empty() and floor_is_clear and distances.min()>4.70,"four validated bays with margin")
	var link:=LocalLink.new()
	fleet.add_child(link)
	fleet.bind_lan(link)
	fleet.lan_role="host"
	fleet.lan_car_slot=0
	expect(not fleet._peer_slot(3) and not fleet._peer_car_can_board(3),"spare fourth car is not a fourth network peer")
	var spare_pose:=units[3].global_transform
	fleet.apply_peer_car_state({"position":Vector3(999,0,999),"velocity":Vector3.ZERO},3)
	expect(units[3].freeze and units[3].global_transform==spare_pose,"invalid fourth peer cannot remotely move the spare")
	var a:Vector3=fleet._door_point(units[0],1)
	var b:Vector3=fleet._door_point(units[0],2)
	expect(fleet.authorize_friend_passenger(11,1,a,1),"guest one receives front passenger seat")
	expect(not fleet.authorize_friend_passenger(11,1,a,2),"guest two cannot claim the same seat even with same ticket")
	expect(fleet.authorize_friend_passenger(11,2,b,2),"guest two receives independent rear seat")
	expect(fleet.friend_passenger_anchor(1).origin.is_finite() and fleet.friend_passenger_anchor(2).origin.is_finite() and fleet.friend_passenger_anchor(1).origin.distance_to(fleet.friend_passenger_anchor(2).origin)>.60,"anchors distinct")
	var left:Vector3=units[1].global_position-Vector3(2,0,0)
	var right:Vector3=units[2].global_position+Vector3(2,0,0)
	fleet.apply_peer_car_state({"position":left,"velocity":Vector3.ZERO},1)
	fleet.apply_peer_car_state({"position":right,"velocity":Vector3(1,0,0)},2)
	expect(units[1].global_position.is_equal_approx(left) and units[2].global_position.is_equal_approx(right),"separate first-pose snaps")
	expect(fleet._peer_car_can_board(1) and not fleet._peer_car_can_board(2),"independent speed/seat gating")
	fleet.clear_peer_car_state(1)
	expect(not fleet.friend_passenger_anchor(1).origin.is_finite() and fleet.friend_passenger_anchor(2).origin.is_finite(),"disconnect releases only departed rider")
	expect(units[1].global_position.is_equal_approx(units[1].get_meta("parked_transform").origin) and units[2].global_position.is_equal_approx(right),"disconnect only resets departed proxy")
	fleet.release_friend_passenger(12,2)
	expect(fleet.friend_passenger_anchor(2).origin.is_finite(),"wrong ticket cannot clear seat")
	fleet.release_friend_passenger(11,2)
	expect(not fleet.friend_passenger_anchor(2).origin.is_finite(),"correct ticket clears seat")
	fleet.lan_role="guest"
	fleet.lan_car_slot=2
	var checkpoint:PackedByteArray=fleet.checkpoint_guest_condition()
	expect(not checkpoint.is_empty() and fleet.valid_guest_condition(checkpoint,2) and not fleet.valid_guest_condition(checkpoint,1),"slot-two checkpoint isolated by exact vehicle ID")
	expect(fleet.owned_car_state().position.is_equal_approx(units[2].global_position),"slot-two state owns third actual car")
	print("THREE_CAR_SLOTS ",_passed,"/",_passed+_failed," center_clearance_m=",distances)
	quit(1 if _failed else 0)
