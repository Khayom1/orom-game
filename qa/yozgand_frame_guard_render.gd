extends SceneTree
## Bounded real-asset renderer check for the Android frame budget. Not gameplay:
## six instances of the authored #121 house at 7..57 m, fixed camera and lighting.
## With the integrated runtime pack, pin Godot 4.6.3 and set OROM_RENDER_METHOD=mobile;
## tools/local_render.py --main-pack /absolute/runtime.zip --script /absolute/qa/yozgand_frame_guard_render.gd
## Reads actual rendered workload only; no phone frame-time claim.
var view:SubViewport
var guard:RefCounted
var sun:DirectionalLight3D
var clock:=1000000
func _initialize()->void: go.call_deferred()
func go()->void:
	root.size=Vector2i(640,360)
	view=SubViewport.new();view.own_world_3d=true;view.size=root.size;view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera:=Camera3D.new();view.add_child(camera);camera.position=Vector3(0.,3.5,4.5);camera.look_at(Vector3(-2,2,-25),Vector3.UP)
	sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-54.,115.,0);sun.shadow_enabled=true;sun.directional_shadow_max_distance=64.;view.add_child(sun)
	var model:PackedScene=load("res://assets/panj_housing/H01/house.glb")
	if model==null:quit(1);return
	for i in 6:
		var house:Node3D=model.instantiate()
		house.position=Vector3(-8. if i%2==0 else 8.,0.,-7.-i*10.)
		view.add_child(house)
	guard=load("res://game/yozgand/android_frame_guard.gd").new()
	guard.setup(view,sun)
	for ll in 3:
		for i in 4:
			await RenderingServer.frame_post_draw
		var x:Dictionary={}
		for pair in [["visible",Viewport.RENDER_INFO_TYPE_VISIBLE],["shadow",Viewport.RENDER_INFO_TYPE_SHADOW]]:
			x[pair[0]]=[view.get_render_info(pair[1],Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),view.get_render_info(pair[1],Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)]
		print("TINY_H01_FIXTURE level=",guard.level," render=",RenderingServer.get_current_rendering_method()," ",x)
		if guard.level!=ll or x.visible[0]<=0: quit(1);return
		if ll<2:
			guard.observe(clock)
			for i in 500:
				clock+=50_000;guard.observe(clock)
				if guard.level==ll+1:break
	view.queue_free();guard=null
	await process_frame
	quit()
