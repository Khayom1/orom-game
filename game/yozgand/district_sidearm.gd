extends Node
## Optional offline interaction. Fictional game charges and decorative scene
## props only: this controller has no character/vehicle damage or network API.
const View = preload("res://game/yozgand/props/compact_sidearm_view.gd")
const StockProps = preload("res://game/yozgand/props/curated_breakables.gd")
const CAPACITY := 6 # Game balance, not a replica specification.
const PROP_INTERACTION_DISTANCE := 18.0
enum Phase { HOLSTERED, DRAWING, READY, EMPTY_PAUSE, RELOADING, LOWERING }

var session: CanvasLayer
var view: Node3D
var loose_cargo: Node3D
var decorative_props: Node3D
var punch=preload("res://game/yozgand/solo_punch.gd").new()
var phase := Phase.HOLSTERED
var charges := CAPACITY
var aimed := false
var _normal_fov := 65.0
var _pending_tap := false
var _cooldown := 0.0
var _anchors_valid := false

func setup(owner:CanvasLayer)->void:
	session=owner
	if not session.primary or not session.lan_role.is_empty():return
	decorative_props=StockProps.new()
	decorative_props.name="DistrictCuratedProps"
	session.world.add_child(decorative_props)
	loose_cargo=preload("res://game/yozgand/props/solo_loose_cargo.gd").new()
	loose_cargo.name="DistrictLooseCargo"
	session.world.add_child(loose_cargo)
	session.fleet.occupant_changed.connect(func(_in_car:bool):refresh_availability())
	_anchors_valid=true
	refresh_availability()
	set_physics_process(false)

func _available()->bool:
	return _anchors_valid and session.primary and session.lan_role.is_empty() and not session.game._loading and session.game.mount_stage=="ready" and session.visible and session.visitor.enabled and not session.visitor.swimming and not session.visitor.sitting and not session._app_paused and session._app_focused and session.visit_controls.enabled and not session.visit_controls.menu_open and session.visit_controls.hud_visible and not session.handset.is_out() and not session.fleet.aboard and session.viewport.get_camera_3d()==session.visitor.camera

func refresh_availability()->void:
	if not _anchors_valid:return
	if not _available():
		if phase!=Phase.HOLSTERED or punch.active():interrupt()
	_sync_hud()

func _sync_hud()->void:
	var c:Control=session.visit_controls
	var enabled:=_available()
	c.set_prop_hud(enabled, enabled and phase in [Phase.READY,Phase.EMPTY_PAUSE,Phase.RELOADING], enabled and phase==Phase.READY, charges,phase in [Phase.EMPTY_PAUSE,Phase.RELOADING],aimed,enabled and phase==Phase.HOLSTERED)

func _ensure_view()->void:
	if is_instance_valid(view):return
	view=View.new()
	view.name="HandheldPropView"
	# The actual actor's eye pivot, NOT the chase camera: same world geometry
	# follows the character in third-person and stays in frame in first-person.
	session.visitor.pivot.add_child(view)
	view.draw_finished.connect(_draw_finished)
	view.reload_finished.connect(_reload_finished)
	view.holster_finished.connect(_holster_finished)

func input_action(action:StringName)->bool:
	if action not in [&"solo_punch",&"prop_icon",&"prop_use",&"prop_aim",&"prop_refill"]:return false
	if not _available():
		refresh_availability()
		return true
	match action:
		&"solo_punch":
			if phase==Phase.HOLSTERED and not punch.active():
				punch.start()
				set_physics_process(true)
		&"prop_icon":
			if punch.active():punch.cancel(session.visitor)
			if phase==Phase.HOLSTERED:
				_ensure_view()
				phase=Phase.DRAWING
				session.visitor.avatar.accessory_contact=Callable(view,"wrist_attachment_world")
				view.draw_prop()
				set_physics_process(true)
			elif phase!=Phase.LOWERING:
				_pending_tap=false
				_set_aim(false)
				phase=Phase.LOWERING
				view.holster_prop()
		&"prop_aim":
			if phase==Phase.READY:_set_aim(not aimed)
		&"prop_use":
			if phase==Phase.READY and _cooldown<=0.0 and not _pending_tap:
				if charges>0:_pending_tap=true
				else:_begin_reload()
		&"prop_refill":
			if phase==Phase.READY and charges<CAPACITY and not _pending_tap:_begin_reload()
	_sync_hud()
	return true

func _set_aim(value:bool)->void:
	if aimed==value:return
	var cam:Camera3D=session.visitor.camera
	if value:_normal_fov=cam.fov
	aimed=value
	# Slight framing change only. Never change current camera or its mode.
	cam.fov=maxf(35.0,_normal_fov*.90) if aimed else _normal_fov
	view.set_aimed(value)
	_sync_hud()

func _draw_finished()->void:
	if phase!=Phase.DRAWING:return
	if not _available():interrupt();return
	phase=Phase.READY
	if charges==0:_begin_reload()
	_sync_hud()

func _begin_reload()->void:
	if phase not in [Phase.READY,Phase.EMPTY_PAUSE] or charges>=CAPACITY:return
	_set_aim(false)
	phase=Phase.RELOADING
	view.play_reload()
	_sync_hud()

func _reload_finished()->void:
	if phase!=Phase.RELOADING:return
	if not _available():interrupt();return
	charges=CAPACITY
	phase=Phase.READY
	_sync_hud()

func _holster_finished()->void:
	if phase==Phase.LOWERING:interrupt()

func interrupt()->void:
	_set_aim(false)
	phase=Phase.HOLSTERED
	punch.cancel(session.visitor)
	_pending_tap=false
	_cooldown=0.0
	session.visitor.avatar.accessory_contact=Callable()
	if is_instance_valid(view):view.reset_hidden()
	set_physics_process(false)
	_sync_hud()

func _physics_process(delta:float)->void:
	if not _available():interrupt();return
	if punch.active():
		punch.tick(delta,session,decorative_props)
		if not punch.active():set_physics_process(false)
		return
	_cooldown=maxf(0.0,_cooldown-delta)
	if phase==Phase.EMPTY_PAUSE and _cooldown<=0.0:_begin_reload();return
	if not _pending_tap or phase!=Phase.READY:return
	_pending_tap=false
	charges-=1
	_cooldown=.19
	view.play_shot()
	_touch_decor()
	if charges==0:
		phase=Phase.EMPTY_PAUSE
		_set_aim(false)
	_sync_hud()

func _touch_decor()->void:
	var actor:CharacterBody3D=session.visitor
	var cam:Camera3D=actor.camera
	var space:=cam.get_world_3d().direct_space_state
	var eye:=cam.global_position
	var aim:Vector3=eye-cam.global_basis.z.normalized()*PROP_INTERACTION_DISTANCE
	var excluded:Array[RID]=[actor.get_rid()]
	var pick:=PhysicsRayQueryParameters3D.create(eye,aim,0xffffffff,excluded)
	pick.hit_from_inside=true
	var hit:=space.intersect_ray(pick)
	var prop:=hit.get("collider") as CollisionObject3D
	if prop==null:return
	var ceramic:=prop.is_in_group(&"orom_curated_breakable") and decorative_props.is_ancestor_of(prop) and prop.has_method(&"try_break_prop")
	var cargo:=prop.is_in_group(&"orom_solo_reactive") and loose_cargo.is_ancestor_of(prop) and prop.has_method(&"apply_solo_impact")
	var pane:bool=prop.is_in_group(&"orom_solo_window") and session.world.is_ancestor_of(prop) and prop.has_method(&"is_pane_shape") and bool(prop.call(&"is_pane_shape",int(hit.get("shape",-1))))
	if not ceramic and not cargo and not pane:return
	# A chase camera can peek around a fence; do not activate through that
	# obstruction. No iterative rays through objects and no material inference.
	var start:Vector3=actor.pivot.global_position
	var finish:Vector3=hit.position
	var to_prop:=finish-start
	if to_prop.length_squared()<.0001 or to_prop.length_squared()>PROP_INTERACTION_DISTANCE*PROP_INTERACTION_DISTANCE:return
	var near_pick:=PhysicsRayQueryParameters3D.create(start,finish+to_prop.normalized()*.025,0xffffffff,excluded)
	near_pick.hit_from_inside=true
	var near_hit:=space.intersect_ray(near_pick)
	if near_hit.get("collider")!=prop:return
	if pane:
		if int(near_hit.get("shape",-1))==int(hit.get("shape",-1)):prop.call(&"contact",&"arcade",int(near_hit.shape))
	elif ceramic:prop.try_break_prop()
	else:prop.call(&"apply_solo_impact",&"arcade",to_prop.normalized(),.78)
