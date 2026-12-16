extends Node
## Gaze proposes; explicit input and authored hand-contact events commit actions.
signal performed(kind: StringName, target: Node3D)
var player: CharacterBody3D
var controls: Control
var target: Node3D
var action: StringName = &""
var held: RigidBody3D
var item_available: Callable
var last_water_point := Vector3.ZERO
var scan_clock := 0.0
var busy := false
var pending_action: StringName = &""
var pending_stone: RigidBody3D
var pending_water := Vector3.ZERO
var actor_available:Callable
var pinned_mechanism: Node3D

func setup(body: CharacterBody3D,hud: Control) -> void:
	player=body
	controls=hud
	if player.avatar!=null and player.avatar.has_signal("action_event"):
		player.avatar.connect("action_event",_animation_event)

func _physics_process(delta: float) -> void:
	if player==null or controls==null: return
	if is_instance_valid(held): held.global_transform=hand_transform()
	scan_clock+=delta
	if scan_clock>=0.10:
		scan_clock=0.0
		refresh_context()

func hand_transform() -> Transform3D:
	if player.avatar!=null and player.avatar.has_method("get_hand_transform"):
		return player.avatar.call("get_hand_transform")
	var basis:=Basis(Vector3.UP,player.yaw)
	return Transform3D(basis,player.global_position+Vector3.UP*1.18+basis*Vector3(0.22,0,-0.45))

func _line_clear(from:Vector3,to:Vector3,candidate:Node3D=null) -> bool:
	var query:=PhysicsRayQueryParameters3D.create(from,to,1|4|16)
	query.exclude=[player.get_rid()]
	var hit:=player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty(): return true
	var collider:Object=hit.collider
	if candidate!=null and collider is Node and (collider==candidate or candidate.is_ancestor_of(collider)):
		return true
	return (hit.position as Vector3).distance_to(to)<0.12

func _seat_available(seat:Node3D) -> bool:
	for human in get_tree().get_nodes_in_group("orom_human"):
		if human.global_position.distance_to(seat.global_position)<0.85: return false
		if bool(human.get("has_seat")) and (human.get("seat_position") as Vector3).distance_to(seat.global_position)<0.70:
			return false
	return true

func _visible_reachable(candidate: Node3D,max_distance: float) -> float:
	var at:=candidate.global_position
	if candidate.is_in_group("orom_human"): at+=Vector3.UP*1.25
	elif candidate.is_in_group("orom_seat"): at+=Vector3.UP*0.25
	var body_distance:=player.global_position.distance_to(candidate.global_position)
	if body_distance>max_distance: return -1.0
	var eye:Vector3=player.camera.global_position
	var alignment:float=(at-eye).normalized().dot(-player.camera.global_basis.z)
	if alignment<0.89 or not _line_clear(eye,at,candidate): return -1.0
	return alignment*3.0-body_distance*0.16

func refresh_context() -> void:
	target=null
	action=&""
	controls.secondary_visible=is_instance_valid(held) and not busy
	controls.context_icon="hand"
	if busy or not player.enabled:
		_publish("",&"")
		return
	if is_instance_valid(held):
		_publish("Партофтан",&"throw")
		return
	if player.sitting:
		_publish("Бархостан",&"stand")
		return
	if player.swimming:
		_publish("",&"")
		return
	var best:=-1.0
	for node: Node3D in get_tree().get_nodes_in_group("orom_mechanism"):
		if not node.is_visible_in_tree() or not player.is_on_floor(): continue
		var handle: Vector3 = node.interaction_point()
		var reach := player.global_position + Vector3.UP*1.12
		var distance := reach.distance_to(handle)
		if distance > 2.18: continue
		var proposed: StringName = node.action_for(player)
		if proposed.is_empty(): continue
		var eye: Vector3 = player.camera.global_position
		var alignment := (handle-eye).normalized().dot(-player.camera.global_basis.z)
		if alignment < 0.63 or not _line_clear(eye,handle,node) or not _line_clear(reach,handle,node): continue
		var score := 3.6 * alignment - distance * 0.31
		if score > best:
			best = score
			target = node
	for group in ["orom_stone","orom_seat","orom_human","orom_bird"]:
		for node in get_tree().get_nodes_in_group(group):
			if not node is Node3D or not node.is_visible_in_tree(): continue
			if group=="orom_stone" and (node.held or node.linear_velocity.length()>0.5): continue
			if group=="orom_stone" and item_available.is_valid() and not item_available.call(node,player): continue
			if group=="orom_human" and node.get("state")==&"flee": continue
			if group in ["orom_human","orom_bird"] and actor_available.is_valid() and not bool(actor_available.call(node,player)): continue
			var reach:=0.85 if group=="orom_stone" else (4.5 if group=="orom_bird" else (2.45 if group=="orom_human" else 1.95))
			var score:=_visible_reachable(node,reach)
			if score>best:
				# Far, occluded and lower-scoring seats cannot win. Only a real
				# contender needs to walk the streamed resident claims. Execution
				# still validates fresh occupancy, including remote reservations.
				if group=="orom_seat" and not _seat_available(node): continue
				best=score
				target=node
	if target!=null:
		if target.is_in_group("orom_mechanism"):
			_publish("",target.action_for(player))
		elif target.is_in_group("orom_human"):
			if target.has_method("lending_offer") and not str(target.call("lending_offer")).is_empty():
				controls.context_icon="key"
				_publish("Иҷозати мошин",&"borrow_vehicle")
			else:
				controls.context_icon="talk"
				_publish("Суҳбат",&"talk")
		elif target.is_in_group("orom_bird"): _publish("Мушоҳида",&"observe")
		elif target.is_in_group("orom_seat"): _publish("Нишастан",&"sit")
		else: _publish("Гирифтан",&"pickup")
		return
	var at:=_water_touch_point()
	if at.is_finite():
		last_water_point=at
		_publish("Ламси об",&"water")
		return
	_publish("",&"")

func _water_touch_point() -> Vector3:
	var none:=Vector3(INF,INF,INF)
	if not player.enabled or not player.is_on_floor() or player.swimming or player.sitting: return none
	var eye:Vector3=player.camera.global_position
	var direction:Vector3=-player.camera.global_basis.z
	if direction.y>=-0.05: return none
	# Search only the ray segment inside the physical 85cm reach sphere, not
	# an arbitrary global y=0 plane. The stream surface slopes with its channel.
	var offset:=player.global_position-eye
	var middle:=offset.dot(direction)
	var discriminant:=0.85*0.85-(offset.length_squared()-middle*middle)
	if discriminant<0.0: return none
	var start:=maxf(0.0,middle-sqrt(discriminant))
	var finish:=middle+sqrt(discriminant)
	if finish<=start: return none
	var above:=-1.0
	for index in range(17):
		var distance:=lerpf(start,finish,float(index)/16.0)
		var at:=eye+direction*distance
		var level:float=player.water_surface_at(at.x,at.z)
		if not is_finite(level): above=-1.0;continue
		if at.y>level: above=distance;continue
		if above<0.0: continue
		var below:=distance
		for iteration in range(10):
			var t:=(above+below)*0.5
			var point:=eye+direction*t
			var surface:float=player.water_surface_at(point.x,point.z)
			if not is_finite(surface): return none
			if point.y>surface: above=t
			else: below=t
		at=eye+direction*((above+below)*0.5)
		at.y=player.water_surface_at(at.x,at.z)
		if _water_reachable(at,0.85) and _line_clear(eye,at): return at
		return none
	return none

func _water_reachable(at:Vector3,reach:float=0.95) -> bool:
	if not at.is_finite() or not player.enabled or not player.is_on_floor() or player.swimming or player.sitting: return false
	if player.global_position.distance_to(at)>reach: return false
	var level:float=player.water_surface_at(at.x,at.z)
	if not is_finite(level) or absf(at.y-level)>0.045: return false
	var ground:float=player.terrain_height.call(at.x,at.z) if player.terrain_height.is_valid() else player.global_position.y
	if ground>=level-0.08:
		# A deck returned by walk_height does not erase reachable water below it.
		var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.04,at-Vector3.UP*1.5,1|16)
		query.exclude=[player.get_rid()]
		var hit:=player.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty(): return false
		ground=hit.position.y
	return ground<level-0.08 and _line_clear(player.global_position+Vector3.UP,at)

func _publish(label:String,kind:StringName) -> void:
	action=kind
	controls.context_label=label
	controls.context_action=kind
	controls.queue_redraw()

func execute(kind:StringName) -> bool:
	if busy: return false
	refresh_context()
	if kind==&"secondary" and is_instance_valid(held):
		_set_hand_target(_placement_point())
		_start_action(&"place")
		return true
	if kind!=action or action.is_empty(): return false
	if target != null and target.is_in_group("orom_mechanism"):
		var mechanism := target
		if not mechanism.use(player,kind): return false
		performed.emit(kind,mechanism)
		refresh_context()
		return true
	match kind:
		&"pickup":
			if not target is RigidBody3D or not target.is_in_group("orom_stone"): return false
			pending_stone=target
			_set_hand_target(target.global_position)
			_start_action(&"pickup")
		&"throw": _start_action(&"throw")
		&"stand": player.stand_up()
		&"sit":
			if not _seat_available(target): return false
			player.sit_at(target.global_position,float(target.get_meta("facing",0.0)))
		&"water":
			pending_water=last_water_point
			_set_hand_target(pending_water)
			_start_action(&"touch")
		&"talk",&"observe",&"borrow_vehicle": performed.emit(kind,target)
		_: return false
	refresh_context()
	return true

func _set_hand_target(at:Vector3) -> void:
	if player.avatar!=null and player.avatar.has_method("set_interaction_target"):
		player.avatar.call("set_interaction_target",at)

func _start_action(kind:StringName) -> void:
	busy=true
	pending_action=kind
	if player.avatar!=null and player.avatar.has_signal("action_event") and bool(player.avatar.get("ready_for_animation")):
		player.avatar.call("play_action",String(kind))
	else:
		# Physics-only QA has no avatar; the shipped game uses animation events.
		_fallback_contact(kind)
	refresh_context()

func _fallback_contact(kind:StringName) -> void:
	var duration:float={&"pickup":0.85,&"throw":0.68,&"place":0.8,&"touch":1.15}[kind]
	await get_tree().create_timer(duration*0.58).timeout
	_animation_event(String(kind),"contact")
	await get_tree().create_timer(duration*0.42).timeout
	_animation_event(String(kind),"finished")

func _animation_event(kind:String,phase:String) -> void:
	if StringName(kind)!=pending_action: return
	if phase=="contact":
		if pending_action==&"pickup": _commit_pickup()
		elif pending_action in [&"throw",&"place"]: _commit_release(pending_action==&"throw")
		elif pending_action==&"touch" and _water_reachable(pending_water):
			last_water_point=pending_water
			performed.emit(&"water",null)
	elif phase=="finished":
		pending_action=&""
		pending_stone=null
		busy=false
		refresh_context()

func _placement_point() -> Vector3:
	var forward:=Vector3(-sin(player.yaw),0,-cos(player.yaw))
	var right:=Vector3(cos(player.yaw),0,-sin(player.yaw))
	var at:Vector3=player.global_position+forward*.48+right*.28
	var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.1,at-Vector3.UP*.8,1|4|16)
	query.exclude=[player.get_rid(),held.get_rid()]
	var hit:=player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and (hit.normal as Vector3).y>.55:
		return (hit.position as Vector3)+(hit.normal as Vector3)*.085
	return at+Vector3.UP*.16

func _commit_pickup() -> void:
	if player.avatar!=null and player.avatar.has_method("set_carrying"): player.avatar.call("set_carrying",false)
	if not is_instance_valid(pending_stone) or is_instance_valid(held) or not player.enabled or not player.is_on_floor(): return
	if player.global_position.distance_to(pending_stone.global_position)>0.95 or not _line_clear(player.global_position+Vector3.UP,pending_stone.global_position,pending_stone): return
	if pending_stone.held or pending_stone.linear_velocity.length()>0.8: return
	# A valid gaze is not physical contact. Recheck the evaluated palm at the
	# authored contact event; never teleport an out-of-reach stone into a hand.
	if player.avatar!=null and bool(player.avatar.get("ready_for_animation")):
		if hand_transform().origin.distance_to(pending_stone.global_position)>.12:return
	if item_available.is_valid() and not item_available.call(pending_stone,player): return
	held=pending_stone
	held.pick_up()
	held.global_transform=hand_transform()
	if player.avatar!=null and player.avatar.has_method("set_carrying"): player.avatar.call("set_carrying",true)
	performed.emit(&"pickup",held)

func _safe_release(desired:Transform3D) -> Transform3D:
	var start:Vector3=player.global_position+Vector3.UP*1.05
	var motion:=desired.origin-start
	var query:=PhysicsShapeQueryParameters3D.new()
	var sphere:=SphereShape3D.new()
	sphere.radius=0.075
	query.shape=sphere
	query.transform=Transform3D(Basis.IDENTITY,start)
	query.motion=motion
	query.collision_mask=1|4|8|16
	query.exclude=[player.get_rid(),held.get_rid()]
	var fractions:=player.get_world_3d().direct_space_state.cast_motion(query)
	if fractions.size()==2 and fractions[0]<1.0:
		desired.origin=start+motion*maxf(0.0,fractions[0]-0.02/maxf(motion.length(),0.001))
	return desired

func _commit_release(throwing:bool) -> void:
	if not is_instance_valid(held): return
	var forward:Vector3=-player.camera.global_basis.z
	var at:=_safe_release(hand_transform())
	var launch:=forward*12.0+Vector3.UP*1.7 if throwing else forward*0.25
	held.release(at,launch)
	performed.emit(&"throw" if throwing else &"place",held)
	held=null
	if player.avatar!=null and player.avatar.has_method("set_carrying"): player.avatar.call("set_carrying",false)

func capture_context_target() -> void:
	refresh_context()
	pinned_mechanism = target if action == &"vehicle_enter" else null

func execute_vehicle_press(hold: bool) -> bool:
	var saved := pinned_mechanism
	pinned_mechanism = null
	if not is_instance_valid(saved) or busy: return false
	refresh_context()
	if target != saved or action != &"vehicle_enter": return false
	if hold:
		if not saved.has_method("hold_use"): return false
		var used: bool = saved.hold_use(player)
		if used: performed.emit(&"vehicle_hold",saved)
		refresh_context()
		return used
	return execute(&"vehicle_enter")
