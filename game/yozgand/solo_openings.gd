extends Node
## Original hinged entry leaves, courtyard casement, and fitted kitchen slider.
## No physics tick on idle leaves;
## native house streaming removes distant bodies. This controller only exists in Solo.
# Address, original leaf, original hull, hinge pivot, end rotation, optional
# per-asset fitting along the authored open leaf axis (local Z).
const Pane:=preload("res://game/yozgand/props/solo_glass_pane.gd")
const SPECS := [
	[121,"EntryLeaf","Hull53",Vector3(.62,1.29,5.315),90.0],
	[123,"EntryLeaf","Hull131",Vector3(-1.93,1.35,5.03),-90.0],
	[121,"WindowCasement","Hull12",Vector3(2.38,1.84,5.4),-77.0],
	[122,"EntryLeaf","C51",Vector3(-.67,1.09,-5.12),90.0,1.1786],
]
const ACTION:=&"district_opening"
const REACH:=2.0
const SPEED:=105.0
const STEP_ASIDE_LABEL:="Каме ақиб равед"
const REAPPROACH_M:=.35
var leaves:Array[Dictionary]=[]
var session:CanvasLayer
var candidate:=-1
var _refresh_time:=0.
var _busy:Array[int]=[]

func setup(host:CanvasLayer)->void:
	session=host
	set_physics_process(false)
	var homes=host.world.family_layer
	if not is_instance_valid(homes):return
	for spec:Array in SPECS:
		var house:=homes.houses.get(spec[0]) as Node3D
		if not house:continue
		var mesh:=house.find_child(spec[1],true,false) as MeshInstance3D
		var native:=house.get_node_or_null("Static/"+str(spec[2])) as CollisionShape3D
		if not mesh or not native or not native.shape is BoxShape3D:continue
		var is_window:bool=spec[1]=="WindowCasement"
		var body:AnimatableBody3D=Pane.new() if is_window and _solo_panes() else AnimatableBody3D.new()
		body.name="Solo"+str(spec[1])+"Hinge"
		body.sync_to_physics=false
		body.collision_layer=1
		body.collision_mask=0
		body.set_meta(&"impact_material",&"glass" if is_window else &"wood")
		house.add_child(body)
		body.position=spec[3]
		mesh.reparent(body,true)
		var shape:CollisionShape3D
		if is_window:
			# Hull12 was one box over two panes. Keep the right half solid while
			# the left original glass and its slim casement swing outward.
			var original:=native.shape as BoxShape3D
			var half:=BoxShape3D.new()
			half.size=Vector3(original.size.x*.5,original.size.y,original.size.z)
			var offset:=half.size.x*.5
			native.shape=half
			native.position.x+=offset
			shape=CollisionShape3D.new();shape.shape=half;body.add_child(shape)
			shape.position=Vector3(offset,0,0)
			_window_rails(body,half.size)
			# The glass and wooden stiles get independent matching shapes. Never
			# shrink the neighboring native half or the conservative swing query.
			var pane:=BoxShape3D.new();pane.size=half.size-Vector3(.068,.068,0)
			shape.shape=pane
			if _solo_panes():body.configure(mesh,shape)
		else:
			shape=native
			shape.reparent(body,true)
			# House 122's level doorway is 1.35 m between finished jamb faces.
			# Fit the under-width baked leaf to that opening without changing
			# the static doorway, floor or jamb: transform art and hull together.
			if spec.size()>5:
				var fit:=float(spec[5])
				mesh.position.z*=fit
				mesh.scale.z*=fit
				shape.position.z*=fit
				var fitted:BoxShape3D=shape.shape.duplicate()
				fitted.size.z*=fit
				shape.shape=fitted
		# Door meshes were authored standing open at their hinge. Glass was closed.
		var closed:=0.0 if is_window else deg_to_rad(float(spec[4]))
		var opened:=deg_to_rad(float(spec[4])) if is_window else 0.0
		body.rotation.y=closed
		var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape.shape
		if is_window:query.shape=native.shape # include the persistent outer frame in swing checks
		query.collision_mask=2|4|8|16 # actors, vehicles and movable props; not the fixed jamb.
		query.margin=.025
		leaves.append({"address":spec[0],"window":is_window,"body":body,"shape":shape,"query":query,
			"closed":closed,"opened":opened,"goal_open":false,"moving":false,"blocked":false,"stream_paused":false,
			"blocked_player_foot":Vector3.INF,"retry_closed_opening":false})

	_register_kitchen(homes.houses.get(130) as Node3D)
	if not _solo_panes():return # Room controller is limited to the five authored household leaves.
	for row:Dictionary in preload("res://game/yozgand/props/shop_windows.gd").install(host.world):
		row["blocked_player_foot"]=Vector3.INF
		row["retry_closed_opening"]=false
		leaves.append(row)

func _solo_panes()->bool:return true

func _register_kitchen(house:Node3D)->void:
	# The real #130 asset already owns the front, metal pull and corresponding
	# blocker. Its authored default is open. Keep that single render/physics pair;
	# never add a second screen or place anything in neighboring thresholds.
	if not house or not house.has_method("_slide"):return
	var body:=house.get_node_or_null("SlideRail") as AnimatableBody3D
	var shape:=house.get_node_or_null("SlideRail/LeafCollider") as CollisionShape3D
	var mesh:=house.get_node_or_null("Visuals/slider") as Node3D
	if not body or not mesh or not shape or not shape.shape is BoxShape3D:return
	var sweep:=BoxShape3D.new()
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=sweep;query.margin=.025
	query.collision_mask=2|4|8|16
	leaves.append({"address":130,"slider":true,"window":false,"body":body,"shape":shape,"query":query,
		"closed":house.CLOSED_X,"opened":house.OPEN_X,"goal_open":true,"moving":false,"blocked":false,"stream_paused":false,
		"blocked_player_foot":Vector3.INF,"retry_closed_opening":false})

func _advance_slide(row:Dictionary,dt:float)->void:
	var b:AnimatableBody3D=row.body
	var h:=b.get_parent_node_3d()
	var left:float=b.position.x
	var goal:float=row.opened if row.goal_open else row.closed
	var right:=move_toward(left,goal,2.65*minf(dt,.05))
	# The union of the start and end boxes is the EXACT swept volume for a
	# nonrotating rail, including every intermediate point at low frame rate.
	var query:PhysicsShapeQueryParameters3D=row.query
	var col:=row.shape as CollisionShape3D
	var actual:Vector3=(col.shape as BoxShape3D).size
	(query.shape as BoxShape3D).size=actual+Vector3(absf(right-left),0,0)
	var swept:=b.transform*col.transform
	swept.origin.x+=(right-left)*.5
	query.transform=h.global_transform*swept
	if not b.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
		row.blocked=true;row.moving=false;return
	h._slide(right)
	row.moving=not is_equal_approx(right,goal)

func _window_rails(body:Node3D,s:Vector3)->void:
	var out:=SurfaceTool.new();out.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part:Array in [[Vector3(s.x*.5,-s.y*.5+.017,0),Vector3(s.x,.034,.035)],
		[Vector3(s.x*.5,s.y*.5-.017,0),Vector3(s.x,.034,.035)],
		[Vector3(.017,0,0),Vector3(.034,s.y-.068,.035)],
		[Vector3(s.x-.017,0,0),Vector3(.034,s.y-.068,.035)]]:
		var solid:=CollisionShape3D.new();var box_shape:=BoxShape3D.new()
		box_shape.size=part[1];solid.shape=box_shape;solid.position=part[0]
		body.add_child(solid)
		var box:=BoxMesh.new();box.size=part[1]
		out.append_from(box,0,Transform3D(Basis.IDENTITY,part[0]))
	var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#655344");mat.roughness=.88
	var m:=out.commit();m.surface_set_material(0,mat)
	var rail:=MeshInstance3D.new();rail.name="CasementJoinery";rail.mesh=m;body.add_child(rail)

func _available()->bool:
	var c=session.visit_controls
	return is_instance_valid(session.visitor) and c.enabled and c.hud_visible and not c.menu_open and not c.phone_focus and not c.vehicle_mode and not session._app_paused and session._app_focused and (not is_instance_valid(session.handset) or not session.handset.is_out()) and (not is_instance_valid(session.district_map) or not session.district_map.is_large_open())

func _nearest()->int:
	if not _available():return -1
	var actor:CharacterBody3D=session.visitor
	var origin:=actor.global_position+Vector3.UP*1.37
	return _nearest_origin(origin,actor.get_rid())

func _nearest_origin(origin:Vector3,exclude:RID)->int:
	var best:=REACH*REACH
	var found:=-1
	for i in leaves.size():
		var row:Dictionary=leaves[i];var body:AnimatableBody3D=row.body
		if not body.can_process():continue
		var shape:=row.shape as CollisionShape3D
		# First the center, then toward either upright. A fully open door is
		# edge-on; the reachable jamb-side part must work from the front too.
		if origin.distance_squared_to(shape.global_position)>9.:continue
		var size:Vector3=(shape.shape as BoxShape3D).size
		var axis:Vector3=Vector3.RIGHT*size.x if (row.window or row.get("slider",false)) else Vector3.BACK*size.z
		for fraction in ([0.,.39,-.39,.515,-.515] if row.window else ([0.,.39,-.39,.496,-.496] if row.get("slider",false) else [0.,.39,-.39])):
			var point:=shape.to_global(axis*float(fraction))
			var d:=origin.distance_squared_to(point)
			if d>=best:continue
			var q:=PhysicsRayQueryParameters3D.create(origin,point+(point-origin).normalized()*.07,1|4|8|16)
			if exclude.is_valid():q.exclude=[exclude]
			var hit:=body.get_world_3d().direct_space_state.intersect_ray(q)
			if hit.get("collider")!=body:continue
			found=i;best=d
	return found

func _player_still_at_block(row:Dictionary)->bool:
	var at:Vector3=row.blocked_player_foot
	return at.is_finite() and session.visitor.global_position.slide(Vector3.UP).distance_squared_to(at.slide(Vector3.UP))<REAPPROACH_M*REAPPROACH_M

func refresh(delta:float)->void:
	_refresh_time-=delta
	if _refresh_time>0.:return
	_refresh_time=.10
	var c=session.visit_controls
	if c.context_action not in [&"",ACTION]:
		candidate=-1;c.opening_target_token=-1;return # higher priority seats and other native actions retain the prompt
	candidate=_nearest()
	c.opening_target_token=candidate
	var action:=ACTION if candidate>=0 else &""
	var label:=""
	if candidate>=0:
		var r:Dictionary=leaves[candidate]
		var kind:="Тиреза" if r.window else "Дар"
		if r.blocked and _player_still_at_block(r):
			label=STEP_ASIDE_LABEL # same single, non-modal context caption
		elif r.stream_paused or r.retry_closed_opening:
			label=kind+(": идомаи кушодан" if r.goal_open else ": идомаи пӯшидан")
		else:
			label=kind+(": пӯшидан" if r.goal_open else ": кушодан")
	var icon:="hand" if candidate<0 else ("window_opening" if leaves[candidate].window else "house_opening")
	if c.context_action==action and c.context_label==label and c.context_icon==icon:return
	c.context_action=action;c.context_label=label;c.context_icon=icon;c.queue_redraw()

func input_action(action:StringName)->bool:
	if action!=ACTION:return false
	if session.visit_controls.context_action!=action:return true
	var id:=_nearest()
	if id<0 or id!=candidate:return true
	_start_native(id)
	return true

func _start_native(id:int)->void:
	var row:=leaves[id]
	# A fully closed leaf can only open. If this player stopped its first
	# sample, don't waste a tap by asking the leaf to close to its current
	# pose. Partial swings, closing and all other obstructions still reverse
	# on tap, so the player can always release an obstructed moving leaf.
	if row.retry_closed_opening and _player_still_at_block(row):return
	if not row.stream_paused and not row.retry_closed_opening:row.goal_open=not bool(row.goal_open)
	row.stream_paused=false;row.blocked_player_foot=Vector3.INF;row.retry_closed_opening=false
	row.blocked=false;row.moving=true
	if not id in _busy:_busy.append(id)
	_refresh_time=0.;set_physics_process(true)

func _physics_process(delta:float)->void:
	if _pause_motion():return
	for j in range(_busy.size()-1,-1,-1):
		var row:=leaves[_busy[j]]
		var body:AnimatableBody3D=row.body
		if not body.can_process():
			# Preserve the last swept pose and its intent, but do not advance
			# while out of coverage or automatically swing on return.
			row.stream_paused=true
			row.moving=false;_busy.remove_at(j);continue
		if row.get("slider",false):
			_advance_slide(row,delta)
			if not row.moving:_busy.remove_at(j)
			continue
		var target:float=row.opened if row.goal_open else row.closed
		var next:=move_toward(body.rotation.y,target,deg_to_rad(SPEED)*minf(delta,.05))
		var angle:=body.rotation.y
		var subdivisions:=maxi(1,ceili(absf(next-angle)/deg_to_rad(1.0)))
		for step in subdivisions:
			var sample:=lerpf(angle,next,float(step+1)/subdivisions)
			var tr:=Transform3D(Basis(Vector3.UP,sample),body.position)
			row.query.transform=body.get_parent_node_3d().global_transform*tr*row.shape.transform
			var hits:=body.get_world_3d().direct_space_state.intersect_shape(row.query,1)
			if not hits.is_empty():
				# Same collision query and hold at the last safe sample. Only a
				# confirmed local player contact on a door earns the HUD hint.
				row.blocked=true
				if not row.window and is_instance_valid(session.visitor) and hits[0].get("rid")==session.visitor.get_rid():
					row.blocked_player_foot=session.visitor.global_position
					row.retry_closed_opening=row.goal_open and is_equal_approx(body.rotation.y,row.closed)
					_refresh_time=0.
				break
			body.rotation.y=sample
		if row.blocked or is_equal_approx(body.rotation.y,target):
			row.moving=false;_busy.remove_at(j)
	if _busy.is_empty():set_physics_process(false)

func _pause_motion()->bool:return session.visit_controls.menu_open or session._app_paused or not session._app_focused
