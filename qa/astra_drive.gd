extends SceneTree
## District loop on each registry row, followed by isolated slip inputs.
## Godot headless skips visual updates, so sample the same hook as _process.
var checks:=0
var failures:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("ASTRA FAIL ",label)

func _initialize()->void:
	run.call_deferred()

func ticks(n:int)->void:
	for i in n:await physics_frame

func sample(car:RigidBody3D)->float:
	car.sync_visual_wheels(1./60.)
	var speed:=Vector2(car.linear_velocity.x,car.linear_velocity.z).length()*3.6
	var needle:Node3D=car._art.instruments.NeedleSpeed
	var expected:=Basis(Vector3.BACK,deg_to_rad(minf(220.,speed)*240./220.))
	check(needle.basis.is_equal_approx(expected),"speed basis at "+str(speed))
	return speed

func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	current_scene.call("_solo")
	var s:CanvasLayer
	for i in 600:
		await physics_frame
		s=current_scene.get("session")
		if is_instance_valid(s) and is_instance_valid(s.get("fleet")) and s.fleet.parking_ready and s.visit_controls.enabled:break
	if not is_instance_valid(s) or not is_instance_valid(s.get("fleet")) or s.fleet.cars.size()!=4:
		printerr("No district fleet")
		quit(2)
		return
	await ticks(10)
	var f:Node3D=s.fleet
	var hud:Control=s.visit_controls
	var actor:CharacterBody3D=s.visitor
	var shared:Mesh
	var tested_astras:=0
	for car:RigidBody3D in f.cars:
		if car.model_key != "opel_astra_g":continue
		tested_astras+=1
		var at:Vector3=f.door_position(car,0)
		at.y=s.world.visit_floor_at(at.x,at.z)+.06
		actor.global_position=at
		actor.last_safe_position=at
		actor.velocity=Vector3.ZERO
		await ticks(6)
		check(f.selected==car and f.selected_seat==0,"driver prompt "+car.instance_id)
		hud._activate(&"context")
		check(f.current==car and f.is_driver() and not car.freeze,"entered "+car.instance_id)
		if f.current!=car:break
		var cluster:MeshInstance3D=car.find_child("InstrumentCluster",true,false)
		check(cluster!=null and (shared==null or cluster.mesh==shared),"cluster mesh sharing")
		shared=cluster.mesh
		hud._activate(&"camera")
		await ticks(4)
		await process_frame
		var eye:Vector3=car.to_local(f.camera.global_position)-car.get_visual_datum_local_m()
		check(eye.distance_to(Vector3(-.36,1.155,.013))<.002,"registered driver eye "+str(eye))
		check(f.camera.is_position_in_frustum(car._art.instruments.NeedleSpeed.global_position),"speed dial within field of view")
		var start:=car.global_position
		var peak:=0.
		var turn:=0.
		var roll:=0.
		var slip:=0.
		var speed_at_brake:=0.
		hud.keyboard_keys[KEY_W]=true
		for frame in 122:
			hud.keyboard_keys[KEY_D]=frame>=67 and frame<75
			await physics_frame
			var speed:=sample(car)
			peak=maxf(peak,speed)
			turn=maxf(turn,absf(car._art.instruments.Steering.rotation.z))
			roll=maxf(roll,absf(car._art.rolls[0].rotation.x))
			for wheel:Dictionary in car.get_telemetry().wheels:
				slip=maxf(slip,absf(wheel.slip_ratio))
			speed_at_brake=speed
		check(peak>2. and car.global_position.distance_to(start)>.35,"drive")
		check(turn>.01 and roll>.1,"wheel and steering motion")
		hud.keyboard_keys.clear()
		hud.keyboard_keys[KEY_SPACE]=true
		var stopped:=INF
		for frame in 135:
			await physics_frame
			stopped=sample(car)
		check(speed_at_brake>stopped+.5 and stopped<.6,"braking")
		hud.keyboard_keys.clear()
		hud._activate(&"exit_vehicle")
		await ticks(4)
		check(not f.aboard and car.freeze,"exited "+car.instance_id)
		check(car._art.instruments.NeedleSpeed.basis.is_equal_approx(Basis.IDENTITY),"parked zero")
		print(car.instance_id," peak_kmh=",peak," slip=",slip," before_brake=",speed_at_brake," stop=",stopped," steering_rad=",turn," wheel_rad=",roll," exit=",not f.aboard)
		if f.aboard:break
		# Frozen car, spinning wheels and throttle. No artificial RPM-to-speed path.
		var saved:PackedFloat64Array=car._omega.duplicate()
		car.request_control(1.,0.,0.,true,0.)
		car._omega=PackedFloat64Array([80.,80.,0.,0.])
		check(sample(car)==0.,"stationary spinning wheels")
		car._omega=PackedFloat64Array([0.,0.,0.,0.])
		for velocity:Vector3 in [Vector3(3.,9.,4.),Vector3(0.,0.,-52.22222),Vector3(0.,0.,-61.11111),Vector3(65.,0.,0.)]:
			car.linear_velocity=velocity
			check(sample(car)>0.,"locked wheels moving body")
		car._omega=saved
		car.linear_velocity=Vector3.ZERO
		car.request_control(0.,1.,0.,true,0.)
		sample(car)
		car.far_visual(true)
		check(not car._art.has("instruments"),"far LOD releases bindings")
		car.far_visual(false)
		check(sample(car)==0.,"rebind after LOD")
	check(tested_astras==2,"both rebuilt Astra cockpits exercised")
	print("ASTRA_DISTRICT ",checks-failures,"/",checks)
	current_scene.queue_free()
	await ticks(24)
	await process_frame
	await process_frame
	quit(1 if failures else 0)
