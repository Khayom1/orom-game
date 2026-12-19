extends SceneTree
## Optional long regression for the current primary district; not part of startup.
## From a Godot project with imported resources, run:
## timeout 990 godot --headless --path . --fixed-fps 60 --audio-driver Dummy \
##   --script qa/yozgand_opel_continuous_route.gd -- --android-safe-profile --route-qa-budget=900
## Instead, use --main-pack <exported pack> with an absolute path to this script.
## Fresh XDG_DATA_HOME is recommended. This is not a physical Android test.
## Stages car/driver ONCE at the 8-m start datum. After normal door boarding,
## only HUD steering/accelerator/brake input is issued. No vehicle transform,
## travel/waypoint operation, recovery call or navigation snap during the run.
## Full steady-speed traversal is intentionally slow. An external timeout is
## still needed for hangs with no main-loop frames. Budget exhaustion does not
## by itself prove that the road or an Android device failed.

const START_M := 8.0
const MAX_TICKS := 90000
const STALL_TICKS := 420
var deadline_ms: int

func _initialize() -> void:
	var budget := 900
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--route-qa-budget="):
			var value := argument.trim_prefix("--route-qa-budget=")
			if not value.is_valid_int() or int(value)<1 or int(value)>3600:
				printerr("OPEL_TRIP_SETUP invalid --route-qa-budget (1..3600 seconds)")
				quit(2)
				return
			budget = int(value)
	deadline_ms = Time.get_ticks_msec() + budget * 1000
	run.call_deferred()

func _out_of_time() -> bool:
	return Time.get_ticks_msec() >= deadline_ms

func _stage_error(reason: String) -> void:
	printerr("OPEL_TRIP_SETUP ",reason)
	quit(2)

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		_stage_error("main scene did not load")
		return
	await process_frame
	await process_frame
	var solo := current_scene.find_child("SoloButton",true,false) as Button
	if not is_instance_valid(solo):
		_stage_error("Solo not found")
		return
	solo.pressed.emit()
	var s: CanvasLayer
	var fleet: Node3D
	for i in 3600:
		await physics_frame
		if _out_of_time():break
		s = current_scene.session
		if not is_instance_valid(s):continue
		fleet = s.fleet
		if is_instance_valid(fleet) and not current_scene._loading and fleet.parking_ready:break
	if _out_of_time() or not is_instance_valid(fleet) or current_scene._loading or not fleet.parking_ready or fleet.cars.size()!=4:
		_stage_error("timed out or mixed four-car roster was not ready")
		return
	var car: RigidBody3D = fleet.cars[0]
	var corridor: Node3D = s.world.corridor
	var controls: Control = s.visit_controls
	if not is_instance_valid(car) or car.instance_id!="yozgand_parked_01" or not is_instance_valid(corridor):
		_stage_error("expected first Opel and live route")
		return
	var p: Vector3 = corridor.point_at(START_M)
	var direction: Vector3 = (corridor.point_at(START_M+3.)-corridor.point_at(START_M-3.)).normalized()
	var basis := Basis.looking_at(direction)
	car.global_basis = basis
	car.global_position = p - basis * car.get_visual_datum_local_m() + Vector3.UP * .08
	s.world.set_visit_focus(p)
	s.visitor.global_position = fleet.door_position(car,0)+Vector3.UP*.04
	s.visitor.last_safe_position = s.visitor.global_position
	car.resume_after_recovery(car.global_position)
	for i in 8:await physics_frame
	controls._activate(&"context")
	if not fleet.is_driver() or fleet.current!=car:
		_stage_error("Opel driver could not board at staged start")
		return
	var tick := 0
	var traveled := 0.0
	var max_step := 0.0
	var max_lateral := 0.0
	var stalled := 0
	var station := START_M
	var last_progress := START_M
	var previous: Vector3 = car.global_position
	var supported := 0
	var four_wheels := 0
	var outcome := "tick budget expired"
	for i in MAX_TICKS:
		if _out_of_time():
			outcome = "wall budget expired"
			break
		var near: Vector3 = corridor.nearest(Vector2(car.global_position.x,car.global_position.z))
		station = near.x
		if not near.is_finite() or near.z>5.:
			outcome = "test driver off corridor"
			break
		if station>=corridor.length_m-5.:
			outcome = "reached Panj"
			break
		var speed: float = car.get_longitudinal_speed_mps()
		var aim: float = minf(corridor.length_m-1.65,station+4.+clampf(speed,0.,13.)*.36)
		var pt: Vector3 = corridor.point_at(aim)
		var tangent: Vector3 = corridor.point_at(aim+1.5)-corridor.point_at(aim-1.5)
		var right := Vector3(-tangent.z,0,tangent.x).normalized()
		var lane_offset := 1.12+.51*smoothstep(40.,65.,aim)*(1.-smoothstep(79.,93.,aim))
		var local := car.to_local(pt+right*lane_offset)
		var angle := atan2(local.x,-local.z)
		var target_speed := lerpf(13.,2.5,smoothstep(.12,.78,absf(angle)))
		if station<640. or station>corridor.length_m-980.:
			target_speed = minf(7.,target_speed)
		controls.move_vector = Vector2(clampf(angle*2.25,-1.,1.),0.)
		if speed<target_speed-.08:controls.action_fingers[71]=&"accelerate"
		else:controls.action_fingers.erase(71)
		if speed>target_speed+.55:controls.action_fingers[72]=&"brake"
		else:controls.action_fingers.erase(72)
		await physics_frame
		tick += 1
		var grounded := 0
		for wheel: Dictionary in car.get_telemetry().get("wheels",[]):
			if wheel.get("grounded",false):grounded+=1
		if grounded>0:supported+=1
		if grounded==4:four_wheels+=1
		var step := previous.distance_to(car.global_position)
		traveled += step
		max_step = maxf(max_step,step)
		max_lateral = maxf(max_lateral,near.z)
		previous = car.global_position
		if station>last_progress+.25:
			stalled = 0
			last_progress = station
		else:stalled+=1
		if stalled>STALL_TICKS:
			outcome = "test driver stopped progressing"
			break
		if i%600==599:
			print("OPEL_PROGRESS ",tick," station=",station," maxlat=",max_lateral," speed=",speed," pos=",previous)
	controls.move_vector = Vector2.ZERO
	controls.action_fingers.erase(71)
	controls.action_fingers.erase(72)
	print("OPEL_TRIP ",outcome," station=",station," / ",corridor.length_m," driven=",traveled,
		" ticks=",tick," supported=",supported," 4wheel=",four_wheels,
		" maxstep=",max_step," maxlateral=",max_lateral)
	var result := 0 if outcome=="reached Panj" and max_step<1. else 1
	if outcome.ends_with("budget expired"):result=2
	quit(result)
