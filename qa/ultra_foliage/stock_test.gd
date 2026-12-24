extends SceneTree
## Real title → Settings → High / Ultra → Solo. External pack test, isolated user data.
var checks:=0
var fails:=0
func check(ok:bool,text:String)->void:
	checks+=1
	if not ok:fails+=1;printerr("ART_FAIL ",text)
func frames(n:int)->void:
	for i in n:await process_frame
func _initialize()->void:run.call_deferred()
func run()->void:
	var ultra:bool="--ultra" in OS.get_cmdline_user_args()
	var tier:=3 if ultra else 2
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	var g=current_scene
	g.find_child("SettingsButton",true,false).pressed.emit();await frames(2)
	for i in 4:
		if g.quality==tier:break
		g.find_child("QualityButton",true,false).pressed.emit();await frames(2)
	check(g.quality==tier,"selected requested tier")
	g.find_child("MenuBack",true,false).pressed.emit();await frames(2)
	g.find_child("SoloButton",true,false).pressed.emit()
	var s:CanvasLayer
	for i in 2000:
		await physics_frame
		s=g.session
		if is_instance_valid(s) and not g._loading and s.active() and s.fleet.parking_ready:break
	if not is_instance_valid(s) or g._loading or not s.world.build_ok:quit(2);return
	var f=s.world.get_node("OrchardsCourtyardsAndTreeLines")
	check(bool(s.viewport.get_meta(&"orom_ultra",false))==ultra,"stock viewport selects Ultra art only")
	check(f._far[0].surface_get_material(0).get_shader_parameter("tree_atlas")!=null,"same-source far portrait atlas on every mode")
	for k in 3:
		var m:ArrayMesh=f._far[k]
		check(m.get_surface_count()==1,"one draw surface")
		var tris:=int(m.surface_get_array_len(0)/3)
		check(tris==4,"same-source distant tree triangle budget "+str(tris))
		check(m.get_aabb().size.y>3.,"valid physical tree scale")
	var enabled:=0
	var old:=0
	for child in f.get_children():
		if child is MultiMeshInstance3D and str(child.name).ends_with("_far"):
			check(child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"no new shadow pass")
			enabled+=child.multimesh.instance_count
			old+=1
	check(enabled>0 and old>0,"populated existing landscape cells")
	var yard=s.world.get_node("YozgandStreetCourts")
	check((yard.ultra_verge_roots.size()==25 if ultra else yard.ultra_verge_roots.is_empty()),"Ultra-only authored verge roots")
	check((yard.ultra_verge_triangles>0)==ultra and yard.ultra_verge_triangles<=1500,"verge triangle cap")
	if ultra:
		var data:Dictionary=(load("res://game/yozgand/yozgand.json") as JSON).data
		var front:Dictionary=(load("res://game/yozgand/frontages.json") as JSON).data
		for p:Vector2 in yard.ultra_verge_roots:
			var margin:=INF;var apron:=INF;var rill:=INF
			for r:Dictionary in data.roads:
				var pts:Array=r.points
				for n in range(1,pts.size()):
					margin=minf(margin,seg(p,pts[n-1],pts[n])-.5*float(r.width_m))
			for g1:Dictionary in front.gate_aprons:
				apron=minf(apron,seg(p,g1.points[0],g1.points[1]))
			for n in range(1,data.north_ditch.size()):
				rill=minf(rill,seg(p,data.north_ditch[n-1],data.north_ditch[n]))
			check(margin>1.45 and apron>1.85 and rill>4.,"plant center clear of road / driveway / channel")
	print("ULTRA_VERGE roots=",yard.ultra_verge_roots.size()," triangles=",yard.ultra_verge_triangles," cell_batches=",yard.get_child_count())
	var light=s.layer_ui.get_node("DistrictLightingPreview")
	var solar:DirectionalLight3D=light._sun
	var env:Environment=light._env
	check(env.sky.radiance_size==(Sky.RADIANCE_SIZE_256 if ultra else Sky.RADIANCE_SIZE_64),"radiance map bounded")
	check(env.ambient_light_source==(Environment.AMBIENT_SOURCE_SKY if ultra else Environment.AMBIENT_SOURCE_COLOR),"day separation")
	check(absf(solar.rotation_degrees.x-(-38. if ultra else -54.))<.05,"daytime elevation")
	check(env.fog_depth_begin==76.,"near lane not filled with fog")
	check(is_equal_approx(env.fog_depth_end,1120. if ultra else 850.),"distance depth")
	light.set_mode(2)
	check(not solar.shadow_enabled and not light.atmosphere._material.get_shader_parameter("clear_day"),"real night lighting retained")
	light.set_mode(0)
	check(solar.shadow_enabled and absf(solar.rotation_degrees.x-(-38. if ultra else -54.))<.05,"day returns after night")
	print("ULTRA_ART tier=",tier," ",checks-fails,"/",checks," distant_instances=",enabled," existing_batches=",old," trees_all_far_tri=",f.stats.triangles_far_all)
	g.queue_free();await frames(3);quit(0 if fails==0 else 1)

func seg(p:Vector2,a:Array,b:Array)->float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(a[0],a[1]),Vector2(b[0],b[1])))
