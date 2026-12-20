extends SceneTree
## Real #130 art + native collision + district touch icon. Run with normal
## stock Android Solo, or --fixture for an independent, isolated imported home.
var c:Control
var session:CanvasLayer
var actor:CharacterBody3D
var o:Node
var h:Node3D
var row:Dictionary
var errs:=0
var checks:=0
var fixture:=false
class FC extends CanvasLayer:
	var visit_controls:Control
	var visitor:CharacterBody3D
	var handset:Node
	var district_map:Node
	var _app_paused:=false
	var _app_focused:=true
func _initialize()->void:run.call_deferred()
func ok(v:bool,label:String)->bool:
	checks+=1;if not v:errs+=1
	print("PASS " if v else "FAIL ",label)
	return v
func frames(n:int)->void:
	for i in n:await process_frame
func ticks(n:int)->void:
	for i in n:
		await physics_frame
		if fixture and o:o.refresh(1./60.)
func touch(p:Vector2)->void:
	for v in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=2;e.position=p;e.pressed=v
		Input.parse_input_event(e);Input.flush_buffered_events();await frames(1)
func use()->void:
	await touch(Vector2(c.action_centers()[&"context"])/Vector2(c.viewport_size())*Vector2(root.size))
func stick_back(t:int)->void:
	# Actual stock mobile virtual stick; fixture actor is only a bare capsule.
	var dir:=h.global_basis*Vector3.BACK
	actor.yaw=atan2(-dir.x,-dir.z)
	var scale:Vector2=Vector2(root.size)/Vector2(c.viewport_size())
	var start:Vector2=c.stick_rest()*scale
	var stop:Vector2=start+Vector2.UP*59.*c.control_scale()*scale
	var down:=InputEventScreenTouch.new();down.index=3;down.position=start;down.pressed=true
	Input.parse_input_event(down);Input.flush_buffered_events()
	var drag:=InputEventScreenDrag.new();drag.index=3;drag.position=stop;drag.relative=stop-start
	Input.parse_input_event(drag);Input.flush_buffered_events()
	await ticks(t)
	var up:=InputEventScreenTouch.new();up.index=3;up.position=stop;up.pressed=false
	Input.parse_input_event(up);Input.flush_buffered_events();await ticks(8)
func finish()->void:
	if fixture:
		session.queue_free();h.queue_free();actor.queue_free()
	elif is_instance_valid(current_scene):current_scene.queue_free()
	await frames(4)
	print("KITCHEN_OPENING_QA ",checks-errs,"/",checks," ",("native-scene-fixture" if fixture else "stock-title"));quit(1 if errs else 0)
func at(x:float,z:float)->void:
	var p:=h.to_global(Vector3(x,.14,z))
	if not fixture:
		session.world.set_visit_focus(p);actor.reset_motion();actor.last_safe_position=p
	actor.global_position=p;await ticks(18)
func ray(x:float)->Node:
	var q:=PhysicsRayQueryParameters3D.create(h.to_global(Vector3(x,1.15,-1.43)),h.to_global(Vector3(x,1.15,-.65)),1)
	return actor.get_world_3d().direct_space_state.intersect_ray(q).get("collider")
func actual_scene()->bool:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(5)
	var g:=current_scene;if not g:return false
	var b:=g.find_child("SoloButton",true,false) as BaseButton;if not b:return false
	await touch(root.get_final_transform()*b.get_global_rect().get_center())
	for i in 1800:
		await process_frame
		if is_instance_valid(g.session) and not g._loading and g.session.active() and g.session.fleet.parking_ready:
			session=g.session;c=session.visit_controls;actor=session.visitor;o=session.solo_openings
			h=session.world.family_layer.houses.get(130);return true
	return false
func isolated_scene()->bool:
	var sc:=load("res://assets/panj_housing/H14/house.tscn") as PackedScene;if not sc:return false
	h=sc.instantiate();root.add_child(h)
	actor=CharacterBody3D.new();actor.collision_layer=2;actor.collision_mask=1
	var col:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.29;capsule.height=1.74
	col.shape=capsule;col.position.y=.87;actor.add_child(col);root.add_child(actor)
	session=FC.new();root.add_child(session)
	c=load("res://game/yozgand/visit_controls.gd").new();session.add_child(c);session.visit_controls=c;session.visitor=actor
	o=load("res://game/yozgand/solo_openings.gd").new();session.add_child(o);o.set_physics_process(false);o.session=session;o._register_kitchen(h)
	c.action_requested.connect(o.input_action)
	return true
func run()->void:
	fixture=OS.get_cmdline_user_args().has("--fixture")
	root.size=Vector2i(1280,720)
	if fixture:
		if not ok(await isolated_scene(),"load original imported house"):quit(1);return
	else:
		if not ok(await actual_scene(),"root touchscreen title → Solo"):quit(1);return
	for r in o.leaves:
		if r.get("slider",false) and r.address==130:row=r;break
	if not ok(not row.is_empty(),"#130 explicitly mounted"):await finish();return
	var b:=row.body as AnimatableBody3D;var native:=h.get_node("SlideRail");var art:=h.get_node("Visuals/slider") as Node3D
	ok(native==b and b.get_node("LeafCollider")==row.shape and row.goal_open and is_equal_approx(b.position.x,4.71),"preserve original collider, mesh and open x")
	await at(3.32,-1.85)
	ok(ray(3.32)==null and o.candidate==o.leaves.find(row) and c.context_icon=="house_opening","inside face has real latch ray and unchanged clear opening")
	await use();await ticks(8)
	ok(row.moving and 3.32<b.position.x and b.position.x<4.71 and is_equal_approx(art.position.x,b.position.x-3.32),"touch moves both native objects through intermediate pose")
	await ticks(50)
	ok(not row.goal_open and not row.blocked and ray(3.32)==b and is_equal_approx(art.position.x,0.),"closed native panel restores physical contact")
	var move:=h.global_basis*Vector3.BACK*1.52
	var start:=actor.global_position
	var collision:=actor.move_and_collide(move)
	ok(collision!=null and collision.get_collider()==b and (actor.global_position-start).length()<1.,"closed rail stops real capsule")
	if not fixture:
		await at(3.32,-1.85);await stick_back(55)
		ok(h.to_local(actor.global_position).z< -1.25 and actor.is_on_floor(),"stock virtual stick cannot walk through closed panel")
	await at(3.32,-1.85);await use();await ticks(50)
	ok(row.goal_open and not row.blocked and ray(3.32)==null,"reopening clears original doorway")
	var from:=actor.global_position;actor.move_and_collide(move)
	ok((actor.global_position-from).length()>1.35 and h.to_local(actor.global_position).z>-.50,"real native capsule traverses open doorway")
	if not fixture:
		await at(3.32,-1.85);await stick_back(45)
		ok(h.to_local(actor.global_position).z>-.55 and actor.is_on_floor(),"stock virtual stick walks through opened kitchen")
	await at(3.32,-.31)
	ok(o.candidate==o.leaves.find(row),"parked latch reachable from opposite side without penetrating wall")
	await use();await ticks(9)
	var parked:=b.position.x
	if fixture:h.process_mode=Node.PROCESS_MODE_DISABLED
	else:session.world.set_visit_focus(h.to_global(Vector3(160,0,160)))
	await ticks(22)
	ok(row.stream_paused and is_equal_approx(parked,b.position.x) and not o.is_physics_processing(),"streamed-out rail freezes mid-slide without stale motor")
	if fixture:h.process_mode=Node.PROCESS_MODE_INHERIT
	else:session.world.set_visit_focus(actor.global_position)
	await ticks(16)
	ok(row.stream_paused and is_equal_approx(parked,b.position.x),"waking original body does not cause motion")
	await use();await ticks(50)
	ok(not row.stream_paused and not row.blocked and not row.goal_open and ray(3.32)==b,"fresh tap completes pending close, not reversal")
	await at(3.32,-1.85);await use();await ticks(52)
	await at(3.32,-1.044)
	var before:=actor.global_position;await use();await ticks(55)
	ok(row.blocked and not row.moving and b.position.x>3.32 and actor.global_position.distance_to(before)<.055,"swept panel stops short of occupied doorway, never pushes actor")
	await at(3.32,-1.85);await use();await ticks(55)
	ok(row.goal_open and not row.blocked and not o.is_physics_processing() and ray(3.32)==null,"safe reverse after clearing passage; idle uses no motor ticks")
	await finish()
