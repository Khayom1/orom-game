extends "res://qa/yozgand_world_physics_stress.gd"
## Capture stock Solo, not an asset viewer. Only the observer, day minute and
## QA camera are staged; positions and skin selection belong to live traffic.
const Day:=preload("res://game/yozgand/market_day.gd")
func run()->void:
	var output:=OS.get_environment("OROM_TRAFFIC_PNG")
	var role:=StringName(OS.get_environment("OROM_TRAFFIC_ROLE"))
	if role.is_empty():role=&"clinic_transport"
	if not output.is_absolute_path() or DisplayServer.get_name()=="headless":quit(2);return
	RenderingServer.set_render_loop_enabled(false)
	if not check(await mount_solo(),"capture mounts actual Solo title touch"):quit(1);return
	var taxi:Node=world.get_node("PanjMarketTaxi");var traffic:Node=taxi.get_node("PanjServiceTraffic")
	taxi.clock.elapsed=(645. if role!=&"market_supply" else 762.)-Day.START
	place(world.panj.to_global(Vector3(3.,.10,-39.)))
	for i in 1300:
		await physics_frame
		if traffic.cars.has(role) and traffic.cars[role].speed>1.65:break
	if not check(traffic.cars.has(role),"scheduled car entered own route"):quit(1);return
	var car:RefCounted=traffic.cars[role];var p:Transform3D=car.body.global_transform
	place(p.origin+p.basis.x*6.0+Vector3.UP*.10)
	await ticks(35)
	if not check(car.near_model and is_instance_valid(car.driver) and car.driver.ready_for_animation,"near wheels/driver mounted on the subject"):quit(1);return
	game.session._set_clean_view(true)
	var view:SubViewport=game.session.viewport
	var camera:=Camera3D.new();camera.fov=52.;view.add_child(camera)
	var pose:Transform3D=car.body.global_transform
	var pos:Vector3=pose*Vector3(4.0,1.72,-5.4)
	var target:Vector3=pose*Vector3(0,.85,.10)
	camera.global_position=pos;camera.look_at(target);camera.make_current()
	await process_frame
	RenderingServer.force_draw(false);await process_frame
	RenderingServer.force_draw(false);await process_frame
	var picture:=view.get_texture().get_image()
	if picture==null or picture.is_empty() or picture.save_png(output)!=OK:quit(2);return
	print("SERVICE_RENDER ",JSON.stringify({"role":role,"at":str(car.body.global_position),"station_m":car.station,"driver":str(car.spec.driver_id),"live_services":traffic.cars.size(),"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"size":str(picture.get_size()),"visible_draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"triangles":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"render_scale":view.scaling_3d_scale,"scope":"native desktop software graphics, stock Solo, arranged camera; not phone"}))
	game.queue_free();await process_frame;quit()
