extends "res://qa/yozgand_lan_passenger_brake_peer.gd"
## Run on two real game processes (same invocation as passenger/brake QA).
## Test the actual touch icon and the other client's authored player skin.
func car_round(owner:String,_seat:int)->void:
	var lan:Node=game.lan
	var f:Node=game.session.fleet
	var who:=1 if owner=="guest" else 0
	var tag:="crouch-"+owner
	if owner==role:
		var actor:CharacterBody3D=game.session.visitor
		verify(await wait(func()->bool:return actor.is_on_floor() and game.session.visit_controls.action_centers().has(&"crouch_walk"),12.),"crouch icon available on grounded LAN player")
		verify(await control_tap(&"crouch_walk") and await wait(func()->bool:return actor.crouch_weight()>.94,4.),"actual player enters crouch")
		mark(tag+"-down",true)
		verify(await wait(func()->bool:return has_mark(tag+"-seen"),8.),"peer confirmed authored model kneeling")
		verify(await control_tap(&"crouch_walk") and await wait(func()->bool:return actor.crouch_weight()<.02,4.),"actual player stands again")
		mark(tag+"-up",true)
		verify(await wait(func()->bool:return has_mark(tag+"-restored"),8.),"peer sees standing without reconnect")
	else:
		var row:Dictionary=lan._avatars[who]
		verify(await wait(func()->bool:return has_mark(tag+"-down") and row.visual._walk_crouch>.92 and (int(row.flags)&lan.CROUCH_MASK)!=0,15.),"remote rendered skin uses live replicating crouch")
		verify(not bool(row.get("attached",false)) and not f.aboard,"crouch never attaches either player to a vehicle")
		mark(tag+"-seen",true)
		verify(await wait(func()->bool:return has_mark(tag+"-up") and row.visual._walk_crouch<.01 and (int(row.flags)&lan.CROUCH_MASK)==0,10.),"remote stance and crouch bits reset to upright")
		mark(tag+"-restored",true)
func disconnect_round()->void:pass
