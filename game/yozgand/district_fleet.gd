extends Node3D
## One controllable district driver, 23 parked bodies. Does not use the
## old coast, change its save, or run the prototype's LAN/yard scene.
signal occupant_changed(aboard:bool)
const Vehicle=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
const Roster=preload("res://game/yozgand/district_fleet_roster.json")
const MODELS:={"opel_astra_g":"Opel Astra G","mercedes_s_class_1999":"Mercedes S320","lada_niva_4x4":"Niva 4×4","toyota_prado_120":"Prado 120","vaz_2107":"ВАЗ‑2107","vaz_2110":"ВАЗ‑2110","vaz_2106":"ВАЗ‑2106","daewoo_nexia":"Daewoo Nexia"}
const WORLD_MASK:=1|2|4|8|16
const LAND_MASK:=1
var cars:Array[RigidBody3D]=[]
var failures:Array[String]=[]
var parking_ready:=false
var aboard:=false
var selected:RigidBody3D
var current:RigidBody3D
var actor:CharacterBody3D
var controls:Control
var land:Node3D
var session:CanvasLayer
var camera:Camera3D
var condition:=Condition.new()
var visual:RefCounted
var _index:=0
var _slots:Array=[]
var _look:=Vector2.ZERO
var _facing_snapshot:=0.
var _first_person:=false
var _paused:=false
var _saved:Transform3D
var _bad_ticks:=0
var _interior:=false
var _alert:Label
var _notice:=0.
var _lod_step:=0

func setup(owner:CanvasLayer,world:Node3D,player:CharacterBody3D,hud:Control,layer:Control)->void:
	session=owner;land=world;actor=player;controls=hud
	_alert=Label.new()
	_alert.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_alert.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_alert.add_theme_color_override("font_color",Color("fff0d1"))
	_alert.add_theme_color_override("font_shadow_color",Color("11231f"))
	_alert.add_theme_constant_override("shadow_offset_y",2)
	layer.add_child(_alert)
	_alert.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_alert.offset_left=-245.;_alert.offset_right=245.;_alert.offset_top=-65.;_alert.offset_bottom=-30.
	_alert.hide()
	var parking:=load("res://game/yozgand/district_fleet_parking.json") as JSON
	var art:=load("res://game/yozgand/fleet/runtime/stage/stage_visual.gd") as Script
	if parking==null or art==null or not parking.data is Dictionary:
		failures.append("district fleet resources")
		parking_ready=true
		return
	_slots=parking.data.get("slots",[])
	if _slots.size()!=Roster.data.vehicles.size() or _slots.size()!=24:
		failures.append("district stall count")
		parking_ready=true
		return
	visual=art.new()

func tick(delta:float,legacy:Node)->void:
	if not parking_ready:
		if _index<_slots.size():
			_place(_index)
			_index+=1
		else:parking_ready=true
	_lod_step+=1
	if _lod_step>=12:
		_lod_step=0
		var eye:=actor.global_position
		if is_instance_valid(camera) and aboard:eye=camera.global_position
		for car in cars:
			car.far_visual(car!=current and eye.distance_squared_to(car.global_position)>26.0*26.0)
	if aboard:
		_drive(delta)
	elif (not is_instance_valid(legacy) or not legacy.aboard and legacy._phase>=2):
		_update_near(is_instance_valid(legacy))
	_notice=maxf(0.,_notice-delta)
	_alert.visible=_notice>0. and controls.hud_visible and not controls.menu_open

func _ground(xz:Vector2,excluded:Array[RID]=[])->Dictionary:
	var height:float=land.visit_floor_at(xz.x,xz.y)
	if not is_finite(height):return {}
	var q:=PhysicsRayQueryParameters3D.create(Vector3(xz.x,height+1.8,xz.y),Vector3(xz.x,height-1.8,xz.y),LAND_MASK,excluded)
	var hit:=get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.normal.y<.94 or absf(hit.position.y-height)>.45:return {}
	return hit

func _place(i:int)->void:
	var slot:Dictionary=_slots[i]
	var row:Dictionary=Roster.data.vehicles[i]
	var p:=Vector2(float(slot.x),float(slot.z))
	var yaw:=deg_to_rad(float(slot.yaw_deg))
	var upright:=Basis(Vector3.UP,yaw)
	var spec:=Catalog.get_spec(row.model_key)
	var dims:Vector3=spec.dims
	if not p.is_finite() or not land.valid_visit_position(Vector3(p.x,0,p.y)) or p.distance_to(Vector2(actor.global_position.x,actor.global_position.z))<4.:
		failures.append(row.instance_id+": position")
		return
	var centre:=_ground(p)
	if centre.is_empty():
		failures.append(row.instance_id+": ground")
		return
	for car in cars:
		if car.global_position.distance_to(Vector3(p.x,centre.position.y,p.y))<3.0:
			failures.append(row.instance_id+": spacing")
			return
	var basis:=Basis.looking_at((-upright.z).slide(centre.normal).normalized(),centre.normal)
	# Verify the actual full hull corners sit on the same local surface.
	for a in [-1.,1.]:
		for b in [-1.,1.]:
			var offset:=basis*Vector3(a*dims.x*.52,0,b*dims.z*.52)
			var under:=_ground(p+Vector2(offset.x,offset.z))
			if under.is_empty() or absf(under.position.y-(centre.position.y+offset.y))>.30:
				failures.append(row.instance_id+": wheel support")
				return
	var box:=BoxShape3D.new()
	box.size=Vector3(dims.x+.24,dims.y-.14,dims.z+.32)
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=box
	var seat_origin:Vector3=centre.position
	q.transform=Transform3D(basis,seat_origin+basis.y*(dims.y*.5+.14))
	q.collision_mask=WORLD_MASK
	q.exclude=[actor.get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
		failures.append(row.instance_id+": blocked parking stall")
		return
	var car:=Vehicle.new()
	if not car.init_stage(row,visual,condition):
		car.free()
		failures.append(row.instance_id+": model/trim")
		return
	# Slot is at the authored visual midpoint; the mass datum is not always centred.
	car.position=seat_origin-basis*car.get_visual_datum_local_m()+basis.y*.016
	car.basis=basis
	car.collision_layer=16
	car.collision_mask=WORLD_MASK
	car.road_query_mask=LAND_MASK
	car.freeze_mode=RigidBody3D.FREEZE_MODE_STATIC
	car.freeze=true
	car.set_meta("map_name",MODELS[row.model_key])
	car.set_meta("initial_slot",i)
	car.set_meta("hull_dims",dims)
	add_child(car)
	car.set_process(false)
	cars.append(car)
	car.far_visual(true)

func _update_near(legacy_exists:bool)->void:
	selected=null
	if controls.menu_open or controls.phone_focus:
		if controls.context_action==&"district_vehicle_enter":_context(&"","")
		return
	if legacy_exists and controls.context_action==&"vehicle_enter":return
	var nearest:=2.45*2.45
	for car in cars:
		if actor.global_position.distance_squared_to(car.global_position)>18.:continue
		var door:=_exit_point(car,-1.0)
		var d:=actor.global_position.distance_squared_to(door)
		if d<nearest and absf(actor.global_position.y-door.y)<1.60:
			nearest=d;selected=car
	if selected!=null:
		_context(&"district_vehicle_enter","Савор: "+str(selected.get_meta("map_name")))
	elif controls.context_action==&"district_vehicle_enter":
		_context(&"","")

func _context(action:StringName,label:String)->void:
	if controls.context_action==action and controls.context_label==label:return
	controls.context_action=action;controls.context_label=label;controls.context_icon="hand";controls.queue_redraw()

func _exit_point(car:RigidBody3D,side:float)->Vector3:
	var dims:Vector3=car.get_meta("hull_dims")
	var seat:Vector3=car.seat_marker_local()
	var ground_local:Vector3=car.get_visual_datum_local_m()
	return car.to_global(Vector3(side*(dims.x*.5+.63),ground_local.y,seat.z))

func input_action(action:StringName)->bool:
	if not aboard:
		if action==&"district_vehicle_enter" and is_instance_valid(selected):
			_board(selected)
			return true
		return false
	if action==&"exit_vehicle":
		_leave()
		return true
	if action==&"camera":
		_interior=not _interior
		return true
	if action==&"phone":
		_message("Барои истифодаи телефон аввал аз мошин фароед.")
		return true
	return false

func pause_inputs(paused:bool)->void:
	if paused==_paused:return
	_paused=paused
	if is_instance_valid(current) and paused:
		current.request_control(0.,1.,0.,true,0.)

func _message(s:String)->void:
	_alert.text=s;_notice=3.

func _board(car:RigidBody3D)->void:
	if controls.menu_open or controls.phone_focus or aboard:return
	if is_instance_valid(session.handset):session.handset.pocket()
	current=car
	current.far_visual(false)
	current.freeze=false
	current.sleeping=false
	current.set_process(true)
	_saved=current.global_transform
	_bad_ticks=0;_look=Vector2.ZERO;_interior=false
	_first_person=actor.first_person
	_facing_snapshot=actor.yaw
	actor.reset_motion();actor.stand_up()
	actor.enabled=false
	actor.collision_shape.set_deferred("disabled",true)
	actor.avatar.set_first_person(false)
	aboard=true
	controls.vehicle_mode=true;controls.driver_controls=true;controls.reverse_selected=false
	_context(&"","")
	controls.reset_input();controls.queue_redraw()
	if not is_instance_valid(camera):
		camera=Camera3D.new()
		camera.name="DistrictFleetCamera";camera.near=.075;camera.far=5200.
		add_child(camera)
	_update_camera(1.)
	camera.make_current()
	occupant_changed.emit(true)
	_message(str(current.get_meta("map_name")))

func _leave()->void:
	if not aboard or current.linear_velocity.length()>.70 or current.global_basis.y.dot(Vector3.UP)<.70:
		_message("Пеш аз фаромадан мошинро боздоред.");return
	var at:=Vector3.INF
	for side in [-1.,1.]:
		var point:=_exit_point(current,side)
		var hit:=_ground(Vector2(point.x,point.z),[actor.get_rid(),current.get_rid()])
		if hit.is_empty():continue
		var capsule:=CapsuleShape3D.new();capsule.radius=.28;capsule.height=1.68
		var q:=PhysicsShapeQueryParameters3D.new();q.shape=capsule
		q.transform.origin=hit.position+Vector3.UP*.88
		q.collision_mask=WORLD_MASK;q.exclude=[actor.get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(q,1).is_empty() and land.valid_visit_position(hit.position):
			at=hit.position+Vector3.UP*.04;break
	if not at.is_finite():
		_message("Барои фаромадан ҷои бехатар нест.");return
	current.request_control(0.,1.,0.,true,0.)
	current.linear_velocity=Vector3.ZERO;current.angular_velocity=Vector3.ZERO
	current.freeze=true;current.set_process(false)
	actor.global_position=at;actor.last_safe_position=at
	actor.yaw=current.global_rotation.y
	actor.enabled=true;actor.first_person=_first_person
	actor.avatar.set_first_person(_first_person)
	actor.avatar.position=Vector3.ZERO
	actor.collision_shape.set_deferred("disabled",false)
	actor.reset_motion();actor.camera.make_current()
	controls.vehicle_mode=false;controls.driver_controls=false;controls.reverse_selected=false
	controls.reset_input();controls.queue_redraw()
	current=null;aboard=false;occupant_changed.emit(false)

func _drive(delta:float)->void:
	var at:=current.global_position
	var forward:Vector3=-current.global_basis.z
	actor.global_position=current.to_global(current.seat_marker_local())
	actor.yaw=atan2(-forward.x,-forward.z)
	actor.avatar.update_motion(delta,Vector3.ZERO,true,false,true,actor.yaw,_interior)
	var speed:Vector3=current.linear_velocity
	var ahead:=at+Vector3(speed.x,0,speed.z)*.46
	var valid:bool=land.valid_visit_position(ahead)
	var floor_y:float=land.visit_floor_at(at.x,at.z)
	var fallen:bool=(is_finite(floor_y) and at.y<floor_y-3.) or current.global_basis.y.dot(Vector3.UP)<.35
	var axes:Vector3=controls.drive_input()
	var brake:bool=_paused or controls.menu_open or not valid or fallen
	if brake:axes=Vector3(0,0,1)
	current.request_control(axes.x,axes.z,axes.y,brake,0.)
	var grounded:int=0
	for row:Dictionary in current.get_telemetry().get("wheels",[]):
		if row.get("grounded",false):grounded+=1
	if grounded>=3 and valid and not fallen:_saved=current.global_transform
	_bad_ticks=_bad_ticks+1 if fallen or not land.valid_visit_position(at) else 0
	if _bad_ticks>=120:
		current.global_transform=_saved
		current.linear_velocity=Vector3.ZERO;current.angular_velocity=Vector3.ZERO
		current.resume_after_recovery(_saved.origin)
		_bad_ticks=0
		_message("Мошин ба ҷои бехатар баргашт.")
	_update_camera(delta)

func _update_camera(delta:float)->void:
	var look:Vector2=controls.consume_look()*actor.sensitivity
	_look.x=clampf(_look.x-look.x*.0022,-1.18,1.18)
	_look.y=clampf(_look.y-look.y*.0022,-.48,.48)
	var basis:=Basis(Vector3.UP,current.global_rotation.y)
	if _interior:
		camera.global_transform=Transform3D(basis*Basis(Vector3.UP,_look.x)*Basis(Vector3.RIGHT,_look.y),current.to_global(current.seat_marker_local()+Vector3(0,.62,-.13)))
	else:
		var center:Vector3=current.global_position+Vector3.UP*.67
		var want:=center+basis*Vector3(0,1.86-_look.y*2.,5.72).rotated(Vector3.UP,_look.x)
		var q:=PhysicsRayQueryParameters3D.create(center,want,WORLD_MASK,[current.get_rid(),actor.get_rid()])
		var hit:=get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():want=hit.position+hit.normal*.18
		if want.distance_squared_to(center)>.025:camera.global_transform=Transform3D(Basis.looking_at(center-want,Vector3.UP),want)
	camera.fov=71. if not _interior else 77.
