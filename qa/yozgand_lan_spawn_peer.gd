extends SceneTree
## Actual local host / guest and title input. Fixture relocations below model
## incoming legitimate/legacy checkpoints; they do not alter production code.
const Spawn=preload("res://game/yozgand/district_spawn.gd")
const HISTORICAL_XZ:=Vector2(-150.0,-20.4)
const SHELL_ID:="d1eb2dce327af9"
var role:String
var proof:String
var game:Node
var failures:=0
var checks:=0

func _initialize()->void:run.call_deferred()
func verify(ok:bool,what:String)->bool:
	checks+=1
	if ok:print("SPAWN_PASS [",role,"] ",what)
	else:failures+=1;printerr("SPAWN_FAIL [",role,"] ",what)
	return ok
func wait_for(pred:Callable,seconds:float)->bool:
	var until:=Time.get_ticks_msec()+roundi(seconds*1000.)
	while not bool(pred.call()) and Time.get_ticks_msec()<until:
		await get_tree_timer(.05)
	return bool(pred.call())
func get_tree_timer(seconds:float)->void:
	await create_timer(seconds,true,false,true).timeout
func frames(n:int)->void:
	for _i in n:await process_frame
func mark(name:String,data:Variant=true)->void:
	var p:=proof.path_join(name)
	var f:=FileAccess.open(p+".tmp",FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(p+".tmp",p)
func seen(name:String)->bool:return FileAccess.file_exists(proof.path_join(name))
func tap(name:String)->bool:
	await frames(2)
	var button:=game.find_child(name,true,false) as BaseButton
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:return false
	var at:=root.get_final_transform()*button.get_global_rect().get_center()
	for press in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=at;e.pressed=press;e.index=0
		Input.parse_input_event(e);Input.flush_buffered_events()
		await frames(2)
	return true
func mounted()->bool:
	return is_instance_valid(game.session) and game.session.active() and not game.menu.visible
func paired()->bool:
	return mounted() and game.lan.phone_ready() and is_instance_valid(game.lan.remote_actor) and game.lan.remote_actor.visible
func cleared()->bool:
	return mounted() and not game.lan.phone_ready() and not is_instance_valid(game.lan.remote_actor)
func join()->bool:
	if not await tap("FriendButton"):return false
	var address:=game.find_child("HostAddress",true,false) as LineEdit
	if not is_instance_valid(address):return false
	address.text="127.0.0.1"
	return await tap("JoinButton") and await wait_for(paired,42.)
func leave_world()->bool:
	return await tap("VisitMenu") and await tap("ReturnDistrictTitle") and await wait_for(func()->bool:return game.menu.visible and not mounted(),14.)
func probe()->RefCounted:
	var s:CanvasLayer=game.session
	var q:=Spawn.new()
	q.setup(s.world,[s.visitor.get_rid()])
	return q
func historical()->Vector3:
	var y:float=game.session.world.visit_floor_at(HISTORICAL_XZ.x,HISTORICAL_XZ.y)
	return Vector3(HISTORICAL_XZ.x,y+.10,HISTORICAL_XZ.y)
func footprint_contains()->bool:
	var data:JSON=load("res://game/yozgand/yozgand.json")
	for row:Dictionary in data.data.buildings:
		if row.id!=SHELL_ID:continue
		var ring:=PackedVector2Array()
		for x:Array in row.footprint:ring.append(Vector2(x[0],x[1]))
		return Geometry2D.is_point_in_polygon(HISTORICAL_XZ,ring)
	return false
func move_fixture(at:Vector3,yaw:float)->void:
	var s:CanvasLayer=game.session
	s.visitor.global_position=at;s.visitor.last_safe_position=at
	s.visitor.yaw=yaw;s.visitor.reset_motion()
	s.world.set_visit_focus(at)
	await get_tree_timer(.27)
func native_indoor()->Vector3:
	var s:CanvasLayer=game.session
	# House 131 is an authored walkable house nearest the real spawn, never
	# the closed procedural shell. Preserve one stable indoor floor marker.
	var house:Node3D=s.world.family_layer.houses[131]
	if not is_instance_valid(house):return Vector3.INF
	var anchor:=house.get_node_or_null("Anchors/Living") as Marker3D
	if not is_instance_valid(anchor):return Vector3.INF
	var at:=anchor.global_position+Vector3.UP*.10
	print("SPAWN_AUTHORED_INTERIOR ",house.name," / ",anchor.name," ",at)
	s.world.set_visit_focus(at)
	await frames(4)
	return at
func run_host()->void:
	if not verify(await tap("FriendButton") and await tap("HostButton") and await tap("LobbyStartButton"),"start real host room"):return
	if not verify(await wait_for(mounted,35.),"host world ready before guest"):return
	mark("host-ready")
	if not verify(await wait_for(paired,48.),"fresh guest joins"):return
	var host_scene:int=game.session.get_instance_id()
	var host_at:Vector3=game.session.visitor.global_position
	var first:Vector3=game.lan.remote_actor.global_position
	verify(first.distance_to(historical())>2.0 and first.distance_to(host_at)>1.5,"host sees separate guest away from closed shell")
	for stage:String in ["outdoors","indoors","trapped"]:
		if not verify(await wait_for(func()->bool:return seen(stage+"-left") and cleared(),55.),"only peer disconnects: "+stage):return
		verify(game.session.get_instance_id()==host_scene and game.session.visitor.global_position.distance_to(host_at)<.30,"host world and position retained: "+stage)
		mark(stage+"-ready")
		if not verify(await wait_for(paired,50.),"same guest re-admitted: "+stage):return
		mark(stage+"-observed")
		if not verify(await wait_for(func()->bool:return seen(stage+"-verified"),35.),"guest publishes recovery proof: "+stage):return
	mark("all-done")
func check_round(stage:String,p:Vector3,should_keep:bool)->bool:
	var yaw:=0.52
	await move_fixture(p,yaw)
	var q:=probe()
	var exact:Vector3=game.session.visitor.global_position
	if not verify(q.can_restore(exact)==should_keep,"physical receipt proof for "+stage):return false
	if not verify(await leave_world(),"normal menu exit checkpoints "+stage):return false
	mark(stage+"-left")
	if not verify(await wait_for(func()->bool:return seen(stage+"-ready"),40.),"same room remains live: "+stage):return false
	if not verify(await join(),"real Join again: "+stage):return false
	# Keep the rejoined room open until the host samples it too; otherwise
	# headless input/checkpoint steps can leave between two host polls.
	if not verify(await wait_for(func()->bool:return seen(stage+"-observed"),30.),"host independently sees the rejoin: "+stage):return false
	var actor:CharacterBody3D=game.session.visitor
	q=probe()
	if should_keep:
		var drift:=actor.global_position.distance_to(exact)
		print("SPAWN_RESTORE_DRIFT ",stage," metres=",drift," radians=",absf(angle_difference(actor.yaw,yaw)))
		verify(drift<.30 and absf(angle_difference(actor.yaw,yaw))<.08,"keeps exact safe saved coordinates and facing: "+stage)
	else:
		verify(actor.global_position.distance_to(exact)>2.0 and q.open_air(actor.global_position) and q.can_restore(actor.global_position),"sealed receipt recovers to outdoor walkable point")
	mark(stage+"-verified")
	return true
func run_guest()->void:
	if not verify(await wait_for(func()->bool:return seen("host-ready"),35.),"launch joins only after real host started"):return
	if not verify(await join(),"actual Join creates guest world"):return
	var actor:CharacterBody3D=game.session.visitor
	var q:=probe()
	var spawn:=actor.global_position
	print("SPAWN_POS ",spawn)
	verify(footprint_contains(),"old fixed X/Z is inside the specific recorded exterior footprint")
	verify(not q.open_air(historical()) and not q.can_restore(historical()),"old point is inside a real sealed area with no safe walk-out")
	verify(q.open_air(spawn) and q.can_restore(spawn),"new initial placement has actual floor, clear sky and walk-out")
	game.session.visit_controls.keyboard_keys[KEY_W]=true
	await get_tree_timer(.95)
	game.session.visit_controls.keyboard_keys.erase(KEY_W)
	await get_tree_timer(.25)
	verify(actor.global_position.distance_to(spawn)>.7,"fresh guest can actually walk from spawn")
	if not await check_round("outdoors",actor.global_position,true):return
	var inside:=await native_indoor()
	if not verify(inside.is_finite(),"fixture uses actual authored Family_131 Living-room marker"):return
	if not await check_round("indoors",inside,true):return
	if not await check_round("trapped",historical(),false):return
	verify(await wait_for(func()->bool:return seen("all-done"),14.),"host observed all rejoin rounds")
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2:quit(2);return
	role=args[0];proof=args[1]
	DirAccess.make_dir_recursive_absolute(proof)
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game=current_scene
	game.lan.bind_address="127.0.0.1"
	game.lan.session_port=27889
	if role=="host":await run_host()
	else:await run_guest()
	# Release the guest/host world before SceneTree shutdown so Godot's
	# deferred AudioStreamPlayer and shape frees don't race process exit.
	if mounted():game.return_to_menu()
	await wait_for(func()->bool:return not is_instance_valid(game.session),4.)
	await frames(24)
	print("YOZGAND_LAN_SPAWN_QA ",role," ",checks-failures,"/",checks)
	quit(int(failures>0))
