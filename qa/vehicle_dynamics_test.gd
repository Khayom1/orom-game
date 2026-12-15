extends SceneTree
## LR-002: actual RigidBody suspension/tyres, not pose or velocity locks.
## Only fixture spawn transforms are staged. Inputs and gravity cause all travel.
const SUV=preload("res://game/vehicle.gd")
const Pickup=preload("res://game/rural_pickup.gd")
var checks: Array[Dictionary]=[]
var measurements: Array[Dictionary]=[]
var world: Node3D

func _initialize() -> void:_run.call_deferred()

func check(label: String,ok: bool,detail: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func frames(count: int) -> void:
	for i in count:await physics_frame

func fixture(model: String,angle: float,cross_slope: bool,wet: bool,loaded:=false) -> RigidBody3D:
	world=Node3D.new();root.add_child(world)
	var axis:=Basis(Vector3.FORWARD if cross_slope else Vector3.RIGHT,deg_to_rad(angle))
	var floor_body:=StaticBody3D.new()
	floor_body.transform=Transform3D(axis,Vector3(0,10,80))
	var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new()
	shape.size=Vector3(100,2,160);collision.shape=shape;collision.position.y=-1
	floor_body.add_child(collision);world.add_child(floor_body)
	var car: RigidBody3D=Pickup.new() if model=="pickup" else SUV.new()
	car.configure(func(x: float,z: float)->float:return 10.0-axis.y.x/axis.y.y*x-axis.y.z/axis.y.y*(z-80))
	car.transform=Transform3D(axis,Vector3(0,10,80)+axis.y*.68)
	car.audio_enabled=false;world.add_child(car)
	if model=="pickup":car.set_observer(car.position)
	car.set_weather(1.0 if wet else 0.0,0.0)
	if loaded:
		var cargo: Array=[]
		for i in 6:cargo.append({"slot":i,"item_id":"test_load_%d"%i,"label":"Бори санҷишӣ","mass_kg":125.0})
		car.restore_cargo_manifest(cargo)
	return car

func observe(car: RigidBody3D,seconds: float) -> Dictionary:
	var start:=car.global_position
	var maximum_speed:=0.0
	var all_contacts:=0
	var frozen:=false
	var count:=int(round(seconds*Engine.physics_ticks_per_second))
	for i in count:
		await physics_frame
		maximum_speed=maxf(maximum_speed,car.linear_velocity.length())
		all_contacts+=int(car.wheel_contacts.all(func(value):return value))
		frozen=frozen or car.freeze or car.sleeping
	return {"displacement_m":start.distance_to(car.position),"start":start,"end":car.position,"maximum_speed_mps":maximum_speed,"final_speed_mps":car.movement_speed(),"four_contact_fraction":float(all_contacts)/count,"frozen_or_asleep":frozen,"physics_hz":Engine.physics_ticks_per_second,"mass_kg":car.mass}

func retire() -> void:
	world.queue_free();await frames(8)

func _run() -> void:
	Engine.max_fps=0
	for hz in [60,30]:
		Engine.physics_ticks_per_second=hz
		for model in ["SUV","pickup"]:
			for spec in [["level",0.0,false,false,false],["longitudinal",10.0,false,false,false],["cross",10.0,true,false,false],["cross_wet",10.0,true,true,false]]:
				var car:=fixture(model,spec[1],spec[2],spec[3],spec[4])
				await frames(hz*4)
				var measured:=await observe(car,10.0)
				measured.model=model;measured.case=spec[0];measurements.append(measured)
				check("%s %s parked holds 10 seconds at %dHz"%[model,spec[0],hz],measured.displacement_m<.025 and measured.maximum_speed_mps<.01 and measured.four_contact_fraction>.99 and not measured.frozen_or_asleep,measured)
				await retire()
		var loaded:=fixture("pickup",10.0,true,true,true)
		await frames(hz*4)
		var load_measure:=await observe(loaded,10.0)
		load_measure.model="pickup";load_measure.case="750kg_wet_cross";measurements.append(load_measure)
		check("full750kg rear payload also parks physically at %dHz"%hz,is_equal_approx(loaded.mass,3000.0) and loaded.center_of_mass.z>.45 and load_measure.displacement_m<.025 and load_measure.maximum_speed_mps<.01 and load_measure.four_contact_fraction>.99 and not load_measure.frozen_or_asleep,load_measure)
		await retire()
	Engine.physics_ticks_per_second=60
	for model in ["SUV","pickup"]:
		var car:=fixture(model,10.0,false,false)
		await frames(240)
		car.allow_unoccupied_input=true;car.engine_running=true;car.set_drive_input(0,0,0)
		var rolling:=await observe(car,3.0)
		check(model+" released brake genuinely rolls downhill",rolling.displacement_m>1.0 and rolling.final_speed_mps>.8 and not rolling.frozen_or_asleep,rolling)
		car.set_drive_input(0,0,1);await frames(180)
		var held:=await observe(car,4.0)
		check(model+" service brake stops the downhill body and holds",held.displacement_m<.025 and held.final_speed_mps<.01 and not held.frozen_or_asleep,held)
		await retire()
		car=fixture(model,0.0,false,false)
		await frames(240)
		car.allow_unoccupied_input=true;car.engine_running=true;car.set_drive_input(1,0,1)
		var competing:=await observe(car,4.0)
		check(model+" full brake resists engine torque without slow creep",competing.displacement_m<.025 and competing.final_speed_mps<.01 and not competing.frozen_or_asleep,competing)
		car.set_drive_input(.85,0,0)
		var driven:=await observe(car,3.0)
		check(model+" releasing brake still accelerates by real tyre forces",driven.displacement_m>5.0 and driven.final_speed_mps>3.0,driven)
		car.set_drive_input(0,0,0)
		var coast:=await observe(car,1.0)
		check(model+" zero pedal preserves inertial coasting",coast.displacement_m>2.0 and coast.final_speed_mps>driven.final_speed_mps*.6,coast)
		car.set_drive_input(.55,.65,0)
		var before_yaw:=car.rotation.y
		await frames(180)
		check(model+" lateral grip still permits physical steering",absf(angle_difference(before_yaw,car.rotation.y))>.3 and car.global_basis.y.dot(Vector3.UP)>.85,{"yaw_change":angle_difference(before_yaw,car.rotation.y),"up":car.global_basis.y})
		car.set_drive_input(0,0,1);await frames(180)
		check(model+" turning brake reaches rest without freezing",car.movement_speed()<.05 and not car.freeze and not car.sleeping,car.telemetry())
		await retire()
		car=fixture(model,35.0,false,true)
		var slipping:=await observe(car,3.0)
		check(model+" steep wet slope exceeds finite tyre grip and slides",slipping.displacement_m>.35 and slipping.final_speed_mps>.2 and not slipping.frozen_or_asleep,slipping)
		await retire()
		car=fixture(model,0.0,false,false)
		car.position.y=30.0
		var falling:=await observe(car,1.0)
		check(model+" parked brake cannot support an airborne body",falling.start.y-falling.end.y>3.0 and car.linear_velocity.y< -6.0 and falling.four_contact_fraction==0.0 and not falling.frozen_or_asleep,falling)
		await retire()
	var ok:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/vehicle-dynamics.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"parking_measurements":measurements,"engine":Engine.get_version_info().string,"scope":"Real native contact forces at30/60Hz; staged planes, no runtime pose or velocity locks; not Android performance."},"\t"))
	print("OROM_VEHICLE_DYNAMICS_"+("OK" if ok else "FAILED")+" checks="+str(checks.size()))
	quit(0 if ok else 1)
