extends "res://qa/yozgand_lan_passenger_brake_peer.gd"
## Two ordinary ENet game clients. Witness checks use the animated remote rig
## inside the actual proxy chassis; no fake driver, car or packet mocks.
func key_input(code:Key,down:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=down
	game.session.visit_controls.get_viewport().push_input(event,true)

func car_round(owner:String,_seat:int)->void:
	if owner!="host":return
	var f:Node=game.session.fleet
	var lan:Node=game.lan
	var car:RigidBody3D=f.cars[0]
	if role=="host":
		var hit:Dictionary=f._ground(Vector2(-167.,-53.))
		if hit.is_empty():verify(false,"ground clearing");return
		var basis:=Basis(Vector3.UP,-PI*.5)
		var at:Vector3=hit.position-basis*car.get_visual_datum_local_m()+Vector3.UP*.018
		car.global_transform=Transform3D(basis,at);car.resume_after_recovery(at)
		await approach(f,car,0)
		verify(await control_tap(&"context"),"actual driver-door touch")
		if not await wait(func()->bool:return f.is_driver(),5.):verify(false,"host in driver seat");return
		key_input(KEY_D,true)
		verify(await wait(func()->bool:return absf(car.get_steering_center_rad())>.14,6.),"actual host steering actuator changes")
		mark("steer-ready",car.get_steering_center_rad())
		verify(await wait(func()->bool:return has_mark("steer-observed"),20.),"other process sees turning driver")
		key_input(KEY_D,false)
		verify(await control_tap(&"exit_vehicle"),"actual driver exit touch")
		verify(await wait(func()->bool:return not f.aboard,6.),"host dismounted")
		mark("driver-exited",true)
		verify(await wait(func()->bool:return has_mark("released"),12.),"other process no longer sees driver grip")
	else:
		verify(await wait(func()->bool:return lan._wheel_wire_host and has_mark("steer-ready"),20.),"capability negotiation and owner steering")
		var row:Dictionary=lan._avatars[0]
		if not await wait(func()->bool:return bool(row.get("wheel_grip",false)) and absf(float(row.get("wheel_target",0.)))>.13,12.):
			verify(false,"authored remote wheel grip and actual steering received");return
		var vis:Node3D=row.visual
		verify(is_same(vis._cabin_foot_car,car) and vis._cabin_foot_points.size()==2,"same car's authored driver foot points")
		# Network steering may already be visible while the normal wrist blend is
		# still approaching its target. Keep the driver holding the input and
		# require the original solver criteria before allowing dismount.
		var wrists_ready:=await wait(func()->bool:
			return bool(row.get("wheel_grip",false)) and absf(float(row.get("wheel_target",0.)))>.13 and vis._drive_desired>.99 and vis._drive_weight>.5 and vis._drive_targets.size()==2,6.)
		if not wrists_ready:printerr("LAN_GRIP_TRACE desired=",vis._drive_desired," weight=",vis._drive_weight," targets=",vis._drive_targets.size()," angle=",row.wheel_target)
		verify(wrists_ready,"remote wrists use same live solver as Solo")
		verify(signf(float(row.wheel_target))==signf(float(JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("steer-ready"))))),"remote driver's steering direction matches host")
		if car._art.has("instruments"):
			var rim:Node3D=car._art.instruments.Steering
			verify(absf(angle_difference(rim.rotation.z,float(row.wheel_shown)*15.))<.03,"actual proxy wheel and rendered steering agree")
		verify(car.freeze,"presentation never unfreezes the remote chassis")
		mark("steer-observed",true)
		verify(await wait(func()->bool:return has_mark("driver-exited") and not bool(row.get("attached",false)) and vis._drive_desired<.01 and vis._cabin_foot_car==null,14.),"hands/feet released after dismount")
		mark("released",true)
func disconnect_round()->void:pass
