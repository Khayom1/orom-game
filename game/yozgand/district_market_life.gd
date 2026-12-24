extends Node3D
## District workday: supply chain and outdoor civic staff on existing sites.
## Far workers have only a schedule. The same four nearby people can work or shop.
signal market_docket_changed

const Customers := preload("res://game/yozgand/panj_market_customers.gd")
const Day := preload("res://game/yozgand/market_day.gd")
const Civic := preload("res://game/yozgand/civic.json")
const IN_RANGE := 58.0
const OUT_RANGE := 79.0
const LOOKUP_INTERVAL := 0.25
const DESKS := [&"loader", &"seller", &"dropbox"]
const DROP_BOX_LOCAL := Vector3(-3.45,0.0,7.35)
const MAX_LOCAL_WORKERS := 4
const MASK := 1 | 2 | 4 | 16
const DOCKET_ACTION := &"district_market_docket"
const DESK_RANGE := 2.35
var clock := Day.new()
var session: CanvasLayer
var player: CharacterBody3D
var land: Node3D
# Interface used only by the established NPC locomotion and bounded collision planner.
var lodges: Node3D
var rain := 0.0
var wind := 0.28
var nav := AStarGrid2D.new()
var workers := {}
var resident_director:Node3D
var market_customers := Customers.new()
var anchors := {}
var _village_posts := {}
var _all_roles: Array[StringName] = []
var _refresh := 0.0
var _last_minute := -1
var state := {}
var _shape := CapsuleShape3D.new()
var _advertised := &""
var _paper_notice: Label
var _paper_notice_left := 0.0
var _drop_box: StaticBody3D

class Worker extends "res://game/npc.gd":
	var duty: StringName
	func _ready() -> void:
		super()
		remove_meta("interaction_label")
	func _decide() -> void:
		pass # Only the district director may change the assigned post.
	func allows_detour(at:Vector3)->bool:
		# Select alternate steps only on the apron/verge and authored pedestrian
		# crossings. A stationary obstruction is not permission to wander out
		# into free-flowing traffic. Normal forward travel still uses its path.
		if not String(actor_id).begins_with("panj_"):return true
		var town:Node3D=ecosystem.land.panj
		if not is_instance_valid(town) or not town.built:return true
		var legacy:Vector3=town.to_local(at)+town.LEGACY_ARRIVAL
		var point:=Vector2(legacy.x,legacy.z)
		for row:Dictionary in WaterLayout.CHASHMASOR_STREETS:
			var width:float=row.width+.30
			for i in row.points.size()-1:
				var a:Vector3=row.points[i];var z:Vector3=row.points[i+1]
				if not Rect2(Vector2(a.x,a.z),Vector2.ZERO).expand(Vector2(z.x,z.z)).grow(width).has_point(point):continue
				if Geometry2D.get_closest_point_to_segment(point,Vector2(a.x,a.z),Vector2(z.x,z.z)).distance_squared_to(point)>width*width:continue
				# Market commute lanes run up the central fork from (280,1483)
				# with authored lateral offsets up to 1.05 m. Keep the whole
				# actual crossing usable, not only its mathematical centre.
				if point.y>=1482.5 and point.y<=1504.:
					# The fork is a shared road/pedestrian crossing. Give the
					# crossing enough lateral room to walk behind a van that
					# has already yielded; never follow the van down its lane.
					var crossing_half:=3.15 if point.y>=1492. and point.y<=1500. else 1.52
					if absf(point.x-280.)<=crossing_half:return true
				for crossing:Array in WaterLayout.CHASHMASOR_WALKS:
					if Geometry2D.get_closest_point_to_segment(point,crossing[0],crossing[1]).distance_squared_to(point)<1.12*1.12:return true
				return false
		return not town.arrival_asphalt_at(at)
	func take_post(new_duty: StringName, target: Vector3) -> void:
		if duty == new_duty and destination.is_equal_approx(target): return
		duty = new_duty
		set_meta(&"market_duty", duty)
		obstacle_steering.reset()
		route.clear()
		destination = target
		state = "walk"
		var delta_xz := Vector2(target.x-global_position.x,target.z-global_position.z)
		if delta_xz.length_squared() > 0.16: route.append(target)

func setup(visit: CanvasLayer) -> void:
	session = visit
	land = visit.world
	player = visit.visitor
	_prepare_sites()
	# Reuse the current interaction slot and touch router. No new buttons,
	# modal menus, keyboard shortcuts or action indices.
	session.visit_controls.action_requested.connect(_docket_action)
	_paper_notice = Label.new()
	_paper_notice.name = "DistrictMarketFeedback"
	_paper_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paper_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_paper_notice.add_theme_font_size_override("font_size", 23)
	_paper_notice.add_theme_color_override("font_outline_color", Color("#15201b"))
	_paper_notice.add_theme_constant_override("outline_size", 8)
	_paper_notice.z_index = 5
	_paper_notice.hide()
	session.layer_ui.add_child(_paper_notice)
	_paper_notice.anchor_left = .11
	_paper_notice.anchor_right = .89
	_paper_notice.anchor_top = .16
	_paper_notice.anchor_bottom = .16
	var people := preload("res://game/people/district_people.gd").new()
	people.name = "DistrictResidents"
	add_child(people)
	people.setup(session,clock.now);resident_director=people

# Shared authored civic posts. Preparing them alone creates no Solo UI, save,
# receipt, worker body, or market simulation.
func _prepare_sites() -> void:
	_shape.radius = 0.34
	_shape.height = 1.72
	nav.cell_size = Vector2.ONE
	# Only the small bounded local planner samples it; this is not a baked map.
	nav.region = Rect2i(-1100, -1100, 5000, 7600)
	_all_roles.assign([&"loader", &"seller"])
	for role: StringName in Day.SERVICES: _all_roles.append(role)
	for c: Dictionary in Civic.data:
		var gate := Vector2(c.gate[0], c.gate[1])
		var join := Vector2(c.join[0], c.join[1])
		var pavement := (join - gate).normalized()
		var side := Vector2(-pavement.y, pavement.x)
		if c.id == "shop":
			_village_posts[&"loader"] = PackedVector2Array([gate+0.8*side+0.7*pavement,gate+0.8*side+3.0*pavement,gate+0.8*side+4.9*pavement])
		for role: StringName in Day.SERVICES:
			var spec: Array = Day.SERVICES[role]
			if spec[1] or c.id != spec[0]: continue
			# All points are outside the gate on its actual pedestrian approach,
			# never at an invented house, in the road center, or indoors.
			_village_posts[role] = PackedVector2Array([
				gate.lerp(join,.24)+.80*side,
				gate.lerp(join,.49)+.80*side,
				gate.lerp(join,.74)+.80*side,
			])

func ground(x: float, z: float) -> float:
	return land.visit_floor_at(x, z)

func _resolve_sites() -> void:
	for role: StringName in _village_posts:
		if anchors.has(role): continue
		var pts := PackedVector3Array()
		for q in _village_posts[role]: pts.append(Vector3(q.x, ground(q.x,q.y), q.y))
		anchors[role] = pts
	if anchors.has(&"seller"): return
	var panj: Node3D = land.get("panj") as Node3D
	if not is_instance_valid(panj) or not panj.built: return
	var bazaar: Node3D = panj.art.get("bazaar") as Node3D
	if not is_instance_valid(bazaar): return
	# East of the central spine, outside the stall posts, in bazaar-local metres.
	var a := PackedVector3Array()
	for p: Vector3 in [Vector3(1.1,0,7.7), Vector3(1.1,0,4.0), Vector3(1.1,0,2.5)]:
		a.append(bazaar.to_global(p))
	anchors[&"seller"] = a
	_build_drop_box(bazaar)
	for role: StringName in Day.SERVICES:
		var spec: Array = Day.SERVICES[role]
		if not spec[1]: continue
		var building: Node3D = panj.art.get(spec[0]) as Node3D
		if not is_instance_valid(building) or not panj.gates.has(spec[0]): continue
		var gate: Vector3 = panj.gates[spec[0]]
		var towards_street := gate - building.global_position
		towards_street.y = 0.0
		towards_street = towards_street.normalized()
		var side := Vector3(-towards_street.z,0,towards_street.x)
		var posts := PackedVector3Array()
		for distance: float in [0.55,2.25,3.95]:
			var at := gate + .82*side + distance*towards_street
			at.y = ground(at.x, at.z)
			posts.append(at)
		anchors[role] = posts

func _build_drop_box(bazaar: Node3D) -> void:
	# Sole fixed envelope slot, outside the stall boxes and safely to the
	# west of the central north/south pedestrian spine used by the seller.
	_drop_box = StaticBody3D.new()
	_drop_box.name = "PanjInvoiceDropBox"
	_drop_box.position = DROP_BOX_LOCAL
	_drop_box.collision_layer = 1
	_drop_box.collision_mask = 0
	_drop_box.set_meta(&"impact_material",&"metal")
	bazaar.add_child(_drop_box)
	var collision := CollisionShape3D.new()
	var envelope := BoxShape3D.new()
	envelope.size = Vector3(.49,1.09,.32)
	collision.shape = envelope
	collision.position.y = .545
	_drop_box.add_child(collision)
	_box_part("Pedestal",Vector3(.29,.11,.27),Vector3(0,.055,0),Color("#566561"))
	_box_part("Body",Vector3(.44,.91,.28),Vector3(0,.555,0),Color("#365450"))
	_box_part("Cap",Vector3(.49,.075,.32),Vector3(0,1.055,0),Color("#56716a"))
	_box_part("Slot",Vector3(.32,.032,.012),Vector3(0,.92,.149),Color("#212b26"))
	_box_part("Plate",Vector3(.38,.102,.009),Vector3(0,.755,.148),Color("#c0b489"))
	var sign := Label3D.new()
	sign.name = "InvoicePlate"
	sign.text = "ВАРАҚАҲО"
	sign.font_size = 38
	sign.pixel_size = .00155
	sign.modulate = Color("#202321")
	sign.outline_size = 0
	sign.position = Vector3(0,.755,.154)
	_drop_box.add_child(sign)

func _box_part(part_name: String, dimensions: Vector3, at: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	var box := BoxMesh.new()
	box.size = dimensions
	part.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = .72
	part.material_override = material
	part.position = at
	_drop_box.add_child(part)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player): return
	var tick: bool = session.active() and not session.visit_controls.menu_open and not session._app_paused and session._app_focused
	if not tick:
		for body in workers.values():
			body.set_physics_process(false)
		_clear_advertised()
		_paper_notice.hide()
		return
	clock.advance(delta)
	_paper_notice_left = maxf(_paper_notice_left - delta, 0.0)
	var hud_ready := _can_use_desk()
	_paper_notice.visible = hud_ready and _paper_notice_left > 0.0
	if not hud_ready: _clear_advertised()
	_refresh -= delta
	if _refresh > 0: return
	_refresh = LOOKUP_INTERVAL
	if _last_minute != clock.now():
		_last_minute = clock.now()
		state = Day.at(_last_minute)
		land.set_meta(&"solo_market_clock_minute", int(state.minute))
	_resolve_sites()
	if hud_ready: _advertise_desk()
	var best_new := &""
	var best_gap := IN_RANGE*IN_RANGE
	var best_target := Vector3.ZERO
	var best_birth := Vector3.ZERO
	# Reuse bodies inside the outer radius; materialize at most one nearest
	# eligible worker per lookup, instead of a simultaneous rig-load burst.
	for role: StringName in _all_roles:
		if not anchors.has(role): continue
		var pts: PackedVector3Array = anchors[role]
		var dist := player.global_position.distance_squared_to(pts[1])
		var body := workers.get(role) as Worker
		var on_break := market_customers.owns(role)
		if is_instance_valid(body) and on_break:
			# Track the actor rather than the desk she left; a player can walk
			# beside the same person from work to the market and back.
			var actor_dist := player.global_position.distance_squared_to(body.global_position)
			if dist > OUT_RANGE * OUT_RANGE and actor_dist > OUT_RANGE * OUT_RANGE and not _presently_visible(body.global_position):
				market_customers.release(role)
			else:
				body.set_physics_process(true)
				continue
		if is_instance_valid(body) and dist > OUT_RANGE * OUT_RANGE and not _presently_visible(body.global_position):
			workers.erase(role)
			body.queue_free()
			continue
		var duty: StringName = state[role]
		var target: Vector3 = pts[Day.post(state, role)]
		if role == Day.BUS_DISPATCHER and duty == &"taxi_shift":
			if is_instance_valid(body):
				# Keep the same watched pedestrian all the way to the gate.
				# Only release the lease at the ordinary offscreen departure.
				body.set_physics_process(true)
				body.take_post(duty, target)
				if body.route.is_empty() and dist > 9.0*9.0 and not _watched(body.global_position):
					workers.erase(role)
					body.queue_free()
			continue
		if not is_instance_valid(body):
			if role == Day.BUS_DISPATCHER and clock.dispatcher_present(): continue
			# A market visitor can see the pharmacy/shop/hospital approach.
			# Keep the old radius everywhere else, and the same four-body cap.
			var eligible_dist := market_customers.staff_distance(role,dist,self)
			if duty != &"off_shift" and eligible_dist < best_gap:
				var birth:=Vector3.INF
				for option:Vector3 in [target,pts[0],pts[1],pts[2]]:
					if not _presently_visible(option) and _would_fit(option):birth=option;break
				if not birth.is_finite():continue
				best_birth=birth
				best_gap = eligible_dist
				best_new = role
				best_target = target
			continue
		body.set_physics_process(true)
		body.take_post(duty, target)
		# A shift ends by walking back to the entrance. Never vanish during a
		# watched departure; if the player stays alongside, keep this same body.
		if duty == &"off_shift" and body.route.is_empty() and dist > 9.0*9.0:
			if not _watched(body.global_position):
				workers.erase(role)
				body.queue_free()
	if not best_new.is_empty() and workers.size() < MAX_LOCAL_WORKERS:
		var created := _near_worker(best_new, best_birth)
		if is_instance_valid(created):
			workers[best_new] = created
			if best_new == Day.BUS_DISPATCHER: clock.set_dispatcher_body(created)
			created.take_post(state[best_new], best_target)

	market_customers.step(self,LOOKUP_INTERVAL)

func _can_use_desk() -> bool:
	var c: Control = session.visit_controls
	return session.active() and c.enabled and c.hud_visible and not c.menu_open and not c.vehicle_mode and not c.phone_focus and player.enabled and not player.in_water and not session._app_paused and session._app_focused and (not is_instance_valid(session.handset) or not session.handset.is_out()) and (not is_instance_valid(session.district_map) or not session.district_map.is_large_open())

func _clear_advertised() -> void:
	_advertised = &""
	var c: Control = session.visit_controls
	if c.context_action != DOCKET_ACTION: return
	c.context_action = &""
	c.context_label = ""
	c.queue_redraw()

func desk_position(role: StringName) -> Vector3:
	if role == &"dropbox":
		return _drop_box.to_global(Vector3(0,0,.28)) if is_instance_valid(_drop_box) else Vector3.INF
	if not anchors.has(role): return Vector3.INF
	var points: PackedVector3Array = anchors[role]
	return points[2] if role == &"loader" else points[1]

func _reachable_desk() -> StringName:
	var feet := player.global_position
	for role: StringName in DESKS:
		var at := desk_position(role)
		if not at.is_finite() or absf(at.y-feet.y)>0.86 or at.distance_squared_to(feet)>DESK_RANGE*DESK_RANGE: continue
		if role == &"dropbox" and _drop_box.to_local(feet).z < .20: continue
		var ray := PhysicsRayQueryParameters3D.create(feet+Vector3.UP*1.32, at+Vector3.UP*1.04, 1|16)
		ray.exclude = [player.get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return role
	return &""

func _advertise_desk() -> void:
	var c: Control = session.visit_controls
	if c.context_action not in [&"", DOCKET_ACTION]:
		_advertised = &"" # A native door/seat interaction already owns the slot.
		return
	_advertised = _reachable_desk()
	if _advertised.is_empty():
		_clear_advertised()
		return
	var action := clock.docket_status(_advertised, state)
	var label := "Вазъи бозор"
	match action:
		&"offer": label = "Гирифтани варақаи бор"
		&"carry", &"done_today": label = "Варақаи бор"
		&"shop_closed": label = "Вазъи мағоза"
		&"hand_in": label = "Супоридани варақаи бор"
		&"drop_in": label = "Гузоштани варақа ба қуттӣ"
		&"daytime_counter", &"empty_hands": label = "Қуттии варақаҳо"
	if c.context_action == DOCKET_ACTION and c.context_label == label: return
	c.context_action = DOCKET_ACTION
	c.context_label = label
	c.context_icon = "hand"
	c.queue_redraw()

func _docket_action(action: StringName) -> void:
	if action != DOCKET_ACTION or session.visit_controls.context_action != DOCKET_ACTION or not _can_use_desk(): return
	var desk := _reachable_desk()
	if desk.is_empty() or desk != _advertised: return
	# Recheck the current time on the real touch. The clerk and outdoor
	# drop box are alternative hand-ins, never valid at the same time.
	var shift := Day.at(clock.now())
	var result := clock.handle_docket(desk, shift)
	if result in [&"accepted", &"paid", &"paid_dropbox"]: market_docket_changed.emit()
	var message := ""
	match result:
		&"accepted": message = "Варақа гирифта шуд. Онро ба бозори Панҷ баред. Мукофот: 12 сомонӣ. Муҳлат надорад."
		&"carry": message = "Варақа бо шумост. Онро дар бозори Панҷ супоред."
		&"done_today": message = "Кори имрӯза анҷом ёфт. Варақаи нав пагоҳ омода мешавад."
		&"shop_closed": message = "Мағоза баста аст. Навбати корӣ аз 07:45 то 16:00."
		&"wait_next", &"wait_open":
			var next_open: int = int(shift.open)
			if result == &"wait_next": next_open = int(Day.at((int(shift.day)+1)*Day.DAY).open)
			var phase := "Бозор баста аст."
			if result == &"wait_open":
				phase = "Борро ҷудо мекунанд." if shift.seller == &"sorting" else "Бор ҳанӯз нарасидааст."
			message = "%s Раста соати %s мекушояд." % [phase, _time_text(next_open)]
			if clock.docket_day >= 0:
				message += " Варақаро ба қуттии назди даромадгоҳи бозор гузоред."
		&"market_open": message = "Раста кушода аст. Варақаро аз мағозаи Ёзғанд гирифтан мумкин."
		&"paid": message = "Варақа қабул шуд. +%d сомонӣ. Ҷамъи даромад: %d сомонӣ." % [Day.DOCKET_PAY, clock.earned_somoni]
		&"paid_dropbox": message = "Варақа ба қуттӣ расид. +%d сомонӣ. Ҷамъи даромад: %d сомонӣ." % [Day.DOCKET_PAY, clock.earned_somoni]
		&"daytime_counter": message = "Раста кушода аст. Варақаро ба фурӯшанда диҳед."
		&"empty_hands": message = "Ин қуттӣ барои варақаҳои бор аст. Варақаро аз мағозаи Ёзғанд гиред."
	if not message.is_empty():
		_paper_notice.text = message
		_paper_notice_left = 5.0
		_paper_notice.show()
	# New intent is reflected immediately; reusing the same touch can never
	# claim another reward because the ledger clears the docket first.
	state = shift
	_advertise_desk()

func _time_text(minute: int) -> String:
	return "%02d:%02d" % [floori(minute/60.0),posmod(minute,60)]

func _presently_visible(feet:Vector3)->bool:
	return resident_director.stream_visible(feet) if is_instance_valid(resident_director) else _watched(feet)

func _watched(feet: Vector3) -> bool:
	var cams: Array[Camera3D] = []
	var primary := get_viewport().get_camera_3d()
	if is_instance_valid(primary): cams.append(primary)
	var handset: Node = session.get("handset") as Node
	var phone: Node = handset.get("phone") as Node if is_instance_valid(handset) else null
	if is_instance_valid(phone):
		var lens := phone.get("lens") as Camera3D
		var vp := phone.get("camera_viewport") as SubViewport
		if is_instance_valid(lens) and is_instance_valid(vp) and vp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			cams.append(lens)
	for cam in cams:
		if cam.is_position_in_frustum(feet+Vector3.UP*1.5) or cam.is_position_in_frustum(feet+Vector3.UP*.4):
			return true
	return false

func _would_fit(goal: Vector3) -> bool:
	return _supported_empty_feet(goal).is_finite()

func _supported_empty_feet(goal: Vector3) -> Vector3:
	if not goal.is_finite() or not land.valid_visit_position(goal): return Vector3.INF
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(goal+Vector3.UP*0.75,goal-Vector3.UP*0.65,1)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.78 or absf(hit.position.y-goal.y) > 0.30: return Vector3.INF
	var feet: Vector3 = hit.position
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.collision_mask = MASK
	q.transform = Transform3D(Basis.IDENTITY, feet+Vector3.UP*0.91)
	if not space.intersect_shape(q, 1).is_empty(): return Vector3.INF
	return feet

func _near_worker(role: StringName, goal: Vector3) -> Worker:
	var feet := _supported_empty_feet(goal)
	if not feet.is_finite(): return null
	var w := Worker.new()
	w.ecosystem = self
	match role:
		&"loader":
			w.actor_id = "yozgand_shop_loader"
			w.display_name = "Борбардори мағоза"
		&"seller":
			w.actor_id = "panj_bazaar_seller"
			w.display_name = "Фурӯшандаи бозор"
		_:
			w.actor_id = String(role)
			w.display_name = String(Day.SERVICES[role][2])
	w.set_meta(&"district_job", role)
	w.model_index = 4
	if role == Day.BUS_DISPATCHER: w.model_index = Day.BUS_DISPATCHER_MODEL
	w.water_height = func(_x: float, _z: float) -> float: return -INF
	w.water_bed_height = ground
	w.position = to_local(feet+Vector3.UP*0.035)
	add_child(w)
	preload("res://game/yozgand/panj_workwear.gd").dress(w,role)
	return w
