extends RefCounted
## Private Solo fleet. No per-frame search: only a queued handset order asks
## the real physics world to validate a bounded, off-road delivery space.
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Roster=preload("res://game/yozgand/district_fleet_roster.json")
const RURAL=preload("res://game/yozgand/district_rural_player.gd")
const NEXIA=preload("res://game/yozgand/district_nexia_player.gd")
const BMW=preload("res://game/yozgand/bmw_m5_cs.gd")
const PORSCHE_PATH="res://game/yozgand/porsche_911_gt3_rs.gd"
const COOLDOWN_MS:=5000
const MASK:=1|2|4|8|16|32|64|128
const RINGS:=[5.5,8.5,12.,16.,21.]
var fleet:Node
var pending:=""
var status:=""
var next_request:=0
var _box:=BoxShape3D.new()
var _query:=PhysicsShapeQueryParameters3D.new()
var _walker:=CapsuleShape3D.new()
var _walk_query:=PhysicsShapeQueryParameters3D.new()

func setup(owner:Node)->void:
	fleet=owner
	_query.shape=_box
	_query.collision_mask=MASK
	_walker.radius=.27;_walker.height=1.74
	_walk_query.shape=_walker;_walk_query.collision_mask=1|4|8|16
	status="Мошинро интихоб кунед." if enabled() else "Дар шабака ҳар бозингар як мошин дорад. Фармоиш мошини пешинаашро иваз мекунад."

func enabled()->bool:
	return is_instance_valid(fleet) and fleet.lan_role.is_empty() and bool(fleet.session.primary)

func can_request()->bool:
	return enabled() or (is_instance_valid(fleet) and fleet.has_method("lan_order_slot") and fleet.lan_order_slot()>=0)

func _order_target(row:Dictionary)->RigidBody3D:
	return owned(row.instance_id) if enabled() else fleet.cars[fleet.lan_order_slot()]

func rows()->Array[Dictionary]:
	var options:Array[Dictionary]=[Roster.data.vehicles[0].duplicate(true),Roster.data.vehicles[2].duplicate(true),BMW.ROW.duplicate(true)]
	# A Porsche row is admitted ONLY after the dedicated integration supplies
	# both its authored native assets and its actual calibrated stage model.
	if ResourceLoader.exists(PORSCHE_PATH,"Script"):
		var script:=load(PORSCHE_PATH) as Script
		if script:
			var constants:=script.get_script_constant_map()
			if constants.get("ROW") is Dictionary:
				var row:Dictionary=constants.ROW.duplicate(true)
				if Catalog.IDS.has(str(row.get("model_key",""))):options.append(row)
	if NEXIA.available():options.append(NEXIA.ROW.duplicate(true))
	for model:String in RURAL.PROFILES:
		if RURAL.available(model):options.append(RURAL.row(model))
	return options

func _restore_rows()->Array[Dictionary]:
	var options:=rows()
	# Old v1 checkpoints may contain the original second parking vehicles or
	# the previous Panj visitor identities; retain them only for Continue.
	for i:int in [1,3]:options.append(Roster.data.vehicles[i].duplicate(true))
	for i:int in [0,2]:
		var legacy:Dictionary=Roster.data.vehicles[i].duplicate(true)
		legacy.instance_id="panj_visitor_opel" if i==0 else "panj_visitor_corolla"
		options.append(legacy)
	return options

func _row_for(key:String,by_id:=false)->Dictionary:
	for row in (_restore_rows() if by_id else rows()):
		if str(row.instance_id if by_id else row.model_key)==key:return row
	return {}

func title(model:String)->String:
	match model:
		"opel_astra_g":return "Opel Astra G"
		"toyota_corolla_s_2012":return "Toyota Corolla S"
		"bmw_m5_cs":return "BMW M5 CS"
		"porsche_911_gt3_rs":return "Porsche 911 GT3 RS"
		"daewoo_nexia":return "Daewoo Nexia"
		"vaz_2107":return "VAZ 2107"
		"lada_niva_4x4":return "Lada Niva 1600"
		"mercedes_c_class_w202":return "Mercedes C-Class W202"
		"mercedes_sprinter":return "Mercedes Sprinter"
		"uaz_452":return "UAZ 452"
		"izh_2715":return "IZH 2715"
	return model

func available(row:Dictionary)->bool:
	return is_instance_valid(fleet) and fleet.visual!=null and fleet.visual.models.has(row.model_key) and Catalog.IDS.has(row.model_key)

func unavailable_rows()->Array[String]:
	# Current traffic art is visible but not interchangeable with a calibrated
	# player chassis, full cabin, camera and handle/seat registry.
	var names:Array[String]=[]
	for model:String in RURAL.PROFILES:
		if not available(RURAL.row(model)):names.append(str(RURAL.PROFILES[model].title))
	if not available(NEXIA.ROW):names.append("Daewoo Nexia")
	return names

func owned(id:String)->RigidBody3D:
	for car:RigidBody3D in fleet.cars:
		if is_instance_valid(car) and car.instance_id==id:return car
	return null

func _can_move(car:RigidBody3D)->bool:
	# All orders stay on the ground. Never silently eject or reposition a
	# driver/passenger, moving car, peer, or currently boarded car.
	return not is_instance_valid(car) or (car!=fleet.current and not bool(fleet.aboard) and car.freeze and car.linear_velocity.length()<.13 and car.angular_velocity.length()<.15 and car.global_basis.y.dot(Vector3.UP)>.94)

func request(model:String)->void:
	if not can_request():status="Мошинҳои LAN ҳоло омода нестанд. Каме интизор шавед.";return
	if not pending.is_empty():status="Ҷойи бехатар ҷустуҷӯ мешавад…";return
	var wait:=next_request-Time.get_ticks_msec()
	if wait>0:status="Лутфан %d сония интизор шавед."%ceili(wait/1000.);return
	var row:=_row_for(model)
	if row.is_empty() or not available(row):status="Ин мошин барои рондан ҳоло омода нест.";return
	if (not enabled() and not fleet.lan_order_unoccupied()) or not _can_move(_order_target(row)) or bool(fleet.aboard) or not fleet.actor.enabled:
		status="Аввал аз мошин фароед.";return
	pending=model
	status="Ҷойи холӣ ҷустуҷӯ мешавад…"

func tick()->void:
	if pending.is_empty():return
	var row:=_row_for(pending);pending=""
	if row.is_empty() or not available(row) or not can_request():status="Мошин дастрас нест.";return
	var car:=_order_target(row)
	if not enabled() and not fleet.lan_order_unoccupied():status="Аввал мусофирон бояд фароянд.";return
	if not _can_move(car) or bool(fleet.aboard) or not fleet.actor.enabled or bool(fleet.actor.in_water):
		status="Аввал дар берун ба замини бехатар бароед.";return
	next_request=Time.get_ticks_msec()+COOLDOWN_MS
	var dims:Vector3=Catalog.get_stage_spec(row.model_key).dims
	var foot:Vector3=fleet.actor.global_position
	var yaw:float=fleet.actor.yaw
	var chosen:=find_delivery(foot,yaw,dims,car,row.model_key)
	if chosen.is_empty():
		status="Ҷойи бехатар нест. Ба майдони холӣ равед.";return
	if not enabled():
		var room_car:RigidBody3D=fleet.deliver_room_order(row,chosen)
		status=("%s омад · %d м"%[title(row.model_key),roundi(foot.distance_to(room_car.global_position))]) if is_instance_valid(room_car) else "Мошин наомад; мошини пешина нигоҳ дошта шуд."
		return # LAN never reads or consumes Solo saves.
	var deferred:Dictionary=fleet.session.pending_solo_car(row.instance_id) if fleet.session.has_method("pending_solo_car") else {}
	# Validate the detached checkpoint before creating a new authoritative
	# car; a failed order must leave the old checkpoint unmodified.
	if not is_instance_valid(car) and not deferred.is_empty() and not _condition_valid(row,deferred):
		status="Сабти мошинро нигоҳ доштам; фармоиш имкон надорад.";return
	var was_live:=is_instance_valid(car)
	var delivered:=_materialize(row,chosen,car)
	if delivered==null:
		status="Мошин наомад. Ҷои дигарро санҷед.";return
	if not deferred.is_empty():
		if not was_live:
			var saved:String=deferred.get("condition","")
			if not saved.is_empty() and not delivered.restore_condition_checkpoint(saved.hex_decode()):
				# This should only occur if the backing condition store
				# changed unexpectedly after the detached validation.
				fleet.discard_unpublished_order(delivered)
				status="Сабти мошин нигоҳ дошта шуд.";return
			fleet._set_beam_mode(delivered,int(deferred.get("beam",0)))
		fleet.session.consume_pending_solo_car(row.instance_id)
	var distance:=roundi(foot.distance_to(delivered.global_position))
	status="%s омад · %d м"%[title(row.model_key),distance]

static func _condition_valid(row:Dictionary,saved:Dictionary)->bool:
	var raw:String=saved.get("condition","")
	if raw.is_empty():return true
	var temporary:=Condition.new(true)
	var initial:=temporary.create_vehicle_for_trim(row.instance_id,row.model_key,row.trim_id)
	return initial.get("ok",false) and temporary.validate_checkpoint_one(row.instance_id,raw.hex_decode())

func find_delivery(foot:Vector3,yaw:float,dims:Vector3,existing:RigidBody3D=null,model:="opel_astra_g")->Dictionary:
	if not foot.is_finite() or not is_finite(yaw):return {}
	for ring:float in RINGS:
		# Look beside and behind first, away from the direction of walking.
		for angle:float in [90.,-90.,135.,-135.,180.,45.,-45.,0.]:
			var heading:=Basis(Vector3.UP,yaw+deg_to_rad(angle)).z
			var p:=foot+heading*ring
			var result:=validate(p,yaw,dims,existing,true)
			if not result.is_empty() and _walkup(foot,result,dims,existing,model):return result
	return {}

func _driver_handle_z(model:String)->float:
	match model:
		"opel_astra_g":return .061
		"toyota_corolla_s_2012":return -.009
		"bmw_m5_cs":return float(BMW.HANDLE_Z[0])
		"daewoo_nexia":return NEXIA.HANDLE.z
		"porsche_911_gt3_rs":
			var script:=load(PORSCHE_PATH) as Script
			if script:return float(script.get_script_constant_map().HANDLE.z)
	if RURAL.PROFILES.has(model):return float(RURAL.PROFILES[model].handle.z)
	return 0.

func _walkup(foot:Vector3,slot:Dictionary,dims:Vector3,existing:RigidBody3D,model:="opel_astra_g")->bool:
	var origin:Vector3=slot.anchor
	var basis:Basis=slot.basis
	# A free passenger side is not an accessible driver door. The original
	# test ignored the not-yet-spawned shell; its proposed walk could cross
	# the future vehicle. Keep the entire approach outside its driver side.
	var local_start:Vector3=basis.inverse()*(foot-origin)
	if local_start.x>-(dims.x*.5+.32):return false
	var p:Vector3=origin+basis*Vector3(-(dims.x*.5+.63),0.,_driver_handle_z(model))
	var excluded:Array[RID]=[fleet.actor.get_rid()]
	if is_instance_valid(existing):excluded.append(existing.get_rid())
	var space:PhysicsDirectSpaceState3D=fleet.land.get_world_3d().direct_space_state
	_walk_query.exclude=excluded
	var length:=Vector2(p.x-foot.x,p.z-foot.z).length()
	var count:=clampi(ceili(length/.65),1,40)
	var last:=foot
	# Follow authored actual support, not a straight 3D ray that can pass
	# above a ditch/step. Bounded tests only run on explicit order requests.
	for i in range(count+1):
		var at:=foot.lerp(p,float(i)/float(count))
		if not fleet.land.valid_visit_position(at):return false
		var ground:Dictionary=fleet._ground(Vector2(at.x,at.z),excluded)
		if ground.is_empty():return false
		at.y=ground.position.y
		if i==0:
			if absf(at.y-foot.y)>.24:return false
			last=at
			continue
		if absf(at.y-last.y)>.24:return false
		var wet:Node=fleet.land.get_node_or_null("DocumentedWaterPoints")
		if is_instance_valid(wet) and wet.has_method("solo_surface_at") and is_finite(float(wet.solo_surface_at(at.x,at.z))):return false
		_walk_query.transform=Transform3D(Basis.IDENTITY,last+Vector3.UP*.92)
		_walk_query.motion=at-last
		var moved:=space.cast_motion(_walk_query)
		if moved.size()!=2 or moved[0]<.995:return false
		_walk_query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.92)
		_walk_query.motion=Vector3.ZERO
		if not space.intersect_shape(_walk_query,1).is_empty():return false
		last=at
	return true

func _off_road(p:Vector3)->bool:
	var ctx=fleet.delivery_map_contact()
	if ctx==null:return false
	if not ctx.shelter_material_at(p).is_empty():return false
	# Paved streets and walkways, gravel shoulders and wet banks are never
	# a delivery pad. The exact local road-segment index also covers dirt
	# tracks which otherwise classify as ordinary terrain.
	if ctx.outdoor_material_at(p) not in [&"earth",&"grass"]:return false
	var xz:=Vector2(p.x,p.z)
	var cell:=Vector2i((xz/ctx.ROAD_BIN_M).floor())
	for z:int in range(-1,2):
		for x:int in range(-1,2):
			for seg:Array in ctx._road_bins.get(cell+Vector2i(x,z),[]):
				if Geometry2D.get_closest_point_to_segment(xz,seg[0],seg[1]).distance_to(xz)<=float(seg[2])+1.0:return false
	for field:Array in ctx._fields:
		if field[0].has_point(xz) and Geometry2D.is_point_in_polygon(xz,field[1]):return false
	return true

func validate(p:Vector3,yaw:float,dims:Vector3,existing:RigidBody3D=null,delivery:=true)->Dictionary:
	var land:Node3D=fleet.land
	if not p.is_finite() or not is_finite(yaw) or not land.valid_visit_position(p):return {}
	if (delivery or fleet.actor.enabled) and p.slide(Vector3.UP).distance_to(fleet.actor.global_position.slide(Vector3.UP))<4.:return {}
	var excluded:Array[RID]=[]
	# Keep the array typed on Godot 4.6.3, including the empty delivery path.
	if not delivery and not fleet.actor.enabled:excluded.append(fleet.actor.get_rid())
	if is_instance_valid(existing):excluded.append(existing.get_rid())
	var xz:=Vector2(p.x,p.z)
	var hit:Dictionary=fleet._ground(xz,excluded)
	if hit.is_empty():return {}
	var origin:Vector3=hit.position
	if not delivery and absf(origin.y-p.y)>.45:return {}
	var upright:=Basis(Vector3.UP,yaw)
	var basis:=Basis.looking_at((-upright.z).slide(hit.normal).normalized(),hit.normal)
	var space:=land.get_world_3d().direct_space_state
	# Check nine points over the padded footprint, actual support plane and
	# open sky. Roofs, bridges over water, low awnings, steps, and streets
	# disappear from candidates before any car is constructed.
	var water_node:=land.get_node_or_null("DocumentedWaterPoints")
	for x:float in [-1.,0.,1.]:
		for z:float in [-1.,0.,1.]:
			var offset:=basis*Vector3(x*(dims.x*.5+.25),0.,z*(dims.z*.5+.35))
			var pt:=origin+offset
			if not land.valid_visit_position(pt):return {}
			var ground:Dictionary=fleet._ground(Vector2(pt.x,pt.z),excluded)
			if ground.is_empty() or absf(ground.position.y-pt.y)>.20:return {}
			pt=ground.position
			if is_instance_valid(water_node) and water_node.has_method("solo_surface_at") and is_finite(float(water_node.solo_surface_at(pt.x,pt.z))):return {}
			if delivery and not _off_road(pt):return {}
			var ray:=PhysicsRayQueryParameters3D.create(pt+Vector3.UP*.20,pt+Vector3.UP*16.,MASK,excluded)
			if not space.intersect_ray(ray).is_empty():return {}
	_box.size=Vector3(dims.x+.5,dims.y+.15,dims.z+.7)
	_query.transform=Transform3D(basis,origin+basis.y*(_box.size.y*.5+.055))
	_query.exclude=excluded
	if not space.intersect_shape(_query,1).is_empty():return {}
	# Whole footprint and overlap passed in this exact solver tick.
	return {"anchor":origin,"basis":basis,"yaw":yaw,"restore":not delivery}

func _materialize(row:Dictionary,slot:Dictionary,car:RigidBody3D=null)->RigidBody3D:
	var anchor:Vector3=slot.anchor
	var basis:Basis=slot.basis
	if is_instance_valid(car):
		if not _can_move(car):return null
		car.global_transform=Transform3D(basis,anchor-basis*car.get_visual_datum_local_m()+basis.y*.016)
		car.reset_physics_interpolation()
		car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
		car.set_meta("parked_transform",car.global_transform)
		return car
	var idx:=20
	var options:=_restore_rows() if bool(slot.get("restore",false)) else rows()
	for i:int in options.size():
		if options[i].instance_id==row.instance_id:idx+=i;break
	if not fleet._place_row(idx,{"x":anchor.x,"z":anchor.z,"yaw_deg":rad_to_deg(slot.yaw)},row,false,bool(slot.get("restore",false))):return null
	car=fleet.cars.back()
	if car.model_key==BMW.MODEL:fleet.panj_bmw=car
	return car

func restore(id:String,at:Vector3,yaw:float)->RigidBody3D:
	if not enabled() or not at.is_finite():return null
	var row:=_row_for(id,true)
	if row.is_empty() or not available(row):return null
	var old:=owned(id)
	if is_instance_valid(old):return old
	var slot:=validate(at,yaw,Catalog.get_stage_spec(row.model_key).dims,null,false)
	return _materialize(row,slot) if not slot.is_empty() else null
