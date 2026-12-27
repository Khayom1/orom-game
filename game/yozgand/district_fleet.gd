extends Node3D
const Frusta:=preload("res://game/yozgand/view_frustum_snapshot.gd")
## Parked district vehicles, with one owner driver and separate rider seats. Does not use the
## old coast, change its save, or run the prototype's LAN/yard scene.
signal occupant_changed(aboard:bool)
const Vehicle=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
const RoomCars=preload("res://game/yozgand/lan_vehicle_catalog.gd")
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const RecoveryCheckpoint=preload("res://game/yozgand/district_solo_fleet_checkpoint.gd")
const RecoveryResume=preload("res://game/yozgand/district_resume.gd")
var orders:RefCounted
const BMW=preload("res://game/yozgand/bmw_m5_cs.gd")
const RURAL=preload("res://game/yozgand/district_rural_player.gd")
const NEXIA=preload("res://game/yozgand/district_nexia_player.gd")
const PORSCHE=preload("res://game/yozgand/porsche_911_gt3_rs.gd")
const Roster=preload("res://game/yozgand/district_fleet_roster.json")
const CarSound=preload("res://game/yozgand/district_vehicle_sound.gd")
const WorldContact=preload("res://game/yozgand/world_contact.gd")
var car_sound:Node3D
var _sound_by_car:Dictionary={}
const FLEET_SLOTS := 4
# Network snapshot and passenger messages identify a PLAYER slot, not a car ID.
const LAN_DRIVER_SLOTS := 3
var lan_role := ""
var lan_car_slot := -1
var _voice_enabled := true
var _lan: Node
var _world_contact:WorldContact.Context
# Remote pose, timestamp and pending-respawn state belong to that car only.
var _peer_cars: Dictionary = {}
var _proxy_foot_sweep_box:=BoxShape3D.new()
# A rider's reservation belongs to that player slot, not to a connection-wide seat.
var _friend_passengers: Dictionary = {}
var _join_ticket:=0
var _join_serial:=0
var _join_seat:=-1
var _join_owner_slot:=-1
var _join_deadline:=0
var _passenger_ticket:=0
var _passenger_owner_slot:=-1
var _boarding_foot:=Vector3.INF
var _last_passenger_foot:=Vector3.INF
var _next_passenger_foot:=0
const MODELS:={"opel_astra_g":"Opel Astra G Classic II","toyota_corolla_s_2012":"Toyota Corolla S 2012","bmw_m5_cs":"BMW M5 CS","porsche_911_gt3_rs":"Porsche 911 GT3 RS","daewoo_nexia":"Daewoo Nexia","vaz_2107":"VAZ 2107","lada_niva_4x4":"Lada Niva 1600","mercedes_c_class_w202":"Mercedes C-Class W202","mercedes_sprinter":"Mercedes Sprinter","uaz_452":"UAZ 452","izh_2715":"IZH 2715"}
const WORLD_MASK:=1|2|4|8|16
const LAND_MASK:=1
# Premium Astra authoring in prototypes/astra_studio/body.py: Lever centres
# at longitudinal .098/.978 m; stage_visual.gd registers the premium mesh at
# -.037 m. Width and height are the authored belt/width values at each lever.
const ASTRA_HANDLE_Z:=[.061,.941]
const ASTRA_HANDLE_Y:=[.74539,.79379]
const ASTRA_HANDLE_X:=[.859356,.851171]
# Premium actor acceptance hip (-.36,.527,.042), adjusted for mount and chair
# rig; mirrored front passenger. Rear squabs at x=+/-.405 z=.777 (pre-mount)
# and top y~.47 in prototypes/astra_studio/seating.py, not generic sedan seats.
const ASTRA_SEATS:=[Vector3(-.36,.446,.005),Vector3(.36,.446,.005),Vector3(-.405,.47,.74),Vector3(.405,.47,.74)]
# Corolla seat/cup sockets in its original, unshifted wheelbase-centred GLB.
const COROLLA_SEATS:=[Vector3(-.341,.505,.082),Vector3(.341,.505,.082),Vector3(-.386,.551,.910),Vector3(.386,.551,.910)]
const COROLLA_HANDLE_Z:=[-.009,.938]
const COROLLA_HANDLE_Y:=[.852,.888]
const COROLLA_HANDLE_X:=[.882,.893]
const SEAT_NAMES:=["ронанда","мусофири пеш","мусофири қафои чап","мусофири қафои рост"]
# Unlike the archived vehicle's foot anchor, LR-127 supplies a *cushion*.
# Snapshot of the real sit_chair_idle rig: hip +.591m high and +.460m behind root.
const SEATED_VISUAL_OFFSET:=Vector3(0.,-.51,-.46)
const CABIN_EYE:=Vector3(0.,.80,-.11)
const MAX_DOOR_REACH:=1.55
# Palm attachment versus model-specific authored handle anchor. This is
# a bounded animation tolerance, not a collision-free door swing.
const ENTRY_CONTACT_TOLERANCE:=.25
var cars:Array[RigidBody3D]=[]
var failures:Array[String]=[]
var parking_ready:=false
var panj_bmw:RigidBody3D
var _panj_start:=false
var _bmw_scan:=0.0
var _bmw_requested:=false
var _bmw_failed:=false
var aboard:=false
var selected:RigidBody3D
var selected_seat:=-1
# Solo voluntary entry: keep the player outside until the actual hand-reach
# gesture finishes. Save restoration and LAN seat ownership stay immediate.
var _entry_car:RigidBody3D
var _entry_seat:=-1
var _entry_elapsed:=0.0
var _entry_finished:=false
var _entry_contact_gap:=INF
var seat_index:=-1
var current:RigidBody3D
var actor:CharacterBody3D
var controls:Control
var land:Node3D
var session:CanvasLayer
var camera:Camera3D
var condition:=Condition.new(true) # The playable district never consumes fuel/passive wear.
var visual:RefCounted
var _index:=0
var _slots:Array=[]
var _look:=Vector2.ZERO
var _seat_link:=preload("res://game/yozgand/chassis_seat_constraint.gd").new()
var _facing_snapshot:=0.
var _first_person:=false
var _paused:=false
var _saved:Transform3D
var _recovery_trail:Array[Transform3D]=[]
var _recovery_failed:=false
var _edge_check_ticks:=0
var _edge_blocked:=false
var _bad_ticks:=0
var _interior:=false
var _alert:Label
var _notice:=0.
const DETAIL_M:=26.0
# Existing near cars stay detailed farther while watched. No wider admission
# radius, no extra near requests, and current/close bodies remain unchanged.
const DETAIL_VISIBLE_RELEASE_M:=44.0
const VIEW_PADDING_M:=4.0
const WALKUP_M:=4.5
const DETAIL_HOLD_S:=1.1
const DETAIL_CACHE_TAIL_S:=4.0
var _lod_elapsed:=0.075
var _visual_clock:=0.0
var _detail_until:Dictionary={}
var _shared_detail_at:Dictionary={} # last use of each premium family
var detail_promotions:=0
var detail_releases:=0

func setup(owner:CanvasLayer,world:Node3D,player:CharacterBody3D,hud:Control,layer:Control)->void:
	session=owner;land=world;actor=player;controls=hud
	lan_role=str(owner.get("lan_role"))
	lan_car_slot=clampi(int(owner.get("lan_car_slot")),-1,LAN_DRIVER_SLOTS-1) if not lan_role.is_empty() else -1
	CarSound.tag_authored_sites(land,lan_role.is_empty())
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
	_slots=parking.data.get("slots",[]).duplicate(true)
	_panj_start=owner.primary and lan_role.is_empty() and owner.game.menu.solo_start==&"panj" and is_instance_valid(land.get("panj"))
	if _panj_start:
		# Move one existing Astra and one Corolla instead of duplicating cars
		# or changing any original IDs. Two original village cars stay there.
		for idx:int in [1,3]:_slots[idx]=_panj_driver_stall(idx)

	if _slots.size()!=FLEET_SLOTS or _slots.size()!=Roster.data.vehicles.size():
		failures.append("district stall count")
		parking_ready=true
		return
	visual=art.new()
	visual.allow_lane_coat=owner.primary and int(owner.game.quality)>=2
	visual.allow_cabin_finish=visual.allow_lane_coat
	var lighting:Node=owner.layer_ui.get_node_or_null("DistrictLightingPreview")
	if visual.allow_lane_coat and is_instance_valid(lighting):
		visual.set_lane_day(lighting.mode==0)
		lighting.lighting_mode_changed.connect(func(mode:int):visual.set_lane_day(mode==0))
	else:
		visual.allow_lane_coat=false
	orders=Orders.new()
	orders.setup(self)
	if orders.enabled():
		actor.avatar.action_event.connect(_on_solo_entry_action)
		# A new Solo world has no private pre-spawn cars. LAN's established
		# owner-slot topology remains untouched.
		_panj_start=false
		parking_ready=true

func orders_enabled()->bool:return orders!=null and orders.enabled()

func delivery_map_contact()->RefCounted:
	if _world_contact==null:_world_contact=WorldContact.for_world(land)
	return _world_contact

# Only a newly materialized private delivery that was never accepted
# may roll back. Its saved source row is still owned by the Solo session.
func discard_unpublished_order(car:RigidBody3D)->void:
	if not orders_enabled() or not is_instance_valid(car) or car==current or car==_entry_car:return
	var identity:String=car.instance_id
	if car_sound==_sound_by_car.get(car):car_sound=null
	_sound_by_car.erase(car)
	if panj_bmw==car:panj_bmw=null
	cars.erase(car)
	condition.discard_unpublished(identity)
	car.collision_layer=0;car.collision_mask=0;car.hide();car.queue_free()

func restore_ordered_vehicle(instance_id:String,at:Vector3,yaw:float)->RigidBody3D:
	return orders.restore(instance_id,at,yaw) if orders_enabled() else null

func tick(delta:float,legacy:Node)->void:
	if not parking_ready:
		if _index<_slots.size():
			_place(_index)
			_index+=1
		else:parking_ready=true
	# BMW lives in the marked Panj visitor parking, outside the lane. Keep
	# original four private parking identities and network wire untouched.
	if parking_ready and lan_role.is_empty() and not orders_enabled() and (not is_instance_valid(panj_bmw) or (not _panj_start and _panj_extra<2)):
		_bmw_scan-=delta
		if _bmw_scan<=0.:
			_bmw_scan=.8
			if not is_instance_valid(panj_bmw):_try_panj_bmw()
			else:_try_panj_from_village()
	if orders!=null:orders.tick()
	_visual_clock+=minf(delta,.15)
	_lod_elapsed+=delta
	if _lod_elapsed>=.075:
		_lod_elapsed=0.
		_update_visible_detail()
	_update_peer_car(delta)
	if _join_ticket>0 and Time.get_ticks_msec()>=_join_deadline:
		if is_instance_valid(_lan):_lan.release_passenger(_join_ticket,_join_owner_slot)
		_clear_join()
		_message("Ҷавоб аз мошини дӯст нарасид.")
	if aboard:
		if is_driver():
			_sync_seat(delta)
			_drive(delta)
		else:
			# Remote chassis is a frozen visual proxy, never driven here.
			# Keep the authored feet/hips attached to the moving seat.
			if is_friend_passenger() or actor.avatar.held_pose_update.is_valid():
				_sync_seat(delta,true)
			if is_friend_passenger():_remember_passenger_exit()
			_update_camera(delta)
	elif _entry_seat>=0:
		_tick_solo_entry(delta)
	elif (not is_instance_valid(legacy) or not legacy.aboard and legacy._phase>=2):
		_update_near(is_instance_valid(legacy))
	_notice=maxf(0.,_notice-delta)
	_alert.visible=_notice>0. and controls.hud_visible and not controls.menu_open

func bind_lan(link:Node)->void:
	_lan=link

# Distinguish the four fixed legacy ownership slots from the one Solo bonus.
# Regression callers can check the original identities after visiting Panj.
func original_roster_intact()->bool:
	if cars.size()<FLEET_SLOTS or cars.size()>FLEET_SLOTS+1+_panj_extra:return false
	for i in FLEET_SLOTS:
		if cars[i].instance_id!=Roster.data.vehicles[i].instance_id or cars[i].model_key!=Roster.data.vehicles[i].model_key:return false
	return cars.size()==FLEET_SLOTS or (lan_role.is_empty() and cars[4]==panj_bmw and panj_bmw.model_key==BMW.MODEL)

func _proxy_slot(car: RigidBody3D) -> int:
	if not is_instance_valid(car) or _own_lan_car()<0:return -1
	var slot:=int(car.get_meta("initial_slot",-1))
	return slot if _peer_slot(slot) else -1

func _peer_slot(slot:int)->bool:
	return slot>=0 and slot<LAN_DRIVER_SLOTS and _own_lan_car()>=0 and slot!=_own_lan_car()

func _peer_proxy(slot:int)->RigidBody3D:
	return cars[slot] if _peer_slot(slot) and cars.size()==FLEET_SLOTS else null

func is_friend_passenger()->bool:
	return aboard and _passenger_ticket>0

func passenger_owner_slot()->int:
	return _passenger_owner_slot if is_friend_passenger() else -1

func passenger_resume_position()->Vector3:
	if not is_friend_passenger():return actor.global_position
	return _last_passenger_foot if _last_passenger_foot.is_finite() else _boarding_foot

func _remember_passenger_exit()->void:
	var now:=Time.get_ticks_msec()
	if now<_next_passenger_foot or current.global_basis.y.y<.70:return
	_next_passenger_foot=now+900
	if _last_passenger_foot.distance_to(current.global_position)<2.7:return
	var stop:=_safe_exit(current,seat_index)
	if not stop.is_empty():_last_passenger_foot=stop.at

func _peer_car_can_board(slot:int)->bool:
	var state:Dictionary=_peer_cars.get(slot,{})
	var velocity:Vector3=state.get("velocity",Vector3.ZERO)
	return _peer_slot(slot) and is_instance_valid(_lan) and _lan.player_ready(slot) and state.get("has_target",false) and not state.get("pending_parking",false) and Time.get_ticks_msec()-int(state.get("updated",-1))<2500 and velocity.length_squared()<=.70*.70

func _seat_reserved(seat:int)->bool:
	for reservation:Dictionary in _friend_passengers.values():
		if int(reservation.seat)==seat:return true
	return false

func authorize_friend_passenger(ticket:int, seat:int, foot:Vector3, rider_slot:int)->bool:
	var own:=_own_lan_car()
	if ticket<=0 or seat<1 or seat>3 or not _peer_slot(rider_slot) or cars.size()!=FLEET_SLOTS:return false
	if _friend_passengers.has(rider_slot):
		var held:Dictionary=_friend_passengers[rider_slot]
		# Idempotent retransmission; never move the original reservation.
		return int(held.ticket)==ticket and int(held.seat)==seat
	if _seat_reserved(seat):return false
	var car:=cars[own]
	if (aboard and car==current and seat_index==seat) or car.linear_velocity.length_squared()>.70*.70 or car.global_basis.y.y<.70:return false
	if not _can_reach_handle(car,seat,foot,.14):return false
	_friend_passengers[rider_slot]={"seat":seat,"ticket":ticket}
	return true

func release_friend_passenger(ticket:int,rider_slot:int)->void:
	var held:Dictionary=_friend_passengers.get(rider_slot,{})
	if ticket>0 and int(held.get("ticket",0))==ticket:_friend_passengers.erase(rider_slot)

func friend_passenger_anchor(rider_slot:int,owner_slot:int=-1,seat:int=-1)->Transform3D:
	# Return the actual DISPLAYED chassis transform, not a later packet target.
	# With no address, look up the local owner's existing accepted reservation.
	if owner_slot<0:
		var held:Dictionary=_friend_passengers.get(rider_slot,{})
		if held.is_empty():return Transform3D(Basis.IDENTITY,Vector3.INF)
		owner_slot=_own_lan_car();seat=int(held.seat)
	if owner_slot<0 or owner_slot>=LAN_DRIVER_SLOTS or seat<0 or seat>3 or cars.size()!=FLEET_SLOTS:return Transform3D(Basis.IDENTITY,Vector3.INF)
	if owner_slot!=_own_lan_car() and not _peer_cars.get(owner_slot,{}).get("has_target",false):return Transform3D(Basis.IDENTITY,Vector3.INF)
	var car:=cars[owner_slot]
	if not is_instance_valid(car) or not car.is_inside_tree():return Transform3D(Basis.IDENTITY,Vector3.INF)
	return car.global_transform*seat_local_visual_frame(car,seat)

func _clear_join()->void:
	_join_ticket=0;_join_seat=-1;_join_owner_slot=-1;_join_deadline=0

func accept_passenger_result(ticket:int,seat:int,accepted:bool,owner_slot:int)->void:
	if ticket!=_join_ticket or owner_slot!=_join_owner_slot:return
	var matches:=seat==_join_seat
	_clear_join()
	var car:=_peer_proxy(owner_slot)
	if not accepted or not matches:
		if accepted and is_instance_valid(_lan):_lan.release_passenger(ticket,owner_slot)
		_message("Ин ҷой ҳоло дастрас нест.")
		return
	if aboard or _paused or controls.menu_open or controls.phone_focus or not is_instance_valid(car) or not _peer_car_can_board(owner_slot) or not _can_reach_handle(car,seat,actor.global_position):
		_lan.release_passenger(ticket,owner_slot)
		return
	_board(car,seat,ticket)
	if not is_friend_passenger():_lan.release_passenger(ticket,owner_slot)

func _view_cameras()->Array[Camera3D]:
	var out:Array[Camera3D]=[]
	var active:=get_viewport().get_camera_3d()
	if is_instance_valid(active):out.append(active)
	# A live Camera app sees the shared world through its own lens too.
	var handset:Node=session.get("handset")
	if is_instance_valid(handset):
		var phone:Node3D=handset.get("phone")
		if is_instance_valid(phone):
			var lens_view:SubViewport=phone.get("camera_viewport")
			var lens:Camera3D=phone.get("lens")
			if is_instance_valid(lens_view) and is_instance_valid(lens) and lens_view.render_target_update_mode!=SubViewport.UPDATE_DISABLED:
				out.append(lens)
	return out

static func sphere_may_be_seen(view:Camera3D,planes:Array[Plane],center:Vector3,radius:float,near_limit:float)->bool:
	if view.global_position.distance_squared_to(center)>(near_limit+radius)*(near_limit+radius):
		return false
	# Test a padded volume, not only the midpoint. Edge pixels and a small
	# turn are prepared without requesting cars directly behind the camera.
	for plane:Plane in planes:
		if plane.distance_to(center)>radius:return false
	return true

func _update_visible_detail()->void:
	var views:=_view_cameras()
	var frusta:Array=[]
	for view in views:frusta.append(Frusta.planes(view))
	var best:RigidBody3D
	var best_distance:=INF
	for car:RigidBody3D in cars:
		var center:=car.global_position+Vector3.UP*.72
		var dist:=actor.global_position.distance_squared_to(center)
		var direct:=car==current or dist<=WALKUP_M*WALKUP_M
		if not direct:
			for i in views.size():
				if sphere_may_be_seen(views[i],frusta[i],center,VIEW_PADDING_M,DETAIL_M):
					direct=true
					break
		var retained_visible:=false
		if not direct and car.has_near_visual():
			for i in views.size():
				if sphere_may_be_seen(views[i],frusta[i],center,VIEW_PADDING_M,DETAIL_VISIBLE_RELEASE_M):
					retained_visible=true;break
		if direct or retained_visible or (views.is_empty() and dist<=DETAIL_M*DETAIL_M):
			_detail_until[car]=_visual_clock+DETAIL_HOLD_S
			if not car.has_near_visual() and dist<best_distance:
				best=car;best_distance=dist
		elif car.has_near_visual() and _visual_clock>=float(_detail_until.get(car,0.0)):
			car.far_visual(true)
			if not car.has_near_visual():detail_releases+=1
	# Even a hard 180° swing can trigger only one car upgrade per check.
	# The far model remains visible until its replacement succeeds.
	if is_instance_valid(best):
		best.far_visual(false)
		if best.has_near_visual():detail_promotions+=1
	for car:RigidBody3D in cars:
		if car.has_near_visual():
			_shared_detail_at[car.model_key]=_visual_clock
	# Keep a short grace for turning back; driving an Opel must not retain a
	# full Corolla PackedScene indefinitely (and vice versa).
	for family:String in _shared_detail_at.keys():
		if _visual_clock-float(_shared_detail_at[family])>DETAIL_CACHE_TAIL_S:
			visual.discard_premium_detail_cache(family)
			_shared_detail_at.erase(family)

func _ground(xz:Vector2,excluded:Array[RID]=[])->Dictionary:
	var height:float=land.visit_floor_at(xz.x,xz.y)
	if not is_finite(height):return {}
	var q:=PhysicsRayQueryParameters3D.create(Vector3(xz.x,height+1.8,xz.y),Vector3(xz.x,height-1.8,xz.y),LAND_MASK,excluded)
	var hit:=get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.normal.y<.94 or absf(hit.position.y-height)>.45:return {}
	return hit

func _place(i:int)->void:
	_place_row(i,_slots[i],Roster.data.vehicles[i],true)

func _place_row(i:int,slot:Dictionary,row:Dictionary,report_failure:bool,restoring:=false)->bool:
	var p:=Vector2(float(slot.x),float(slot.z))
	var yaw:=deg_to_rad(float(slot.yaw_deg))
	var upright:=Basis(Vector3.UP,yaw)
	var spec:=Catalog.get_stage_spec(row.model_key)
	var dims:Vector3=spec.dims
	if not p.is_finite() or not land.valid_visit_position(Vector3(p.x,0,p.y)) or ((not restoring or actor.enabled) and p.distance_to(Vector2(actor.global_position.x,actor.global_position.z))<4.):
		if report_failure:failures.append(row.instance_id+": position")
		return false
	var centre:=_ground(p)
	if centre.is_empty():
		if report_failure:failures.append(row.instance_id+": ground")
		return false
	for car in cars:
		if car.global_position.distance_to(Vector3(p.x,centre.position.y,p.y))<3.0:
			if report_failure:failures.append(row.instance_id+": spacing")
			return false
	var basis:=Basis.looking_at((-upright.z).slide(centre.normal).normalized(),centre.normal)
	# Verify the actual full hull corners sit on the same local surface.
	for a in [-1.,1.]:
		for b in [-1.,1.]:
			var offset:=basis*Vector3(a*dims.x*.52,0,b*dims.z*.52)
			var under:=_ground(p+Vector2(offset.x,offset.z))
			if under.is_empty() or absf(under.position.y-(centre.position.y+offset.y))>.30:
				if report_failure:failures.append(row.instance_id+": wheel support")
				return false
	var box:=BoxShape3D.new()
	box.size=Vector3(dims.x+.24,dims.y-.14,dims.z+.32)
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=box
	var seat_origin:Vector3=centre.position
	q.transform=Transform3D(basis,seat_origin+basis.y*(dims.y*.5+.14))
	q.collision_mask=WORLD_MASK
	q.exclude=[] if restoring and actor.enabled else [actor.get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
		if report_failure:failures.append(row.instance_id+": blocked parking stall")
		return false
	return _spawn_slot_body(i,row,basis,seat_origin,report_failure)

func _spawn_slot_body(i:int,row:Dictionary,basis:Basis,seat_origin:Vector3,report_failure:bool,mass_origin:=false)->bool:
	var dims:Vector3=Catalog.get_stage_spec(row.model_key).dims
	var car:=Vehicle.new()
	if not car.init_stage(row,visual,condition):
		car.free()
		if report_failure:failures.append(row.instance_id+": model/trim")
		return false
	# Slot is at the authored visual midpoint; the mass datum is not always centred.
	car.position=seat_origin if mass_origin else seat_origin-basis*car.get_visual_datum_local_m()+basis.y*.016
	car.basis=basis
	car.collision_layer=16
	car.collision_mask=WORLD_MASK
	car.road_query_mask=LAND_MASK
	car.freeze_mode=RigidBody3D.FREEZE_MODE_STATIC
	car.freeze=true
	car.set_meta("map_name",MODELS[row.model_key])
	car.set_meta("initial_slot",i)
	car.set_meta("parked_transform",car.global_transform if car.is_inside_tree() else land.global_transform*car.transform)
	car.set_meta("paint_id",row.paint)
	car.set_meta("hull_dims",dims)
	add_child(car)
	_register_cabin(car)
	car.set_process(false)
	cars.append(car)
	car.solo_ceramic_contacts=lan_role.is_empty()
	car.show_contact_paint=lan_role.is_empty() # Cosmetic; no LAN packet/save changes.
	# Same authored tire surfaces for the local authority in both modes.
	# Frozen peer proxies never integrate this chassis; keep their world
	# contact callback unset. Destructive shared scenery remains separate.
	if lan_role.is_empty() or i==_own_lan_car():
		if _world_contact==null:_world_contact=WorldContact.for_world(land)
		car.ground_surface_at=_world_contact.tire_surface_at
	car.far_visual(true)
	# All cars share models/recordings but keep independent spatial emitters.
	# Their sources and mixing tick are stopped until they are actually used.
	var sound := CarSound.new()
	sound.name="PorscheVehicleSound" if car.model_key==PORSCHE.MODEL else ("BMWVehicleSound" if car.model_key=="bmw_m5_cs" else ("AstraVehicleSound" if car.model_key=="opel_astra_g" else "CorollaVehicleSound"))
	car.add_child(sound)
	sound.setup(car,_road_under_car)
	if is_instance_valid(session.district_sound):sound.set_exterior_bus(session.district_sound.exterior_bus)
	sound.set_enabled(_voice_enabled)
	sound.start_parked()
	_sound_by_car[car]=sound
	if car_sound==null:car_sound=sound
	return true

# A room still owns exactly three driver slots and one unowned spare.
# Keep the same roster ID for a slot's original model, including on rejoin.
func lan_order_slot()->int:
	return lan_car_slot if lan_role in ["host","guest"] and lan_car_slot in [0,1,2] and parking_ready and cars.size()==FLEET_SLOTS else -1

func lan_order_unoccupied()->bool:
	return lan_order_slot()>=0 and not aboard and not is_instance_valid(_entry_car) and _friend_passengers.is_empty() and _join_ticket==0

func _replace_room_slot(i:int,model:String,basis:Basis,origin:Vector3,mass_origin:bool)->RigidBody3D:
	if i<0 or i>=LAN_DRIVER_SLOTS or lan_order_slot()<0 or not RoomCars.MODELS.has(model):return null
	var old:=cars[i]
	if not is_instance_valid(old) or (aboard and current==old) or old==_entry_car:return null
	if old.model_key==model:return old
	var row:Dictionary=orders._row_for(model)
	if row.is_empty() or not orders.available(row):return null
	row=row.duplicate(true)
	row.instance_id=Roster.data.vehicles[i].instance_id if model==Roster.data.vehicles[i].model_key else "room_%d_%s"%[i,model]
	# Old slot remains intact until the replacement has a complete chassis/cabin.
	if not _spawn_slot_body(i,row,basis,origin,false,mass_origin):return null
	var replacement:RigidBody3D=cars.pop_back()
	cars[i]=replacement
	if selected==old:selected=null;selected_seat=-1
	if car_sound==_sound_by_car.get(old):car_sound=_sound_by_car.get(replacement)
	_sound_by_car.erase(old);_detail_until.erase(old)
	condition.discard_unpublished(old.instance_id)
	old.hide();old.collision_layer=0;old.collision_mask=0;old.queue_free()
	return replacement

func deliver_room_order(row:Dictionary,delivery:Dictionary)->RigidBody3D:
	if not lan_order_unoccupied():return null
	var i:=lan_order_slot()
	var old:=cars[i]
	if not orders._can_move(old):return null
	var tag:=RoomCars.next(int(old.get_meta("room_tag",0)),row.model_key)
	if not RoomCars.valid(tag):return null
	var car:=_replace_room_slot(i,row.model_key,delivery.basis,delivery.anchor,false)
	if car==null:return null
	if car==old:car=orders._materialize(row,delivery,old)
	if car!=null:car.set_meta("room_tag",tag)
	return car

func _panj_driver_stall(index:int)->Dictionary:
	var corolla:=index==3
	var bay:Vector3=BMW.PARK_SLOTS[2 if corolla else 3]
	# Adjacent driver doors face outwards. Leave room to approach either door.
	if corolla:bay.z-=.85
	var pos:Vector3=land.panj.to_global(bay)
	return {"x":pos.x,"z":pos.z,"yaw_deg":rad_to_deg(land.panj.global_rotation.y)+(180. if corolla else 0.)}

# Village starts keep the four existing sentries/IDs in the original garage.
# Only upon visiting Panj do its two extra parked actors stream in. No new
# art bank, live engine or driver simulation is allocated for a parked car.
var _panj_extra:=0
func _try_panj_from_village()->void:
	if _panj_start or _panj_extra>=2 or not is_instance_valid(panj_bmw):return
	if actor.global_position.distance_squared_to(land.panj.to_global(BMW.PARK_LOCAL))>390.*390.:return
	var source_idx:=1 if _panj_extra==0 else 3
	var row:Dictionary=Roster.data.vehicles[source_idx].duplicate()
	row.instance_id="panj_visitor_opel" if _panj_extra==0 else "panj_visitor_corolla"
	if _place_row(5+_panj_extra,_panj_driver_stall(source_idx),row,false):_panj_extra+=1

func _try_panj_bmw()->void:
	var site:Node3D=land.get("panj")
	if _bmw_failed or not is_instance_valid(site) or not bool(site.get("prepared")) or not visual.models.has(BMW.MODEL):return
	var aim:=site.to_global(BMW.PARK_LOCAL)
	if actor.global_position.distance_squared_to(aim)>390.*390.:return
	# Warm the real model before the existing civic builder finishes; avoid
	# first-opening the GLB when the user gets to the parking bay.
	if not _bmw_requested:
		# The dummy renderer cannot safely allocate materials concurrently
		# with the nearby fleet detail rebuild. Match headless district pages.
		if DisplayServer.get_name()=="headless":
			visual.bmw_scene=load(BMW.ASSET_PATH) as PackedScene
			_bmw_requested=visual.bmw_scene!=null
			_bmw_failed=not _bmw_requested
			return
		_bmw_requested=ResourceLoader.load_threaded_request(BMW.ASSET_PATH,"PackedScene")==OK
		if not _bmw_requested:_bmw_failed=true
		return
	if visual.bmw_scene==null:
		match ResourceLoader.load_threaded_get_status(BMW.ASSET_PATH):
			ResourceLoader.THREAD_LOAD_LOADED:visual.bmw_scene=ResourceLoader.load_threaded_get(BMW.ASSET_PATH) as PackedScene
			ResourceLoader.THREAD_LOAD_FAILED,ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:_bmw_failed=true
		if visual.bmw_scene==null:return
	if not bool(site.get("built")):return
	# Only one real car: the successful slot stays occupied and is never
	# re-created or relocated if the player later leaves Panj.
	for local:Vector3 in BMW.PARK_SLOTS:
		var at:=site.to_global(local)
		var slot:Dictionary={"x":at.x,"z":at.z,"yaw_deg":rad_to_deg(site.global_rotation.y)}
		if _place_row(FLEET_SLOTS,slot,BMW.ROW,false):
			panj_bmw=cars.back()
			return

func _road_under_car(at:Vector3)->StringName:
	var district:=session.get("district_sound") as Node
	return district.material_at(at) if is_instance_valid(district) else &"earth"

func set_voice_enabled(value:bool)->void:
	_voice_enabled=value
	for voice in _sound_by_car.values():
		if is_instance_valid(voice):voice.set_enabled(value)

func _own_lan_car()->int:
	return lan_car_slot

func _update_peer_car(delta:float)->void:
	if _own_lan_car()<0 or cars.size()!=FLEET_SLOTS:return
	for slot:int in _peer_cars:
		var proxy:=_peer_proxy(slot)
		if not is_instance_valid(proxy):continue
		var state:Dictionary=_peer_cars[slot]
		if state.get("pending_parking",false):
			_park_peer_if_clear(proxy,state)
			continue
		if not state.get("has_target",false):continue
		var before:=proxy.global_transform
		var next:=before.interpolate_with(state.target,1.-exp(-delta*12.))
		if proxy.collision_layer==16 and not _peer_foot_transfer_clear(proxy,before,next):continue
		proxy.global_transform=next
		if proxy.collision_layer==0 and _peer_position_clear(proxy.global_position,proxy):
			proxy.collision_layer=16

# Interpolating a frozen remote hull is a pose write, not a kinematic sweep.
# Keep the rendered and solid pose together at the last safe point when an
# on-foot local player blocks its path. Never write the actor or remote target.
func _peer_foot_transfer_clear(proxy:RigidBody3D,before:Transform3D,next:Transform3D)->bool:
	if aboard or not is_instance_valid(actor) or not actor.is_inside_tree() or not actor.enabled:return true
	var feet_shape:CollisionShape3D=actor.collision_shape
	if not is_instance_valid(feet_shape) or feet_shape.disabled or actor.collision_layer==0:return true
	var displacement:=next.origin-before.origin
	var angle:=before.basis.get_rotation_quaternion().angle_to(next.basis.get_rotation_quaternion())
	if displacement.length_squared()<1e-10 and angle<1e-6:return true
	# Reject far/other-elevation candidates before touching the physics space.
	var dims:Vector3=proxy.get_meta("hull_dims",Vector3.ZERO)
	var bound:=dims.length()*.64+1.0
	var fraction:=clampf((feet_shape.global_position-before.origin).dot(displacement)/maxf(1e-10,displacement.length_squared()),0.,1.)
	var nearest:=before.origin+displacement*fraction
	if feet_shape.global_position.distance_squared_to(nearest)>bound*bound:return true
	var space:=get_world_3d().direct_space_state
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=_proxy_foot_sweep_box
	q.collision_mask=actor.collision_layer
	q.exclude=[proxy.get_rid()]
	for name0 in ["LowerCollision","UpperCollision"]:
		var hull:=proxy.get_node_or_null(name0) as CollisionShape3D
		if not is_instance_valid(hull) or not hull.shape is BoxShape3D:return false
		var box:=hull.shape as BoxShape3D
		# A point within this original hull stays inside the translated,
		# expanded query box throughout the interpolated rotation. This box
		# is used only for the clearance query, never as a game collider.
		var outer:=hull.position.length()+box.size.length()*.5
		var padding:=2.0*outer*sin(angle*.5)+.008
		_proxy_foot_sweep_box.size=box.size+Vector3.ONE*(padding*2.0)
		q.transform=before*hull.transform
		q.motion=Vector3.ZERO
		if not space.intersect_shape(q,1).is_empty():return false
		if displacement.length_squared()>=1e-10:
			q.motion=displacement
			var progress:=space.cast_motion(q)
			if progress.size()!=2 or float(progress[0])<.999:return false
			# Check the endpoint too; cast_motion omits initial overlaps and
			# some touching endpoint cases on different backend versions.
			q.transform.origin+=displacement
			q.motion=Vector3.ZERO
			if not space.intersect_shape(q,1).is_empty():return false
	return true

func _peer_position_clear(at:Vector3,subject:RigidBody3D)->bool:
	# Never solidify/respawn a peer car over another car or the local walker.
	var position:=Vector2(at.x,at.z)
	for other in cars:
		if other==subject or not is_instance_valid(other) or not other.is_inside_tree() or not other.visible or other.collision_layer==0:continue
		var local:=Vector2(other.global_position.x,other.global_position.z)
		if position.distance_squared_to(local)<3.1*3.1:return false
	if is_instance_valid(actor) and actor.is_inside_tree() and not aboard:
		var p:=Vector2(actor.global_position.x,actor.global_position.z)
		if position.distance_squared_to(p)<2.4*2.4:return false
	return true

func _park_peer_if_clear(proxy:RigidBody3D,state:Dictionary)->void:
	var parked:Transform3D=proxy.get_meta("parked_transform",proxy.global_transform)
	if not _peer_position_clear(parked.origin,proxy):
		state.pending_parking=true
		proxy.hide()
		proxy.collision_layer=0
		return
	proxy.global_transform=parked
	proxy.collision_layer=16
	proxy.show()
	state.pending_parking=false

func clear_peer_car_state(slot:int=-1)->void:
	if slot!=-1 and not _peer_slot(slot):return
	if slot==-1 or _join_owner_slot==slot:_clear_join()
	if slot==-1:_friend_passengers.clear()
	else:_friend_passengers.erase(slot)
	if is_friend_passenger() and (slot==-1 or _passenger_owner_slot==slot) and is_instance_valid(current) and current.is_inside_tree() and is_instance_valid(actor) and actor.is_inside_tree():
		var step:=_safe_exit(current,seat_index) if current.global_basis.y.y>.70 else {}
		var foot:Vector3=step.get("at",Vector3.INF)
		if not foot.is_finite():
			# Recheck saved floor/capsule; a person or car may have parked there.
			for candidate in [_last_passenger_foot,_boarding_foot,land.arrival_marker()]:
				if not candidate.is_finite():continue
				var hit:=_ground(Vector2(candidate.x,candidate.z),[actor.get_rid(),current.get_rid()])
				if not hit.is_empty() and _standing_check(hit.position):foot=hit.position+Vector3.UP*.04;break
		if not foot.is_finite():foot=land.arrival_marker()
		_complete_leave(foot,seat_index,false)
		_message("Пайваст қатъ шуд. Аз мошини дӯст фаромадед.")
	for index in LAN_DRIVER_SLOTS:
		if (slot!=-1 and index!=slot) or not _peer_slot(index):continue
		var proxy:=_peer_proxy(index)
		_peer_cars.erase(index)
		# Exit teardown can reach a detached sibling; touch only a live proxy.
		if not is_instance_valid(proxy) or not proxy.is_inside_tree():continue
		_set_headlights(proxy,false);_set_stop_lamps(proxy,false)
		proxy.freeze=true
		proxy.linear_velocity=Vector3.ZERO
		proxy.angular_velocity=Vector3.ZERO
		var state:Dictionary={}
		_park_peer_if_clear(proxy,state)
		if state.pending_parking:_peer_cars[index]=state

func owned_car_state()->Dictionary:
	var index:=_own_lan_car()
	if index<0 or index>=cars.size():return {}
	var car:=cars[index]
	var active:=is_driver() and current==car
	var readback:Dictionary=car.get_vehicle_audio_state() if active else {}
	return {"order_tag":int(car.get_meta("room_tag",RoomCars.baseline(index))),"position":car.global_position,"yaw":car.global_rotation.y,"orientation":car.global_basis.orthonormalized().get_rotation_quaternion(),"velocity":car.linear_velocity if active else Vector3.ZERO,
		"active":active,"headlights":_headlights_on(car),"beam_mode":int(car.get_meta(&"beam_mode",0)),"braking":active and bool(car.get_meta(&"service_stops_lit",false)),"rpm":float(readback.get("rpm",0.)),"load":float(readback.get("load",0.)),"engine":bool(readback.get("engine",false))}

func apply_peer_car_state(value:Dictionary,slot:int)->void:
	var proxy:=_peer_proxy(slot)
	if not is_instance_valid(proxy) or not proxy.is_inside_tree() or not value.get("position") is Vector3:return
	var at:Vector3=value.position
	var yaw:=float(value.get("yaw",0.))
	var velocity:Vector3=value.get("velocity",Vector3.ZERO) if value.get("velocity",Vector3.ZERO) is Vector3 else Vector3.ZERO
	if not at.is_finite() or not is_finite(yaw) or not velocity.is_finite() or not land.valid_visit_position(at):return
	var state:Dictionary=_peer_cars.get(slot,{})

	var basis:=Basis(Vector3.UP,yaw)
	if value.has("orientation"):
		if not value.orientation is Quaternion:return
		var orientation:Quaternion=value.orientation
		if not orientation.is_finite() or absf(orientation.length_squared()-1.)>.015:return
		basis=Basis(orientation.normalized())
	var tag:=int(value.get("order_tag",RoomCars.baseline(slot)))
	if not RoomCars.valid(tag):return
	if int(proxy.get_meta("room_tag",RoomCars.baseline(slot)))!=tag:
		if is_friend_passenger() and _passenger_owner_slot==slot:return
		proxy=_replace_room_slot(slot,RoomCars.MODELS[tag&15],basis,at,true)
		if not is_instance_valid(proxy):return
		if _join_owner_slot==slot:_clear_join()
		proxy.set_meta("room_tag",tag)
		state={} # A validated delivery is relocation, not interpolated driving.
	_set_beam_mode(proxy,int(value.get("beam_mode",1 if bool(value.get("headlights",false)) else 0)))
	_set_stop_lamps(proxy,bool(value.get("active",false)) and bool(value.get("braking",false)))
	state.target=Transform3D(basis,at)
	state.velocity=velocity
	state.updated=Time.get_ticks_msec()
	if is_friend_passenger() and _passenger_owner_slot==slot:
		var sound:Node3D=_sound_by_car.get(current)
		if is_instance_valid(sound):sound.update_peer_engine(value)
	if not state.get("has_target",false):
		# New peer/sequence: adopt its actual car, not a long lerp from an old stall.
		proxy.global_transform=state.target
		proxy.collision_layer=16 if _peer_position_clear(at,proxy) else 0
		proxy.show()
	state.pending_parking=false
	state.has_target=true
	_peer_cars[slot]=state

func _guest_car(slot:int)->RigidBody3D:
	return cars[slot] if slot in [1,2] and cars.size()==FLEET_SLOTS else null

func checkpoint_guest_condition()->PackedByteArray:
	var car:=_guest_car(_own_lan_car())
	return condition.checkpoint_one(car.instance_id) if lan_role=="guest" and is_instance_valid(car) else PackedByteArray()

func valid_guest_condition(data:PackedByteArray,slot:int=1)->bool:
	var car:=_guest_car(slot)
	return is_instance_valid(car) and condition.validate_checkpoint_one(car.instance_id,data)

func restore_guest_condition(data:PackedByteArray)->bool:
	var car:=_guest_car(_own_lan_car())
	return lan_role=="guest" and is_instance_valid(car) and car.restore_condition_checkpoint(data)

func checkpoint_guest_car()->Array:
	var car:=_guest_car(_own_lan_car())
	if lan_role!="guest" or not is_instance_valid(car):return []
	return [seat_index if aboard and current==car else -1,car.global_transform,car.linear_velocity,car.angular_velocity]

func restore_guest_car(receipt:Array,condition_bytes:=PackedByteArray(),room_tag:=-1)->bool:
	# Only the assigned guest car may resume; the other two are proxies.
	var car:=_guest_car(_own_lan_car())
	if lan_role!="guest" or not is_instance_valid(car) or receipt.size()!=9 or not receipt[6] is Transform3D:return false
	var t:Transform3D=receipt[6]
	var at:=t.origin
	if not land.valid_visit_position(at):return false
	var slot:=_own_lan_car()
	var tag:=RoomCars.baseline(slot) if room_tag==-1 else room_tag
	if not RoomCars.valid(tag):return false
	var model:String=RoomCars.MODELS[tag&15]
	var spec:=Catalog.get_stage_spec(model)
	var hull:Vector3=spec.dims
	var box:=BoxShape3D.new()
	box.size=Vector3(hull.x*.91,maxf(.4,hull.y-.32),hull.z*.93)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=box;query.collision_mask=WORLD_MASK
	query.exclude=[actor.get_rid(),car.get_rid()]
	var datum:Vector3=car.get_visual_datum_local_m() if car.model_key==model else Vector3(0.,-float(spec.cg),float(spec.wb)*(float(spec.front_share)-.5))
	query.transform=Transform3D(t.basis,t*datum+t.basis.y*(hull.y*.5+.12))
	var space:=land.get_world_3d().direct_space_state
	if not space.intersect_shape(query,1).is_empty():return false
	var supports:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.65,at-Vector3.UP*2.9,LAND_MASK,[actor.get_rid(),car.get_rid()])
	if space.intersect_ray(supports).is_empty():return false
	car=_replace_room_slot(slot,model,t.basis,at,true)
	if car==null:return false
	car.set_meta("room_tag",tag)
	if not condition_bytes.is_empty():car.restore_condition_checkpoint(condition_bytes)
	car.global_transform=t
	car.resume_after_recovery(at)
	var seat:int=receipt[5]
	if seat<0:return false
	_board(car,seat)
	if not aboard or current!=car:return false
	if seat==0:
		car.linear_velocity=receipt[7]
		car.angular_velocity=receipt[8]
	return true

func is_driver()->bool:
	return aboard and seat_index==0

func _register_cabin(car:RigidBody3D)->void:
	var sockets:Array=COROLLA_SEATS if car.model_key=="toyota_corolla_s_2012" else ASTRA_SEATS
	if car.model_key==BMW.MODEL:sockets=BMW.SEATS
	if car.model_key==PORSCHE.MODEL:sockets=PORSCHE.SEATS
	if car.model_key==NEXIA.MODEL:sockets=NEXIA.SEATS
	if RURAL.PROFILES.has(car.model_key):sockets=[RURAL.PROFILES[car.model_key].seat]
	preload("res://game/yozgand/district_seat_registry.gd").register(car,sockets)

func _seat_capacity(car:RigidBody3D)->int:
	return preload("res://game/yozgand/district_seat_registry.gd").capacity(car)

func _seat_local(car:RigidBody3D,seat:int)->Vector3:
	return preload("res://game/yozgand/district_seat_registry.gd").local(car,seat)

## Shared with guest rendering: visual root, not pelvis. The art faces +Z.
func seat_local_visual_frame(car:RigidBody3D,seat:int)->Transform3D:
	return preload("res://game/yozgand/chassis_seat_constraint.gd").frame(car.model_key,seat,_seat_local(car,seat),true)

func _side(seat:int)->float:
	return -1. if seat%2==0 else 1.

func _handle_local(seat:int,car:RigidBody3D=null)->Vector3:
	var row:=0 if seat<2 else 1
	if is_instance_valid(car) and car.model_key==BMW.MODEL:
		return Vector3(_side(seat)*BMW.HANDLE_X[row],BMW.HANDLE_Y[row],BMW.HANDLE_Z[row])
	if is_instance_valid(car) and car.model_key==PORSCHE.MODEL:
		return Vector3(_side(seat)*PORSCHE.HANDLE.x,PORSCHE.HANDLE.y,PORSCHE.HANDLE.z)
	if is_instance_valid(car) and car.model_key==NEXIA.MODEL:
		return Vector3(_side(seat)*NEXIA.HANDLE.x,NEXIA.HANDLE.y,NEXIA.HANDLE.z)
	if is_instance_valid(car) and RURAL.PROFILES.has(car.model_key):
		var h:Vector3=RURAL.PROFILES[car.model_key].handle
		return Vector3(_side(seat)*h.x,h.y,h.z)
	if is_instance_valid(car) and car.model_key=="toyota_corolla_s_2012":
		return Vector3(_side(seat)*float(COROLLA_HANDLE_X[row]),float(COROLLA_HANDLE_Y[row]),float(COROLLA_HANDLE_Z[row]))
	return Vector3(_side(seat)*float(ASTRA_HANDLE_X[row]),float(ASTRA_HANDLE_Y[row]),float(ASTRA_HANDLE_Z[row]))

func _door_point(car:RigidBody3D,seat:int)->Vector3:
	var h:=_handle_local(seat,car)
	var dims:Vector3=car.get_meta("hull_dims")
	var datum:Vector3=car.get_visual_datum_local_m()
	return car.to_global(datum+Vector3(_side(seat)*(dims.x*.5+.63),0.,h.z))

# Exterior interaction standing point in world space; indexed FL, FR, RL, RR.
func door_position(car:RigidBody3D,seat:int)->Vector3:
	return _door_point(car,seat) if seat>=0 and seat<_seat_capacity(car) else Vector3.INF

# Existing callers requesting a side without a row use the front door.
func _exit_point(car:RigidBody3D,side:float)->Vector3:
	return _door_point(car,0 if side<0. else 1)

func _can_reach_handle(car:RigidBody3D,seat:int,foot:Vector3,leeway:=0.0)->bool:
	if not foot.is_finite() or seat<0 or seat>=_seat_capacity(car) or not car.visible:return false
	var datum:Vector3=car.get_visual_datum_local_m()
	var at:Vector3=car.to_local(foot)-datum
	var dims:Vector3=car.get_meta("hull_dims")
	var h:=_handle_local(seat,car)
	# No entry through the cabin, bumper, opposite side, or upper floor.
	if at.x*_side(seat)<dims.x*.5-.04 or absf(at.y)>.85 or absf(at.z-h.z)>.74+leeway:return false
	if Vector2(at.x-h.x,at.z-h.z).length_squared()>pow(MAX_DOOR_REACH+leeway,2.):return false
	var ray:=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.93,car.to_global(datum+h),WORLD_MASK,[actor.get_rid(),car.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# The fourth car has no owner under the three-player wire protocol. It is
# usable normally in solo, but never publish its pose under another car's slot.
func _is_lan_spare(car:RigidBody3D)->bool:
	return _own_lan_car()>=0 and int(car.get_meta("initial_slot",-1))>=LAN_DRIVER_SLOTS

func _find_near()->void:
	selected=null;selected_seat=-1
	if _join_ticket>0:return
	var nearest:=INF
	for car in cars:
		var peer_slot:=_proxy_slot(car)
		var peer:=peer_slot>=0
		if _is_lan_spare(car) or not car.freeze or actor.global_position.distance_squared_to(car.global_position)>16.:continue
		if peer and not _peer_car_can_board(peer_slot):continue
		var datum:Vector3=car.get_visual_datum_local_m()
		var at:Vector3=car.to_local(actor.global_position)-datum
		var front:=0 if at.x<0. else 1
		for seat:int in [front,front+2]:
			if seat>=_seat_capacity(car):continue
			if (peer and seat==0) or (not peer and _seat_reserved(seat)):continue
			var h:=_handle_local(seat,car)
			var reach:=Vector2(at.x-h.x,at.z-h.z).length_squared()
			if reach>=nearest or not _can_reach_handle(car,seat,actor.global_position):continue
			nearest=reach;selected=car;selected_seat=seat

func _update_near(legacy_exists:bool)->void:
	if controls.menu_open or controls.phone_focus or (legacy_exists and controls.context_action==&"vehicle_enter"):
		selected=null;selected_seat=-1
		if controls.context_action==&"district_vehicle_enter":_context(&"","")
		return
	_find_near()
	if selected!=null:
		controls.set_meta(&"qualified_vehicle_identity","vehicle:%d:%d"%[selected.get_instance_id(),selected_seat])
		_context(&"district_vehicle_enter","Савор: %s · %s"%[selected.get_meta("map_name"),SEAT_NAMES[selected_seat]])
	elif controls.context_action==&"district_vehicle_enter":
		_context(&"","")

func _context(action:StringName,label:String)->void:
	if action!=&"district_vehicle_enter" and controls.has_meta(&"qualified_vehicle_identity"):controls.remove_meta(&"qualified_vehicle_identity")
	if controls.context_action==action and controls.context_label==label:return
	controls.context_action=action;controls.context_label=label
	controls.context_icon="vehicle_door" if action==&"district_vehicle_enter" else "hand"
	controls.queue_redraw()

# Actual independent left/right origins; two unshadowed lights only on an
# illuminated vehicle. Low and high reuse the same nodes, including both LODs.
func _set_beam_mode(car:RigidBody3D,mode:int)->void:
	mode=clampi(mode,0,2)
	if int(car.get_meta(&"beam_mode",0))==mode:return
	car.set_meta(&"beam_mode",mode)
	var toyota:bool=car.model_key=="toyota_corolla_s_2012"
	var bmw:bool=car.model_key==BMW.MODEL
	var porsche:bool=car.model_key==PORSCHE.MODEL
	var high:=mode==2
	var datum:Vector3=car.get_visual_datum_local_m()
	for side:int in [-1,1]:
		var node_name:="DistrictBeamLeft" if side<0 else "DistrictBeamRight"
		var spot:=car.get_node_or_null(node_name) as SpotLight3D
		if spot==null and mode!=0:
			spot=SpotLight3D.new();spot.name=node_name
			# Bound the work to two finite local lights; do not create a third
			# central lamp, volumetric cone, decal or two extra shadow passes.
			spot.shadow_enabled=false
			spot.light_color=Color("#fff6e5" if bmw else "#fff0d7" if toyota else "#fff1cc")
			spot.light_specular=.5
			car.add_child(spot)
		if spot==null:continue
		if mode!=0:
			# Use each real authored optic, not a single light at bumper centre.
			# Slight outward toe gives near beam width while high reaches ahead.
			var half_width:=((.633 if high else .716) if toyota else (.49 if high else .63))
			spot.position=datum+Vector3(side*half_width,.683 if toyota else .65,-2.12 if toyota else -2.05)
			if bmw:spot.position=datum+Vector3(side*(.61 if high else .756),.635,-2.24)
			if porsche:spot.position=datum+Vector3(side*.72,.690,-1.82)
			var measured:Vector3=preload("res://game/yozgand/district_traffic_lamps.gd").optic(car.model_key)
			if measured.is_finite():spot.position=datum+Vector3(side*measured.x,measured.y,measured.z)
			# Low axis pitches downward; the cone's top just grazes the horizon.
			# High axis is near-level and its energy reaches farther along road.
			spot.rotation=Vector3(deg_to_rad(-1.8 if high else -14.),deg_to_rad(-float(side)*(.35 if high else 1.1)),0.)
			spot.spot_angle=13.5 if high else 15.5
			spot.spot_angle_attenuation=1.0
			spot.spot_attenuation=.82 if high else .92
			spot.spot_range=82.0 if high else 43.0
			spot.light_energy=6.0 if high else 3.15
		spot.visible=mode!=0
	car.set_drive_lamps(mode,bool(car.get_meta(&"service_stops_lit",false)))

# Boolean fallback for legacy peers and actual disconnected-car teardown.
func _set_headlights(car:RigidBody3D,on:bool)->void:
	_set_beam_mode(car,1 if on else 0)

func _headlights_on(car:RigidBody3D)->bool:
	return int(car.get_meta(&"beam_mode",0))>0

func _set_stop_lamps(car:RigidBody3D,braking:bool)->void:
	if bool(car.get_meta(&"service_stops_lit",false))==braking:return
	car.set_meta(&"service_stops_lit",braking)
	car.set_drive_lamps(int(car.get_meta(&"beam_mode",0)),braking)

func input_action(action:StringName)->bool:
	if not aboard:
		if action==&"district_vehicle_enter":
			if not controls.enabled or controls.menu_open or controls.phone_focus or controls.context_action!=action:return true
			var shown:=selected
			var shown_seat:=selected_seat
			_find_near()
			if is_instance_valid(shown) and shown==selected and shown_seat==selected_seat:
				var owner_slot:=_proxy_slot(shown)
				if owner_slot>=0:
					_join_serial=1+_join_serial%0x3ffffffe
					if is_instance_valid(_lan) and _lan.request_passenger(_join_serial,shown_seat,owner_slot):
						_join_ticket=_join_serial;_join_seat=shown_seat;_join_owner_slot=owner_slot
						_join_deadline=Time.get_ticks_msec()+3200
						_context(&"","")
				elif orders_enabled():_begin_solo_entry(shown,shown_seat)
				else:_board(shown,shown_seat)
			else:_update_near(false)
			return true
		return false
	if action==&"exit_vehicle":
		_leave()
		return true
	if action in [&"range_p",&"range_d",&"range_n",&"range_r"]:
		if is_driver() and not _paused and controls.enabled and not controls.menu_open and not controls.phone_focus:
			var next:= {&"range_p":0,&"range_d":1,&"range_n":2,&"range_r":-1}
			if current.select_driver_range(int(next[action])):controls.show_drive_range(int(next[action]))
			else:_message("Аввал мошинро боздоред.")
		return true
	if action==&"engine_power":
		if is_driver() and not _paused and controls.enabled and not controls.menu_open and not controls.phone_focus:
			var running:=not bool(current.ignition_requested)
			if current.set_driver_ignition(running):controls.show_ignition(running)
			else:_message("Мошинро боздоред ва P ё N интихоб кунед.")
		return true
	if action==&"lights":
		if is_driver() and not _paused and not controls.menu_open and not controls.phone_focus:
			var mode:=(int(current.get_meta(&"beam_mode",0))+1)%3
			_set_beam_mode(current,mode)
			_message(["Фарҳо: хомӯш","Фарҳо: наздик","Фарҳо: дур"][mode])
		return true
	if action==&"horn":
		if is_driver() and is_instance_valid(car_sound):car_sound.horn()
		return true
	if action==&"camera":
		_interior=not _interior
		# A drag may still be queued in the very frame the camera button fires.
		# Each mode starts neutral, independent of ALL previous orbit/look input.
		controls.consume_look()
		_look=Vector2.ZERO
		_update_camera(0.)
		camera.reset_physics_interpolation()
		if not is_driver():actor.avatar.set_first_person(_interior)
		return true
	# Never let riding inputs fall through to on-foot actions or another chassis.
	return action in [&"accelerate",&"brake",&"steer",&"reverse",&"horn",&"jump",&"secondary",&"district_vehicle_enter",&"vehicle_enter"]

func pause_inputs(paused:bool)->void:
	if paused==_paused:return
	_paused=paused
	if is_driver() and is_instance_valid(current) and paused:
		current.request_control(0.,1.,0.,true,0.)
		_set_stop_lamps(current,true)

func _message(s:String)->void:
	_alert.text=s;_notice=3.

func _entry_eligible(car:RigidBody3D,seat:int)->bool:
	return orders_enabled() and is_instance_valid(car) and car.freeze and not aboard and not _paused and controls.enabled and not controls.menu_open and not controls.phone_focus and actor.enabled and actor.is_on_floor() and not actor.sitting and not actor.in_water and not actor.crouch_active() and controls.movement().length_squared()<.01 and not _seat_reserved(seat) and _can_reach_handle(car,seat,actor.global_position) and (not is_instance_valid(session.handset) or not session.handset.is_out()) and (not is_instance_valid(session.district_map) or not session.district_map.is_large_open())

func _begin_solo_entry(car:RigidBody3D,seat:int)->void:
	if _entry_seat>=0 or not _entry_eligible(car,seat):return
	if not actor.avatar.ready_for_animation or not actor.avatar.action_name.is_empty():return
	# No cinematic camera takeover, movement lock, or fake door movement.
	var datum:Vector3=car.get_visual_datum_local_m()
	actor.avatar.set_interaction_target(car.to_global(datum+_handle_local(seat,car)),true)
	actor.avatar.play_action("door")
	_entry_car=car;_entry_seat=seat;_entry_elapsed=0.;_entry_finished=false;_entry_contact_gap=INF
	_context(&"","")

func _on_solo_entry_action(action:String,phase:String)->void:
	if _entry_seat<0 or action!="door":return
	if phase=="contact" and is_instance_valid(_entry_car):
		var target:Vector3=_entry_car.to_global(_entry_car.get_visual_datum_local_m()+_handle_local(_entry_seat,_entry_car))
		_entry_contact_gap=actor.avatar.get_hand_transform().origin.distance_to(target)
	if phase=="finished":_entry_finished=true

func _cancel_solo_entry()->void:
	_entry_car=null;_entry_seat=-1;_entry_elapsed=0.;_entry_finished=false
	if is_instance_valid(actor) and is_instance_valid(actor.avatar):actor.avatar.cancel_door_reach()

func _tick_solo_entry(delta:float)->void:
	if not _entry_eligible(_entry_car,_entry_seat):
		_cancel_solo_entry();return
	_entry_elapsed+=delta
	if not _entry_finished:
		# Only the actual animation-finished signal can commit the seat change.
		if actor.avatar.action_name!="door" or _entry_elapsed>1.5:_cancel_solo_entry()
		return
	if not actor.avatar.action_name.is_empty():
		_cancel_solo_entry();return
	if not is_finite(_entry_contact_gap) or _entry_contact_gap>ENTRY_CONTACT_TOLERANCE:
		_cancel_solo_entry();_message("Ба дастаи дар наздиктар шавед.");return
	var car:=_entry_car
	var seat:=_entry_seat
	_cancel_solo_entry()
	_board(car,seat)

func _board(car:RigidBody3D,seat:int,ticket:=0)->void:
	if controls.menu_open or controls.phone_focus or aboard or seat<0 or seat>=_seat_capacity(car) or _is_lan_spare(car):return
	if car.model_key in [PORSCHE.MODEL,NEXIA.MODEL] or RURAL.PROFILES.has(car.model_key):
		car.far_visual(false)
		if not car.has_near_visual():
			_message("Мошин омода мешавад.");return
	var owner_slot:=_proxy_slot(car)
	var peer:=owner_slot>=0
	if peer and (ticket<=0 or seat==0):return
	if not peer and (_seat_reserved(seat) or not car.freeze):return
	_passenger_ticket=ticket if peer else 0
	_passenger_owner_slot=owner_slot if peer else -1
	_boarding_foot=actor.global_position if peer else Vector3.INF
	_last_passenger_foot=_boarding_foot
	_next_passenger_foot=Time.get_ticks_msec()+900
	if is_instance_valid(session.handset):session.handset.pocket()
	current=car;seat_index=seat;aboard=true;selected=null;selected_seat=-1
	car_sound=_sound_by_car.get(car)
	current.far_visual(false)
	if is_instance_valid(car_sound):car_sound.boarded(seat,_door_point(car,seat))
	if car._art.has("cabin_courtesy"):car._art.cabin_courtesy.door_passage(true,session.handset)
	if is_driver():
		current.begin_driver_range()
		current.freeze=false
		current.sleeping=false
		current.set_process(true)
	elif not peer:
		# Local-only parked passenger retains the original handbrake setup.
		current.request_control(0.,1.,0.,true,0.)
	# Remote passengers never write inputs or toggle the owner's chassis.
	_saved=current.global_transform
	_recovery_trail.clear();_recovery_failed=false;_edge_check_ticks=0;_edge_blocked=false
	if is_driver() and _recovery_footprint_ok(_saved):_recovery_trail.append(_saved)
	_bad_ticks=0;_look=Vector2.ZERO;_interior=false
	_first_person=actor.first_person
	_facing_snapshot=actor.yaw
	actor.reset_motion();actor.stand_up()
	actor.enabled=false
	actor.collision_shape.set_deferred("disabled",true)
	actor.avatar.set_first_person(false)
	actor.avatar.set_swimming(false)
	actor.avatar.set_instant_vehicle_pose(true,not is_driver())
	_seat_link.attach(actor,car,_seat_local(car,seat),seat_local_visual_frame(car,seat))
	_sync_seat(0.,true)
	controls.vehicle_mode=true;controls.driver_controls=is_driver()
	controls.range_selector_active=is_driver();controls.show_drive_range(0);controls.show_ignition(true)
	controls.show_engine_running(current.driver_engine_running() if is_driver() else false)
	controls.show_beam_mode(int(current.get_meta(&"beam_mode",0)) if is_driver() else 0)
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
	if not aboard:return
	var status:Dictionary=_peer_cars.get(_passenger_owner_slot,{})
	var speed:Vector3=status.get("velocity",Vector3.ZERO) if is_friend_passenger() else current.linear_velocity
	if speed.length_squared()>.70*.70 or current.global_basis.y.y<.70 or (is_friend_passenger() and Time.get_ticks_msec()-int(status.get("updated",-1))>=2500):
		_message("Пеш аз фаромадан мошинро боздоред.");return
	var place:=_safe_exit(current,seat_index)
	if place.is_empty():
		_message("Барои фаромадан ҷои бехатар нест.");return
	_complete_leave(place.at,place.door)

# A prospective standing exit must fit the entire actual player capsule,
# including the existing 4 cm safe-foot offset. A shorter test can accept
# a ceiling that the real standing body immediately overlaps.
func _standing_capsule()->CapsuleShape3D:
	var capsule:=CapsuleShape3D.new()
	var actual:=actor.collision_shape.shape as CapsuleShape3D
	capsule.radius=actual.radius
	capsule.height=actor._standing_height
	return capsule

func _standing_check(floor:Vector3)->bool:
	if not land.valid_visit_position(floor):return false
	var capsule:=_standing_capsule()
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=capsule;q.collision_mask=WORLD_MASK;q.exclude=[actor.get_rid()]
	q.transform.origin=floor+Vector3.UP*(.04+capsule.height*.5)
	return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

func _safe_exit(car:RigidBody3D,seat:int)->Dictionary:
	var at:=Vector3.INF
	var chosen:=-1
	var capsule:=_standing_capsule()
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=capsule;q.collision_mask=WORLD_MASK;q.exclude=[actor.get_rid()]
	var space:=get_world_3d().direct_space_state
	var peer:=_proxy_slot(car)>=0
	var doors:=preload("res://game/yozgand/district_seat_registry.gd").exit_candidates(car,seat,peer,not peer)
	for door:int in doors:
		# Each authored door must still have support, a full standing space
		# and a clear path from the handle. Do not exit through a wall.
		var anchor:=_door_point(car,door)
		var datum:Vector3=car.get_visual_datum_local_m()
		var handle:Vector3=car.to_global(datum+_handle_local(door,car))
		if door!=seat and not peer and _seat_reserved(door):continue
		for offset:Vector2 in [Vector2.ZERO,Vector2(.25,0.),Vector2(.15,-.27),Vector2(.15,.27)]:
			var point:=anchor+car.global_basis*Vector3(_side(door)*offset.x,0.,offset.y)
			var hit:=_ground(Vector2(point.x,point.z),[actor.get_rid(),car.get_rid()])
			if hit.is_empty() or not land.valid_visit_position(hit.position):continue
			q.transform.origin=hit.position+Vector3.UP*(.04+capsule.height*.5)
			if not space.intersect_shape(q,1).is_empty():continue
			var path:=PhysicsRayQueryParameters3D.create(handle,q.transform.origin,WORLD_MASK,[actor.get_rid(),car.get_rid()])
			if not space.intersect_ray(path).is_empty():continue
			at=hit.position+Vector3.UP*.04;chosen=door;break
		if chosen!=-1:break
	return {"at":at,"door":chosen} if at.is_finite() else {}

func _complete_leave(at:Vector3,chosen:int,notify_owner:=true)->void:
	if is_driver():
		# The lamp switch is a chassis state, not a driver animation. Leave
		# the selected beam and tail running lights on; release only stop LEDs.
		_set_stop_lamps(current,false)
	if is_instance_valid(session.handset):session.handset.pocket()
	if is_driver():
		current.request_control(0.,1.,0.,true,0.)
		current.ignition_requested=false
		current.linear_velocity=Vector3.ZERO;current.angular_velocity=Vector3.ZERO
		current.sync_visual_wheels(0.)
		current.freeze=true;current.set_process(false)
		current._refresh_bmw_cluster()
	if notify_owner and is_friend_passenger() and is_instance_valid(_lan):_lan.release_passenger(_passenger_ticket,_passenger_owner_slot)
	_passenger_ticket=0;_passenger_owner_slot=-1;_boarding_foot=Vector3.INF;_last_passenger_foot=Vector3.INF
	_seat_link.release(actor)
	actor.global_position=at;actor.last_safe_position=at
	actor.yaw=current.global_rotation.y
	actor.enabled=true;actor.first_person=_first_person
	actor.avatar.set_instant_vehicle_pose(false)
	actor.avatar.set_first_person(_first_person)
	actor.avatar.position=Vector3.ZERO
	actor.collision_shape.set_deferred("disabled",false)
	actor.reset_motion()
	# On-foot view was paused during the drive. Align its pivot before
	# activating the camera, without changing the retained up/down look.
	actor.pivot.rotation=Vector3(actor.pitch,actor.yaw,0.)
	actor.avatar.rotation=Vector3(0.,actor.yaw+PI,0.)
	actor.pivot.reset_physics_interpolation()
	actor.reset_physics_interpolation()
	actor.camera.make_current()
	if is_instance_valid(camera) and camera.get_parent()!=self:camera.reparent(self,false)
	controls.vehicle_mode=false;controls.driver_controls=false
	controls.range_selector_active=false;controls.show_drive_range(0)
	controls.show_engine_running(false);controls.show_beam_mode(0)
	controls.reset_input();controls.queue_redraw()
	if chosen!=seat_index:
		if (chosen^seat_index)&2:_message("Аз дари дигари бехатар фаромадед.")
		else:_message("Дар ин тараф ҷой нест. Аз дари муқобил фаромадед.")
	if is_instance_valid(car_sound):car_sound.left(_door_point(current,chosen))
	if current._art.has("cabin_courtesy"):current._art.cabin_courtesy.door_passage(false,null)
	current=null;seat_index=-1;aboard=false;occupant_changed.emit(false)

func _sync_seat(delta:float,_snap:=false)->void:
	var forward:Vector3=-current.global_basis.z
	if Vector2(forward.x,forward.z).length_squared()>.00001:
		actor.yaw=atan2(-forward.x,-forward.z)
	# Azimuth is world-relative for gameplay, but local for the skin. The
	# socket owns all three axes; animation may articulate bones, not detach.
	if is_driver():
		var docked:bool=controls.phone_focus and is_instance_valid(session.handset) and is_instance_valid(session.handset.phone) and bool(session.handset.phone.mounted())
		if (controls.phone_focus and not docked) or actor.avatar._phone_desired>.01:
			actor.avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.)
		else:
			preload("res://game/yozgand/district_wheel_grip.gd").apply(actor.avatar,current,current.get_steering_center_rad())
	if is_driver() or actor.avatar.held_pose_update.is_valid():
		actor.avatar.update_motion(delta,Vector3.ZERO,true,false,true,0.,_interior)

# Only save legal, upright, complete car footprints. This avoids poisoning
# the recovery point when a car is just outside the route, heading inward.
func _recovery_footprint_ok(t:Transform3D)->bool:
	if not is_instance_valid(current) or not RecoveryResume.transform_ok(land,t):return false
	var dims:Vector3=current.get_meta("hull_dims",Vector3.ZERO)
	if dims==Vector3.ZERO:return false
	for x:float in [-1.,1.]:
		for z:float in [-1.,1.]:
			if not land.valid_visit_position(t.origin+t.basis*Vector3(x*(dims.x*.5+.4),0.,z*(dims.z*.5+.4))):return false
	return true

func _remember_drive_recovery(here_ok:bool,ahead_ok:bool,fallen:bool,grounded:int)->void:
	if not here_ok or not ahead_ok or fallen or grounded<3:return
	var t:=current.global_transform
	if not _recovery_trail.is_empty() and _recovery_trail.back().origin.distance_squared_to(t.origin)<16.:return
	if not _recovery_footprint_ok(t):return
	_saved=t;_recovery_trail.append(t)
	if _recovery_trail.size()>4:_recovery_trail.pop_front()

func _find_drive_recovery(at:Vector3)->Variant:
	var candidates:Array[Transform3D]=_recovery_trail.duplicate()
	var parked:Variant=current.get_meta("parked_transform") if current.has_meta("parked_transform") else null
	if parked is Transform3D:candidates.push_front(parked)
	for i:int in range(candidates.size()-1,-1,-1):
		var t:Transform3D=candidates[i]
		if not _recovery_footprint_ok(t):continue
		if at.is_finite() and t.origin.distance_squared_to(at)>175.*175.:continue
		if at.is_finite() and t.origin.distance_squared_to(at)<1. and current.global_basis.y.dot(Vector3.UP)>=.35 and land.valid_visit_position(at):continue
		if RecoveryCheckpoint.clear_supported(self,current,t):return t
	# History may be stale or blocked by traffic. Search a bounded nearby
	# roadside footprint using the existing authoritative ground/overlap gate.
	var route:Node3D=land.get("corridor")
	if not at.is_finite() or not is_instance_valid(route) or not is_instance_valid(orders):return null
	var trace:Vector3=route.nearest(Vector2(at.x,at.z))
	if not trace.is_finite() or trace.z>150.:return null
	var dims:Vector3=current.get_meta("hull_dims",Vector3.ZERO)
	for ahead:float in [0.,8.,-8.,16.,-16.]:
		var centre:Vector3=route.point_at(trace.x+ahead)
		var forward:Vector3=(route.point_at(trace.x+ahead+1.)-route.point_at(trace.x+ahead-1.)).slide(Vector3.UP).normalized()
		var right:=forward.cross(Vector3.UP)
		for side:float in [-8.,8.,-11.,11.,-2.0,2.0,0.]:
			var pos:=centre+right*side
			pos.y=land.visit_floor_at(pos.x,pos.z)
			if not pos.is_finite():continue
			var slot:Dictionary=orders.validate(pos,atan2(-forward.x,-forward.z),dims,current,false)
			if slot.is_empty():continue
			var basis:Basis=slot.basis
			var t:=Transform3D(basis,slot.anchor-basis*current.get_visual_datum_local_m()+basis.y*.016)
			if _recovery_footprint_ok(t) and RecoveryCheckpoint.clear_supported(self,current,t):return t
	return null

func _drive(delta:float)->void:
	if not is_driver():return
	# Draw the actual selected optics and combustion, never a second UI toggle.
	# The setters only repaint on a changed state.
	controls.show_engine_running(current.driver_engine_running())
	controls.show_beam_mode(int(current.get_meta(&"beam_mode",0)))
	var at:=current.global_position
	var speed:Vector3=current.linear_velocity
	var ahead:=at+Vector3(speed.x,0,speed.z)*.46
	var here_ok:bool=land.valid_visit_position(at)
	var valid:bool=land.valid_visit_position(ahead)
	var floor_y:float=land.visit_floor_at(at.x,at.z)
	var fallen:bool=(is_finite(floor_y) and at.y<floor_y-3.) or current.global_basis.y.dot(Vector3.UP)<.35
	var axes:Vector3=controls.drive_input()
	var wants_motion:bool=absf(axes.x)>.1 and not _paused and not controls.menu_open and not controls.phone_focus
	# A center just inside the 39 m boundary can still leave the entire
	# hull outside it. Check at 6 Hz only during a near-stopped drive input.
	if wants_motion and speed.length_squared()<4.:
		_edge_check_ticks-=1
		if _edge_check_ticks<=0:
			_edge_check_ticks=10
			_edge_blocked=not _recovery_footprint_ok(current.global_transform)
	else:
		_edge_check_ticks=0;_edge_blocked=false
	var brake:bool=_paused or controls.menu_open or controls.phone_focus or not here_ok or not valid or fallen
	if brake:axes=Vector3(0,0,1)
	var handbrake:float=controls.rear_brake_input() if not brake else 0.0
	current.request_control(axes.x,axes.z,axes.y,brake,0.,handbrake)
	_set_stop_lamps(current,axes.z>.04 or current.service_brake_applied())
	var grounded:int=current.get_grounded_wheel_count()
	_remember_drive_recovery(here_ok,valid,fallen,grounded)
	_bad_ticks=_bad_ticks+1 if fallen or not here_ok or _edge_blocked else 0
	if _bad_ticks>=120:
		var target:Variant=_find_drive_recovery(at)
		_bad_ticks=0
		if target is Transform3D:
			current.global_transform=target
			current.reset_physics_interpolation()
			current.linear_velocity=Vector3.ZERO;current.angular_velocity=Vector3.ZERO
			current.sleeping=false
			current.resume_after_recovery(target.origin)
			_saved=target;_recovery_trail.clear();_recovery_trail.append(target)
			_recovery_failed=false;_edge_check_ticks=0;_edge_blocked=false
			_message("Мошин ба ҷои бехатар баргашт.")
		elif not _recovery_failed:
			_recovery_failed=true
			_message("Ҷойи бехатар ёфт нашуд. Мошин боздошта шуд.")
	elif here_ok and not fallen:_recovery_failed=false
	_update_camera(delta)

func _update_camera(delta:float)->void:
	var look:Vector2=controls.consume_look()*actor.sensitivity
	_look.x=clampf(_look.x-look.x*.0022,-1.18,1.18)
	_look.y=clampf(_look.y-look.y*.0022*(-1.0 if actor.invert_y else 1.0),-.48,.48)
	var basis:=Basis(Vector3.UP,current.global_rotation.y)
	if _interior:
		basis=current.global_basis.orthonormalized()
		var eye:=CABIN_EYE
		var pitch:=_look.y
		if is_driver() and current.model_key=="opel_astra_g":
			# Authored eye (-.36,1.155,.05), accounting for the -.037 registration.
			eye=Vector3(0.,.709,.008)
			pitch-=.34
		elif current.model_key==BMW.MODEL:
			eye=BMW.DRIVER_EYE if is_driver() else BMW.CABIN_EYE
			pitch+=BMW.DRIVER_PITCH if is_driver() else -.12
		elif current.model_key==PORSCHE.MODEL:
			eye=(PORSCHE.DRIVER_VIEW if is_driver() else PORSCHE.PASSENGER_VIEW)-Vector3(PORSCHE.SEATS[seat_index])
			pitch+=PORSCHE.DRIVER_PITCH if is_driver() else PORSCHE.PASSENGER_PITCH
		elif current.model_key==NEXIA.MODEL:
			eye=NEXIA.EYE
			pitch-=.10
		elif RURAL.PROFILES.has(current.model_key):
			eye=RURAL.PROFILES[current.model_key].eye
			pitch-=.10
		elif is_driver() and current.model_key=="toyota_corolla_s_2012":
			eye=Vector3(0.,.664,-.075)
			pitch-=.16
		# Seat cameras must inherit the chassis' final physics/render pose. A
		# once-per-tick global copy trails by v*dt when the solver moves next.
		if camera.get_parent()!=current:camera.reparent(current,false)
		camera.transform=Transform3D(Basis(Vector3.UP,_look.x)*Basis(Vector3.RIGHT,pitch),_seat_local(current,seat_index)+eye)
	else:
		if camera.get_parent()!=self:camera.reparent(self,false)
		var center:Vector3=current.global_position+Vector3.UP*.67
		var want:=center+basis*Vector3(0,1.86-_look.y*2.,5.72).rotated(Vector3.UP,_look.x)
		var q:=PhysicsRayQueryParameters3D.create(center,want,WORLD_MASK,[current.get_rid(),actor.get_rid()])
		var hit:=get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():want=hit.position+hit.normal*.18
		if want.distance_squared_to(center)>.025:camera.global_transform=Transform3D(Basis.looking_at(center-want,Vector3.UP),want)
	camera.near=.04 if _interior and is_driver() else .075
	camera.fov=71. if not _interior else 77.
