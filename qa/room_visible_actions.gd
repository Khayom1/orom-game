extends "res://qa/room_civic_code_peer.gd"
## Exercises both actual local room-code game clients, without a public broker.
var _shutter_seen:=false
func capabilities_ready()->bool:
	if role=="guest":return game.lan._torch_host and game.lan._lamp_wire_host
	for link:Dictionary in game.lan._links.values():
		if link.state=="live":return bool(link.get("torch_wire",false)) and bool(link.get("lamp_wire",false))
	return false
func both(step:String,observed:Callable)->bool:
	var other:="guest" if role=="host" else "host"
	mark(role+"-"+step,true)
	if not check(await wait_for(func()->bool:return seen(other+"-"+step) and bool(observed.call()),14.),"peer visibly "+step):return false
	mark(role+"-"+step+"-seen",true)
	return check(await wait_for(func()->bool:return seen(other+"-"+step+"-seen"),14.),"both endpoints acknowledged "+step)
func lamp(car:RigidBody3D,mode:int)->bool:
	var a:=car.get_node_or_null("DistrictBeamLeft") as SpotLight3D
	var b:=car.get_node_or_null("DistrictBeamRight") as SpotLight3D
	return is_instance_valid(a) and is_instance_valid(b) and a.visible==(mode>0) and b.visible==(mode>0) and int(car.get_meta("beam_mode",0))==mode and int(car._art.get("beam_level",0))==mode and (mode!=2 or (a.spot_range>75. and b.spot_range>75.))
func compare()->void:
	if not check(await wait_for(capabilities_ready,12.),"real WSS channel 0 negotiated lamp and handset capability"):return
	var f:Node3D=s.fleet
	var own:int=game.lan.local_slot
	var other_slot:int=1-own
	var row:Dictionary=game.lan._avatars[other_slot]
	var own_car:RigidBody3D=f.cars[own]
	var peer_car:RigidBody3D=f.cars[other_slot]
	s.handset.toggle()
	var ph:Node3D=s.handset.phone
	if not check(is_instance_valid(ph) and ph.is_open,"took real local handset out"):return
	if not await both("drawn",func()->bool:return is_instance_valid(row.handset) and row.handset.visible and float(row.draw)>.98):return
	check(row.handset.find_children("*","Viewport",true,false).is_empty() and row.handset.find_children("*","Camera3D",true,false).is_empty() and row.handset.get_node("Screen").material_override.albedo_texture==null,"remote prop exposes no screen or camera texture")
	ph.toggle_flashlight()
	if not await both("torch on",func()->bool:return is_instance_valid(row.get("torch")) and row.torch.is_visible_in_tree() and not row.torch.shadow_enabled):return
	ph.set_call_to_ear(true)
	if not await both("at ear",func()->bool:return float(row.ear)>.98 and not row.torch.visible and row.handset.visible):return
	ph.set_call_to_ear(false);ph.open_app("camera")
	if not await both("camera aim",func()->bool:return float(row.aim)>.96 and float(row.ear)<.03 and row.handset.visible):return
	var watch:=func()->void:
		if is_instance_valid(row.get("shutter")) and row.shutter.is_visible_in_tree():_shutter_seen=true
	process_frame.connect(watch)
	if not await both("ready to capture",func()->bool:return true):return
	ph.shutter()
	if not await both("shutter",func()->bool:return _shutter_seen):return
	process_frame.disconnect(watch)
	s.handset.pocket()
	if not await both("pocketed",func()->bool:return not row.handset.visible and not row.shutter.visible and not row.torch.visible):return
	if not check(await stage_legal(f.door_position(own_car,0)),"supported real door approach"):return
	if not check(await wait_for(func()->bool:return controls.context_action==&"district_vehicle_enter",5.),"actual door action"):return
	if not check(await control_tap(&"context") and f.is_driver() and f.current==own_car,"board real own car"):return
	for mode:int in [1,2,0]:
		if not check(await control_tap(&"lights"),"tapped real light switch"):return
		if not await both("beam%d"%mode,func()->bool:return lamp(peer_car,mode)):return
	check(not game.lan.voice._capturing,"no physical microphone or private media")
