extends SceneTree
## Real visit lighting binds its own wall layer, not pooled/global shader state.
class TestAvatar extends Node3D:
	var camera:Camera3D
func _initialize()->void:run.call_deferred()
func run()->void:
	var checks:=0
	for ultra in [false,true]:
		var view:=SubViewport.new();root.add_child(view);view.set_meta(&"orom_ultra",ultra)
		var world:=Node3D.new();world.name="Yozgand";view.add_child(world)
		var walls=load("res://assets/yozgand_real/exterior_kit.gd").new()
		walls.name="ExteriorOnlyBuildings";world.add_child(walls)
		var report:Dictionary=await walls.build([],Callable(),[],{"borders":[{"points":[[-3.,0.],[3.,0.]],"kind":"masonry","seed":19}]})
		if report.yard_borders!=1:quit(2);return
		var e:=WorldEnvironment.new();e.environment=Environment.new();e.environment.sky=Sky.new()
		e.environment.sky.sky_material=ProceduralSkyMaterial.new();view.add_child(e)
		var sun:=DirectionalLight3D.new();view.add_child(sun)
		var ui:=Control.new();view.add_child(ui)
		var visitor:=TestAvatar.new();view.add_child(visitor);visitor.camera=Camera3D.new()
		visitor.add_child(visitor.camera)
		var lighting=load("res://game/yozgand/visit_lighting.gd").new();view.add_child(lighting)
		if not lighting.setup(view,ui,visitor):quit(3);return
		for mode in [-1,2,0,1,2,0,0]:
			if mode>=0:lighting.set_mode(mode)
			var expected:bool=ultra and mode<=0
			var observed:bool=walls._mat.get_shader_parameter("sky_shelter_day")==true
			if observed!=expected:printerr("Shelter daylight mismatch ",ultra," ",mode);quit(4);return
			checks+=1
		view.queue_free();await process_frame;await process_frame
	print("SHELTER_BINDING ",checks,"/14");quit(0)
