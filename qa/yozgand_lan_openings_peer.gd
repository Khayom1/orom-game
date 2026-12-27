extends "res://qa/yozgand_lan_passenger_brake_peer.gd"
## Two real Godot instances, real LAN menu + touch, raycast against moving
## geometry. The harness relocates actors only to visit known authored jambs.
func place_at(h:Node3D,p:Vector3)->void:
	var s:CanvasLayer=game.session
	s.visitor.reset_motion();s.visitor.global_position=h.to_global(p);s.visitor.last_safe_position=s.visitor.global_position
	s.world.set_visit_focus(s.visitor.global_position)
	await sleep_real(.55)

func ray(h:Node3D)->Node:
	var q:=PhysicsRayQueryParameters3D.create(h.to_global(Vector3(0.,1.22,5.69)),h.to_global(Vector3(0.,1.22,4.95)),1)
	return h.get_world_3d().direct_space_state.intersect_ray(q).get("collider") as Node

func car_round(owner:String,_seat:int)->void:
	var o:Node=game.session.solo_openings
	if not verify_catalog(o):return
	var r:Dictionary=o.leaves[0]
	var b:AnimatableBody3D=r.body
	var h:=b.get_parent_node_3d()
	if owner=="host":
		if role=="host":
			await place_at(h,Vector3(155.,.3,155.))
			mark("remote-only",true)
			verify(await wait(func():return has_mark("guest-opened") and r.goal_open and not r.moving and is_equal_approx(b.rotation.y,r.opened),12.),"host far away gets guest's native full-open hinge")
			verify(b.can_process() and ray(h)==null,"remote focus wakes only needed house and native aperture is clear")
			mark("open-seen",true)
		else:
			if not await wait(func():return has_mark("remote-only") and o.ready_guest,10.):verify(false,"mounted authority snapshot");return
			await place_at(h,Vector3(0.,.3,6.65))
			verify(r.window==false and o.candidate==0 and ray(h)==b,"guest sees closed native collider and context")
			verify(await control_tap(&"context"),"guest taps real opening prompt")
			verify(await wait(func():return r.goal_open and not r.moving and absf(b.rotation.y-r.opened)<.0001,9.),"guest sees host open, no client-side simulation")
			verify(ray(h)==null,"guest native aperture opens on wire state")
			mark("guest-opened",true);await wait(func():return has_mark("open-seen"),8.)
	else:
		if role=="guest":
			await place_at(h,Vector3(0.,.3,5.35))
			mark("guest-in-arc",true)
			verify(await wait(func():return r.blocked and not r.moving and not r.goal_open,12.),"guest sees host's blocked close")
			mark("blocked-seen",true)
			await place_at(h,Vector3(0.,.3,6.65));mark("guest-clear",true)
		else:
			if not await wait(func():return has_mark("guest-in-arc"),8.):verify(false,"guest is obstructing");return
			await place_at(h,Vector3(0.,.3,6.65))
			verify(o.candidate==0 and await control_tap(&"context"),"host requests closing the original leaf")
			verify(await wait(func():return r.blocked and not r.moving and not r.goal_open,7.),"real remote occupant prevents forced closing")
			verify(await wait(func():return has_mark("blocked-seen") and has_mark("guest-clear"),10.),"both devices agree on same blocked outcome")
			# Return to known open pose, then close. Native prompt alternates
			# after a partial aborted swing, same behavior as Solo.
			verify(await control_tap(&"context"),"host resumes opening")
			verify(await wait(func():return r.goal_open and not r.moving and not r.blocked,8.),"once clear original hinge reopens")
			mark("open-before-rejoin",true)

func verify_catalog(o:Node)->bool:
	var ok:bool=is_instance_valid(o) and o.valid_catalog and o.leaves.size()==5
	verify(ok,"same five authored household leaves, no breakage mechanics")
	return ok

func disconnect_round()->void:
	await window_and_slider()
	if role=="host":
		verify(await wait(func():return has_mark("guest-returning") and not game.lan.phone_ready(),22.),"guest left room while leaf open")
		mark("host-rejoin",true)
		verify(await wait(func():return game.lan.phone_ready() and has_mark("guest-restored"),80.),"guest rejoined unchanged host room")
		mark("host-done",true)
		await wait(func():return has_mark("guest-done"),10.)
	else:
		if not await wait(func():return has_mark("open-before-rejoin"),15.):verify(false,"host finished open");return
		mark("guest-returning",true);game.return_to_menu()
		if not await wait(func():return game.menu.visible and has_mark("host-rejoin"),25.):verify(false,"returned to menu");return
		verify(await tap("FriendButton"),"friends menu after leaving")
		(game.menu.find_child("HostAddress",true,false) as LineEdit).text=address
		verify(await tap("JoinButton"),"rejoin actual host")
		var ready:=await wait(func():return game.lan.phase=="playing" and is_instance_valid(game.session.solo_openings) and game.session.solo_openings.ready_guest,80.)
		verify(ready,"received current host snapshot after mount")
		if ready:
			var o:Node=game.session.solo_openings;var r:Dictionary=o.leaves[0]
			await place_at(r.body.get_parent_node_3d(),Vector3(0.,.3,6.65))
			verify(r.goal_open and not r.moving and is_equal_approx(r.body.rotation.y,r.opened) and ray(r.body.get_parent_node_3d())==null,"rejoin preserves original opened collision and mesh")
		mark("guest-restored",ready);await wait(func():return has_mark("host-done"),10.);mark("guest-done",true)

func window_and_slider()->void:
	var o:Node=game.session.solo_openings
	if not await wait(func():return has_mark("open-before-rejoin"),15.):return
	for i in [2,4,1,3]:
		var r:Dictionary=o.leaves[i]
		var b:AnimatableBody3D=r.body;var h:=b.get_parent_node_3d()
		var final_pose:float=r.closed if i==4 else r.opened
		var p:Vector3={1:Vector3(-1.4,.3,6.35),2:Vector3(2.79,.31,6.76),3:Vector3(0.,.10,-6.37),4:Vector3(3.32,.14,-1.85)}[i]
		var label:String={1:"door123",2:"casement",3:"door122",4:"rail"}[i]
		var owner:="guest" if i in [1,2] else "host"
		if role==owner:
			if not await wait(func():return has_mark(label+"-other-ready"),12.):verify(false,label+" peer ready");return
			await place_at(h,p)
			verify(o.candidate==i and await control_tap(&"context"),label+" native touch")
		else:
			await place_at(h,p+Vector3(5.,0,2.));mark(label+"-other-ready",true)
		verify(await wait(func():return not r.moving and is_equal_approx(b.position.x if i==4 else b.rotation.y,final_pose),8.),label+" authoritative final pose")
		var start:Vector3={1:Vector3(-1.4,1.22,5.39),2:Vector3(2.78,1.84,5.69),3:Vector3(0.,1.13,-4.83),4:Vector3(3.32,1.15,-1.43)}[i]
		var a:=h.to_global(start);var end:=h.to_global(start+Vector3(0,0,.78 if i==4 else -.74))
		var q:=PhysicsRayQueryParameters3D.create(a,end,1)
		var hit:Node=h.get_world_3d().direct_space_state.intersect_ray(q).get("collider") as Node
		verify((hit==b if i==4 else hit==null) and (is_zero_approx(h.get_node("Visuals/slider").position.x) if i==4 else not b.has_method("contact")),label+" actual matching aperture and art")
		mark(label+role+"-seen",true);await wait(func():return has_mark(label+other()+"-seen"),8.)
