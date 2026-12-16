extends Node3D
## Bounded, QA-only animal walk for one specifically planned dam and lamb.
## No auto-spawn in Main, consumption, persistence, ownership or LAN authority.
const Pen=preload("res://game/lr060_chashmasor_sheep_yard.gd")
const Art=preload("res://game/sheep_lamb_art.gd")
const INVENTORY:="res://assets/livestock/lr060_inventory.v1.json"
const GROUP:="lr060_cha_family_02_sheep"
const DAM:="lr060_cha_family_02_sheep_01"
const LAMB:="lr060_cha_family_02_sheep_03"
const DAM_HOME:=Vector2(-1.48,-2.34)
const LAMB_HOME:=Vector2(-2.31,-3.26)
const DAM_FEED:=Vector2(-.74,1.10)
const LAMB_FEED:=Vector2(-.82,1.40)
const LAMB_WAIT:=Vector2(-.83,-.54)
const DAM_WAIT:=Vector2(.64,-1.55)
# Centres are kept further in than the protected stock and exit envelopes;
# the whole art envelope is probed at each prospective yaw and movement.
const RUN:=Rect2(-2.65,-3.55,3.76,5.01)
const WORLD_MASK:=1|2|4|8|16
const LANE_MARGIN:=.055
const GATE_KEEP_OUT_Z:=-3.12

enum State {IDLE, APPROACH, DAM_EXIT, LAMB_VISIT, LAMB_EXIT, RETURN, DONE, HELD}
var stage:=State.IDLE
var pen:Node3D
var holder:CharacterBody3D
var dam:Mover
var lamb:Mover
var refusal:=""
var _clock:=0.0
var _wait:=0.0
var _lamb_released:=false
var _dam_out:=false
var _factory:=Art.new()
var _observed_feed:=false
var numbers:Dictionary={"grounded_ticks":0,"moving_ticks":0,"max_step_m":0.0,"player_yields":0,
	"blocked_by_world":0,"peak_hoof_gap_m":0.0,"least_pair_m":INF,"least_gate_envelope_m":INF,
	"least_stock_envelope_m":INF,"least_player_m":INF,"hoof_queries":0,"visits":0,"final_penetrations":0}
var yard_visit_positions:Dictionary={}

class Mover extends CharacterBody3D:
	var figure:Node3D
	var box:=BoxShape3D.new()
	var size:Vector3
	var fore_offset:float
	var speed:float
	var points:=PackedVector2Array()
	var index:=0
	var distance_walked:=0.0
	var last_block:=""
	var _neutral: Array[Vector3]=[]

	func configure(visual:Node3D,id_:String,is_lamb:bool)->void:
		figure=visual
		name=StringName(id_)
		set_meta("authored_plan_id",id_)
		var contact:=CollisionShape3D.new()
		var capsule:=CapsuleShape3D.new()
		capsule.radius=.172 if is_lamb else .245
		capsule.height=.765 if is_lamb else 1.194
		contact.shape=capsule
		contact.position=Vector3(0,capsule.radius,-.096 if is_lamb else -.139)
		contact.rotation.x=PI*.5
		add_child(contact)
		add_child(figure)
		for part:StringName in Art.LEG_NAMES:
			_neutral.append((figure.get_node(NodePath(String(part))) as Node3D).position)
		size=Vector3(.442,.70,.94) if is_lamb else Vector3(.59,1.00,1.36)
		box.size=size
		fore_offset=-.075 if is_lamb else -.129
		speed=.77 if is_lamb else .89
		collision_layer=4
		collision_mask=WORLD_MASK
		floor_snap_length=.16
		floor_constant_speed=true
		platform_floor_layers=0
		platform_wall_layers=0
		safe_margin=.002

	func assign(path:PackedVector2Array)->void:
		points=path
		index=0

	func arrived()->bool:
		return index>=points.size()

	func shape_pose(foot:Vector3,yaw:float)->Transform3D:
		var basis:=Basis(Vector3.UP,yaw)
		return Transform3D(basis,foot+basis*Vector3(0,size.y*.5+.078,fore_offset))

	func animate_feet(space:PhysicsDirectSpaceState3D,stats:Dictionary,moved:float)->void:
		var phase:=distance_walked*10.5
		for i in 4:
			var leg:=figure.get_node(NodePath(String(Art.LEG_NAMES[i]))) as Node3D
			leg.position=_neutral[i]
			var diagonal:=0.0 if i==0 or i==3 else PI
			var swing:=sin(phase+diagonal) if moved>.0014 else 0.0
			leg.rotation.x=.133*swing
			var hoof:Vector3=figure.to_global(figure.hoof_contact_local(i))
			var ray:=PhysicsRayQueryParameters3D.create(hoof+Vector3.UP*.15,hoof-Vector3.UP*.18,1,[get_rid()])
			var floor_:=space.intersect_ray(ray)
			if floor_.is_empty():continue
			var lift:=maxf(0,swing)*.034
			leg.position.y+=clampf(float(floor_.position.y)-hoof.y+lift,-.085,.085)
			var posed:Vector3=figure.to_global(figure.hoof_contact_local(i))
			stats.hoof_queries+=1
			stats.peak_hoof_gap_m=maxf(stats.peak_hoof_gap_m,absf(posed.y-float(floor_.position.y)))
		# Low-amplitude, stride-driven paired limbs on each distinct rig.
		var head:=figure.get_node("Head") as Node3D
		head.rotation.x=.045*sin(phase*2.0) if moved>.0014 else 0.0

func _ready()->void:
	set_physics_process(false)

static func authored_inventory()->Dictionary:
	var decoded:Variant=JSON.parse_string(FileAccess.get_file_as_string(INVENTORY))
	return decoded if decoded is Dictionary else {}

static func verified_pair(document:Dictionary)->bool:
	var households:Variant=document.get("households",null)
	if int(document.get("schema_version",0))!=1 or not households is Array:return false
	var families:=0
	for row:Variant in households:
		if not row is Dictionary or row.get("household_id")!=Pen.FAMILY:continue
		families+=1
		var home:Variant=row.get("home_binding")
		if not home is Dictionary or row.get("site_id")!=Pen.SITE or home.get("home_id")!=Pen.HOME  or home.get("state")!="existing_home" or row.get("caretaker_id")!="cha_yusuf":return false
		var groups:Variant=row.get("groups")
		if not groups is Array or groups.size()!=1:return false
		var group:Variant=groups[0]
		if not group is Dictionary or group.get("id")!=GROUP or group.get("species_id")!="sheep":return false
		var shelter:Variant=group.get("shelter")
		if not shelter is Dictionary or shelter.get("id")!=Pen.PLAN  or shelter.get("state")!="planned_unbuilt" or int(shelter.get("capacity",0))!=4:return false
		var authored:Variant=group.get("animals")
		if not authored is Array or authored.size()!=3:return false
		var seen:Dictionary={}
		for entry:Variant in authored:
			if not entry is Dictionary:return false
			var id_:String=str(entry.get("id",""))
			if seen.has(id_) or id_ not in [DAM,GROUP+"_02",LAMB]:return false
			seen[id_]=true
			if not entry.has("guardian_id"):return false
			if id_==LAMB:
				if entry.get("life_stage")!="lamb" or entry.guardian_id!=DAM:return false
			elif entry.get("life_stage")!="adult" or entry.get("sex")!="female" or entry.guardian_id!=null:return false
		if not seen.has(DAM) or not seen.has(LAMB):return false
	return families==1

func admit(yard:Node3D,player:CharacterBody3D,inventory:Dictionary)->bool:
	if not is_inside_tree() or is_instance_valid(dam) or is_instance_valid(lamb)  or not is_instance_valid(player) or not is_instance_valid(yard) or not is_instance_valid(yard.layout)  or yard.layout.get_meta("plan_source_id","")!=Pen.PLAN or yard.layout.get_meta("planned_household","")!=Pen.FAMILY:
		refusal="unverified_yard_or_existing_pilot";return false
	if not verified_pair(inventory):
		refusal="unverified_dam_lamb_plan";return false
	pen=yard
	holder=player
	var first:=Mover.new()
	first.configure(_factory.make(&"adult",&"silt"),DAM,false)
	var second:=Mover.new()
	second.configure(_factory.make(&"lamb",&"rust"),LAMB,true)
	var a:=_foot(DAM_HOME)
	var b:=_foot(LAMB_HOME)
	var start_yaw:float=pen.layout.global_rotation.y+PI
	if not a.is_finite() or not b.is_finite() or _obstacle(first,a,start_yaw) or _obstacle(second,b,start_yaw):
		first.free()
		second.free()
		refusal="native_spawn_clearance";return false
	dam=first
	lamb=second
	dam.set_meta("guardian_for",LAMB)
	lamb.set_meta("guardian_id",DAM)
	add_child(dam)
	add_child(lamb)
	dam.global_rotation.y=start_yaw
	lamb.global_rotation.y=start_yaw
	dam.global_position=a+Vector3.UP*.009
	lamb.global_position=b+Vector3.UP*.009
	refusal=""
	set_physics_process(true)
	return true

func _foot(local:Vector2)->Vector3:
	if not RUN.has_point(local):return Vector3.INF
	var p:Vector3=pen.layout.to_global(Vector3(local.x,0,local.y))
	var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.23,p-Vector3.UP*.12,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or float(hit.normal.y)<.96 or absf(float(hit.position.y)-Pen.CENTRE.y)>.11:return Vector3.INF
	return hit.position

func _space()->PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state

func _obstacle(actor:Mover,foot:Vector3,yaw:float,margin_m:=LANE_MARGIN)->bool:
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=actor.box
	q.transform=actor.shape_pose(foot,yaw)
	q.margin=margin_m
	q.collision_mask=WORLD_MASK
	if actor.is_inside_tree():q.exclude=[actor.get_rid()]
	var hits:=_space().intersect_shape(q,5)
	actor.last_block=""
	for hit:Dictionary in hits:
		if hit.collider==holder:
			actor.last_block="player";return true
	if not hits.is_empty():
		actor.last_block="physical";return true
	return false

func _horizontal(a:Vector3,b:Vector3)->float:
	return Vector2(a.x-b.x,a.z-b.z).length()

func _track(actor:Mover,delta:float)->void:
	var foot:=actor.global_position
	var step:=Vector3.ZERO
	var yaw:=actor.global_rotation.y
	var desired_yaw:=yaw
	if not actor.arrived():
		var destination:=_foot(actor.points[actor.index])
		if not destination.is_finite():
			refusal="route_support_missing"
			stage=State.HELD
		else:
			var toward:=destination-foot;toward.y=0
			var d:=toward.length()
			if d<.060:actor.index+=1
			else:
				desired_yaw=atan2(-toward.x,-toward.z)
				if absf(angle_difference(yaw,desired_yaw))<.29:
					step=toward/d*minf(actor.speed*delta,d)
	var rotation_next:=rotate_toward(yaw,desired_yaw,delta*3.30)
	var prospective:=foot+step
	var locals:Vector3=pen.layout.to_local(prospective)
	var floor_:=_foot(Vector2(locals.x,locals.z))
	actor.last_block=""
	var halted:=false
	if not floor_.is_finite():
		halted=true
		actor.last_block="missing_support"
	# The final pose query protects the art, the native CharacterBody
	# capsule protects the actual swept translation and cannot teleport.
	elif (step.length_squared()>0.0 or absf(angle_difference(yaw,rotation_next))>.001) 			and _obstacle(actor,floor_,rotation_next):
		halted=true
	if halted:
		if actor.last_block=="player":numbers.player_yields+=1
		else:numbers.blocked_by_world+=1
		step=Vector3.ZERO
	else:actor.global_rotation.y=rotation_next
	actor.velocity=Vector3(step.x/delta,maxf(actor.velocity.y-12.0*delta,-4.8),step.z/delta)
	actor.move_and_slide()
	var moved:=_horizontal(foot,actor.global_position)
	actor.distance_walked+=moved
	if actor.is_on_floor():numbers.grounded_ticks+=1
	if moved>.001:numbers.moving_ticks+=1
	numbers.max_step_m=maxf(numbers.max_step_m,moved)
	actor.animate_feet(_space(),numbers,moved)
	numbers.least_player_m=minf(numbers.least_player_m,_horizontal(holder.global_position,actor.global_position))
	var observer_distance:=_horizontal(holder.global_position,actor.global_position)
	if observer_distance>15.5:actor.figure.set_far(true)
	elif observer_distance<12.5:actor.figure.set_far(false)
	if (moved>.001 or absf(angle_difference(yaw,actor.global_rotation.y))>.002) \
			and _obstacle(actor,actor.global_position,actor.global_rotation.y,0.0):
		numbers.final_penetrations+=1
		refusal="actual_body_envelope_contact";stage=State.HELD
	var here:Vector3=pen.layout.to_local(actor.global_position)
	# Conservative distance of an oriented box edge to the deepest safe
	# alternative of the existing hinge sweep rectangle.
	var shape:=actor.shape_pose(actor.global_position,actor.global_rotation.y)
	var local_to:Transform3D=pen.layout.global_transform.affine_inverse()*shape
	var extent_x:float=absf(local_to.basis.x.x)*actor.size.x*.5+absf(local_to.basis.z.x)*actor.size.z*.5
	var extent_z:float=absf(local_to.basis.x.z)*actor.size.x*.5+absf(local_to.basis.z.z)*actor.size.z*.5
	var basin_extents: Array[Vector2]=[Vector2(.375,.28),Vector2(.35,.35),Vector2(.32,.275)]
	for index_ in basin_extents.size():
		var basin:Vector3=pen.layout.to_local(pen.feeds[index_].global_position)
		var gap:=maxf(absf(local_to.origin.x-basin.x)-extent_x-basin_extents[index_].x,
			absf(local_to.origin.z-basin.z)-extent_z-basin_extents[index_].y)
		numbers.least_stock_envelope_m=minf(numbers.least_stock_envelope_m,gap)
	var gate_margin:=maxf(absf(local_to.origin.x)-extent_x-.825,
		local_to.origin.z-extent_z-GATE_KEEP_OUT_Z)
	numbers.least_gate_envelope_m=minf(numbers.least_gate_envelope_m,gate_margin)
	if not RUN.grow(.035).has_point(Vector2(here.x,here.z)) or gate_margin<.06:
		refusal="left_validated_local_lane";stage=State.HELD

func _physics_process(delta:float)->void:
	if not is_instance_valid(pen) or not is_instance_valid(holder) or not is_instance_valid(dam) or not is_instance_valid(lamb):
		set_physics_process(false)
		return
	# They still have physical grounded bodies when awaiting a transfer.
	_track(dam,delta)
	_track(lamb,delta)
	numbers.least_pair_m=minf(numbers.least_pair_m,_horizontal(dam.global_position,lamb.global_position))
	if stage==State.HELD:
		dam.assign(PackedVector2Array());lamb.assign(PackedVector2Array());return
	if stage in [State.IDLE,State.DONE]:
		if stage==State.IDLE:
			var stock:Dictionary=pen.stock_snapshot()
			if stock.demonstrator[0]>0 and stock.feed<4:
				_observed_feed=true;stage=State.APPROACH
				dam.assign(PackedVector2Array([Vector2(-.89,-1.47),DAM_FEED]))
		return
	_clock+=delta
	if _clock>37.0:
		refusal="bounded_trial_timeout";stage=State.HELD;return
	match stage:
		State.APPROACH:
			if not _lamb_released and dam.distance_walked>1.45:
				_lamb_released=true
				lamb.assign(PackedVector2Array([Vector2(-1.98,-2.43),Vector2(-1.34,-1.52),LAMB_WAIT]))
			if dam.arrived() and _lamb_released and lamb.arrived():
				_wait+=delta
				if _wait<.72:return
				numbers.visits+=1;yard_visit_positions[DAM]=dam.global_position
				stage=State.DAM_EXIT
				dam.assign(PackedVector2Array([Vector2(.48,.96),DAM_WAIT]))
		State.DAM_EXIT:
			if dam.arrived():
				_dam_out=true
				stage=State.LAMB_VISIT
				lamb.assign(PackedVector2Array([LAMB_FEED]))
		State.LAMB_VISIT:
			if lamb.arrived():
				numbers.visits+=1;yard_visit_positions[LAMB]=lamb.global_position
				stage=State.LAMB_EXIT
				lamb.assign(PackedVector2Array([Vector2(-.49,.93),Vector2(-1.15,-.68),Vector2(-1.70,-1.52)]))
		State.LAMB_EXIT:
			if lamb.arrived():
				stage=State.RETURN
				lamb.assign(PackedVector2Array([Vector2(-2.29,-2.17),LAMB_HOME]))
				dam.assign(PackedVector2Array([Vector2(.11,-2.12),DAM_HOME]))
		State.RETURN:
			if dam.arrived() and lamb.arrived():stage=State.DONE

func complete()->bool:
	return stage==State.DONE and _observed_feed and _dam_out and numbers.visits==2
