extends SceneTree
## Tiny controlled render of the actual three species and instance tint/scale. Never a screenshot of the town.
class TrunkRecord extends Node3D:
	var contacts:Array=[]
	func record(xf:Transform3D,a:Vector3,b:Vector3,r:float)->void:contacts.append([xf,a,b,r])
var passed:=0
var failures:Array[String]=[]
var out:=OS.get_environment("OROM_CANOPY_OUT")
var bank
var vp:=SubViewport.new()
var cam:=Camera3D.new()
var originals:Array=[]
var rows:Array=[]
var previous_counts:=Vector2i(-1,-1)
func _initialize()->void:run.call_deferred()
func require(ok:bool,label:String)->void:
	if ok:passed+=1
	else:failures.append(label);printerr("FAIL ",label)
func scene()->void:
	vp.size=Vector2i(640,360);vp.own_world_3d=true;vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	bank=load("res://assets/yozgand_real/foliage.gd").new()
	vp.add_child(bank);bank._make_meshes()
	var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("#a2c3db")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color.WHITE;env.ambient_light_energy=.64
	var en:=WorldEnvironment.new();en.environment=env;vp.add_child(en)
	var light:=DirectionalLight3D.new();vp.add_child(light);light.rotation_degrees=Vector3(-44.,-24.,0.);light.light_energy=1.0
	bank._records[Vector2i.ZERO]=[[],[],[],[],[]]
	for k in 3:
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
		mm.mesh=bank._near[k];mm.instance_count=1
		var x:float=[-4.8,0.,5.6][k];var ang:float=[.2,-.45,.53][k]
		var xf:=Transform3D(Basis(Vector3.UP,ang).scaled_local(Vector3(.94,1.02,.94)),Vector3(x,0.,0.))
		mm.set_instance_transform(0,xf);mm.set_instance_color(0,Color(.91,.96,.85,1.))
		var mi:=MultiMeshInstance3D.new();mi.multimesh=mm;vp.add_child(mi);originals.append([mm,xf]);bank._records[Vector2i.ZERO][k].append([xf,Color(.91,.96,.85,1.)])
	for k in 5:rows.append([bank._near[k].surface_get_arrays(0)[Mesh.ARRAY_VERTEX], bank._near[k].surface_get_material(0),bank._far[k].surface_get_material(0) if k<3 else null])
	vp.add_child(cam);cam.fov=52.;cam.near=.1;cam.far=250.;cam.make_current();pose("near")
func pose(which:String)->void:
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=11.6
	if which=="near":cam.position=Vector3(0.,1.70,19.);cam.look_at(Vector3(0.,4.75,0.))
	else:cam.position=Vector3(0.,5.1,98.);cam.look_at(Vector3(0.,5.1,0.))
func structural()->void:
	var collector:=TrunkRecord.new();bank.collect_wood_contacts(collector);var initial:=collector.contacts.duplicate(true)
	for k in 3:
		require(initial[k][0].is_equal_approx(originals[k][1]),"canonical transform")
		require(is_equal_approx(initial[k][2].y,bank.BREEZE_SPECIES[k].x),"fixed trunk forks map to contact top")
	for pair:Array in [[0,0],[1,0],[2,0],[3,0],[3,1],[2,2],[3,2],[3,0],[2,1],[2,0]]:
		var q:int=pair[0];var press:int=pair[1];bank.configure_canopy(q,press)
		collector.contacts.clear();bank.collect_wood_contacts(collector);require(initial==collector.contacts,"grounded trunk contact geometry unchanged")
		for k in 5:
			var mat:Material=bank._near[k].surface_get_material(0)
			if k<3 and q>=2 and press<2:
				require(mat is ShaderMaterial,"active q%d p%d s%d"%[q,press,k])
				if mat is ShaderMaterial:
					require(mat.get_shader_parameter("atlas")==rows[k][1].albedo_texture,"atlas %d"%k)
					require(is_equal_approx(float(mat.get_shader_parameter("reach")),34. if press==1 else (72. if q==3 else 50.)),"guard radius")
			else:require(mat==rows[k][1],"fallback/grass/shrub exact material")
			require(bank._near[k].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==rows[k][0],"authored vertices unchanged")
			if k<3:
				require(bank._far[k].surface_get_material(0)==rows[k][2],"far exactly original")
				if DisplayServer.get_name()!="headless":require(originals[k][0].get_instance_transform(0).is_equal_approx(originals[k][1]),"renderer instance stays planted")
				require(bank._near[k].get_surface_count()==1,"original batch not split")
	bank.set_breeze_weather(1.,Vector2(-.3,.2))
	for m:ShaderMaterial in bank._breeze_materials:require(m.get_shader_parameter("wind_world").is_equal_approx(Vector2(-.3,.2).normalized()),"weather direction")
	bank.set_breeze_weather(0.,Vector2.ZERO)
	for m:ShaderMaterial in bank._breeze_materials:require(m.get_shader_parameter("wind_world").is_equal_approx(Vector2(.75,.30)),"dry direction restored")
	collector.free()
func capture(label:String)->void:
	for i in 2:
		vp.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
	var img:=vp.get_texture().get_image();require(img!=null and not img.is_empty(),"real image "+label)
	if img!=null:require(img.save_png(out.path_join(label+".png"))==OK,"save "+label)
	var counts:=Vector2i(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	require(counts.x>0 and counts.y>0,"positive native stats")
	if previous_counts.x!=-1:require(counts==previous_counts,"constant submissions "+label)
	previous_counts=counts
	print("CANOPY_VIEW ",JSON.stringify({"label":label,"draws":counts.x,"primitives":counts.y,"renderer":RenderingServer.get_current_rendering_method(),"GPU":RenderingServer.get_video_adapter_name(),"resolution":str(vp.size),"scale":vp.scaling_3d_scale}))
func run()->void:
	scene();structural()
	if DisplayServer.get_name()!="headless":
		if not out.is_absolute_path() or not DirAccess.dir_exists_absolute(out):failures.append("OROM_CANOPY_OUT must be existing absolute directory")
		else:
			for which:String in ["near","distant"]:
				pose(which);previous_counts=Vector2i(-1,-1)
				bank.configure_canopy(0,0);await capture(which+"-stock")
				bank.configure_canopy(2,0)
				for m:ShaderMaterial in bank._breeze_materials:m.set_shader_parameter("wind_world",Vector2.ZERO);m.set_shader_parameter("proof_phase",0.)
				await capture(which+"-calm")
				for phase in [1.,3.,5.]:
					for m:ShaderMaterial in bank._breeze_materials:m.set_shader_parameter("wind_world",Vector2(.75,.30));m.set_shader_parameter("proof_phase",phase)
					await capture(which+"-wind-"+str(int(phase)))
				bank.configure_canopy(2,2);await capture(which+"-pressure")
	print("CANOPY_RESULT ",JSON.stringify({"passed":passed,"failures":failures}))
	rows.clear();originals.clear();vp.queue_free();await process_frame;await process_frame;quit(0 if failures.is_empty() else 1)
