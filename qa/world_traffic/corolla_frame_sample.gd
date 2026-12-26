extends SceneTree
## Isolated rendered comparison. Launch both revisions with the same Vulkan
## Mobile renderer, fresh user data and no fixed timestep. This fixture uses
## the registered near car and queries the Solo timetable at its normal cadence.
## It excludes the district and cannot establish device or gameplay FPS.
const Route := preload("res://game/yozgand/regional_traffic_route.gd")
const Day := preload("res://game/yozgand/regional_traffic_day.gd")
const Visual := preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")

func _initialize()->void:
	run.call_deferred()

func run()->void:
	if DisplayServer.get_name() == "headless":
		printerr("Requires rendered frames")
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	root.msaa_3d = Viewport.MSAA_4X
	root.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	root.mesh_lod_threshold = .65
	var route := Route.new()
	for i in 1801:
		route.outbound.append(Vector3(i * 4, 0, 0), 9.)
		route.inbound.append(Vector3(i * 4, 0, 0), 12.)
	var factory := Visual.new()
	var model:Node3D = factory._source("toyota_corolla_s_2012", "premium_near")
	if not model:
		quit(1)
		return
	root.add_child(model)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.shadow_enabled = true
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(3.6, 2.2, -4.3)
	cam.look_at(Vector3(0, .72, 0))
	cam.fov = 39
	for i in 20:await process_frame
	var frames := []
	var calls := []
	var tris := []
	var slow := 0
	var begin := Time.get_ticks_usec()
	var last := begin
	var scan := begin
	for i in 100:
		if last >= scan:
			Day.candidates(1020. + (last - begin) * .000001, route, {}, true)
			scan = last + 420000
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) * .001)
		if now - last > 33333:slow += 1
		last = now
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		tris.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	frames.sort()
	calls.sort()
	tris.sort()
	print("COROLLA_SAMPLE ", JSON.stringify({
		"adapter": RenderingServer.get_video_adapter_name(), "size":str(root.size),
		"scale":root.scaling_3d_scale, "fps":1e8 / (last - begin),
		"p50_ms":frames[49], "p95_ms":frames[94], "p99_ms":frames[98],
		"over_33ms":slow, "draws":calls[49], "primitives":tris[49],
		"static_bytes":OS.get_static_memory_usage()
	}))
	var result := root.get_texture().get_image().save_png("user://corolla-frame-sample.png")
	quit(int(result != OK or calls[49] <= 0 or tris[49] <= 0))
