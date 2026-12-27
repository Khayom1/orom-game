extends SceneTree
## Can be run externally against a QA-free Android pack.
var checks:=0
var failures:=0
var s:CanvasLayer
var c:Control
var game:Node
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func check(ok:bool,label:String)->bool:
	checks+=1
	if ok:print("PASS ",label)
	else:failures+=1;printerr("FAIL ",label)
	return ok
func screen(p:Vector2,down:bool,index:int)->void:
	var e:=InputEventScreenTouch.new();e.index=index;e.pressed=down;e.position=p
	Input.parse_input_event(e);Input.flush_buffered_events()
func title_button(id:String)->bool:
	var b:=game.find_child(id,true,false) as BaseButton
	if b==null or b.disabled or not b.is_visible_in_tree():return false
	var p:=root.get_final_transform()*b.get_global_rect().get_center()
	screen(p,true,0);await frames(1);screen(p,false,0);await frames(2)
	return true
func mount()->bool:
	for i in 1450:
		await process_frame
		if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready and game.session.visit_controls.enabled:
			s=game.session;c=s.visit_controls;return true
	return false
func touch(which:StringName)->bool:
	if not c.action_centers().has(which):return false
	var at:=Vector2(c.action_centers()[which])/Vector2(c.viewport_size())*Vector2(root.size)
	screen(at,true,2);screen(at,false,2);return true
func leave()->void:
	game.return_to_menu();await frames(6)
func finish()->void:
	if is_instance_valid(game):game.queue_free()
	await frames(4)
	quit(1 if failures else 0)
## Positional setup only. Controller, HUD input, player and shop are stock Solo.
var shop:Node3D
var actor:CharacterBody3D
var controller:Node
func ticks(n:int)->void:
	for _i in n:await physics_frame

func enter()->bool:
	# Fresh install has a direct Solo button. Returning with a valid checkpoint
	# must instead navigate New Game and its save-preservation confirmation.
	var new_game:=game.find_child("NewGameButton",true,false) as BaseButton
	if is_instance_valid(new_game) and new_game.is_visible_in_tree():
		if not await title_button("NewGameButton"):return false
		if not await title_button("SoloButton"):return false
		if not await title_button("ConfirmNewGame"):return false
	elif not await title_button("SoloButton"):return false
	if not await mount():return false
	actor=s.visitor;controller=s.solo_openings
	shop=s.world.get_node("CivicDestinations/shop")
	return true
func storefront()->Array[Dictionary]:
	var rows:Array[Dictionary]=[]
	for item:Dictionary in controller.leaves:
		if item.get("place",&"")==&"yozgand_shop":rows.append(item)
	return rows
func pose(x:float,z:float,target:Vector3)->void:
	var p:=shop.to_global(Vector3(x,.055,z))
	actor.reset_motion();actor.global_position=p;actor.last_safe_position=p;s.world.set_visit_focus(p)
	var d:Vector3=target-(actor.global_position+Vector3.UP*1.36)
	actor.yaw=atan2(-d.x,-d.z);actor.pitch=atan2(d.y,Vector2(d.x,d.z).length())
	await ticks(30)
func ray(x:float,y:float)->Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(shop.to_global(Vector3(x,y,2.56)),shop.to_global(Vector3(x,y,1.71)),1,[actor.get_rid()])
	return shop.get_world_3d().direct_space_state.intersect_ray(q)
func exact_candidate(row:Dictionary)->bool:
	return controller.candidate>=0 and controller.leaves[controller.candidate].body==row.body and c.context_action==controller.ACTION
func run()->void:
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await enter(),"real title touch starts Solo"):await finish();return
	var rows:=storefront()
	if not check(rows.size()==2,"two distinct windows mounted on the existing shop"):await finish();return
	if not actor.first_person:touch(&"camera");await frames(4)
	for index in 2:
		var r:=rows[index];var body:AnimatableBody3D=r.body
		var rig:=body.get_parent_node_3d();var fixed:=rig.get_node("FixedGlazing") as StaticBody3D
		var x:=rig.position.x;var x2:=x+float(r.opened)
		check(not r.goal_open and ray(x,1.48).get("collider")==body and ray(x2,1.48).get("collider")==fixed,"closed moving pane and fixed neighbouring pane")
		check(not body.is_in_group(&"orom_solo_window") and not body.has_method("contact"),"shop glass does not add a breakable target")
		await pose(x,3.85 if index==0 else 3.42,rig.global_position)
		if not check(exact_candidate(r),"reachable context on the porch"):continue
		touch(&"context");await ticks(8)
		check(r.goal_open and r.moving and absf(body.position.x)>.01 and absf(body.position.x)<absf(r.opened),"root touch animates art and blocker together")
		await ticks(155)
		check(r.goal_open and not r.moving and not r.blocked and is_equal_approx(body.position.x,r.opened) and ray(x,1.48).is_empty(),"open aperture no longer reports a hit")
		check(ray(x2,1.48).get("collider")==body and not ray(x,.60).is_empty() and not ray(x,2.12).is_empty(),"stacked sash and permanent sill/transom remain solid")
		check(not rows[1-index].goal_open,"other window remains closed")
		await pose(x,10.,rig.global_position)
		check(not exact_candidate(r) and r.goal_open,"leave range: prompt disappears; open state stays")
		await pose(x2,3.85 if index==0 else 3.42,body.global_position)
		if not check(exact_candidate(r),"open sash reachable on return"):continue
		touch(&"context");await ticks(155)
		check(not r.goal_open and not r.blocked and ray(x,1.48).get("collider")==body,"reclosing restores original real contact")
	var east:=rows[1];var b:AnimatableBody3D=east.body
	# Reversible fixture: a small frozen movable-layer parcel, staged only
	# in the rail ahead of the leading edge. Native input drives everything.
	await pose(4.17,3.4,b.global_position)
	var parcel:=RigidBody3D.new();parcel.freeze=true;parcel.collision_layer=8;parcel.collision_mask=1
	var parcel_size:=BoxShape3D.new();parcel_size.size=Vector3(.09,.22,.045)
	var parcel_col:=CollisionShape3D.new();parcel_col.shape=parcel_size;parcel.add_child(parcel_col)
	shop.add_child(parcel);parcel.position=Vector3(3.19,1.48,2.116);await ticks(9)
	var parked:=parcel.global_position
	if check(exact_candidate(east),"porch grip remains accessible with parcel ahead of track"):
		touch(&"context");await ticks(105)
		check(east.blocked and not east.moving and absf(b.position.x)>.01 and absf(b.position.x)<absf(east.opened) and parcel.global_position.distance_to(parked)<.002,"native sweep halts early, does not push frozen parcel")
		var stopped:=b.position.x
		await ticks(50)
		check(is_equal_approx(stopped,b.position.x),"blocked carriage sleeps in a stable safe pose")
		touch(&"context");await ticks(105)
		check(not east.goal_open and not east.blocked and ray(4.1725,1.48).get("collider")==b,"next real tap backs out of obstructed track")
	parcel.queue_free();await ticks(4)
	await pose(5.94,1.57,b.global_position)
	var chest:=actor.global_position+Vector3.UP*1.37
	var trace:=PhysicsRayQueryParameters3D.create(chest,b.global_position,1,[actor.get_rid()])
	var h:=shop.get_world_3d().direct_space_state.intersect_ray(trace)
	check(chest.distance_to(b.global_position)<2.0 and h.get("collider")==shop.get_node("Collision") and not exact_candidate(east),"original side wall hides the window action even within reach")
	# Inside the shop in front of the sunlit east display, away from shelving.
	await pose(4.17,1.15,b.global_position)
	if check(exact_candidate(east),"same sash is reachable from inside"):
		touch(&"context");await ticks(160)
		check(east.goal_open and ray(4.1725,1.48).is_empty(),"inside tap opens the same sheet")
		if check(exact_candidate(east),"parked sash grip stays accessible from the room at its stop"):
			touch(&"context");await ticks(150)
			check(not east.goal_open and ray(4.1725,1.48).get("collider")==b,"room-side grip closes; fixed glass does not trap the control")
			touch(&"context");await ticks(150)
	await leave()
	if check(await enter(),"menu → new stock Solo"):
		var fresh:=storefront()
		check(fresh.size()==2 and not fresh[0].goal_open and not fresh[1].goal_open and ray(4.1725,1.48).get("collider")==fresh[1].body,"new session restores closed defaults")
	print("SHOP_WINDOW_SOLO ",checks-failures,"/",checks)
	await finish()
