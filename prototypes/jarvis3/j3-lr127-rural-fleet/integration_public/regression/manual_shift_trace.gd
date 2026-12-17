extends SceneTree
## Native launch through the published yard adapter. No changes to transforms,
## gear, engine, clutch, or timing. One car per trim, each on its own lane.
const Demo := preload("res://runtime/stage/driver_demo.tscn")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["dry", "wet"] or Engine.physics_ticks_per_second != 60:
		quit(2)
		return
	var scene := Demo.instantiate()
	root.add_child(scene)
	for i in 145:
		await physics_frame
	if not scene.ready_drive or scene.cars.size() != 24:
		quit(2)
		return
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_line("tick,model,gear,rpm,body_mps,shaft_rad_s,radius_m,clutch,applied_nm,contacts")
	for i in 8:
		if not scene.adapter.set_control(scene.cars[i],1,0,0,false,1 if args[0]=="wet" else 0):
			quit(2)
			return
	for tick in range(1,601):
		await physics_frame
		for i in 8:
			var car: RigidBody3D = scene.cars[i]
			var o: Dictionary = scene.adapter.observe(car)
			if not o.hold.is_empty() or not o.engine_running or o.hull_contacts or not car._readback.guard.is_empty():
				push_error("%s tick %d hold=%s guard=%s running=%s contacts=%d" % [car.model_key,tick,o.hold,car._readback.guard,o.engine_running,o.hull_contacts])
				quit(1)
				return
			# The current command's actual inputs. The preceding trace row gives
			# crank RPM and clutch position used when choosing this gear.
			var p: RefCounted = car._power_input
			f.store_line("%d,%s,%d,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%d" % [
				tick,car.model_key,o.gear,o.engine_rpm,p.vehicle_speed_mps,
				p.wheel_rad_s,car.get_vehicle_spec().radius,p.clutch_engagement,
				o.applied_total_wheel_nm,o.contact_count])
	f.close()
	scene.queue_free()
	await process_frame
	await process_frame
	quit(0)
