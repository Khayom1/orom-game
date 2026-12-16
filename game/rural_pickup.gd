extends "res://game/village_vehicle.gd"
## Original four-seat Dehqon utility pickup. Keeps the SUV seat/camera contract,
## with its own geometry, bottom-hinged tailgate and tuned loaded tyre physics.
const PickupDoor=preload("res://game/pickup_tailgate.gd")
const WorldLayout=preload("res://game/rural_layout.gd")
const PICKUP_MODEL="res://assets/rural_vehicle/rural_pickup.glb"
const EMPTY_MASS=2250.0
const MAX_CARGO_MASS=750.0
const PICKUP_RADIUS=.405
const PICKUP_REST=.56
const PICKUP_TRAVEL=.69
const PICKUP_ANCHORS=[Vector3(-.96,.18,-1.55),Vector3(.96,.18,-1.55),Vector3(-.96,.18,1.80),Vector3(.96,.18,1.80)]
const PICKUP_PIVOTS=[Vector3(-.943,.47,-.88),Vector3(.943,.47,-.88),Vector3(-.943,.47,.31),Vector3(.943,.47,.31),Vector3(0,.65,-.92),Vector3(0,.10,3.12)]
const CARGO_SLOTS=[Vector3(-.38,.15,1.87),Vector3(.38,.15,1.87),Vector3(-.38,.15,2.32),Vector3(.38,.15,2.32),Vector3(-.38,.15,2.77),Vector3(.38,.15,2.77)]
signal cargo_changed(items: Array, payload_kg: float)
var cargo_mass_kg:=0.0
var _cargo: Array[Dictionary]=[]
var _cargo_mesh: Mesh
var _cargo_view: MultiMeshInstance3D
var _cargo_colliders: Array[CollisionShape3D]=[]

func _ready() -> void:
	name=vehicle_id if not vehicle_id.is_empty() else "DehqonPickup"
	add_to_group("orom_vehicle")
	add_to_group("orom_owned_vehicle")
	add_to_group("orom_cargo_vehicle")
	set_meta("vehicle_kind","utility_pickup")
	collision_layer=16
	collision_mask=1|2|4|8|16
	mass=EMPTY_MASS
	center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass=Vector3(0,-.10,.08)
	inertia=Vector3(6100,6900,1650)
	continuous_cd=true
	can_sleep=false
	linear_damp=.045
	angular_damp=.70
	var physics_material:=PhysicsMaterial.new()
	physics_material.friction=.45
	physics_material.bounce=0
	physics_material_override=physics_material
	_add_box(Vector3(0,-.10,.32),Vector3(1.78,.22,5.50))
	_add_box(Vector3(0,.44,-1.64),Vector3(1.72,.46,1.28))
	_add_box(Vector3(0,1.21,.49),Vector3(1.57,.12,1.97))
	_add_box(Vector3(0,.78,1.50),Vector3(1.66,.80,.085))
	_add_box(Vector3(0,.05,2.33),Vector3(1.88,.16,1.55))
	_add_box(Vector3(0,.34,1.58),Vector3(1.78,.46,.075))
	for side in [-1,1]:
		_add_box(Vector3(side*.91,.70,.31),Vector3(.09,1.03,.09))
		_add_box(Vector3(side*.89,.72,1.43),Vector3(.10,1.05,.10))
		_add_box(Vector3(side*.94,.35,2.33),Vector3(.11,.50,1.55))
	_load_art()
	_create_audio()
	_repaint(self)
	for visual in find_children("*","MeshInstance3D",true,false):
		_shadow_nodes.append(visual)
		_shadow_modes.append(visual.cast_shadow)
	_apply_cargo(_cargo)
	_previous_position=global_position
	reset_controls()

func _load_art() -> void:
	if not ResourceLoader.exists(PICKUP_MODEL):
		push_error("Required original pickup model is missing: "+PICKUP_MODEL)
		return
	art=(load(PICKUP_MODEL) as PackedScene).instantiate()
	art.name="PickupArt"
	add_child(art)
	var crate:=_assembly("CargoCrate") as MeshInstance3D
	if crate!=null:
		_cargo_mesh=crate.mesh
		crate.get_parent().remove_child(crate)
		crate.free()
	for index in 6:
		var title: String=["DoorFL","DoorFR","DoorRL","DoorRR","Hood","Tailgate"][index]
		var moving:=_assembly(title)
		var door:=PickupDoor.new()
		door.name=title+"Hinge"
		add_child(door)
		doors.append(door)
		door.setup(self,index if index<4 else -1,&"door" if index<4 else (&"hood" if index==4 else &"tailgate"),PICKUP_PIVOTS[index],moving)
		door.hinge_changed.connect(_panel_moved)
	for title in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
		var wheel:=_assembly(title)
		if wheel!=null:
			wheel.reparent(self,false)
			wheels.append(wheel)
	steering_wheel=_assembly("Steering")
	for title in ["WiperL","WiperR"]:
		var wiper:=_assembly(title)
		if wiper!=null:wiper_nodes.append(wiper)
	_set_visibility_ranges(self)
	_create_lights()
	_create_gauges()
	_cargo_view=MultiMeshInstance3D.new()
	_cargo_view.name="SecuredCargo"
	_cargo_view.visibility_range_end=48
	add_child(_cargo_view)

func _repaint(node: Node) -> void:
	if node is MeshInstance3D and node.mesh!=null:
		for surface in node.mesh.get_surface_count():
			var mat:=node.get_active_material(surface) as StandardMaterial3D
			if mat!=null and mat.resource_name=="Utility enamel":
				if _paint_material==null:
					_paint_material=mat.duplicate()
					_paint_material.albedo_color=paint_color
				node.set_surface_override_material(surface,_paint_material)
	for child in node.get_children():_repaint(child)

func _create_audio() -> void:
	for title in ["engine","tyres","latch","open","horn"]:
		var path: String="res://assets/rural_vehicle/audio/%s.ogg"%title
		if ResourceLoader.exists(path):_effect_streams[title]=load(path)
	engine_sound=_audio_source(Vector3(0,.15,-1.5),34)
	tyre_sound=_audio_source(Vector3(0,-.2,.2),22)
	effect_sound=_audio_source(Vector3.ZERO,25)
	if _effect_streams.has("engine"):
		engine_sound.stream=_effect_streams.engine
		engine_sound.stream.loop=true
	if _effect_streams.has("tyres"):
		tyre_sound.stream=_effect_streams.tyres
		tyre_sound.stream.loop=true

func _update_visuals(delta: float) -> void:
	# Base replica spin uses SUV radius. Correct only that display increment;
	# authoritative pickup wheel spin comes from its actual contact patch speed.
	if not network_authority and _remote_valid:
		for i in 4:wheel_spins[i]-=speed_mps*delta*(1.0/PICKUP_RADIUS-1.0/WHEEL_RADIUS)
	super._update_visuals(delta)
	for i in wheels.size():
		wheels[i].position=PICKUP_ANCHORS[i]-Vector3.UP*(PICKUP_REST-compression[i])

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not network_authority:return
	var dt:=state.step
	var axis:=state.transform.basis.orthonormalized()
	var up:=axis.y
	speed_mps=state.linear_velocity.dot(-axis.z)
	var have_driver:=occupants.has(0) and is_instance_valid(occupants[0])
	var active:=engine_running and not streaming_blocked and (have_driver or allow_unoccupied_input)
	var pedal:=throttle if active else 0.0
	var brake:=maxf(brake_input,0.0 if active else 1.0)
	if absf(speed_mps)>.75 and signf(pedal)*signf(speed_mps)<0:
		brake=maxf(brake,absf(pedal));pedal=0
	var speed_limit:=16.0 if pedal>=0 else 4.5
	var drive_force:=pedal*7300.0*clampf(1.0-pow(absf(speed_mps)/speed_limit,2),0,1)
	var maximum_angle:=lerpf(.52,.26,clampf(absf(speed_mps)/16.0,0,1))
	steering_angle=move_toward(steering_angle,-steering_input*maximum_angle,dt*1.55)
	if absf(pedal)>.01:sleeping=false
	for i in 4:
		var anchor: Vector3=state.transform*PICKUP_ANCHORS[i]
		var query:=PhysicsRayQueryParameters3D.create(anchor,anchor-up*(PICKUP_TRAVEL+PICKUP_RADIUS),1|16)
		query.exclude=[get_rid()]
		for door in doors:query.exclude.append(door.leaf.get_rid())
		var hit:=get_world_3d().direct_space_state.intersect_ray(query)
		wheel_contacts[i]=not hit.is_empty() and (hit.normal as Vector3).dot(up)>.18
		if not wheel_contacts[i]:
			compression[i]=-.12
			_tyre_shear[i]=Vector3.ZERO
			_tyre_contact_previous[i]=Vector3(INF,INF,INF)
			continue
		var normal: Vector3=hit.normal
		var contact: Vector3=hit.position
		var spring_length:=clampf(anchor.distance_to(contact)-PICKUP_RADIUS,.08,PICKUP_TRAVEL)
		compression[i]=PICKUP_REST-spring_length
		var offset:=contact-state.transform.origin
		var patch_velocity:=state.get_velocity_at_local_position(offset)
		var spring_rate:=50000.0 if i<2 else 60000.0
		var length_rate := _suspension_length_rate(patch_velocity, up, normal)
		var load:=clampf(compression[i]*spring_rate-length_rate*4700,0,28000)
		state.apply_force(up*load,anchor-state.transform.origin)
		var forward: Vector3=(axis*Vector3.FORWARD.rotated(Vector3.UP,steering_angle if i<2 else 0.0)).slide(normal).normalized()
		var right:=forward.cross(normal).normalized()
		var longitudinal_speed:=patch_velocity.dot(forward)
		var lateral_speed:=patch_velocity.dot(right)
		var surface: StringName=WorldLayout.surface(contact)
		contact_surfaces[i]=surface
		var rolling:=115.0 if surface==&"gravel" else (255.0 if surface==&"sand" else 165.0)
		# Static tyre demand also balances the contact-plane external force;
		# otherwise a braked truck needs a persistent downhill slip to hold.
		var patch_external:=state.total_gravity*(mass*.25)+up*load
		var shear:=_contact_shear_force(i,contact,patch_velocity,normal,forward,brake,dt)
		var longitudinal:=drive_force*.25-clampf(longitudinal_speed*1200,-rolling,rolling)
		var brake_demand:=longitudinal_speed*mass*.25/maxf(dt,.001)+patch_external.dot(forward)+longitudinal+shear.dot(forward)
		longitudinal-=clampf(brake_demand,-brake*5400,brake*5400)
		var lateral: float=-lateral_speed*mass*1.75-patch_external.dot(right)-shear.dot(right)
		var force_pair:=Vector2(lateral,longitudinal).limit_length(load*maxf(up.dot(normal),0.0)*surface_grip(surface))
		state.apply_force(right*force_pair.x+forward*force_pair.y,offset)
		wheel_spins[i]-=longitudinal_speed/PICKUP_RADIUS*dt
	state.apply_central_force(-state.linear_velocity*state.linear_velocity.length()*1.36)
	for axle in [0,2]:
		if wheel_contacts[axle] and wheel_contacts[axle+1]:
			var transfer: float=(compression[axle]-compression[axle+1])*7600.0
			state.apply_force(-up*transfer,axis*PICKUP_ANCHORS[axle])
			state.apply_force(up*transfer,axis*PICKUP_ANCHORS[axle+1])

func cargo_manifest() -> Array[Dictionary]:
	return _cargo.duplicate(true)

func cargo_accessible(actor: Node3D) -> bool:
	return is_instance_valid(actor) and doors.size()==6 and movement_speed()<.25 and doors[5].fraction>.92 and actor.global_position.distance_to(doors[5].interaction_point())<2.8 and can_guest_board(actor)

func _decode_cargo(items: Variant) -> Dictionary:
	if not items is Array or items.size()>6:return {"ok":false}
	var normalized: Array[Dictionary]=[]
	var slots: Dictionary={}
	var ids: Dictionary={}
	var total:=0.0
	for item in items:
		if not item is Dictionary:return {"ok":false}
		var slot: Variant=item.get("slot")
		var kg: Variant=item.get("mass_kg")
		var id: Variant=item.get("item_id")
		var label: Variant=item.get("label","")
		if not slot is int or slot<0 or slot>=6 or slots.has(slot):return {"ok":false}
		if not (kg is int or kg is float) or not is_finite(float(kg)) or float(kg)<=0 or float(kg)>250:return {"ok":false}
		if not id is String or id.is_empty() or id.length()>64 or ids.has(id):return {"ok":false}
		if not label is String or label.length()>80:return {"ok":false}
		total+=float(kg)
		if total>MAX_CARGO_MASS:return {"ok":false}
		slots[slot]=true;ids[id]=true
		normalized.append({"slot":int(slot),"item_id":str(id),"label":str(label),"mass_kg":float(kg)})
	normalized.sort_custom(func(a,b):return a.slot<b.slot)
	return {"ok":true,"items":normalized}

func set_cargo_manifest(items: Array, actor: Node3D=null) -> bool:
	if not network_authority or movement_speed()>=.25 or doors.size()!=6 or doors[5].fraction<=.92:return false
	if actor!=null and not cargo_accessible(actor):return false
	var decoded:=_decode_cargo(items)
	if not decoded.ok:return false
	_apply_cargo(decoded.items)
	return true

## Only the host's saved world state / accepted server snapshot calls this.
## It validates content but does not require reenacting an old loading action.
func restore_cargo_manifest(items: Array) -> bool:
	var decoded:=_decode_cargo(items)
	if not decoded.ok:return false
	_apply_cargo(decoded.items)
	return true

func _apply_cargo(items: Array) -> void:
	_wake()
	_cargo.assign(items.duplicate(true))
	cargo_mass_kg=0.0
	var weighted:=Vector3(0,-.10,.08)*EMPTY_MASS
	for item in _cargo:
		cargo_mass_kg+=float(item.mass_kg)
		weighted+=(CARGO_SLOTS[int(item.slot)]+Vector3.UP*.215)*float(item.mass_kg)
	mass=EMPTY_MASS+cargo_mass_kg
	center_of_mass=weighted/mass
	inertia=Vector3(6100+cargo_mass_kg*2.0,6900+cargo_mass_kg*2.0,1650+cargo_mass_kg*.4)
	if _cargo_view!=null and _cargo_mesh!=null:
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.mesh=_cargo_mesh
		instances.instance_count=_cargo.size()
		for collider in _cargo_colliders:
			collider.set_deferred("disabled",true)
			collider.queue_free()
		_cargo_colliders.clear()
		for i in _cargo.size():
			var at: Vector3=CARGO_SLOTS[int(_cargo[i].slot)]
			instances.set_instance_transform(i,Transform3D(Basis.IDENTITY,at))
			var collision:=CollisionShape3D.new()
			var shape:=BoxShape3D.new()
			shape.size=Vector3(.56,.43,.41)
			collision.shape=shape
			collision.position=at+Vector3.UP*.215
			add_child(collision)
			_cargo_colliders.append(collision)
		_cargo_view.multimesh=instances
		_cargo_view.visible=not _cargo.is_empty()
	cargo_changed.emit(cargo_manifest(),cargo_mass_kg)

func ownership_info() -> Dictionary:
	var result:=super.ownership_info()
	result.vehicle_kind="utility_pickup"
	result.cargo_capacity_kg=MAX_CARGO_MASS
	result.cargo_mass_kg=cargo_mass_kg
	return result

func telemetry() -> Dictionary:
	var result:=super.telemetry()
	result.vehicle_kind="utility_pickup"
	result.mass_kg=mass
	result.cargo_mass_kg=cargo_mass_kg
	result.cargo_slots=_cargo.size()
	result.wheelbase_m=3.35
	return result

func get_network_state() -> Dictionary:
	var result:=super.get_network_state()
	result.cargo=cargo_manifest()
	return result

func apply_network_state(snapshot: Dictionary, delta:=0.0) -> void:
	if network_authority:return
	var decoded:=_decode_cargo(snapshot.get("cargo",[]))
	if not decoded.ok:return
	var values: Variant=snapshot.get("transform")
	if not values is Array or values.size()!=12:return
	for value in values:
		if not (value is int or value is float) or not is_finite(float(value)):return
	var axis:=Basis(Vector3(values[0],values[1],values[2]),Vector3(values[3],values[4],values[5]),Vector3(values[6],values[7],values[8]))
	if absf(axis.determinant())<.5 or not WorldLayout.contains_position(Vector3(values[9],values[10],values[11])):return
	super.apply_network_state(snapshot,delta)
	if _remote_valid and decoded.items!=_cargo:_apply_cargo(decoded.items)
