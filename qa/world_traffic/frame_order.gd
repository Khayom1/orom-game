extends SceneTree
const Room := preload("res://game/yozgand/room_road_traffic.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var host := Room.new()
	host.visit = CanvasLayer.new()
	host._mode = "host"
	host._time = func(): return 600.
	host.route.ready = true
	var runs := []
	for order in [[3, 2, 1], [1, 2, 3]]:
		for id in order:
			var body := AnimatableBody3D.new()
			body.sync_to_physics = false
			root.add_child(body)
			body.position = Vector3(0, 0, 5) if id == 3 else Vector3(-10 if id == 1 else 10, 0, 0)
			var car := Room.Car.new()
			car.body = body
			car.s = id
			car.speed = 3.0
			host.live[id] = car
		var frame := host.capture_road_frame(Vector3.ZERO)
		runs.append(frame.map(func(row): return row[0]))
		for car in host.live.values(): car.body.free()
		host.live.clear()
	host.visit.free()
	host.free()
	print("Host frame trip IDs ", runs)
	quit(int(runs != [[3, 1], [3, 1]]))
