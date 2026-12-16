extends SceneTree
## Use -- --unit-only before loading assets or -- --exact-base for the
## original #38 runtime with this QA file and its pure helper copied in.
const Compact = preload("res://game/rural_compact.gd")
const Split = preload("res://game/compact_traction_split.gd")
const Layout = preload("res://game/rural_layout.gd")

class NoSplitCompact extends "res://game/rural_compact.gd":
	# Same chassis, current contact order and stock 50/50 request. Does not
	# replace any inputs, sensors, rays, tire force or physics response.
	func _compact_target_bias(_force: float, _available: Vector2, _yaw: float, _dt: float) -> float:
		return 0.0

var passed := 0
var failed := 0
var witness: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, title: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL compact traction: ",title)

func _unit() -> void:
	_check(Split.forward_window(3150,0.2,-0.03,0.0,0.0,0.0),"forward dry near-straight window")
	_check(not Split.forward_window(3150,-0.01,0,0,0,0),"rolling backwards keeps stock demand")
	_check(not Split.forward_window(-3150,0.1,0,0,0,0),"reverse and opposite pedal unmodified")
	_check(not Split.forward_window(3150,2,0,0,.005,0),"any brake input disables transfer")
	_check(not Split.forward_window(3150,2,0,0,0,.01),"any wetness leaves the stock distribution")
	_check(not Split.forward_window(3150,4.22,0,0,0,0),"road speed stock")
	_check(not Split.forward_window(3150,2,.14,0,0,0),"cornering stock")
	_check(not Split.forward_window(3150,2,0,.4,0,0),"yaw preview outside bounded corridor stock")
	_check(not Split.forward_window(NAN,2,0,0,0,0),"invalid demand rejected")
	_check(Split.loose_pair(&"gravel",&"ground") and Split.loose_pair(&"ground",&"gravel")
		and Split.loose_pair(&"gravel",&"gravel") and not Split.loose_pair(&"ground",&"ground"),
		"actual surface policy is bilateral and gravel-specific")
	_check(not Split.loose_pair(&"gravel",&"water") and not Split.loose_pair(&"sand",&"gravel")
		and not Split.loose_pair(&"wood",&"gravel"),"water/wood/sand remain stock")
	_check(is_equal_approx(Split.headroom(600,30,1000),830)
		and Split.headroom(1020,65,1000) == 0 and Split.headroom(30,45,180) == 0,
		"longitudinal room uses existing circle and rolling resistance, invalid support rejected")
	var left := Vector2(2350,1200)
	var right := Vector2(1200,2350)
	var lm := Split.bounded_bias(3300,left,0,0.8,0,0,1.0/60)
	var rm := Split.bounded_bias(3300,right,0,0.8,0,0,1.0/60)
	_check(lm > 0 and is_equal_approx(lm,-rm) and lm < 9.4,"left/right symmetry and first-step slew")
	for tick in 72:
		lm = Split.bounded_bias(3300,left,lm,0.8,0,0,1.0/60)
		rm = Split.bounded_bias(3300,right,rm,0.8,0,0,1.0/60)
	_check(is_equal_approx(lm,214.5) and is_equal_approx(lm,-rm),"steady transfer capped to 6.5 percent")
	_check(is_equal_approx((1650 + lm) + (1650 - lm),3300.0)
		and 1650 + lm <= left.x and 1650 - lm >= left.y,"conserves total and does not increase receiver force beyond headroom")
	_check(Split.bounded_bias(3300,Vector2(1680,1300),lm,0.8,0,0,1.0/60) <= 30.0001,"receiver loses capacity immediately")
	_check(Split.bounded_bias(3300,Vector2(2350,1630),lm,0.8,0,0,1.0/60) <= 20.0001,"transfer no more than donor surplus")
	_check(Split.bounded_bias(3300,right,lm,0.8,0,0,1.0/60) == 0,"left/right contact reversal crosses zero safely")
	_check(Split.bounded_bias(3300,Vector2(0,2350),0,0.8,0,0,1.0/60) == 0,"zero headroom never treated as supported")
	_check(Split.bounded_bias(3300,Vector2(1100,1200),lm,0.8,0,0,1.0/60) == 0
		and Split.bounded_bias(3300,Vector2(2300,2500),lm,0.8,0,0,1.0/60) == 0,
		"neither both saturated nor both free creates a bias")
	_check(absf(Split.bounded_bias(3300,left,lm,4.1,.10,.26,1.0/60)) < 2.0,"fade with speed, steering and yaw")
	_check(absf(Split.bounded_bias(3300,right,0,0.8,0,0,4)) < 14.1,"large dt cannot skip the ramp")
	_check(Split.bounded_bias(3300,Vector2(INF,900),0,1,0,0,1.0/60) == 0,"invalid sample fails closed")

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _platform(world: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	world.add_child(body)

func _car(world: Node3D, kind: String, label: String, x: float, z: float, ground_drop: float) -> RigidBody3D:
	# These plates are isolated synthetic support under a real surveyed map
	# surface edge, not altered production terrain. The half north plate
	# has less front support, while the southern plate stays flat.
	_platform(world,Vector3(x,-.34,z-2.55),Vector3(13.0,.68,5.1))
	_platform(world,Vector3(x+3.01,-.34,z+2.55),Vector3(6.98,.68,5.1))
	_platform(world,Vector3(x-3.49,-.34-ground_drop,z+2.55),Vector3(6.02,.68,5.1))
	var car: RigidBody3D = NoSplitCompact.new() if label == "equal" else Compact.new()
	car.configure_owned({"kind":kind,"id":"qa_"+kind+"_"+label,"owner":"qa_owner","home":"qa_home",
		"at":Vector2(x,z),"yaw":PI*0.5},func(_x: float,_z: float)->float:return 0.0)
	car.position = Vector3(x,.60,z)
	car.rotation.y = PI*0.5
	world.add_child(car)
	car.set_observer(car.position)
	return car

func _scenario(ground_drop: float, mode: String) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	var cars: Array[RigidBody3D] = []
	var actives := PackedByteArray()
	var at_z := 86.0 if mode == "dry_ground" else 79.40
	for i in 4:
		var kind := "hatchback" if i < 2 else "sedan"
		cars.append(_car(world,kind,"candidate" if i%2==0 else "equal",[-48.0,-16.0,16.0,48.0][i],at_z,ground_drop))
		actives.append(0)
	await _frames(70)
	var occupied := true
	for i in cars.size():
		var car := cars[i]
		var actor := Node3D.new()
		world.add_child(actor)
		actor.global_position = car.get_seat_position(0)
		car.set_guest_access(true)
		occupied = occupied and car.board(actor,0) and car.seat_of(actor) == 0 and car.engine_running
		car.doors[0].set_open(false)
		if mode == "wet":
			car.set_weather(.40,0.0)
	await _frames(32)
	var origins := PackedVector3Array()
	var peak_bias := PackedFloat32Array()
	var peak_yaw := PackedFloat32Array()
	var peak_pitch := PackedFloat32Array()
	var peak_jump := PackedFloat32Array()
	var last_at := PackedVector3Array()
	var surface_pairs: Array[String] = []
	for i in cars.size():
		var car := cars[i]
		var at: Vector3 = car.global_position
		origins.append(at)
		last_at.append(at)
		peak_bias.append(0)
		peak_yaw.append(0)
		peak_pitch.append(0)
		peak_jump.append(0)
		surface_pairs.append(str(car.contact_surfaces[0])+"/"+str(car.contact_surfaces[1]))
		car.set_drive_input(-1.0 if mode == "reverse" else 1.0,0.0,1.0 if mode == "brake" else 0.0)
	for tick in 28:
		await physics_frame
		for i in cars.size():
			var car := cars[i]
			var optional_bias: Variant = car.get("_compact_bias")
			var bias := float(optional_bias) if optional_bias != null else 0.0
			if absf(bias)>1.0:
				actives[i] += 1
			peak_bias[i] = maxf(peak_bias[i],absf(bias))
			peak_yaw[i] = maxf(peak_yaw[i],absf(car.angular_velocity.y))
			peak_pitch[i] = maxf(peak_pitch[i],absf(car.angular_velocity.dot(car.global_basis.x.normalized())))
			peak_jump[i] = maxf(peak_jump[i],last_at[i].distance_to(car.global_position))
			last_at[i] = car.global_position
	var values: Array[Dictionary] = []
	for i in cars.size():
		var car := cars[i]
		values.append({"kind":car.kind,"speed_mps":car.speed_mps,
			"forward_m":origins[i].x-car.global_position.x,
			"bias_n":peak_bias[i],"bias_ticks":actives[i],"yaw_rate":peak_yaw[i],
			"pitch_rate":peak_pitch[i],"max_step_m":peak_jump[i],
			"starting_surface":surface_pairs[i],"contacts":car.wheel_contacts.count(true)})
	if mode=="launch":
		for car in cars:
			car.set_drive_input(-1.0,0,1.0)
		await _frames(2)
		for i in cars.size():
			var opt: Variant = cars[i].get("_compact_bias")
			values[i]["bias_when_braked_n"] = float(opt) if opt != null else 0.0
	world.queue_free()
	await process_frame
	return {"mode":mode,"drop_m":ground_drop,"occupied":occupied,"values":values}

func _run() -> void:
	_unit()
	var opts := OS.get_cmdline_user_args()
	if "--unit-only" not in opts:
		var exact_base := "--exact-base" in opts
		_check(Layout.surface(Vector3(16,0,80.15))==&"ground"
			and Layout.surface(Vector3(16,0,78.65))==&"gravel","uses real world gravel label at surveyed edge")
		var proof := {"hatchback":false,"sedan":false}
		for drop in [.10,.14,.18,.22]:
			var sample: Dictionary = await _scenario(drop,"launch")
			witness.append(sample)
			_check(sample.occupied,"four panels/owned cars boarded using real entry rules")
			for i in [0,2]:
				var a: Dictionary = sample.values[i]
				var b: Dictionary = sample.values[i+1]
				_check(a.max_step_m<.12 and a.yaw_rate<b.yaw_rate+.21 and a.pitch_rate<b.pitch_rate+.23,
					"bounded motion on support step, no extra yaw/pitch spike")
				_check(a.bias_when_braked_n==0.0 and b.bias_n==0.0,"opposite-pedal brake clears transfer next tick")
				if a.bias_ticks>=5 and a.bias_n>16.0 and a.speed_mps>b.speed_mps+.018 \
						and a.forward_m>b.forward_m+.003 and a.contacts==4 \
						and a.starting_surface=="ground/gravel":
					proof[a.kind] = true
		for kind in proof:
			if not exact_base:
				_check(proof[kind],"recover usable dry split-gravel launch force on occupied "+kind)
		for mode in ["dry_ground","wet","reverse","brake"]:
			var sample: Dictionary = await _scenario(.18,mode)
			witness.append(sample)
			_check(sample.occupied,"ordinary driver retained in "+mode)
			for i in [0,2]:
				var a: Dictionary = sample.values[i]
				var b: Dictionary = sample.values[i+1]
				_check(a.bias_n==0 and b.bias_n==0 and absf(a.speed_mps-b.speed_mps)<.06,
					"stock response retained for "+mode)
	print("LR070_COMPACT_SPLIT ",JSON.stringify({"passed":passed,"failed":failed,"witness":witness}))
	quit(0 if failed == 0 else 1)
