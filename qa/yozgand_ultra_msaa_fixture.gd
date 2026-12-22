extends SceneTree
## Known high-contrast geometry isolates multisample coverage from texture and colour.
## This fixture is NOT a screenshot of OROM and does not measure handset frame-time.
func _initialize()->void: run.call_deferred()
func run()->void:
	if RenderingServer.get_current_rendering_method()!="mobile":
		printerr("Requires real Forward Mobile Vulkan");quit(2);return
	var view:=SubViewport.new();view.own_world_3d=true;view.size=Vector2i(384,216);root.add_child(view)
	var env:=WorldEnvironment.new();var e:=Environment.new()
	e.background_mode=Environment.BG_COLOR;e.background_color=Color.BLACK;env.environment=e;view.add_child(env)
	var camera:=Camera3D.new();camera.position=Vector3(0,0,3);view.add_child(camera);camera.current=true
	var mat:=StandardMaterial3D.new();mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.albedo_color=Color.WHITE
	for i in 6:
		var obj:=MeshInstance3D.new();var box:=BoxMesh.new()
		box.size=Vector3(1.9,.036+i*.012,.012);obj.mesh=box;obj.material_override=mat
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.add_child(obj);obj.position.y=(i-2.5)*.30;obj.rotation_degrees.z=7.+i*2.4
	var mixed:Array[int]=[];var prim:Array[int]=[];var draws:Array[int]=[]
	for aa in [Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X,Viewport.MSAA_DISABLED]:
		view.msaa_3d=aa
		for frame in 4:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;await RenderingServer.frame_post_draw
		var seen:=view.get_texture().get_image()
		var edge:=0
		for y in seen.get_height():
			for x in seen.get_width():
				var c:=seen.get_pixel(x,y)
				if c.r>.13 and c.r<.87:edge+=1
		print("MSAA_READBACK ",1<<int(aa),"x ",seen.get_data().hex_encode().md5_text())
		mixed.append(edge);prim.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		draws.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	print("ULTRA_MSAA_FIXTURE mobile=1 mixed=",mixed," primitives=",prim," draws=",draws," software=",RenderingServer.get_video_adapter_name())
	var ok:=mixed[2]>mixed[0]+100 and mixed[3]==mixed[0] and prim[0]==prim[2] and draws[0]==draws[2]
	view.queue_free();await process_frame;await process_frame;quit(0 if ok else 1)
