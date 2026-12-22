extends SceneTree
## Actual stock OROM Settings visit, physics and return UI signal. Reposition
## for close-spawn and six short gate approaches; not an end-to-end drive.
var fail: Array[String]=[]
var score:=0
var timing: Array[int]=[]
var rows: Array[Dictionary]=[]
var game:Node3D
var baseline:=false
func _initialize()->void:
	run.call_deferred()
func check(ok:bool,msg:String)->void:
	score+=1
	if not ok:fail.append(msg);printerr("PANJ_RACE_FAIL ",msg)
func next(n:int)->void:
	for i in n: await physics_frame
func enter()->CanvasLayer:
	game._toggle_settings()
	if not game.settings_panel.visible or game.yozgand_visit.start_button==null:return null
	game.yozgand_visit.start_button.pressed.emit()
	for i in 800:
		if game.yozgand_visit.active(): return game.yozgand_visit
		await process_frame
	return null
func run()->void:
	baseline="--baseline" in OS.get_cmdline_user_args()
	game=load("res://game/main.tscn").instantiate();game.inspection=true
	root.add_child(game); await next(2)
	var old:Vector3=game.player.global_position
	var v:CanvasLayer=await enter()
	if v==null:quit(3);return
	var p:CharacterBody3D=v.visitor
	var w:Node3D=v.world
	var pad:Node3D=w.panj
	check(not pad.built and not pad._requested,"Cold Panj at village")
	var start:Vector3=pad.to_global(Vector3(.35,.09,-3.7))
	p.global_position=start;p.last_safe_position=start;p.velocity=Vector3.ZERO;p.yaw=pad.rotation.y
	w.set_visit_focus(start)
	check(pad._requested and not pad.built,"Very close start queues without marking ready")
	# The landing pad must become collision-valid before the re-entrant
	# art passes (foliage and curbs) and prevent a spawn through the plaza.
	var discovered_floor:=false
	var still_staging:=false
	for i in 50:
		await physics_frame
		if p.is_on_floor():
			discovered_floor=true;still_staging=not pad.built;break
	check(discovered_floor,"Very close stock foot acquires real collider")
	check(still_staging or baseline,"Early ground exists while civic art still builds")
	check(p.global_position.y>=pad.arrival_surface_min+pad.approach_origin.y-.031, "Dash-in did not fall through plaza")
	check(w.valid_visit_position(p.global_position),"Very close loaded foot remains in visit bounds")
	var gone_world:WeakRef=weakref(w)
	var gone_pad:WeakRef=weakref(pad)
	var gone_view:WeakRef=weakref(v.viewport)
	v.back_button.pressed.emit()
	await next(18)
	check(not v.active() and game.visible,"Real visit return accepted during an unfinished civic stage")
	check(gone_world.get_ref()==null and gone_pad.get_ref()==null and gone_view.get_ref()==null,"Pending yard/curb work released with visit")
	check(game.player.global_position.distance_to(old)<.23,"Main-world stock position restored across early return")
	v=await enter()
	if v==null:quit(4);return
	p=v.visitor;w=v.world;pad=w.panj
	check(not pad.built,"Return and retry does not retain partially built Panj")
	start=pad.to_global(Vector3(.32,.09,-3.7));p.global_position=start;p.last_safe_position=start;p.velocity=Vector3.ZERO;p.yaw=pad.rotation.y
	w.set_visit_focus(start)
	var then:=Time.get_ticks_usec()
	for i in 100:
		if pad.built:break
		await process_frame
		var now:=Time.get_ticks_usec();timing.append(now-then);then=now
	check(pad.built and pad.gates.size()==6 and pad.art.size()==6,"All 6 gates built on retry")
	await next(10)
	check(p.is_on_floor(),"Stock foot supported on Panj plaza following second very close start")
	for kind in pad.gates:
		await approach(w,p,pad,kind)
	check(v.active(),"Stock UI remained responsive after civic build")
	v.back_button.pressed.emit()
	await next(5)
	check(not v.active(),"Second return success")
	print("PANJ_STAGE_RACES ",JSON.stringify({"checks":score,"failures":fail,"passed":score-fail.size(),"second_build_frames":timing,"short_stock_approaches":rows,"sources":"actual full OROM stage; stock visitor, collision & settings; deliberate camera/body reposition near gates"}))
	game.queue_free()
	for i in 15: await process_frame
	quit(0 if fail.is_empty() else 1)
func approach(w:Node3D,p:CharacterBody3D,pad:Node3D,kind:String)->void:
	var gate:Vector3=pad.gates[kind]
	var model:Node3D=pad.art[kind]
	var d:=Vector2(gate.x-model.global_position.x,gate.z-model.global_position.z)
	if d.length_squared()<.01:d=Vector2(0.0,1.0)
	d=d.normalized()
	var at:=gate+Vector3(d.x,0.0,d.y)*1.35+Vector3.UP*.20
	var space:=p.get_world_3d().direct_space_state
	var q:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*2.0)
	var start_hit:=space.intersect_ray(q)
	var ray:=PhysicsRayQueryParameters3D.create(gate+Vector3.UP*.5,gate-Vector3.UP*.34)
	var gate_hit:=space.intersect_ray(ray)
	check(not start_hit.is_empty() and not gate_hit.is_empty() and w.valid_visit_position(gate),kind+": local pavement ray")
	if not start_hit.is_empty(): at.y=start_hit.position.y+.08
	p.global_position=at;p.last_safe_position=at;p.velocity=Vector3.ZERO;p.controls.move_vector=Vector2.ZERO
	w.set_visit_focus(at);await next(14)
	var grounded:=0;var ticks:=0
	var err:=INF
	for i in 190:
		var pos:=p.global_position
		var step:=Vector2(gate.x-pos.x,gate.z-pos.z);err=step.length()
		if err<.55:break
		p.yaw=atan2(-step.x,-step.y);p.controls.move_vector=Vector2.UP
		await physics_frame
		ticks+=1
		grounded+=int(p.is_on_floor())
	p.controls.move_vector=Vector2.ZERO
	var ok:=err<.55 and ticks>6 and grounded>=int(ticks*.9)
	check(ok,kind+": stock walk reaches gate from local pavement")
	rows.append({"gate":kind,"remaining_m":err,"ticks":ticks,"grounded_ticks":grounded,"passed":ok})
