extends "res://bench.gd"
## Diagnostic only: hold the manual shift choices in lockstep absolute time.
## Authored driver schedules come from the two already measured exact native baseline trials.
const MANUALS := [&"opel_astra_g",&"lada_niva_4x4",&"vaz_2107",&"vaz_2110",&"vaz_2106",&"daewoo_nexia"]
const POINTS := [0,10,20,27,30,35,40,50,60,80,100,150,200,220] # sample time in tenths

func main() -> void:
	var args := OS.get_cmdline_user_args()
	hz = int(args[0]) if not args.is_empty() else 60
	if hz not in [60,120]:
		quit(3)
		return
	var schedule: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://native_schedule.json"))
	Engine.physics_ticks_per_second=hz
	dt=1.0/hz
	plan=JSON.parse_string(FileAccess.get_file_as_string("res://plan.json"))
	var points := {}
	# Preserve baseline world-space lane positions/order for the 22 s replication.
	for id in PT.MODELS:
		build(id,"adaptive")
		points[String(id)]={"adaptive":[]}
	for id in MANUALS:
		for case_id in ["fixed_60","fixed_120"]:
			build(id,case_id)
			points[String(id)][case_id]=[]
	await physics_frame
	await physics_frame
	backend=root.world_3d.direct_space_state.get_class()
	tick_error(backend=="JoltPhysicsDirectSpaceState3D","native Jolt backend")
	for phase in ["settle","prelaunch"]:
		var sec := float(plan.common_course.neutral_settle_s if phase=="settle" else plan.common_course.manual_prelaunch_s)
		for s in range(roundi(sec*hz)):
			for r in motors:
				coupling(r,phase,float(s)*dt)
			await physics_frame
	for r in motors:
		r.start=r.car.position
		tick_error(absf(r.car.get_longitudinal_speed_mps())<0.02,"launch from settled stop")
	for f in range(0,hz*22+1):
		var age := float(f)/float(hz)
		for r in motors:
			if r.case_id!="adaptive":
				var times: Array = schedule[String(r.id)][r.case_id]
				r.shift_to=1
				r.shift_age=0.50-dt # original 0.70 feedback decision cannot override fixture schedule
				for i in range(times.size()):
					var selected_time := float(times[i])
					if age+1e-9>=selected_time:
						r.shift_to=i+2
						r.shift_age=minf(0.50,age-selected_time)-dt
			coupling(r,"sprint",age)
			if f%roundi(float(hz)/10.0)==0 and roundi(age*10) in POINTS:
				var speed := r.car.get_longitudinal_speed_mps()
				var wheel:=r.car.get_driven_wheel_angular_speed_rad_s()
				points[String(r.id)][r.case_id].append([q(age),q(speed*3.6),r.out.gear,q(r.out.engine_rpm),
					q(r.f.clutch_engagement),q(r.f.throttle),q(wheel),q(wheel*float(r.geometry["radius"])-speed)])
		if f<hz*22:
			await physics_frame
	var rows := {}
	for r in motors:
		tick_error(r.zero_100_s>0.0 and r.stall_frames==0,"passed full diagnostic launch")
		if not rows.has(String(r.id)):
			rows[String(r.id)]={}
		var shifts: Array = []
		for x in r.shifts:
			shifts.append([x["time_s"],x["gear"],x["speed_kmh"]])
		rows[String(r.id)][r.case_id]={"zero_100_s":q(r.zero_100_s),"requested_gear_age_s":q(r.shift_age),
			"shifts":shifts,"transition_samples":points[String(r.id)][r.case_id]}
	print("LR129_CLOCK ",JSON.stringify({"hz":hz,"backend":backend,"failures":failures,"rows":rows}))
	quit(0 if failures.is_empty() else 2)
