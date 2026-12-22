extends SceneTree
## Native rigid body, powertrain and condition. Force the fixture's driven
## shaft to remain locked during a short slide at 5m/s and prove the crank
## is decoupled. Real touch braking is separately covered by LAN pair QA.
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")

class TestArt extends RefCounted:
	func attach(car:Node3D,_row:Dictionary)->Dictionary:
		return {"shim":car}

func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
	for _i in n:await physics_frame
func run()->void:
	var variant:=Stage
	var legacy:="baseline" in OS.get_cmdline_user_args()
	if legacy:
		variant=load("res://game/yozgand/fleet/runtime/stage/stage_vehicle_baseline_qa.gd") as Script
		if variant==null:quit(2);return
	var body:=StaticBody3D.new()
	var solid:=CollisionShape3D.new()
	var block:=BoxShape3D.new();block.size=Vector3(28.,1.,70.)
	solid.shape=block;solid.position.y=-.5
	body.add_child(solid);root.add_child(body)
	var car:RigidBody3D=variant.new()
	if not car.init_stage({"model_key":"opel_astra_g","instance_id":"yozgand_skid_brake_qa"},TestArt.new(),Condition.new()):
		quit(2);return
	car.position.y=.50
	root.add_child(car)
	car.freeze=false
	car.request_control(1.,0.,0.,false,0.)
	await ticks(105)
	if not car.observed().engine_running or car.observed().gear<=0:quit(3);return
	car.request_control(0.,1.,0.,false,0.)
	var min_rpm:=10000.
	var stall:=false
	var samples:=0
	car._clutch=1.
	for i in 20:
		# Fixture-only wheel-lock slip input. Maintain chassis velocity so
		# old body-speed threshold can never hide the shaft/torque problem.
		car._omega=PackedFloat64Array([0.,0.,0.,0.])
		car.linear_velocity=Vector3(0,0,-5.)
		await physics_frame
		var obs:Dictionary=car.observed()
		min_rpm=minf(min_rpm,obs.engine_rpm)
		stall=stall or not obs.engine_running
		if car._brake>.9:samples+=1
	print("WHEEL_LOCK_NATIVE baseline=",legacy," stall=",stall," rpm_min=",min_rpm," full_brake_samples=",samples)
	body.queue_free();car.queue_free()
	await process_frame
	quit(0 if samples>15 and ((legacy and stall) or (not legacy and not stall and min_rpm>550.)) else 1)
